import Foundation
import SQLite3

/// Granular per-row SQLite write command batch executed inside a single atomic `BEGIN IMMEDIATE ... COMMIT`
/// transaction so single-card edits and profile switches never rewrite 3,000 cards.
public struct SQLiteWriteBatch: Sendable {
    public var fullReplacePortable: PortableStoreSnapshot?
    public var fullReplaceLocal: LocalDeviceSettings?
    public var fullReplaceProfileSyncMeta: [UUID: SyncEntityMeta]?
    public var fullReplaceZoneSyncMeta: [UUID: SyncEntityMeta]?
    public var fullReplaceCardSyncMeta: [UUID: SyncEntityMeta]?
    public var fullReplaceCustomThemeSyncMeta: [String: SyncEntityMeta]?
    public var fullReplacePortableSettingsSyncMeta: SyncEntityMeta?

    public var upsertProfiles: [(profile: Profile, meta: SyncEntityMeta)] = []
    public var deleteProfileIds: [UUID] = []
    public var upsertZones: [(zone: SpatialZone, meta: SyncEntityMeta)] = []
    public var deleteZoneIds: [UUID] = []
    public var upsertCards: [(card: Card, meta: SyncEntityMeta)] = []
    public var deleteCardIds: [UUID] = []
    public var upsertCustomThemes: [(theme: CustomTheme, meta: SyncEntityMeta)] = []
    public var deleteCustomThemeIds: [String] = []
    public var portableSettings: (settings: PortableSettings, syncActiveAppearance: Bool, meta: SyncEntityMeta)?
    public var localSettings: LocalDeviceSettings?
    public var syncMetadata: LocalSyncDeviceMetadata?
    public var upsertOverrides: [UUID: CardLocalOverride] = [:]
    public var deleteOverrideCardIds: [UUID] = []
    public var upsertDrafts: [CardDraft] = []
    public var deleteDraftCardIds: [UUID] = []
    public var enqueueOutbox: [SyncOutboxRecord] = []
    public var deleteOutboxEntities: [(entityType: SyncEntityType, entityId: String)] = []
    public var upsertRevisions: [CardRevisionRecord] = []
    public var pruneUnpinnedRevisionsForCardIds: [(cardId: UUID, keepCount: Int, maxAgeMs: Int64?)] = []
    public var upsertTrashItems: [TrashItemRecord] = []
    public var deleteTrashItemIds: [UUID] = []
    public var insertActivities: [WorkspaceActivityRecord] = []

    public init() {}

    public var isEmpty: Bool {
        fullReplacePortable == nil &&
        fullReplaceLocal == nil &&
        upsertProfiles.isEmpty &&
        deleteProfileIds.isEmpty &&
        upsertZones.isEmpty &&
        deleteZoneIds.isEmpty &&
        upsertCards.isEmpty &&
        deleteCardIds.isEmpty &&
        upsertCustomThemes.isEmpty &&
        deleteCustomThemeIds.isEmpty &&
        portableSettings == nil &&
        localSettings == nil &&
        syncMetadata == nil &&
        upsertOverrides.isEmpty &&
        deleteOverrideCardIds.isEmpty &&
        upsertDrafts.isEmpty &&
        deleteDraftCardIds.isEmpty &&
        enqueueOutbox.isEmpty &&
        deleteOutboxEntities.isEmpty &&
        upsertRevisions.isEmpty &&
        pruneUnpinnedRevisionsForCardIds.isEmpty &&
        upsertTrashItems.isEmpty &&
        deleteTrashItemIds.isEmpty &&
        insertActivities.isEmpty
    }
}

public struct LoadedSQLiteState: Sendable {
    public let snapshot: CanvasStoreSnapshot
    public let localSettings: LocalDeviceSettings
    public let syncMetadata: LocalSyncDeviceMetadata
    public let profileSyncMeta: [UUID: SyncEntityMeta]
    public let zoneSyncMeta: [UUID: SyncEntityMeta]
    public let cardSyncMeta: [UUID: SyncEntityMeta]
    public let customThemeSyncMeta: [String: SyncEntityMeta]
    public let portableSettingsSyncMeta: SyncEntityMeta
}

/// Authoritative SQLite WAL store implementing the `summon.sqlite` schema (`PRAGMA user_version = 1`).
///
/// Ownership contract: accessed exclusively on `CanvasStorePersistence`'s serial writer queue.
/// Cold tables (`card_revisions`, `trash_items`, `workspace_activity`) are NEVER loaded into RAM at boot
/// so 3,000-card startup and `< 150 ms` overlay summon stay fast regardless of revision history length.
public final class SummonSQLiteStore {
    public static let currentSchemaVersion: Int32 = 1

    public let db: SQLiteDatabase
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(fileURL: URL) throws {
        self.db = try SQLiteDatabase(fileURL: fileURL)
        self.encoder = SummonJSONCoding.makeEncoder(prettyPrinted: false)
        self.decoder = SummonJSONCoding.makeDecoder()
        try db.runQuickCheck()
        try migrateSchemaIfNeeded()
    }

    public func closeAndCheckpoint() {
        db.checkpointTruncate()
        db.close()
    }

    public func vacuumInto(destinationURL: URL) throws {
        try db.vacuumInto(destinationURL: destinationURL)
    }

    // MARK: - Schema Initialization (`PRAGMA user_version = 1`)

    private func migrateSchemaIfNeeded() throws {
        let version = try db.userVersion()
        if version >= Self.currentSchemaVersion {
            // Idempotently ensure composable v1 tables/columns/indexes and orthogonal entitlement columns exist on local stores.
            try ensureDevV1ExtensionsExist()
            return
        }

        try db.inImmediateTransaction {
            try db.executeRaw("""
            CREATE TABLE IF NOT EXISTS profiles (
                id                        TEXT PRIMARY KEY,
                name                      TEXT NOT NULL,
                created_at_ms             INTEGER NOT NULL,
                updated_at_ms             INTEGER NOT NULL,
                creation_order            INTEGER NOT NULL,
                master_list_frame_json    TEXT NOT NULL,
                master_list_scroll_offset REAL NOT NULL DEFAULT 0,
                app_bindings_json         TEXT NOT NULL DEFAULT '[]',
                theme_settings_json       TEXT,
                sync_enabled              INTEGER NOT NULL DEFAULT 1,
                server_rev                INTEGER NOT NULL DEFAULT 0,
                field_timestamps_json     TEXT NOT NULL DEFAULT '{}',
                extra_fields_json         TEXT NOT NULL DEFAULT '{}'
            );

            CREATE TABLE IF NOT EXISTS zones (
                id                         TEXT PRIMARY KEY,
                profile_id                 TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
                title                      TEXT NOT NULL,
                zone_description           TEXT NOT NULL DEFAULT '',
                tint                       TEXT NOT NULL DEFAULT 'neutral',
                surface_style              TEXT NOT NULL DEFAULT 'frosted_blur',
                background_color_hex       TEXT,
                foreground_color_hex       TEXT,
                dark_background_color_hex  TEXT,
                dark_foreground_color_hex  TEXT,
                color_preset_id            TEXT,
                appearance_json            TEXT,
                expanded_frame_json        TEXT NOT NULL,
                collapsed_frame_json       TEXT NOT NULL,
                is_minimized               INTEGER NOT NULL DEFAULT 0,
                minimized_card_ids_json    TEXT NOT NULL DEFAULT '[]',
                z_index                    INTEGER NOT NULL DEFAULT 0,
                server_rev                 INTEGER NOT NULL DEFAULT 0,
                field_timestamps_json      TEXT NOT NULL DEFAULT '{}',
                extra_fields_json          TEXT NOT NULL DEFAULT '{}',
                created_at_ms              INTEGER NOT NULL,
                updated_at_ms              INTEGER NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_zones_profile ON zones(profile_id);

            CREATE TABLE IF NOT EXISTS cards (
                id                          TEXT PRIMARY KEY,
                profile_id                  TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
                card_type                   TEXT NOT NULL,
                title                       TEXT NOT NULL,
                card_description            TEXT NOT NULL DEFAULT '',
                segments_json               TEXT NOT NULL DEFAULT '[]',
                label_mode                  TEXT NOT NULL DEFAULT 'text',
                show_title_on_card          INTEGER NOT NULL DEFAULT 1,
                symbol_name                 TEXT,
                image_asset_id              TEXT,
                terminal_directory          TEXT NOT NULL DEFAULT '',
                terminal_command            TEXT NOT NULL DEFAULT '',
                terminal_shell              TEXT,
                show_mini_terminal          INTEGER NOT NULL DEFAULT 0,
                browser_url                 TEXT NOT NULL DEFAULT 'https://google.com',
                browser_expanded_frame_json TEXT,
                presets_json                TEXT NOT NULL DEFAULT '[]',
                type_payload_json           TEXT NOT NULL DEFAULT '{}',
                background_color_hex        TEXT NOT NULL,
                foreground_color_hex        TEXT NOT NULL,
                dark_background_color_hex   TEXT,
                dark_foreground_color_hex   TEXT,
                color_preset_id             TEXT,
                appearance_json             TEXT,
                is_dedicated_visible        INTEGER NOT NULL DEFAULT 1,
                has_been_displayed          INTEGER NOT NULL DEFAULT 1,
                frame_json                  TEXT NOT NULL,
                z_index                     INTEGER NOT NULL DEFAULT 0,
                sync_mode                   TEXT NOT NULL DEFAULT 'synced',
                server_rev                  INTEGER NOT NULL DEFAULT 0,
                field_timestamps_json       TEXT NOT NULL DEFAULT '{}',
                extra_fields_json           TEXT NOT NULL DEFAULT '{}',
                created_at_ms               INTEGER NOT NULL,
                updated_at_ms               INTEGER NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_cards_profile ON cards(profile_id);
            CREATE INDEX IF NOT EXISTS idx_cards_asset ON cards(image_asset_id) WHERE image_asset_id IS NOT NULL;

            CREATE TABLE IF NOT EXISTS custom_themes (
                id                    TEXT PRIMARY KEY,
                name                  TEXT NOT NULL,
                payload_json          TEXT NOT NULL,
                server_rev            INTEGER NOT NULL DEFAULT 0,
                field_timestamps_json TEXT NOT NULL DEFAULT '{}',
                created_at_ms         INTEGER NOT NULL,
                updated_at_ms         INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS portable_settings (
                singleton_id           INTEGER PRIMARY KEY CHECK (singleton_id = 1),
                payload_json           TEXT NOT NULL,
                sync_active_appearance INTEGER NOT NULL DEFAULT 0,
                server_rev             INTEGER NOT NULL DEFAULT 0,
                field_timestamps_json  TEXT NOT NULL DEFAULT '{}',
                updated_at_ms          INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS local_device_state (
                singleton_id                      INTEGER PRIMARY KEY CHECK (singleton_id = 1),
                device_id                         TEXT NOT NULL,
                owner_user_id                     TEXT,
                shortcuts_by_os_json              TEXT NOT NULL,
                shortcut_local_override           INTEGER NOT NULL DEFAULT 0,
                launch_at_login                   INTEGER NOT NULL DEFAULT 0,
                show_in_dock_or_taskbar           INTEGER NOT NULL DEFAULT 0,
                auto_paste_enabled                INTEGER NOT NULL DEFAULT 1,
                default_terminal_shell            TEXT,
                terminal_ctrl_c_copies_selected   INTEGER NOT NULL DEFAULT 1,
                last_selected_profile_id          TEXT,
                hold_to_peek_enabled              INTEGER NOT NULL DEFAULT 1,
                hold_to_peek_ms                   INTEGER NOT NULL DEFAULT 550,
                peek_shortcuts_by_os_json         TEXT NOT NULL DEFAULT '{}',
                auto_switch_profiles              INTEGER NOT NULL DEFAULT 1,
                restore_pins_on_launch            INTEGER NOT NULL DEFAULT 1,
                custom_cli_agents_json            TEXT NOT NULL DEFAULT '[]',
                has_completed_onboarding          INTEGER NOT NULL DEFAULT 0,
                developer_mode                    INTEGER NOT NULL DEFAULT 0,
                sync_cursor                       INTEGER NOT NULL DEFAULT 0,
                last_synced_at_ms                 INTEGER,
                cached_tier                       TEXT NOT NULL DEFAULT 'free',
                cached_pro_unlocked               INTEGER NOT NULL DEFAULT 0,
                cached_entitlement_status         TEXT NOT NULL DEFAULT 'inactive',
                cached_entitlement_source         TEXT NOT NULL DEFAULT 'none',
                cached_billing_interval           TEXT,
                cached_cancel_at_period_end       INTEGER NOT NULL DEFAULT 0,
                cached_period_end_ms              INTEGER,
                cached_archive_until_ms           INTEGER
            );

            CREATE TABLE IF NOT EXISTS card_local_overrides (
                card_id                        TEXT PRIMARY KEY REFERENCES cards(id) ON DELETE CASCADE,
                terminal_directory_override    TEXT,
                terminal_shell_override        TEXT,
                bookmarks_by_key_json          TEXT NOT NULL DEFAULT '{}',
                last_placeholder_values_json   TEXT NOT NULL DEFAULT '{}',
                recent_placeholder_values_json TEXT NOT NULL DEFAULT '{}',
                pinned_state_json              TEXT
            );

            CREATE TABLE IF NOT EXISTS card_drafts (
                card_id          TEXT PRIMARY KEY REFERENCES cards(id) ON DELETE CASCADE,
                profile_id       TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
                unfinished_title TEXT,
                updated_at_ms    INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS sync_outbox (
                seq                 INTEGER PRIMARY KEY AUTOINCREMENT,
                mutation_id         TEXT NOT NULL UNIQUE,
                entity_type         TEXT NOT NULL,
                entity_id           TEXT NOT NULL,
                operation           TEXT NOT NULL,
                changed_fields_json TEXT NOT NULL,
                payload_json        TEXT NOT NULL,
                base_rev            INTEGER NOT NULL DEFAULT 0,
                client_ts_ms        INTEGER NOT NULL,
                retry_count         INTEGER NOT NULL DEFAULT 0,
                next_retry_at_ms    INTEGER NOT NULL DEFAULT 0
            );
            CREATE INDEX IF NOT EXISTS idx_outbox_retry ON sync_outbox(next_retry_at_ms, seq);
            CREATE INDEX IF NOT EXISTS idx_outbox_entity ON sync_outbox(entity_type, entity_id, seq DESC);

            CREATE TABLE IF NOT EXISTS card_revisions (
                id                 TEXT PRIMARY KEY,
                card_id            TEXT NOT NULL,
                profile_id         TEXT NOT NULL,
                actor_device_id    TEXT NOT NULL,
                actor_device_name  TEXT NOT NULL,
                revision_kind      TEXT NOT NULL,
                label              TEXT,
                is_pinned          INTEGER NOT NULL DEFAULT 0,
                summary            TEXT NOT NULL,
                content_hash       TEXT NOT NULL,
                snapshot_json      TEXT NOT NULL,
                conflict_dismissed INTEGER NOT NULL DEFAULT 0,
                synced_to_cloud    INTEGER NOT NULL DEFAULT 0,
                created_at_ms      INTEGER NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_revisions_card ON card_revisions(card_id, created_at_ms DESC);
            CREATE INDEX IF NOT EXISTS idx_revisions_conflict ON card_revisions(card_id, revision_kind, conflict_dismissed)
                WHERE revision_kind = 'conflict_backup' AND conflict_dismissed = 0;

            CREATE TABLE IF NOT EXISTS trash_items (
                id                TEXT PRIMARY KEY,
                item_type         TEXT NOT NULL,
                profile_id        TEXT NOT NULL,
                title             TEXT NOT NULL,
                card_type         TEXT,
                snapshot_json     TEXT NOT NULL,
                deleted_by_device TEXT NOT NULL,
                deleted_at_ms     INTEGER NOT NULL,
                expires_at_ms     INTEGER NOT NULL,
                synced_to_cloud   INTEGER NOT NULL DEFAULT 0
            );
            CREATE INDEX IF NOT EXISTS idx_trash_profile ON trash_items(profile_id, deleted_at_ms DESC);
            CREATE INDEX IF NOT EXISTS idx_trash_expires ON trash_items(expires_at_ms);

            CREATE TABLE IF NOT EXISTS workspace_activity (
                id                TEXT PRIMARY KEY,
                profile_id        TEXT NOT NULL,
                actor_device_name TEXT NOT NULL,
                event_type        TEXT NOT NULL,
                target_card_id    TEXT,
                target_title      TEXT NOT NULL,
                created_at_ms     INTEGER NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_activity_profile ON workspace_activity(profile_id, created_at_ms DESC);
            """)
            try db.setUserVersion(Self.currentSchemaVersion)
        }
    }

    private func ensureDevV1ExtensionsExist() throws {
        try db.executeRaw("""
            CREATE INDEX IF NOT EXISTS idx_outbox_entity ON sync_outbox(entity_type, entity_id, seq DESC);
            CREATE TABLE IF NOT EXISTS zones (
                id                         TEXT PRIMARY KEY,
                profile_id                 TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
                title                      TEXT NOT NULL,
                zone_description           TEXT NOT NULL DEFAULT '',
                tint                       TEXT NOT NULL DEFAULT 'neutral',
                surface_style              TEXT NOT NULL DEFAULT 'frosted_blur',
                background_color_hex       TEXT,
                foreground_color_hex       TEXT,
                dark_background_color_hex  TEXT,
                dark_foreground_color_hex  TEXT,
                color_preset_id            TEXT,
                appearance_json            TEXT,
                expanded_frame_json        TEXT NOT NULL,
                collapsed_frame_json       TEXT NOT NULL,
                is_minimized               INTEGER NOT NULL DEFAULT 0,
                minimized_card_ids_json    TEXT NOT NULL DEFAULT '[]',
                z_index                    INTEGER NOT NULL DEFAULT 0,
                server_rev                 INTEGER NOT NULL DEFAULT 0,
                field_timestamps_json      TEXT NOT NULL DEFAULT '{}',
                extra_fields_json          TEXT NOT NULL DEFAULT '{}',
                created_at_ms              INTEGER NOT NULL,
                updated_at_ms              INTEGER NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_zones_profile ON zones(profile_id);
            """)
        var cachedColumnsByTable: [String: Set<String>] = [:]
        func ensureColumn(_ table: String, _ column: String, _ definition: String) throws {
            let cols: Set<String>
            if let hit = cachedColumnsByTable[table] {
                cols = hit
            } else {
                let queried: [String] = try db.query("PRAGMA table_info(\(table));", cacheStatement: false) { stmt in
                    SQLiteDatabase.columnString(stmt, index: 1) ?? ""
                }
                cols = Set(queried)
                cachedColumnsByTable[table] = cols
            }
            guard !cols.contains(column) else { return }
            try db.executeRaw("ALTER TABLE \(table) ADD COLUMN \(column) \(definition);")
            cachedColumnsByTable[table]?.insert(column)
        }

        try ensureColumn("profiles", "app_bindings_json", "TEXT NOT NULL DEFAULT '[]'")
        try ensureColumn("profiles", "theme_settings_json", "TEXT")
        try ensureColumn("zones", "tint", "TEXT NOT NULL DEFAULT 'neutral'")
        try ensureColumn("zones", "zone_description", "TEXT NOT NULL DEFAULT ''")
        try ensureColumn("zones", "surface_style", "TEXT NOT NULL DEFAULT 'frosted_blur'")
        try ensureColumn("zones", "background_color_hex", "TEXT")
        try ensureColumn("zones", "foreground_color_hex", "TEXT")
        try ensureColumn("zones", "dark_background_color_hex", "TEXT")
        try ensureColumn("zones", "dark_foreground_color_hex", "TEXT")
        try ensureColumn("zones", "color_preset_id", "TEXT")
        try ensureColumn("zones", "appearance_json", "TEXT")
        try ensureColumn("zones", "extra_fields_json", "TEXT NOT NULL DEFAULT '{}'")
        try ensureColumn("zones", "is_minimized", "INTEGER NOT NULL DEFAULT 0")
        try ensureColumn("zones", "minimized_card_ids_json", "TEXT NOT NULL DEFAULT '[]'")
        try ensureColumn("cards", "presets_json", "TEXT NOT NULL DEFAULT '[]'")
        try ensureColumn("cards", "type_payload_json", "TEXT NOT NULL DEFAULT '{}'")
        try ensureColumn("cards", "dark_background_color_hex", "TEXT")
        try ensureColumn("cards", "dark_foreground_color_hex", "TEXT")
        try ensureColumn("cards", "appearance_json", "TEXT")
        try ensureColumn("local_device_state", "hold_to_peek_enabled", "INTEGER NOT NULL DEFAULT 1")
        try ensureColumn("local_device_state", "hold_to_peek_ms", "INTEGER NOT NULL DEFAULT 550")
        try ensureColumn("local_device_state", "peek_shortcuts_by_os_json", "TEXT NOT NULL DEFAULT '{}'")
        try ensureColumn("local_device_state", "auto_switch_profiles", "INTEGER NOT NULL DEFAULT 1")
        try ensureColumn("local_device_state", "restore_pins_on_launch", "INTEGER NOT NULL DEFAULT 1")
        try ensureColumn("local_device_state", "custom_cli_agents_json", "TEXT NOT NULL DEFAULT '[]'")
        try ensureColumn("local_device_state", "has_completed_onboarding", "INTEGER NOT NULL DEFAULT 0")
        try ensureColumn("local_device_state", "developer_mode", "INTEGER NOT NULL DEFAULT 0")
        try ensureColumn("local_device_state", "cached_tier", "TEXT NOT NULL DEFAULT 'free'")
        try ensureColumn("local_device_state", "cached_pro_unlocked", "INTEGER NOT NULL DEFAULT 0")
        try ensureColumn("local_device_state", "cached_billing_interval", "TEXT")
        try ensureColumn("local_device_state", "cached_cancel_at_period_end", "INTEGER NOT NULL DEFAULT 0")
        try ensureColumn("card_local_overrides", "bookmarks_by_key_json", "TEXT NOT NULL DEFAULT '{}'")
        try ensureColumn("card_local_overrides", "last_placeholder_values_json", "TEXT NOT NULL DEFAULT '{}'")
        try ensureColumn("card_local_overrides", "recent_placeholder_values_json", "TEXT NOT NULL DEFAULT '{}'")
        try ensureColumn("card_local_overrides", "pinned_state_json", "TEXT")
    }

    // MARK: - Boot Load (Hot Tables Only — Never Loads Revisions or Trash into RAM!)

    public func isEmptyDatabase() throws -> Bool {
        let count: Int64 = try db.queryScalar("SELECT COUNT(*) FROM profiles;") { stmt in
            sqlite3_column_int64(stmt, 0)
        } ?? 0
        return count == 0
    }

    public func loadActiveState() throws -> LoadedSQLiteState {
        var profileSyncMeta: [UUID: SyncEntityMeta] = [:]
        let profiles: [Profile] = try db.query("""
            SELECT id, name, created_at_ms, creation_order, master_list_frame_json, master_list_scroll_offset,
                   app_bindings_json, theme_settings_json, sync_enabled, server_rev, field_timestamps_json
            FROM profiles
            ORDER BY creation_order ASC;
            """) { stmt in
            let idStr = SQLiteDatabase.columnString(stmt, index: 0) ?? UUID().uuidString
            let id = UUID(uuidString: idStr) ?? UUID()
            let name = SQLiteDatabase.columnString(stmt, index: 1) ?? "Personal"
            let createdMs = SQLiteDatabase.columnInt64(stmt, index: 2) ?? Self.nowMs()
            let order = Int(SQLiteDatabase.columnInt64(stmt, index: 3) ?? 0)
            let frameJSON = SQLiteDatabase.columnString(stmt, index: 4) ?? "{}"
            let scrollOffset = SQLiteDatabase.columnDouble(stmt, index: 5) ?? 0
            let appBindingsJSON = SQLiteDatabase.columnString(stmt, index: 6) ?? "[]"
            let themeSettingsJSON = SQLiteDatabase.columnString(stmt, index: 7)
            let syncEnabled = SQLiteDatabase.columnBool(stmt, index: 8)
            let serverRev = SQLiteDatabase.columnInt64(stmt, index: 9) ?? 0
            let fieldTsJSON = SQLiteDatabase.columnString(stmt, index: 10) ?? "{}"

            let frame = (try? decodeJSON(StoredRect.self, from: frameJSON))
                ?? StoredRect(x: 920, y: 48, width: 320, height: 520)
            let appBindings: [AppBindingRule] = (appBindingsJSON == "[]" || appBindingsJSON.isEmpty)
                ? []
                : ((try? decodeJSON([AppBindingRule].self, from: appBindingsJSON)) ?? [])
            let themeSettings: ProfileThemeSettings? = {
                guard let raw = themeSettingsJSON, !raw.isEmpty else { return nil }
                return try? decodeJSON(ProfileThemeSettings.self, from: raw)
            }()
            let fieldTs: [String: Int64] = (fieldTsJSON == "{}" || fieldTsJSON.isEmpty)
                ? [:]
                : ((try? decodeJSON([String: Int64].self, from: fieldTsJSON)) ?? [:])
            profileSyncMeta[id] = SyncEntityMeta(syncEnabled: syncEnabled, serverRev: serverRev, fieldTimestampsMs: fieldTs)

            return Profile(
                id: id,
                name: name,
                createdAt: Self.date(fromMs: createdMs),
                creationOrder: order,
                masterListFrame: frame,
                masterListScrollOffset: scrollOffset,
                appBindings: appBindings,
                themeSettings: themeSettings
            )
        }

        var zoneSyncMeta: [UUID: SyncEntityMeta] = [:]
        let zones: [SpatialZone] = try db.query("""
            SELECT id, profile_id, title, tint, expanded_frame_json, collapsed_frame_json,
                   is_minimized, minimized_card_ids_json, z_index, server_rev, field_timestamps_json, created_at_ms, updated_at_ms,
                   zone_description, surface_style, background_color_hex, foreground_color_hex,
                   dark_background_color_hex, dark_foreground_color_hex, color_preset_id, appearance_json
            FROM zones
            ORDER BY z_index ASC, created_at_ms ASC;
            """) { stmt in
            let id = UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 0) ?? "") ?? UUID()
            let profileId = UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 1) ?? "") ?? UUID()
            let title = SQLiteDatabase.columnString(stmt, index: 2) ?? "Zone"
            let tint = SpatialZoneTint(rawValue: SQLiteDatabase.columnString(stmt, index: 3) ?? "neutral") ?? .neutral
            let expandedFrame = SQLiteDatabase.columnString(stmt, index: 4).flatMap { try? decodeJSON(StoredRect.self, from: $0) }
                ?? StoredRect(x: 60, y: 80, width: Double(SpatialZone.defaultExpandedSize.width), height: Double(SpatialZone.defaultExpandedSize.height))
            let collapsedFrame = SQLiteDatabase.columnString(stmt, index: 5).flatMap { try? decodeJSON(StoredRect.self, from: $0) }
                ?? StoredRect(x: expandedFrame.x, y: expandedFrame.y, width: Double(SpatialZone.defaultCollapsedSize.width), height: Double(SpatialZone.defaultCollapsedSize.height))
            let isMinimized = SQLiteDatabase.columnBool(stmt, index: 6)
            let minCardsJSON = SQLiteDatabase.columnString(stmt, index: 7) ?? "[]"
            let minimizedCardIds: [UUID] = (minCardsJSON == "[]" || minCardsJSON.isEmpty)
                ? []
                : ((try? decodeJSON([UUID].self, from: minCardsJSON)) ?? [])
            let zIndex = Int(SQLiteDatabase.columnInt64(stmt, index: 8) ?? 0)
            let serverRev = SQLiteDatabase.columnInt64(stmt, index: 9) ?? 0
            let rawFieldTs = SQLiteDatabase.columnString(stmt, index: 10)
            let fieldTs: [String: Int64] = (rawFieldTs == nil || rawFieldTs == "{}")
                ? [:]
                : (rawFieldTs.flatMap { try? decodeJSON([String: Int64].self, from: $0) } ?? [:])
            let createdMs = SQLiteDatabase.columnInt64(stmt, index: 11) ?? Self.nowMs()
            let updatedMs = SQLiteDatabase.columnInt64(stmt, index: 12) ?? createdMs
            let zoneDescription = SQLiteDatabase.columnString(stmt, index: 13) ?? ""
            let surfaceStyle = SpatialZoneSurfaceStyle(rawValue: SQLiteDatabase.columnString(stmt, index: 14) ?? "frosted_blur") ?? .frostedBlur
            let bgHex = SQLiteDatabase.columnString(stmt, index: 15)
            let fgHex = SQLiteDatabase.columnString(stmt, index: 16)
            let darkBgHex = SQLiteDatabase.columnString(stmt, index: 17)
            let darkFgHex = SQLiteDatabase.columnString(stmt, index: 18)
            let colorPresetId = SQLiteDatabase.columnString(stmt, index: 19)
            let appearance = SQLiteDatabase.columnString(stmt, index: 20).flatMap { try? decodeJSON(ElementAppearanceConfig.self, from: $0) }

            zoneSyncMeta[id] = SyncEntityMeta(syncEnabled: true, serverRev: serverRev, fieldTimestampsMs: fieldTs)

            return SpatialZone(
                id: id,
                profileId: profileId,
                title: title,
                zoneDescription: zoneDescription,
                tint: tint,
                surfaceStyle: surfaceStyle,
                backgroundColorHex: bgHex,
                foregroundColorHex: fgHex,
                darkBackgroundColorHex: darkBgHex,
                darkForegroundColorHex: darkFgHex,
                colorPresetId: colorPresetId,
                appearance: appearance,
                expandedFrame: expandedFrame,
                collapsedFrame: collapsedFrame,
                isMinimized: isMinimized,
                minimizedCardIds: minimizedCardIds,
                zIndex: zIndex,
                createdAt: Self.date(fromMs: createdMs),
                updatedAt: Self.date(fromMs: updatedMs)
            )
        }

        var cardSyncMeta: [UUID: SyncEntityMeta] = [:]
        let cards: [Card] = try db.query("""
            SELECT id, profile_id, card_type, title, card_description, segments_json,
                   label_mode, show_title_on_card, symbol_name, image_asset_id,
                   terminal_directory, terminal_command, terminal_shell, show_mini_terminal,
                   browser_url, browser_expanded_frame_json, presets_json, type_payload_json,
                   background_color_hex, foreground_color_hex, color_preset_id,
                   is_dedicated_visible, has_been_displayed, frame_json, z_index,
                   sync_mode, server_rev, field_timestamps_json, created_at_ms, updated_at_ms,
                   dark_background_color_hex, dark_foreground_color_hex, appearance_json
            FROM cards;
            """) { stmt in
            let id = UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 0) ?? "") ?? UUID()
            let profileId = UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 1) ?? "") ?? UUID()
            let cardType = CardType(rawValue: SQLiteDatabase.columnString(stmt, index: 2) ?? "snippet") ?? .snippet
            let title = SQLiteDatabase.columnString(stmt, index: 3) ?? cardType.defaultTitle
            let desc = SQLiteDatabase.columnString(stmt, index: 4) ?? ""
            let segJSON = SQLiteDatabase.columnString(stmt, index: 5) ?? "[]"
            let segments: [ContentSegment] = (segJSON == "[]" || segJSON.isEmpty)
                ? []
                : ((try? decodeJSON([ContentSegment].self, from: segJSON)) ?? [])
            let labelMode = LabelMode(rawValue: SQLiteDatabase.columnString(stmt, index: 6) ?? "text") ?? .text
            let showTitle = SQLiteDatabase.columnBool(stmt, index: 7)
            let symbolName = SQLiteDatabase.columnString(stmt, index: 8)
            let rawAssetId = SQLiteDatabase.columnString(stmt, index: 9)
            let assetId = rawAssetId.flatMap { ImageAssetStore.isValidAssetId($0) ? $0 : nil }
            let termDir = SQLiteDatabase.columnString(stmt, index: 10) ?? ""
            let termCmd = SQLiteDatabase.columnString(stmt, index: 11) ?? ""
            let termShell = SQLiteDatabase.columnString(stmt, index: 12)
            let showMiniTerm = SQLiteDatabase.columnBool(stmt, index: 13)
            let browserURL = SQLiteDatabase.columnString(stmt, index: 14) ?? "https://google.com"
            let browserFrame = SQLiteDatabase.columnString(stmt, index: 15).flatMap { try? decodeJSON(StoredRect.self, from: $0) }
            let presetsJSON = SQLiteDatabase.columnString(stmt, index: 16) ?? "[]"
            let presets: [CardPlaceholderPreset] = (presetsJSON == "[]" || presetsJSON.isEmpty)
                ? []
                : ((try? decodeJSON([CardPlaceholderPreset].self, from: presetsJSON)) ?? [])
            let payloadJSON = SQLiteDatabase.columnString(stmt, index: 17) ?? "{}"
            let typePayload: CardPayload = (payloadJSON == "{}" || payloadJSON.isEmpty)
                ? CardPayload.defaultPayload(for: cardType)
                : CardPayload.decode(for: cardType, from: Data(payloadJSON.utf8), using: decoder)
            let bgHex = SQLiteDatabase.columnString(stmt, index: 18) ?? ColorPalette.porcelain.backgroundHex
            let fgHex = SQLiteDatabase.columnString(stmt, index: 19) ?? ColorPalette.porcelain.foregroundHex
            let colorPreset = SQLiteDatabase.columnString(stmt, index: 20)
            let isDedicated = SQLiteDatabase.columnBool(stmt, index: 21)
            let hasDisplayed = SQLiteDatabase.columnBool(stmt, index: 22)
            let frame = SQLiteDatabase.columnString(stmt, index: 23).flatMap { try? decodeJSON(StoredRect.self, from: $0) }
                ?? StoredRect(x: 48, y: 48, width: 240, height: 144)
            let zIndex = Int(SQLiteDatabase.columnInt64(stmt, index: 24) ?? 0)
            let syncModeStr = SQLiteDatabase.columnString(stmt, index: 25) ?? CardSyncMode.synced.rawValue
            let serverRev = SQLiteDatabase.columnInt64(stmt, index: 26) ?? 0
            let rawFieldTs = SQLiteDatabase.columnString(stmt, index: 27)
            let fieldTs: [String: Int64] = (rawFieldTs == nil || rawFieldTs == "{}")
                ? [:]
                : (rawFieldTs.flatMap { try? decodeJSON([String: Int64].self, from: $0) } ?? [:])
            let createdMs = SQLiteDatabase.columnInt64(stmt, index: 28) ?? Self.nowMs()
            let updatedMs = SQLiteDatabase.columnInt64(stmt, index: 29) ?? createdMs
            let darkBgHex = SQLiteDatabase.columnString(stmt, index: 30)
            let darkFgHex = SQLiteDatabase.columnString(stmt, index: 31)
            let appearance = SQLiteDatabase.columnString(stmt, index: 32).flatMap { try? decodeJSON(ElementAppearanceConfig.self, from: $0) }

            cardSyncMeta[id] = SyncEntityMeta(
                syncEnabled: syncModeStr != CardSyncMode.localOnly.rawValue,
                serverRev: serverRev,
                fieldTimestampsMs: fieldTs
            )

            return Card(
                id: id,
                profileId: profileId,
                cardType: cardType,
                title: title,
                cardDescription: desc,
                segments: segments,
                labelMode: labelMode,
                showTitleOnCard: showTitle,
                symbolName: symbolName,
                imageAssetId: assetId,
                terminalDirectory: termDir,
                terminalCommand: termCmd,
                terminalShell: termShell,
                showMiniTerminalOnCard: showMiniTerm,
                browserURL: browserURL,
                browserExpandedFrame: browserFrame,
                backgroundColorHex: bgHex,
                foregroundColorHex: fgHex,
                darkBackgroundColorHex: darkBgHex,
                darkForegroundColorHex: darkFgHex,
                colorPresetId: colorPreset,
                appearance: appearance,
                isDedicatedVisible: isDedicated,
                hasBeenDisplayedOnCanvas: hasDisplayed,
                frame: frame,
                zIndex: zIndex,
                presets: presets,
                typePayload: typePayload,
                createdAt: Self.date(fromMs: createdMs),
                updatedAt: Self.date(fromMs: updatedMs)
            )
        }

        var customThemeSyncMeta: [String: SyncEntityMeta] = [:]
        let customThemes: [CustomTheme] = try db.query("""
            SELECT id, payload_json, server_rev, field_timestamps_json
            FROM custom_themes
            ORDER BY created_at_ms ASC;
            """) { stmt -> CustomTheme? in
            let id = SQLiteDatabase.columnString(stmt, index: 0) ?? ""
            let payloadJSON = SQLiteDatabase.columnString(stmt, index: 1) ?? "{}"
            let serverRev = SQLiteDatabase.columnInt64(stmt, index: 2) ?? 0
            let rawFieldTs = SQLiteDatabase.columnString(stmt, index: 3)
            let fieldTs: [String: Int64] = (rawFieldTs == nil || rawFieldTs == "{}")
                ? [:]
                : (rawFieldTs.flatMap { try? decodeJSON([String: Int64].self, from: $0) } ?? [:])
            guard let decoded = try? decodeJSON(CustomTheme.self, from: payloadJSON) else {
                return nil
            }
            customThemeSyncMeta[id] = SyncEntityMeta(syncEnabled: true, serverRev: serverRev, fieldTimestampsMs: fieldTs)
            return decoded
        }.compactMap { $0 }

        var portableSettings = PortableSettings()
        var syncActiveAppearance = false
        var portableSettingsSyncMeta = SyncEntityMeta()
        let portableRow: (PortableSettings, Bool, SyncEntityMeta)? = try db.queryScalar("""
            SELECT payload_json, sync_active_appearance, server_rev, field_timestamps_json
            FROM portable_settings WHERE singleton_id = 1;
            """) { stmt in
            let payloadJSON = SQLiteDatabase.columnString(stmt, index: 0) ?? "{}"
            let syncApp = SQLiteDatabase.columnBool(stmt, index: 1)
            let rev = SQLiteDatabase.columnInt64(stmt, index: 2) ?? 0
            let fieldTs = SQLiteDatabase.columnString(stmt, index: 3).flatMap { try? decodeJSON([String: Int64].self, from: $0) } ?? [:]
            let decoded = (try? decodeJSON(PortableSettings.self, from: payloadJSON)) ?? PortableSettings()
            return (decoded, syncApp, SyncEntityMeta(syncEnabled: true, serverRev: rev, fieldTimestampsMs: fieldTs))
        }
        if let row = portableRow {
            portableSettings = row.0
            syncActiveAppearance = row.1
            portableSettingsSyncMeta = row.2
        }
        portableSettings.customThemes = customThemes

        var overridesMap: [String: CardLocalOverride] = [:]
        let overrideRows: [(String, CardLocalOverride)] = try db.query("""
            SELECT card_id, terminal_directory_override, terminal_shell_override,
                   bookmarks_by_key_json, last_placeholder_values_json, recent_placeholder_values_json, pinned_state_json
            FROM card_local_overrides;
            """) { stmt in
            let cardId = SQLiteDatabase.columnString(stmt, index: 0) ?? ""
            let dir = SQLiteDatabase.columnString(stmt, index: 1)
            let shell = SQLiteDatabase.columnString(stmt, index: 2)
            let bmJSON = SQLiteDatabase.columnString(stmt, index: 3) ?? "{}"
            let lastJSON = SQLiteDatabase.columnString(stmt, index: 4) ?? "{}"
            let recentJSON = SQLiteDatabase.columnString(stmt, index: 5) ?? "{}"
            let pinnedJSON = SQLiteDatabase.columnString(stmt, index: 6)
            let bookmarks: [String: String] = (bmJSON == "{}" || bmJSON.isEmpty)
                ? [:]
                : ((try? decodeJSON([String: String].self, from: bmJSON)) ?? [:])
            let lastVals: [String: String] = (lastJSON == "{}" || lastJSON.isEmpty)
                ? [:]
                : ((try? decodeJSON([String: String].self, from: lastJSON)) ?? [:])
            let recentVals: [String: [String]] = (recentJSON == "{}" || recentJSON.isEmpty)
                ? [:]
                : ((try? decodeJSON([String: [String]].self, from: recentJSON)) ?? [:])
            let pinnedState = pinnedJSON.flatMap { try? decodeJSON(PinnedCardLocalState.self, from: $0) }
            return (cardId, CardLocalOverride(
                terminalDirectoryOverride: dir,
                terminalShellOverride: shell,
                bookmarksByKey: bookmarks,
                lastPlaceholderValues: lastVals,
                recentPlaceholderValues: recentVals,
                pinnedState: pinnedState
            ))
        }
        for (cardId, overrideVal) in overrideRows where !overrideVal.isEmpty {
            overridesMap[cardId] = overrideVal
        }

        let drafts: [CardDraft] = try db.query("""
            SELECT card_id, profile_id, unfinished_title, updated_at_ms
            FROM card_drafts;
            """) { stmt in
            let cardId = UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 0) ?? "") ?? UUID()
            let profileId = UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 1) ?? "") ?? UUID()
            let title = SQLiteDatabase.columnString(stmt, index: 2)
            let updatedMs = SQLiteDatabase.columnInt64(stmt, index: 3) ?? Self.nowMs()
            return CardDraft(cardId: cardId, profileId: profileId, unfinishedTitle: title, updatedAt: Self.date(fromMs: updatedMs))
        }

        var localSettings = LocalDeviceSettings(cardLocalOverrides: overridesMap, drafts: drafts)
        var syncMetadata = LocalSyncDeviceMetadata(syncActiveAppearance: syncActiveAppearance)

        let localDeviceRow: (LocalDeviceSettings, LocalSyncDeviceMetadata)? = try db.queryScalar("""
            SELECT device_id, owner_user_id, shortcuts_by_os_json, shortcut_local_override,
                   launch_at_login, show_in_dock_or_taskbar, auto_paste_enabled,
                   default_terminal_shell, terminal_ctrl_c_copies_selected, last_selected_profile_id,
                   hold_to_peek_enabled, hold_to_peek_ms, peek_shortcuts_by_os_json,
                   auto_switch_profiles, restore_pins_on_launch, custom_cli_agents_json, has_completed_onboarding,
                   sync_cursor, last_synced_at_ms, cached_tier, cached_pro_unlocked,
                   cached_entitlement_status, cached_entitlement_source,
                   cached_billing_interval, cached_cancel_at_period_end,
                   cached_period_end_ms, cached_archive_until_ms,
                   developer_mode
            FROM local_device_state WHERE singleton_id = 1;
            """) { stmt in
            let deviceId = SQLiteDatabase.columnString(stmt, index: 0) ?? UUID().uuidString
            let ownerUserId = SQLiteDatabase.columnString(stmt, index: 1)
            let shortcutsJSON = SQLiteDatabase.columnString(stmt, index: 2) ?? "{}"
            let shortcuts = (try? decodeJSON(ShortcutsByOS.self, from: shortcutsJSON)) ?? ShortcutsByOS()
            let shortcutOverride = SQLiteDatabase.columnBool(stmt, index: 3)
            let launchAtLogin = SQLiteDatabase.columnBool(stmt, index: 4)
            let showInDock = SQLiteDatabase.columnBool(stmt, index: 5)
            let autoPaste = SQLiteDatabase.columnBool(stmt, index: 6)
            let defaultShell = SQLiteDatabase.columnString(stmt, index: 7)
            let ctrlCCopies = SQLiteDatabase.columnBool(stmt, index: 8)
            let lastProfileId = SQLiteDatabase.columnString(stmt, index: 9).flatMap(UUID.init(uuidString:))
            let holdToPeekEnabled = SQLiteDatabase.columnBool(stmt, index: 10)
            let holdToPeekMs = Int(SQLiteDatabase.columnInt64(stmt, index: 11) ?? 550)
            let peekShortcutsJSON = SQLiteDatabase.columnString(stmt, index: 12) ?? "{}"
            let peekShortcuts = (try? decodeJSON(ShortcutsByOS.self, from: peekShortcutsJSON)) ?? ShortcutsByOS(macos: nil, windows: nil)
            let autoSwitchProfiles = SQLiteDatabase.columnBool(stmt, index: 13)
            let restorePinsOnLaunch = SQLiteDatabase.columnBool(stmt, index: 14)
            let customCLIsJSON = SQLiteDatabase.columnString(stmt, index: 15) ?? "[]"
            let customCLIs: [CustomCLIAgentProfile] = (customCLIsJSON == "[]" || customCLIsJSON.isEmpty)
                ? []
                : ((try? decodeJSON([CustomCLIAgentProfile].self, from: customCLIsJSON)) ?? [])
            let hasCompletedOnboarding = SQLiteDatabase.columnBool(stmt, index: 16)
            let syncCursor = SQLiteDatabase.columnInt64(stmt, index: 17) ?? 0
            let lastSyncedMs = SQLiteDatabase.columnInt64(stmt, index: 18)
            let _ = SQLiteDatabase.columnString(stmt, index: 19) // cached_tier (derived live on boot)
            let proUnlocked = SQLiteDatabase.columnBool(stmt, index: 20)
            let entStatus = EntitlementStatus(rawValue: SQLiteDatabase.columnString(stmt, index: 21) ?? "inactive") ?? .inactive
            let entSource = EntitlementSource(rawValue: SQLiteDatabase.columnString(stmt, index: 22) ?? "none") ?? .none
            let billingInterval = SQLiteDatabase.columnString(stmt, index: 23).flatMap(BillingInterval.init(rawValue:))
            let cancelAtPeriodEnd = SQLiteDatabase.columnBool(stmt, index: 24)
            let periodEndMs = SQLiteDatabase.columnInt64(stmt, index: 25)
            let archiveUntilMs = SQLiteDatabase.columnInt64(stmt, index: 26)
            let developerMode = SQLiteDatabase.columnBool(stmt, index: 27)

            let local = LocalDeviceSettings(
                schemaVersion: LocalDeviceSettings.currentSchemaVersion,
                shortcutsByOS: shortcuts,
                launchAtLogin: launchAtLogin,
                showInDockOrTaskbar: showInDock,
                autoPasteEnabled: autoPaste,
                defaultTerminalShell: defaultShell,
                terminalCtrlCCopiesWhenSelected: ctrlCCopies,
                lastSelectedProfileId: lastProfileId,
                holdToPeekEnabled: holdToPeekEnabled,
                holdToPeekMs: min(max(holdToPeekMs, 350), 1000),
                peekShortcutsByOS: peekShortcuts,
                autoSwitchProfiles: autoSwitchProfiles,
                restorePinsOnLaunch: restorePinsOnLaunch,
                customCLIAgents: customCLIs,
                hasCompletedOnboarding: hasCompletedOnboarding,
                developerMode: developerMode,
                cardLocalOverrides: overridesMap,
                drafts: drafts
            )
            let meta = LocalSyncDeviceMetadata(
                deviceId: deviceId,
                ownerUserId: ownerUserId,
                syncActiveAppearance: syncActiveAppearance,
                shortcutLocalOverride: shortcutOverride,
                syncCursor: syncCursor,
                lastSyncedAtMs: lastSyncedMs,
                entitlement: EntitlementState(
                    // Derive live `tier` from `proUnlockedPermanently` + `currentPeriodEnd > now` so an
                    // offline-expired Cloud Sync subscription never retains a stale `.cloudSync` tier on boot.
                    tier: nil,
                    proUnlockedPermanently: proUnlocked,
                    source: entSource,
                    status: entStatus,
                    billingInterval: billingInterval,
                    cancelAtPeriodEnd: cancelAtPeriodEnd,
                    currentPeriodEnd: periodEndMs.map(Self.date(fromMs:)),
                    cloudArchiveUntil: archiveUntilMs.map(Self.date(fromMs:))
                )
            )
            return (local, meta)
        }
        if let row = localDeviceRow {
            localSettings = row.0
            syncMetadata = row.1
        }

        var appSettings = portableSettings.applying(to: AppSettings())
        appSettings.shortcut = localSettings.shortcutsByOS.macos ?? .defaultShortcut
        appSettings.launchAtLogin = localSettings.launchAtLogin
        appSettings.showInDock = localSettings.showInDockOrTaskbar
        appSettings.autoPasteEnabled = localSettings.autoPasteEnabled
        appSettings.lastSelectedProfileId = localSettings.lastSelectedProfileId ?? profiles.first?.id
        appSettings.holdToPeekEnabled = localSettings.holdToPeekEnabled
        appSettings.holdToPeekMs = localSettings.holdToPeekMs
        appSettings.peekShortcut = localSettings.peekShortcutsByOS.macos
        appSettings.autoSwitchProfiles = localSettings.autoSwitchProfiles
        appSettings.restorePinsOnLaunch = localSettings.restorePinsOnLaunch
        appSettings.hasCompletedOnboarding = localSettings.hasCompletedOnboarding
        appSettings.developerMode = localSettings.developerMode

        let snapshot = CanvasStoreSnapshot(
            schemaVersion: CanvasStoreSnapshot.currentSchemaVersion,
            profiles: profiles,
            zones: zones,
            cards: cards,
            drafts: drafts,
            settings: appSettings
        )

        return LoadedSQLiteState(
            snapshot: snapshot,
            localSettings: localSettings,
            syncMetadata: syncMetadata,
            profileSyncMeta: profileSyncMeta,
            zoneSyncMeta: zoneSyncMeta,
            cardSyncMeta: cardSyncMeta,
            customThemeSyncMeta: customThemeSyncMeta,
            portableSettingsSyncMeta: portableSettingsSyncMeta
        )
    }

    // MARK: - Atomic Granular Batch Commit

    public func applyBatch(_ batch: SQLiteWriteBatch) throws {
        guard !batch.isEmpty else { return }

        try db.inImmediateTransaction {
            if let portable = batch.fullReplacePortable {
                try replaceAllPortableRows(
                    portable,
                    profileMeta: batch.fullReplaceProfileSyncMeta ?? [:],
                    zoneMeta: batch.fullReplaceZoneSyncMeta ?? [:],
                    cardMeta: batch.fullReplaceCardSyncMeta ?? [:],
                    customThemeMeta: batch.fullReplaceCustomThemeSyncMeta ?? [:],
                    portableSettingsMeta: batch.fullReplacePortableSettingsSyncMeta ?? SyncEntityMeta(),
                    syncActiveAppearance: batch.syncMetadata?.syncActiveAppearance ?? false
                )
            }
            if let local = batch.fullReplaceLocal {
                try upsertLocalDeviceState(local: local, syncMeta: batch.syncMetadata)
                try replaceLocalOverridesAndDrafts(local)
            }

            // Granular upserts & deletes
            for (profile, meta) in batch.upsertProfiles {
                try upsertProfile(profile, meta: meta)
            }
            for profileId in batch.deleteProfileIds {
                try db.execute("DELETE FROM profiles WHERE id = ?;", bindings: [.text(profileId.uuidString)])
            }

            for (zone, meta) in batch.upsertZones {
                try upsertZone(zone, meta: meta)
            }
            for zoneId in batch.deleteZoneIds {
                try db.execute("DELETE FROM zones WHERE id = ?;", bindings: [.text(zoneId.uuidString)])
            }

            for (card, meta) in batch.upsertCards {
                try upsertCard(card, meta: meta)
            }
            for cardId in batch.deleteCardIds {
                try db.execute("DELETE FROM cards WHERE id = ?;", bindings: [.text(cardId.uuidString)])
            }

            for (theme, meta) in batch.upsertCustomThemes {
                try upsertCustomTheme(theme, meta: meta)
            }
            for themeId in batch.deleteCustomThemeIds {
                try db.execute("DELETE FROM custom_themes WHERE id = ?;", bindings: [.text(themeId)])
            }

            if let ps = batch.portableSettings {
                try upsertPortableSettings(ps.settings, syncActiveAppearance: ps.syncActiveAppearance, meta: ps.meta)
            }
            if let local = batch.localSettings {
                try upsertLocalDeviceState(local: local, syncMeta: batch.syncMetadata)
            } else if let syncMeta = batch.syncMetadata {
                try updateSyncDeviceMetadataOnly(syncMeta)
            }

            for (cardId, overrideVal) in batch.upsertOverrides {
                if overrideVal.isEmpty {
                    try db.execute("DELETE FROM card_local_overrides WHERE card_id = ?;", bindings: [.text(cardId.uuidString)])
                } else {
                    let pinnedJSON: SQLiteValue = try overrideVal.pinnedState.map { .text(try encodeJSONString($0)) } ?? .null
                    try db.execute("""
                        INSERT INTO card_local_overrides (
                            card_id, terminal_directory_override, terminal_shell_override,
                            bookmarks_by_key_json, last_placeholder_values_json, recent_placeholder_values_json, pinned_state_json
                        ) VALUES (?, ?, ?, ?, ?, ?, ?)
                        ON CONFLICT(card_id) DO UPDATE SET
                            terminal_directory_override = excluded.terminal_directory_override,
                            terminal_shell_override = excluded.terminal_shell_override,
                            bookmarks_by_key_json = excluded.bookmarks_by_key_json,
                            last_placeholder_values_json = excluded.last_placeholder_values_json,
                            recent_placeholder_values_json = excluded.recent_placeholder_values_json,
                            pinned_state_json = excluded.pinned_state_json;
                        """, bindings: [
                        .text(cardId.uuidString),
                        overrideVal.terminalDirectoryOverride.map(SQLiteValue.text) ?? .null,
                        overrideVal.terminalShellOverride.map(SQLiteValue.text) ?? .null,
                        .text(try encodeJSONString(overrideVal.bookmarksByKey)),
                        .text(try encodeJSONString(overrideVal.lastPlaceholderValues)),
                        .text(try encodeJSONString(overrideVal.recentPlaceholderValues)),
                        pinnedJSON
                    ])
                }
            }
            for cardId in batch.deleteOverrideCardIds {
                try db.execute("DELETE FROM card_local_overrides WHERE card_id = ?;", bindings: [.text(cardId.uuidString)])
            }

            for draft in batch.upsertDrafts {
                try db.execute("""
                    INSERT INTO card_drafts (card_id, profile_id, unfinished_title, updated_at_ms)
                    VALUES (?, ?, ?, ?)
                    ON CONFLICT(card_id) DO UPDATE SET
                        profile_id = excluded.profile_id,
                        unfinished_title = excluded.unfinished_title,
                        updated_at_ms = excluded.updated_at_ms;
                    """, bindings: [
                    .text(draft.cardId.uuidString),
                    .text(draft.profileId.uuidString),
                    draft.unfinishedTitle.map(SQLiteValue.text) ?? .null,
                    .integer(Self.ms(from: draft.updatedAt))
                ])
            }
            for cardId in batch.deleteDraftCardIds {
                try db.execute("DELETE FROM card_drafts WHERE card_id = ?;", bindings: [.text(cardId.uuidString)])
            }

            for target in batch.deleteOutboxEntities {
                try db.execute(
                    "DELETE FROM sync_outbox WHERE entity_type = ? AND entity_id = ?;",
                    bindings: [.text(target.entityType.rawValue), .text(target.entityId)]
                )
            }
            for record in batch.enqueueOutbox {
                try enqueueOutboxRecord(record)
            }

            for revision in batch.upsertRevisions {
                try upsertRevision(revision)
            }
            for rule in batch.pruneUnpinnedRevisionsForCardIds {
                try pruneUnpinnedRevisions(cardId: rule.cardId, keepCount: rule.keepCount, maxAgeMs: rule.maxAgeMs)
            }

            for item in batch.upsertTrashItems {
                try upsertTrashItem(item)
            }
            for trashId in batch.deleteTrashItemIds {
                try db.execute("DELETE FROM trash_items WHERE id = ?;", bindings: [.text(trashId.uuidString)])
            }

            for activity in batch.insertActivities {
                try insertWorkspaceActivity(activity)
            }
        }
    }

    // MARK: - Cold Queries: Version History, Trash, Activity, Outbox & Safe Image Asset Union

    public func fetchRevisions(for cardId: UUID, pinnedOnly: Bool = false, limit: Int = 200) throws -> [CardRevisionRecord] {
        let sql = pinnedOnly
            ? """
              SELECT id, card_id, profile_id, actor_device_id, actor_device_name, revision_kind, label,
                     is_pinned, summary, content_hash, snapshot_json, conflict_dismissed, synced_to_cloud, created_at_ms
              FROM card_revisions
              WHERE card_id = ? AND is_pinned = 1
              ORDER BY created_at_ms DESC
              LIMIT ?;
              """
            : """
              SELECT id, card_id, profile_id, actor_device_id, actor_device_name, revision_kind, label,
                     is_pinned, summary, content_hash, snapshot_json, conflict_dismissed, synced_to_cloud, created_at_ms
              FROM card_revisions
              WHERE card_id = ?
              ORDER BY created_at_ms DESC
              LIMIT ?;
              """
        return try db.query(sql, bindings: [.text(cardId.uuidString), .integer(Int64(limit))]) { stmt -> CardRevisionRecord? in
            try? decodeRevisionRow(stmt)
        }.compactMap { $0 }
    }

    public func fetchLatestRevision(for cardId: UUID) throws -> CardRevisionRecord? {
        try db.queryScalar("""
            SELECT id, card_id, profile_id, actor_device_id, actor_device_name, revision_kind, label,
                   is_pinned, summary, content_hash, snapshot_json, conflict_dismissed, synced_to_cloud, created_at_ms
            FROM card_revisions
            WHERE card_id = ?
            ORDER BY created_at_ms DESC
            LIMIT 1;
            """, bindings: [.text(cardId.uuidString)]) { stmt in
            try decodeRevisionRow(stmt)
        }
    }

    public func fetchUnreviewedConflictCardIds() throws -> Set<UUID> {
        Set(try fetchUnreviewedConflicts().keys)
    }

    /// Returns cardId -> most recent actorDeviceName for live cards with an undismissed `conflict_backup`.
    public func fetchUnreviewedConflicts() throws -> [UUID: String] {
        let rows: [(UUID, String)] = try db.query("""
            SELECT r.card_id, r.actor_device_name FROM card_revisions r
            INNER JOIN cards c ON c.id = r.card_id
            WHERE r.revision_kind = 'conflict_backup' AND r.conflict_dismissed = 0
            ORDER BY r.created_at_ms DESC;
            """) { stmt in
            let id = UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 0) ?? "") ?? UUID()
            let device = SQLiteDatabase.columnString(stmt, index: 1) ?? "another computer"
            return (id, device)
        }
        var map: [UUID: String] = [:]
        for (id, device) in rows where map[id] == nil {
            map[id] = device
        }
        return map
    }

    public func dismissConflicts(for cardId: UUID) throws {
        try db.execute("""
            UPDATE card_revisions SET conflict_dismissed = 1
            WHERE card_id = ? AND revision_kind = 'conflict_backup';
            """, bindings: [.text(cardId.uuidString)])
    }

    public func updateRevisionPin(revisionId: UUID, isPinned: Bool, label: String?) throws {
        let newKind = isPinned ? RevisionKind.named.rawValue : RevisionKind.auto.rawValue
        try db.execute("""
            UPDATE card_revisions
            SET is_pinned = ?, label = ?, revision_kind = CASE WHEN revision_kind IN ('auto','named') THEN ? ELSE revision_kind END
            WHERE id = ?;
            """, bindings: [
            .integer(isPinned ? 1 : 0),
            label.map(SQLiteValue.text) ?? .null,
            .text(newKind),
            .text(revisionId.uuidString)
        ])
    }

    public func fetchTrashItems(for profileId: UUID? = nil) throws -> [TrashItemRecord] {
        let nowMs = Self.nowMs()
        // Opportunistically expire past-30-day items cleanly on open
        try? db.execute("DELETE FROM trash_items WHERE expires_at_ms <= ?;", bindings: [.integer(nowMs)])

        if let profileId {
            return try db.query("""
                SELECT id, item_type, profile_id, title, card_type, snapshot_json,
                       deleted_by_device, deleted_at_ms, expires_at_ms, synced_to_cloud
                FROM trash_items
                WHERE profile_id = ? OR item_type = 'profile'
                ORDER BY deleted_at_ms DESC;
                """, bindings: [.text(profileId.uuidString)]) { stmt in
                decodeTrashRow(stmt)
            }
        }
        return try db.query("""
            SELECT id, item_type, profile_id, title, card_type, snapshot_json,
                   deleted_by_device, deleted_at_ms, expires_at_ms, synced_to_cloud
            FROM trash_items
            ORDER BY deleted_at_ms DESC;
            """) { stmt in
            decodeTrashRow(stmt)
        }
    }

    public func fetchTrashItem(id: UUID) throws -> TrashItemRecord? {
        try db.queryScalar("""
            SELECT id, item_type, profile_id, title, card_type, snapshot_json,
                   deleted_by_device, deleted_at_ms, expires_at_ms, synced_to_cloud
            FROM trash_items WHERE id = ?;
            """, bindings: [.text(id.uuidString)]) { stmt in
            decodeTrashRow(stmt)
        }
    }

    public func fetchTrashItems(ids: [UUID]) throws -> [TrashItemRecord] {
        guard !ids.isEmpty else { return [] }
        var results: [TrashItemRecord] = []
        for start in stride(from: 0, to: ids.count, by: 500) {
            let chunk = Array(ids[start..<min(start + 500, ids.count)])
            let placeholders = Array(repeating: "?", count: chunk.count).joined(separator: ", ")
            let bindings = chunk.map { SQLiteValue.text($0.uuidString) }
            let rows = try db.query("""
                SELECT id, item_type, profile_id, title, card_type, snapshot_json,
                       deleted_by_device, deleted_at_ms, expires_at_ms, synced_to_cloud
                FROM trash_items WHERE id IN (\(placeholders));
                """, bindings: bindings, cacheStatement: false) { stmt in
                decodeTrashRow(stmt)
            }
            results.append(contentsOf: rows)
        }
        return results
    }

    public func emptyTrash(for profileId: UUID?) throws {
        if let profileId {
            try db.execute("DELETE FROM trash_items WHERE profile_id = ?;", bindings: [.text(profileId.uuidString)])
        } else {
            try db.execute("DELETE FROM trash_items;")
        }
    }

    public func fetchWorkspaceActivity(for profileId: UUID, limit: Int = 100) throws -> [WorkspaceActivityRecord] {
        try db.query("""
            SELECT id, profile_id, actor_device_name, event_type, target_card_id, target_title, created_at_ms
            FROM workspace_activity
            WHERE profile_id = ?
            ORDER BY created_at_ms DESC
            LIMIT ?;
            """, bindings: [.text(profileId.uuidString), .integer(Int64(limit))]) { stmt in
            WorkspaceActivityRecord(
                id: UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 0) ?? "") ?? UUID(),
                profileId: UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 1) ?? "") ?? profileId,
                actorDeviceName: SQLiteDatabase.columnString(stmt, index: 2) ?? "This Mac",
                eventType: WorkspaceActivityEventType(rawValue: SQLiteDatabase.columnString(stmt, index: 3) ?? "card_created") ?? .cardCreated,
                targetCardId: SQLiteDatabase.columnString(stmt, index: 4).flatMap(UUID.init(uuidString:)),
                targetTitle: SQLiteDatabase.columnString(stmt, index: 5) ?? "",
                createdAtMs: SQLiteDatabase.columnInt64(stmt, index: 6) ?? Self.nowMs()
            )
        }
    }

    // MARK: - Sync Outbox Queue Helpers

    public func fetchReadyOutboxRecords(nowMs: Int64 = SummonSQLiteStore.nowMs(), limit: Int = 100) throws -> [SyncOutboxRecord] {
        try db.query("""
            SELECT seq, mutation_id, entity_type, entity_id, operation, changed_fields_json,
                   payload_json, base_rev, client_ts_ms, retry_count, next_retry_at_ms
            FROM sync_outbox
            WHERE next_retry_at_ms <= ?
            ORDER BY seq ASC
            LIMIT ?;
            """, bindings: [.integer(nowMs), .integer(Int64(limit))]) { stmt in
            let fieldsJSON = SQLiteDatabase.columnString(stmt, index: 5) ?? "[]"
            let fields = (try? decodeJSON([String].self, from: fieldsJSON)) ?? []
            return SyncOutboxRecord(
                seq: SQLiteDatabase.columnInt64(stmt, index: 0) ?? 0,
                mutationId: SQLiteDatabase.columnString(stmt, index: 1) ?? UUID().uuidString,
                entityType: SyncEntityType(rawValue: SQLiteDatabase.columnString(stmt, index: 2) ?? "card") ?? .card,
                entityId: SQLiteDatabase.columnString(stmt, index: 3) ?? "",
                operation: SyncMutationOperation(rawValue: SQLiteDatabase.columnString(stmt, index: 4) ?? "upsert") ?? .upsert,
                changedFields: fields,
                payloadJSON: SQLiteDatabase.columnString(stmt, index: 6) ?? "{}",
                baseRev: SQLiteDatabase.columnInt64(stmt, index: 7) ?? 0,
                clientTimestampMs: SQLiteDatabase.columnInt64(stmt, index: 8) ?? nowMs,
                retryCount: Int(SQLiteDatabase.columnInt64(stmt, index: 9) ?? 0),
                nextRetryAtMs: SQLiteDatabase.columnInt64(stmt, index: 10) ?? 0
            )
        }
    }

    public func pendingOutboxCount() throws -> Int {
        Int(try db.queryScalar("SELECT COUNT(*) FROM sync_outbox;") { sqlite3_column_int64($0, 0) } ?? 0)
    }

    public func removeOutboxMutations(ids: [String]) throws {
        guard !ids.isEmpty else { return }
        try db.inImmediateTransaction {
            for id in ids {
                try db.execute("DELETE FROM sync_outbox WHERE mutation_id = ?;", bindings: [.text(id)])
            }
        }
    }

    public func markOutboxRetry(mutationIds: [String], nextRetryAtMs: Int64) throws {
        guard !mutationIds.isEmpty else { return }
        try db.inImmediateTransaction {
            for id in mutationIds {
                try db.execute("""
                    UPDATE sync_outbox SET retry_count = retry_count + 1, next_retry_at_ms = ?
                    WHERE mutation_id = ?;
                    """, bindings: [.integer(nextRetryAtMs), .text(id)])
            }
        }
    }

    public func clearAllOutbox() throws {
        try db.execute("DELETE FROM sync_outbox;")
    }

    /// Returns the union of every `image_asset_id` and `File Board` Managed Vault `assetSha256` referenced
    /// by live `cards`, `card_revisions`, `trash_items`, and `sync_outbox` so `ImageAssetStore.pruneUnusedAssets`
    /// never deletes PNGs or Managed Vault files required by Version History, 30-day Trash, or queued cloud uploads.
    public func allReferencedImageAssetIds() throws -> Set<String> {
        var ids = Set<String>()

        let liveIds: [String] = try db.query("SELECT DISTINCT image_asset_id FROM cards WHERE image_asset_id IS NOT NULL;") { stmt in
            SQLiteDatabase.columnString(stmt, index: 0) ?? ""
        }
        for id in liveIds where ImageAssetStore.isValidAssetId(id) {
            ids.insert(id)
        }

        let liveVaultPayloads: [String] = try db.query("""
            SELECT type_payload_json FROM cards
            WHERE type_payload_json LIKE '%"assetSha256"%';
            """) { stmt in
            SQLiteDatabase.columnString(stmt, index: 0) ?? ""
        }
        for json in liveVaultPayloads {
            Self.extractValidAssetIds(fromJSONString: json, into: &ids)
        }

        // Pre-filter in SQLite C layer so text-only revisions/trash never allocate Swift strings or parse JSON.
        let revisionSnapshots: [String] = try db.query("""
            SELECT snapshot_json FROM card_revisions
            WHERE snapshot_json LIKE '%"imageAssetId"%' OR snapshot_json LIKE '%"assetSha256"%';
            """) { stmt in
            SQLiteDatabase.columnString(stmt, index: 0) ?? ""
        }
        for json in revisionSnapshots {
            Self.extractValidAssetIds(fromJSONString: json, into: &ids)
        }

        let trashSnapshots: [String] = try db.query("""
            SELECT snapshot_json FROM trash_items
            WHERE snapshot_json LIKE '%"imageAssetId"%' OR snapshot_json LIKE '%"assetSha256"%';
            """) { stmt in
            SQLiteDatabase.columnString(stmt, index: 0) ?? ""
        }
        for json in trashSnapshots {
            Self.extractValidAssetIds(fromJSONString: json, into: &ids)
        }

        let outboxPayloads: [String] = try db.query("""
            SELECT payload_json FROM sync_outbox
            WHERE entity_type IN ('card','trash','revision')
              AND (payload_json LIKE '%"imageAssetId"%' OR payload_json LIKE '%"assetSha256"%');
            """) { stmt in
            SQLiteDatabase.columnString(stmt, index: 0) ?? ""
        }
        for json in outboxPayloads {
            Self.extractValidAssetIds(fromJSONString: json, into: &ids)
        }

        return ids
    }

    // MARK: - Private Row Writers

    private func replaceAllPortableRows(
        _ portable: PortableStoreSnapshot,
        profileMeta: [UUID: SyncEntityMeta],
        zoneMeta: [UUID: SyncEntityMeta],
        cardMeta: [UUID: SyncEntityMeta],
        customThemeMeta: [String: SyncEntityMeta],
        portableSettingsMeta: SyncEntityMeta,
        syncActiveAppearance: Bool
    ) throws {
        // Upsert surviving rows FIRST, then delete only removed IDs so `ON DELETE CASCADE`
        // preserves `card_local_overrides` and `card_drafts` for every surviving card.
        let incomingProfileIds = Set(portable.profiles.map { $0.id.uuidString })
        let incomingZoneIds = Set(portable.zones.map { $0.id.uuidString })
        let incomingCardIds = Set(portable.cards.map { $0.id.uuidString })
        let incomingThemeIds = Set(portable.settings.customThemes.map(\.id))

        for profile in portable.profiles {
            try upsertProfile(profile, meta: profileMeta[profile.id] ?? SyncEntityMeta())
        }
        for zone in portable.zones where incomingProfileIds.contains(zone.profileId.uuidString) {
            try upsertZone(zone, meta: zoneMeta[zone.id] ?? SyncEntityMeta())
        }
        for card in portable.cards {
            try upsertCard(card, meta: cardMeta[card.id] ?? SyncEntityMeta())
        }

        let existingCardIds: [String] = try db.query("SELECT id FROM cards;") { SQLiteDatabase.columnString($0, index: 0) ?? "" }
        for id in existingCardIds where !incomingCardIds.contains(id) {
            try db.execute("DELETE FROM cards WHERE id = ?;", bindings: [.text(id)])
        }

        let existingZoneIds: [String] = try db.query("SELECT id FROM zones;") { SQLiteDatabase.columnString($0, index: 0) ?? "" }
        for id in existingZoneIds where !incomingZoneIds.contains(id) {
            try db.execute("DELETE FROM zones WHERE id = ?;", bindings: [.text(id)])
        }

        let existingProfileIds: [String] = try db.query("SELECT id FROM profiles;") { SQLiteDatabase.columnString($0, index: 0) ?? "" }
        for id in existingProfileIds where !incomingProfileIds.contains(id) {
            try db.execute("DELETE FROM profiles WHERE id = ?;", bindings: [.text(id)])
        }

        let existingThemeIds: [String] = try db.query("SELECT id FROM custom_themes;") { SQLiteDatabase.columnString($0, index: 0) ?? "" }
        for id in existingThemeIds where !incomingThemeIds.contains(id) {
            try db.execute("DELETE FROM custom_themes WHERE id = ?;", bindings: [.text(id)])
        }
        for theme in portable.settings.customThemes {
            try upsertCustomTheme(theme, meta: customThemeMeta[theme.id] ?? SyncEntityMeta())
        }

        try upsertPortableSettings(portable.settings, syncActiveAppearance: syncActiveAppearance, meta: portableSettingsMeta)
    }

    private func replaceLocalOverridesAndDrafts(_ local: LocalDeviceSettings) throws {
        try db.execute("DELETE FROM card_local_overrides;")
        try db.execute("DELETE FROM card_drafts;")

        let validCardIds = Set(try db.query("SELECT id FROM cards;") { SQLiteDatabase.columnString($0, index: 0) ?? "" })
        let validProfileIds = Set(try db.query("SELECT id FROM profiles;") { SQLiteDatabase.columnString($0, index: 0) ?? "" })

        for (cardId, overrideVal) in local.cardLocalOverrides where !overrideVal.isEmpty && validCardIds.contains(cardId) {
            let pinnedJSON: SQLiteValue = try overrideVal.pinnedState.map { .text(try encodeJSONString($0)) } ?? .null
            try db.execute("""
                INSERT INTO card_local_overrides (
                    card_id, terminal_directory_override, terminal_shell_override,
                    bookmarks_by_key_json, last_placeholder_values_json, recent_placeholder_values_json, pinned_state_json
                ) VALUES (?, ?, ?, ?, ?, ?, ?);
                """, bindings: [
                .text(cardId),
                overrideVal.terminalDirectoryOverride.map(SQLiteValue.text) ?? .null,
                overrideVal.terminalShellOverride.map(SQLiteValue.text) ?? .null,
                .text(try encodeJSONString(overrideVal.bookmarksByKey)),
                .text(try encodeJSONString(overrideVal.lastPlaceholderValues)),
                .text(try encodeJSONString(overrideVal.recentPlaceholderValues)),
                pinnedJSON
            ])
        }

        for draft in local.drafts where validCardIds.contains(draft.cardId.uuidString) && validProfileIds.contains(draft.profileId.uuidString) {
            try db.execute("""
                INSERT INTO card_drafts (card_id, profile_id, unfinished_title, updated_at_ms)
                VALUES (?, ?, ?, ?);
                """, bindings: [
                .text(draft.cardId.uuidString),
                .text(draft.profileId.uuidString),
                draft.unfinishedTitle.map(SQLiteValue.text) ?? .null,
                .integer(Self.ms(from: draft.updatedAt))
            ])
        }
    }

    private func upsertProfile(_ profile: Profile, meta: SyncEntityMeta) throws {
        let nowMs = Self.nowMs()
        let themeSettingsValue: SQLiteValue
        if let themeSettings = profile.themeSettings {
            themeSettingsValue = .text(try encodeJSONString(themeSettings))
        } else {
            themeSettingsValue = .null
        }
        try db.execute("""
            INSERT INTO profiles (
                id, name, created_at_ms, updated_at_ms, creation_order,
                master_list_frame_json, master_list_scroll_offset, app_bindings_json,
                theme_settings_json, sync_enabled, server_rev, field_timestamps_json
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                name = excluded.name,
                updated_at_ms = excluded.updated_at_ms,
                creation_order = excluded.creation_order,
                master_list_frame_json = excluded.master_list_frame_json,
                master_list_scroll_offset = excluded.master_list_scroll_offset,
                app_bindings_json = excluded.app_bindings_json,
                theme_settings_json = excluded.theme_settings_json,
                sync_enabled = excluded.sync_enabled,
                server_rev = excluded.server_rev,
                field_timestamps_json = excluded.field_timestamps_json;
            """, bindings: [
            .text(profile.id.uuidString),
            .text(profile.name),
            .integer(Self.ms(from: profile.createdAt)),
            .integer(nowMs),
            .integer(Int64(profile.creationOrder)),
            .text(try encodeJSONString(profile.masterListFrame)),
            .real(profile.masterListScrollOffset),
            .text(try encodeJSONString(profile.appBindings)),
            themeSettingsValue,
            .integer(meta.syncEnabled ? 1 : 0),
            .integer(meta.serverRev),
            .text(try encodeJSONString(meta.fieldTimestampsMs))
        ])
    }

    private func upsertZone(_ zone: SpatialZone, meta: SyncEntityMeta) throws {
        let appearanceJSON: SQLiteValue = try zone.appearance.map { .text(try encodeJSONString($0)) } ?? .null
        try db.execute("""
            INSERT INTO zones (
                id, profile_id, title, zone_description, tint, surface_style,
                background_color_hex, foreground_color_hex, dark_background_color_hex, dark_foreground_color_hex, color_preset_id,
                appearance_json,
                expanded_frame_json, collapsed_frame_json,
                is_minimized, minimized_card_ids_json, z_index, server_rev, field_timestamps_json, created_at_ms, updated_at_ms
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                profile_id = excluded.profile_id,
                title = excluded.title,
                zone_description = excluded.zone_description,
                tint = excluded.tint,
                surface_style = excluded.surface_style,
                background_color_hex = excluded.background_color_hex,
                foreground_color_hex = excluded.foreground_color_hex,
                dark_background_color_hex = excluded.dark_background_color_hex,
                dark_foreground_color_hex = excluded.dark_foreground_color_hex,
                color_preset_id = excluded.color_preset_id,
                appearance_json = excluded.appearance_json,
                expanded_frame_json = excluded.expanded_frame_json,
                collapsed_frame_json = excluded.collapsed_frame_json,
                is_minimized = excluded.is_minimized,
                minimized_card_ids_json = excluded.minimized_card_ids_json,
                z_index = excluded.z_index,
                server_rev = excluded.server_rev,
                field_timestamps_json = excluded.field_timestamps_json,
                updated_at_ms = excluded.updated_at_ms;
            """, bindings: [
            .text(zone.id.uuidString),
            .text(zone.profileId.uuidString),
            .text(zone.title),
            .text(zone.zoneDescription),
            .text(zone.tint.rawValue),
            .text(zone.surfaceStyle.rawValue),
            zone.backgroundColorHex.map(SQLiteValue.text) ?? .null,
            zone.foregroundColorHex.map(SQLiteValue.text) ?? .null,
            zone.darkBackgroundColorHex.map(SQLiteValue.text) ?? .null,
            zone.darkForegroundColorHex.map(SQLiteValue.text) ?? .null,
            zone.colorPresetId.map(SQLiteValue.text) ?? .null,
            appearanceJSON,
            .text(try encodeJSONString(zone.expandedFrame)),
            .text(try encodeJSONString(zone.collapsedFrame)),
            .integer(zone.isMinimized ? 1 : 0),
            .text(try encodeJSONString(zone.minimizedCardIds)),
            .integer(Int64(zone.zIndex)),
            .integer(meta.serverRev),
            .text(try encodeJSONString(meta.fieldTimestampsMs)),
            .integer(Self.ms(from: zone.createdAt)),
            .integer(Self.ms(from: zone.updatedAt))
        ])
    }

    private func upsertCard(_ card: Card, meta: SyncEntityMeta) throws {
        let browserFrameJSON: SQLiteValue = try card.browserExpandedFrame.map { .text(try encodeJSONString($0)) } ?? .null
        let appearanceJSON: SQLiteValue = try card.appearance.map { .text(try encodeJSONString($0)) } ?? .null
        let typePayloadJSON = card.typePayload.encodeToJSONString(using: encoder)
        try db.execute("""
            INSERT INTO cards (
                id, profile_id, card_type, title, card_description, segments_json,
                label_mode, show_title_on_card, symbol_name, image_asset_id,
                terminal_directory, terminal_command, terminal_shell, show_mini_terminal,
                browser_url, browser_expanded_frame_json, presets_json, type_payload_json,
                background_color_hex, foreground_color_hex, color_preset_id,
                is_dedicated_visible, has_been_displayed, frame_json, z_index,
                sync_mode, server_rev, field_timestamps_json, created_at_ms, updated_at_ms,
                dark_background_color_hex, dark_foreground_color_hex, appearance_json
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                profile_id = excluded.profile_id,
                card_type = excluded.card_type,
                title = excluded.title,
                card_description = excluded.card_description,
                segments_json = excluded.segments_json,
                label_mode = excluded.label_mode,
                show_title_on_card = excluded.show_title_on_card,
                symbol_name = excluded.symbol_name,
                image_asset_id = excluded.image_asset_id,
                terminal_directory = excluded.terminal_directory,
                terminal_command = excluded.terminal_command,
                terminal_shell = excluded.terminal_shell,
                show_mini_terminal = excluded.show_mini_terminal,
                browser_url = excluded.browser_url,
                browser_expanded_frame_json = excluded.browser_expanded_frame_json,
                presets_json = excluded.presets_json,
                type_payload_json = excluded.type_payload_json,
                background_color_hex = excluded.background_color_hex,
                foreground_color_hex = excluded.foreground_color_hex,
                dark_background_color_hex = excluded.dark_background_color_hex,
                dark_foreground_color_hex = excluded.dark_foreground_color_hex,
                color_preset_id = excluded.color_preset_id,
                appearance_json = excluded.appearance_json,
                is_dedicated_visible = excluded.is_dedicated_visible,
                has_been_displayed = excluded.has_been_displayed,
                frame_json = excluded.frame_json,
                z_index = excluded.z_index,
                sync_mode = excluded.sync_mode,
                server_rev = excluded.server_rev,
                field_timestamps_json = excluded.field_timestamps_json,
                updated_at_ms = excluded.updated_at_ms;
            """, bindings: [
            .text(card.id.uuidString),
            .text(card.profileId.uuidString),
            .text(card.cardType.rawValue),
            .text(card.title),
            .text(card.cardDescription),
            .text(try encodeJSONString(card.segments)),
            .text(card.labelMode.rawValue),
            .integer(card.showTitleOnCard ? 1 : 0),
            card.symbolName.map(SQLiteValue.text) ?? .null,
            card.imageAssetId.map(SQLiteValue.text) ?? .null,
            .text(card.terminalDirectory),
            .text(card.terminalCommand),
            card.terminalShell.map(SQLiteValue.text) ?? .null,
            .integer(card.showMiniTerminalOnCard ? 1 : 0),
            .text(card.browserURL),
            browserFrameJSON,
            .text(try encodeJSONString(card.presets)),
            .text(typePayloadJSON),
            .text(card.backgroundColorHex),
            .text(card.foregroundColorHex),
            card.colorPresetId.map(SQLiteValue.text) ?? .null,
            .integer(card.isDedicatedVisible ? 1 : 0),
            .integer(card.hasBeenDisplayedOnCanvas ? 1 : 0),
            .text(try encodeJSONString(card.frame)),
            .integer(Int64(card.zIndex)),
            .text(meta.syncEnabled ? CardSyncMode.synced.rawValue : CardSyncMode.localOnly.rawValue),
            .integer(meta.serverRev),
            .text(try encodeJSONString(meta.fieldTimestampsMs)),
            .integer(Self.ms(from: card.createdAt)),
            .integer(Self.ms(from: card.updatedAt)),
            card.darkBackgroundColorHex.map(SQLiteValue.text) ?? .null,
            card.darkForegroundColorHex.map(SQLiteValue.text) ?? .null,
            appearanceJSON
        ])
    }

    private func upsertCustomTheme(_ theme: CustomTheme, meta: SyncEntityMeta) throws {
        try db.execute("""
            INSERT INTO custom_themes (id, name, payload_json, server_rev, field_timestamps_json, created_at_ms, updated_at_ms)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                name = excluded.name,
                payload_json = excluded.payload_json,
                server_rev = excluded.server_rev,
                field_timestamps_json = excluded.field_timestamps_json,
                updated_at_ms = excluded.updated_at_ms;
            """, bindings: [
            .text(theme.id),
            .text(theme.name),
            .text(try encodeJSONString(theme)),
            .integer(meta.serverRev),
            .text(try encodeJSONString(meta.fieldTimestampsMs)),
            .integer(Self.ms(from: theme.createdAt)),
            .integer(Self.ms(from: theme.updatedAt))
        ])
    }

    private func upsertPortableSettings(_ settings: PortableSettings, syncActiveAppearance: Bool, meta: SyncEntityMeta) throws {
        var stripped = settings
        stripped.customThemes = [] // Custom themes live in their own `custom_themes` table
        try db.execute("""
            INSERT INTO portable_settings (singleton_id, payload_json, sync_active_appearance, server_rev, field_timestamps_json, updated_at_ms)
            VALUES (1, ?, ?, ?, ?, ?)
            ON CONFLICT(singleton_id) DO UPDATE SET
                payload_json = excluded.payload_json,
                sync_active_appearance = excluded.sync_active_appearance,
                server_rev = excluded.server_rev,
                field_timestamps_json = excluded.field_timestamps_json,
                updated_at_ms = excluded.updated_at_ms;
            """, bindings: [
            .text(try encodeJSONString(stripped)),
            .integer(syncActiveAppearance ? 1 : 0),
            .integer(meta.serverRev),
            .text(try encodeJSONString(meta.fieldTimestampsMs)),
            .integer(Self.nowMs())
        ])
    }

    private func upsertLocalDeviceState(local: LocalDeviceSettings, syncMeta: LocalSyncDeviceMetadata?) throws {
        let existingDeviceId: String = (try? db.queryScalar("SELECT device_id FROM local_device_state WHERE singleton_id = 1;") {
            SQLiteDatabase.columnString($0, index: 0) ?? ""
        }) ?? ""

        if let meta = syncMeta {
            let resolvedDeviceId = meta.deviceId.isEmpty ? (existingDeviceId.isEmpty ? UUID().uuidString : existingDeviceId) : meta.deviceId
            try db.execute("""
                INSERT INTO local_device_state (
                    singleton_id, device_id, owner_user_id, shortcuts_by_os_json, shortcut_local_override,
                    launch_at_login, show_in_dock_or_taskbar, auto_paste_enabled,
                    default_terminal_shell, terminal_ctrl_c_copies_selected, last_selected_profile_id,
                    hold_to_peek_enabled, hold_to_peek_ms, peek_shortcuts_by_os_json,
                    auto_switch_profiles, restore_pins_on_launch, custom_cli_agents_json, has_completed_onboarding,
                    sync_cursor, last_synced_at_ms, cached_tier, cached_pro_unlocked,
                    cached_entitlement_status, cached_entitlement_source,
                    cached_billing_interval, cached_cancel_at_period_end,
                    cached_period_end_ms, cached_archive_until_ms,
                    developer_mode
                ) VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(singleton_id) DO UPDATE SET
                    device_id = excluded.device_id,
                    owner_user_id = excluded.owner_user_id,
                    shortcuts_by_os_json = excluded.shortcuts_by_os_json,
                    shortcut_local_override = excluded.shortcut_local_override,
                    launch_at_login = excluded.launch_at_login,
                    show_in_dock_or_taskbar = excluded.show_in_dock_or_taskbar,
                    auto_paste_enabled = excluded.auto_paste_enabled,
                    default_terminal_shell = excluded.default_terminal_shell,
                    terminal_ctrl_c_copies_selected = excluded.terminal_ctrl_c_copies_selected,
                    last_selected_profile_id = excluded.last_selected_profile_id,
                    hold_to_peek_enabled = excluded.hold_to_peek_enabled,
                    hold_to_peek_ms = excluded.hold_to_peek_ms,
                    peek_shortcuts_by_os_json = excluded.peek_shortcuts_by_os_json,
                    auto_switch_profiles = excluded.auto_switch_profiles,
                    restore_pins_on_launch = excluded.restore_pins_on_launch,
                    custom_cli_agents_json = excluded.custom_cli_agents_json,
                    has_completed_onboarding = excluded.has_completed_onboarding,
                    sync_cursor = excluded.sync_cursor,
                    last_synced_at_ms = excluded.last_synced_at_ms,
                    cached_tier = excluded.cached_tier,
                    cached_pro_unlocked = excluded.cached_pro_unlocked,
                    cached_entitlement_status = excluded.cached_entitlement_status,
                    cached_entitlement_source = excluded.cached_entitlement_source,
                    cached_billing_interval = excluded.cached_billing_interval,
                    cached_cancel_at_period_end = excluded.cached_cancel_at_period_end,
                    cached_period_end_ms = excluded.cached_period_end_ms,
                    cached_archive_until_ms = excluded.cached_archive_until_ms,
                    developer_mode = excluded.developer_mode;
                """, bindings: [
                .text(resolvedDeviceId),
                meta.ownerUserId.map(SQLiteValue.text) ?? .null,
                .text(try encodeJSONString(local.shortcutsByOS)),
                .integer(meta.shortcutLocalOverride ? 1 : 0),
                .integer(local.launchAtLogin ? 1 : 0),
                .integer(local.showInDockOrTaskbar ? 1 : 0),
                .integer(local.autoPasteEnabled ? 1 : 0),
                local.defaultTerminalShell.map(SQLiteValue.text) ?? .null,
                .integer(local.terminalCtrlCCopiesWhenSelected ? 1 : 0),
                local.lastSelectedProfileId.map { .text($0.uuidString) } ?? .null,
                .integer(local.holdToPeekEnabled ? 1 : 0),
                .integer(Int64(local.holdToPeekMs)),
                .text(try encodeJSONString(local.peekShortcutsByOS)),
                .integer(local.autoSwitchProfiles ? 1 : 0),
                .integer(local.restorePinsOnLaunch ? 1 : 0),
                .text(try encodeJSONString(local.customCLIAgents)),
                .integer(local.hasCompletedOnboarding ? 1 : 0),
                .integer(meta.syncCursor),
                meta.lastSyncedAtMs.map(SQLiteValue.integer) ?? .null,
                .text(meta.entitlement.tier.rawValue),
                .integer(meta.entitlement.proUnlockedPermanently ? 1 : 0),
                .text(meta.entitlement.status.rawValue),
                .text(meta.entitlement.source.rawValue),
                meta.entitlement.billingInterval.map { .text($0.rawValue) } ?? .null,
                .integer(meta.entitlement.cancelAtPeriodEnd ? 1 : 0),
                meta.entitlement.currentPeriodEnd.map { .integer(Self.ms(from: $0)) } ?? .null,
                meta.entitlement.cloudArchiveUntil.map { .integer(Self.ms(from: $0)) } ?? .null,
                .integer(local.developerMode ? 1 : 0)
            ])
        } else {
            // Caller updated LocalDeviceSettings only: preserve existing sync_cursor / owner_user_id / entitlement columns.
            let resolvedDeviceId = existingDeviceId.isEmpty ? UUID().uuidString : existingDeviceId
            try db.execute("""
                INSERT INTO local_device_state (
                    singleton_id, device_id, shortcuts_by_os_json,
                    launch_at_login, show_in_dock_or_taskbar, auto_paste_enabled,
                    default_terminal_shell, terminal_ctrl_c_copies_selected, last_selected_profile_id,
                    hold_to_peek_enabled, hold_to_peek_ms, peek_shortcuts_by_os_json,
                    auto_switch_profiles, restore_pins_on_launch, custom_cli_agents_json, has_completed_onboarding,
                    developer_mode
                ) VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(singleton_id) DO UPDATE SET
                    shortcuts_by_os_json = excluded.shortcuts_by_os_json,
                    launch_at_login = excluded.launch_at_login,
                    show_in_dock_or_taskbar = excluded.show_in_dock_or_taskbar,
                    auto_paste_enabled = excluded.auto_paste_enabled,
                    default_terminal_shell = excluded.default_terminal_shell,
                    terminal_ctrl_c_copies_selected = excluded.terminal_ctrl_c_copies_selected,
                    last_selected_profile_id = excluded.last_selected_profile_id,
                    hold_to_peek_enabled = excluded.hold_to_peek_enabled,
                    hold_to_peek_ms = excluded.hold_to_peek_ms,
                    peek_shortcuts_by_os_json = excluded.peek_shortcuts_by_os_json,
                    auto_switch_profiles = excluded.auto_switch_profiles,
                    restore_pins_on_launch = excluded.restore_pins_on_launch,
                    custom_cli_agents_json = excluded.custom_cli_agents_json,
                    has_completed_onboarding = excluded.has_completed_onboarding,
                    developer_mode = excluded.developer_mode;
                """, bindings: [
                .text(resolvedDeviceId),
                .text(try encodeJSONString(local.shortcutsByOS)),
                .integer(local.launchAtLogin ? 1 : 0),
                .integer(local.showInDockOrTaskbar ? 1 : 0),
                .integer(local.autoPasteEnabled ? 1 : 0),
                local.defaultTerminalShell.map(SQLiteValue.text) ?? .null,
                .integer(local.terminalCtrlCCopiesWhenSelected ? 1 : 0),
                local.lastSelectedProfileId.map { .text($0.uuidString) } ?? .null,
                .integer(local.holdToPeekEnabled ? 1 : 0),
                .integer(Int64(local.holdToPeekMs)),
                .text(try encodeJSONString(local.peekShortcutsByOS)),
                .integer(local.autoSwitchProfiles ? 1 : 0),
                .integer(local.restorePinsOnLaunch ? 1 : 0),
                .text(try encodeJSONString(local.customCLIAgents)),
                .integer(local.hasCompletedOnboarding ? 1 : 0),
                .integer(local.developerMode ? 1 : 0)
            ])
        }
    }

    private func updateSyncDeviceMetadataOnly(_ meta: LocalSyncDeviceMetadata) throws {
        try db.execute("""
            UPDATE local_device_state SET
                device_id = ?,
                owner_user_id = ?,
                shortcut_local_override = ?,
                sync_cursor = ?,
                last_synced_at_ms = ?,
                cached_tier = ?,
                cached_pro_unlocked = ?,
                cached_entitlement_status = ?,
                cached_entitlement_source = ?,
                cached_billing_interval = ?,
                cached_cancel_at_period_end = ?,
                cached_period_end_ms = ?,
                cached_archive_until_ms = ?
            WHERE singleton_id = 1;
            """, bindings: [
            .text(meta.deviceId),
            meta.ownerUserId.map(SQLiteValue.text) ?? .null,
            .integer(meta.shortcutLocalOverride ? 1 : 0),
            .integer(meta.syncCursor),
            meta.lastSyncedAtMs.map(SQLiteValue.integer) ?? .null,
            .text(meta.entitlement.tier.rawValue),
            .integer(meta.entitlement.proUnlockedPermanently ? 1 : 0),
            .text(meta.entitlement.status.rawValue),
            .text(meta.entitlement.source.rawValue),
            meta.entitlement.billingInterval.map { .text($0.rawValue) } ?? .null,
            .integer(meta.entitlement.cancelAtPeriodEnd ? 1 : 0),
            meta.entitlement.currentPeriodEnd.map { .integer(Self.ms(from: $0)) } ?? .null,
            meta.entitlement.cloudArchiveUntil.map { .integer(Self.ms(from: $0)) } ?? .null
        ])
        try db.execute("""
            UPDATE portable_settings SET sync_active_appearance = ? WHERE singleton_id = 1;
            """, bindings: [.integer(meta.syncActiveAppearance ? 1 : 0)])
    }

    private func enqueueOutboxRecord(_ record: SyncOutboxRecord) throws {
        // Inspect ONLY the most recent outbox entry for `(entity_type, entity_id)` so coalescing
        // NEVER reorders an `upsert -> delete -> upsert` sequence across an intervening delete.
        let latestRow: (seq: Int64, operation: String, baseRev: Int64, changedFieldsJSON: String)? = try db.queryScalar("""
            SELECT seq, operation, base_rev, changed_fields_json FROM sync_outbox
            WHERE entity_type = ? AND entity_id = ?
            ORDER BY seq DESC LIMIT 1;
            """, bindings: [
            .text(record.entityType.rawValue),
            .text(record.entityId)
        ]) { stmt in
            (
                SQLiteDatabase.columnInt64(stmt, index: 0) ?? 0,
                SQLiteDatabase.columnString(stmt, index: 1) ?? "",
                SQLiteDatabase.columnInt64(stmt, index: 2) ?? 0,
                SQLiteDatabase.columnString(stmt, index: 3) ?? "[]"
            )
        }
        if let latest = latestRow {
            if latest.operation == record.operation.rawValue {
                let prevFields = (try? decodeJSON([String].self, from: latest.changedFieldsJSON)) ?? []
                let mergedFields = Array(Set(prevFields).union(record.changedFields)).sorted()
                try db.execute("""
                    UPDATE sync_outbox
                    SET mutation_id = ?, changed_fields_json = ?, payload_json = ?,
                        base_rev = MAX(base_rev, ?), client_ts_ms = ?, retry_count = 0, next_retry_at_ms = 0
                    WHERE seq = ?;
                    """, bindings: [
                    .text(record.mutationId),
                    .text(try encodeJSONString(mergedFields)),
                    .text(record.payloadJSON),
                    .integer(record.baseRev),
                    .integer(record.clientTimestampMs),
                    .integer(latest.seq)
                ])
                return
            }
            if record.operation == .delete && latest.operation == SyncMutationOperation.upsert.rawValue && latest.baseRev == 0 {
                // Entity was created and deleted offline before ever reaching the cloud: cancel the unpushed upsert cleanly.
                try db.execute("DELETE FROM sync_outbox WHERE seq = ?;", bindings: [.integer(latest.seq)])
                return
            }
        }

        try db.execute("""
            INSERT INTO sync_outbox (
                mutation_id, entity_type, entity_id, operation, changed_fields_json,
                payload_json, base_rev, client_ts_ms, retry_count, next_retry_at_ms
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
            """, bindings: [
            .text(record.mutationId),
            .text(record.entityType.rawValue),
            .text(record.entityId),
            .text(record.operation.rawValue),
            .text(try encodeJSONString(record.changedFields)),
            .text(record.payloadJSON),
            .integer(record.baseRev),
            .integer(record.clientTimestampMs),
            .integer(Int64(record.retryCount)),
            .integer(record.nextRetryAtMs)
        ])
    }

    private func upsertRevision(_ rev: CardRevisionRecord) throws {
        try db.execute("""
            INSERT INTO card_revisions (
                id, card_id, profile_id, actor_device_id, actor_device_name,
                revision_kind, label, is_pinned, summary, content_hash,
                snapshot_json, conflict_dismissed, synced_to_cloud, created_at_ms
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                label = excluded.label,
                is_pinned = excluded.is_pinned,
                summary = excluded.summary,
                content_hash = excluded.content_hash,
                snapshot_json = excluded.snapshot_json,
                conflict_dismissed = excluded.conflict_dismissed,
                synced_to_cloud = excluded.synced_to_cloud,
                created_at_ms = excluded.created_at_ms;
            """, bindings: [
            .text(rev.id.uuidString),
            .text(rev.cardId.uuidString),
            .text(rev.profileId.uuidString),
            .text(rev.actorDeviceId),
            .text(rev.actorDeviceName),
            .text(rev.revisionKind.rawValue),
            rev.label.map(SQLiteValue.text) ?? .null,
            .integer(rev.isPinned ? 1 : 0),
            .text(rev.summary),
            .text(rev.contentHash),
            .text(try encodeJSONString(rev.snapshot)),
            .integer(rev.conflictDismissed ? 1 : 0),
            .integer(rev.syncedToCloud ? 1 : 0),
            .integer(rev.createdAtMs)
        ])
    }

    private func pruneUnpinnedRevisions(cardId: UUID, keepCount: Int, maxAgeMs: Int64? = nil) throws {
        if let maxAgeMs {
            let cutoffMs = Self.nowMs() - maxAgeMs
            try db.execute("""
                DELETE FROM card_revisions
                WHERE card_id = ? AND is_pinned = 0 AND created_at_ms < ?;
                """, bindings: [.text(cardId.uuidString), .integer(cutoffMs)])
        }
        try db.execute("""
            DELETE FROM card_revisions
            WHERE card_id = ? AND is_pinned = 0 AND id NOT IN (
                SELECT id FROM card_revisions
                WHERE card_id = ? AND is_pinned = 0
                ORDER BY created_at_ms DESC
                LIMIT ?
            );
            """, bindings: [
            .text(cardId.uuidString),
            .text(cardId.uuidString),
            .integer(Int64(max(1, keepCount)))
        ])
    }

    private func upsertTrashItem(_ item: TrashItemRecord) throws {
        try db.execute("""
            INSERT INTO trash_items (
                id, item_type, profile_id, title, card_type, snapshot_json,
                deleted_by_device, deleted_at_ms, expires_at_ms, synced_to_cloud
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                title = excluded.title,
                snapshot_json = excluded.snapshot_json,
                deleted_at_ms = excluded.deleted_at_ms,
                expires_at_ms = excluded.expires_at_ms,
                synced_to_cloud = excluded.synced_to_cloud;
            """, bindings: [
            .text(item.id.uuidString),
            .text(item.itemType.rawValue),
            .text(item.profileId.uuidString),
            .text(item.title),
            item.cardType.map { .text($0.rawValue) } ?? .null,
            .text(item.snapshotJSON),
            .text(item.deletedByDevice),
            .integer(item.deletedAtMs),
            .integer(item.expiresAtMs),
            .integer(item.syncedToCloud ? 1 : 0)
        ])
    }

    private func insertWorkspaceActivity(_ act: WorkspaceActivityRecord) throws {
        try db.execute("""
            INSERT OR IGNORE INTO workspace_activity (
                id, profile_id, actor_device_name, event_type, target_card_id, target_title, created_at_ms
            ) VALUES (?, ?, ?, ?, ?, ?, ?);
            """, bindings: [
            .text(act.id.uuidString),
            .text(act.profileId.uuidString),
            .text(act.actorDeviceName),
            .text(act.eventType.rawValue),
            act.targetCardId.map { .text($0.uuidString) } ?? .null,
            .text(act.targetTitle),
            .integer(act.createdAtMs)
        ])
        // Cap per-workspace local activity history to the newest 500 entries to prevent unbounded growth.
        try db.execute("""
            DELETE FROM workspace_activity
            WHERE profile_id = ? AND id NOT IN (
                SELECT id FROM workspace_activity
                WHERE profile_id = ?
                ORDER BY created_at_ms DESC
                LIMIT 500
            );
            """, bindings: [.text(act.profileId.uuidString), .text(act.profileId.uuidString)])
    }

    // MARK: - Row Decoders & Helpers

    private func decodeRevisionRow(_ stmt: OpaquePointer) throws -> CardRevisionRecord {
        let id = UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 0) ?? "") ?? UUID()
        let cardId = UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 1) ?? "") ?? UUID()
        let profileId = UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 2) ?? "") ?? UUID()
        let actorId = SQLiteDatabase.columnString(stmt, index: 3) ?? ""
        let actorName = SQLiteDatabase.columnString(stmt, index: 4) ?? "This Mac"
        let kind = RevisionKind(rawValue: SQLiteDatabase.columnString(stmt, index: 5) ?? "auto") ?? .auto
        let label = SQLiteDatabase.columnString(stmt, index: 6)
        let isPinned = SQLiteDatabase.columnBool(stmt, index: 7)
        let summary = SQLiteDatabase.columnString(stmt, index: 8) ?? "Edited card"
        let hash = SQLiteDatabase.columnString(stmt, index: 9) ?? ""
        let snapshotJSON = SQLiteDatabase.columnString(stmt, index: 10) ?? "{}"
        let snapshot = try decodeJSON(CardRevisionSnapshot.self, from: snapshotJSON)
        let dismissed = SQLiteDatabase.columnBool(stmt, index: 11)
        let synced = SQLiteDatabase.columnBool(stmt, index: 12)
        let createdMs = SQLiteDatabase.columnInt64(stmt, index: 13) ?? Self.nowMs()

        return CardRevisionRecord(
            id: id,
            cardId: cardId,
            profileId: profileId,
            actorDeviceId: actorId,
            actorDeviceName: actorName,
            revisionKind: kind,
            label: label,
            isPinned: isPinned,
            summary: summary,
            contentHash: hash,
            snapshot: snapshot,
            conflictDismissed: dismissed,
            syncedToCloud: synced,
            createdAtMs: createdMs
        )
    }

    private func decodeTrashRow(_ stmt: OpaquePointer) -> TrashItemRecord {
        TrashItemRecord(
            id: UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 0) ?? "") ?? UUID(),
            itemType: TrashItemType(rawValue: SQLiteDatabase.columnString(stmt, index: 1) ?? "card") ?? .card,
            profileId: UUID(uuidString: SQLiteDatabase.columnString(stmt, index: 2) ?? "") ?? UUID(),
            title: SQLiteDatabase.columnString(stmt, index: 3) ?? "Deleted Item",
            cardType: SQLiteDatabase.columnString(stmt, index: 4).flatMap(CardType.init(rawValue:)),
            snapshotJSON: SQLiteDatabase.columnString(stmt, index: 5) ?? "{}",
            deletedByDevice: SQLiteDatabase.columnString(stmt, index: 6) ?? "This Mac",
            deletedAtMs: SQLiteDatabase.columnInt64(stmt, index: 7) ?? Self.nowMs(),
            expiresAtMs: SQLiteDatabase.columnInt64(stmt, index: 8),
            syncedToCloud: SQLiteDatabase.columnBool(stmt, index: 9)
        )
    }

    private func encodeJSONString<T: Encodable>(_ value: T) throws -> String {
        let data = try encoder.encode(value)
        return String(decoding: data, as: UTF8.self)
    }

    private func decodeJSON<T: Decodable>(_ type: T.Type, from string: String) throws -> T {
        try decoder.decode(type, from: Data(string.utf8))
    }

    public static func extractValidAssetIds(fromJSONString json: String, into output: inout Set<String>) {
        // Fast scan for `"imageAssetId":"<64-char-hex>"` without full Codable round-tripping across hundreds of snapshots.
        guard let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) else {
            return
        }
        collectAssetIds(from: obj, into: &output)
    }

    private static func collectAssetIds(from value: Any, into output: inout Set<String>) {
        if let dict = value as? [String: Any] {
            if let assetId = dict["imageAssetId"] as? String, ImageAssetStore.isValidAssetId(assetId) {
                output.insert(assetId)
            }
            if let vaultSha = dict["assetSha256"] as? String, ImageAssetStore.isValidAssetId(vaultSha) {
                output.insert(vaultSha)
            }
            for child in dict.values {
                collectAssetIds(from: child, into: &output)
            }
        } else if let arr = value as? [Any] {
            for item in arr {
                collectAssetIds(from: item, into: &output)
            }
        }
    }

    public static func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }

    public static func ms(from date: Date) -> Int64 {
        Int64(date.timeIntervalSince1970 * 1000)
    }

    public static func date(fromMs ms: Int64) -> Date {
        Date(timeIntervalSince1970: Double(ms) / 1000.0)
    }
}

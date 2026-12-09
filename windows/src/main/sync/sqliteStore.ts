// Unified SQLite WAL store (`summon.sqlite`) on Windows matching macOS `SummonSQLiteStore.swift`
// (`PRAGMA user_version = 1`, WAL, `synchronous = NORMAL`, `foreign_keys = ON`, `0600` perms,
// `PRAGMA quick_check(1)` corruption quarantine, `VACUUM INTO` backups, cold Version History/Trash,
// durable `sync_outbox`, and 1-time import from legacy `store.json` + `local.json`).

import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { DatabaseSync, StatementSync } from 'node:sqlite';
import {
  ALL_CARD_FIELD_GROUPS,
  CardRevisionRecord,
  CardRevisionSnapshot,
  RevisionKind,
  SyncEntityType,
  SyncMutationOperation,
  TrashItemRecord,
  WorkspaceActivityRecord,
  decideCoalescingAction,
  makeCardRevisionSnapshot,
  mergeCardDeterministic,
} from '../../shared/syncConflictResolver';
import {
  CURRENT_SCHEMA_VERSION,
  Card,
  CardDraft,
  CardLocalOverride,
  CustomTheme,
  LocalDeviceSettings,
  PortableSettings,
  PortableStoreSnapshot,
  Profile,
  SpatialZone,
  SpatialZoneTint,
  createDefaultLocalDeviceSettings,
  createDefaultProfileThemeSettings,
  createFirstLaunchSnapshot,
  decodeElementAppearanceConfig,
  decodeLocalDeviceSettings,
  decodePortableSettings,
  decodeProfile,
  decodeProfileThemeSettings,
  decodeSpatialZone,
  decodeCard,
  isCardLocalOverrideEmpty,
  isValidAssetId,
  newUpperUUID,
  profileThemeSettingsFromCustomTheme,
} from '../../shared/types';
import { DEFAULT_THEME_ID, defaultRunningGlowHexForTheme } from '../../shared/themes';

export interface SyncEntityMeta {
  syncEnabled: boolean;
  serverRev: number;
  fieldTimestamps: Record<string, number>;
}

export interface LocalSyncDeviceMetadata {
  deviceId: string;
  ownerUserId: string | null;
  syncActiveAppearance: boolean;
  shortcutLocalOverride: boolean;
  syncCursor: number;
  lastSyncedAtMs: number | null;
  cachedTier: 'free' | 'pro' | 'cloud_sync';
  cachedProUnlocked: boolean;
  cachedEntitlementStatus: 'active' | 'grace_period' | 'lapsed' | 'inactive';
  cachedEntitlementSource: 'none' | 'apple_iap' | 'stripe';
  cachedBillingInterval: 'monthly' | 'annual' | null;
  cachedCancelAtPeriodEnd: boolean;
  cachedPeriodEndMs: number | null;
  cachedArchiveUntilMs: number | null;
}

export interface SyncOutboxRecord {
  seq: number;
  mutationId: string;
  entityType: SyncEntityType;
  entityId: string;
  operation: SyncMutationOperation;
  changedFields: string[];
  payloadJSON: string;
  baseRev: number;
  clientTimestampMs: number;
  retryCount: number;
  nextRetryAtMs: number;
}

const SCHEMA_SQL = `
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
  singleton_id                    INTEGER PRIMARY KEY CHECK (singleton_id = 1),
  device_id                       TEXT NOT NULL,
  owner_user_id                   TEXT,
  shortcuts_by_os_json            TEXT NOT NULL,
  shortcut_local_override         INTEGER NOT NULL DEFAULT 0,
  launch_at_login                 INTEGER NOT NULL DEFAULT 0,
  show_in_dock_or_taskbar         INTEGER NOT NULL DEFAULT 0,
  auto_paste_enabled              INTEGER NOT NULL DEFAULT 1,
  default_terminal_shell          TEXT,
  terminal_ctrl_c_copies_selected INTEGER NOT NULL DEFAULT 1,
  last_selected_profile_id        TEXT,
  hold_to_peek_enabled            INTEGER NOT NULL DEFAULT 1,
  hold_to_peek_ms                 INTEGER NOT NULL DEFAULT 550,
  peek_shortcuts_by_os_json       TEXT NOT NULL DEFAULT '{}',
  auto_switch_profiles            INTEGER NOT NULL DEFAULT 1,
  restore_pins_on_launch          INTEGER NOT NULL DEFAULT 1,
  custom_cli_agents_json          TEXT NOT NULL DEFAULT '[]',
  has_completed_onboarding        INTEGER NOT NULL DEFAULT 0,
  developer_mode                  INTEGER NOT NULL DEFAULT 0,
  sync_cursor                     INTEGER NOT NULL DEFAULT 0,
  last_synced_at_ms               INTEGER,
  cached_tier                     TEXT NOT NULL DEFAULT 'free',
  cached_pro_unlocked             INTEGER NOT NULL DEFAULT 0,
  cached_entitlement_status       TEXT NOT NULL DEFAULT 'inactive',
  cached_entitlement_source       TEXT NOT NULL DEFAULT 'none',
  cached_billing_interval         TEXT,
  cached_cancel_at_period_end     INTEGER NOT NULL DEFAULT 0,
  cached_period_end_ms            INTEGER,
  cached_archive_until_ms         INTEGER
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
`;

export function computeRevisionContentHash(snapshot: CardRevisionSnapshot): string {
  return crypto.createHash('sha256').update(JSON.stringify(snapshot)).digest('hex');
}

export class SummonSqliteStore {
  public readonly baseDirectory: string;
  public readonly dbPath: string;
  public readonly preImportBackupPath: string;
  public recoveredFromCorruption = false;

  private db: DatabaseSync;
  private readonly stmtCache = new Map<string, StatementSync>();
  private txDepth = 0;
  private cachedDeviceId: string | null = null;
  private cachedSyncMetadata: LocalSyncDeviceMetadata | null = null;

  constructor(baseDirectory: string) {
    this.baseDirectory = baseDirectory;
    this.dbPath = path.join(baseDirectory, 'summon.sqlite');
    this.preImportBackupPath = path.join(baseDirectory, 'summon.pre-import.sqlite');
    fs.mkdirSync(baseDirectory, { recursive: true, mode: 0o700 });
    this.db = this.openWithRecovery();
  }

  /** Returns a cached compiled SQLite prepared statement so hot row upserts/queries never re-parse SQL. */
  private stmt(sql: string): StatementSync {
    let cached = this.stmtCache.get(sql);
    if (!cached) {
      cached = this.db.prepare(sql);
      this.stmtCache.set(sql, cached);
    }
    return cached;
  }

  /**
   * Executes `fn` inside an atomic `BEGIN IMMEDIATE` transaction (re-entrant via `txDepth`
   * so multi-row mutations, imports, and sync pulls compose safely into one WAL commit).
   */
  public runInTransaction<T>(fn: () => T): T {
    const isOutermost = this.txDepth === 0;
    if (isOutermost) {
      this.db.exec('BEGIN IMMEDIATE;');
    }
    this.txDepth += 1;
    try {
      const result = fn();
      this.txDepth -= 1;
      if (isOutermost) {
        this.db.exec('COMMIT;');
      }
      return result;
    } catch (err) {
      this.txDepth -= 1;
      if (isOutermost) {
        try {
          this.db.exec('ROLLBACK;');
        } catch {
          // Ignore rollback failure after closed/damaged handle
        }
      }
      throw err;
    }
  }

  /** Returns this machine's stable `deviceId` (cached in RAM after first read). */
  public getDeviceId(): string {
    if (this.cachedDeviceId) return this.cachedDeviceId;
    const id = this.getSyncMetadata().deviceId;
    this.cachedDeviceId = id;
    return id;
  }

  private openWithRecovery(): DatabaseSync {
    const hadFile = fs.existsSync(this.dbPath);
    try {
      const db = this.openAndInit(this.dbPath);
      return db;
    } catch {
      if (hadFile) {
        const stamp = Date.now();
        for (const suffix of ['', '-wal', '-shm']) {
          const src = `${this.dbPath}${suffix}`;
          if (fs.existsSync(src)) {
            fs.renameSync(src, `${this.dbPath}.corrupt-${stamp}${suffix}`);
          }
        }
        this.recoveredFromCorruption = true;
      }
      return this.openAndInit(this.dbPath);
    }
  }

  private openAndInit(filePath: string): DatabaseSync {
    const db = new DatabaseSync(filePath);
    try {
      try {
        fs.chmodSync(filePath, 0o600);
      } catch {
        // Windows ACLs ignore POSIX chmod
      }
      db.exec('PRAGMA journal_mode = WAL;');
      db.exec('PRAGMA synchronous = NORMAL;');
      db.exec('PRAGMA foreign_keys = ON;');
      db.exec('PRAGMA busy_timeout = 5000;');
      db.exec('PRAGMA temp_store = MEMORY;');

      const qc = db.prepare('PRAGMA quick_check(1);').get() as Record<string, unknown> | undefined;
      const qcVal = qc ? String(Object.values(qc)[0] ?? '').toLowerCase() : '';
      if (qcVal !== 'ok') {
        throw new Error(`PRAGMA quick_check failed: ${qcVal}`);
      }

      const verRow = db.prepare('PRAGMA user_version;').get() as { user_version?: number } | undefined;
      if ((verRow?.user_version ?? 0) < 1) {
        db.exec('BEGIN IMMEDIATE;');
        try {
          db.exec(SCHEMA_SQL);
          db.exec('PRAGMA user_version = 1;');
          db.exec('COMMIT;');
        } catch (err) {
          db.exec('ROLLBACK;');
          throw err;
        }
      } else {
        this.ensureDevV1Extensions(db);
      }
      return db;
    } catch (err) {
      db.close();
      throw err;
    }
  }

  private ensureDevV1Extensions(db: DatabaseSync): void {
    db.exec(`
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
    `);
    const colsByTable = new Map<string, Set<string>>();
    const ensureCol = (table: string, col: string, def: string) => {
      let cols = colsByTable.get(table);
      if (!cols) {
        cols = new Set(
          (db.prepare(`PRAGMA table_info(${table});`).all() as Array<{ name: string }>).map((r) => r.name)
        );
        colsByTable.set(table, cols);
      }
      if (!cols.has(col)) {
        db.exec(`ALTER TABLE ${table} ADD COLUMN ${col} ${def};`);
        cols.add(col);
      }
    };
    ensureCol('profiles', 'app_bindings_json', "TEXT NOT NULL DEFAULT '[]'");
    ensureCol('profiles', 'theme_settings_json', 'TEXT');
    ensureCol('zones', 'tint', "TEXT NOT NULL DEFAULT 'neutral'");
    ensureCol('zones', 'zone_description', "TEXT NOT NULL DEFAULT ''");
    ensureCol('zones', 'surface_style', "TEXT NOT NULL DEFAULT 'frosted_blur'");
    ensureCol('zones', 'background_color_hex', 'TEXT');
    ensureCol('zones', 'foreground_color_hex', 'TEXT');
    ensureCol('zones', 'dark_background_color_hex', 'TEXT');
    ensureCol('zones', 'dark_foreground_color_hex', 'TEXT');
    ensureCol('zones', 'color_preset_id', 'TEXT');
    ensureCol('zones', 'appearance_json', 'TEXT');
    ensureCol('zones', 'extra_fields_json', "TEXT NOT NULL DEFAULT '{}'");
    ensureCol('zones', 'is_minimized', 'INTEGER NOT NULL DEFAULT 0');
    ensureCol('zones', 'minimized_card_ids_json', "TEXT NOT NULL DEFAULT '[]'");
    ensureCol('cards', 'presets_json', "TEXT NOT NULL DEFAULT '[]'");
    ensureCol('cards', 'type_payload_json', "TEXT NOT NULL DEFAULT '{}'");
    ensureCol('cards', 'dark_background_color_hex', 'TEXT');
    ensureCol('cards', 'dark_foreground_color_hex', 'TEXT');
    ensureCol('cards', 'appearance_json', 'TEXT');
    ensureCol('local_device_state', 'hold_to_peek_enabled', 'INTEGER NOT NULL DEFAULT 1');
    ensureCol('local_device_state', 'hold_to_peek_ms', 'INTEGER NOT NULL DEFAULT 550');
    ensureCol('local_device_state', 'peek_shortcuts_by_os_json', "TEXT NOT NULL DEFAULT '{}'");
    ensureCol('local_device_state', 'auto_switch_profiles', 'INTEGER NOT NULL DEFAULT 1');
    ensureCol('local_device_state', 'restore_pins_on_launch', 'INTEGER NOT NULL DEFAULT 1');
    ensureCol('local_device_state', 'custom_cli_agents_json', "TEXT NOT NULL DEFAULT '[]'");
    ensureCol('local_device_state', 'has_completed_onboarding', 'INTEGER NOT NULL DEFAULT 0');
    ensureCol('local_device_state', 'developer_mode', 'INTEGER NOT NULL DEFAULT 0');
    ensureCol('local_device_state', 'cached_tier', "TEXT NOT NULL DEFAULT 'free'");
    ensureCol('local_device_state', 'cached_pro_unlocked', 'INTEGER NOT NULL DEFAULT 0');
    ensureCol('local_device_state', 'cached_billing_interval', 'TEXT');
    ensureCol('local_device_state', 'cached_cancel_at_period_end', 'INTEGER NOT NULL DEFAULT 0');
    ensureCol('local_device_state', 'cached_period_end_ms', 'INTEGER');
    ensureCol('card_local_overrides', 'bookmarks_by_key_json', "TEXT NOT NULL DEFAULT '{}'");
    ensureCol('card_local_overrides', 'last_placeholder_values_json', "TEXT NOT NULL DEFAULT '{}'");
    ensureCol('card_local_overrides', 'recent_placeholder_values_json', "TEXT NOT NULL DEFAULT '{}'");
    ensureCol('card_local_overrides', 'pinned_state_json', 'TEXT');
  }

  public checkpointWal(): void {
    try {
      this.db.exec('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch {
      // Best effort checkpoint
    }
  }

  public closeAndCheckpoint(): void {
    this.checkpointWal();
    this.stmtCache.clear();
    this.db.close();
  }

  public vacuumInto(destPath: string = this.preImportBackupPath): void {
    if (fs.existsSync(destPath)) fs.unlinkSync(destPath);
    const escaped = destPath.replace(/'/g, "''");
    this.db.exec(`VACUUM INTO '${escaped}';`);
    try {
      fs.chmodSync(destPath, 0o600);
    } catch {
      // Ignore on win32
    }
  }

  /** Imports existing legacy `store.json` + `local.json` once if `summon.sqlite` has zero profiles. */
  public importLegacyJsonIfEmpty(): boolean {
    const row = this.db.prepare('SELECT COUNT(*) AS cnt FROM profiles;').get() as { cnt: number };
    if (row.cnt > 0) return false;

    const legacyStorePath = path.join(this.baseDirectory, 'store.json');
    const legacyLocalPath = path.join(this.baseDirectory, 'local.json');
    if (!fs.existsSync(legacyStorePath)) return false;

    try {
      const rawStore = JSON.parse(fs.readFileSync(legacyStorePath, 'utf8')) as Record<string, unknown>;
      const profiles = (Array.isArray(rawStore.profiles) ? rawStore.profiles : [])
        .map(decodeProfile)
        .filter((p): p is Profile => p !== null);
      if (profiles.length === 0) return false;

      const profileIds = new Set(profiles.map((p) => p.id));
      const zones = (Array.isArray(rawStore.zones) ? rawStore.zones : [])
        .map(decodeSpatialZone)
        .filter((z): z is SpatialZone => z !== null && profileIds.has(z.profileId));
      const cards = (Array.isArray(rawStore.cards) ? rawStore.cards : [])
        .map(decodeCard)
        .filter((c): c is Card => c !== null && profileIds.has(c.profileId));
      const settings = decodePortableSettings(rawStore.settings);

      let local = createDefaultLocalDeviceSettings(profiles[0].id);
      if (fs.existsSync(legacyLocalPath)) {
        try {
          local = decodeLocalDeviceSettings(JSON.parse(fs.readFileSync(legacyLocalPath, 'utf8')));
        } catch {
          // Keep defaults
        }
      }

      this.replaceWorkspaceAtomic(
        { schemaVersion: CURRENT_SCHEMA_VERSION, profiles, zones, cards, settings },
        local,
        this.getSyncMetadata()
      );
      return true;
    } catch {
      return false;
    }
  }

  public replaceWorkspaceAtomic(
    portable: PortableStoreSnapshot,
    local: LocalDeviceSettings,
    syncMeta: LocalSyncDeviceMetadata
  ): void {
    const nowMs = Date.now();
    this.runInTransaction(() => {
      // Upsert surviving rows before pruning removed IDs so ON DELETE CASCADE never wipes
      // machine-local card_local_overrides or card_drafts for cards that still exist.
      const upsertProfile = this.stmt(`
        INSERT INTO profiles (id, name, created_at_ms, updated_at_ms, creation_order, master_list_frame_json, master_list_scroll_offset, app_bindings_json, theme_settings_json, sync_enabled, server_rev, field_timestamps_json, extra_fields_json)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 1, 0, '{}', ?)
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          updated_at_ms = excluded.updated_at_ms,
          creation_order = excluded.creation_order,
          master_list_frame_json = excluded.master_list_frame_json,
          master_list_scroll_offset = excluded.master_list_scroll_offset,
          app_bindings_json = excluded.app_bindings_json,
          theme_settings_json = excluded.theme_settings_json,
          extra_fields_json = excluded.extra_fields_json;
      `);
      const survivingProfileIds = new Set<string>();
      for (const p of portable.profiles) {
        survivingProfileIds.add(p.id);
        upsertProfile.run(
          p.id,
          p.name,
          Date.parse(p.createdAt) || nowMs,
          nowMs,
          p.creationOrder,
          JSON.stringify(p.masterListFrame),
          p.masterListScrollOffset,
          JSON.stringify(p.appBindings ?? []),
          p.themeSettings ? JSON.stringify(p.themeSettings) : null,
          JSON.stringify(p._unknownFields ?? {})
        );
      }

      const upsertZone = this.stmt(`
        INSERT INTO zones (
          id, profile_id, title, zone_description, tint, surface_style,
          background_color_hex, foreground_color_hex, dark_background_color_hex, dark_foreground_color_hex, color_preset_id,
          appearance_json,
          expanded_frame_json, collapsed_frame_json,
          is_minimized, minimized_card_ids_json, z_index, server_rev, field_timestamps_json, extra_fields_json, created_at_ms, updated_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, '{}', ?, ?, ?)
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
          extra_fields_json = excluded.extra_fields_json,
          updated_at_ms = excluded.updated_at_ms;
      `);
      const survivingZoneIds = new Set<string>();
      for (const z of portable.zones ?? []) {
        if (!survivingProfileIds.has(z.profileId)) continue;
        survivingZoneIds.add(z.id);
        upsertZone.run(
          z.id,
          z.profileId,
          z.title,
          z.zoneDescription ?? '',
          z.tint,
          z.surfaceStyle ?? 'frosted_blur',
          z.backgroundColorHex ?? null,
          z.foregroundColorHex ?? null,
          z.darkBackgroundColorHex ?? null,
          z.darkForegroundColorHex ?? null,
          z.colorPresetId ?? null,
          z.appearance ? JSON.stringify(z.appearance) : null,
          JSON.stringify(z.expandedFrame),
          JSON.stringify(z.collapsedFrame),
          z.isMinimized ? 1 : 0,
          JSON.stringify(z.minimizedCardIds ?? []),
          z.zIndex,
          JSON.stringify(z._unknownFields ?? {}),
          Date.parse(z.createdAt) || nowMs,
          Date.parse(z.updatedAt) || nowMs
        );
      }

      const upsertCard = this.stmt(`
        INSERT INTO cards (
          id, profile_id, card_type, title, card_description, segments_json,
          label_mode, show_title_on_card, symbol_name, image_asset_id,
          terminal_directory, terminal_command, terminal_shell, show_mini_terminal,
          browser_url, browser_expanded_frame_json, presets_json, type_payload_json,
          background_color_hex, foreground_color_hex, dark_background_color_hex, dark_foreground_color_hex, color_preset_id,
          appearance_json,
          is_dedicated_visible, has_been_displayed, frame_json, z_index,
          sync_mode, server_rev, field_timestamps_json, extra_fields_json, created_at_ms, updated_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', 0, '{}', ?, ?, ?)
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
          extra_fields_json = excluded.extra_fields_json,
          updated_at_ms = excluded.updated_at_ms;
      `);
      const survivingCardIds = new Set<string>();
      for (const c of portable.cards) {
        survivingCardIds.add(c.id);
        upsertCard.run(
          c.id,
          c.profileId,
          c.cardType,
          c.title,
          c.cardDescription,
          JSON.stringify(c.segments),
          c.labelMode,
          c.showTitleOnCard ? 1 : 0,
          c.symbolName ?? null,
          c.imageAssetId ?? null,
          c.terminalDirectory,
          c.terminalCommand,
          c.terminalShell ?? null,
          c.showMiniTerminalOnCard ? 1 : 0,
          c.browserURL,
          c.browserExpandedFrame ? JSON.stringify(c.browserExpandedFrame) : null,
          JSON.stringify(c.presets ?? []),
          JSON.stringify(c.typePayload ?? {}),
          c.backgroundColorHex,
          c.foregroundColorHex,
          c.darkBackgroundColorHex ?? null,
          c.darkForegroundColorHex ?? null,
          c.colorPresetId ?? null,
          c.appearance ? JSON.stringify(c.appearance) : null,
          c.isDedicatedVisible ? 1 : 0,
          c.hasBeenDisplayedOnCanvas ? 1 : 0,
          JSON.stringify(c.frame),
          c.zIndex,
          JSON.stringify(c._unknownFields ?? {}),
          Date.parse(c.createdAt) || nowMs,
          Date.parse(c.updatedAt) || nowMs
        );
      }

      const existingCardIds = (
        this.db.prepare('SELECT id FROM cards;').all() as Array<{ id: string }>
      ).map((r) => r.id);
      const delCard = this.db.prepare('DELETE FROM cards WHERE id = ?;');
      for (const id of existingCardIds) {
        if (!survivingCardIds.has(id)) delCard.run(id);
      }

      const existingZoneIds = (
        this.db.prepare('SELECT id FROM zones;').all() as Array<{ id: string }>
      ).map((r) => r.id);
      const delZone = this.db.prepare('DELETE FROM zones WHERE id = ?;');
      for (const id of existingZoneIds) {
        if (!survivingZoneIds.has(id)) delZone.run(id);
      }

      const existingProfileIds = (
        this.db.prepare('SELECT id FROM profiles;').all() as Array<{ id: string }>
      ).map((r) => r.id);
      const delProfile = this.db.prepare('DELETE FROM profiles WHERE id = ?;');
      for (const id of existingProfileIds) {
        if (!survivingProfileIds.has(id)) delProfile.run(id);
      }

      const upsertTheme = this.db.prepare(`
        INSERT INTO custom_themes (id, name, payload_json, server_rev, field_timestamps_json, created_at_ms, updated_at_ms)
        VALUES (?, ?, ?, 0, '{}', ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          payload_json = excluded.payload_json,
          updated_at_ms = excluded.updated_at_ms;
      `);
      const survivingThemeIds = new Set<string>();
      for (const t of portable.settings.customThemes) {
        survivingThemeIds.add(t.id);
        upsertTheme.run(t.id, t.name, JSON.stringify(t), Date.parse(t.createdAt) || nowMs, Date.parse(t.updatedAt) || nowMs);
      }
      const existingThemeIds = (
        this.db.prepare('SELECT id FROM custom_themes;').all() as Array<{ id: string }>
      ).map((r) => r.id);
      const delTheme = this.db.prepare('DELETE FROM custom_themes WHERE id = ?;');
      for (const id of existingThemeIds) {
        if (!survivingThemeIds.has(id)) delTheme.run(id);
      }

      this.db
        .prepare(`
          INSERT INTO portable_settings (singleton_id, payload_json, sync_active_appearance, server_rev, field_timestamps_json, updated_at_ms)
          VALUES (1, ?, ?, 0, '{}', ?)
          ON CONFLICT(singleton_id) DO UPDATE SET
            payload_json = excluded.payload_json,
            sync_active_appearance = excluded.sync_active_appearance,
            updated_at_ms = excluded.updated_at_ms;
        `)
        .run(JSON.stringify({ ...portable.settings, customThemes: [] }), syncMeta.syncActiveAppearance ? 1 : 0, nowMs);

      this.saveLocalAndSyncMetaInternal(local, syncMeta);

      // Sync local card overrides & drafts for surviving cards cleanly (pruning cleared overrides/drafts!)
      const activeOverrideCardIds = new Set<string>();
      const upsertOverride = this.db.prepare(`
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
      `);
      for (const [cardId, ov] of Object.entries(local.cardLocalOverrides)) {
        if (!survivingCardIds.has(cardId)) continue;
        if (isCardLocalOverrideEmpty(ov)) continue;
        activeOverrideCardIds.add(cardId);
        upsertOverride.run(
          cardId,
          ov.terminalDirectoryOverride ?? null,
          ov.terminalShellOverride ?? null,
          JSON.stringify(ov.bookmarksByKey ?? {}),
          JSON.stringify(ov.lastPlaceholderValues ?? {}),
          JSON.stringify(ov.recentPlaceholderValues ?? {}),
          ov.pinnedState ? JSON.stringify(ov.pinnedState) : null
        );
      }
      const existingOvRows = this.db.prepare('SELECT card_id FROM card_local_overrides;').all() as Array<{ card_id: string }>;
      const delOverride = this.db.prepare('DELETE FROM card_local_overrides WHERE card_id = ?;');
      for (const row of existingOvRows) {
        if (!activeOverrideCardIds.has(String(row.card_id))) {
          delOverride.run(String(row.card_id));
        }
      }

      const activeDraftCardIds = new Set<string>();
      const upsertDraft = this.db.prepare(`
        INSERT INTO card_drafts (card_id, profile_id, unfinished_title, updated_at_ms)
        VALUES (?, ?, ?, ?)
        ON CONFLICT(card_id) DO UPDATE SET
          profile_id = excluded.profile_id,
          unfinished_title = excluded.unfinished_title,
          updated_at_ms = excluded.updated_at_ms;
      `);
      for (const d of local.drafts) {
        if (!survivingCardIds.has(d.cardId) || !survivingProfileIds.has(d.profileId)) continue;
        activeDraftCardIds.add(d.cardId);
        upsertDraft.run(d.cardId, d.profileId, d.unfinishedTitle ?? null, Date.parse(d.updatedAt) || nowMs);
      }
      const existingDraftRows = this.db.prepare('SELECT card_id FROM card_drafts;').all() as Array<{ card_id: string }>;
      const delDraft = this.db.prepare('DELETE FROM card_drafts WHERE card_id = ?;');
      for (const row of existingDraftRows) {
        if (!activeDraftCardIds.has(String(row.card_id))) {
          delDraft.run(String(row.card_id));
        }
      }
    });
  }

  /**
   * Drops the untouched first-launch default `"Personal"` placeholder before live cloud workspaces
   * hydrate so cloud workspaces keep their exact original names and active selection.
   */
  public dropUntouchedDefaultPlaceholderIfNeeded(incomingLiveProfileIds: ReadonlySet<string>): void {
    if (incomingLiveProfileIds.size === 0) return;
    const profiles = this.stmt('SELECT id, name FROM profiles;').all() as Array<{ id: string; name: string }>;
    if (profiles.length !== 1 || profiles[0].name !== 'Personal') return;
    if (incomingLiveProfileIds.has(profiles[0].id)) return;
    const cardCount = Number(
      (this.stmt('SELECT COUNT(*) AS c FROM cards;').get() as { c?: number } | undefined)?.c ?? 0
    );
    const themeCount = Number(
      (this.stmt('SELECT COUNT(*) AS c FROM custom_themes;').get() as { c?: number } | undefined)?.c ?? 0
    );
    if (cardCount === 0 && themeCount === 0) {
      this.stmt('DELETE FROM profiles WHERE id = ?;').run(profiles[0].id);
    }
  }

  private hasPendingOutboxMutation(entityType: SyncEntityType, entityId: string): boolean {
    const row = this.stmt('SELECT 1 FROM sync_outbox WHERE entity_type = ? AND entity_id = ? LIMIT 1;').get(
      entityType,
      entityId
    );
    return Boolean(row);
  }

  /** Persists a pulled remote workspace delta directly into `profiles` (or deletes it on remote soft-delete). */
  public applyPulledProfile(
    profile: Profile,
    meta: { serverRev: number; fieldTimestamps: Record<string, number>; deletedAtMs: number | null }
  ): void {
    const existingRow = this.stmt('SELECT sync_enabled, theme_settings_json FROM profiles WHERE id = ?;').get(
      profile.id
    ) as { sync_enabled?: number; theme_settings_json?: string | null } | undefined;
    if (existingRow && Number(existingRow.sync_enabled ?? 1) === 0) {
      // Never clobber an explicit Local-Only workspace during cloud pull.
      return;
    }
    if (meta.deletedAtMs === null && this.hasPendingOutboxMutation('workspace', profile.id)) {
      // Preserve in-flight local edits queued for push; next push reconciles with serverRev.
      return;
    }
    if (meta.deletedAtMs !== null) {
      // Preserve any local-only cards inside the deleted remote workspace by converting the workspace
      // to local-only and deleting only its synced cards; also never leave 0 profiles in the store.
      const localOnlyCount = Number(
        (
          this.stmt("SELECT COUNT(*) AS c FROM cards WHERE profile_id = ? AND sync_mode = 'local_only';").get(profile.id) as
            | { c?: number }
            | undefined
        )?.c ?? 0
      );
      if (localOnlyCount > 0) {
        this.stmt("DELETE FROM cards WHERE profile_id = ? AND sync_mode != 'local_only';").run(profile.id);
        this.stmt("UPDATE profiles SET sync_enabled = 0, server_rev = 0, field_timestamps_json = '{}' WHERE id = ?;").run(
          profile.id
        );
        return;
      }
      const totalProfiles = Number(
        (this.stmt('SELECT COUNT(*) AS c FROM profiles;').get() as { c?: number } | undefined)?.c ?? 0
      );
      if (totalProfiles <= 1) {
        this.stmt('DELETE FROM cards WHERE profile_id = ?;').run(profile.id);
        this.stmt('DELETE FROM zones WHERE profile_id = ?;').run(profile.id);
        this.stmt("UPDATE profiles SET sync_enabled = 0, server_rev = 0, field_timestamps_json = '{}' WHERE id = ?;").run(
          profile.id
        );
        return;
      }
      this.stmt('DELETE FROM profiles WHERE id = ?;').run(profile.id);
      return;
    }
    const nowMs = Date.now();
    const themeSettingsJson = profile.themeSettings
      ? JSON.stringify(profile.themeSettings)
      : (existingRow?.theme_settings_json ?? JSON.stringify(createDefaultProfileThemeSettings()));
    this.stmt(`
      INSERT INTO profiles (
        id, name, created_at_ms, updated_at_ms, creation_order,
        master_list_frame_json, master_list_scroll_offset, app_bindings_json,
        theme_settings_json, sync_enabled, server_rev, field_timestamps_json, extra_fields_json
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        updated_at_ms = excluded.updated_at_ms,
        creation_order = excluded.creation_order,
        master_list_frame_json = excluded.master_list_frame_json,
        master_list_scroll_offset = excluded.master_list_scroll_offset,
        app_bindings_json = excluded.app_bindings_json,
        theme_settings_json = excluded.theme_settings_json,
        sync_enabled = 1,
        server_rev = excluded.server_rev,
        field_timestamps_json = excluded.field_timestamps_json,
        extra_fields_json = excluded.extra_fields_json;
    `).run(
      profile.id,
      profile.name,
      Date.parse(profile.createdAt) || nowMs,
      nowMs,
      profile.creationOrder,
      JSON.stringify(profile.masterListFrame),
      profile.masterListScrollOffset,
      JSON.stringify(profile.appBindings ?? []),
      themeSettingsJson,
      meta.serverRev,
      JSON.stringify(meta.fieldTimestamps),
      JSON.stringify(profile._unknownFields ?? {})
    );
  }

  /** Persists a pulled remote Spatial Zone delta directly into `zones` (or deletes it on remote soft-delete). */
  public applyPulledZone(
    zone: SpatialZone,
    meta: { serverRev: number; fieldTimestamps: Record<string, number>; deletedAtMs: number | null }
  ): void {
    if (meta.deletedAtMs === null && this.hasPendingOutboxMutation('zone', zone.id)) {
      return;
    }
    if (meta.deletedAtMs !== null) {
      this.stmt('DELETE FROM zones WHERE id = ?;').run(zone.id);
      return;
    }
    const parent = this.stmt('SELECT sync_enabled FROM profiles WHERE id = ?;').get(zone.profileId) as
      | { sync_enabled?: number }
      | undefined;
    if (!parent || Number(parent.sync_enabled ?? 1) === 0) return;
    const nowMs = Date.now();
    this.stmt(`
      INSERT INTO zones (
        id, profile_id, title, zone_description, tint, surface_style,
        background_color_hex, foreground_color_hex, dark_background_color_hex, dark_foreground_color_hex, color_preset_id,
        appearance_json,
        expanded_frame_json, collapsed_frame_json,
        is_minimized, minimized_card_ids_json, z_index, server_rev, field_timestamps_json, extra_fields_json, created_at_ms, updated_at_ms
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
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
        extra_fields_json = excluded.extra_fields_json,
        updated_at_ms = excluded.updated_at_ms;
    `).run(
      zone.id,
      zone.profileId,
      zone.title,
      zone.zoneDescription ?? '',
      zone.tint,
      zone.surfaceStyle ?? 'frosted_blur',
      zone.backgroundColorHex ?? null,
      zone.foregroundColorHex ?? null,
      zone.darkBackgroundColorHex ?? null,
      zone.darkForegroundColorHex ?? null,
      zone.colorPresetId ?? null,
      zone.appearance ? JSON.stringify(zone.appearance) : null,
      JSON.stringify(zone.expandedFrame),
      JSON.stringify(zone.collapsedFrame),
      zone.isMinimized ? 1 : 0,
      JSON.stringify(zone.minimizedCardIds ?? []),
      zone.zIndex,
      meta.serverRev,
      JSON.stringify(meta.fieldTimestamps),
      JSON.stringify(zone._unknownFields ?? {}),
      Date.parse(zone.createdAt) || nowMs,
      Date.parse(zone.updatedAt) || nowMs
    );
  }

  /** Persists a pulled remote card delta directly into `cards` (protecting `local_only` & in-flight local edits). */
  public applyPulledCard(
    card: Card,
    meta: { serverRev: number; fieldTimestamps: Record<string, number>; deletedAtMs: number | null }
  ): void {
    const existingRow = this.stmt('SELECT * FROM cards WHERE id = ?;').get(card.id) as Record<string, unknown> | undefined;
    if (existingRow && String(existingRow.sync_mode ?? 'synced') === 'local_only') {
      // Never overwrite or delete a Local-Only card via remote pull.
      return;
    }
    if (meta.deletedAtMs !== null) {
      if (this.hasPendingOutboxMutation('card', card.id)) {
        // Local device has unpushed edits on this card; keep local copy so next push revives cleanly.
        return;
      }
      this.stmt('DELETE FROM cards WHERE id = ?;').run(card.id);
      return;
    }
    const parent = this.stmt('SELECT sync_enabled FROM profiles WHERE id = ?;').get(card.profileId) as
      | { sync_enabled?: number }
      | undefined;
    if (!parent || Number(parent.sync_enabled ?? 1) === 0) return;

    let cardToPersist = card;
    let mergedFieldTimestamps = meta.fieldTimestamps;
    let mergedServerRev = meta.serverRev;
    if (existingRow && this.hasPendingOutboxMutation('card', card.id)) {
      // Deterministic field-level conflict merge preserving in-flight local edits + saving conflict backup if needed!
      const localCard = this.decodeCardRowSafe(existingRow);
      if (localCard) {
        let localFieldTs: Record<string, number> = {};
        try {
          const parsed = JSON.parse(String(existingRow.field_timestamps_json ?? '{}'));
          if (parsed && typeof parsed === 'object') localFieldTs = parsed as Record<string, number>;
        } catch {
          localFieldTs = {};
        }
        const localServerRev = Number(existingRow.server_rev ?? 0);
        const maxLocalTs = Math.max(Date.parse(localCard.updatedAt) || 0, ...Object.values(localFieldTs), 0);
        const outcome = mergeCardDeterministic(
          {
            card,
            serverRev: meta.serverRev,
            deletedAtMs: null,
            fieldTimestamps: meta.fieldTimestamps,
          },
          {
            baseRev: localServerRev,
            clientTimestampMs: maxLocalTs || Date.now(),
            actorDeviceId: this.getSyncMetadata().deviceId,
            actorDeviceName: os.hostname(),
            changedFields: ALL_CARD_FIELD_GROUPS,
            incomingCard: localCard,
          }
        );
        cardToPersist = outcome.winningCard;
        mergedFieldTimestamps = outcome.updatedFieldTimestamps;
        mergedServerRev = Math.max(meta.serverRev, outcome.newServerRev);
        if (outcome.conflictBackup) {
          this.upsertRevision(outcome.conflictBackup);
        }
      }
    }

    const nowMs = Date.now();
    this.stmt(`
      INSERT INTO cards (
        id, profile_id, card_type, title, card_description, segments_json,
        label_mode, show_title_on_card, symbol_name, image_asset_id,
        terminal_directory, terminal_command, terminal_shell, show_mini_terminal,
        browser_url, browser_expanded_frame_json, presets_json, type_payload_json,
        background_color_hex, foreground_color_hex, dark_background_color_hex, dark_foreground_color_hex, color_preset_id,
        appearance_json,
        is_dedicated_visible, has_been_displayed, frame_json, z_index,
        sync_mode, server_rev, field_timestamps_json, extra_fields_json, created_at_ms, updated_at_ms
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', ?, ?, ?, ?, ?)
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
        sync_mode = CASE WHEN cards.sync_mode = 'local_only' THEN 'local_only' ELSE 'synced' END,
        server_rev = excluded.server_rev,
        field_timestamps_json = excluded.field_timestamps_json,
        extra_fields_json = excluded.extra_fields_json,
        updated_at_ms = excluded.updated_at_ms;
    `).run(
      cardToPersist.id,
      cardToPersist.profileId,
      cardToPersist.cardType,
      cardToPersist.title,
      cardToPersist.cardDescription,
      JSON.stringify(cardToPersist.segments),
      cardToPersist.labelMode,
      cardToPersist.showTitleOnCard ? 1 : 0,
      cardToPersist.symbolName ?? null,
      cardToPersist.imageAssetId ?? null,
      cardToPersist.terminalDirectory,
      cardToPersist.terminalCommand,
      cardToPersist.terminalShell ?? null,
      cardToPersist.showMiniTerminalOnCard ? 1 : 0,
      cardToPersist.browserURL,
      cardToPersist.browserExpandedFrame ? JSON.stringify(cardToPersist.browserExpandedFrame) : null,
      JSON.stringify(cardToPersist.presets ?? []),
      JSON.stringify(cardToPersist.typePayload ?? {}),
      cardToPersist.backgroundColorHex,
      cardToPersist.foregroundColorHex,
      cardToPersist.darkBackgroundColorHex ?? null,
      cardToPersist.darkForegroundColorHex ?? null,
      cardToPersist.colorPresetId ?? null,
      cardToPersist.appearance ? JSON.stringify(cardToPersist.appearance) : null,
      cardToPersist.isDedicatedVisible ? 1 : 0,
      cardToPersist.hasBeenDisplayedOnCanvas ? 1 : 0,
      JSON.stringify(cardToPersist.frame),
      cardToPersist.zIndex,
      mergedServerRev,
      JSON.stringify(mergedFieldTimestamps),
      JSON.stringify(cardToPersist._unknownFields ?? {}),
      Date.parse(cardToPersist.createdAt) || nowMs,
      Date.parse(cardToPersist.updatedAt) || nowMs
    );
  }

  private safeJsonParse<T>(raw: unknown, fallback: T): T {
    if (typeof raw !== 'string' || !raw.trim()) return fallback;
    try {
      return JSON.parse(raw) as T;
    } catch {
      return fallback;
    }
  }

  private decodeCardRowSafe(r: Record<string, unknown>): Card | null {
    const rawPayloadStr = String(r.type_payload_json ?? '{}');
    let parsedPayload: Card['typePayload'] = null;
    if (rawPayloadStr && rawPayloadStr !== '{}') {
      const parsed = this.safeJsonParse<Record<string, unknown> | null>(rawPayloadStr, null);
      if (parsed && typeof parsed === 'object' && Object.keys(parsed).length > 0) {
        parsedPayload = parsed as unknown as Card['typePayload'];
      }
    }
    const frame = this.safeJsonParse(r.frame_json, { x: 40, y: 40, width: 220, height: 112 });
    const extraFields = this.safeJsonParse<Record<string, unknown>>(r.extra_fields_json, {});
    const hasExtra = extraFields && typeof extraFields === 'object' && Object.keys(extraFields).length > 0;
    return {
      id: String(r.id),
      profileId: String(r.profile_id),
      cardType: String(r.card_type) as Card['cardType'],
      title: String(r.title),
      cardDescription: String(r.card_description ?? ''),
      segments: this.safeJsonParse(r.segments_json, []),
      labelMode: String(r.label_mode ?? 'text') as Card['labelMode'],
      showTitleOnCard: Number(r.show_title_on_card) !== 0,
      symbolName: r.symbol_name ? String(r.symbol_name) : null,
      imageAssetId: r.image_asset_id ? String(r.image_asset_id) : null,
      terminalDirectory: String(r.terminal_directory ?? ''),
      terminalCommand: String(r.terminal_command ?? ''),
      terminalShell: r.terminal_shell ? String(r.terminal_shell) : null,
      showMiniTerminalOnCard: Number(r.show_mini_terminal) !== 0,
      browserURL: String(r.browser_url ?? 'https://google.com'),
      browserExpandedFrame: r.browser_expanded_frame_json ? this.safeJsonParse(r.browser_expanded_frame_json, null) : null,
      presets: this.safeJsonParse(r.presets_json, []),
      typePayload: parsedPayload,
      backgroundColorHex: String(r.background_color_hex),
      foregroundColorHex: String(r.foreground_color_hex),
      darkBackgroundColorHex: r.dark_background_color_hex ? String(r.dark_background_color_hex) : null,
      darkForegroundColorHex: r.dark_foreground_color_hex ? String(r.dark_foreground_color_hex) : null,
      colorPresetId: r.color_preset_id ? String(r.color_preset_id) : null,
      appearance: r.appearance_json ? decodeElementAppearanceConfig(this.safeJsonParse(r.appearance_json, null)) : null,
      isDedicatedVisible: Number(r.is_dedicated_visible) !== 0,
      hasBeenDisplayedOnCanvas: Number(r.has_been_displayed) !== 0,
      frame,
      zIndex: Number(r.z_index ?? 0),
      createdAt: new Date(Number(r.created_at_ms)).toISOString(),
      updatedAt: new Date(Number(r.updated_at_ms)).toISOString(),
      ...(hasExtra ? { _unknownFields: extraFields } : {}),
    };
  }

  /** Persists a pulled remote custom theme delta directly into `custom_themes` (or removes it on delete). */
  public applyPulledCustomTheme(
    theme: CustomTheme,
    meta: { serverRev: number; deletedAtMs: number | null }
  ): void {
    if (meta.deletedAtMs !== null) {
      const existingRow = this.stmt('SELECT payload_json FROM custom_themes WHERE id = ?;').get(theme.id) as
        | { payload_json?: string }
        | undefined;
      let fallbackBase = DEFAULT_THEME_ID;
      if (existingRow?.payload_json) {
        try {
          const removed = JSON.parse(existingRow.payload_json) as { baseThemeId?: string };
          if (typeof removed.baseThemeId === 'string' && removed.baseThemeId) {
            fallbackBase = removed.baseThemeId;
          }
        } catch {
          // Ignore malformed theme JSON
        }
      }
      this.stmt('DELETE FROM custom_themes WHERE id = ?;').run(theme.id);
      const profileRows = this.db.prepare('SELECT id, theme_settings_json FROM profiles;').all() as Array<{
        id?: string;
        theme_settings_json?: string | null;
      }>;
      for (const pRow of profileRows) {
        if (!pRow.id || !pRow.theme_settings_json) continue;
        try {
          const parsedTheme = decodeProfileThemeSettings(JSON.parse(pRow.theme_settings_json));
          if (parsedTheme && parsedTheme.themeId === theme.id) {
            const reverted = {
              ...parsedTheme,
              themeId: fallbackBase,
              surfaceEffect: 'themeDefault' as const,
              runningGlowColorHex: defaultRunningGlowHexForTheme(fallbackBase),
              themeOverrides: {},
              hasUnsavedThemeEdits: false,
            };
            this.stmt('UPDATE profiles SET theme_settings_json = ?, updated_at_ms = ? WHERE id = ?;').run(
              JSON.stringify(reverted),
              Date.now(),
              pRow.id
            );
          }
        } catch {
          // Ignore malformed profile theme JSON
        }
      }
      const settingsRow = this.stmt('SELECT payload_json FROM portable_settings WHERE singleton_id = 1;').get() as
        | { payload_json?: string }
        | undefined;
      if (settingsRow?.payload_json) {
        try {
          const parsed = JSON.parse(settingsRow.payload_json) as Record<string, unknown>;
          if (parsed.themeId === theme.id) {
            parsed.themeId = fallbackBase;
            this.stmt('UPDATE portable_settings SET payload_json = ?, updated_at_ms = ? WHERE singleton_id = 1;').run(
              JSON.stringify(parsed),
              Date.now()
            );
          }
        } catch {
          // Ignore malformed settings JSON
        }
      }
      const cardRows = this.db.prepare('SELECT id, appearance_json FROM cards WHERE appearance_json IS NOT NULL;').all() as Array<{
        id?: string;
        appearance_json?: string | null;
      }>;
      for (const cRow of cardRows) {
        if (!cRow.id || !cRow.appearance_json) continue;
        const parsedApp = decodeElementAppearanceConfig(this.safeJsonParse(cRow.appearance_json, null));
        if (parsedApp && parsedApp.source === 'theme' && parsedApp.themeId === theme.id) {
          this.stmt('UPDATE cards SET appearance_json = ?, updated_at_ms = ? WHERE id = ?;').run(
            JSON.stringify({ source: 'theme', themeId: fallbackBase }),
            Date.now(),
            cRow.id
          );
        }
      }
      const zoneRows = this.db.prepare('SELECT id, appearance_json FROM zones WHERE appearance_json IS NOT NULL;').all() as Array<{
        id?: string;
        appearance_json?: string | null;
      }>;
      for (const zRow of zoneRows) {
        if (!zRow.id || !zRow.appearance_json) continue;
        const parsedApp = decodeElementAppearanceConfig(this.safeJsonParse(zRow.appearance_json, null));
        if (parsedApp && parsedApp.source === 'theme' && parsedApp.themeId === theme.id) {
          this.stmt('UPDATE zones SET appearance_json = ?, updated_at_ms = ? WHERE id = ?;').run(
            JSON.stringify({ source: 'theme', themeId: fallbackBase }),
            Date.now(),
            zRow.id
          );
        }
      }
      return;
    }
    const nowMs = Date.now();
    this.stmt(`
      INSERT INTO custom_themes (id, name, payload_json, server_rev, field_timestamps_json, created_at_ms, updated_at_ms)
      VALUES (?, ?, ?, ?, '{}', ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        payload_json = excluded.payload_json,
        server_rev = excluded.server_rev,
        updated_at_ms = excluded.updated_at_ms;
    `).run(
      theme.id,
      theme.name,
      JSON.stringify(theme),
      meta.serverRev,
      Date.parse(theme.createdAt) || nowMs,
      Date.parse(theme.updatedAt) || nowMs
    );
    const refreshed = profileThemeSettingsFromCustomTheme(theme);
    const profileRows = this.db.prepare('SELECT id, theme_settings_json FROM profiles;').all() as Array<{
      id?: string;
      theme_settings_json?: string | null;
    }>;
    for (const pRow of profileRows) {
      if (!pRow.id || !pRow.theme_settings_json) continue;
      try {
        const parsedTheme = decodeProfileThemeSettings(JSON.parse(pRow.theme_settings_json));
        if (parsedTheme && parsedTheme.themeId === theme.id && !parsedTheme.hasUnsavedThemeEdits) {
          this.stmt('UPDATE profiles SET theme_settings_json = ?, updated_at_ms = ? WHERE id = ?;').run(
            JSON.stringify(refreshed),
            nowMs,
            pRow.id
          );
        }
      } catch {
        // Ignore malformed profile theme JSON
      }
    }
  }

  /** Applies pulled remote preferences (ergonomics always, activeAppearance when opted in, Windows shortcut). */
  public applyPulledPreferences(pref: {
    ergonomics?: Record<string, unknown> | null;
    activeAppearance?: Record<string, unknown> | null;
    shortcutsByOS?: Record<string, unknown> | null;
    serverRev?: number;
  }): void {
    const meta = this.getSyncMetadata();
    const row = this.stmt('SELECT payload_json FROM portable_settings WHERE singleton_id = 1;').get() as
      | { payload_json?: string }
      | undefined;
    let current: Record<string, unknown> = {};
    if (row?.payload_json) {
      try {
        current = JSON.parse(row.payload_json) as Record<string, unknown>;
      } catch {
        current = {};
      }
    }
    let updatedPortable = false;
    if (meta.syncActiveAppearance && pref.activeAppearance && typeof pref.activeAppearance === 'object' && Object.keys(pref.activeAppearance).length > 0) {
      if (pref.activeAppearance.appearancePreference !== undefined) {
        current.appearancePreference = pref.activeAppearance.appearancePreference;
        updatedPortable = true;
      }
      if (pref.activeAppearance.readingTextScale !== undefined) {
        current.readingTextScale = pref.activeAppearance.readingTextScale;
        updatedPortable = true;
      }
    }
    if (pref.ergonomics && typeof pref.ergonomics === 'object') {
      if (pref.ergonomics.editorFrame !== undefined) {
        current.editorFrame = pref.ergonomics.editorFrame;
        updatedPortable = true;
      }
      if (Array.isArray(pref.ergonomics.recentCardTypes) && pref.ergonomics.recentCardTypes.length > 0) {
        current.recentCardTypes = pref.ergonomics.recentCardTypes;
        updatedPortable = true;
      }
    }
    if (updatedPortable) {
      const serverRev = Number(pref.serverRev ?? 0);
      this.stmt(`
        UPDATE portable_settings
        SET payload_json = ?, server_rev = MAX(server_rev, ?), updated_at_ms = ?
        WHERE singleton_id = 1;
      `).run(JSON.stringify(current), serverRev, Date.now());
    }
    if (!meta.shortcutLocalOverride && pref.shortcutsByOS && typeof pref.shortcutsByOS === 'object') {
      const localRow = this.stmt('SELECT shortcuts_by_os_json FROM local_device_state WHERE singleton_id = 1;').get() as
        | { shortcuts_by_os_json?: string }
        | undefined;
      let existingShortcuts: Record<string, unknown> = {};
      try {
        existingShortcuts = JSON.parse(localRow?.shortcuts_by_os_json || '{}') as Record<string, unknown>;
      } catch {
        existingShortcuts = {};
      }
      const merged = { ...existingShortcuts, ...pref.shortcutsByOS };
      this.stmt('UPDATE local_device_state SET shortcuts_by_os_json = ? WHERE singleton_id = 1;').run(
        JSON.stringify(merged)
      );
    }
  }

  public loadWorkspace(): {
    portable: PortableStoreSnapshot;
    local: LocalDeviceSettings;
    syncMetadata: LocalSyncDeviceMetadata;
  } {
    const profileRows = this.db
      .prepare('SELECT * FROM profiles ORDER BY creation_order ASC;')
      .all() as Array<Record<string, unknown>>;
    if (profileRows.length === 0) {
      const fresh = createFirstLaunchSnapshot();
      const meta = this.getSyncMetadata();
      this.replaceWorkspaceAtomic(fresh.portable, fresh.local, meta);
      return { portable: fresh.portable, local: fresh.local, syncMetadata: meta };
    }

    const parseUnknownFields = (raw: unknown): Record<string, unknown> | undefined => {
      if (typeof raw !== 'string' || !raw || raw === '{}') return undefined;
      try {
        const parsed = JSON.parse(raw);
        if (parsed && typeof parsed === 'object' && !Array.isArray(parsed) && Object.keys(parsed).length > 0) {
          return parsed as Record<string, unknown>;
        }
      } catch {
        // Ignore malformed extra fields
      }
      return undefined;
    };

    const profiles: Profile[] = profileRows.map((r) => {
      const extras = parseUnknownFields(r.extra_fields_json);
      let decodedTheme: ReturnType<typeof decodeProfileThemeSettings> = null;
      if (typeof r.theme_settings_json === 'string' && r.theme_settings_json) {
        try {
          decodedTheme = decodeProfileThemeSettings(JSON.parse(r.theme_settings_json));
        } catch {
          decodedTheme = null;
        }
      }
      return {
        id: String(r.id),
        name: String(r.name),
        createdAt: new Date(Number(r.created_at_ms)).toISOString(),
        creationOrder: Number(r.creation_order),
        masterListFrame: this.safeJsonParse(r.master_list_frame_json, { x: 24, y: 24, width: 320, height: 520 }),
        masterListScrollOffset: Number(r.master_list_scroll_offset),
        appBindings: this.safeJsonParse(r.app_bindings_json, []),
        ...(decodedTheme ? { themeSettings: decodedTheme } : {}),
        ...(extras ? { _unknownFields: extras } : {}),
      };
    });

    const zoneRows = this.db
      .prepare('SELECT * FROM zones ORDER BY z_index ASC, created_at_ms ASC;')
      .all() as Array<Record<string, unknown>>;
    const zones: SpatialZone[] = zoneRows.map((r) => {
      const extras = this.safeJsonParse<Record<string, unknown> | null>(r.extra_fields_json, null);
      const nonEmptyExtras = extras && Object.keys(extras).length > 0 ? extras : undefined;
      return {
        id: String(r.id),
        profileId: String(r.profile_id),
        title: String(r.title),
        zoneDescription: String(r.zone_description ?? ''),
        tint: String(r.tint ?? 'neutral') as SpatialZoneTint,
        surfaceStyle: r.surface_style === 'clean_flat' ? 'clean_flat' : 'frosted_blur',
        backgroundColorHex: typeof r.background_color_hex === 'string' ? r.background_color_hex : null,
        foregroundColorHex: typeof r.foreground_color_hex === 'string' ? r.foreground_color_hex : null,
        darkBackgroundColorHex: typeof r.dark_background_color_hex === 'string' ? r.dark_background_color_hex : null,
        darkForegroundColorHex: typeof r.dark_foreground_color_hex === 'string' ? r.dark_foreground_color_hex : null,
        colorPresetId: typeof r.color_preset_id === 'string' ? r.color_preset_id : null,
        appearance: r.appearance_json ? decodeElementAppearanceConfig(this.safeJsonParse(r.appearance_json, null)) : null,
        expandedFrame: this.safeJsonParse(r.expanded_frame_json, { x: 40, y: 40, width: 420, height: 300 }),
        collapsedFrame: this.safeJsonParse(r.collapsed_frame_json, { x: 40, y: 40, width: 220, height: 44 }),
        isMinimized: Number(r.is_minimized ?? 0) !== 0,
        minimizedCardIds: this.safeJsonParse(r.minimized_card_ids_json, []),
        zIndex: Number(r.z_index ?? 0),
        createdAt: new Date(Number(r.created_at_ms)).toISOString(),
        updatedAt: new Date(Number(r.updated_at_ms)).toISOString(),
        ...(nonEmptyExtras ? { _unknownFields: nonEmptyExtras } : {}),
      };
    });

    const cardRows = this.db.prepare('SELECT * FROM cards;').all() as Array<Record<string, unknown>>;
    const cards: Card[] = cardRows
      .map((r) => this.decodeCardRowSafe(r))
      .filter((c): c is Card => c !== null);

    const themeRows = this.stmt(
      'SELECT payload_json FROM custom_themes ORDER BY created_at_ms ASC;'
    ).all() as Array<{ payload_json: string }>;
    const customThemes: CustomTheme[] = [];
    for (const r of themeRows) {
      try {
        customThemes.push(JSON.parse(r.payload_json) as CustomTheme);
      } catch {
        // Tolerate one damaged custom theme row without blocking workspace boot.
      }
    }

    const settingsRow = this.db
      .prepare('SELECT payload_json FROM portable_settings WHERE singleton_id = 1;')
      .get() as { payload_json: string } | undefined;
    const settings: PortableSettings = settingsRow
      ? { ...decodePortableSettings(this.safeJsonParse(settingsRow.payload_json, {})), customThemes }
      : { ...decodePortableSettings({}), customThemes };

    const overrideRows = this.db
      .prepare(`
        SELECT card_id, terminal_directory_override, terminal_shell_override,
               bookmarks_by_key_json, last_placeholder_values_json, recent_placeholder_values_json, pinned_state_json
        FROM card_local_overrides;
      `)
      .all() as Array<Record<string, unknown>>;
    const cardLocalOverrides: Record<string, CardLocalOverride> = {};
    for (const o of overrideRows) {
      cardLocalOverrides[String(o.card_id)] = {
        terminalDirectoryOverride: o.terminal_directory_override ? String(o.terminal_directory_override) : undefined,
        terminalShellOverride: o.terminal_shell_override ? String(o.terminal_shell_override) : undefined,
        bookmarksByKey: this.safeJsonParse(o.bookmarks_by_key_json, {}),
        lastPlaceholderValues: this.safeJsonParse(o.last_placeholder_values_json, {}),
        recentPlaceholderValues: this.safeJsonParse(o.recent_placeholder_values_json, {}),
        pinnedState: o.pinned_state_json ? this.safeJsonParse(o.pinned_state_json, null) : null,
      };
    }

    const draftRows = this.db
      .prepare('SELECT card_id, profile_id, unfinished_title, updated_at_ms FROM card_drafts;')
      .all() as Array<Record<string, unknown>>;
    const drafts: CardDraft[] = draftRows.map((d) => ({
      cardId: String(d.card_id),
      profileId: String(d.profile_id),
      unfinishedTitle:
        d.unfinished_title !== null && d.unfinished_title !== undefined ? String(d.unfinished_title) : null,
      updatedAt: new Date(Number(d.updated_at_ms)).toISOString(),
    }));

    const localRow = this.db
      .prepare('SELECT * FROM local_device_state WHERE singleton_id = 1;')
      .get() as Record<string, unknown> | undefined;
    const local: LocalDeviceSettings = localRow
      ? {
          schemaVersion: 1,
          shortcutsByOS: this.safeJsonParse(localRow.shortcuts_by_os_json, {}),
          launchAtLogin: Number(localRow.launch_at_login) !== 0,
          showInDockOrTaskbar: Number(localRow.show_in_dock_or_taskbar) !== 0,
          autoPasteEnabled: Number(localRow.auto_paste_enabled) !== 0,
          defaultTerminalShell: localRow.default_terminal_shell ? String(localRow.default_terminal_shell) : null,
          terminalCtrlCCopiesWhenSelected: Number(localRow.terminal_ctrl_c_copies_selected) !== 0,
          lastSelectedProfileId: localRow.last_selected_profile_id ? String(localRow.last_selected_profile_id) : profiles[0].id,
          holdToPeekEnabled: localRow.hold_to_peek_enabled !== undefined ? Number(localRow.hold_to_peek_enabled) !== 0 : true,
          holdToPeekThresholdMs: Number(localRow.hold_to_peek_ms ?? 550),
          peekShortcutsByOS: this.safeJsonParse(localRow.peek_shortcuts_by_os_json, {}),
          autoSwitchProfiles: localRow.auto_switch_profiles !== undefined ? Number(localRow.auto_switch_profiles) !== 0 : true,
          restorePinsOnLaunch: localRow.restore_pins_on_launch !== undefined ? Number(localRow.restore_pins_on_launch) !== 0 : true,
          customCLIAgents: this.safeJsonParse(localRow.custom_cli_agents_json, []),
          hasCompletedOnboarding: Number(localRow.has_completed_onboarding ?? 0) !== 0,
          developerMode: Number(localRow.developer_mode ?? 0) !== 0,
          cardLocalOverrides,
          drafts,
        }
      : { ...createDefaultLocalDeviceSettings(profiles[0].id), cardLocalOverrides, drafts };

    return {
      portable: { schemaVersion: CURRENT_SCHEMA_VERSION, profiles, zones, cards, settings },
      local,
      syncMetadata: this.getSyncMetadata(),
    };
  }

  public getSyncMetadata(): LocalSyncDeviceMetadata {
    if (this.cachedSyncMetadata) {
      return { ...this.cachedSyncMetadata };
    }
    const r = this.stmt('SELECT * FROM local_device_state WHERE singleton_id = 1;').get() as
      | Record<string, unknown>
      | undefined;
    const ps = this.stmt('SELECT sync_active_appearance FROM portable_settings WHERE singleton_id = 1;').get() as
      | { sync_active_appearance?: number }
      | undefined;

    if (!r) {
      const fresh: LocalSyncDeviceMetadata = {
        deviceId: newUpperUUID(),
        ownerUserId: null,
        syncActiveAppearance: Number(ps?.sync_active_appearance ?? 0) !== 0,
        shortcutLocalOverride: false,
        syncCursor: 0,
        lastSyncedAtMs: null,
        cachedTier: 'free',
        cachedProUnlocked: false,
        cachedEntitlementStatus: 'inactive',
        cachedEntitlementSource: 'none',
        cachedBillingInterval: null,
        cachedCancelAtPeriodEnd: false,
        cachedPeriodEndMs: null,
        cachedArchiveUntilMs: null,
      };
      // Do not permanently cache an unsaved generated deviceId until written
      return fresh;
    }

    const rawTier = String(r.cached_tier ?? 'free');
    const cachedTier: LocalSyncDeviceMetadata['cachedTier'] =
      rawTier === 'pro' || rawTier === 'cloud_sync' ? rawTier : 'free';
    const rawSource = String(r.cached_entitlement_source ?? 'none');
    const cachedEntitlementSource: LocalSyncDeviceMetadata['cachedEntitlementSource'] =
      rawSource === 'apple_iap' || rawSource === 'stripe' ? rawSource : 'none';
    const rawInterval = r.cached_billing_interval ? String(r.cached_billing_interval) : null;
    const cachedBillingInterval: LocalSyncDeviceMetadata['cachedBillingInterval'] =
      rawInterval === 'monthly' || rawInterval === 'annual' ? rawInterval : null;

    const loaded: LocalSyncDeviceMetadata = {
      deviceId: String(r.device_id),
      ownerUserId: r.owner_user_id ? String(r.owner_user_id) : null,
      syncActiveAppearance: Number(ps?.sync_active_appearance ?? 0) !== 0,
      shortcutLocalOverride: Number(r.shortcut_local_override) !== 0,
      syncCursor: Number(r.sync_cursor ?? 0),
      lastSyncedAtMs: r.last_synced_at_ms != null ? Number(r.last_synced_at_ms) : null,
      cachedTier,
      cachedProUnlocked: Number(r.cached_pro_unlocked ?? 0) !== 0,
      cachedEntitlementStatus: String(r.cached_entitlement_status ?? 'inactive') as LocalSyncDeviceMetadata['cachedEntitlementStatus'],
      cachedEntitlementSource,
      cachedBillingInterval,
      cachedCancelAtPeriodEnd: Number(r.cached_cancel_at_period_end ?? 0) !== 0,
      cachedPeriodEndMs: r.cached_period_end_ms != null ? Number(r.cached_period_end_ms) : null,
      cachedArchiveUntilMs: r.cached_archive_until_ms != null ? Number(r.cached_archive_until_ms) : null,
    };
    this.cachedDeviceId = loaded.deviceId;
    this.cachedSyncMetadata = loaded;
    return { ...loaded };
  }

  public updateSyncMetadata(meta: LocalSyncDeviceMetadata): void {
    this.cachedDeviceId = meta.deviceId;
    this.cachedSyncMetadata = { ...meta };
    this.stmt(`
      INSERT INTO local_device_state (
        singleton_id, device_id, owner_user_id, shortcuts_by_os_json, shortcut_local_override,
        sync_cursor, last_synced_at_ms, cached_tier, cached_pro_unlocked,
        cached_entitlement_status, cached_entitlement_source,
        cached_billing_interval, cached_cancel_at_period_end,
        cached_period_end_ms, cached_archive_until_ms
      ) VALUES (1, ?, ?, '{}', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(singleton_id) DO UPDATE SET
        device_id = excluded.device_id,
        owner_user_id = excluded.owner_user_id,
        shortcut_local_override = excluded.shortcut_local_override,
        sync_cursor = excluded.sync_cursor,
        last_synced_at_ms = excluded.last_synced_at_ms,
        cached_tier = excluded.cached_tier,
        cached_pro_unlocked = excluded.cached_pro_unlocked,
        cached_entitlement_status = excluded.cached_entitlement_status,
        cached_entitlement_source = excluded.cached_entitlement_source,
        cached_billing_interval = excluded.cached_billing_interval,
        cached_cancel_at_period_end = excluded.cached_cancel_at_period_end,
        cached_period_end_ms = excluded.cached_period_end_ms,
        cached_archive_until_ms = excluded.cached_archive_until_ms;
    `).run(
      meta.deviceId,
      meta.ownerUserId,
      meta.shortcutLocalOverride ? 1 : 0,
      meta.syncCursor,
      meta.lastSyncedAtMs,
      meta.cachedTier,
      meta.cachedProUnlocked ? 1 : 0,
      meta.cachedEntitlementStatus,
      meta.cachedEntitlementSource,
      meta.cachedBillingInterval,
      meta.cachedCancelAtPeriodEnd ? 1 : 0,
      meta.cachedPeriodEndMs,
      meta.cachedArchiveUntilMs
    );
    this.stmt('UPDATE portable_settings SET sync_active_appearance = ? WHERE singleton_id = 1;').run(
      meta.syncActiveAppearance ? 1 : 0
    );
  }

  /**
   * Enqueues all local synced workspaces, Spatial Zones, cards, and custom themes into `sync_outbox`
   * for Scenario A initial upload when signing into an empty cloud account.
   */
  public enqueueAllSyncedEntitiesForInitialUpload(): number {
    const { portable } = this.loadWorkspace();
    const syncedProfileIds = new Set(
      (this.stmt('SELECT id FROM profiles WHERE sync_enabled = 1;').all() as Array<{ id: string }>).map((r) => r.id)
    );
    const syncedCardIds = new Set(
      (this.stmt("SELECT id FROM cards WHERE sync_mode != 'local_only';").all() as Array<{ id: string }>).map(
        (r) => r.id
      )
    );
    const nowMs = Date.now();
    let count = 0;
    this.runInTransaction(() => {
      for (const profile of portable.profiles) {
        if (!syncedProfileIds.has(profile.id)) continue;
        this.enqueueOutbox({
          mutationId: newUpperUUID(),
          entityType: 'workspace',
          entityId: profile.id,
          operation: 'upsert',
          changedFields: ['name', 'creationOrder', 'masterListFrame', 'appBindings', 'themeSettings'],
          payloadJSON: JSON.stringify(profile),
          baseRev: this.getProfileServerRev(profile.id),
          clientTimestampMs: nowMs,
          retryCount: 0,
          nextRetryAtMs: 0,
        });
        count += 1;
      }
      for (const zone of portable.zones ?? []) {
        if (!syncedProfileIds.has(zone.profileId)) continue;
        this.enqueueOutbox({
          mutationId: newUpperUUID(),
          entityType: 'zone',
          entityId: zone.id,
          operation: 'upsert',
          changedFields: ['title', 'zoneDescription', 'tint', 'appearance', 'frame', 'minimized'],
          payloadJSON: JSON.stringify(zone),
          baseRev: this.getZoneServerRev(zone.id),
          clientTimestampMs: nowMs,
          retryCount: 0,
          nextRetryAtMs: 0,
        });
        count += 1;
      }
      for (const card of portable.cards) {
        if (!syncedProfileIds.has(card.profileId) || !syncedCardIds.has(card.id)) continue;
        this.enqueueOutbox({
          mutationId: newUpperUUID(),
          entityType: 'card',
          entityId: card.id,
          operation: 'upsert',
          changedFields: [...ALL_CARD_FIELD_GROUPS],
          payloadJSON: JSON.stringify(card),
          baseRev: this.getCardServerRev(card.id),
          clientTimestampMs: nowMs,
          retryCount: 0,
          nextRetryAtMs: 0,
        });
        count += 1;
      }
      for (const theme of portable.settings.customThemes) {
        this.enqueueOutbox({
          mutationId: newUpperUUID(),
          entityType: 'custom_theme',
          entityId: theme.id,
          operation: 'upsert',
          changedFields: ['name', 'tokens'],
          payloadJSON: JSON.stringify(theme),
          baseRev: this.getCustomThemeServerRev(theme.id),
          clientTimestampMs: nowMs,
          retryCount: 0,
          nextRetryAtMs: 0,
        });
        count += 1;
      }
    });
    return count;
  }

  public clearAllOutbox(): void {
    this.stmt('DELETE FROM sync_outbox;').run();
  }

  public resetAllSyncRevisionsToZero(): void {
    this.runInTransaction(() => {
      this.stmt("UPDATE profiles SET server_rev = 0, field_timestamps_json = '{}';").run();
      this.stmt("UPDATE zones SET server_rev = 0, field_timestamps_json = '{}';").run();
      this.stmt("UPDATE cards SET server_rev = 0, field_timestamps_json = '{}';").run();
      this.stmt("UPDATE custom_themes SET server_rev = 0, field_timestamps_json = '{}';").run();
      this.stmt("UPDATE portable_settings SET server_rev = 0, field_timestamps_json = '{}';").run();
    });
  }

  // MARK: - Granular Row-Level Persistence (Sub-millisecond WAL writes for WorkspaceController)

  public upsertProfileRow(profile: Profile): void {
    const nowMs = Date.now();
    this.stmt(`
        INSERT INTO profiles (
          id, name, created_at_ms, updated_at_ms, creation_order,
          master_list_frame_json, master_list_scroll_offset, app_bindings_json,
          theme_settings_json, sync_enabled, server_rev, field_timestamps_json, extra_fields_json
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 1, 0, '{}', ?)
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          updated_at_ms = excluded.updated_at_ms,
          creation_order = excluded.creation_order,
          master_list_frame_json = excluded.master_list_frame_json,
          master_list_scroll_offset = excluded.master_list_scroll_offset,
          app_bindings_json = excluded.app_bindings_json,
          theme_settings_json = excluded.theme_settings_json,
          extra_fields_json = excluded.extra_fields_json;
      `).run(
      profile.id,
      profile.name,
      Date.parse(profile.createdAt) || nowMs,
      nowMs,
      profile.creationOrder,
      JSON.stringify(profile.masterListFrame),
      profile.masterListScrollOffset,
      JSON.stringify(profile.appBindings ?? []),
      profile.themeSettings ? JSON.stringify(profile.themeSettings) : null,
      JSON.stringify(profile._unknownFields ?? {})
    );
  }

  public deleteProfileRow(profileId: string): void {
    this.stmt('DELETE FROM profiles WHERE id = ?;').run(profileId);
  }

  public upsertZoneRow(zone: SpatialZone): void {
    const nowMs = Date.now();
    this.stmt(`
        INSERT INTO zones (
          id, profile_id, title, zone_description, tint, surface_style,
          background_color_hex, foreground_color_hex, dark_background_color_hex, dark_foreground_color_hex, color_preset_id,
          appearance_json,
          expanded_frame_json, collapsed_frame_json,
          is_minimized, minimized_card_ids_json, z_index, server_rev, field_timestamps_json, extra_fields_json, created_at_ms, updated_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, '{}', ?, ?, ?)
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
          extra_fields_json = excluded.extra_fields_json,
          updated_at_ms = excluded.updated_at_ms;
      `).run(
      zone.id,
      zone.profileId,
      zone.title,
      zone.zoneDescription ?? '',
      zone.tint,
      zone.surfaceStyle ?? 'frosted_blur',
      zone.backgroundColorHex ?? null,
      zone.foregroundColorHex ?? null,
      zone.darkBackgroundColorHex ?? null,
      zone.darkForegroundColorHex ?? null,
      zone.colorPresetId ?? null,
      zone.appearance ? JSON.stringify(zone.appearance) : null,
      JSON.stringify(zone.expandedFrame),
      JSON.stringify(zone.collapsedFrame),
      zone.isMinimized ? 1 : 0,
      JSON.stringify(zone.minimizedCardIds ?? []),
      zone.zIndex,
      JSON.stringify(zone._unknownFields ?? {}),
      Date.parse(zone.createdAt) || nowMs,
      Date.parse(zone.updatedAt) || nowMs
    );
  }

  public deleteZoneRow(zoneId: string): void {
    this.stmt('DELETE FROM zones WHERE id = ?;').run(zoneId);
  }

  public upsertCardRow(card: Card): void {
    const nowMs = Date.now();
    this.stmt(`
        INSERT INTO cards (
          id, profile_id, card_type, title, card_description, segments_json,
          label_mode, show_title_on_card, symbol_name, image_asset_id,
          terminal_directory, terminal_command, terminal_shell, show_mini_terminal,
          browser_url, browser_expanded_frame_json, presets_json, type_payload_json,
          background_color_hex, foreground_color_hex, dark_background_color_hex, dark_foreground_color_hex, color_preset_id,
          appearance_json,
          is_dedicated_visible, has_been_displayed, frame_json, z_index,
          sync_mode, server_rev, field_timestamps_json, extra_fields_json, created_at_ms, updated_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', 0, '{}', ?, ?, ?)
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
          extra_fields_json = excluded.extra_fields_json,
          updated_at_ms = excluded.updated_at_ms;
      `).run(
      card.id,
      card.profileId,
      card.cardType,
      card.title,
      card.cardDescription,
      JSON.stringify(card.segments),
      card.labelMode,
      card.showTitleOnCard ? 1 : 0,
      card.symbolName ?? null,
      card.imageAssetId ?? null,
      card.terminalDirectory,
      card.terminalCommand,
      card.terminalShell ?? null,
      card.showMiniTerminalOnCard ? 1 : 0,
      card.browserURL,
      card.browserExpandedFrame ? JSON.stringify(card.browserExpandedFrame) : null,
      JSON.stringify(card.presets ?? []),
      JSON.stringify(card.typePayload ?? {}),
      card.backgroundColorHex,
      card.foregroundColorHex,
      card.darkBackgroundColorHex ?? null,
      card.darkForegroundColorHex ?? null,
      card.colorPresetId ?? null,
      card.appearance ? JSON.stringify(card.appearance) : null,
      card.isDedicatedVisible ? 1 : 0,
      card.hasBeenDisplayedOnCanvas ? 1 : 0,
      JSON.stringify(card.frame),
      card.zIndex,
      JSON.stringify(card._unknownFields ?? {}),
      Date.parse(card.createdAt) || nowMs,
      Date.parse(card.updatedAt) || nowMs
    );
  }

  public deleteCardRow(cardId: string): void {
    this.stmt('DELETE FROM cards WHERE id = ?;').run(cardId);
  }

  public setCardSyncEnabled(cardId: string, enabled: boolean): void {
    this.stmt('UPDATE cards SET sync_mode = ? WHERE id = ?;').run(enabled ? 'synced' : 'local_only', cardId);
  }

  public savePortableSettingsRow(settings: PortableSettings): void {
    const nowMs = Date.now();
    const meta = this.getSyncMetadata();
    this.stmt(`
        INSERT INTO portable_settings (singleton_id, payload_json, sync_active_appearance, server_rev, field_timestamps_json, updated_at_ms)
        VALUES (1, ?, ?, 0, '{}', ?)
        ON CONFLICT(singleton_id) DO UPDATE SET
          payload_json = excluded.payload_json,
          updated_at_ms = excluded.updated_at_ms;
      `).run(JSON.stringify({ ...settings, customThemes: [] }), meta.syncActiveAppearance ? 1 : 0, nowMs);
  }

  public upsertCustomThemeRow(theme: CustomTheme): void {
    const nowMs = Date.now();
    this.stmt(`
        INSERT INTO custom_themes (id, name, payload_json, server_rev, field_timestamps_json, created_at_ms, updated_at_ms)
        VALUES (?, ?, ?, 0, '{}', ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          payload_json = excluded.payload_json,
          updated_at_ms = excluded.updated_at_ms;
      `).run(
      theme.id,
      theme.name,
      JSON.stringify(theme),
      Date.parse(theme.createdAt) || nowMs,
      Date.parse(theme.updatedAt) || nowMs
    );
  }

  public deleteCustomThemeRow(themeId: string): void {
    this.stmt('DELETE FROM custom_themes WHERE id = ?;').run(themeId);
  }

  public saveLocalDeviceSettingsRow(local: LocalDeviceSettings): void {
    const meta = this.getSyncMetadata();
    this.saveLocalAndSyncMetaInternal(local, meta);
  }

  public upsertCardLocalOverrideRow(cardId: string, override: CardLocalOverride | null): void {
    if (isCardLocalOverrideEmpty(override)) {
      this.stmt('DELETE FROM card_local_overrides WHERE card_id = ?;').run(cardId);
      return;
    }
    this.stmt(`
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
      `).run(
      cardId,
      override!.terminalDirectoryOverride ?? null,
      override!.terminalShellOverride ?? null,
      JSON.stringify(override!.bookmarksByKey ?? {}),
      JSON.stringify(override!.lastPlaceholderValues ?? {}),
      JSON.stringify(override!.recentPlaceholderValues ?? {}),
      override!.pinnedState ? JSON.stringify(override!.pinnedState) : null
    );
  }

  public upsertCardDraftRow(draft: CardDraft): void {
    this.stmt(`
        INSERT INTO card_drafts (card_id, profile_id, unfinished_title, updated_at_ms)
        VALUES (?, ?, ?, ?)
        ON CONFLICT(card_id) DO UPDATE SET
          profile_id = excluded.profile_id,
          unfinished_title = excluded.unfinished_title,
          updated_at_ms = excluded.updated_at_ms;
      `).run(draft.cardId, draft.profileId, draft.unfinishedTitle ?? null, Date.parse(draft.updatedAt) || Date.now());
  }

  public deleteCardDraftRow(cardId: string): void {
    this.stmt('DELETE FROM card_drafts WHERE card_id = ?;').run(cardId);
  }

  public getCardServerRev(cardId: string): number {
    const row = this.stmt('SELECT server_rev FROM cards WHERE id = ?;').get(cardId) as
      | { server_rev?: number }
      | undefined;
    return Number(row?.server_rev ?? 0);
  }

  public getProfileServerRev(profileId: string): number {
    const row = this.stmt('SELECT server_rev FROM profiles WHERE id = ?;').get(profileId) as
      | { server_rev?: number }
      | undefined;
    return Number(row?.server_rev ?? 0);
  }

  public getZoneServerRev(zoneId: string): number {
    const row = this.stmt('SELECT server_rev FROM zones WHERE id = ?;').get(zoneId) as
      | { server_rev?: number }
      | undefined;
    return Number(row?.server_rev ?? 0);
  }

  public getCustomThemeServerRev(themeId: string): number {
    const row = this.stmt('SELECT server_rev FROM custom_themes WHERE id = ?;').get(themeId) as
      | { server_rev?: number }
      | undefined;
    return Number(row?.server_rev ?? 0);
  }

  public getPortableSettingsServerRev(): number {
    const row = this.stmt('SELECT server_rev FROM portable_settings WHERE singleton_id = 1;').get() as
      | { server_rev?: number }
      | undefined;
    return Number(row?.server_rev ?? 0);
  }

  public updateEntityServerRev(
    entityType: SyncEntityType,
    entityId: string,
    serverRev: number
  ): void {
    if (!Number.isFinite(serverRev) || serverRev <= 0) return;
    if (entityType === 'card') {
      this.stmt('UPDATE cards SET server_rev = MAX(server_rev, ?) WHERE id = ?;').run(serverRev, entityId);
    } else if (entityType === 'workspace') {
      this.stmt('UPDATE profiles SET server_rev = MAX(server_rev, ?) WHERE id = ?;').run(serverRev, entityId);
    } else if (entityType === 'zone') {
      this.stmt('UPDATE zones SET server_rev = MAX(server_rev, ?) WHERE id = ?;').run(serverRev, entityId);
    } else if (entityType === 'custom_theme') {
      this.stmt('UPDATE custom_themes SET server_rev = MAX(server_rev, ?) WHERE id = ?;').run(serverRev, entityId);
    } else if (entityType === 'preferences') {
      this.stmt('UPDATE portable_settings SET server_rev = MAX(server_rev, ?) WHERE singleton_id = 1;').run(serverRev);
    }
  }

  /**
   * Single canonical Version History recorder shared by `WorkspaceController` and `WindowsSyncCoordinator`.
   * Coalesces rapid edits in-place and prunes old unpinned revisions ONLY when inserting a new revision row.
   */
  public recordCardRevision(
    card: Card,
    kind: CardRevisionRecord['revisionKind'] = 'auto',
    label: string | null = null,
    hasLocalPro = false,
    hasCloudSync = false
  ): CardRevisionRecord | null {
    const deviceId = this.getDeviceId();
    const snapshot = makeCardRevisionSnapshot(card);
    const hash = computeRevisionContentHash(snapshot);
    const existing = this.fetchRevisions(card.id, false, 1)[0] ?? null;
    const nowMs = Date.now();

    const action = decideCoalescingAction({
      lastRevision: existing
        ? {
            kind: existing.revisionKind,
            deviceId: existing.actorDeviceId,
            createdAtMs: existing.createdAtMs,
            contentHash: existing.contentHash,
          }
        : null,
      newDeviceId: deviceId,
      newTimestampMs: nowMs,
      newContentHash: hash,
      requestedKind: kind,
    });
    if (action === 'skip_noop') return null;

    const record: CardRevisionRecord = {
      id: action === 'update_in_place' && existing ? existing.id : newUpperUUID(),
      cardId: card.id,
      profileId: card.profileId,
      actorDeviceId: deviceId,
      actorDeviceName: os.hostname(),
      revisionKind: kind,
      label: label ?? (action === 'update_in_place' ? existing?.label ?? null : null),
      isPinned: kind === 'named' || (action === 'update_in_place' && Boolean(existing?.isPinned)),
      summary:
        kind === 'pre_restore'
          ? 'Saved automatically before restore'
          : kind === 'named'
            ? `Saved version: ${label}`
            : 'Edited card',
      contentHash: hash,
      snapshot,
      conflictDismissed: false,
      syncedToCloud: false,
      createdAtMs: nowMs,
    };
    this.upsertRevision(record);
    if (action === 'insert_new') {
      this.pruneRevisionsForCard(card.id, hasLocalPro, hasCloudSync);
    }
    return record;
  }

  // MARK: - Revisions, Trash, Activity, Outbox & Safe Asset Pruning Union

  public upsertRevision(rev: CardRevisionRecord): void {
    this.stmt(`
      INSERT INTO card_revisions (
        id, card_id, profile_id, actor_device_id, actor_device_name, revision_kind,
        label, is_pinned, summary, content_hash, snapshot_json, conflict_dismissed, synced_to_cloud, created_at_ms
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
    `).run(
      rev.id,
      rev.cardId,
      rev.profileId,
      rev.actorDeviceId,
      rev.actorDeviceName,
      rev.revisionKind,
      rev.label,
      rev.isPinned ? 1 : 0,
      rev.summary,
      rev.contentHash,
      JSON.stringify(rev.snapshot),
      rev.conflictDismissed ? 1 : 0,
      rev.syncedToCloud ? 1 : 0,
      rev.createdAtMs
    );
  }

  public fetchRevisions(cardId: string, pinnedOnly = false, limit = 200): CardRevisionRecord[] {
    const sql = pinnedOnly
      ? 'SELECT * FROM card_revisions WHERE card_id = ? AND is_pinned = 1 ORDER BY created_at_ms DESC LIMIT ?;'
      : 'SELECT * FROM card_revisions WHERE card_id = ? ORDER BY created_at_ms DESC LIMIT ?;';
    const rows = this.stmt(sql).all(cardId, limit) as Array<Record<string, unknown>>;
    const results: CardRevisionRecord[] = [];
    for (const r of rows) {
      try {
        results.push({
          id: String(r.id),
          cardId: String(r.card_id),
          profileId: String(r.profile_id),
          actorDeviceId: String(r.actor_device_id),
          actorDeviceName: String(r.actor_device_name),
          revisionKind: String(r.revision_kind) as RevisionKind,
          label: r.label ? String(r.label) : null,
          isPinned: Number(r.is_pinned) !== 0,
          summary: String(r.summary),
          contentHash: String(r.content_hash),
          snapshot: JSON.parse(String(r.snapshot_json)),
          conflictDismissed: Number(r.conflict_dismissed) !== 0,
          syncedToCloud: Number(r.synced_to_cloud) !== 0,
          createdAtMs: Number(r.created_at_ms),
        });
      } catch {
        // Tolerate one damaged revision snapshot without hiding remaining card history.
      }
    }
    return results;
  }

  public upsertTrashItem(item: TrashItemRecord): void {
    this.db
      .prepare(`
        INSERT INTO trash_items (
          id, item_type, profile_id, title, card_type, snapshot_json,
          deleted_by_device, deleted_at_ms, expires_at_ms, synced_to_cloud
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          title = excluded.title,
          snapshot_json = excluded.snapshot_json,
          deleted_at_ms = excluded.deleted_at_ms,
          expires_at_ms = excluded.expires_at_ms;
      `)
      .run(
        item.id,
        item.itemType,
        item.profileId,
        item.title,
        item.cardType,
        item.snapshotJSON,
        item.deletedByDevice,
        item.deletedAtMs,
        item.expiresAtMs,
        item.syncedToCloud ? 1 : 0
      );
  }

  public fetchTrashItems(profileId?: string): TrashItemRecord[] {
    this.db.prepare('DELETE FROM trash_items WHERE expires_at_ms <= ?;').run(Date.now());
    const rows = (
      profileId
        ? this.db
            .prepare("SELECT * FROM trash_items WHERE profile_id = ? OR item_type = 'profile' ORDER BY deleted_at_ms DESC;")
            .all(profileId)
        : this.db.prepare('SELECT * FROM trash_items ORDER BY deleted_at_ms DESC;').all()
    ) as Array<Record<string, unknown>>;
    return rows.map((r) => ({
      id: String(r.id),
      itemType: String(r.item_type) as 'card' | 'profile',
      profileId: String(r.profile_id),
      title: String(r.title),
      cardType: r.card_type ? (String(r.card_type) as Card['cardType']) : null,
      snapshotJSON: String(r.snapshot_json),
      deletedByDevice: String(r.deleted_by_device),
      deletedAtMs: Number(r.deleted_at_ms),
      expiresAtMs: Number(r.expires_at_ms),
      syncedToCloud: Number(r.synced_to_cloud) !== 0,
    }));
  }

  public getRevisionById(revisionId: string): CardRevisionRecord | null {
    const r = this.db.prepare('SELECT * FROM card_revisions WHERE id = ?;').get(revisionId) as
      | Record<string, unknown>
      | undefined;
    if (!r) return null;
    return {
      id: String(r.id),
      cardId: String(r.card_id),
      profileId: String(r.profile_id),
      actorDeviceId: String(r.actor_device_id),
      actorDeviceName: String(r.actor_device_name),
      revisionKind: String(r.revision_kind) as RevisionKind,
      label: r.label ? String(r.label) : null,
      isPinned: Number(r.is_pinned) !== 0,
      summary: String(r.summary),
      contentHash: String(r.content_hash),
      snapshot: JSON.parse(String(r.snapshot_json)),
      conflictDismissed: Number(r.conflict_dismissed) !== 0,
      syncedToCloud: Number(r.synced_to_cloud) !== 0,
      createdAtMs: Number(r.created_at_ms),
    };
  }

  public setRevisionPinned(revisionId: string, isPinned: boolean, label?: string | null): boolean {
    const existing = this.getRevisionById(revisionId);
    if (!existing) return false;
    const nextLabel = label !== undefined ? label : existing.label;
    this.db
      .prepare('UPDATE card_revisions SET is_pinned = ?, label = ? WHERE id = ?;')
      .run(isPinned ? 1 : 0, nextLabel, revisionId);
    return true;
  }

  /** Enforces orthogonal revision pruning matching macOS (`keepCount = hasLocalPro ? 500 : 30`, `maxAge = hasCloudSync ? 90d : none`). */
  public pruneRevisionsForCard(cardId: string, hasLocalPro: boolean, hasCloudSync = false): void {
    const keepCount = hasLocalPro ? 500 : 30;
    this.db
      .prepare(`
        DELETE FROM card_revisions
        WHERE card_id = ? AND is_pinned = 0 AND id NOT IN (
          SELECT id FROM card_revisions
          WHERE card_id = ? AND is_pinned = 0
          ORDER BY created_at_ms DESC
          LIMIT ?
        );
      `)
      .run(cardId, cardId, keepCount);
    if (hasCloudSync) {
      const cutoffMs = Date.now() - 90 * 86_400_000;
      this.db
        .prepare('DELETE FROM card_revisions WHERE card_id = ? AND is_pinned = 0 AND created_at_ms < ?;')
        .run(cardId, cutoffMs);
    }
  }

  public getTrashItemById(id: string): TrashItemRecord | null {
    const r = this.db.prepare('SELECT * FROM trash_items WHERE id = ?;').get(id) as
      | Record<string, unknown>
      | undefined;
    if (!r) return null;
    return {
      id: String(r.id),
      itemType: String(r.item_type) as 'card' | 'profile',
      profileId: String(r.profile_id),
      title: String(r.title),
      cardType: r.card_type ? (String(r.card_type) as Card['cardType']) : null,
      snapshotJSON: String(r.snapshot_json),
      deletedByDevice: String(r.deleted_by_device),
      deletedAtMs: Number(r.deleted_at_ms),
      expiresAtMs: Number(r.expires_at_ms),
      syncedToCloud: Number(r.synced_to_cloud) !== 0,
    };
  }

  public deleteTrashItem(id: string): void {
    this.stmt('DELETE FROM trash_items WHERE id = ?;').run(id);
  }

  public emptyTrash(profileId?: string): number {
    const res = profileId
      ? this.stmt('DELETE FROM trash_items WHERE profile_id = ?;').run(profileId)
      : this.stmt('DELETE FROM trash_items;').run();
    return Number(res.changes ?? 0);
  }

  public insertActivity(entry: WorkspaceActivityRecord): void {
    this.stmt(`
      INSERT OR IGNORE INTO workspace_activity (id, profile_id, actor_device_name, event_type, target_card_id, target_title, created_at_ms)
      VALUES (?, ?, ?, ?, ?, ?, ?);
    `).run(entry.id, entry.profileId, entry.actorDeviceName, entry.eventType, entry.targetCardId, entry.targetTitle, entry.createdAtMs);
    this.stmt(`
      DELETE FROM workspace_activity
      WHERE profile_id = ? AND id NOT IN (
        SELECT id FROM workspace_activity
        WHERE profile_id = ?
        ORDER BY created_at_ms DESC
        LIMIT 500
      );
    `).run(entry.profileId, entry.profileId);
  }

  public fetchActivity(profileId: string, limit = 100): WorkspaceActivityRecord[] {
    const rows = this.stmt(
      'SELECT * FROM workspace_activity WHERE profile_id = ? ORDER BY created_at_ms DESC LIMIT ?;'
    ).all(profileId, limit) as Array<Record<string, unknown>>;
    return rows.map((r) => ({
      id: String(r.id),
      profileId: String(r.profile_id),
      actorDeviceName: String(r.actor_device_name),
      eventType: String(r.event_type) as WorkspaceActivityRecord['eventType'],
      targetCardId: r.target_card_id ? String(r.target_card_id) : null,
      targetTitle: String(r.target_title),
      createdAtMs: Number(r.created_at_ms),
    }));
  }

  /**
   * Enqueues a sync mutation with safe latest-row coalescing:
   * - Back-to-back `upsert` mutations for the same entity merge changed fields in place.
   * - A `delete` immediately following an unpushed `upsert` (`baseRev === 0`) cancels both.
   * - Never coalesces across a `delete` boundary so offline `upsert -> delete -> upsert` preserves order.
   */
  public enqueueOutbox(rec: Omit<SyncOutboxRecord, 'seq'>): void {
    const latest = this.stmt(
      'SELECT seq, operation, changed_fields_json, base_rev FROM sync_outbox WHERE entity_type = ? AND entity_id = ? ORDER BY seq DESC LIMIT 1;'
    ).get(rec.entityType, rec.entityId) as
      | { seq: number; operation: string; changed_fields_json: string; base_rev: number }
      | undefined;

    if (latest) {
      if (rec.operation === 'upsert' && latest.operation === 'upsert') {
        const existingFields: string[] = JSON.parse(latest.changed_fields_json || '[]');
        const mergedFields = Array.from(new Set([...existingFields, ...rec.changedFields])).sort();
        this.stmt(`
            UPDATE sync_outbox
            SET mutation_id = ?, changed_fields_json = ?, payload_json = ?,
                base_rev = MAX(base_rev, ?), client_ts_ms = ?, retry_count = 0, next_retry_at_ms = 0
            WHERE seq = ?;
          `).run(
          rec.mutationId,
          JSON.stringify(mergedFields),
          rec.payloadJSON,
          rec.baseRev,
          rec.clientTimestampMs,
          latest.seq
        );
        return;
      }
      if (rec.operation === 'delete' && latest.operation === 'upsert' && Number(latest.base_rev) === 0) {
        this.stmt('DELETE FROM sync_outbox WHERE seq = ?;').run(latest.seq);
        return;
      }
    }

    this.stmt(`
        INSERT INTO sync_outbox (
          mutation_id, entity_type, entity_id, operation, changed_fields_json,
          payload_json, base_rev, client_ts_ms, retry_count, next_retry_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
      `).run(
      rec.mutationId,
      rec.entityType,
      rec.entityId,
      rec.operation,
      JSON.stringify(rec.changedFields),
      rec.payloadJSON,
      rec.baseRev,
      rec.clientTimestampMs,
      rec.retryCount,
      rec.nextRetryAtMs
    );
  }

  public fetchReadyOutbox(limit = 100): SyncOutboxRecord[] {
    const rows = this.stmt(
      'SELECT * FROM sync_outbox WHERE next_retry_at_ms <= ? ORDER BY seq ASC LIMIT ?;'
    ).all(Date.now(), limit) as Array<Record<string, unknown>>;
    return rows.map((r) => ({
      seq: Number(r.seq),
      mutationId: String(r.mutation_id),
      entityType: String(r.entity_type) as SyncEntityType,
      entityId: String(r.entity_id),
      operation: String(r.operation) as SyncMutationOperation,
      changedFields: JSON.parse(String(r.changed_fields_json ?? '[]')),
      payloadJSON: String(r.payload_json ?? '{}'),
      baseRev: Number(r.base_rev ?? 0),
      clientTimestampMs: Number(r.client_ts_ms),
      retryCount: Number(r.retry_count ?? 0),
      nextRetryAtMs: Number(r.next_retry_at_ms ?? 0),
    }));
  }

  public removeOutboxMutations(mutationIds: string[]): void {
    if (mutationIds.length === 0) return;
    const stmt = this.stmt('DELETE FROM sync_outbox WHERE mutation_id = ?;');
    this.runInTransaction(() => {
      for (const id of mutationIds) stmt.run(id);
    });
  }

  public markOutboxRetry(mutationIds: string[], delayMs: number): void {
    if (mutationIds.length === 0) return;
    const nextRetryAtMs = Date.now() + Math.max(1000, delayMs);
    const stmt = this.stmt(
      'UPDATE sync_outbox SET retry_count = retry_count + 1, next_retry_at_ms = ? WHERE mutation_id = ?;'
    );
    this.runInTransaction(() => {
      for (const id of mutationIds) stmt.run(nextRetryAtMs, id);
    });
  }

  /** Returns the union of every SHA-256 `imageAssetId` and `File Board` Managed Vault `assetSha256` across live `cards`, `card_revisions`, `trash_items`, and `sync_outbox`. */
  public allReferencedImageAssetIds(): Set<string> {
    const ids = new Set<string>();
    const live = this.db
      .prepare('SELECT DISTINCT image_asset_id FROM cards WHERE image_asset_id IS NOT NULL;')
      .all() as Array<{ image_asset_id: string }>;
    for (const r of live) {
      if (isValidAssetId(r.image_asset_id)) ids.add(r.image_asset_id);
    }

    const extractFromParsed = (obj: unknown) => {
      if (!obj || typeof obj !== 'object') return;
      if (Array.isArray(obj)) {
        for (const item of obj) extractFromParsed(item);
        return;
      }
      const rec = obj as Record<string, unknown>;
      if (typeof rec.imageAssetId === 'string' && isValidAssetId(rec.imageAssetId)) {
        ids.add(rec.imageAssetId);
      }
      if (typeof rec.assetSha256 === 'string' && isValidAssetId(rec.assetSha256)) {
        ids.add(rec.assetSha256);
      }
      for (const val of Object.values(rec)) {
        if (val && typeof val === 'object') extractFromParsed(val);
      }
    };

    const collectFiltered = (sql: string, col: string) => {
      const rows = this.db.prepare(sql).all() as Array<Record<string, unknown>>;
      for (const r of rows) {
        try {
          extractFromParsed(JSON.parse(String(r[col] ?? '{}')));
        } catch {
          // Ignore malformed row
        }
      }
    };

    collectFiltered(
      `SELECT type_payload_json FROM cards WHERE type_payload_json LIKE '%"assetSha256"%';`,
      'type_payload_json'
    );
    collectFiltered(
      `SELECT snapshot_json FROM card_revisions WHERE snapshot_json LIKE '%"imageAssetId"%' OR snapshot_json LIKE '%"assetSha256"%';`,
      'snapshot_json'
    );
    collectFiltered(
      `SELECT snapshot_json FROM trash_items WHERE snapshot_json LIKE '%"imageAssetId"%' OR snapshot_json LIKE '%"assetSha256"%';`,
      'snapshot_json'
    );
    collectFiltered(
      `SELECT payload_json FROM sync_outbox WHERE entity_type IN ('card','trash','revision') AND (payload_json LIKE '%"imageAssetId"%' OR payload_json LIKE '%"assetSha256"%');`,
      'payload_json'
    );
    return ids;
  }

  private saveLocalAndSyncMetaInternal(local: LocalDeviceSettings, meta: LocalSyncDeviceMetadata): void {
    this.cachedDeviceId = meta.deviceId;
    this.cachedSyncMetadata = { ...meta };
    this.stmt(`
      INSERT INTO local_device_state (
        singleton_id, device_id, owner_user_id, shortcuts_by_os_json, shortcut_local_override,
        launch_at_login, show_in_dock_or_taskbar, auto_paste_enabled, default_terminal_shell,
        terminal_ctrl_c_copies_selected, last_selected_profile_id,
        hold_to_peek_enabled, hold_to_peek_ms, peek_shortcuts_by_os_json,
        auto_switch_profiles, restore_pins_on_launch, custom_cli_agents_json, has_completed_onboarding, developer_mode,
        sync_cursor, last_synced_at_ms,
        cached_tier, cached_pro_unlocked, cached_entitlement_status, cached_entitlement_source,
        cached_billing_interval, cached_cancel_at_period_end, cached_period_end_ms, cached_archive_until_ms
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
        developer_mode = excluded.developer_mode,
        sync_cursor = excluded.sync_cursor,
        last_synced_at_ms = excluded.last_synced_at_ms,
        cached_tier = excluded.cached_tier,
        cached_pro_unlocked = excluded.cached_pro_unlocked,
        cached_entitlement_status = excluded.cached_entitlement_status,
        cached_entitlement_source = excluded.cached_entitlement_source,
        cached_billing_interval = excluded.cached_billing_interval,
        cached_cancel_at_period_end = excluded.cached_cancel_at_period_end,
        cached_period_end_ms = excluded.cached_period_end_ms,
        cached_archive_until_ms = excluded.cached_archive_until_ms;
    `).run(
      meta.deviceId,
      meta.ownerUserId,
      JSON.stringify(local.shortcutsByOS),
      meta.shortcutLocalOverride ? 1 : 0,
      local.launchAtLogin ? 1 : 0,
      local.showInDockOrTaskbar ? 1 : 0,
      local.autoPasteEnabled ? 1 : 0,
      local.defaultTerminalShell,
      local.terminalCtrlCCopiesWhenSelected ? 1 : 0,
      local.lastSelectedProfileId,
      (local.holdToPeekEnabled ?? true) ? 1 : 0,
      local.holdToPeekThresholdMs ?? 550,
      JSON.stringify(local.peekShortcutsByOS ?? {}),
      (local.autoSwitchProfiles ?? true) ? 1 : 0,
      (local.restorePinsOnLaunch ?? true) ? 1 : 0,
      JSON.stringify(local.customCLIAgents ?? []),
      local.hasCompletedOnboarding ? 1 : 0,
      local.developerMode ? 1 : 0,
      meta.syncCursor,
      meta.lastSyncedAtMs,
      meta.cachedTier,
      meta.cachedProUnlocked ? 1 : 0,
      meta.cachedEntitlementStatus,
      meta.cachedEntitlementSource,
      meta.cachedBillingInterval,
      meta.cachedCancelAtPeriodEnd ? 1 : 0,
      meta.cachedPeriodEndMs,
      meta.cachedArchiveUntilMs
    );
  }
}

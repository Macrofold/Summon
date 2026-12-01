// Unified SQLite WAL store (`summon.sqlite`) on Windows matching macOS `SummonSQLiteStore.swift`
// (`PRAGMA user_version = 1`, WAL, `synchronous = NORMAL`, `foreign_keys = ON`, `0600` perms,
// `PRAGMA quick_check(1)` corruption quarantine, `VACUUM INTO` backups, cold Version History/Trash,
// durable `sync_outbox`, and 1-time import from legacy `store.json` + `local.json`).

import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import {
  CardRevisionRecord,
  CardRevisionSnapshot,
  RevisionKind,
  SyncEntityType,
  SyncMutationOperation,
  TrashItemRecord,
  WorkspaceActivityRecord,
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
  createDefaultLocalDeviceSettings,
  createFirstLaunchSnapshot,
  decodeLocalDeviceSettings,
  decodePortableSettings,
  decodeProfile,
  decodeCard,
  isValidAssetId,
  newUpperUUID,
} from '../../shared/types';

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
  cachedPlan: 'basic' | 'pro';
  cachedTrialEndsAtMs: number | null;
  cachedEntitlementStatus: 'active' | 'grace_period' | 'lapsed' | 'inactive';
  cachedEntitlementSource: 'none' | 'trial' | 'apple_iap' | 'stripe';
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
  sync_enabled              INTEGER NOT NULL DEFAULT 1,
  server_rev                INTEGER NOT NULL DEFAULT 0,
  field_timestamps_json     TEXT NOT NULL DEFAULT '{}',
  extra_fields_json         TEXT NOT NULL DEFAULT '{}'
);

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
  background_color_hex        TEXT NOT NULL,
  foreground_color_hex        TEXT NOT NULL,
  color_preset_id             TEXT,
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
  sync_cursor                     INTEGER NOT NULL DEFAULT 0,
  last_synced_at_ms               INTEGER,
  cached_plan                     TEXT NOT NULL DEFAULT 'basic',
  cached_trial_ends_at_ms         INTEGER,
  cached_entitlement_status       TEXT NOT NULL DEFAULT 'inactive',
  cached_entitlement_source       TEXT NOT NULL DEFAULT 'none',
  cached_archive_until_ms         INTEGER
);

CREATE TABLE IF NOT EXISTS card_local_overrides (
  card_id                     TEXT PRIMARY KEY REFERENCES cards(id) ON DELETE CASCADE,
  terminal_directory_override TEXT,
  terminal_shell_override     TEXT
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

  constructor(baseDirectory: string) {
    this.baseDirectory = baseDirectory;
    this.dbPath = path.join(baseDirectory, 'summon.sqlite');
    this.preImportBackupPath = path.join(baseDirectory, 'summon.pre-import.sqlite');
    fs.mkdirSync(baseDirectory, { recursive: true, mode: 0o700 });
    this.db = this.openWithRecovery();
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
        db.exec('CREATE INDEX IF NOT EXISTS idx_outbox_entity ON sync_outbox(entity_type, entity_id, seq DESC);');
      }
      return db;
    } catch (err) {
      db.close();
      throw err;
    }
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
        { schemaVersion: CURRENT_SCHEMA_VERSION, profiles, cards, settings },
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
    this.db.exec('BEGIN IMMEDIATE;');
    try {
      // Upsert surviving rows before pruning removed IDs so ON DELETE CASCADE never wipes
      // machine-local card_local_overrides or card_drafts for cards that still exist.
      const upsertProfile = this.db.prepare(`
        INSERT INTO profiles (id, name, created_at_ms, updated_at_ms, creation_order, master_list_frame_json, master_list_scroll_offset, sync_enabled, server_rev, field_timestamps_json)
        VALUES (?, ?, ?, ?, ?, ?, ?, 1, 0, '{}')
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          updated_at_ms = excluded.updated_at_ms,
          creation_order = excluded.creation_order,
          master_list_frame_json = excluded.master_list_frame_json,
          master_list_scroll_offset = excluded.master_list_scroll_offset;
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
          p.masterListScrollOffset
        );
      }

      const upsertCard = this.db.prepare(`
        INSERT INTO cards (
          id, profile_id, card_type, title, card_description, segments_json,
          label_mode, show_title_on_card, symbol_name, image_asset_id,
          terminal_directory, terminal_command, terminal_shell, show_mini_terminal,
          browser_url, browser_expanded_frame_json,
          background_color_hex, foreground_color_hex, color_preset_id,
          is_dedicated_visible, has_been_displayed, frame_json, z_index,
          sync_mode, server_rev, field_timestamps_json, created_at_ms, updated_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', 0, '{}', ?, ?)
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
          background_color_hex = excluded.background_color_hex,
          foreground_color_hex = excluded.foreground_color_hex,
          color_preset_id = excluded.color_preset_id,
          is_dedicated_visible = excluded.is_dedicated_visible,
          has_been_displayed = excluded.has_been_displayed,
          frame_json = excluded.frame_json,
          z_index = excluded.z_index,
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
          c.backgroundColorHex,
          c.foregroundColorHex,
          c.colorPresetId ?? null,
          c.isDedicatedVisible ? 1 : 0,
          c.hasBeenDisplayedOnCanvas ? 1 : 0,
          JSON.stringify(c.frame),
          c.zIndex,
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

      // Sync local card overrides & drafts for surviving cards cleanly
      const upsertOverride = this.db.prepare(`
        INSERT INTO card_local_overrides (card_id, terminal_directory_override, terminal_shell_override)
        VALUES (?, ?, ?)
        ON CONFLICT(card_id) DO UPDATE SET
          terminal_directory_override = excluded.terminal_directory_override,
          terminal_shell_override = excluded.terminal_shell_override;
      `);
      for (const [cardId, ov] of Object.entries(local.cardLocalOverrides)) {
        if (!survivingCardIds.has(cardId)) continue;
        if (!ov.terminalDirectoryOverride && !ov.terminalShellOverride) continue;
        upsertOverride.run(cardId, ov.terminalDirectoryOverride ?? null, ov.terminalShellOverride ?? null);
      }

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
        upsertDraft.run(d.cardId, d.profileId, d.unfinishedTitle ?? null, Date.parse(d.updatedAt) || nowMs);
      }

      this.db.exec('COMMIT;');
    } catch (err) {
      this.db.exec('ROLLBACK;');
      throw err;
    }
  }

  /** Persists a pulled remote workspace delta directly into `profiles` (or deletes it on remote soft-delete). */
  public applyPulledProfile(
    profile: Profile,
    meta: { serverRev: number; fieldTimestamps: Record<string, number>; deletedAtMs: number | null }
  ): void {
    if (meta.deletedAtMs !== null) {
      this.db.prepare('DELETE FROM profiles WHERE id = ?;').run(profile.id);
      return;
    }
    const nowMs = Date.now();
    this.db
      .prepare(`
        INSERT INTO profiles (
          id, name, created_at_ms, updated_at_ms, creation_order,
          master_list_frame_json, master_list_scroll_offset,
          sync_enabled, server_rev, field_timestamps_json
        ) VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          updated_at_ms = excluded.updated_at_ms,
          creation_order = excluded.creation_order,
          master_list_frame_json = excluded.master_list_frame_json,
          master_list_scroll_offset = excluded.master_list_scroll_offset,
          sync_enabled = 1,
          server_rev = excluded.server_rev,
          field_timestamps_json = excluded.field_timestamps_json;
      `)
      .run(
        profile.id,
        profile.name,
        Date.parse(profile.createdAt) || nowMs,
        nowMs,
        profile.creationOrder,
        JSON.stringify(profile.masterListFrame),
        profile.masterListScrollOffset,
        meta.serverRev,
        JSON.stringify(meta.fieldTimestamps)
      );
  }

  /** Persists a pulled remote card delta directly into `cards` (or deletes it on remote soft-delete). */
  public applyPulledCard(
    card: Card,
    meta: { serverRev: number; fieldTimestamps: Record<string, number>; deletedAtMs: number | null }
  ): void {
    if (meta.deletedAtMs !== null) {
      this.db.prepare('DELETE FROM cards WHERE id = ?;').run(card.id);
      return;
    }
    const parent = this.db.prepare('SELECT 1 FROM profiles WHERE id = ?;').get(card.profileId);
    if (!parent) return;
    const nowMs = Date.now();
    this.db
      .prepare(`
        INSERT INTO cards (
          id, profile_id, card_type, title, card_description, segments_json,
          label_mode, show_title_on_card, symbol_name, image_asset_id,
          terminal_directory, terminal_command, terminal_shell, show_mini_terminal,
          browser_url, browser_expanded_frame_json,
          background_color_hex, foreground_color_hex, color_preset_id,
          is_dedicated_visible, has_been_displayed, frame_json, z_index,
          sync_mode, server_rev, field_timestamps_json, created_at_ms, updated_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', ?, ?, ?, ?)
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
          background_color_hex = excluded.background_color_hex,
          foreground_color_hex = excluded.foreground_color_hex,
          color_preset_id = excluded.color_preset_id,
          is_dedicated_visible = excluded.is_dedicated_visible,
          has_been_displayed = excluded.has_been_displayed,
          frame_json = excluded.frame_json,
          z_index = excluded.z_index,
          sync_mode = 'synced',
          server_rev = excluded.server_rev,
          field_timestamps_json = excluded.field_timestamps_json,
          updated_at_ms = excluded.updated_at_ms;
      `)
      .run(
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
        card.backgroundColorHex,
        card.foregroundColorHex,
        card.colorPresetId ?? null,
        card.isDedicatedVisible ? 1 : 0,
        card.hasBeenDisplayedOnCanvas ? 1 : 0,
        JSON.stringify(card.frame),
        card.zIndex,
        meta.serverRev,
        JSON.stringify(meta.fieldTimestamps),
        Date.parse(card.createdAt) || nowMs,
        Date.parse(card.updatedAt) || nowMs
      );
  }

  /** Persists a pulled remote custom theme delta directly into `custom_themes` (or removes it on delete). */
  public applyPulledCustomTheme(
    theme: CustomTheme,
    meta: { serverRev: number; deletedAtMs: number | null }
  ): void {
    if (meta.deletedAtMs !== null) {
      this.db.prepare('DELETE FROM custom_themes WHERE id = ?;').run(theme.id);
      return;
    }
    const nowMs = Date.now();
    this.db
      .prepare(`
        INSERT INTO custom_themes (id, name, payload_json, server_rev, field_timestamps_json, created_at_ms, updated_at_ms)
        VALUES (?, ?, ?, ?, '{}', ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          payload_json = excluded.payload_json,
          server_rev = excluded.server_rev,
          updated_at_ms = excluded.updated_at_ms;
      `)
      .run(
        theme.id,
        theme.name,
        JSON.stringify(theme),
        meta.serverRev,
        Date.parse(theme.createdAt) || nowMs,
        Date.parse(theme.updatedAt) || nowMs
      );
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

    const profiles: Profile[] = profileRows.map((r) => ({
      id: String(r.id),
      name: String(r.name),
      createdAt: new Date(Number(r.created_at_ms)).toISOString(),
      creationOrder: Number(r.creation_order),
      masterListFrame: JSON.parse(String(r.master_list_frame_json)),
      masterListScrollOffset: Number(r.master_list_scroll_offset),
    }));

    const cardRows = this.db.prepare('SELECT * FROM cards;').all() as Array<Record<string, unknown>>;
    const cards: Card[] = cardRows.map((r) => ({
      id: String(r.id),
      profileId: String(r.profile_id),
      cardType: String(r.card_type) as Card['cardType'],
      title: String(r.title),
      cardDescription: String(r.card_description ?? ''),
      segments: JSON.parse(String(r.segments_json ?? '[]')),
      labelMode: String(r.label_mode ?? 'text') as Card['labelMode'],
      showTitleOnCard: Number(r.show_title_on_card) !== 0,
      symbolName: r.symbol_name ? String(r.symbol_name) : null,
      imageAssetId: r.image_asset_id ? String(r.image_asset_id) : null,
      terminalDirectory: String(r.terminal_directory ?? ''),
      terminalCommand: String(r.terminal_command ?? ''),
      terminalShell: r.terminal_shell ? String(r.terminal_shell) : null,
      showMiniTerminalOnCard: Number(r.show_mini_terminal) !== 0,
      browserURL: String(r.browser_url ?? 'https://google.com'),
      browserExpandedFrame: r.browser_expanded_frame_json
        ? JSON.parse(String(r.browser_expanded_frame_json))
        : null,
      backgroundColorHex: String(r.background_color_hex),
      foregroundColorHex: String(r.foreground_color_hex),
      colorPresetId: r.color_preset_id ? String(r.color_preset_id) : null,
      isDedicatedVisible: Number(r.is_dedicated_visible) !== 0,
      hasBeenDisplayedOnCanvas: Number(r.has_been_displayed) !== 0,
      frame: JSON.parse(String(r.frame_json)),
      zIndex: Number(r.z_index ?? 0),
      createdAt: new Date(Number(r.created_at_ms)).toISOString(),
      updatedAt: new Date(Number(r.updated_at_ms)).toISOString(),
    }));

    const themeRows = this.db
      .prepare('SELECT payload_json FROM custom_themes ORDER BY created_at_ms ASC;')
      .all() as Array<{ payload_json: string }>;
    const customThemes: CustomTheme[] = themeRows.map((r) => JSON.parse(r.payload_json));

    const settingsRow = this.db
      .prepare('SELECT payload_json FROM portable_settings WHERE singleton_id = 1;')
      .get() as { payload_json: string } | undefined;
    const settings: PortableSettings = settingsRow
      ? { ...decodePortableSettings(JSON.parse(settingsRow.payload_json)), customThemes }
      : { ...decodePortableSettings({}), customThemes };

    const overrideRows = this.db
      .prepare('SELECT card_id, terminal_directory_override, terminal_shell_override FROM card_local_overrides;')
      .all() as Array<Record<string, unknown>>;
    const cardLocalOverrides: Record<string, CardLocalOverride> = {};
    for (const o of overrideRows) {
      cardLocalOverrides[String(o.card_id)] = {
        terminalDirectoryOverride: o.terminal_directory_override ? String(o.terminal_directory_override) : undefined,
        terminalShellOverride: o.terminal_shell_override ? String(o.terminal_shell_override) : undefined,
      };
    }

    const draftRows = this.db
      .prepare('SELECT card_id, profile_id, unfinished_title, updated_at_ms FROM card_drafts;')
      .all() as Array<Record<string, unknown>>;
    const drafts: CardDraft[] = draftRows.map((d) => ({
      cardId: String(d.card_id),
      profileId: String(d.profile_id),
      unfinishedTitle: d.unfinished_title ? String(d.unfinished_title) : null,
      updatedAt: new Date(Number(d.updated_at_ms)).toISOString(),
    }));

    const localRow = this.db
      .prepare('SELECT * FROM local_device_state WHERE singleton_id = 1;')
      .get() as Record<string, unknown> | undefined;
    const local: LocalDeviceSettings = localRow
      ? {
          schemaVersion: 1,
          shortcutsByOS: JSON.parse(String(localRow.shortcuts_by_os_json ?? '{}')),
          launchAtLogin: Number(localRow.launch_at_login) !== 0,
          showInDockOrTaskbar: Number(localRow.show_in_dock_or_taskbar) !== 0,
          autoPasteEnabled: Number(localRow.auto_paste_enabled) !== 0,
          defaultTerminalShell: localRow.default_terminal_shell ? String(localRow.default_terminal_shell) : null,
          terminalCtrlCCopiesWhenSelected: Number(localRow.terminal_ctrl_c_copies_selected) !== 0,
          lastSelectedProfileId: localRow.last_selected_profile_id ? String(localRow.last_selected_profile_id) : profiles[0].id,
          cardLocalOverrides,
          drafts,
        }
      : { ...createDefaultLocalDeviceSettings(profiles[0].id), cardLocalOverrides, drafts };

    return {
      portable: { schemaVersion: CURRENT_SCHEMA_VERSION, profiles, cards, settings },
      local,
      syncMetadata: this.getSyncMetadata(),
    };
  }

  public getSyncMetadata(): LocalSyncDeviceMetadata {
    const r = this.db
      .prepare('SELECT * FROM local_device_state WHERE singleton_id = 1;')
      .get() as Record<string, unknown> | undefined;
    const ps = this.db
      .prepare('SELECT sync_active_appearance FROM portable_settings WHERE singleton_id = 1;')
      .get() as { sync_active_appearance?: number } | undefined;

    if (!r) {
      return {
        deviceId: newUpperUUID(),
        ownerUserId: null,
        syncActiveAppearance: Number(ps?.sync_active_appearance ?? 0) !== 0,
        shortcutLocalOverride: false,
        syncCursor: 0,
        lastSyncedAtMs: null,
        cachedPlan: 'basic',
        cachedTrialEndsAtMs: null,
        cachedEntitlementStatus: 'inactive',
        cachedEntitlementSource: 'none',
        cachedArchiveUntilMs: null,
      };
    }

    return {
      deviceId: String(r.device_id),
      ownerUserId: r.owner_user_id ? String(r.owner_user_id) : null,
      syncActiveAppearance: Number(ps?.sync_active_appearance ?? 0) !== 0,
      shortcutLocalOverride: Number(r.shortcut_local_override) !== 0,
      syncCursor: Number(r.sync_cursor ?? 0),
      lastSyncedAtMs: r.last_synced_at_ms != null ? Number(r.last_synced_at_ms) : null,
      cachedPlan: String(r.cached_plan ?? 'basic') as 'basic' | 'pro',
      cachedTrialEndsAtMs: r.cached_trial_ends_at_ms != null ? Number(r.cached_trial_ends_at_ms) : null,
      cachedEntitlementStatus: String(r.cached_entitlement_status ?? 'inactive') as LocalSyncDeviceMetadata['cachedEntitlementStatus'],
      cachedEntitlementSource: String(r.cached_entitlement_source ?? 'none') as LocalSyncDeviceMetadata['cachedEntitlementSource'],
      cachedArchiveUntilMs: r.cached_archive_until_ms != null ? Number(r.cached_archive_until_ms) : null,
    };
  }

  public updateSyncMetadata(meta: LocalSyncDeviceMetadata): void {
    this.db
      .prepare(`
        INSERT INTO local_device_state (
          singleton_id, device_id, owner_user_id, shortcuts_by_os_json, shortcut_local_override,
          sync_cursor, last_synced_at_ms, cached_plan, cached_trial_ends_at_ms,
          cached_entitlement_status, cached_entitlement_source, cached_archive_until_ms
        ) VALUES (1, ?, ?, '{}', ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(singleton_id) DO UPDATE SET
          owner_user_id = excluded.owner_user_id,
          shortcut_local_override = excluded.shortcut_local_override,
          sync_cursor = excluded.sync_cursor,
          last_synced_at_ms = excluded.last_synced_at_ms,
          cached_plan = excluded.cached_plan,
          cached_trial_ends_at_ms = excluded.cached_trial_ends_at_ms,
          cached_entitlement_status = excluded.cached_entitlement_status,
          cached_entitlement_source = excluded.cached_entitlement_source,
          cached_archive_until_ms = excluded.cached_archive_until_ms;
      `)
      .run(
        meta.deviceId,
        meta.ownerUserId,
        meta.shortcutLocalOverride ? 1 : 0,
        meta.syncCursor,
        meta.lastSyncedAtMs,
        meta.cachedPlan,
        meta.cachedTrialEndsAtMs,
        meta.cachedEntitlementStatus,
        meta.cachedEntitlementSource,
        meta.cachedArchiveUntilMs
      );
    this.db
      .prepare('UPDATE portable_settings SET sync_active_appearance = ? WHERE singleton_id = 1;')
      .run(meta.syncActiveAppearance ? 1 : 0);
  }

  // MARK: - Granular Row-Level Persistence (Sub-millisecond WAL writes for WorkspaceController)

  public upsertProfileRow(profile: Profile): void {
    const nowMs = Date.now();
    this.db
      .prepare(`
        INSERT INTO profiles (
          id, name, created_at_ms, updated_at_ms, creation_order,
          master_list_frame_json, master_list_scroll_offset,
          sync_enabled, server_rev, field_timestamps_json
        ) VALUES (?, ?, ?, ?, ?, ?, ?, 1, 0, '{}')
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          updated_at_ms = excluded.updated_at_ms,
          creation_order = excluded.creation_order,
          master_list_frame_json = excluded.master_list_frame_json,
          master_list_scroll_offset = excluded.master_list_scroll_offset;
      `)
      .run(
        profile.id,
        profile.name,
        Date.parse(profile.createdAt) || nowMs,
        nowMs,
        profile.creationOrder,
        JSON.stringify(profile.masterListFrame),
        profile.masterListScrollOffset
      );
  }

  public deleteProfileRow(profileId: string): void {
    this.db.prepare('DELETE FROM profiles WHERE id = ?;').run(profileId);
  }

  public upsertCardRow(card: Card): void {
    const nowMs = Date.now();
    this.db
      .prepare(`
        INSERT INTO cards (
          id, profile_id, card_type, title, card_description, segments_json,
          label_mode, show_title_on_card, symbol_name, image_asset_id,
          terminal_directory, terminal_command, terminal_shell, show_mini_terminal,
          browser_url, browser_expanded_frame_json,
          background_color_hex, foreground_color_hex, color_preset_id,
          is_dedicated_visible, has_been_displayed, frame_json, z_index,
          sync_mode, server_rev, field_timestamps_json, created_at_ms, updated_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', 0, '{}', ?, ?)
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
          background_color_hex = excluded.background_color_hex,
          foreground_color_hex = excluded.foreground_color_hex,
          color_preset_id = excluded.color_preset_id,
          is_dedicated_visible = excluded.is_dedicated_visible,
          has_been_displayed = excluded.has_been_displayed,
          frame_json = excluded.frame_json,
          z_index = excluded.z_index,
          updated_at_ms = excluded.updated_at_ms;
      `)
      .run(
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
        card.backgroundColorHex,
        card.foregroundColorHex,
        card.colorPresetId ?? null,
        card.isDedicatedVisible ? 1 : 0,
        card.hasBeenDisplayedOnCanvas ? 1 : 0,
        JSON.stringify(card.frame),
        card.zIndex,
        Date.parse(card.createdAt) || nowMs,
        Date.parse(card.updatedAt) || nowMs
      );
  }

  public deleteCardRow(cardId: string): void {
    this.db.prepare('DELETE FROM cards WHERE id = ?;').run(cardId);
  }

  public savePortableSettingsRow(settings: PortableSettings): void {
    const nowMs = Date.now();
    const meta = this.getSyncMetadata();
    this.db
      .prepare(`
        INSERT INTO portable_settings (singleton_id, payload_json, sync_active_appearance, server_rev, field_timestamps_json, updated_at_ms)
        VALUES (1, ?, ?, 0, '{}', ?)
        ON CONFLICT(singleton_id) DO UPDATE SET
          payload_json = excluded.payload_json,
          updated_at_ms = excluded.updated_at_ms;
      `)
      .run(JSON.stringify({ ...settings, customThemes: [] }), meta.syncActiveAppearance ? 1 : 0, nowMs);
  }

  public upsertCustomThemeRow(theme: CustomTheme): void {
    const nowMs = Date.now();
    this.db
      .prepare(`
        INSERT INTO custom_themes (id, name, payload_json, server_rev, field_timestamps_json, created_at_ms, updated_at_ms)
        VALUES (?, ?, ?, 0, '{}', ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          payload_json = excluded.payload_json,
          updated_at_ms = excluded.updated_at_ms;
      `)
      .run(theme.id, theme.name, JSON.stringify(theme), Date.parse(theme.createdAt) || nowMs, Date.parse(theme.updatedAt) || nowMs);
  }

  public deleteCustomThemeRow(themeId: string): void {
    this.db.prepare('DELETE FROM custom_themes WHERE id = ?;').run(themeId);
  }

  public saveLocalDeviceSettingsRow(local: LocalDeviceSettings): void {
    const meta = this.getSyncMetadata();
    this.saveLocalAndSyncMetaInternal(local, meta);
  }

  public upsertCardLocalOverrideRow(cardId: string, override: CardLocalOverride | null): void {
    if (!override || (!override.terminalDirectoryOverride && !override.terminalShellOverride)) {
      this.db.prepare('DELETE FROM card_local_overrides WHERE card_id = ?;').run(cardId);
      return;
    }
    this.db
      .prepare(`
        INSERT INTO card_local_overrides (card_id, terminal_directory_override, terminal_shell_override)
        VALUES (?, ?, ?)
        ON CONFLICT(card_id) DO UPDATE SET
          terminal_directory_override = excluded.terminal_directory_override,
          terminal_shell_override = excluded.terminal_shell_override;
      `)
      .run(cardId, override.terminalDirectoryOverride ?? null, override.terminalShellOverride ?? null);
  }

  public upsertCardDraftRow(draft: CardDraft): void {
    this.db
      .prepare(`
        INSERT INTO card_drafts (card_id, profile_id, unfinished_title, updated_at_ms)
        VALUES (?, ?, ?, ?)
        ON CONFLICT(card_id) DO UPDATE SET
          profile_id = excluded.profile_id,
          unfinished_title = excluded.unfinished_title,
          updated_at_ms = excluded.updated_at_ms;
      `)
      .run(draft.cardId, draft.profileId, draft.unfinishedTitle ?? null, Date.parse(draft.updatedAt) || Date.now());
  }

  public deleteCardDraftRow(cardId: string): void {
    this.db.prepare('DELETE FROM card_drafts WHERE card_id = ?;').run(cardId);
  }

  public getCardServerRev(cardId: string): number {
    const row = this.db.prepare('SELECT server_rev FROM cards WHERE id = ?;').get(cardId) as
      | { server_rev?: number }
      | undefined;
    return Number(row?.server_rev ?? 0);
  }

  public getProfileServerRev(profileId: string): number {
    const row = this.db.prepare('SELECT server_rev FROM profiles WHERE id = ?;').get(profileId) as
      | { server_rev?: number }
      | undefined;
    return Number(row?.server_rev ?? 0);
  }

  // MARK: - Revisions, Trash, Activity, Outbox & Safe Asset Pruning Union

  public upsertRevision(rev: CardRevisionRecord): void {
    this.db
      .prepare(`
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
      `)
      .run(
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
    const rows = this.db.prepare(sql).all(cardId, limit) as Array<Record<string, unknown>>;
    return rows.map((r) => ({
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
    }));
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

  /** Enforces Basic 30-revision cap and Pro 90-day unpinned retention matching macOS `VersionHistoryRecorder`. */
  public pruneRevisionsForCard(cardId: string, isPro: boolean): void {
    if (isPro) {
      const cutoffMs = Date.now() - 90 * 86_400_000;
      this.db
        .prepare('DELETE FROM card_revisions WHERE card_id = ? AND is_pinned = 0 AND created_at_ms < ?;')
        .run(cardId, cutoffMs);
      return;
    }
    this.db
      .prepare(`
        DELETE FROM card_revisions
        WHERE card_id = ? AND is_pinned = 0 AND id NOT IN (
          SELECT id FROM card_revisions
          WHERE card_id = ? AND is_pinned = 0
          ORDER BY created_at_ms DESC
          LIMIT 30
        );
      `)
      .run(cardId, cardId);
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
    this.db.prepare('DELETE FROM trash_items WHERE id = ?;').run(id);
  }

  public emptyTrash(profileId?: string): number {
    const res = profileId
      ? this.db.prepare('DELETE FROM trash_items WHERE profile_id = ?;').run(profileId)
      : this.db.prepare('DELETE FROM trash_items;').run();
    return Number(res.changes ?? 0);
  }

  public insertActivity(entry: WorkspaceActivityRecord): void {
    this.db
      .prepare(`
        INSERT OR IGNORE INTO workspace_activity (id, profile_id, actor_device_name, event_type, target_card_id, target_title, created_at_ms)
        VALUES (?, ?, ?, ?, ?, ?, ?);
      `)
      .run(entry.id, entry.profileId, entry.actorDeviceName, entry.eventType, entry.targetCardId, entry.targetTitle, entry.createdAtMs);
    this.db
      .prepare(`
        DELETE FROM workspace_activity
        WHERE profile_id = ? AND id NOT IN (
          SELECT id FROM workspace_activity
          WHERE profile_id = ?
          ORDER BY created_at_ms DESC
          LIMIT 500
        );
      `)
      .run(entry.profileId, entry.profileId);
  }

  public fetchActivity(profileId: string, limit = 100): WorkspaceActivityRecord[] {
    const rows = this.db
      .prepare('SELECT * FROM workspace_activity WHERE profile_id = ? ORDER BY created_at_ms DESC LIMIT ?;')
      .all(profileId, limit) as Array<Record<string, unknown>>;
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
    const latest = this.db
      .prepare(
        'SELECT seq, operation, changed_fields_json, base_rev FROM sync_outbox WHERE entity_type = ? AND entity_id = ? ORDER BY seq DESC LIMIT 1;'
      )
      .get(rec.entityType, rec.entityId) as
      | { seq: number; operation: string; changed_fields_json: string; base_rev: number }
      | undefined;

    if (latest) {
      if (rec.operation === 'upsert' && latest.operation === 'upsert') {
        const existingFields: string[] = JSON.parse(latest.changed_fields_json || '[]');
        const mergedFields = Array.from(new Set([...existingFields, ...rec.changedFields])).sort();
        this.db
          .prepare(`
            UPDATE sync_outbox
            SET mutation_id = ?, changed_fields_json = ?, payload_json = ?,
                base_rev = MAX(base_rev, ?), client_ts_ms = ?, retry_count = 0, next_retry_at_ms = 0
            WHERE seq = ?;
          `)
          .run(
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
        this.db.prepare('DELETE FROM sync_outbox WHERE seq = ?;').run(latest.seq);
        return;
      }
    }

    this.db
      .prepare(`
        INSERT INTO sync_outbox (
          mutation_id, entity_type, entity_id, operation, changed_fields_json,
          payload_json, base_rev, client_ts_ms, retry_count, next_retry_at_ms
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
      `)
      .run(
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
    const rows = this.db
      .prepare('SELECT * FROM sync_outbox WHERE next_retry_at_ms <= ? ORDER BY seq ASC LIMIT ?;')
      .all(Date.now(), limit) as Array<Record<string, unknown>>;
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
    const stmt = this.db.prepare('DELETE FROM sync_outbox WHERE mutation_id = ?;');
    for (const id of mutationIds) stmt.run(id);
  }

  public markOutboxRetry(mutationIds: string[], delayMs: number): void {
    const nextRetryAtMs = Date.now() + Math.max(1000, delayMs);
    const stmt = this.db.prepare(
      'UPDATE sync_outbox SET retry_count = retry_count + 1, next_retry_at_ms = ? WHERE mutation_id = ?;'
    );
    for (const id of mutationIds) stmt.run(nextRetryAtMs, id);
  }

  /** Returns the union of every SHA-256 `imageAssetId` across live `cards`, `card_revisions`, `trash_items`, and `sync_outbox`. */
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
      const rec = obj as Record<string, unknown>;
      if (typeof rec.imageAssetId === 'string' && isValidAssetId(rec.imageAssetId)) {
        ids.add(rec.imageAssetId);
      }
      if (rec.snapshot && typeof rec.snapshot === 'object') {
        extractFromParsed(rec.snapshot);
      }
      if (Array.isArray(rec.cards)) {
        for (const c of rec.cards) extractFromParsed(c);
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
      `SELECT snapshot_json FROM card_revisions WHERE snapshot_json LIKE '%"imageAssetId"%';`,
      'snapshot_json'
    );
    collectFiltered(
      `SELECT snapshot_json FROM trash_items WHERE snapshot_json LIKE '%"imageAssetId"%';`,
      'snapshot_json'
    );
    collectFiltered(
      `SELECT payload_json FROM sync_outbox WHERE entity_type IN ('card','trash','revision') AND payload_json LIKE '%"imageAssetId"%';`,
      'payload_json'
    );
    return ids;
  }

  private saveLocalAndSyncMetaInternal(local: LocalDeviceSettings, meta: LocalSyncDeviceMetadata): void {
    this.db
      .prepare(`
        INSERT INTO local_device_state (
          singleton_id, device_id, owner_user_id, shortcuts_by_os_json, shortcut_local_override,
          launch_at_login, show_in_dock_or_taskbar, auto_paste_enabled, default_terminal_shell,
          terminal_ctrl_c_copies_selected, last_selected_profile_id, sync_cursor, last_synced_at_ms,
          cached_plan, cached_trial_ends_at_ms, cached_entitlement_status, cached_entitlement_source, cached_archive_until_ms
        ) VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(singleton_id) DO UPDATE SET
          owner_user_id = excluded.owner_user_id,
          shortcuts_by_os_json = excluded.shortcuts_by_os_json,
          shortcut_local_override = excluded.shortcut_local_override,
          launch_at_login = excluded.launch_at_login,
          show_in_dock_or_taskbar = excluded.show_in_dock_or_taskbar,
          auto_paste_enabled = excluded.auto_paste_enabled,
          default_terminal_shell = excluded.default_terminal_shell,
          terminal_ctrl_c_copies_selected = excluded.terminal_ctrl_c_copies_selected,
          last_selected_profile_id = excluded.last_selected_profile_id,
          sync_cursor = excluded.sync_cursor,
          last_synced_at_ms = excluded.last_synced_at_ms,
          cached_plan = excluded.cached_plan,
          cached_trial_ends_at_ms = excluded.cached_trial_ends_at_ms,
          cached_entitlement_status = excluded.cached_entitlement_status,
          cached_entitlement_source = excluded.cached_entitlement_source,
          cached_archive_until_ms = excluded.cached_archive_until_ms;
      `)
      .run(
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
        meta.syncCursor,
        meta.lastSyncedAtMs,
        meta.cachedPlan,
        meta.cachedTrialEndsAtMs,
        meta.cachedEntitlementStatus,
        meta.cachedEntitlementSource,
        meta.cachedArchiveUntilMs
      );
  }
}

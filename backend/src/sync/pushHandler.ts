import * as crypto from 'node:crypto';
import { assertActiveSyncEntitlement } from '../billing/entitlements';
import { acquireUserSyncLock, type DbPool, type QueryExecutor } from '../db/pool';
import { Errors } from '../http/errors';
import {
  ALL_CARD_FIELD_GROUPS,
  evaluateRevisionCoalescing,
  extractFieldMetadata,
  mergeChecklistTypePayloads,
  mergeEntityFields,
  packFieldMetadata,
  resolveCustomThemeMerge
} from './conflictResolver';
import { purgeTrashedEntityById, reviveWorkspaceIfDeleted } from './trashHandler';
import {
  SYNC_QUOTAS,
  isValidUuid,
  normalizeUuid,
  type AuthenticatedContext,
  type CardRevisionRow,
  type CardRow,
  type ContentSegment,
  type CustomThemeRow,
  type EntityType,
  type PushResponse,
  type PushResultItem,
  type RevisionKind,
  type StoredRect,
  type SyncMutation,
  type UserPreferencesRow,
  type UserRow,
  type WorkspaceRow,
  type ZoneRow
} from '../types';

const UPSERT_ORDER: Record<EntityType, number> = {
  workspace: 0,
  zone: 1,
  card: 2,
  custom_theme: 3,
  preferences: 4,
  revision: 5,
  trash: 6
};

const DELETE_ORDER: Record<EntityType, number> = {
  trash: 0,
  revision: 1,
  preferences: 2,
  custom_theme: 3,
  card: 4,
  zone: 5,
  workspace: 6
};

/**
 * Wave-aware FK-safe sort: within each chronological wave, parent upserts precede child upserts
 * (`workspace` -> `card` -> `custom_theme` -> `preferences` -> `revision` -> `trash`) and deletes
 * run in child->parent order. Whenever the same entity transitions between `delete` and non-`delete`
 * in one batch (e.g. offline `upsert -> delete -> upsert` restore), a new wave barrier preserves exact
 * chronological order so a restore is NEVER reordered before its earlier delete.
 */
export function sortMutationsForFkSafety(mutations: SyncMutation[]): SyncMutation[] {
  const lastOpIsDeleteByEntity = new Map<string, boolean>();
  let currentWave = 0;
  const annotated = mutations.map((mutation, originalIndex) => {
    const key = `${mutation.entityType}:${mutation.entityId.toUpperCase()}`;
    const isDelete = mutation.operation === 'delete';
    const prevIsDelete = lastOpIsDeleteByEntity.get(key);
    if (prevIsDelete !== undefined && prevIsDelete !== isDelete) {
      currentWave += 1;
      lastOpIsDeleteByEntity.clear();
    }
    lastOpIsDeleteByEntity.set(key, isDelete);
    return { mutation, wave: currentWave, originalIndex };
  });

  annotated.sort((a, b) => {
    if (a.wave !== b.wave) {
      return a.wave - b.wave;
    }
    const aIsDelete = a.mutation.operation === 'delete';
    const bIsDelete = b.mutation.operation === 'delete';
    if (aIsDelete !== bIsDelete) {
      return aIsDelete ? 1 : -1;
    }
    const orderDiff = !aIsDelete
      ? UPSERT_ORDER[a.mutation.entityType] - UPSERT_ORDER[b.mutation.entityType]
      : DELETE_ORDER[a.mutation.entityType] - DELETE_ORDER[b.mutation.entityType];
    if (orderDiff !== 0) return orderDiff;
    return a.originalIndex - b.originalIndex;
  });

  return annotated.map((entry) => entry.mutation);
}

function parseClientTimestampMs(iso: string, fallback: Date): number {
  const parsed = Date.parse(iso);
  return Number.isFinite(parsed) ? parsed : fallback.getTime();
}

function defaultRect(w: number, h: number): StoredRect {
  return { x: 40, y: 40, width: w, height: h };
}

function readRect(value: unknown, fallback: StoredRect): StoredRect {
  if (!value || typeof value !== 'object') return fallback;
  const r = value as Record<string, unknown>;
  if (
    typeof r.x === 'number' &&
    typeof r.y === 'number' &&
    typeof r.width === 'number' &&
    typeof r.height === 'number'
  ) {
    return { x: r.x, y: r.y, width: r.width, height: r.height };
  }
  return fallback;
}

function buildCardSnapshot(card: {
  card_type: string;
  title: string;
  card_description: string;
  segments: ContentSegment[];
  label_mode: string;
  show_title_on_card: boolean;
  symbol_name: string | null;
  image_asset_id: string | null;
  terminal_directory: string;
  terminal_command: string;
  terminal_shell: string | null;
  show_mini_terminal: boolean;
  browser_url: string;
  background_color_hex: string;
  foreground_color_hex: string;
  dark_background_color_hex?: string | null;
  dark_foreground_color_hex?: string | null;
  color_preset_id: string | null;
  presets?: Record<string, unknown>[];
  type_payload?: Record<string, unknown>;
}): Record<string, unknown> {
  return {
    cardType: card.card_type,
    title: card.title,
    cardDescription: card.card_description,
    segments: card.segments,
    labelMode: card.label_mode,
    showTitleOnCard: card.show_title_on_card,
    symbolName: card.symbol_name,
    imageAssetId: card.image_asset_id,
    terminalDirectory: card.terminal_directory,
    terminalCommand: card.terminal_command,
    terminalShell: card.terminal_shell,
    showMiniTerminalOnCard: card.show_mini_terminal,
    browserURL: card.browser_url,
    backgroundColorHex: card.background_color_hex,
    foregroundColorHex: card.foreground_color_hex,
    darkBackgroundColorHex: card.dark_background_color_hex ?? null,
    darkForegroundColorHex: card.dark_foreground_color_hex ?? null,
    colorPresetId: card.color_preset_id,
    presets: card.presets ?? [],
    typePayload: card.type_payload ?? {}
  };
}

function computeSnapshotHash(snapshot: Record<string, unknown>): string {
  return crypto.createHash('sha256').update(JSON.stringify(snapshot)).digest('hex');
}

function requireValidUuid(raw: string, fieldName: string): string {
  if (!isValidUuid(raw)) {
    throw Errors.badRequest('INVALID_UUID', `${fieldName} must be a valid UUID.`);
  }
  return normalizeUuid(raw);
}

async function logSyncChange(
  tx: QueryExecutor,
  ownerUserId: string,
  entityType: EntityType,
  entityId: string,
  serverRev: number,
  now: Date
): Promise<number> {
  const res = await tx.query<{ seq: number | string }>(
    `/* query:sync_changes.insert */
     INSERT INTO sync_changes (owner_user_id, entity_type, entity_id, server_rev, created_at)
     VALUES ($1, $2, $3, $4, $5)
     RETURNING seq`,
    [ownerUserId, entityType, entityId, serverRev, now.toISOString()]
  );
  return Number(res.rows[0]?.seq ?? 0);
}

async function logWorkspaceActivity(
  tx: QueryExecutor,
  params: {
    workspaceId: string;
    ownerUserId: string;
    actorDeviceName: string;
    eventType: string;
    targetCardId: string | null;
    targetTitle: string;
    now: Date;
  }
): Promise<void> {
  const id = crypto.randomUUID().toUpperCase();
  await tx.query(
    `/* query:workspace_activity.insert */
     INSERT INTO workspace_activity (
       id, workspace_id, owner_user_id, actor_device_name, event_type, target_card_id, target_title, created_at
     )
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
    [
      id,
      params.workspaceId,
      params.ownerUserId,
      params.actorDeviceName,
      params.eventType,
      params.targetCardId,
      params.targetTitle,
      params.now.toISOString()
    ]
  );
}

/**
 * Per-transaction batch state avoiding N+1 quota queries AND closing the 100-mutation storage quota
 * bypass window (where `users.storage_bytes_used` is updated once at transaction end).
 */
interface PushBatchContext {
  baseStorageBytes: number | null;
  runningStorageDelta: number;
  liveCardCount: number | null;
}

async function assertStorageQuota(
  tx: QueryExecutor,
  userId: string,
  deltaBytes: number,
  batchCtx: PushBatchContext
): Promise<void> {
  if (deltaBytes <= 0) return;
  if (batchCtx.baseStorageBytes === null) {
    const userRes = await tx.query<UserRow>(
      `/* query:users.findById */
       SELECT * FROM users WHERE id = $1`,
      [userId]
    );
    batchCtx.baseStorageBytes = Number(userRes.rows[0]?.storage_bytes_used ?? 0);
  }
  const effectiveCurrent = Math.max(0, batchCtx.baseStorageBytes + batchCtx.runningStorageDelta);
  if (effectiveCurrent + deltaBytes > SYNC_QUOTAS.MAX_STORAGE_BYTES) {
    throw Errors.quotaExceeded(
      'Cloud storage limit reached (2 GB). Free space by emptying Trash or removing unused label images.'
    );
  }
}

async function ensureLiveCardCountLoaded(
  tx: QueryExecutor,
  userId: string,
  batchCtx: PushBatchContext
): Promise<number> {
  if (batchCtx.liveCardCount === null) {
    const countRes = await tx.query<{ count: number | string }>(
      `/* query:cards.countLiveByOwner */
       SELECT COUNT(*)::int AS count FROM cards WHERE owner_user_id = $1 AND deleted_at IS NULL`,
      [userId]
    );
    batchCtx.liveCardCount = Number(countRes.rows[0]?.count ?? 0);
  }
  return batchCtx.liveCardCount;
}

async function addStorageBytes(
  tx: QueryExecutor,
  userId: string,
  deltaBytes: number,
  now: Date
): Promise<void> {
  if (deltaBytes === 0) return;
  await tx.query(
    `/* query:users.incrementStorageBytes */
     UPDATE users SET storage_bytes_used = GREATEST(0, storage_bytes_used + $2), updated_at = $3 WHERE id = $1`,
    [userId, deltaBytes, now.toISOString()]
  );
}

async function applyWorkspaceMutation(
  tx: QueryExecutor,
  ctx: AuthenticatedContext,
  mutation: SyncMutation,
  now: Date,
  batchCtx: PushBatchContext
): Promise<{ result: PushResultItem; seq: number; storageDelta: number }> {
  const workspaceId = normalizeUuid(mutation.entityId);
  const clientTsMs = parseClientTimestampMs(mutation.clientTimestamp, now);
  const existingRes = await tx.query<WorkspaceRow>(
    `/* query:workspaces.findByIdAndOwner */
     SELECT * FROM workspaces WHERE id = $1 AND owner_user_id = $2`,
    [workspaceId, ctx.userId]
  );
  const existing = existingRes.rows[0];

  if (mutation.operation === 'delete') {
    if (!existing) {
      return {
        result: { mutationId: mutation.mutationId, status: 'applied', serverRev: 1, conflictRevisionId: null },
        seq: 0,
        storageDelta: 0
      };
    }
    const nextRev = Number(existing.server_rev) + 1;
    await tx.query(
      `/* query:workspaces.softDelete */
       UPDATE workspaces
       SET deleted_at = $3, deleted_by_device_id = $4, server_rev = $5, updated_at = $3
       WHERE id = $1 AND owner_user_id = $2`,
      [workspaceId, ctx.userId, now.toISOString(), ctx.deviceId, nextRev]
    );
    const softDeletedCards = await tx.query<{ id: string }>(
      `/* query:cards.softDeleteByWorkspace */
       UPDATE cards
       SET deleted_at = COALESCE(deleted_at, $3), deleted_by_device_id = COALESCE(deleted_by_device_id, $4),
           server_rev = server_rev + 1, updated_at = $3
       WHERE workspace_id = $1 AND owner_user_id = $2 AND deleted_at IS NULL
       RETURNING id`,
      [workspaceId, ctx.userId, now.toISOString(), ctx.deviceId]
    );
    if (batchCtx.liveCardCount !== null && softDeletedCards.rows.length > 0) {
      batchCtx.liveCardCount = Math.max(0, batchCtx.liveCardCount - softDeletedCards.rows.length);
    }
    await tx.query(
      `/* query:zones.softDeleteByWorkspace */
       UPDATE zones
       SET deleted_at = COALESCE(deleted_at, $3), deleted_by_device_id = COALESCE(deleted_by_device_id, $4),
           server_rev = server_rev + 1, updated_at = $3
       WHERE workspace_id = $1 AND owner_user_id = $2 AND deleted_at IS NULL`,
      [workspaceId, ctx.userId, now.toISOString(), ctx.deviceId]
    );
    const seq1 = await logSyncChange(tx, ctx.userId, 'workspace', workspaceId, nextRev, now);
    const seq2 = await logSyncChange(tx, ctx.userId, 'trash', workspaceId, nextRev, now);
    return {
      result: { mutationId: mutation.mutationId, status: 'applied', serverRev: nextRev, conflictRevisionId: null },
      seq: Math.max(seq1, seq2),
      storageDelta: 0
    };
  }

  const p = mutation.payload;
  const incomingName = typeof p.name === 'string' && p.name.trim() ? p.name.trim() : existing?.name ?? 'Untitled';
  const incomingOrder = typeof p.creationOrder === 'number' ? p.creationOrder : existing?.creation_order ?? 0;
  const incomingFrame = readRect(
    p.masterListFrame,
    existing?.master_list_frame ?? defaultRect(320, 520)
  );
  const incomingScroll =
    typeof p.masterListScrollOffset === 'number'
      ? p.masterListScrollOffset
      : existing?.master_list_scroll_offset ?? 0;
  const incomingAppBindings = Array.isArray(p.appBindings)
    ? (p.appBindings as Record<string, unknown>[])
    : existing?.app_bindings ?? [];
  const incomingThemeSettings =
    p.themeSettings && typeof p.themeSettings === 'object' && !Array.isArray(p.themeSettings)
      ? (p.themeSettings as Record<string, unknown>)
      : existing?.theme_settings ?? null;
  const incomingExtra =
    p.extraFields && typeof p.extraFields === 'object'
      ? (p.extraFields as Record<string, unknown>)
      : existing?.extra_fields ?? {};

  if (!existing) {
    const payloadBytes = Buffer.byteLength(JSON.stringify(p), 'utf8');
    await assertStorageQuota(tx, ctx.userId, payloadBytes, batchCtx);
    const timestamps: Record<string, number> = {
      name: clientTsMs,
      creationOrder: clientTsMs,
      masterListFrame: clientTsMs,
      appBindings: clientTsMs,
      themeSettings: clientTsMs
    };
    const revs: Record<string, number> = {
      name: 1,
      creationOrder: 1,
      masterListFrame: 1,
      appBindings: 1,
      themeSettings: 1
    };
    const packedMeta = packFieldMetadata(timestamps, revs);
    const createdAtIso =
      typeof p.createdAt === 'string' ? p.createdAt : now.toISOString();

    await tx.query(
      `/* query:workspaces.insert */
       INSERT INTO workspaces (
         id, owner_user_id, name, creation_order, master_list_frame, master_list_scroll_offset,
         app_bindings, theme_settings, extra_fields, server_rev, field_timestamps, deleted_at, deleted_by_device_id, created_at, updated_at
       )
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, 1, $10, NULL, NULL, $11, $12)`,
      [
        workspaceId,
        ctx.userId,
        incomingName,
        incomingOrder,
        incomingFrame,
        incomingScroll,
        JSON.stringify(incomingAppBindings),
        incomingThemeSettings ? JSON.stringify(incomingThemeSettings) : null,
        incomingExtra,
        packedMeta,
        createdAtIso,
        now.toISOString()
      ]
    );
    const seq = await logSyncChange(tx, ctx.userId, 'workspace', workspaceId, 1, now);
    return {
      result: { mutationId: mutation.mutationId, status: 'applied', serverRev: 1, conflictRevisionId: null },
      seq,
      storageDelta: payloadBytes
    };
  }

  const { timestamps: serverTs, revs: serverRevs } = extractFieldMetadata(existing.field_timestamps);
  const changed =
    mutation.changedFields.length > 0
      ? mutation.changedFields
      : ['name', 'masterListFrame', 'appBindings', 'themeSettings'];

  const outcome = mergeEntityFields({
    serverRecord: {
      name: existing.name,
      creation_order: existing.creation_order,
      master_list_frame: existing.master_list_frame,
      master_list_scroll_offset: existing.master_list_scroll_offset,
      app_bindings: existing.app_bindings ?? [],
      theme_settings: existing.theme_settings ?? null
    },
    serverRev: Number(existing.server_rev),
    serverDeletedAtMs: existing.deleted_at ? new Date(existing.deleted_at).getTime() : null,
    serverFieldTimestamps: serverTs,
    serverFieldRevs: serverRevs,
    incomingBaseRev: mutation.baseRev,
    incomingTimestampMs: clientTsMs,
    incomingChangedFields: changed,
    incomingPatch: {
      name: incomingName,
      creation_order: incomingOrder,
      master_list_frame: incomingFrame,
      master_list_scroll_offset: incomingScroll,
      app_bindings: incomingAppBindings,
      theme_settings: incomingThemeSettings
    },
    fieldExtractors: {
      name: (w) => w.name,
      creationOrder: (w) => w.creation_order,
      masterListFrame: (w) => ({
        frame: w.master_list_frame,
        scroll: w.master_list_scroll_offset
      }),
      appBindings: (w) => w.app_bindings,
      themeSettings: (w) => w.theme_settings
    },
    fieldAppliers: {
      name: (target, src) => {
        if (src.name !== undefined) target.name = src.name;
      },
      creationOrder: (target, src) => {
        if (src.creation_order !== undefined) target.creation_order = src.creation_order;
      },
      masterListFrame: (target, src) => {
        if (src.master_list_frame !== undefined) target.master_list_frame = src.master_list_frame;
        if (src.master_list_scroll_offset !== undefined) {
          target.master_list_scroll_offset = src.master_list_scroll_offset;
        }
      },
      appBindings: (target, src) => {
        if (src.app_bindings !== undefined) target.app_bindings = src.app_bindings;
      },
      themeSettings: (target, src) => {
        if (src.theme_settings !== undefined) target.theme_settings = src.theme_settings;
      }
    }
  });

  const packedMeta = packFieldMetadata(outcome.nextFieldTimestamps, outcome.nextFieldRevs);
  await tx.query(
    `/* query:workspaces.update */
     UPDATE workspaces
     SET name = $3,
         creation_order = $4,
         master_list_frame = $5,
         master_list_scroll_offset = $6,
         app_bindings = $7,
         theme_settings = $8,
         extra_fields = $9,
         server_rev = $10,
         field_timestamps = $11,
         deleted_at = NULL,
         deleted_by_device_id = NULL,
         updated_at = $12
     WHERE id = $1 AND owner_user_id = $2`,
    [
      workspaceId,
      ctx.userId,
      outcome.mergedRecord.name,
      outcome.mergedRecord.creation_order,
      outcome.mergedRecord.master_list_frame,
      outcome.mergedRecord.master_list_scroll_offset,
      JSON.stringify(outcome.mergedRecord.app_bindings),
      outcome.mergedRecord.theme_settings ? JSON.stringify(outcome.mergedRecord.theme_settings) : null,
      incomingExtra,
      outcome.nextServerRev,
      packedMeta,
      now.toISOString()
    ]
  );

  if (existing.name !== outcome.mergedRecord.name) {
    await logWorkspaceActivity(tx, {
      workspaceId,
      ownerUserId: ctx.userId,
      actorDeviceName: ctx.deviceName,
      eventType: 'renamed',
      targetCardId: null,
      targetTitle: outcome.mergedRecord.name,
      now
    });
  }

  let seq = await logSyncChange(tx, ctx.userId, 'workspace', workspaceId, outcome.nextServerRev, now);
  if (outcome.revived) {
    seq = Math.max(seq, await logSyncChange(tx, ctx.userId, 'trash', workspaceId, outcome.nextServerRev, now));
  }
  return {
    result: {
      mutationId: mutation.mutationId,
      status: outcome.status === 'conflict_backup_saved' ? 'merged' : outcome.status,
      serverRev: outcome.nextServerRev,
      conflictRevisionId: null
    },
    seq,
    storageDelta: 0
  };
}

interface CardMergeShape {
  title: string;
  card_description: string;
  segments: ContentSegment[];
  label_mode: string;
  show_title_on_card: boolean;
  symbol_name: string | null;
  image_asset_id: string | null;
  background_color_hex: string;
  foreground_color_hex: string;
  dark_background_color_hex: string | null;
  dark_foreground_color_hex: string | null;
  color_preset_id: string | null;
  appearance_json: Record<string, unknown> | null;
  frame: StoredRect;
  z_index: number;
  is_dedicated_visible: boolean;
  has_been_displayed: boolean;
  terminal_directory: string;
  terminal_command: string;
  terminal_shell: string | null;
  show_mini_terminal: boolean;
  browser_url: string;
  browser_expanded_frame: StoredRect | null;
  presets: Record<string, unknown>[];
  type_payload: Record<string, unknown>;
}

const CARD_FIELD_EXTRACTORS: Record<string, (c: CardMergeShape) => unknown> = {
  title: (c) => c.title,
  cardDescription: (c) => c.card_description,
  segments: (c) => c.segments,
  appearance: (c) => ({
    label_mode: c.label_mode,
    show_title_on_card: c.show_title_on_card,
    symbol_name: c.symbol_name,
    image_asset_id: c.image_asset_id,
    background_color_hex: c.background_color_hex,
    foreground_color_hex: c.foreground_color_hex,
    dark_background_color_hex: c.dark_background_color_hex,
    dark_foreground_color_hex: c.dark_foreground_color_hex,
    color_preset_id: c.color_preset_id,
    appearance_json: c.appearance_json
  }),
  frame: (c) => ({
    frame: c.frame,
    z_index: c.z_index,
    is_dedicated_visible: c.is_dedicated_visible,
    has_been_displayed: c.has_been_displayed
  }),
  terminalConfig: (c) => ({
    terminal_directory: c.terminal_directory,
    terminal_command: c.terminal_command,
    terminal_shell: c.terminal_shell,
    show_mini_terminal: c.show_mini_terminal
  }),
  browserConfig: (c) => ({
    browser_url: c.browser_url,
    browser_expanded_frame: c.browser_expanded_frame
  }),
  presets: (c) => c.presets,
  typePayload: (c) => c.type_payload
};

const CARD_FIELD_APPLIERS: Record<
  string,
  (target: CardMergeShape, src: Partial<CardMergeShape>) => void
> = {
  title: (t, s) => {
    if (s.title !== undefined) t.title = s.title;
  },
  cardDescription: (t, s) => {
    if (s.card_description !== undefined) t.card_description = s.card_description;
  },
  segments: (t, s) => {
    if (s.segments !== undefined) t.segments = s.segments;
  },
  appearance: (t, s) => {
    if (s.label_mode !== undefined) t.label_mode = s.label_mode;
    if (s.show_title_on_card !== undefined) t.show_title_on_card = s.show_title_on_card;
    if (s.symbol_name !== undefined) t.symbol_name = s.symbol_name;
    if (s.image_asset_id !== undefined) t.image_asset_id = s.image_asset_id;
    if (s.background_color_hex !== undefined) t.background_color_hex = s.background_color_hex;
    if (s.foreground_color_hex !== undefined) t.foreground_color_hex = s.foreground_color_hex;
    if (s.dark_background_color_hex !== undefined) t.dark_background_color_hex = s.dark_background_color_hex;
    if (s.dark_foreground_color_hex !== undefined) t.dark_foreground_color_hex = s.dark_foreground_color_hex;
    if (s.color_preset_id !== undefined) t.color_preset_id = s.color_preset_id;
    if (s.appearance_json !== undefined) t.appearance_json = s.appearance_json;
  },
  frame: (t, s) => {
    if (s.frame !== undefined) t.frame = s.frame;
    if (s.z_index !== undefined) t.z_index = s.z_index;
    if (s.is_dedicated_visible !== undefined) t.is_dedicated_visible = s.is_dedicated_visible;
    if (s.has_been_displayed !== undefined) t.has_been_displayed = s.has_been_displayed;
  },
  terminalConfig: (t, s) => {
    if (s.terminal_directory !== undefined) t.terminal_directory = s.terminal_directory;
    if (s.terminal_command !== undefined) t.terminal_command = s.terminal_command;
    if (s.terminal_shell !== undefined) t.terminal_shell = s.terminal_shell;
    if (s.show_mini_terminal !== undefined) t.show_mini_terminal = s.show_mini_terminal;
  },
  browserConfig: (t, s) => {
    if (s.browser_url !== undefined) t.browser_url = s.browser_url;
    if (s.browser_expanded_frame !== undefined) t.browser_expanded_frame = s.browser_expanded_frame;
  },
  presets: (t, s) => {
    if (s.presets !== undefined) t.presets = s.presets;
  },
  typePayload: (t, s) => {
    if (s.type_payload !== undefined) t.type_payload = s.type_payload;
  }
};

function parseIncomingCardPatch(
  p: Record<string, unknown>,
  fallback?: CardRow
): CardMergeShape & { workspace_id: string; card_type: string; extra_fields: Record<string, unknown> } {
  const workspaceIdRaw =
    typeof p.profileId === 'string'
      ? p.profileId
      : typeof p.workspaceId === 'string'
        ? p.workspaceId
        : fallback?.workspace_id ?? '';
  const extraFields: Record<string, unknown> =
    p.extraFields && typeof p.extraFields === 'object'
      ? { ...(p.extraFields as Record<string, unknown>) }
      : { ...(fallback?.extra_fields ?? {}) };
  if (Array.isArray(p.referenceHints)) {
    extraFields.referenceHints = p.referenceHints;
  }

  return {
    workspace_id: workspaceIdRaw ? normalizeUuid(workspaceIdRaw) : '',
    card_type: typeof p.cardType === 'string' ? p.cardType : fallback?.card_type ?? 'snippet',
    title: typeof p.title === 'string' ? p.title : fallback?.title ?? 'Untitled',
    card_description:
      typeof p.cardDescription === 'string' ? p.cardDescription : fallback?.card_description ?? '',
    segments: Array.isArray(p.segments)
      ? (p.segments as ContentSegment[])
      : fallback?.segments ?? [],
    label_mode: typeof p.labelMode === 'string' ? p.labelMode : fallback?.label_mode ?? 'text',
    show_title_on_card:
      typeof p.showTitleOnCard === 'boolean'
        ? p.showTitleOnCard
        : fallback?.show_title_on_card ?? true,
    symbol_name:
      p.symbolName === null
        ? null
        : typeof p.symbolName === 'string'
          ? p.symbolName
          : fallback?.symbol_name ?? null,
    image_asset_id:
      p.imageAssetId === null
        ? null
        : typeof p.imageAssetId === 'string'
          ? p.imageAssetId.trim().toLowerCase()
          : fallback?.image_asset_id ?? null,
    terminal_directory:
      typeof p.terminalDirectory === 'string'
        ? p.terminalDirectory
        : fallback?.terminal_directory ?? '',
    terminal_command:
      typeof p.terminalCommand === 'string' ? p.terminalCommand : fallback?.terminal_command ?? '',
    terminal_shell:
      p.terminalShell === null
        ? null
        : typeof p.terminalShell === 'string'
          ? p.terminalShell
          : fallback?.terminal_shell ?? null,
    show_mini_terminal:
      typeof p.showMiniTerminalOnCard === 'boolean'
        ? p.showMiniTerminalOnCard
        : fallback?.show_mini_terminal ?? false,
    browser_url:
      typeof p.browserURL === 'string'
        ? p.browserURL
        : fallback?.browser_url ?? 'https://google.com',
    browser_expanded_frame:
      p.browserExpandedFrame === null
        ? null
        : p.browserExpandedFrame !== undefined
          ? readRect(p.browserExpandedFrame, defaultRect(860, 620))
          : fallback?.browser_expanded_frame ?? null,
    background_color_hex:
      typeof p.backgroundColorHex === 'string'
        ? p.backgroundColorHex
        : fallback?.background_color_hex ?? '#2B2F3A',
    foreground_color_hex:
      typeof p.foregroundColorHex === 'string'
        ? p.foregroundColorHex
        : fallback?.foreground_color_hex ?? '#FFFFFF',
    dark_background_color_hex:
      p.darkBackgroundColorHex === null
        ? null
        : typeof p.darkBackgroundColorHex === 'string'
          ? p.darkBackgroundColorHex
          : fallback?.dark_background_color_hex ?? null,
    dark_foreground_color_hex:
      p.darkForegroundColorHex === null
        ? null
        : typeof p.darkForegroundColorHex === 'string'
          ? p.darkForegroundColorHex
          : fallback?.dark_foreground_color_hex ?? null,
    color_preset_id:
      p.colorPresetId === null
        ? null
        : typeof p.colorPresetId === 'string'
          ? p.colorPresetId
          : fallback?.color_preset_id ?? null,
    appearance_json:
      p.appearance === null
        ? null
        : p.appearance && typeof p.appearance === 'object' && !Array.isArray(p.appearance)
          ? (p.appearance as Record<string, unknown>)
          : fallback?.appearance_json ?? null,
    is_dedicated_visible:
      typeof p.isDedicatedVisible === 'boolean'
        ? p.isDedicatedVisible
        : fallback?.is_dedicated_visible ?? true,
    has_been_displayed:
      typeof p.hasBeenDisplayedOnCanvas === 'boolean'
        ? p.hasBeenDisplayedOnCanvas
        : fallback?.has_been_displayed ?? true,
    frame: readRect(p.frame, fallback?.frame ?? defaultRect(240, 144)),
    z_index: typeof p.zIndex === 'number' ? p.zIndex : fallback?.z_index ?? 0,
    presets: Array.isArray(p.presets)
      ? (p.presets as Record<string, unknown>[])
      : fallback?.presets ?? [],
    type_payload:
      p.typePayload && typeof p.typePayload === 'object' && !Array.isArray(p.typePayload)
        ? (p.typePayload as Record<string, unknown>)
        : fallback?.type_payload ?? {},
    extra_fields: extraFields
  };
}

async function applyCardMutation(
  tx: QueryExecutor,
  ctx: AuthenticatedContext,
  mutation: SyncMutation,
  now: Date,
  batchCtx: PushBatchContext
): Promise<{ result: PushResultItem; seq: number; storageDelta: number }> {
  const cardId = normalizeUuid(mutation.entityId);
  const clientTsMs = parseClientTimestampMs(mutation.clientTimestamp, now);

  const existingRes = await tx.query<CardRow>(
    `/* query:cards.findByIdAndOwner */
     SELECT * FROM cards WHERE id = $1 AND owner_user_id = $2`,
    [cardId, ctx.userId]
  );
  const existing = existingRes.rows[0];

  if (mutation.operation === 'delete') {
    if (!existing) {
      return {
        result: { mutationId: mutation.mutationId, status: 'applied', serverRev: 1, conflictRevisionId: null },
        seq: 0,
        storageDelta: 0
      };
    }
    const wasLive = existing.deleted_at === null;
    const nextRev = Number(existing.server_rev) + 1;
    await tx.query(
      `/* query:cards.softDelete */
       UPDATE cards
       SET deleted_at = $3, deleted_by_device_id = $4, server_rev = $5, updated_at = $3
       WHERE id = $1 AND owner_user_id = $2`,
      [cardId, ctx.userId, now.toISOString(), ctx.deviceId, nextRev]
    );
    if (wasLive && batchCtx.liveCardCount !== null) {
      batchCtx.liveCardCount = Math.max(0, batchCtx.liveCardCount - 1);
    }

    const snapshot = buildCardSnapshot(existing);
    const revId = crypto.randomUUID().toUpperCase();
    const byteSize = Buffer.byteLength(JSON.stringify(snapshot), 'utf8');
    await tx.query(
      `/* query:card_revisions.insert */
       INSERT INTO card_revisions (
         id, card_id, workspace_id, owner_user_id, actor_user_id, actor_device_id, actor_device_name,
         revision_kind, label, is_pinned, summary, content_hash, snapshot, byte_size, created_at
       )
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)
       RETURNING *`,
      [
        revId,
        cardId,
        existing.workspace_id,
        ctx.userId,
        ctx.userId,
        ctx.deviceId,
        ctx.deviceName,
        'pre_delete',
        `Deleted from ${ctx.deviceName}`,
        false,
        'Moved to Trash',
        computeSnapshotHash(snapshot),
        snapshot,
        byteSize,
        now.toISOString()
      ]
    );

    await logWorkspaceActivity(tx, {
      workspaceId: existing.workspace_id,
      ownerUserId: ctx.userId,
      actorDeviceName: ctx.deviceName,
      eventType: 'card_deleted',
      targetCardId: cardId,
      targetTitle: existing.title,
      now
    });

    const seq1 = await logSyncChange(tx, ctx.userId, 'card', cardId, nextRev, now);
    const seq2 = await logSyncChange(tx, ctx.userId, 'trash', cardId, nextRev, now);
    return {
      result: { mutationId: mutation.mutationId, status: 'applied', serverRev: nextRev, conflictRevisionId: null },
      seq: Math.max(seq1, seq2),
      storageDelta: byteSize
    };
  }

  const incoming = parseIncomingCardPatch(mutation.payload, existing);
  if (!incoming.workspace_id) {
    throw Errors.badRequest('MISSING_WORKSPACE_ID', `Card ${cardId} requires profileId / workspaceId.`);
  }
  const incomingWorkspaceId = requireValidUuid(incoming.workspace_id, 'workspaceId');

  if (!existing) {
    // Enforce tenant isolation: target workspace must exist and belong to the authenticated user.
    const parentWsRes = await tx.query<WorkspaceRow>(
      `/* query:workspaces.findByIdAndOwner */
       SELECT * FROM workspaces WHERE id = $1 AND owner_user_id = $2`,
      [incomingWorkspaceId, ctx.userId]
    );
    if (!parentWsRes.rows[0]) {
      throw Errors.notFound(
        'WORKSPACE_NOT_FOUND',
        `Workspace ${incomingWorkspaceId} was not found for this account.`
      );
    }
    const revivedWsSeq = parentWsRes.rows[0].deleted_at
      ? await reviveWorkspaceIfDeleted(tx, incomingWorkspaceId, ctx.userId, now)
      : 0;

    // Enforce 25,000 live card quota and 2 GB storage quota before inserting a new card.
    const liveCardCount = await ensureLiveCardCountLoaded(tx, ctx.userId, batchCtx);
    if (liveCardCount >= SYNC_QUOTAS.MAX_CARDS) {
      throw Errors.quotaExceeded(`Maximum cloud card limit reached (${SYNC_QUOTAS.MAX_CARDS.toLocaleString()} cards).`);
    }

    const payloadBytes = Buffer.byteLength(JSON.stringify(mutation.payload), 'utf8');
    await assertStorageQuota(tx, ctx.userId, payloadBytes, batchCtx);

    const timestamps: Record<string, number> = {};
    const revs: Record<string, number> = {};
    for (const fg of ALL_CARD_FIELD_GROUPS) {
      timestamps[fg] = clientTsMs;
      revs[fg] = 1;
    }
    const packedMeta = packFieldMetadata(timestamps, revs);
    const createdAtIso =
      typeof mutation.payload.createdAt === 'string'
        ? mutation.payload.createdAt
        : now.toISOString();

    await tx.query(
      `/* query:cards.insert */
       INSERT INTO cards (
         id, workspace_id, owner_user_id, card_type, title, card_description, segments,
         label_mode, show_title_on_card, symbol_name, image_asset_id,
         terminal_directory, terminal_command, terminal_shell, show_mini_terminal,
         browser_url, browser_expanded_frame,
         background_color_hex, foreground_color_hex, color_preset_id,
         is_dedicated_visible, has_been_displayed, frame, z_index,
         presets, type_payload, extra_fields, server_rev, field_timestamps, deleted_at, deleted_by_device_id, created_at, updated_at,
         dark_background_color_hex, dark_foreground_color_hex, appearance_json
       )
       VALUES (
         $1, $2, $3, $4, $5, $6, $7,
         $8, $9, $10, $11,
         $12, $13, $14, $15,
         $16, $17,
         $18, $19, $20,
         $21, $22, $23, $24,
         $25, $26, $27, 1, $28, NULL, NULL, $29, $30,
         $31, $32, $33
       )`,
      [
        cardId,
        incomingWorkspaceId,
        ctx.userId,
        incoming.card_type,
        incoming.title,
        incoming.card_description,
        JSON.stringify(incoming.segments),
        incoming.label_mode,
        incoming.show_title_on_card,
        incoming.symbol_name,
        incoming.image_asset_id,
        incoming.terminal_directory,
        incoming.terminal_command,
        incoming.terminal_shell,
        incoming.show_mini_terminal,
        incoming.browser_url,
        incoming.browser_expanded_frame,
        incoming.background_color_hex,
        incoming.foreground_color_hex,
        incoming.color_preset_id,
        incoming.is_dedicated_visible,
        incoming.has_been_displayed,
        incoming.frame,
        incoming.z_index,
        JSON.stringify(incoming.presets),
        incoming.type_payload,
        incoming.extra_fields,
        packedMeta,
        createdAtIso,
        now.toISOString(),
        incoming.dark_background_color_hex,
        incoming.dark_foreground_color_hex,
        incoming.appearance_json
      ]
    );

    await logWorkspaceActivity(tx, {
      workspaceId: incomingWorkspaceId,
      ownerUserId: ctx.userId,
      actorDeviceName: ctx.deviceName,
      eventType: 'card_created',
      targetCardId: cardId,
      targetTitle: incoming.title,
      now
    });

    const seq = Math.max(revivedWsSeq, await logSyncChange(tx, ctx.userId, 'card', cardId, 1, now));
    if (batchCtx.liveCardCount !== null) {
      batchCtx.liveCardCount += 1;
    }
    return {
      result: { mutationId: mutation.mutationId, status: 'applied', serverRev: 1, conflictRevisionId: null },
      seq,
      storageDelta: payloadBytes
    };
  }

  // Existing card: run deterministic field-level merge.
  const { timestamps: serverTs, revs: serverRevs } = extractFieldMetadata(existing.field_timestamps);
  const changedFields =
    mutation.changedFields.length > 0 ? mutation.changedFields : [...ALL_CARD_FIELD_GROUPS];

  const outcome = mergeEntityFields<CardMergeShape>({
    serverRecord: {
      title: existing.title,
      card_description: existing.card_description,
      segments: existing.segments,
      label_mode: existing.label_mode,
      show_title_on_card: existing.show_title_on_card,
      symbol_name: existing.symbol_name,
      image_asset_id: existing.image_asset_id,
      background_color_hex: existing.background_color_hex,
      foreground_color_hex: existing.foreground_color_hex,
      dark_background_color_hex: existing.dark_background_color_hex ?? null,
      dark_foreground_color_hex: existing.dark_foreground_color_hex ?? null,
      color_preset_id: existing.color_preset_id,
      appearance_json: existing.appearance_json ?? null,
      frame: existing.frame,
      z_index: existing.z_index,
      is_dedicated_visible: existing.is_dedicated_visible,
      has_been_displayed: existing.has_been_displayed,
      terminal_directory: existing.terminal_directory,
      terminal_command: existing.terminal_command,
      terminal_shell: existing.terminal_shell,
      show_mini_terminal: existing.show_mini_terminal,
      browser_url: existing.browser_url,
      browser_expanded_frame: existing.browser_expanded_frame,
      presets: existing.presets ?? [],
      type_payload: existing.type_payload ?? {}
    },
    serverRev: Number(existing.server_rev),
    serverDeletedAtMs: existing.deleted_at ? new Date(existing.deleted_at).getTime() : null,
    serverFieldTimestamps: serverTs,
    serverFieldRevs: serverRevs,
    incomingBaseRev: mutation.baseRev,
    incomingTimestampMs: clientTsMs,
    incomingChangedFields: changedFields,
    incomingPatch: incoming,
    fieldExtractors: CARD_FIELD_EXTRACTORS,
    fieldAppliers: CARD_FIELD_APPLIERS
  });

  const m = outcome.mergedRecord;
  // Checklist item-level LWW merge when two devices concurrently toggle checkboxes (`EXP02`).
  if (
    existing.card_type === 'checklist' &&
    outcome.overlappingFields.includes('typePayload')
  ) {
    m.type_payload = mergeChecklistTypePayloads(
      existing.type_payload ?? {},
      incoming.type_payload ?? {},
      serverTs.typePayload ?? 0,
      clientTsMs
    );
    outcome.nextFieldTimestamps.typePayload = Math.max(serverTs.typePayload ?? 0, clientTsMs);
    outcome.nextFieldRevs.typePayload = outcome.nextServerRev;
    if (outcome.overlappingFields.length === 1) {
      outcome.status = 'merged';
      outcome.conflictBackupRecord = null;
      outcome.overlappingFields = [];
    }
  }
  const packedMeta = packFieldMetadata(outcome.nextFieldTimestamps, outcome.nextFieldRevs);

  // Support moving an existing card between workspaces after verifying tenant ownership.
  let targetWorkspaceId = existing.workspace_id;
  let revivedWorkspaceSeq = 0;
  if (incomingWorkspaceId !== existing.workspace_id.toUpperCase()) {
    const destWsRes = await tx.query<WorkspaceRow>(
      `/* query:workspaces.findByIdAndOwner */
       SELECT * FROM workspaces WHERE id = $1 AND owner_user_id = $2`,
      [incomingWorkspaceId, ctx.userId]
    );
    if (!destWsRes.rows[0]) {
      throw Errors.notFound(
        'WORKSPACE_NOT_FOUND',
        `Workspace ${incomingWorkspaceId} was not found for this account.`
      );
    }
    targetWorkspaceId = incomingWorkspaceId;
    if (destWsRes.rows[0].deleted_at) {
      revivedWorkspaceSeq = Math.max(
        revivedWorkspaceSeq,
        await reviveWorkspaceIfDeleted(tx, targetWorkspaceId, ctx.userId, now)
      );
    }
  }

  // Enforce storage quota on growing card updates so large payload edits cannot bypass the 2 GB cap.
  const prevCardBytes = Buffer.byteLength(JSON.stringify(buildCardSnapshot(existing)), 'utf8');
  const nextCardBytes = Buffer.byteLength(
    JSON.stringify(buildCardSnapshot({ card_type: existing.card_type, ...m })),
    'utf8'
  );
  const cardUpdateDelta = nextCardBytes - prevCardBytes;
  if (cardUpdateDelta > 0) {
    await assertStorageQuota(tx, ctx.userId, cardUpdateDelta, batchCtx);
  }

  // If reviving a card whose parent workspace was deleted, also revive and log the workspace (edit-wins-over-delete).
  if (outcome.revived) {
    revivedWorkspaceSeq = Math.max(
      revivedWorkspaceSeq,
      await reviveWorkspaceIfDeleted(tx, targetWorkspaceId, ctx.userId, now)
    );
  }

  await tx.query(
    `/* query:cards.update */
     UPDATE cards
     SET title = $3,
         card_description = $4,
         segments = $5,
         label_mode = $6,
         show_title_on_card = $7,
         symbol_name = $8,
         image_asset_id = $9,
         terminal_directory = $10,
         terminal_command = $11,
         terminal_shell = $12,
         show_mini_terminal = $13,
         browser_url = $14,
         browser_expanded_frame = $15,
         background_color_hex = $16,
         foreground_color_hex = $17,
         color_preset_id = $18,
         is_dedicated_visible = $19,
         has_been_displayed = $20,
         frame = $21,
         z_index = $22,
         presets = $23,
         type_payload = $24,
         extra_fields = $25,
         server_rev = $26,
         field_timestamps = $27,
         deleted_at = NULL,
         deleted_by_device_id = NULL,
         updated_at = $28,
         workspace_id = $29,
         dark_background_color_hex = $30,
         dark_foreground_color_hex = $31,
         appearance_json = $32
     WHERE id = $1 AND owner_user_id = $2`,
    [
      cardId,
      ctx.userId,
      m.title,
      m.card_description,
      JSON.stringify(m.segments),
      m.label_mode,
      m.show_title_on_card,
      m.symbol_name,
      m.image_asset_id,
      m.terminal_directory,
      m.terminal_command,
      m.terminal_shell,
      m.show_mini_terminal,
      m.browser_url,
      m.browser_expanded_frame,
      m.background_color_hex,
      m.foreground_color_hex,
      m.color_preset_id,
      m.is_dedicated_visible,
      m.has_been_displayed,
      m.frame,
      m.z_index,
      JSON.stringify(m.presets),
      m.type_payload,
      incoming.extra_fields,
      outcome.nextServerRev,
      packedMeta,
      now.toISOString(),
      targetWorkspaceId,
      m.dark_background_color_hex,
      m.dark_foreground_color_hex,
      m.appearance_json
    ]
  );

  let conflictRevisionId: string | null = null;
  let storageDelta = cardUpdateDelta;
  let latestSeq = Math.max(
    revivedWorkspaceSeq,
    await logSyncChange(tx, ctx.userId, 'card', cardId, outcome.nextServerRev, now)
  );

  if (outcome.revived) {
    if (batchCtx.liveCardCount !== null) {
      batchCtx.liveCardCount += 1;
    }
    latestSeq = Math.max(
      latestSeq,
      await logSyncChange(tx, ctx.userId, 'trash', cardId, outcome.nextServerRev, now)
    );
    await logWorkspaceActivity(tx, {
      workspaceId: targetWorkspaceId,
      ownerUserId: ctx.userId,
      actorDeviceName: ctx.deviceName,
      eventType: 'card_restored',
      targetCardId: cardId,
      targetTitle: m.title,
      now
    });
  }

  if (outcome.conflictBackupRecord) {
    const backupSnapshot = buildCardSnapshot({
      card_type: existing.card_type,
      ...outcome.conflictBackupRecord
    });
    const backupBytes = Buffer.byteLength(JSON.stringify(backupSnapshot), 'utf8');
    await assertStorageQuota(tx, ctx.userId, Math.max(0, cardUpdateDelta) + backupBytes, batchCtx);

    conflictRevisionId = crypto.randomUUID().toUpperCase();
    await tx.query(
      `/* query:card_revisions.insert */
       INSERT INTO card_revisions (
         id, card_id, workspace_id, owner_user_id, actor_user_id, actor_device_id, actor_device_name,
         revision_kind, label, is_pinned, summary, content_hash, snapshot, byte_size, created_at
       )
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)
       ON CONFLICT (id) DO NOTHING
       RETURNING *`,
      [
        conflictRevisionId,
        cardId,
        targetWorkspaceId,
        ctx.userId,
        ctx.userId,
        ctx.deviceId,
        ctx.deviceName,
        'conflict_backup',
        `Conflict backup · ${ctx.deviceName}`,
        false,
        `Offline conflict on ${outcome.overlappingFields.join(', ')}`,
        computeSnapshotHash(backupSnapshot),
        backupSnapshot,
        backupBytes,
        now.toISOString()
      ]
    );

    const revSeq = await logSyncChange(
      tx,
      ctx.userId,
      'revision',
      conflictRevisionId,
      outcome.nextServerRev,
      now
    );
    latestSeq = Math.max(latestSeq, revSeq);
    storageDelta += backupBytes;

    await logWorkspaceActivity(tx, {
      workspaceId: targetWorkspaceId,
      ownerUserId: ctx.userId,
      actorDeviceName: ctx.deviceName,
      eventType: 'conflict_saved',
      targetCardId: cardId,
      targetTitle: m.title,
      now
    });
  }

  return {
    result: {
      mutationId: mutation.mutationId,
      status: outcome.status,
      serverRev: outcome.nextServerRev,
      conflictRevisionId
    },
    seq: latestSeq,
    storageDelta
  };
}

async function applyZoneMutation(
  tx: QueryExecutor,
  ctx: AuthenticatedContext,
  mutation: SyncMutation,
  now: Date,
  batchCtx: PushBatchContext
): Promise<{ result: PushResultItem; seq: number; storageDelta: number }> {
  const zoneId = normalizeUuid(mutation.entityId);
  const clientTsMs = parseClientTimestampMs(mutation.clientTimestamp, now);
  const existingRes = await tx.query<ZoneRow>(
    `/* query:zones.findByIdAndOwner */
     SELECT * FROM zones WHERE id = $1 AND owner_user_id = $2`,
    [zoneId, ctx.userId]
  );
  const existing = existingRes.rows[0];

  if (mutation.operation === 'delete') {
    if (!existing) {
      return {
        result: { mutationId: mutation.mutationId, status: 'applied', serverRev: 1, conflictRevisionId: null },
        seq: 0,
        storageDelta: 0
      };
    }
    const nextRev = Number(existing.server_rev) + 1;
    await tx.query(
      `/* query:zones.softDelete */
       UPDATE zones
       SET deleted_at = $3, deleted_by_device_id = $4, server_rev = $5, updated_at = $3
       WHERE id = $1 AND owner_user_id = $2`,
      [zoneId, ctx.userId, now.toISOString(), ctx.deviceId, nextRev]
    );
    const seq = await logSyncChange(tx, ctx.userId, 'zone', zoneId, nextRev, now);
    return {
      result: { mutationId: mutation.mutationId, status: 'applied', serverRev: nextRev, conflictRevisionId: null },
      seq,
      storageDelta: 0
    };
  }

  const p = mutation.payload;
  const workspaceIdRaw =
    typeof p.profileId === 'string'
      ? p.profileId
      : typeof p.workspaceId === 'string'
        ? p.workspaceId
        : existing?.workspace_id ?? '';
  const workspaceId = workspaceIdRaw ? requireValidUuid(workspaceIdRaw, 'workspaceId') : '';
  if (!workspaceId) {
    throw Errors.badRequest('MISSING_WORKSPACE_ID', `Zone ${zoneId} requires profileId / workspaceId.`);
  }

  const incomingTitle = typeof p.title === 'string' && p.title.trim() ? p.title.trim() : existing?.title ?? 'Zone';
  const incomingDescription =
    typeof p.zoneDescription === 'string' ? p.zoneDescription : existing?.zone_description ?? '';
  const incomingTint = typeof p.tint === 'string' ? p.tint : existing?.tint ?? 'neutral';
  const incomingSurfaceStyle =
    p.surfaceStyle === 'frosted_blur' || p.surfaceStyle === 'clean_flat'
      ? p.surfaceStyle
      : existing?.surface_style ?? 'frosted_blur';
  const incomingBgHex =
    p.backgroundColorHex === null
      ? null
      : typeof p.backgroundColorHex === 'string'
        ? p.backgroundColorHex
        : existing?.background_color_hex ?? null;
  const incomingFgHex =
    p.foregroundColorHex === null
      ? null
      : typeof p.foregroundColorHex === 'string'
        ? p.foregroundColorHex
        : existing?.foreground_color_hex ?? null;
  const incomingDarkBgHex =
    p.darkBackgroundColorHex === null
      ? null
      : typeof p.darkBackgroundColorHex === 'string'
        ? p.darkBackgroundColorHex
        : existing?.dark_background_color_hex ?? null;
  const incomingDarkFgHex =
    p.darkForegroundColorHex === null
      ? null
      : typeof p.darkForegroundColorHex === 'string'
        ? p.darkForegroundColorHex
        : existing?.dark_foreground_color_hex ?? null;
  const incomingColorPresetId =
    p.colorPresetId === null
      ? null
      : typeof p.colorPresetId === 'string'
        ? p.colorPresetId
        : existing?.color_preset_id ?? null;
  const incomingAppearanceJson: Record<string, unknown> | null =
    p.appearance === null
      ? null
      : p.appearance && typeof p.appearance === 'object' && !Array.isArray(p.appearance)
        ? (p.appearance as Record<string, unknown>)
        : existing?.appearance_json ?? null;
  const incomingExpanded = readRect(p.expandedFrame, existing?.expanded_frame ?? defaultRect(420, 320));
  const incomingCollapsed = readRect(p.collapsedFrame, existing?.collapsed_frame ?? defaultRect(112, 112));
  const incomingMinimized = typeof p.isMinimized === 'boolean' ? p.isMinimized : existing?.is_minimized ?? false;
  const incomingMinCards = Array.isArray(p.minimizedCardIds)
    ? (p.minimizedCardIds as string[]).map((id) => normalizeUuid(String(id)))
    : existing?.minimized_card_ids ?? [];
  const incomingZIndex = typeof p.zIndex === 'number' ? p.zIndex : existing?.z_index ?? 0;
  const incomingExtraFields: Record<string, unknown> =
    p.extraFields && typeof p.extraFields === 'object'
      ? { ...(p.extraFields as Record<string, unknown>) }
      : { ...(existing?.extra_fields ?? {}) };

  if (!existing) {
    const parentWsRes = await tx.query<WorkspaceRow>(
      `/* query:workspaces.findByIdAndOwner */
       SELECT * FROM workspaces WHERE id = $1 AND owner_user_id = $2`,
      [workspaceId, ctx.userId]
    );
    if (!parentWsRes.rows[0]) {
      throw Errors.notFound('WORKSPACE_NOT_FOUND', `Workspace ${workspaceId} was not found for this account.`);
    }
    const payloadBytes = Buffer.byteLength(JSON.stringify(p), 'utf8');
    await assertStorageQuota(tx, ctx.userId, payloadBytes, batchCtx);
    const revivedWsSeq = parentWsRes.rows[0].deleted_at
      ? await reviveWorkspaceIfDeleted(tx, workspaceId, ctx.userId, now)
      : 0;
    const timestamps = {
      title: clientTsMs,
      zoneDescription: clientTsMs,
      tint: clientTsMs,
      appearance: clientTsMs,
      frame: clientTsMs,
      minimized: clientTsMs
    };
    const revs = { title: 1, zoneDescription: 1, tint: 1, appearance: 1, frame: 1, minimized: 1 };
    const packedMeta = packFieldMetadata(timestamps, revs);
    const createdAtIso = typeof p.createdAt === 'string' ? p.createdAt : now.toISOString();

    await tx.query(
      `/* query:zones.insert */
       INSERT INTO zones (
         id, workspace_id, owner_user_id, title, zone_description, tint, surface_style,
         background_color_hex, foreground_color_hex, dark_background_color_hex, dark_foreground_color_hex, color_preset_id,
         expanded_frame, collapsed_frame, is_minimized, minimized_card_ids, z_index, extra_fields,
         server_rev, field_timestamps, deleted_at, deleted_by_device_id, created_at, updated_at, appearance_json
       )
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, 1, $19, NULL, NULL, $20, $21, $22)`,
      [
        zoneId,
        workspaceId,
        ctx.userId,
        incomingTitle,
        incomingDescription,
        incomingTint,
        incomingSurfaceStyle,
        incomingBgHex,
        incomingFgHex,
        incomingDarkBgHex,
        incomingDarkFgHex,
        incomingColorPresetId,
        incomingExpanded,
        incomingCollapsed,
        incomingMinimized,
        JSON.stringify(incomingMinCards),
        incomingZIndex,
        incomingExtraFields,
        packedMeta,
        createdAtIso,
        now.toISOString(),
        incomingAppearanceJson
      ]
    );
    const seq = Math.max(revivedWsSeq, await logSyncChange(tx, ctx.userId, 'zone', zoneId, 1, now));
    return {
      result: { mutationId: mutation.mutationId, status: 'applied', serverRev: 1, conflictRevisionId: null },
      seq,
      storageDelta: payloadBytes
    };
  }

  const { timestamps: serverTs, revs: serverRevs } = extractFieldMetadata(existing.field_timestamps);
  const changed =
    mutation.changedFields.length > 0
      ? mutation.changedFields
      : ['title', 'zoneDescription', 'tint', 'appearance', 'frame', 'minimized'];

  const outcome = mergeEntityFields({
    serverRecord: {
      title: existing.title,
      zone_description: existing.zone_description ?? '',
      tint: existing.tint,
      surface_style: existing.surface_style || 'frosted_blur',
      background_color_hex: existing.background_color_hex ?? null,
      foreground_color_hex: existing.foreground_color_hex ?? null,
      dark_background_color_hex: existing.dark_background_color_hex ?? null,
      dark_foreground_color_hex: existing.dark_foreground_color_hex ?? null,
      color_preset_id: existing.color_preset_id ?? null,
      appearance_json: existing.appearance_json ?? null,
      expanded_frame: existing.expanded_frame,
      collapsed_frame: existing.collapsed_frame,
      is_minimized: existing.is_minimized,
      minimized_card_ids: existing.minimized_card_ids ?? [],
      z_index: existing.z_index
    },
    serverRev: Number(existing.server_rev),
    serverDeletedAtMs: existing.deleted_at ? new Date(existing.deleted_at).getTime() : null,
    serverFieldTimestamps: serverTs,
    serverFieldRevs: serverRevs,
    incomingBaseRev: mutation.baseRev,
    incomingTimestampMs: clientTsMs,
    incomingChangedFields: changed,
    incomingPatch: {
      title: incomingTitle,
      zone_description: incomingDescription,
      tint: incomingTint,
      surface_style: incomingSurfaceStyle,
      background_color_hex: incomingBgHex,
      foreground_color_hex: incomingFgHex,
      dark_background_color_hex: incomingDarkBgHex,
      dark_foreground_color_hex: incomingDarkFgHex,
      color_preset_id: incomingColorPresetId,
      appearance_json: incomingAppearanceJson,
      expanded_frame: incomingExpanded,
      collapsed_frame: incomingCollapsed,
      is_minimized: incomingMinimized,
      minimized_card_ids: incomingMinCards,
      z_index: incomingZIndex
    },
    fieldExtractors: {
      title: (z) => z.title,
      zoneDescription: (z) => z.zone_description,
      tint: (z) => z.tint,
      appearance: (z) => ({
        surfaceStyle: z.surface_style,
        bg: z.background_color_hex,
        fg: z.foreground_color_hex,
        darkBg: z.dark_background_color_hex,
        darkFg: z.dark_foreground_color_hex,
        presetId: z.color_preset_id,
        appearance: z.appearance_json
      }),
      frame: (z) => ({ expanded: z.expanded_frame, collapsed: z.collapsed_frame, zIndex: z.z_index }),
      minimized: (z) => ({ isMinimized: z.is_minimized, minimizedCardIds: z.minimized_card_ids })
    },
    fieldAppliers: {
      title: (t, s) => {
        if (s.title !== undefined) t.title = s.title;
      },
      zoneDescription: (t, s) => {
        if (s.zone_description !== undefined) t.zone_description = s.zone_description;
      },
      tint: (t, s) => {
        if (s.tint !== undefined) t.tint = s.tint;
      },
      appearance: (t, s) => {
        if (s.surface_style !== undefined) t.surface_style = s.surface_style;
        if (s.background_color_hex !== undefined) t.background_color_hex = s.background_color_hex;
        if (s.foreground_color_hex !== undefined) t.foreground_color_hex = s.foreground_color_hex;
        if (s.dark_background_color_hex !== undefined) t.dark_background_color_hex = s.dark_background_color_hex;
        if (s.dark_foreground_color_hex !== undefined) t.dark_foreground_color_hex = s.dark_foreground_color_hex;
        if (s.color_preset_id !== undefined) t.color_preset_id = s.color_preset_id;
        if (s.appearance_json !== undefined) t.appearance_json = s.appearance_json;
      },
      frame: (t, s) => {
        if (s.expanded_frame !== undefined) t.expanded_frame = s.expanded_frame;
        if (s.collapsed_frame !== undefined) t.collapsed_frame = s.collapsed_frame;
        if (s.z_index !== undefined) t.z_index = s.z_index;
      },
      minimized: (t, s) => {
        if (s.is_minimized !== undefined) t.is_minimized = s.is_minimized;
        if (s.minimized_card_ids !== undefined) t.minimized_card_ids = s.minimized_card_ids;
      }
    }
  });

  const packedMeta = packFieldMetadata(outcome.nextFieldTimestamps, outcome.nextFieldRevs);
  let revivedWorkspaceSeq = 0;
  if (outcome.revived) {
    revivedWorkspaceSeq = await reviveWorkspaceIfDeleted(tx, existing.workspace_id, ctx.userId, now);
  }
  await tx.query(
    `/* query:zones.update */
     UPDATE zones
     SET title = $3,
         zone_description = $4,
         tint = $5,
         surface_style = $6,
         background_color_hex = $7,
         foreground_color_hex = $8,
         dark_background_color_hex = $9,
         dark_foreground_color_hex = $10,
         color_preset_id = $11,
         expanded_frame = $12,
         collapsed_frame = $13,
         is_minimized = $14,
         minimized_card_ids = $15,
         z_index = $16,
         extra_fields = $17,
         server_rev = $18,
         field_timestamps = $19,
         deleted_at = NULL,
         deleted_by_device_id = NULL,
         updated_at = $20,
         appearance_json = $21
     WHERE id = $1 AND owner_user_id = $2`,
    [
      zoneId,
      ctx.userId,
      outcome.mergedRecord.title,
      outcome.mergedRecord.zone_description,
      outcome.mergedRecord.tint,
      outcome.mergedRecord.surface_style,
      outcome.mergedRecord.background_color_hex,
      outcome.mergedRecord.foreground_color_hex,
      outcome.mergedRecord.dark_background_color_hex,
      outcome.mergedRecord.dark_foreground_color_hex,
      outcome.mergedRecord.color_preset_id,
      outcome.mergedRecord.expanded_frame,
      outcome.mergedRecord.collapsed_frame,
      outcome.mergedRecord.is_minimized,
      JSON.stringify(outcome.mergedRecord.minimized_card_ids),
      outcome.mergedRecord.z_index,
      incomingExtraFields,
      outcome.nextServerRev,
      packedMeta,
      now.toISOString(),
      outcome.mergedRecord.appearance_json
    ]
  );

  const seq = Math.max(
    revivedWorkspaceSeq,
    await logSyncChange(tx, ctx.userId, 'zone', zoneId, outcome.nextServerRev, now)
  );
  return {
    result: {
      mutationId: mutation.mutationId,
      status: outcome.status === 'conflict_backup_saved' ? 'merged' : outcome.status,
      serverRev: outcome.nextServerRev,
      conflictRevisionId: null
    },
    seq,
    storageDelta: 0
  };
}

async function applyCustomThemeMutation(
  tx: QueryExecutor,
  ctx: AuthenticatedContext,
  mutation: SyncMutation,
  now: Date,
  batchCtx: PushBatchContext
): Promise<{ result: PushResultItem; seq: number; storageDelta: number }> {
  const themeId = mutation.entityId.trim();
  const clientTsMs = parseClientTimestampMs(mutation.clientTimestamp, now);
  const existingRes = await tx.query<CustomThemeRow>(
    `/* query:custom_themes.findByOwnerAndId */
     SELECT * FROM custom_themes WHERE owner_user_id = $1 AND id = $2`,
    [ctx.userId, themeId]
  );
  const existing = existingRes.rows[0];

  if (mutation.operation === 'delete') {
    if (!existing) {
      return {
        result: { mutationId: mutation.mutationId, status: 'applied', serverRev: 1, conflictRevisionId: null },
        seq: 0,
        storageDelta: 0
      };
    }
    const nextRev = Number(existing.server_rev) + 1;
    await tx.query(
      `/* query:custom_themes.softDelete */
       UPDATE custom_themes SET deleted_at = $3, server_rev = $4, updated_at = $3
       WHERE owner_user_id = $1 AND id = $2`,
      [ctx.userId, themeId, now.toISOString(), nextRev]
    );
    const seq = await logSyncChange(tx, ctx.userId, 'custom_theme', themeId, nextRev, now);
    return {
      result: { mutationId: mutation.mutationId, status: 'applied', serverRev: nextRev, conflictRevisionId: null },
      seq,
      storageDelta: 0
    };
  }

  const incomingName =
    typeof mutation.payload.name === 'string' && mutation.payload.name.trim()
      ? mutation.payload.name.trim()
      : existing?.name ?? 'Custom Theme';
  const payloadCopy: Record<string, unknown> = { ...mutation.payload };
  delete payloadCopy.name;

  if (!existing) {
    const themeBytes = Buffer.byteLength(JSON.stringify(mutation.payload), 'utf8');
    await assertStorageQuota(tx, ctx.userId, themeBytes, batchCtx);
    const timestamps: Record<string, number> = { name: clientTsMs };
    const revs: Record<string, number> = { name: 1 };
    for (const k of Object.keys(payloadCopy)) {
      timestamps[k] = clientTsMs;
      revs[k] = 1;
    }
    const packedMeta = packFieldMetadata(timestamps, revs);
    await tx.query(
      `/* query:custom_themes.insert */
       INSERT INTO custom_themes (owner_user_id, id, name, payload, server_rev, field_timestamps, deleted_at, created_at, updated_at)
       VALUES ($1, $2, $3, $4, 1, $5, NULL, $6, $6)`,
      [ctx.userId, themeId, incomingName, payloadCopy, packedMeta, now.toISOString()]
    );
    const seq = await logSyncChange(tx, ctx.userId, 'custom_theme', themeId, 1, now);
    return {
      result: { mutationId: mutation.mutationId, status: 'applied', serverRev: 1, conflictRevisionId: null },
      seq,
      storageDelta: themeBytes
    };
  }

  const { timestamps: serverTs, revs: serverRevs } = extractFieldMetadata(existing.field_timestamps);
  const resolved = resolveCustomThemeMerge({
    serverName: existing.name,
    serverPayload: existing.payload,
    serverRev: Number(existing.server_rev),
    serverDeletedAtMs: existing.deleted_at ? new Date(existing.deleted_at).getTime() : null,
    serverFieldTimestamps: serverTs,
    serverFieldRevs: serverRevs,
    incomingBaseRev: mutation.baseRev,
    incomingTimestampMs: clientTsMs,
    incomingChangedFields: mutation.changedFields,
    incomingName,
    incomingPayload: payloadCopy,
    actorDeviceName: ctx.deviceName
  });

  const packedMeta = packFieldMetadata(resolved.nextFieldTimestamps, resolved.nextFieldRevs);
  await tx.query(
    `/* query:custom_themes.update */
     UPDATE custom_themes
     SET name = $3, payload = $4, server_rev = $5, field_timestamps = $6, deleted_at = NULL, updated_at = $7
     WHERE owner_user_id = $1 AND id = $2`,
    [
      ctx.userId,
      themeId,
      resolved.winningName,
      resolved.winningPayload,
      resolved.nextServerRev,
      packedMeta,
      now.toISOString()
    ]
  );

  let latestSeq = await logSyncChange(
    tx,
    ctx.userId,
    'custom_theme',
    themeId,
    resolved.nextServerRev,
    now
  );

  let duplicateId: string | null = null;
  let storageDelta = 0;
  if (resolved.conflictDuplicate) {
    const dupBytes = Buffer.byteLength(JSON.stringify(resolved.conflictDuplicate.payload), 'utf8');
    await assertStorageQuota(tx, ctx.userId, dupBytes, batchCtx);
    duplicateId = `custom-${crypto.randomUUID().toUpperCase()}`;
    await tx.query(
      `/* query:custom_themes.insert */
       INSERT INTO custom_themes (owner_user_id, id, name, payload, server_rev, field_timestamps, deleted_at, created_at, updated_at)
       VALUES ($1, $2, $3, $4, 1, $5, NULL, $6, $6)`,
      [
        ctx.userId,
        duplicateId,
        resolved.conflictDuplicate.name,
        resolved.conflictDuplicate.payload,
        packFieldMetadata({ name: clientTsMs }, { name: 1 }),
        now.toISOString()
      ]
    );
    const dupSeq = await logSyncChange(tx, ctx.userId, 'custom_theme', duplicateId, 1, now);
    latestSeq = Math.max(latestSeq, dupSeq);
    storageDelta += dupBytes;
  }

  return {
    result: {
      mutationId: mutation.mutationId,
      status: resolved.status,
      serverRev: resolved.nextServerRev,
      conflictRevisionId: duplicateId
    },
    seq: latestSeq,
    storageDelta
  };
}

async function applyPreferencesMutation(
  tx: QueryExecutor,
  ctx: AuthenticatedContext,
  mutation: SyncMutation,
  now: Date
): Promise<{ result: PushResultItem; seq: number; storageDelta: number }> {
  const clientTsMs = parseClientTimestampMs(mutation.clientTimestamp, now);
  const existingRes = await tx.query<UserPreferencesRow>(
    `/* query:user_preferences.findByUserId */
     SELECT * FROM user_preferences WHERE user_id = $1`,
    [ctx.userId]
  );
  const existing = existingRes.rows[0];
  const nextRev = existing ? Number(existing.server_rev) + 1 : 1;

  const ergonomics =
    mutation.payload.ergonomics && typeof mutation.payload.ergonomics === 'object'
      ? (mutation.payload.ergonomics as Record<string, unknown>)
      : existing?.ergonomics ?? {};
  const activeAppearance =
    mutation.payload.activeAppearance && typeof mutation.payload.activeAppearance === 'object'
      ? (mutation.payload.activeAppearance as Record<string, unknown>)
      : existing?.active_appearance ?? {};
  // Shallow-merge per-OS shortcut maps so macOS pushing `{ macos: ... }` never wipes `{ windows: ... }`.
  const shortcutsByOs =
    mutation.payload.shortcutsByOS && typeof mutation.payload.shortcutsByOS === 'object'
      ? {
          ...(existing?.shortcuts_by_os ?? {}),
          ...(mutation.payload.shortcutsByOS as Record<string, unknown>)
        }
      : existing?.shortcuts_by_os ?? {};

  const { timestamps, revs } = extractFieldMetadata(existing?.field_timestamps);
  for (const field of mutation.changedFields.length > 0 ? mutation.changedFields : ['ergonomics']) {
    timestamps[field] = clientTsMs;
    revs[field] = nextRev;
  }
  const packedMeta = packFieldMetadata(timestamps, revs);

  await tx.query(
    `/* query:user_preferences.upsert */
     INSERT INTO user_preferences (user_id, ergonomics, active_appearance, shortcuts_by_os, server_rev, field_timestamps, updated_at)
     VALUES ($1, $2, $3, $4, $5, $6, $7)
     ON CONFLICT (user_id) DO UPDATE SET
       ergonomics = EXCLUDED.ergonomics,
       active_appearance = EXCLUDED.active_appearance,
       shortcuts_by_os = EXCLUDED.shortcuts_by_os,
       server_rev = EXCLUDED.server_rev,
       field_timestamps = EXCLUDED.field_timestamps,
       updated_at = EXCLUDED.updated_at`,
    [ctx.userId, ergonomics, activeAppearance, shortcutsByOs, nextRev, packedMeta, now.toISOString()]
  );

  const seq = await logSyncChange(tx, ctx.userId, 'preferences', ctx.userId, nextRev, now);
  return {
    result: { mutationId: mutation.mutationId, status: 'applied', serverRev: nextRev, conflictRevisionId: null },
    seq,
    storageDelta: 0
  };
}

async function applyRevisionMutation(
  tx: QueryExecutor,
  ctx: AuthenticatedContext,
  mutation: SyncMutation,
  now: Date,
  batchCtx: PushBatchContext
): Promise<{ result: PushResultItem; seq: number; storageDelta: number }> {
  const revisionId = requireValidUuid(mutation.entityId, 'revisionId');
  const p = mutation.payload;
  const cardId = typeof p.cardId === 'string' && p.cardId.trim() ? requireValidUuid(p.cardId, 'cardId') : '';
  const workspaceIdRaw =
    typeof p.profileId === 'string' && p.profileId.trim()
      ? p.profileId
      : typeof p.workspaceId === 'string' && p.workspaceId.trim()
        ? p.workspaceId
        : '';
  const workspaceId = workspaceIdRaw ? requireValidUuid(workspaceIdRaw, 'workspaceId') : '';

  if (mutation.operation === 'pin') {
    const isPinned = p.isPinned !== false;
    const label = typeof p.label === 'string' ? p.label : null;
    const revRes = await tx.query<CardRevisionRow>(
      `/* query:card_revisions.findByIdAndOwner */
       SELECT * FROM card_revisions WHERE id = $1 AND owner_user_id = $2`,
      [revisionId, ctx.userId]
    );
    const rev = revRes.rows[0];
    if (rev) {
      if (isPinned && !rev.is_pinned) {
        const pinnedCount = await tx.query<{ count: number | string }>(
          `/* query:card_revisions.countPinnedByCard */
           SELECT COUNT(*)::int AS count FROM card_revisions
           WHERE owner_user_id = $1 AND card_id = $2 AND is_pinned = TRUE`,
          [ctx.userId, rev.card_id]
        );
        if (Number(pinnedCount.rows[0]?.count ?? 0) >= SYNC_QUOTAS.MAX_PINNED_REVISIONS_PER_CARD) {
          throw Errors.quotaExceeded(
            `Maximum pinned Named Versions reached (${SYNC_QUOTAS.MAX_PINNED_REVISIONS_PER_CARD} per card).`
          );
        }
      }
      const nextLabel = p.label === null ? null : label !== null ? label : rev.label;
      await tx.query(
        `/* query:card_revisions.updateMeta */
         UPDATE card_revisions SET is_pinned = $3, label = $4
         WHERE id = $1 AND owner_user_id = $2
         RETURNING *`,
        [revisionId, ctx.userId, isPinned, nextLabel]
      );
      const seq = await logSyncChange(tx, ctx.userId, 'revision', revisionId, 1, now);
      return {
        result: { mutationId: mutation.mutationId, status: 'applied', serverRev: 1, conflictRevisionId: null },
        seq,
        storageDelta: 0
      };
    }
    // If a client sends operation='pin' for a newly created named version with a full snapshot,
    // fall through to insert it cleanly instead of failing with 404.
    if (!cardId || !workspaceId || !p.snapshot || typeof p.snapshot !== 'object') {
      throw Errors.notFound('REVISION_NOT_FOUND', `Revision ${revisionId} not found.`);
    }
  }

  if (!cardId || !workspaceId) {
    throw Errors.badRequest('INVALID_REVISION', 'Revision payload requires cardId and profileId.');
  }

  const revWsRes = await tx.query<WorkspaceRow>(
    `/* query:workspaces.findByIdAndOwner */
     SELECT * FROM workspaces WHERE id = $1 AND owner_user_id = $2`,
    [workspaceId, ctx.userId]
  );
  if (!revWsRes.rows[0]) {
    throw Errors.notFound(
      'WORKSPACE_NOT_FOUND',
      `Workspace ${workspaceId} was not found for this account.`
    );
  }

  const revisionKind = (typeof p.revisionKind === 'string' ? p.revisionKind : 'auto') as RevisionKind;
  const isPinned =
    mutation.operation === 'pin'
      ? p.isPinned !== false
      : Boolean(p.isPinned) || revisionKind === 'named';
  const snapshot =
    p.snapshot && typeof p.snapshot === 'object' ? (p.snapshot as Record<string, unknown>) : {};
  const contentHash =
    typeof p.contentHash === 'string' && p.contentHash.length === 64
      ? p.contentHash
      : computeSnapshotHash(snapshot);
  const byteSize = Buffer.byteLength(JSON.stringify(snapshot), 'utf8');
  const createdAtMs =
    typeof p.createdAtMs === 'number' && Number.isFinite(p.createdAtMs)
      ? p.createdAtMs
      : parseClientTimestampMs(
          typeof p.createdAt === 'string' ? p.createdAt : mutation.clientTimestamp,
          now
        );

  if (isPinned) {
    const pinnedCount = await tx.query<{ count: number | string }>(
      `/* query:card_revisions.countPinnedByCard */
       SELECT COUNT(*)::int AS count FROM card_revisions
       WHERE owner_user_id = $1 AND card_id = $2 AND is_pinned = TRUE`,
      [ctx.userId, cardId]
    );
    if (Number(pinnedCount.rows[0]?.count ?? 0) >= SYNC_QUOTAS.MAX_PINNED_REVISIONS_PER_CARD) {
      throw Errors.quotaExceeded(
        `Maximum pinned Named Versions reached (${SYNC_QUOTAS.MAX_PINNED_REVISIONS_PER_CARD} per card).`
      );
    }
  }

  const latestRes = await tx.query<CardRevisionRow>(
    `/* query:card_revisions.findLatestByCard */
     SELECT * FROM card_revisions WHERE owner_user_id = $1 AND card_id = $2 ORDER BY created_at DESC LIMIT 1`,
    [ctx.userId, cardId]
  );
  const latest = latestRes.rows[0];
  const action = evaluateRevisionCoalescing({
    lastKind: latest ? latest.revision_kind : null,
    lastDeviceId: latest?.actor_device_id ?? null,
    lastCreatedAtMs: latest ? new Date(latest.created_at).getTime() : null,
    lastContentHash: latest ? latest.content_hash.trim() : null,
    newDeviceId: ctx.deviceId ?? 'WEB',
    newTimestampMs: createdAtMs,
    newContentHash: contentHash,
    requestedKind: revisionKind
  });

  if (action === 'skip_noop') {
    return {
      result: { mutationId: mutation.mutationId, status: 'applied', serverRev: 1, conflictRevisionId: null },
      seq: 0,
      storageDelta: 0
    };
  }

  const effectiveDeltaBytes = action === 'update_in_place' && latest ? Math.max(0, byteSize - latest.byte_size) : byteSize;
  await assertStorageQuota(tx, ctx.userId, effectiveDeltaBytes, batchCtx);

  if (action === 'update_in_place' && latest) {
    const delta = byteSize - latest.byte_size;
    await tx.query(
      `/* query:card_revisions.updateInPlace */
       UPDATE card_revisions
       SET summary = $3, content_hash = $4, snapshot = $5, byte_size = $6, created_at = $7
       WHERE id = $1 AND owner_user_id = $2`,
      [
        latest.id,
        ctx.userId,
        typeof p.summary === 'string' ? p.summary : 'Edited card',
        contentHash,
        snapshot,
        byteSize,
        new Date(createdAtMs).toISOString()
      ]
    );
    return {
      result: { mutationId: mutation.mutationId, status: 'applied', serverRev: 1, conflictRevisionId: null },
      seq: 0,
      storageDelta: delta
    };
  }

  const insertedRev = await tx.query<CardRevisionRow>(
    `/* query:card_revisions.insert */
     INSERT INTO card_revisions (
       id, card_id, workspace_id, owner_user_id, actor_user_id, actor_device_id, actor_device_name,
       revision_kind, label, is_pinned, summary, content_hash, snapshot, byte_size, created_at
     )
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)
     ON CONFLICT (id) DO NOTHING
     RETURNING *`,
    [
      revisionId,
      cardId,
      workspaceId,
      ctx.userId,
      ctx.userId,
      ctx.deviceId,
      typeof p.actorDeviceName === 'string' ? p.actorDeviceName : ctx.deviceName,
      revisionKind,
      typeof p.label === 'string' ? p.label : null,
      isPinned,
      typeof p.summary === 'string' ? p.summary : 'Edited card',
      contentHash,
      snapshot,
      byteSize,
      new Date(createdAtMs).toISOString()
    ]
  );

  const wasInserted = insertedRev.rows.length > 0;
  let seq = 0;
  if (wasInserted && (isPinned || revisionKind === 'conflict_backup')) {
    seq = await logSyncChange(tx, ctx.userId, 'revision', revisionId, 1, now);
  }

  return {
    result: { mutationId: mutation.mutationId, status: 'applied', serverRev: 1, conflictRevisionId: null },
    seq,
    storageDelta: wasInserted ? byteSize : 0
  };
}

/**
 * `POST /v1/sync/push` — Transactional, idempotent batch push (max 100 mutations/request)
 * enforcing FK ordering, quotas (`2 GB`, `25,000` cards, `200` pinned versions/card),
 * deterministic field-level conflict resolution, and monotonic `sync_changes` logging.
 */
export async function handleSyncPush(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  body: Record<string, unknown>;
  now?: Date;
}): Promise<PushResponse> {
  const now = params.now ?? new Date();
  await assertActiveSyncEntitlement(params.db, params.ctx.userId, now);

  const rawMutations = params.body.mutations;
  if (!Array.isArray(rawMutations)) {
    throw Errors.badRequest('INVALID_PUSH', 'mutations array is required.');
  }
  if (rawMutations.length > SYNC_QUOTAS.MAX_MUTATIONS_PER_PUSH) {
    throw Errors.badRequest(
      'BATCH_TOO_LARGE',
      `A single push may contain at most ${SYNC_QUOTAS.MAX_MUTATIONS_PER_PUSH} mutations.`
    );
  }

  const mutations = rawMutations as SyncMutation[];
  const sorted = sortMutationsForFkSafety(mutations);

  return params.db.withTransaction(async (tx) => {
    await acquireUserSyncLock(tx, params.ctx.userId);
    const resultByMutationId = new Map<string, PushResultItem>();
    let latestCursor = 0;
    const batchCtx: PushBatchContext = {
      baseStorageBytes: null,
      runningStorageDelta: 0,
      liveCardCount: null
    };

    // Validate mutation envelopes & UUIDs up front and batch-check idempotency in one query instead of N queries.
    const normalizedMutationIds: string[] = [];
    for (const mutation of sorted) {
      if (!mutation?.mutationId || !mutation.entityType || !mutation.entityId) {
        throw Errors.badRequest('INVALID_MUTATION', 'Each mutation requires mutationId, entityType, and entityId.');
      }
      normalizedMutationIds.push(requireValidUuid(mutation.mutationId, 'mutationId'));
      if (mutation.entityType !== 'custom_theme' && mutation.entityType !== 'preferences') {
        requireValidUuid(mutation.entityId, `${mutation.entityType}.entityId`);
      }
    }

    const existingAppliedMap = new Map<string, PushResultItem>();
    if (normalizedMutationIds.length > 0) {
      const idempRes = await tx.query<{ mutation_id: string; response_json: PushResultItem }>(
        `/* query:applied_mutations.findByIds */
         SELECT mutation_id, response_json
         FROM applied_mutations
         WHERE owner_user_id = $1 AND mutation_id = ANY($2::uuid[])`,
        [params.ctx.userId, Array.from(new Set(normalizedMutationIds))]
      );
      for (const row of idempRes.rows) {
        existingAppliedMap.set(normalizeUuid(row.mutation_id), row.response_json);
      }
    }

    for (const mutation of sorted) {
      const normMutId = normalizeUuid(mutation.mutationId);
      const cachedResult = existingAppliedMap.get(normMutId);
      if (cachedResult) {
        resultByMutationId.set(mutation.mutationId, cachedResult);
        continue;
      }

      let outcome: { result: PushResultItem; seq: number; storageDelta: number };
      switch (mutation.entityType) {
        case 'workspace':
          outcome = await applyWorkspaceMutation(tx, params.ctx, mutation, now, batchCtx);
          break;
        case 'zone':
          outcome = await applyZoneMutation(tx, params.ctx, mutation, now, batchCtx);
          break;
        case 'card':
          outcome = await applyCardMutation(tx, params.ctx, mutation, now, batchCtx);
          break;
        case 'custom_theme':
          outcome = await applyCustomThemeMutation(tx, params.ctx, mutation, now, batchCtx);
          break;
        case 'preferences':
          outcome = await applyPreferencesMutation(tx, params.ctx, mutation, now);
          break;
        case 'revision':
          outcome = await applyRevisionMutation(tx, params.ctx, mutation, now, batchCtx);
          break;
        case 'trash': {
          // Trash entity mutations map to permanent purge when operation === 'delete',
          // sharing `purgeTrashedEntityById` with `DELETE /v1/trash/:id` so card, cascade-card,
          // and revision bytes are reclaimed identically across both paths.
          const targetId = normalizeUuid(mutation.entityId);
          let freedBytes = 0;
          if (mutation.operation === 'delete') {
            const purged = await purgeTrashedEntityById(tx, params.ctx.userId, targetId);
            freedBytes = purged.freedBytes;
          }
          const seq = await logSyncChange(tx, params.ctx.userId, 'trash', targetId, 1, now);
          outcome = {
            result: { mutationId: mutation.mutationId, status: 'applied', serverRev: 1, conflictRevisionId: null },
            seq,
            storageDelta: -freedBytes
          };
          break;
        }
        default:
          throw Errors.badRequest('UNSUPPORTED_ENTITY_TYPE', `Unsupported entityType: ${String(mutation.entityType)}`);
      }

      latestCursor = Math.max(latestCursor, outcome.seq);
      batchCtx.runningStorageDelta += outcome.storageDelta;
      resultByMutationId.set(mutation.mutationId, outcome.result);
      existingAppliedMap.set(normMutId, outcome.result);

      await tx.query(
        `/* query:applied_mutations.insert */
         INSERT INTO applied_mutations (mutation_id, owner_user_id, response_json, applied_at)
         VALUES ($1, $2, $3, $4)
         ON CONFLICT (mutation_id) DO NOTHING`,
        [normMutId, params.ctx.userId, outcome.result, now.toISOString()]
      );
    }

    if (batchCtx.runningStorageDelta !== 0) {
      await addStorageBytes(tx, params.ctx.userId, batchCtx.runningStorageDelta, now);
    }

    if (params.ctx.deviceId) {
      await tx.query(
        `/* query:devices.touchLastSynced */
         UPDATE devices SET last_synced_at = $3 WHERE id = $1 AND user_id = $2 AND revoked_at IS NULL`,
        [params.ctx.deviceId, params.ctx.userId, now.toISOString()]
      );
    }

    if (latestCursor === 0) {
      const curRes = await tx.query<{ max_seq: number | string | null }>(
        `/* query:sync_changes.latestCursor */
         SELECT COALESCE(MAX(seq), 0) AS max_seq FROM sync_changes WHERE owner_user_id = $1`,
        [params.ctx.userId]
      );
      latestCursor = Number(curRes.rows[0]?.max_seq ?? 0);
    }

    // Preserve the caller's original mutation ordering in the response array.
    const results = mutations.map((m) => resultByMutationId.get(m.mutationId)!);
    return { results, latestCursor };
  });
}

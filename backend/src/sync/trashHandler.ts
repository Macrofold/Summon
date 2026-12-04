import * as crypto from 'node:crypto';
import { assertActiveSyncEntitlement } from '../billing/entitlements';
import { acquireUserSyncLock, type DbPool, type QueryExecutor } from '../db/pool';
import { Errors } from '../http/errors';
import { serializeActivityWire, serializeCardWire, serializeWorkspaceWire } from './serializers';
import {
  SYNC_QUOTAS,
  isValidUuid,
  normalizeUuid,
  toIsoWholeSecond,
  type AuthenticatedContext,
  type CardRow,
  type WorkspaceActivityRow,
  type WorkspaceRow,
  type ZoneRow
} from '../types';

const DAY_MS = 24 * 60 * 60 * 1000;

async function logTrashChange(
  tx: QueryExecutor,
  ownerUserId: string,
  entityId: string,
  serverRev: number,
  now: Date
): Promise<void> {
  await tx.query(
    `/* query:sync_changes.insert */
     INSERT INTO sync_changes (owner_user_id, entity_type, entity_id, server_rev, created_at)
     VALUES ($1, $2, $3, $4, $5)
     RETURNING seq`,
    [ownerUserId, 'trash', entityId, serverRev, now.toISOString()]
  );
}

/**
 * Shared helper: revives a soft-deleted workspace (edit-wins-over-delete / card restore) and emits
 * its `'workspace'` and `'trash'` `sync_changes` entries so other signed-in devices restore the workspace
 * and drop any stale Trash entry for it.
 */
export async function reviveWorkspaceIfDeleted(
  tx: QueryExecutor,
  workspaceId: string,
  ownerUserId: string,
  now: Date
): Promise<number> {
  const revived = await tx.query<{ server_rev: number | string }>(
    `/* query:workspaces.revive */
     UPDATE workspaces
     SET deleted_at = NULL, deleted_by_device_id = NULL, server_rev = server_rev + 1, updated_at = $3
     WHERE id = $1 AND owner_user_id = $2 AND deleted_at IS NOT NULL
     RETURNING server_rev`,
    [workspaceId, ownerUserId, now.toISOString()]
  );
  if (!revived.rows[0]) return 0;
  const revivedRev = Number(revived.rows[0].server_rev);
  const seqRes = await tx.query<{ seq: number | string }>(
    `/* query:sync_changes.insert */
     INSERT INTO sync_changes (owner_user_id, entity_type, entity_id, server_rev, created_at)
     VALUES ($1, $2, $3, $4, $5)
     RETURNING seq`,
    [ownerUserId, 'workspace', workspaceId, revivedRev, now.toISOString()]
  );
  await logTrashChange(tx, ownerUserId, workspaceId, revivedRev, now);
  return Number(seqRes.rows[0]?.seq ?? 0);
}

/**
 * Shared helper: permanently purges one soft-deleted card or workspace (plus its cascade cards
 * and `card_revisions`), returning `{ found, freedBytes }` for accurate storage quota reclamation.
 */
export async function purgeTrashedEntityById(
  tx: QueryExecutor,
  ownerUserId: string,
  targetId: string
): Promise<{ found: boolean; freedBytes: number }> {
  let freedBytes = 0;

  const deletedCard = await tx.query<CardRow>(
    `/* query:cards.hardDeleteById */
     DELETE FROM cards WHERE id = $1 AND owner_user_id = $2 AND deleted_at IS NOT NULL RETURNING *`,
    [targetId, ownerUserId]
  );

  if (deletedCard.rows[0]) {
    freedBytes += Buffer.byteLength(JSON.stringify(deletedCard.rows[0]), 'utf8');
    const revFreed = await tx.query<{ total_bytes: number | string }>(
      `/* query:card_revisions.deleteByCardId */
       WITH deleted AS (
         DELETE FROM card_revisions WHERE owner_user_id = $1 AND card_id = $2 RETURNING byte_size
       )
       SELECT COALESCE(SUM(byte_size), 0)::bigint AS total_bytes FROM deleted`,
      [ownerUserId, targetId]
    );
    freedBytes += Number(revFreed.rows[0]?.total_bytes ?? 0);
    return { found: true, freedBytes };
  }

  // Check for a soft-deleted workspace; delete its cards first so their bytes are reclaimed before cascade.
  const wsRes = await tx.query<WorkspaceRow>(
    `/* query:workspaces.findByIdAndOwner */
     SELECT * FROM workspaces WHERE id = $1 AND owner_user_id = $2`,
    [targetId, ownerUserId]
  );
  if (!wsRes.rows[0] || !wsRes.rows[0].deleted_at) {
    return { found: false, freedBytes: 0 };
  }

  const deletedCards = await tx.query<CardRow>(
    `/* query:cards.hardDeleteByWorkspaceId */
     DELETE FROM cards WHERE workspace_id = $1 AND owner_user_id = $2 RETURNING *`,
    [targetId, ownerUserId]
  );
  for (const c of deletedCards.rows) {
    freedBytes += Buffer.byteLength(JSON.stringify(c), 'utf8');
  }

  const deletedZones = await tx.query<ZoneRow>(
    `/* query:zones.hardDeleteByWorkspaceId */
     DELETE FROM zones WHERE workspace_id = $1 AND owner_user_id = $2 RETURNING *`,
    [targetId, ownerUserId]
  );
  for (const z of deletedZones.rows) {
    freedBytes += Buffer.byteLength(JSON.stringify(z), 'utf8');
  }

  const deletedWs = await tx.query<WorkspaceRow>(
    `/* query:workspaces.hardDeleteById */
     DELETE FROM workspaces WHERE id = $1 AND owner_user_id = $2 AND deleted_at IS NOT NULL RETURNING *`,
    [targetId, ownerUserId]
  );
  if (deletedWs.rows[0]) {
    freedBytes += Buffer.byteLength(JSON.stringify(deletedWs.rows[0]), 'utf8');
  }

  const revFreed = await tx.query<{ total_bytes: number | string }>(
    `/* query:card_revisions.deleteByWorkspaceId */
     WITH deleted AS (
       DELETE FROM card_revisions WHERE owner_user_id = $1 AND workspace_id = $2 RETURNING byte_size
     )
     SELECT COALESCE(SUM(byte_size), 0)::bigint AS total_bytes FROM deleted`,
    [ownerUserId, targetId]
  );
  freedBytes += Number(revFreed.rows[0]?.total_bytes ?? 0);
  return { found: true, freedBytes };
}

function computeTrashDates(deletedAt: Date | string, now: Date): {
  deletedAt: string;
  expiresAt: string;
  daysRemaining: number;
} {
  const deletedDate = deletedAt instanceof Date ? deletedAt : new Date(deletedAt);
  const expiresDate = new Date(deletedDate.getTime() + SYNC_QUOTAS.TRASH_RETENTION_DAYS * DAY_MS);
  const daysRemaining = Math.max(0, Math.ceil((expiresDate.getTime() - now.getTime()) / DAY_MS));
  return {
    deletedAt: toIsoWholeSecond(deletedDate),
    expiresAt: toIsoWholeSecond(expiresDate),
    daysRemaining
  };
}

/**
 * `GET /v1/trash` — Lists all deleted cards and workspaces inside the 30-day Trash retention window.
 */
export async function handleListTrash(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  workspaceId?: string;
  now?: Date;
}): Promise<{ cards: Record<string, unknown>[]; workspaces: Record<string, unknown>[] }> {
  const now = params.now ?? new Date();
  await assertActiveSyncEntitlement(params.db, params.ctx.userId, now);

  const cardsRes = await params.db.query<CardRow>(
    `/* query:cards.listDeletedByOwner */
     SELECT * FROM cards
     WHERE owner_user_id = $1 AND deleted_at IS NOT NULL
     ORDER BY deleted_at DESC`,
    [params.ctx.userId]
  );

  const workspacesRes = await params.db.query<WorkspaceRow>(
    `/* query:workspaces.listDeletedByOwner */
     SELECT * FROM workspaces
     WHERE owner_user_id = $1 AND deleted_at IS NOT NULL
     ORDER BY deleted_at DESC`,
    [params.ctx.userId]
  );

  if (params.workspaceId && !isValidUuid(params.workspaceId)) {
    throw Errors.badRequest('INVALID_UUID', 'workspaceId must be a valid UUID.');
  }
  const filterWsId = params.workspaceId ? normalizeUuid(params.workspaceId) : null;
  const cards = cardsRes.rows
    .filter((c) => !filterWsId || c.workspace_id.toUpperCase() === filterWsId)
    .map((c) => ({
      ...serializeCardWire(c),
      ...computeTrashDates(c.deleted_at!, now)
    }));

  const workspaces = workspacesRes.rows.map((w) => ({
    ...serializeWorkspaceWire(w),
    ...computeTrashDates(w.deleted_at!, now)
  }));

  return { cards, workspaces };
}

/**
 * `POST /v1/trash/:id/restore` — Restores a deleted card or workspace with its original UUID
 * so incoming `@` references heal automatically. Disambiguates colliding workspace names.
 */
export async function handleRestoreTrashItem(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  itemId: string;
  targetWorkspaceId?: string;
  now?: Date;
}): Promise<{ restoredType: 'card' | 'workspace'; id: string; restoredCardCount: number }> {
  const now = params.now ?? new Date();
  await assertActiveSyncEntitlement(params.db, params.ctx.userId, now);

  if (!isValidUuid(params.itemId)) {
    throw Errors.badRequest('INVALID_UUID', 'itemId must be a valid UUID.');
  }
  if (params.targetWorkspaceId && !isValidUuid(params.targetWorkspaceId)) {
    throw Errors.badRequest('INVALID_UUID', 'targetWorkspaceId must be a valid UUID.');
  }
  const targetId = normalizeUuid(params.itemId);

  return params.db.withTransaction(async (tx) => {
    await acquireUserSyncLock(tx, params.ctx.userId);
    const cardRes = await tx.query<CardRow>(
      `/* query:cards.findByIdAndOwner */
       SELECT * FROM cards WHERE id = $1 AND owner_user_id = $2`,
      [targetId, params.ctx.userId]
    );
    const card = cardRes.rows[0];
    if (card && card.deleted_at) {
      const destWorkspaceId = params.targetWorkspaceId
        ? normalizeUuid(params.targetWorkspaceId)
        : card.workspace_id;

      // Enforce tenant isolation: target workspace must exist and belong to this user.
      const destWsRes = await tx.query<WorkspaceRow>(
        `/* query:workspaces.findByIdAndOwner */
         SELECT * FROM workspaces WHERE id = $1 AND owner_user_id = $2`,
        [destWorkspaceId, params.ctx.userId]
      );
      if (!destWsRes.rows[0]) {
        throw Errors.notFound(
          'WORKSPACE_NOT_FOUND',
          `Destination workspace ${destWorkspaceId} was not found for this account.`
        );
      }

      // Ensure parent workspace is alive and broadcast via `sync_changes` if restoring into a deleted workspace.
      await reviveWorkspaceIfDeleted(tx, destWorkspaceId, params.ctx.userId, now);

      const nextRev = Number(card.server_rev) + 1;
      await tx.query(
        `/* query:cards.restoreFromTrash */
         UPDATE cards
         SET workspace_id = $3, deleted_at = NULL, deleted_by_device_id = NULL,
             server_rev = $4, updated_at = $5
         WHERE id = $1 AND owner_user_id = $2`,
        [targetId, params.ctx.userId, destWorkspaceId, nextRev, now.toISOString()]
      );

      await tx.query(
        `/* query:sync_changes.insert */
         INSERT INTO sync_changes (owner_user_id, entity_type, entity_id, server_rev, created_at)
         VALUES ($1, $2, $3, $4, $5)
         RETURNING seq`,
        [params.ctx.userId, 'card', targetId, nextRev, now.toISOString()]
      );
      await logTrashChange(tx, params.ctx.userId, targetId, nextRev, now);

      await tx.query(
        `/* query:workspace_activity.insert */
         INSERT INTO workspace_activity (
           id, workspace_id, owner_user_id, actor_device_name, event_type, target_card_id, target_title, created_at
         )
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
        [
          crypto.randomUUID().toUpperCase(),
          destWorkspaceId,
          params.ctx.userId,
          params.ctx.deviceName,
          'card_restored',
          targetId,
          card.title,
          now.toISOString()
        ]
      );

      return { restoredType: 'card', id: targetId, restoredCardCount: 1 };
    }

    const wsRes = await tx.query<WorkspaceRow>(
      `/* query:workspaces.findByIdAndOwner */
       SELECT * FROM workspaces WHERE id = $1 AND owner_user_id = $2`,
      [targetId, params.ctx.userId]
    );
    const ws = wsRes.rows[0];
    if (!ws || !ws.deleted_at) {
      throw Errors.notFound('TRASH_ITEM_NOT_FOUND', 'Item was not found in Trash.');
    }

    const liveWorkspaces = await tx.query<WorkspaceRow>(
      `/* query:workspaces.listLiveByOwner */
       SELECT * FROM workspaces WHERE owner_user_id = $1 AND deleted_at IS NULL`,
      [params.ctx.userId]
    );
    const collides = liveWorkspaces.rows.some(
      (w) => w.name.toLowerCase() === ws.name.toLowerCase()
    );
    const restoredName = collides ? `${ws.name} (Restored)` : ws.name;
    const nextWsRev = Number(ws.server_rev) + 1;

    await tx.query(
      `/* query:workspaces.restoreFromTrash */
       UPDATE workspaces
       SET name = $3, deleted_at = NULL, deleted_by_device_id = NULL, server_rev = $4, updated_at = $5
       WHERE id = $1 AND owner_user_id = $2`,
      [targetId, params.ctx.userId, restoredName, nextWsRev, now.toISOString()]
    );

    // Only restore cards and zones that were cascade-deleted alongside this workspace
    // (within 5 seconds of the workspace's deletion timestamp) so individually trashed items stay in Trash.
    const cascadeCutoffIso = new Date(new Date(ws.deleted_at).getTime() - 5_000).toISOString();
    const restoredCards = await tx.query<CardRow>(
      `/* query:cards.restoreByWorkspace */
       UPDATE cards
       SET deleted_at = NULL, deleted_by_device_id = NULL, server_rev = server_rev + 1, updated_at = $3
       WHERE workspace_id = $1 AND owner_user_id = $2 AND deleted_at IS NOT NULL AND deleted_at >= $4
       RETURNING *`,
      [targetId, params.ctx.userId, now.toISOString(), cascadeCutoffIso]
    );

    const restoredZones = await tx.query<ZoneRow>(
      `/* query:zones.restoreByWorkspace */
       UPDATE zones
       SET deleted_at = NULL, deleted_by_device_id = NULL, server_rev = server_rev + 1, updated_at = $3
       WHERE workspace_id = $1 AND owner_user_id = $2 AND deleted_at IS NOT NULL AND deleted_at >= $4
       RETURNING *`,
      [targetId, params.ctx.userId, now.toISOString(), cascadeCutoffIso]
    );

    await tx.query(
      `/* query:sync_changes.insert */
       INSERT INTO sync_changes (owner_user_id, entity_type, entity_id, server_rev, created_at)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING seq`,
      [params.ctx.userId, 'workspace', targetId, nextWsRev, now.toISOString()]
    );
    await logTrashChange(tx, params.ctx.userId, targetId, nextWsRev, now);

    for (const z of restoredZones.rows) {
      await tx.query(
        `/* query:sync_changes.insert */
         INSERT INTO sync_changes (owner_user_id, entity_type, entity_id, server_rev, created_at)
         VALUES ($1, $2, $3, $4, $5)
         RETURNING seq`,
        [params.ctx.userId, 'zone', z.id, Number(z.server_rev), now.toISOString()]
      );
    }

    for (const c of restoredCards.rows) {
      await tx.query(
        `/* query:sync_changes.insert */
         INSERT INTO sync_changes (owner_user_id, entity_type, entity_id, server_rev, created_at)
         VALUES ($1, $2, $3, $4, $5)
         RETURNING seq`,
        [params.ctx.userId, 'card', c.id, Number(c.server_rev), now.toISOString()]
      );
      await logTrashChange(tx, params.ctx.userId, c.id, Number(c.server_rev), now);
    }

    return {
      restoredType: 'workspace',
      id: targetId,
      restoredCardCount: restoredCards.rows.length
    };
  });
}

/**
 * `DELETE /v1/trash/:id` — Permanently deletes one item from Trash and frees its storage quota.
 */
export async function handleDeleteTrashItem(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  itemId: string;
  now?: Date;
}): Promise<{ deleted: true; freedBytes: number }> {
  const now = params.now ?? new Date();
  await assertActiveSyncEntitlement(params.db, params.ctx.userId, now);

  if (!isValidUuid(params.itemId)) {
    throw Errors.badRequest('INVALID_UUID', 'itemId must be a valid UUID.');
  }
  const targetId = normalizeUuid(params.itemId);
  return params.db.withTransaction(async (tx) => {
    await acquireUserSyncLock(tx, params.ctx.userId);
    const { found, freedBytes } = await purgeTrashedEntityById(tx, params.ctx.userId, targetId);
    if (!found) {
      throw Errors.notFound('TRASH_ITEM_NOT_FOUND', 'Item was not found in Trash.');
    }

    if (freedBytes > 0) {
      await tx.query(
        `/* query:users.incrementStorageBytes */
         UPDATE users SET storage_bytes_used = GREATEST(0, storage_bytes_used + $2), updated_at = $3 WHERE id = $1`,
        [params.ctx.userId, -freedBytes, now.toISOString()]
      );
    }

    await logTrashChange(tx, params.ctx.userId, targetId, 1, now);

    return { deleted: true, freedBytes };
  });
}

/**
 * `POST /v1/trash/empty` — Permanently empties Trash for the signed-in user and frees storage quota immediately.
 */
export async function handleEmptyTrash(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  now?: Date;
}): Promise<{ deletedCards: number; deletedWorkspaces: number; freedBytes: number }> {
  const now = params.now ?? new Date();
  await assertActiveSyncEntitlement(params.db, params.ctx.userId, now);

  return params.db.withTransaction(async (tx) => {
    await acquireUserSyncLock(tx, params.ctx.userId);
    const deletedCards = await tx.query<CardRow>(
      `/* query:cards.hardDeleteAllDeletedByOwner */
       DELETE FROM cards WHERE owner_user_id = $1 AND deleted_at IS NOT NULL RETURNING *`,
      [params.ctx.userId]
    );
    const deletedZones = await tx.query<ZoneRow>(
      `/* query:zones.hardDeleteAllDeletedByOwner */
       DELETE FROM zones WHERE owner_user_id = $1 AND deleted_at IS NOT NULL RETURNING *`,
      [params.ctx.userId]
    );
    const deletedWorkspaces = await tx.query<WorkspaceRow>(
      `/* query:workspaces.hardDeleteAllDeletedByOwner */
       DELETE FROM workspaces WHERE owner_user_id = $1 AND deleted_at IS NOT NULL RETURNING *`,
      [params.ctx.userId]
    );

    let freedBytes = 0;
    for (const c of deletedCards.rows) {
      freedBytes += Buffer.byteLength(JSON.stringify(c), 'utf8');
    }
    for (const z of deletedZones.rows) {
      freedBytes += Buffer.byteLength(JSON.stringify(z), 'utf8');
    }
    for (const w of deletedWorkspaces.rows) {
      freedBytes += Buffer.byteLength(JSON.stringify(w), 'utf8');
    }

    // Batch revision reclamation instead of N+1 DELETE queries per card/workspace.
    if (deletedCards.rows.length > 0) {
      const revFreed = await tx.query<{ total_bytes: number | string }>(
        `/* query:card_revisions.deleteByCardIds */
         WITH deleted AS (
           DELETE FROM card_revisions
           WHERE owner_user_id = $1 AND card_id = ANY($2::uuid[])
           RETURNING byte_size
         )
         SELECT COALESCE(SUM(byte_size), 0)::bigint AS total_bytes FROM deleted`,
        [params.ctx.userId, deletedCards.rows.map((c) => c.id)]
      );
      freedBytes += Number(revFreed.rows[0]?.total_bytes ?? 0);
    }
    if (deletedWorkspaces.rows.length > 0) {
      const revFreed = await tx.query<{ total_bytes: number | string }>(
        `/* query:card_revisions.deleteByWorkspaceIds */
         WITH deleted AS (
           DELETE FROM card_revisions
           WHERE owner_user_id = $1 AND workspace_id = ANY($2::uuid[])
           RETURNING byte_size
         )
         SELECT COALESCE(SUM(byte_size), 0)::bigint AS total_bytes FROM deleted`,
        [params.ctx.userId, deletedWorkspaces.rows.map((w) => w.id)]
      );
      freedBytes += Number(revFreed.rows[0]?.total_bytes ?? 0);
    }

    if (freedBytes > 0) {
      await tx.query(
        `/* query:users.incrementStorageBytes */
         UPDATE users SET storage_bytes_used = GREATEST(0, storage_bytes_used + $2), updated_at = $3 WHERE id = $1`,
        [params.ctx.userId, -freedBytes, now.toISOString()]
      );
    }

    for (const c of deletedCards.rows) {
      await logTrashChange(tx, params.ctx.userId, c.id, 1, now);
    }
    for (const w of deletedWorkspaces.rows) {
      await logTrashChange(tx, params.ctx.userId, w.id, 1, now);
    }

    return {
      deletedCards: deletedCards.rows.length,
      deletedWorkspaces: deletedWorkspaces.rows.length,
      freedBytes
    };
  });
}

/**
 * `GET /v1/workspaces/:id/activity` — Returns structural workspace activity log entries.
 */
export async function handleListWorkspaceActivity(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  workspaceId: string;
  limit: number;
  now?: Date;
}): Promise<{ events: Record<string, unknown>[] }> {
  const now = params.now ?? new Date();
  await assertActiveSyncEntitlement(params.db, params.ctx.userId, now);

  if (!isValidUuid(params.workspaceId)) {
    throw Errors.badRequest('INVALID_UUID', 'workspaceId must be a valid UUID.');
  }
  const safeLimit = Math.min(200, Math.max(1, params.limit || 50));
  const res = await params.db.query<WorkspaceActivityRow>(
    `/* query:workspace_activity.listByWorkspace */
     SELECT * FROM workspace_activity
     WHERE owner_user_id = $1 AND workspace_id = $2
     ORDER BY created_at DESC
     LIMIT $3`,
    [params.ctx.userId, normalizeUuid(params.workspaceId), safeLimit]
  );

  return { events: res.rows.map(serializeActivityWire) };
}

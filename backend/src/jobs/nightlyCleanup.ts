import type { DbPool } from '../db/pool';
import type { ObjectStorageService } from '../sync/assetsHandler';
import { SYNC_QUOTAS, type AssetRow } from '../types';

const DAY_MS = 24 * 60 * 60 * 1000;

export interface NightlyCleanupSummary {
  prunedAutoRevisions: number;
  purgedTrashCards: number;
  purgedTrashWorkspaces: number;
  purgedExpiredArchives: number;
  prunedAppliedMutations: number;
  purgedOrphanAssets: number;
}

/**
 * EventBridge scheduled nightly cleanup job:
 * 1. Prunes unpinned `card_revisions` older than 90 days (never touches pinned Named Versions).
 * 2. Purges Trash cards and workspaces older than 30 days.
 * 3. Purges cloud data for lapsed subscriptions whose 90-day `cloud_archive_until` window has elapsed.
 * 4. Prunes `applied_mutations` idempotency rows older than 7 days.
 * 5. Garbage-collects orphan S3 PNG assets unreferenced by any card OR any surviving revision snapshot.
 */
export async function runNightlyCleanup(params: {
  db: DbPool;
  storage: ObjectStorageService;
  now?: Date;
}): Promise<NightlyCleanupSummary> {
  const now = params.now ?? new Date();
  const revCutoff = new Date(now.getTime() - SYNC_QUOTAS.AUTO_REVISION_RETENTION_DAYS * DAY_MS);
  const trashCutoff = new Date(now.getTime() - SYNC_QUOTAS.TRASH_RETENTION_DAYS * DAY_MS);
  const mutationCutoff = new Date(
    now.getTime() - SYNC_QUOTAS.APPLIED_MUTATIONS_RETENTION_DAYS * DAY_MS
  );

  const freedByUser = new Map<string, number>();
  const addFreedBytes = (userId: string, bytes: number) => {
    if (bytes <= 0) return;
    freedByUser.set(userId, (freedByUser.get(userId) ?? 0) + bytes);
  };

  // 1. Prune unpinned auto revisions older than 90 days and reclaim storage bytes.
  const prunedRevs = await params.db.query<{ id: string; owner_user_id: string; byte_size: number }>(
    `/* query:cleanup.pruneAutoRevisions */
     DELETE FROM card_revisions
     WHERE is_pinned = FALSE AND created_at < $1
     RETURNING id, owner_user_id, byte_size`,
    [revCutoff.toISOString()]
  );
  for (const rev of prunedRevs.rows) {
    addFreedBytes(rev.owner_user_id, Number(rev.byte_size ?? 0));
  }

  // 2. Purge Trash cards and workspaces older than 30 days, along with their revisions, and reclaim full row bytes.
  const purgedCards = await params.db.query<Record<string, unknown>>(
    `/* query:cleanup.purgeExpiredTrashCards */
     DELETE FROM cards
     WHERE deleted_at IS NOT NULL AND deleted_at < $1
     RETURNING *`,
    [trashCutoff.toISOString()]
  );
  for (const card of purgedCards.rows) {
    const ownerId = String(card.owner_user_id);
    const cardId = String(card.id);
    addFreedBytes(ownerId, Buffer.byteLength(JSON.stringify(card), 'utf8'));
    const revFreed = await params.db.query<{ total_bytes: number | string }>(
      `/* query:card_revisions.deleteByCardId */
       WITH deleted AS (
         DELETE FROM card_revisions WHERE owner_user_id = $1 AND card_id = $2 RETURNING byte_size
       )
       SELECT COALESCE(SUM(byte_size), 0)::bigint AS total_bytes FROM deleted`,
      [ownerId, cardId]
    );
    addFreedBytes(ownerId, Number(revFreed.rows[0]?.total_bytes ?? 0));
  }

  const purgedWorkspaces = await params.db.query<Record<string, unknown>>(
    `/* query:cleanup.purgeExpiredTrashWorkspaces */
     DELETE FROM workspaces
     WHERE deleted_at IS NOT NULL AND deleted_at < $1
     RETURNING *`,
    [trashCutoff.toISOString()]
  );
  for (const ws of purgedWorkspaces.rows) {
    const ownerId = String(ws.owner_user_id);
    const wsId = String(ws.id);
    addFreedBytes(ownerId, Buffer.byteLength(JSON.stringify(ws), 'utf8'));
    const revFreed = await params.db.query<{ total_bytes: number | string }>(
      `/* query:card_revisions.deleteByWorkspaceId */
       WITH deleted AS (
         DELETE FROM card_revisions WHERE owner_user_id = $1 AND workspace_id = $2 RETURNING byte_size
       )
       SELECT COALESCE(SUM(byte_size), 0)::bigint AS total_bytes FROM deleted`,
      [ownerId, wsId]
    );
    addFreedBytes(ownerId, Number(revFreed.rows[0]?.total_bytes ?? 0));
  }

  for (const [userId, bytes] of freedByUser.entries()) {
    await params.db.query(
      `/* query:users.incrementStorageBytes */
       UPDATE users SET storage_bytes_used = GREATEST(0, storage_bytes_used + $2), updated_at = $3 WHERE id = $1`,
      [userId, -bytes, now.toISOString()]
    );
  }

  // 3. Purge expired 90-day read-only lapse archives while leaving the Basic account intact.
  const expiredArchiveUsers = await params.db.query<{ user_id: string }>(
    `/* query:cleanup.findExpiredLapseArchiveUsers */
     SELECT user_id FROM entitlements
     WHERE status = 'lapsed' AND cloud_archive_until IS NOT NULL AND cloud_archive_until < $1`,
    [now.toISOString()]
  );

  for (const row of expiredArchiveUsers.rows) {
    await params.db.withTransaction(async (tx) => {
      await tx.query(
        `/* query:cleanup.purgeUserCloudData */
         DELETE FROM workspaces WHERE owner_user_id = $1`,
        [row.user_id]
      );
      await tx.query(
        `/* query:cleanup.purgeUserThemes */
         DELETE FROM custom_themes WHERE owner_user_id = $1`,
        [row.user_id]
      );
      await tx.query(
        `/* query:cleanup.purgeUserRevisions */
         DELETE FROM card_revisions WHERE owner_user_id = $1`,
        [row.user_id]
      );
      await tx.query(
        `/* query:cleanup.purgeUserActivity */
         DELETE FROM workspace_activity WHERE owner_user_id = $1`,
        [row.user_id]
      );
      await tx.query(
        `/* query:cleanup.purgeUserSyncChanges */
         DELETE FROM sync_changes WHERE owner_user_id = $1`,
        [row.user_id]
      );
      await tx.query(
        `/* query:cleanup.markArchivePurged */
         UPDATE entitlements SET status = 'inactive', cloud_archive_until = NULL, updated_at = $2
         WHERE user_id = $1`,
        [row.user_id, now.toISOString()]
      );
      await tx.query(
        `/* query:users.resetStorageBytes */
         UPDATE users SET storage_bytes_used = 0, updated_at = $2 WHERE id = $1`,
        [row.user_id, now.toISOString()]
      );
    });
  }

  // 4. Prune idempotency log older than 7 days.
  const prunedMutations = await params.db.query<{ mutation_id: string }>(
    `/* query:cleanup.pruneAppliedMutations */
     DELETE FROM applied_mutations WHERE applied_at < $1 RETURNING mutation_id`,
    [mutationCutoff.toISOString()]
  );

  // 5. Garbage-collect orphan assets unreferenced by any surviving card (label image OR File Board vault) OR revision snapshot.
  const orphanAssets = await params.db.query<AssetRow>(
    `/* query:cleanup.findOrphanAssets */
     SELECT a.* FROM assets a
     WHERE NOT EXISTS (
       SELECT 1 FROM cards c
       WHERE c.owner_user_id = a.owner_user_id
         AND (
           c.image_asset_id = a.sha256
           OR c.type_payload::text LIKE '%' || TRIM(a.sha256) || '%'
         )
     )
     AND NOT EXISTS (
       SELECT 1 FROM card_revisions r
       WHERE r.owner_user_id = a.owner_user_id
         AND (
           r.snapshot->>'imageAssetId' = TRIM(a.sha256)
           OR r.snapshot::text LIKE '%' || TRIM(a.sha256) || '%'
         )
     )`,
    []
  );

  let purgedOrphanAssets = 0;
  if (orphanAssets.rows.length > 0) {
    const s3Keys = orphanAssets.rows.map((a) => a.s3_key);
    await params.storage.deleteKeys(s3Keys);
    const assetBytesByUser = new Map<string, number>();
    for (const asset of orphanAssets.rows) {
      await params.db.query(
        `/* query:assets.deleteOne */
         DELETE FROM assets WHERE owner_user_id = $1 AND sha256 = $2`,
        [asset.owner_user_id, asset.sha256]
      );
      assetBytesByUser.set(
        asset.owner_user_id,
        (assetBytesByUser.get(asset.owner_user_id) ?? 0) + Number(asset.byte_size ?? 0)
      );
      purgedOrphanAssets += 1;
    }
    for (const [userId, bytes] of assetBytesByUser.entries()) {
      if (bytes <= 0) continue;
      await params.db.query(
        `/* query:users.incrementStorageBytes */
         UPDATE users SET storage_bytes_used = GREATEST(0, storage_bytes_used + $2), updated_at = $3 WHERE id = $1`,
        [userId, -bytes, now.toISOString()]
      );
    }
  }

  return {
    prunedAutoRevisions: prunedRevs.rows.length,
    purgedTrashCards: purgedCards.rows.length,
    purgedTrashWorkspaces: purgedWorkspaces.rows.length,
    purgedExpiredArchives: expiredArchiveUsers.rows.length,
    prunedAppliedMutations: prunedMutations.rows.length,
    purgedOrphanAssets
  };
}

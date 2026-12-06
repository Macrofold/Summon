import type { DbPool } from '../db/pool';
import type { ObjectStorageService } from '../sync/assetsHandler';
import { SYNC_QUOTAS, type AssetRow } from '../types';

const DAY_MS = 24 * 60 * 60 * 1000;
const ORPHAN_ASSET_GRACE_MS = 60 * 60 * 1000; // 1-hour grace window for in-flight presigned uploads

export interface NightlyCleanupSummary {
  prunedAutoRevisions: number;
  purgedTrashCards: number;
  purgedTrashZones: number;
  purgedTrashWorkspaces: number;
  purgedExpiredArchives: number;
  prunedAppliedMutations: number;
  prunedStripeEvents: number;
  purgedOrphanAssets: number;
}

/**
 * Cloudflare Workers Cron Trigger (`0 4 * * *`) nightly cleanup job:
 * 1. Prunes unpinned `card_revisions` older than 90 days (never touches pinned Named Versions).
 * 2. Purges Trash cards and workspaces older than 30 days.
 * 3. Purges cloud data for lapsed subscriptions whose 90-day `cloud_archive_until` window has elapsed.
 * 4. Prunes `applied_mutations` (> 7 days) and `processed_stripe_events` (> 90 days).
 * 5. Garbage-collects orphan R2 PNG assets unreferenced by any card OR any surviving revision snapshot.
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

  // 2. Purge Trash cards, zones, and workspaces older than 30 days, reclaiming cascade card bytes,
  // batched revisions, and emitting `'trash'` tombstones so signed-in devices drop expired items.
  const purgedCards = await params.db.query<Record<string, unknown>>(
    `/* query:cleanup.purgeExpiredTrashCards */
     DELETE FROM cards
     WHERE deleted_at IS NOT NULL AND deleted_at < $1
     RETURNING *`,
    [trashCutoff.toISOString()]
  );
  const purgedCascadeCards = await params.db.query<Record<string, unknown>>(
    `/* query:cleanup.purgeCardsOfExpiredWorkspaces */
     DELETE FROM cards
     WHERE workspace_id IN (
       SELECT id FROM workspaces WHERE deleted_at IS NOT NULL AND deleted_at < $1
     )
     RETURNING *`,
    [trashCutoff.toISOString()]
  );
  const allPurgedCards = [...purgedCards.rows, ...purgedCascadeCards.rows];
  const cardIdsByOwner = new Map<string, string[]>();
  for (const card of allPurgedCards) {
    const ownerId = String(card.owner_user_id);
    const cardId = String(card.id);
    addFreedBytes(ownerId, Buffer.byteLength(JSON.stringify(card), 'utf8'));
    const list = cardIdsByOwner.get(ownerId) ?? [];
    list.push(cardId);
    cardIdsByOwner.set(ownerId, list);
    await params.db.query(
      `/* query:sync_changes.insert */
       INSERT INTO sync_changes (owner_user_id, entity_type, entity_id, server_rev, created_at)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING seq`,
      [ownerId, 'trash', cardId, 1, now.toISOString()]
    );
  }
  for (const [ownerId, cardIds] of cardIdsByOwner.entries()) {
    const revFreed = await params.db.query<{ total_bytes: number | string }>(
      `/* query:card_revisions.deleteByCardIds */
       WITH deleted AS (
         DELETE FROM card_revisions
         WHERE owner_user_id = $1 AND card_id = ANY($2::uuid[])
         RETURNING byte_size
       )
       SELECT COALESCE(SUM(byte_size), 0)::bigint AS total_bytes FROM deleted`,
      [ownerId, cardIds]
    );
    addFreedBytes(ownerId, Number(revFreed.rows[0]?.total_bytes ?? 0));
  }

  const purgedZones = await params.db.query<Record<string, unknown>>(
    `/* query:cleanup.purgeExpiredTrashZones */
     DELETE FROM zones
     WHERE deleted_at IS NOT NULL AND deleted_at < $1
     RETURNING *`,
    [trashCutoff.toISOString()]
  );
  for (const zone of purgedZones.rows) {
    const ownerId = String(zone.owner_user_id);
    const zoneId = String(zone.id);
    addFreedBytes(ownerId, Buffer.byteLength(JSON.stringify(zone), 'utf8'));
    await params.db.query(
      `/* query:sync_changes.insert */
       INSERT INTO sync_changes (owner_user_id, entity_type, entity_id, server_rev, created_at)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING seq`,
      [ownerId, 'trash', zoneId, 1, now.toISOString()]
    );
  }

  const purgedWorkspaces = await params.db.query<Record<string, unknown>>(
    `/* query:cleanup.purgeExpiredTrashWorkspaces */
     DELETE FROM workspaces
     WHERE deleted_at IS NOT NULL AND deleted_at < $1
     RETURNING *`,
    [trashCutoff.toISOString()]
  );
  const wsIdsByOwner = new Map<string, string[]>();
  for (const ws of purgedWorkspaces.rows) {
    const ownerId = String(ws.owner_user_id);
    const wsId = String(ws.id);
    addFreedBytes(ownerId, Buffer.byteLength(JSON.stringify(ws), 'utf8'));
    const list = wsIdsByOwner.get(ownerId) ?? [];
    list.push(wsId);
    wsIdsByOwner.set(ownerId, list);
    await params.db.query(
      `/* query:sync_changes.insert */
       INSERT INTO sync_changes (owner_user_id, entity_type, entity_id, server_rev, created_at)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING seq`,
      [ownerId, 'trash', wsId, 1, now.toISOString()]
    );
  }
  for (const [ownerId, wsIds] of wsIdsByOwner.entries()) {
    const revFreed = await params.db.query<{ total_bytes: number | string }>(
      `/* query:card_revisions.deleteByWorkspaceIds */
       WITH deleted AS (
         DELETE FROM card_revisions
         WHERE owner_user_id = $1 AND workspace_id = ANY($2::uuid[])
         RETURNING byte_size
       )
       SELECT COALESCE(SUM(byte_size), 0)::bigint AS total_bytes FROM deleted`,
      [ownerId, wsIds]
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

  // 3. Purge expired 90-day read-only lapse archives while leaving the Summon Free / permanent Pro account intact.
  const expiredArchiveUsers = await params.db.query<{ user_id: string }>(
    `/* query:cleanup.findExpiredLapseArchiveUsers */
     SELECT user_id FROM entitlements
     WHERE (
       status = 'lapsed'
       OR (status IN ('active', 'grace_period') AND current_period_end IS NOT NULL AND current_period_end < $1)
     )
       AND cloud_archive_until IS NOT NULL
       AND cloud_archive_until < $1`,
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
        `/* query:cleanup.purgeUserPreferences */
         DELETE FROM user_preferences WHERE user_id = $1`,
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

  // 4. Prune idempotency logs (`applied_mutations` > 7d, `processed_stripe_events` > 90d).
  const prunedMutations = await params.db.query<{ mutation_id: string }>(
    `/* query:cleanup.pruneAppliedMutations */
     DELETE FROM applied_mutations WHERE applied_at < $1 RETURNING mutation_id`,
    [mutationCutoff.toISOString()]
  );

  const stripeEventCutoff = new Date(
    now.getTime() - SYNC_QUOTAS.STRIPE_EVENTS_RETENTION_DAYS * DAY_MS
  );
  const prunedStripeEvents = await params.db.query<{ event_id: string }>(
    `/* query:cleanup.pruneProcessedStripeEvents */
     DELETE FROM processed_stripe_events WHERE processed_at < $1 RETURNING event_id`,
    [stripeEventCutoff.toISOString()]
  );

  // 5. Garbage-collect orphan R2 assets unreferenced by any surviving card (label image OR File Board vault)
  // OR revision snapshot, with a 1-hour upload grace window so in-flight presigned uploads never race.
  const orphanGraceCutoff = new Date(now.getTime() - ORPHAN_ASSET_GRACE_MS);
  const orphanAssets = await params.db.query<AssetRow>(
    `/* query:cleanup.findOrphanAssets */
     WITH referenced AS (
       SELECT owner_user_id, LOWER(TRIM(image_asset_id)) AS sha256
       FROM cards
       WHERE image_asset_id IS NOT NULL
       UNION
       SELECT c.owner_user_id, LOWER(TRIM(COALESCE(item->>'assetSha256', item->>'vaultAssetHash'))) AS sha256
       FROM cards c,
            LATERAL jsonb_array_elements(
              CASE WHEN jsonb_typeof(c.type_payload->'items') = 'array' THEN c.type_payload->'items' ELSE '[]'::jsonb END
            ) AS item
       WHERE c.card_type = 'file_board'
         AND COALESCE(item->>'assetSha256', item->>'vaultAssetHash') IS NOT NULL
       UNION
       SELECT owner_user_id, LOWER(TRIM(snapshot->>'imageAssetId')) AS sha256
       FROM card_revisions
       WHERE snapshot ? 'imageAssetId' AND snapshot->>'imageAssetId' IS NOT NULL
       UNION
       SELECT r.owner_user_id, LOWER(TRIM(COALESCE(item->>'assetSha256', item->>'vaultAssetHash'))) AS sha256
       FROM card_revisions r,
            LATERAL jsonb_array_elements(
              CASE WHEN jsonb_typeof(r.snapshot->'typePayload'->'items') = 'array' THEN r.snapshot->'typePayload'->'items' ELSE '[]'::jsonb END
            ) AS item
       WHERE COALESCE(item->>'assetSha256', item->>'vaultAssetHash') IS NOT NULL
     )
     SELECT a.*
     FROM assets a
     LEFT JOIN referenced ref
       ON ref.owner_user_id = a.owner_user_id
      AND ref.sha256 = LOWER(TRIM(a.sha256))
     WHERE a.uploaded_at < $1
       AND ref.sha256 IS NULL`,
    [orphanGraceCutoff.toISOString()]
  );

  let purgedOrphanAssets = 0;
  if (orphanAssets.rows.length > 0) {
    const s3Keys = orphanAssets.rows.map((a) => a.s3_key);
    await params.storage.deleteKeys(s3Keys);
    const hashesByUser = new Map<string, string[]>();
    const assetBytesByUser = new Map<string, number>();
    for (const asset of orphanAssets.rows) {
      const list = hashesByUser.get(asset.owner_user_id) ?? [];
      list.push(asset.sha256.trim().toLowerCase());
      hashesByUser.set(asset.owner_user_id, list);
      assetBytesByUser.set(
        asset.owner_user_id,
        (assetBytesByUser.get(asset.owner_user_id) ?? 0) + Number(asset.byte_size ?? 0)
      );
      purgedOrphanAssets += 1;
    }
    for (const [userId, hashes] of hashesByUser.entries()) {
      await params.db.query(
        `/* query:assets.deleteByOwnerAndHashes */
         DELETE FROM assets WHERE owner_user_id = $1 AND sha256 = ANY($2::char(64)[])`,
        [userId, hashes]
      );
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
    purgedTrashCards: allPurgedCards.length,
    purgedTrashZones: purgedZones.rows.length,
    purgedTrashWorkspaces: purgedWorkspaces.rows.length,
    purgedExpiredArchives: expiredArchiveUsers.rows.length,
    prunedAppliedMutations: prunedMutations.rows.length,
    prunedStripeEvents: prunedStripeEvents.rows.length,
    purgedOrphanAssets
  };
}

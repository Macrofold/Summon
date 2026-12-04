import * as crypto from 'node:crypto';
import { assertActiveSyncEntitlement } from '../billing/entitlements';
import { acquireUserSyncLock, type DbPool } from '../db/pool';
import { Errors } from '../http/errors';
import { evaluateRevisionCoalescing } from './conflictResolver';
import { serializeRevisionWire } from './serializers';
import {
  SYNC_QUOTAS,
  isValidUuid,
  normalizeUuid,
  type AuthenticatedContext,
  type CardRevisionRow,
  type CardRow,
  type RevisionKind,
  type UserRow
} from '../types';

/**
 * `GET /v1/cards/:id/revisions` — Lists revision metadata for a card (paginated, filterable by `pinnedOnly`),
 * deliberately omitting heavy `snapshot` JSON so the Version History drawer opens instantaneously.
 */
export async function handleListCardRevisions(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  cardId: string;
  pinnedOnly: boolean;
  limit: number;
  offset: number;
  now?: Date;
}): Promise<{ revisions: Record<string, unknown>[]; hasMore: boolean }> {
  const now = params.now ?? new Date();
  await assertActiveSyncEntitlement(params.db, params.ctx.userId, now);

  const safeLimit = Math.min(200, Math.max(1, params.limit || 50));
  const safeOffset = Math.max(0, params.offset || 0);
  if (!isValidUuid(params.cardId)) {
    throw Errors.badRequest('INVALID_UUID', 'cardId must be a valid UUID.');
  }
  const cardId = normalizeUuid(params.cardId);

  const res = await params.db.query<CardRevisionRow>(
    `/* query:card_revisions.listByCard */
     SELECT * FROM card_revisions
     WHERE owner_user_id = $1 AND card_id = $2 AND ($3::boolean = FALSE OR is_pinned = TRUE)
     ORDER BY created_at DESC
     LIMIT $4 OFFSET $5`,
    [params.ctx.userId, cardId, params.pinnedOnly, safeLimit + 1, safeOffset]
  );

  const hasMore = res.rows.length > safeLimit;
  const page = hasMore ? res.rows.slice(0, safeLimit) : res.rows;
  return {
    revisions: page.map((row) => serializeRevisionWire(row, { includeSnapshot: false })),
    hasMore
  };
}

/**
 * `GET /v1/revisions/:id` — Fetches one revision including its full `snapshot` JSON on demand.
 */
export async function handleGetRevision(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  revisionId: string;
  now?: Date;
}): Promise<{ revision: Record<string, unknown> }> {
  const now = params.now ?? new Date();
  await assertActiveSyncEntitlement(params.db, params.ctx.userId, now);

  if (!isValidUuid(params.revisionId)) {
    throw Errors.badRequest('INVALID_UUID', 'revisionId must be a valid UUID.');
  }
  const revId = normalizeUuid(params.revisionId);
  const res = await params.db.query<CardRevisionRow>(
    `/* query:card_revisions.findByIdAndOwner */
     SELECT * FROM card_revisions WHERE id = $1 AND owner_user_id = $2`,
    [revId, params.ctx.userId]
  );
  if (!res.rows[0]) {
    throw Errors.notFound('REVISION_NOT_FOUND', 'Revision not found.');
  }
  return { revision: serializeRevisionWire(res.rows[0], { includeSnapshot: true }) };
}

/**
 * `POST /v1/cards/:id/revisions` — Creates (or coalesces) a revision for a card, enforcing
 * the `200` pinned Named Versions per card cap and `2 GB` account storage quota.
 */
export async function handleCreateCardRevision(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  cardId: string;
  body: Record<string, unknown>;
  now?: Date;
}): Promise<{ action: 'inserted' | 'coalesced' | 'skipped_noop'; revision: Record<string, unknown> | null }> {
  const now = params.now ?? new Date();
  await assertActiveSyncEntitlement(params.db, params.ctx.userId, now);

  if (!isValidUuid(params.cardId)) {
    throw Errors.badRequest('INVALID_UUID', 'cardId must be a valid UUID.');
  }
  const cardId = normalizeUuid(params.cardId);
  const cardRes = await params.db.query<CardRow>(
    `/* query:cards.findByIdAndOwner */
     SELECT * FROM cards WHERE id = $1 AND owner_user_id = $2`,
    [cardId, params.ctx.userId]
  );
  const card = cardRes.rows[0];
  if (!card) {
    throw Errors.notFound('CARD_NOT_FOUND', 'Card not found.');
  }

  const revisionKind = (
    typeof params.body.revisionKind === 'string' ? params.body.revisionKind : 'auto'
  ) as RevisionKind;
  const isPinned = Boolean(params.body.isPinned) || revisionKind === 'named';
  const label = typeof params.body.label === 'string' ? params.body.label.trim() : null;
  const summary =
    typeof params.body.summary === 'string' && params.body.summary.trim()
      ? params.body.summary.trim()
      : 'Edited card';
  const snapshot =
    params.body.snapshot && typeof params.body.snapshot === 'object'
      ? (params.body.snapshot as Record<string, unknown>)
      : {};
  const contentHash =
    typeof params.body.contentHash === 'string' && params.body.contentHash.length === 64
      ? params.body.contentHash
      : crypto.createHash('sha256').update(JSON.stringify(snapshot)).digest('hex');
  const byteSize = Buffer.byteLength(JSON.stringify(snapshot), 'utf8');
  const createdAt =
    typeof params.body.createdAt === 'string' ? new Date(params.body.createdAt) : now;

  return params.db.withTransaction(async (tx) => {
    await acquireUserSyncLock(tx, params.ctx.userId);
    if (isPinned) {
      const pinnedCount = await tx.query<{ count: number | string }>(
        `/* query:card_revisions.countPinnedByCard */
         SELECT COUNT(*)::int AS count FROM card_revisions
         WHERE owner_user_id = $1 AND card_id = $2 AND is_pinned = TRUE`,
        [params.ctx.userId, cardId]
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
      [params.ctx.userId, cardId]
    );
    const latest = latestRes.rows[0];
    const decision = evaluateRevisionCoalescing({
      lastKind: latest ? latest.revision_kind : null,
      lastDeviceId: latest?.actor_device_id ?? null,
      lastCreatedAtMs: latest ? new Date(latest.created_at).getTime() : null,
      lastContentHash: latest ? latest.content_hash.trim() : null,
      newDeviceId: params.ctx.deviceId ?? 'WEB',
      newTimestampMs: createdAt.getTime(),
      newContentHash: contentHash,
      requestedKind: revisionKind
    });

    if (decision === 'skip_noop') {
      return { action: 'skipped_noop', revision: null };
    }

    const userRes = await tx.query<UserRow>(
      `/* query:users.findById */
       SELECT * FROM users WHERE id = $1`,
      [params.ctx.userId]
    );
    const usedBytes = Number(userRes.rows[0]?.storage_bytes_used ?? 0);

    if (decision === 'update_in_place' && latest) {
      const delta = byteSize - latest.byte_size;
      if (delta > 0 && usedBytes + delta > SYNC_QUOTAS.MAX_STORAGE_BYTES) {
        throw Errors.quotaExceeded('Cloud storage limit reached (2 GB).');
      }
      const updated = await tx.query<CardRevisionRow>(
        `/* query:card_revisions.updateInPlace */
         UPDATE card_revisions
         SET summary = $3, content_hash = $4, snapshot = $5, byte_size = $6, created_at = $7
         WHERE id = $1 AND owner_user_id = $2
         RETURNING *`,
        [latest.id, params.ctx.userId, summary, contentHash, snapshot, byteSize, createdAt.toISOString()]
      );
      if (delta !== 0) {
        await tx.query(
          `/* query:users.incrementStorageBytes */
           UPDATE users SET storage_bytes_used = GREATEST(0, storage_bytes_used + $2), updated_at = $3 WHERE id = $1`,
          [params.ctx.userId, delta, now.toISOString()]
        );
      }
      return {
        action: 'coalesced',
        revision: serializeRevisionWire(updated.rows[0], { includeSnapshot: false })
      };
    }

    if (usedBytes + byteSize > SYNC_QUOTAS.MAX_STORAGE_BYTES) {
      throw Errors.quotaExceeded('Cloud storage limit reached (2 GB).');
    }

    const revId =
      typeof params.body.id === 'string' && params.body.id.trim()
        ? normalizeUuid(params.body.id)
        : crypto.randomUUID().toUpperCase();

    const inserted = await tx.query<CardRevisionRow>(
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
        card.workspace_id,
        params.ctx.userId,
        params.ctx.userId,
        params.ctx.deviceId,
        params.ctx.deviceName,
        revisionKind,
        label,
        isPinned,
        summary,
        contentHash,
        snapshot,
        byteSize,
        createdAt.toISOString()
      ]
    );

    await tx.query(
      `/* query:users.incrementStorageBytes */
       UPDATE users SET storage_bytes_used = GREATEST(0, storage_bytes_used + $2), updated_at = $3 WHERE id = $1`,
      [params.ctx.userId, byteSize, now.toISOString()]
    );

    if (isPinned || revisionKind === 'conflict_backup') {
      await tx.query(
        `/* query:sync_changes.insert */
         INSERT INTO sync_changes (owner_user_id, entity_type, entity_id, server_rev, created_at)
         VALUES ($1, $2, $3, $4, $5)
         RETURNING seq`,
        [params.ctx.userId, 'revision', revId, 1, now.toISOString()]
      );
    }

    return {
      action: 'inserted',
      revision: serializeRevisionWire(inserted.rows[0], { includeSnapshot: false })
    };
  });
}

/**
 * `PATCH /v1/revisions/:id` — Renames, pins, or unpins a revision, enforcing the 200 pinned/card cap.
 */
export async function handlePatchRevision(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  revisionId: string;
  body: Record<string, unknown>;
  now?: Date;
}): Promise<{ revision: Record<string, unknown> }> {
  const now = params.now ?? new Date();
  await assertActiveSyncEntitlement(params.db, params.ctx.userId, now);

  if (!isValidUuid(params.revisionId)) {
    throw Errors.badRequest('INVALID_UUID', 'revisionId must be a valid UUID.');
  }
  const revId = normalizeUuid(params.revisionId);
  return params.db.withTransaction(async (tx) => {
    await acquireUserSyncLock(tx, params.ctx.userId);
    const existingRes = await tx.query<CardRevisionRow>(
      `/* query:card_revisions.findByIdAndOwner */
       SELECT * FROM card_revisions WHERE id = $1 AND owner_user_id = $2`,
      [revId, params.ctx.userId]
    );
    const existing = existingRes.rows[0];
    if (!existing) {
      throw Errors.notFound('REVISION_NOT_FOUND', 'Revision not found.');
    }

    const nextPinned =
      typeof params.body.isPinned === 'boolean' ? params.body.isPinned : existing.is_pinned;
    const nextLabel =
      params.body.label === null
        ? null
        : typeof params.body.label === 'string'
          ? params.body.label.trim()
          : existing.label;

    if (nextPinned && !existing.is_pinned) {
      const pinnedCount = await tx.query<{ count: number | string }>(
        `/* query:card_revisions.countPinnedByCard */
         SELECT COUNT(*)::int AS count FROM card_revisions
         WHERE owner_user_id = $1 AND card_id = $2 AND is_pinned = TRUE`,
        [params.ctx.userId, existing.card_id]
      );
      if (Number(pinnedCount.rows[0]?.count ?? 0) >= SYNC_QUOTAS.MAX_PINNED_REVISIONS_PER_CARD) {
        throw Errors.quotaExceeded(
          `Maximum pinned Named Versions reached (${SYNC_QUOTAS.MAX_PINNED_REVISIONS_PER_CARD} per card).`
        );
      }
    }

    const updatedRes = await tx.query<CardRevisionRow>(
      `/* query:card_revisions.updateMeta */
       UPDATE card_revisions SET is_pinned = $3, label = $4
       WHERE id = $1 AND owner_user_id = $2
       RETURNING *`,
      [revId, params.ctx.userId, nextPinned, nextLabel]
    );

    await tx.query(
      `/* query:sync_changes.insert */
       INSERT INTO sync_changes (owner_user_id, entity_type, entity_id, server_rev, created_at)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING seq`,
      [params.ctx.userId, 'revision', revId, 1, now.toISOString()]
    );

    return { revision: serializeRevisionWire(updatedRes.rows[0], { includeSnapshot: false }) };
  });
}

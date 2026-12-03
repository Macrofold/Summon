import { assertActiveSyncEntitlement } from '../billing/entitlements';
import type { DbPool } from '../db/pool';
import {
  serializeCardWire,
  serializeCustomThemeWire,
  serializePreferencesWire,
  serializeRevisionWire,
  serializeWorkspaceWire,
  serializeZoneWire
} from './serializers';
import {
  SYNC_QUOTAS,
  toIsoWholeSecond,
  type AuthenticatedContext,
  type CardRevisionRow,
  type CardRow,
  type CustomThemeRow,
  type DeviceRow,
  type PullResponse,
  type SyncChangeRow,
  type UserPreferencesRow,
  type WorkspaceRow,
  type ZoneRow
} from '../types';

/**
 * `GET /v1/sync/pull?cursor=<seq>&limit=500` — Returns incremental changes strictly after `cursor`
 * using the monotonic `sync_changes` log, including `conflict_backup` and pinned Named Versions
 * so conflict banners appear immediately on every signed-in computer.
 */
export async function handleSyncPull(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  cursor: number;
  limit: number;
  now?: Date;
}): Promise<PullResponse> {
  const now = params.now ?? new Date();
  await assertActiveSyncEntitlement(params.db, params.ctx.userId, now);

  const safeCursor = Number.isFinite(params.cursor) && params.cursor >= 0 ? Math.floor(params.cursor) : 0;
  const safeLimit = Math.min(
    SYNC_QUOTAS.MAX_PULL_LIMIT,
    Math.max(1, Number.isFinite(params.limit) ? Math.floor(params.limit) : SYNC_QUOTAS.MAX_PULL_LIMIT)
  );

  const changeRes = await params.db.query<SyncChangeRow>(
    `/* query:sync_changes.listAfterCursor */
     SELECT * FROM sync_changes
     WHERE owner_user_id = $1 AND seq > $2
     ORDER BY seq ASC
     LIMIT $3`,
    [params.ctx.userId, safeCursor, safeLimit + 1]
  );

  const hasMore = changeRes.rows.length > safeLimit;
  const page = hasMore ? changeRes.rows.slice(0, safeLimit) : changeRes.rows;
  const nextCursor = page.length > 0 ? Number(page[page.length - 1].seq) : safeCursor;

  const workspaceIds = new Set<string>();
  const zoneIds = new Set<string>();
  const cardIds = new Set<string>();
  const themeIds = new Set<string>();
  const revisionIds = new Set<string>();
  const trashIds = new Set<string>();
  let includePreferences = false;

  for (const row of page) {
    switch (row.entity_type) {
      case 'workspace':
        workspaceIds.add(row.entity_id);
        break;
      case 'zone':
        zoneIds.add(row.entity_id);
        break;
      case 'card':
        cardIds.add(row.entity_id);
        break;
      case 'custom_theme':
        themeIds.add(row.entity_id);
        break;
      case 'preferences':
        includePreferences = true;
        break;
      case 'revision':
        revisionIds.add(row.entity_id);
        break;
      case 'trash':
        trashIds.add(row.entity_id);
        break;
    }
  }

  const workspaces: Record<string, unknown>[] = [];
  if (workspaceIds.size > 0) {
    const res = await params.db.query<WorkspaceRow>(
      `/* query:workspaces.findByOwnerAndIds */
       SELECT * FROM workspaces WHERE owner_user_id = $1 AND id = ANY($2::uuid[])`,
      [params.ctx.userId, Array.from(workspaceIds)]
    );
    for (const row of res.rows) {
      workspaces.push(serializeWorkspaceWire(row));
    }
  }

  const zones: Record<string, unknown>[] = [];
  if (zoneIds.size > 0) {
    const res = await params.db.query<ZoneRow>(
      `/* query:zones.findByOwnerAndIds */
       SELECT * FROM zones WHERE owner_user_id = $1 AND id = ANY($2::uuid[])`,
      [params.ctx.userId, Array.from(zoneIds)]
    );
    for (const row of res.rows) {
      zones.push(serializeZoneWire(row));
    }
  }

  const cards: Record<string, unknown>[] = [];
  if (cardIds.size > 0) {
    const res = await params.db.query<CardRow>(
      `/* query:cards.findByOwnerAndIds */
       SELECT * FROM cards WHERE owner_user_id = $1 AND id = ANY($2::uuid[])`,
      [params.ctx.userId, Array.from(cardIds)]
    );
    for (const row of res.rows) {
      cards.push(serializeCardWire(row));
    }
  }

  const customThemes: Record<string, unknown>[] = [];
  if (themeIds.size > 0) {
    const res = await params.db.query<CustomThemeRow>(
      `/* query:custom_themes.findByOwnerAndIds */
       SELECT * FROM custom_themes WHERE owner_user_id = $1 AND id = ANY($2::text[])`,
      [params.ctx.userId, Array.from(themeIds)]
    );
    for (const row of res.rows) {
      customThemes.push(serializeCustomThemeWire(row));
    }
  }

  let preferences: Record<string, unknown> | null = null;
  if (includePreferences) {
    const res = await params.db.query<UserPreferencesRow>(
      `/* query:user_preferences.findByUserId */
       SELECT * FROM user_preferences WHERE user_id = $1`,
      [params.ctx.userId]
    );
    if (res.rows[0]) {
      preferences = serializePreferencesWire(res.rows[0]);
    }
  }

  const revisions: Record<string, unknown>[] = [];
  if (revisionIds.size > 0) {
    const res = await params.db.query<CardRevisionRow>(
      `/* query:card_revisions.findByOwnerAndIds */
       SELECT * FROM card_revisions WHERE owner_user_id = $1 AND id = ANY($2::uuid[])`,
      [params.ctx.userId, Array.from(revisionIds)]
    );
    for (const row of res.rows) {
      // Include full snapshot for every pulled revision so pin/unpin/rename updates apply cleanly on both macOS and Windows.
      revisions.push(serializeRevisionWire(row, { includeSnapshot: true }));
    }
  }

  const trash: Record<string, unknown>[] = [];
  if (trashIds.size > 0) {
    const idList = Array.from(trashIds);
    const devicesRes = await params.db.query<DeviceRow>(
      `/* query:devices.listActiveByUser */
       SELECT * FROM devices WHERE user_id = $1 AND revoked_at IS NULL ORDER BY last_synced_at DESC`,
      [params.ctx.userId]
    );
    const deviceNameById = new Map<string, string>();
    for (const d of devicesRes.rows) {
      deviceNameById.set(d.id.toUpperCase(), d.device_name);
    }
    const retentionMs = SYNC_QUOTAS.TRASH_RETENTION_DAYS * 24 * 60 * 60 * 1000;

    const trashedCards = await params.db.query<CardRow>(
      `/* query:cards.findByOwnerAndIds */
       SELECT * FROM cards WHERE owner_user_id = $1 AND id = ANY($2::uuid[])`,
      [params.ctx.userId, idList]
    );
    const emittedTrashIds = new Set<string>();
    for (const card of trashedCards.rows) {
      if (card.deleted_at) {
        const cardIdUpper = card.id.toUpperCase();
        emittedTrashIds.add(cardIdUpper);
        const deletedDate = new Date(card.deleted_at);
        const deletedDeviceId = card.deleted_by_device_id ? card.deleted_by_device_id.toUpperCase() : null;
        trash.push({
          id: cardIdUpper,
          itemType: 'card',
          profileId: card.workspace_id.toUpperCase(),
          title: card.title,
          cardType: card.card_type,
          snapshot: serializeCardWire(card),
          deletedByDeviceId: deletedDeviceId,
          deletedByDevice:
            (deletedDeviceId ? deviceNameById.get(deletedDeviceId) : undefined) ?? 'Another Computer',
          deletedAt: toIsoWholeSecond(deletedDate),
          expiresAt: toIsoWholeSecond(new Date(deletedDate.getTime() + retentionMs))
        });
      }
    }

    const trashedWorkspaces = await params.db.query<WorkspaceRow>(
      `/* query:workspaces.findByOwnerAndIds */
       SELECT * FROM workspaces WHERE owner_user_id = $1 AND id = ANY($2::uuid[])`,
      [params.ctx.userId, idList]
    );
    const activeTrashedWorkspaces = trashedWorkspaces.rows.filter((w) => w.deleted_at !== null);
    const deletedCardsByWorkspace = new Map<string, Record<string, unknown>[]>();
    const deletedZonesByWorkspace = new Map<string, Record<string, unknown>[]>();
    if (activeTrashedWorkspaces.length > 0) {
      const [allDeletedCards, allDeletedZones] = await Promise.all([
        params.db.query<CardRow>(
          `/* query:cards.listDeletedByOwner */
           SELECT * FROM cards WHERE owner_user_id = $1 AND deleted_at IS NOT NULL ORDER BY deleted_at DESC`,
          [params.ctx.userId]
        ),
        params.db.query<ZoneRow>(
          `/* query:zones.listDeletedByOwner */
           SELECT * FROM zones WHERE owner_user_id = $1 AND deleted_at IS NOT NULL ORDER BY deleted_at DESC`,
          [params.ctx.userId]
        )
      ]);
      for (const c of allDeletedCards.rows) {
        const key = c.workspace_id.toUpperCase();
        const list = deletedCardsByWorkspace.get(key) ?? [];
        list.push(serializeCardWire(c));
        deletedCardsByWorkspace.set(key, list);
      }
      for (const z of allDeletedZones.rows) {
        const key = z.workspace_id.toUpperCase();
        const list = deletedZonesByWorkspace.get(key) ?? [];
        list.push(serializeZoneWire(z));
        deletedZonesByWorkspace.set(key, list);
      }
    }
    for (const ws of activeTrashedWorkspaces) {
      const deletedDate = new Date(ws.deleted_at!);
      const deletedDeviceId = ws.deleted_by_device_id ? ws.deleted_by_device_id.toUpperCase() : null;
      const wsIdUpper = ws.id.toUpperCase();
      emittedTrashIds.add(wsIdUpper);
      trash.push({
        id: wsIdUpper,
        itemType: 'workspace',
        profileId: wsIdUpper,
        title: ws.name,
        cardType: null,
        snapshot: {
          profile: serializeWorkspaceWire(ws),
          cards: deletedCardsByWorkspace.get(wsIdUpper) ?? [],
          zones: deletedZonesByWorkspace.get(wsIdUpper) ?? []
        },
        deletedByDeviceId: deletedDeviceId,
        deletedByDevice:
          (deletedDeviceId ? deviceNameById.get(deletedDeviceId) : undefined) ?? 'Another Computer',
        deletedAt: toIsoWholeSecond(deletedDate),
        expiresAt: toIsoWholeSecond(new Date(deletedDate.getTime() + retentionMs))
      });
    }

    // Any `trash` sync_changes ID no longer soft-deleted (permanently purged or restored) emits a purge tombstone
    // so other signed-in devices remove the stale row from local `trash_items`.
    for (const rawId of idList) {
      const idUpper = rawId.toUpperCase();
      if (!emittedTrashIds.has(idUpper)) {
        trash.push({ id: idUpper, purged: true });
      }
    }
  }

  if (params.ctx.deviceId) {
    await params.db.query(
      `/* query:devices.touchLastSynced */
       UPDATE devices SET last_synced_at = $3 WHERE id = $1 AND user_id = $2 AND revoked_at IS NULL`,
      [params.ctx.deviceId, params.ctx.userId, now.toISOString()]
    );
  }

  return {
    changes: {
      workspaces,
      zones,
      cards,
      customThemes,
      preferences,
      revisions,
      trash
    },
    nextCursor,
    hasMore
  };
}

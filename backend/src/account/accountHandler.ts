import * as crypto from 'node:crypto';
import type { Auth0ManagementService } from '../auth/auth0Management';
import { assertFreshAuth } from '../auth/jwtVerifier';
import {
  computeResolvedEntitlement,
  ensureEntitlementRow,
  loadResolvedEntitlement,
  type ResolvedEntitlement
} from '../billing/entitlements';
import type { DbPool } from '../db/pool';
import { Errors } from '../http/errors';
import type { ObjectStorageService } from '../sync/assetsHandler';
import {
  serializeCardWire,
  serializeCustomThemeWire,
  serializeWorkspaceWire,
  serializeZoneWire
} from '../sync/serializers';
import {
  SYNC_QUOTAS,
  isValidUuid,
  normalizeUuid,
  toIsoWholeSecond,
  type AssetRow,
  type AuthIdentityRow,
  type AuthenticatedContext,
  type CardRow,
  type CustomThemeRow,
  type DeviceRow,
  type EntitlementRow,
  type UserPreferencesRow,
  type UserRow,
  type WorkspaceRow,
  type ZoneRow
} from '../types';

function serializeDevice(row: DeviceRow, currentDeviceId: string | null): Record<string, unknown> {
  return {
    id: row.id.toUpperCase(),
    deviceName: row.device_name,
    platform: row.platform,
    edition: row.edition,
    osVersion: row.os_version,
    appVersion: row.app_version,
    lastSyncedAt: toIsoWholeSecond(row.last_synced_at),
    createdAt: toIsoWholeSecond(row.created_at),
    isCurrentDevice: currentDeviceId !== null && row.id.toUpperCase() === currentDeviceId.toUpperCase()
  };
}

/**
 * `GET /v1/me` — Bootstraps profile, linked providers, orthogonal entitlements (`free` / `pro` /
 * `cloud_sync` — no countdown trial), quota usage, `cloudWorkspaceCount`, and `latestCursor`.
 */
export async function handleGetMe(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  auth0?: Pick<Auth0ManagementService, 'isEmailVerified'>;
  now?: Date;
}): Promise<{
  user: Record<string, unknown>;
  identities: Array<{ id: string; provider: string; providerSub: string; email: string | null; createdAt: string }>;
  entitlement: ResolvedEntitlement;
  quota: { storageBytesUsed: number; storageBytesLimit: number; cardCount: number; cardLimit: number };
  cloudWorkspaceCount: number;
  cloudCardCount: number;
  latestCursor: number;
}> {
  const now = params.now ?? new Date();
  const [userRes, entRes, identitiesRes, wsCountRes, cardCountRes, cursorRes] = await Promise.all([
    params.db.query<UserRow>(
      `/* query:users.findById */
       SELECT * FROM users WHERE id = $1`,
      [params.ctx.userId]
    ),
    params.db.query<EntitlementRow>(
      `/* query:entitlements.findByUserId */
       SELECT * FROM entitlements WHERE user_id = $1`,
      [params.ctx.userId]
    ),
    params.db.query<AuthIdentityRow>(
      `/* query:auth_identities.listByUser */
       SELECT * FROM auth_identities WHERE user_id = $1 ORDER BY created_at ASC`,
      [params.ctx.userId]
    ),
    params.db.query<{ count: number | string }>(
      `/* query:workspaces.countLiveByOwner */
       SELECT COUNT(*)::int AS count FROM workspaces WHERE owner_user_id = $1 AND deleted_at IS NULL`,
      [params.ctx.userId]
    ),
    params.db.query<{ count: number | string }>(
      `/* query:cards.countLiveByOwner */
       SELECT COUNT(*)::int AS count FROM cards WHERE owner_user_id = $1 AND deleted_at IS NULL`,
      [params.ctx.userId]
    ),
    params.db.query<{ max_seq: number | string | null }>(
      `/* query:sync_changes.latestCursor */
       SELECT COALESCE(MAX(seq), 0) AS max_seq FROM sync_changes WHERE owner_user_id = $1`,
      [params.ctx.userId]
    )
  ]);

  let user = userRes.rows[0];
  if (!user) {
    throw Errors.unauthorized('USER_NOT_FOUND', 'Summon account not found.');
  }

  // Stale access tokens minted before the user clicked their verification link still carry
  // `email_verified: false`. Check Auth0 once while unverified and persist `TRUE` permanently so
  // Web, macOS, and Windows unlock immediately without requiring sign-out/sign-in.
  if (!user.email_verified && params.auth0?.isEmailVerified) {
    try {
      const verifiedInAuth0 = await params.auth0.isEmailVerified(params.ctx.providerSub);
      if (verifiedInAuth0) {
        const updated = await params.db.query<UserRow>(
          `/* query:users.markEmailVerified */
           UPDATE users SET email_verified = TRUE, updated_at = $2 WHERE id = $1 RETURNING *`,
          [user.id, now.toISOString()]
        );
        user = updated.rows[0] ?? { ...user, email_verified: true };
      }
    } catch {
      // Fall back to DB state if Auth0 Management API is temporarily unreachable or unconfigured.
    }
  }

  const entRow = entRes.rows[0] ?? (await ensureEntitlementRow(params.db, user.id, now));
  const resolved = computeResolvedEntitlement(user, entRow, now);

  return {
    user: {
      id: user.id.toUpperCase(),
      email: user.email,
      emailVerified: user.email_verified,
      displayName: user.display_name,
      createdAt: toIsoWholeSecond(user.created_at)
    },
    identities: identitiesRes.rows.map((i) => ({
      id: i.id.toUpperCase(),
      provider: i.provider,
      providerSub: i.provider_sub,
      email: i.email,
      createdAt: toIsoWholeSecond(i.created_at)
    })),
    entitlement: resolved,
    quota: {
      storageBytesUsed: Number(user.storage_bytes_used),
      storageBytesLimit: SYNC_QUOTAS.MAX_STORAGE_BYTES,
      cardCount: Number(cardCountRes.rows[0]?.count ?? 0),
      cardLimit: SYNC_QUOTAS.MAX_CARDS
    },
    cloudWorkspaceCount: Number(wsCountRes.rows[0]?.count ?? 0),
    cloudCardCount: Number(cardCountRes.rows[0]?.count ?? 0),
    latestCursor: Number(cursorRes.rows[0]?.max_seq ?? 0)
  };
}

/**
 * `PATCH /v1/me` — Updates editable profile fields (`displayName`).
 */
export async function handlePatchMe(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  body: Record<string, unknown>;
  now?: Date;
}): Promise<{ user: Record<string, unknown> }> {
  const now = params.now ?? new Date();
  const displayName =
    typeof params.body.displayName === 'string' ? params.body.displayName.trim() : '';
  if (!displayName || displayName.length > 100) {
    throw Errors.badRequest('INVALID_DISPLAY_NAME', 'displayName must be between 1 and 100 characters.');
  }

  const res = await params.db.query<UserRow>(
    `/* query:users.updateDisplayName */
     UPDATE users SET display_name = $2, updated_at = $3 WHERE id = $1 RETURNING *`,
    [params.ctx.userId, displayName, now.toISOString()]
  );
  const user = res.rows[0];
  if (!user) {
    throw Errors.notFound('USER_NOT_FOUND', 'User not found.');
  }
  return {
    user: {
      id: user.id.toUpperCase(),
      email: user.email,
      emailVerified: user.email_verified,
      displayName: user.display_name,
      createdAt: toIsoWholeSecond(user.created_at)
    }
  };
}

/**
 * `POST /v1/devices/register` — Registers or updates the current Mac/PC in `devices`,
 * smoothly updating edition labels when switching between `Summon` and `Summon Direct` on one Mac.
 */
export async function handleRegisterDevice(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  body: Record<string, unknown>;
  now?: Date;
}): Promise<{ device: Record<string, unknown> }> {
  const now = params.now ?? new Date();
  const deviceIdRaw =
    typeof params.body.deviceId === 'string' && params.body.deviceId.trim()
      ? params.body.deviceId
      : typeof params.body.id === 'string' && params.body.id.trim()
        ? params.body.id
        : params.ctx.deviceId;
  if (!deviceIdRaw) {
    throw Errors.badRequest('MISSING_DEVICE_ID', 'deviceId is required.');
  }
  if (!isValidUuid(deviceIdRaw)) {
    throw Errors.badRequest('INVALID_UUID', 'deviceId must be a valid UUID.');
  }

  const deviceId = normalizeUuid(deviceIdRaw);
  const existingRes = await params.db.query<DeviceRow>(
    `/* query:devices.findById */
     SELECT * FROM devices WHERE id = $1`,
    [deviceId]
  );
  const existing = existingRes.rows[0];
  if (existing) {
    if (existing.user_id.toUpperCase() !== params.ctx.userId.toUpperCase()) {
      throw Errors.forbidden(
        'DEVICE_ID_CONFLICT',
        'This device identifier is registered to another account.'
      );
    }
    if (existing.revoked_at !== null) {
      assertFreshAuth(params.ctx, now.getTime());
    }
  }
  const deviceName =
    typeof params.body.deviceName === 'string' && params.body.deviceName.trim()
      ? params.body.deviceName.trim().slice(0, 100)
      : 'My Computer';
  const platform = params.body.platform === 'windows' ? 'windows' : 'macos';
  const edition =
    typeof params.body.edition === 'string' && params.body.edition.trim()
      ? params.body.edition.trim()
      : platform === 'windows'
        ? 'Summon Windows'
        : 'Summon';
  const osVersion =
    typeof params.body.osVersion === 'string' ? params.body.osVersion.trim() : 'Unknown';
  const appVersion =
    typeof params.body.appVersion === 'string' ? params.body.appVersion.trim() : '1.5.0';

  const res = await params.db.query<DeviceRow>(
    `/* query:devices.upsert */
     INSERT INTO devices (
       id, user_id, device_name, platform, edition, os_version, app_version, last_synced_at, revoked_at, created_at
     )
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, NULL, $8)
     ON CONFLICT (id) DO UPDATE SET
       user_id = EXCLUDED.user_id,
       device_name = EXCLUDED.device_name,
       platform = EXCLUDED.platform,
       edition = EXCLUDED.edition,
       os_version = EXCLUDED.os_version,
       app_version = EXCLUDED.app_version,
       last_synced_at = EXCLUDED.last_synced_at,
       revoked_at = NULL
     RETURNING *`,
    [deviceId, params.ctx.userId, deviceName, platform, edition, osVersion, appVersion, now.toISOString()]
  );

  return { device: serializeDevice(res.rows[0], deviceId) };
}

export async function handleListDevices(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
}): Promise<{ devices: Record<string, unknown>[] }> {
  const res = await params.db.query<DeviceRow>(
    `/* query:devices.listActiveByUser */
     SELECT * FROM devices WHERE user_id = $1 AND revoked_at IS NULL ORDER BY last_synced_at DESC`,
    [params.ctx.userId]
  );
  return {
    devices: res.rows.map((d) => serializeDevice(d, params.ctx.deviceId))
  };
}

export async function handleRenameDevice(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  deviceId: string;
  body: Record<string, unknown>;
}): Promise<{ device: Record<string, unknown> }> {
  const deviceName =
    typeof params.body.deviceName === 'string' ? params.body.deviceName.trim() : '';
  if (!deviceName || deviceName.length > 100) {
    throw Errors.badRequest('INVALID_DEVICE_NAME', 'deviceName must be between 1 and 100 characters.');
  }

  if (!isValidUuid(params.deviceId)) {
    throw Errors.badRequest('INVALID_UUID', 'deviceId must be a valid UUID.');
  }
  const res = await params.db.query<DeviceRow>(
    `/* query:devices.rename */
     UPDATE devices SET device_name = $3
     WHERE id = $1 AND user_id = $2 AND revoked_at IS NULL
     RETURNING *`,
    [normalizeUuid(params.deviceId), params.ctx.userId, deviceName]
  );
  if (!res.rows[0]) {
    throw Errors.notFound('DEVICE_NOT_FOUND', 'Signed-in device not found.');
  }
  return { device: serializeDevice(res.rows[0], params.ctx.deviceId) };
}

export async function handleRevokeDevice(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  deviceId: string;
  now?: Date;
}): Promise<{ revoked: true; deviceId: string }> {
  const now = params.now ?? new Date();
  if (!isValidUuid(params.deviceId)) {
    throw Errors.badRequest('INVALID_UUID', 'deviceId must be a valid UUID.');
  }
  const targetId = normalizeUuid(params.deviceId);
  const res = await params.db.query<DeviceRow>(
    `/* query:devices.revokeOne */
     UPDATE devices SET revoked_at = $3
     WHERE id = $1 AND user_id = $2 AND revoked_at IS NULL
     RETURNING *`,
    [targetId, params.ctx.userId, now.toISOString()]
  );
  if (!res.rows[0]) {
    throw Errors.notFound('DEVICE_NOT_FOUND', 'Device not found or already signed out.');
  }
  // Per-device revocation is enforced immediately via `devices.revoked_at` in `authenticateRequest`;
  // do NOT revoke all Auth0 refresh tokens, which would also sign out the user's current active device.
  return { revoked: true, deviceId: targetId };
}

export async function handleRevokeOtherDevices(params: {
  db: DbPool;
  ctx: AuthenticatedContext;
  keepDeviceId?: string | null;
  now?: Date;
}): Promise<{ revokedCount: number }> {
  const now = params.now ?? new Date();
  const rawKeep = params.keepDeviceId ?? params.ctx.deviceId ?? null;
  if (rawKeep && !isValidUuid(rawKeep)) {
    throw Errors.badRequest('INVALID_UUID', 'keepDeviceId must be a valid UUID.');
  }
  const keepId = rawKeep ? normalizeUuid(rawKeep) : null;

  const res = await params.db.query<DeviceRow>(
    `/* query:devices.revokeOthers */
     UPDATE devices SET revoked_at = $3
     WHERE user_id = $1 AND revoked_at IS NULL AND ($2::uuid IS NULL OR id <> $2)
     RETURNING *`,
    [params.ctx.userId, keepId, now.toISOString()]
  );
  return { revokedCount: res.rows.length };
}

/**
 * `POST /v1/account/resend-verification` — Requests a fresh Auth0 email verification link
 * for an unverified Email+Password account.
 */
export async function handleResendVerificationEmail(params: {
  auth0: Auth0ManagementService;
  ctx: AuthenticatedContext;
}): Promise<{ sent: boolean; alreadyVerified: boolean }> {
  if (params.ctx.emailVerified) {
    return { sent: false, alreadyVerified: true };
  }
  await params.auth0.sendVerificationEmail(params.ctx.providerSub);
  return { sent: true, alreadyVerified: false };
}

/**
 * `GET /v1/account/export` — Exports all synced cloud workspaces, cards, `My Themes`,
 * portable appearance, and embedded Base64 PNG label images in canonical `.summon.json`
 * (`exportVersion: 1`) format. Remains accessible during the 90-day read-only lapse archive window!
 */
export async function handleAccountExport(params: {
  db: DbPool;
  storage: ObjectStorageService;
  ctx: AuthenticatedContext;
  now?: Date;
}): Promise<Record<string, unknown>> {
  const now = params.now ?? new Date();
  const { user, resolved } = await loadResolvedEntitlement(params.db, params.ctx.userId, now);
  if (!user.email_verified) {
    throw Errors.emailUnverified();
  }

  // Allow export when Cloud Sync is active, within the 90-day cloud archive window, OR if any cloud workspaces exist.
  const wsRes = await params.db.query<WorkspaceRow>(
    `/* query:workspaces.listLiveByOwner */
     SELECT * FROM workspaces WHERE owner_user_id = $1 AND deleted_at IS NULL ORDER BY creation_order ASC`,
    [params.ctx.userId]
  );

  if (!resolved.isCloudExportAllowed && wsRes.rows.length === 0) {
    throw Errors.notFound('NO_CLOUD_DATA', 'No cloud workspace archive is available to export.');
  }

  const [cardsRes, zonesRes, themesRes, prefsRes] = await Promise.all([
    params.db.query<CardRow>(
      `/* query:cards.listLiveByOwner */
       SELECT * FROM cards WHERE owner_user_id = $1 AND deleted_at IS NULL`,
      [params.ctx.userId]
    ),
    params.db.query<ZoneRow>(
      `/* query:zones.listLiveByOwner */
       SELECT * FROM zones WHERE owner_user_id = $1 AND deleted_at IS NULL`,
      [params.ctx.userId]
    ),
    params.db.query<CustomThemeRow>(
      `/* query:custom_themes.listLiveByOwner */
       SELECT * FROM custom_themes WHERE owner_user_id = $1 AND deleted_at IS NULL`,
      [params.ctx.userId]
    ),
    params.db.query<UserPreferencesRow>(
      `/* query:user_preferences.findByUserId */
       SELECT * FROM user_preferences WHERE user_id = $1`,
      [params.ctx.userId]
    )
  ]);

  // Collect all unique referenced label-image SHA-256 hashes AND File Board Managed Vault hashes.
  const labelAssetHashSet = new Set<string>();
  const vaultAssetHashSet = new Set<string>();
  const shaRe = /^[0-9a-f]{64}$/;
  for (const c of cardsRes.rows) {
    const imgHash = c.image_asset_id?.trim().toLowerCase();
    if (imgHash && shaRe.test(imgHash)) {
      labelAssetHashSet.add(imgHash);
    }
    if (c.card_type === 'file_board' && c.type_payload && Array.isArray(c.type_payload.items)) {
      for (const item of c.type_payload.items as Array<Record<string, unknown>>) {
        const rawHash =
          typeof item?.assetSha256 === 'string'
            ? item.assetSha256
            : typeof item?.vaultAssetHash === 'string'
              ? item.vaultAssetHash
              : '';
        const vHash = rawHash.trim().toLowerCase();
        if (vHash && shaRe.test(vHash)) {
          vaultAssetHashSet.add(vHash);
        }
      }
    }
  }
  const allAssetHashes = Array.from(new Set([...labelAssetHashSet, ...vaultAssetHashSet]));

  const embeddedAssets: Record<string, string> = {};
  const embeddedVaultAssets: Record<string, { base64: string; mimeType: string; fileExt: string }> = {};
  if (allAssetHashes.length > 0) {
    const assetsRes = await params.db.query<AssetRow>(
      `/* query:assets.findByOwnerAndHashes */
       SELECT * FROM assets WHERE owner_user_id = $1 AND sha256 = ANY($2::char(64)[])`,
      [params.ctx.userId, allAssetHashes]
    );

    // Fetch S3 asset buffers with bounded concurrency (10 at a time) so large libraries avoid serial timeout stalls.
    const CONCURRENCY = 10;
    for (let i = 0; i < assetsRes.rows.length; i += CONCURRENCY) {
      const slice = assetsRes.rows.slice(i, i + CONCURRENCY);
      const buffers = await Promise.all(
        slice.map(async (asset) => ({
          hash: asset.sha256.trim().toLowerCase(),
          mimeType: asset.mime_type ?? 'image/png',
          fileExt: asset.file_ext ?? 'png',
          buf: await params.storage.getObjectBuffer(asset.s3_key)
        }))
      );
      for (const item of buffers) {
        if (!item.buf) continue;
        const b64 = item.buf.toString('base64');
        if (labelAssetHashSet.has(item.hash)) {
          embeddedAssets[item.hash] = b64;
        }
        if (vaultAssetHashSet.has(item.hash)) {
          embeddedVaultAssets[item.hash] = {
            base64: b64,
            mimeType: item.mimeType,
            fileExt: item.fileExt
          };
        }
      }
    }
  }

  const rawActiveAppearance = prefsRes.rows[0]?.active_appearance ?? {};
  const rawErgonomics = prefsRes.rows[0]?.ergonomics ?? {};
  const mergedAppearance = {
    ...rawActiveAppearance,
    ...rawErgonomics
  };
  const appearancePayload =
    Object.keys(mergedAppearance).length > 0 ? mergedAppearance : null;

  const exportDocument: Record<string, unknown> = {
    format: 'summon-export',
    exportVersion: 1,
    schemaVersion: 1,
    exportScope: 'workspace',
    exportedAt: toIsoWholeSecond(now),
    sourcePlatform: 'cloud',
    sanitized: false,
    profiles: wsRes.rows.map((w) => {
      const wire = serializeWorkspaceWire(w);
      delete wire.serverRev;
      delete wire.fieldTimestamps;
      delete wire.deletedAt;
      delete wire.deletedByDeviceId;
      return wire;
    }),
    zones: zonesRes.rows.map((z) => {
      const wire = serializeZoneWire(z);
      delete wire.serverRev;
      delete wire.fieldTimestamps;
      delete wire.deletedAt;
      delete wire.deletedByDeviceId;
      return wire;
    }),
    cards: cardsRes.rows.map((c) => {
      const wire = serializeCardWire(c);
      delete wire.serverRev;
      delete wire.fieldTimestamps;
      delete wire.deletedAt;
      delete wire.deletedByDeviceId;
      return wire;
    }),
    appearance: appearancePayload,
    customThemes: themesRes.rows.map((t) => {
      const wire = serializeCustomThemeWire(t);
      delete wire.serverRev;
      delete wire.fieldTimestamps;
      delete wire.deletedAt;
      return wire;
    }),
    embeddedAssets,
    ...(Object.keys(embeddedVaultAssets).length > 0 ? { embeddedVaultAssets } : {})
  };

  // AWS Lambda synchronous responses cap at 6 MB. For large exports (> 4 MB), stage to temporary S3
  // (`exports/<id>/...`, auto-expired after 1 day via bucket lifecycle rule) and return a presigned URL.
  const INLINE_EXPORT_LIMIT_BYTES = 4 * 1024 * 1024;
  if (params.storage.putObjectBuffer) {
    const serialized = Buffer.from(JSON.stringify(exportDocument), 'utf8');
    if (serialized.byteLength > INLINE_EXPORT_LIMIT_BYTES) {
      const datePart = now.toISOString().slice(0, 10);
      const fileName = `Summon-Workspace-${datePart}.summon.json`;
      const exportKey = `exports/${params.ctx.userId.toUpperCase()}/${datePart}-${crypto.randomUUID()}.summon.json`;
      await params.storage.putObjectBuffer(exportKey, serialized, 'application/json; charset=utf-8');
      const downloadUrl = await params.storage.presignGet(exportKey, SYNC_QUOTAS.PRESIGN_TTL_SECONDS);
      return {
        downloadUrl,
        expiresInSeconds: SYNC_QUOTAS.PRESIGN_TTL_SECONDS,
        fileName,
        byteSize: serialized.byteLength
      };
    }
  }

  return exportDocument;
}

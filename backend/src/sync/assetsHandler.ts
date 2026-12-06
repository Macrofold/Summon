import {
  DeleteObjectsCommand,
  GetObjectCommand,
  HeadObjectCommand,
  ListObjectsV2Command,
  PutObjectCommand,
  S3Client
} from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import { assertActiveSyncEntitlement } from '../billing/entitlements';
import type { BackendConfig } from '../config';
import type { DbPool } from '../db/pool';
import { Errors } from '../http/errors';
import {
  SYNC_QUOTAS,
  type AssetRow,
  type AuthenticatedContext,
  type UserRow
} from '../types';

export interface ObjectStorageService {
  presignPut(key: string, contentType: string, contentLength: number, ttlSeconds: number): Promise<string>;
  presignGet(key: string, ttlSeconds: number): Promise<string>;
  getObjectBuffer(key: string): Promise<Buffer | null>;
  putObjectBuffer?(key: string, body: Buffer, contentType: string): Promise<void>;
  objectExists?(key: string): Promise<boolean>;
  listKeysByPrefix(prefix: string): Promise<string[]>;
  deleteKeys(keys: string[]): Promise<number>;
}

export class S3ObjectStorageService implements ObjectStorageService {
  private readonly client: S3Client;
  private readonly bucketName: string;

  constructor(config: BackendConfig) {
    this.client = new S3Client({ region: config.awsRegion });
    this.bucketName = config.assetsBucketName;
  }

  async presignPut(
    key: string,
    contentType: string,
    contentLength: number,
    ttlSeconds: number
  ): Promise<string> {
    const cmd = new PutObjectCommand({
      Bucket: this.bucketName,
      Key: key,
      ContentType: contentType,
      ContentLength: contentLength
    });
    return getSignedUrl(this.client, cmd, { expiresIn: ttlSeconds });
  }

  async presignGet(key: string, ttlSeconds: number): Promise<string> {
    const cmd = new GetObjectCommand({
      Bucket: this.bucketName,
      Key: key
    });
    return getSignedUrl(this.client, cmd, { expiresIn: ttlSeconds });
  }

  async getObjectBuffer(key: string): Promise<Buffer | null> {
    try {
      const res = await this.client.send(
        new GetObjectCommand({ Bucket: this.bucketName, Key: key })
      );
      if (!res.Body) return null;
      const bytes = await res.Body.transformToByteArray();
      return Buffer.from(bytes);
    } catch {
      return null;
    }
  }

  async putObjectBuffer(key: string, body: Buffer, contentType: string): Promise<void> {
    await this.client.send(
      new PutObjectCommand({
        Bucket: this.bucketName,
        Key: key,
        Body: body,
        ContentType: contentType
      })
    );
  }

  async objectExists(key: string): Promise<boolean> {
    try {
      await this.client.send(new HeadObjectCommand({ Bucket: this.bucketName, Key: key }));
      return true;
    } catch {
      return false;
    }
  }

  async listKeysByPrefix(prefix: string): Promise<string[]> {
    const keys: string[] = [];
    let continuationToken: string | undefined;
    do {
      const res = await this.client.send(
        new ListObjectsV2Command({
          Bucket: this.bucketName,
          Prefix: prefix,
          ContinuationToken: continuationToken
        })
      );
      for (const obj of res.Contents ?? []) {
        if (obj.Key) keys.push(obj.Key);
      }
      continuationToken = res.IsTruncated ? res.NextContinuationToken : undefined;
    } while (continuationToken);
    return keys;
  }

  async deleteKeys(keys: string[]): Promise<number> {
    let deleted = 0;
    for (let i = 0; i < keys.length; i += 1000) {
      const batch = keys.slice(i, i + 1000);
      if (batch.length === 0) continue;
      await this.client.send(
        new DeleteObjectsCommand({
          Bucket: this.bucketName,
          Delete: { Objects: batch.map((Key) => ({ Key })) }
        })
      );
      deleted += batch.length;
    }
    return deleted;
  }
}

const SHA256_HEX_RE = /^[0-9a-f]{64}$/;

export function isValidSha256Hex(value: unknown): value is string {
  return typeof value === 'string' && SHA256_HEX_RE.test(value);
}

const SAFE_EXT_RE = /^[a-z0-9]{1,12}$/;
const SAFE_MIME_RE = /^[a-z0-9][a-z0-9!#$&^_.+-]{0,63}\/[a-z0-9][a-z0-9!#$&^_.+-]{0,63}$/i;

export function sanitizeAssetExtension(raw: unknown): string {
  if (typeof raw !== 'string') return 'png';
  const cleaned = raw.trim().toLowerCase().replace(/^\./, '');
  return SAFE_EXT_RE.test(cleaned) ? cleaned : 'bin';
}

export function assetS3Key(userId: string, sha256: string, fileExt = 'png'): string {
  return `users/${userId.toUpperCase()}/assets/${sha256}.${sanitizeAssetExtension(fileExt)}`;
}

/**
 * `POST /v1/assets/presign-upload` — Deduplicates content-addressed SHA-256 assets (label PNGs and
 * File Board Managed Vault files) against `assets`, enforces the 25 MB per-asset cap and 2 GB total
 * account quota, and returns 5-minute presigned S3 PUT URLs.
 */
export async function handlePresignUpload(params: {
  db: DbPool;
  storage: ObjectStorageService;
  ctx: AuthenticatedContext;
  body: Record<string, unknown>;
  now?: Date;
}): Promise<{
  alreadyExists: string[];
  uploadUrls: Array<{ sha256: string; putUrl: string; expiresInSeconds: number }>;
}> {
  const now = params.now ?? new Date();
  await assertActiveSyncEntitlement(params.db, params.ctx.userId, now);

  const rawAssets = params.body.assets;
  if (!Array.isArray(rawAssets) || rawAssets.length === 0 || rawAssets.length > 100) {
    throw Errors.badRequest(
      'INVALID_ASSET_LIST',
      'assets must be a non-empty array of up to 100 { sha256, byteSize } descriptors.'
    );
  }

  const dedupedByHash = new Map<string, { byteSize: number; mimeType: string; fileExt: string }>();
  for (const item of rawAssets) {
    const rec = item as Record<string, unknown>;
    const sha256 = typeof rec?.sha256 === 'string' ? rec.sha256.trim().toLowerCase() : '';
    const byteSize = typeof rec?.byteSize === 'number' ? rec.byteSize : NaN;
    let mimeType = 'image/png';
    if (rec?.mimeType !== undefined && rec?.mimeType !== null && rec?.mimeType !== '') {
      const candidate = typeof rec.mimeType === 'string' ? rec.mimeType.trim() : '';
      if (!SAFE_MIME_RE.test(candidate)) {
        throw Errors.badRequest(
          'INVALID_MIME_TYPE',
          `Invalid asset mimeType "${String(rec.mimeType)}".`
        );
      }
      mimeType = candidate.toLowerCase();
    }
    const fileExt = sanitizeAssetExtension(rec?.fileExt);
    if (!isValidSha256Hex(sha256)) {
      throw Errors.badRequest(
        'INVALID_SHA256',
        `Asset hash "${String(rec?.sha256)}" must be a 64-character lowercase hex SHA-256.`
      );
    }
    if (!Number.isInteger(byteSize) || byteSize <= 0 || byteSize > SYNC_QUOTAS.MAX_ASSET_BYTES) {
      throw Errors.badRequest(
        'ASSET_TOO_LARGE',
        `Asset ${sha256} must be between 1 byte and ${Math.round(SYNC_QUOTAS.MAX_ASSET_BYTES / (1024 * 1024))} MB.`
      );
    }
    dedupedByHash.set(sha256, { byteSize, mimeType, fileExt });
  }

  const hashes = Array.from(dedupedByHash.keys());
  const existingRes = await params.db.query<AssetRow>(
    `/* query:assets.findByOwnerAndHashes */
     SELECT * FROM assets WHERE owner_user_id = $1 AND sha256 = ANY($2::char(64)[])`,
    [params.ctx.userId, hashes]
  );

  const existingByHash = new Map(existingRes.rows.map((r) => [r.sha256.trim().toLowerCase(), r]));
  const alreadyExists: string[] = [];
  const toInsert: Array<{ sha256: string; byteSize: number; mimeType: string; fileExt: string; s3Key: string }> = [];
  const toPresign: Array<{ sha256: string; byteSize: number; mimeType: string; fileExt: string; s3Key: string }> = [];
  let additionalBytes = 0;

  for (const [sha256, meta] of dedupedByHash.entries()) {
    const existingRow = existingByHash.get(sha256);
    if (existingRow) {
      // Verify S3 object actually landed when `objectExists` is available; if a prior PUT dropped mid-flight,
      // re-issue a presigned PUT URL without double-charging quota.
      const existsInS3 = params.storage.objectExists
        ? await params.storage.objectExists(existingRow.s3_key)
        : true;
      if (existsInS3) {
        alreadyExists.push(sha256);
      } else {
        toPresign.push({
          sha256,
          byteSize: meta.byteSize,
          mimeType: existingRow.mime_type ?? meta.mimeType,
          fileExt: sanitizeAssetExtension(existingRow.file_ext ?? meta.fileExt),
          s3Key: existingRow.s3_key
        });
      }
    } else {
      additionalBytes += meta.byteSize;
      const descriptor = {
        sha256,
        byteSize: meta.byteSize,
        mimeType: meta.mimeType,
        fileExt: meta.fileExt,
        s3Key: assetS3Key(params.ctx.userId, sha256, meta.fileExt)
      };
      toInsert.push(descriptor);
      toPresign.push(descriptor);
    }
  }

  if (toInsert.length > 0) {
    await params.db.withTransaction(async (tx) => {
      const userRes = await tx.query<UserRow>(
        `/* query:users.findById */
         SELECT * FROM users WHERE id = $1`,
        [params.ctx.userId]
      );
      const currentBytes = Number(userRes.rows[0]?.storage_bytes_used ?? 0);
      if (currentBytes + additionalBytes > SYNC_QUOTAS.MAX_STORAGE_BYTES) {
        throw Errors.quotaExceeded(
          'Cloud storage limit reached (2 GB). Free space by emptying Trash or removing unused label images.'
        );
      }

      let insertedBytes = 0;
      for (const item of toInsert) {
        const ins = await tx.query<{ byte_size: number }>(
          `/* query:assets.insert */
           INSERT INTO assets (owner_user_id, sha256, byte_size, mime_type, file_ext, s3_key, uploaded_at)
           VALUES ($1, $2, $3, $4, $5, $6, $7)
           ON CONFLICT (owner_user_id, sha256) DO NOTHING
           RETURNING byte_size`,
          [params.ctx.userId, item.sha256, item.byteSize, item.mimeType, item.fileExt, item.s3Key, now.toISOString()]
        );
        if (ins.rows[0]) {
          insertedBytes += Number(ins.rows[0].byte_size);
        }
      }

      if (insertedBytes > 0) {
        await tx.query(
          `/* query:users.incrementStorageBytes */
           UPDATE users SET storage_bytes_used = GREATEST(0, storage_bytes_used + $2), updated_at = $3 WHERE id = $1`,
          [params.ctx.userId, insertedBytes, now.toISOString()]
        );
      }
    });
  }

  const uploadUrls = await Promise.all(
    toPresign.map(async (item) => ({
      sha256: item.sha256,
      putUrl: await params.storage.presignPut(
        item.s3Key,
        item.mimeType,
        item.byteSize,
        SYNC_QUOTAS.PRESIGN_TTL_SECONDS
      ),
      expiresInSeconds: SYNC_QUOTAS.PRESIGN_TTL_SECONDS
    }))
  );

  return { alreadyExists, uploadUrls };
}

/**
 * `POST /v1/assets/presign-download` — Returns 5-minute presigned S3 GET URLs (plus `mimeType` &
 * `fileExt`) for owned SHA-256 label PNGs and File Board Managed Vault files.
 */
export async function handlePresignDownload(params: {
  db: DbPool;
  storage: ObjectStorageService;
  ctx: AuthenticatedContext;
  body: Record<string, unknown>;
  now?: Date;
}): Promise<{
  downloadUrls: Array<{
    sha256: string;
    getUrl: string;
    mimeType: string;
    fileExt: string;
    expiresInSeconds: number;
  }>;
  missing: string[];
}> {
  const now = params.now ?? new Date();
  await assertActiveSyncEntitlement(params.db, params.ctx.userId, now);

  const rawHashes = params.body.hashes;
  if (!Array.isArray(rawHashes) || rawHashes.length === 0 || rawHashes.length > 200) {
    throw Errors.badRequest(
      'INVALID_HASH_LIST',
      'hashes must be a non-empty array of up to 200 SHA-256 hex strings.'
    );
  }

  const normalizedHashes: string[] = [];
  for (const h of rawHashes) {
    const clean = typeof h === 'string' ? h.trim().toLowerCase() : '';
    if (!isValidSha256Hex(clean)) {
      throw Errors.badRequest('INVALID_SHA256', `Invalid asset hash "${String(h)}".`);
    }
    if (!normalizedHashes.includes(clean)) {
      normalizedHashes.push(clean);
    }
  }

  const existingRes = await params.db.query<AssetRow>(
    `/* query:assets.findByOwnerAndHashes */
     SELECT * FROM assets WHERE owner_user_id = $1 AND sha256 = ANY($2::char(64)[])`,
    [params.ctx.userId, normalizedHashes]
  );

  const foundMap = new Map(existingRes.rows.map((r) => [r.sha256.trim().toLowerCase(), r]));
  const missing: string[] = [];
  const present: AssetRow[] = [];

  for (const h of normalizedHashes) {
    const row = foundMap.get(h);
    if (row) present.push(row);
    else missing.push(h);
  }

  const downloadUrls = await Promise.all(
    present.map(async (row) => ({
      sha256: row.sha256.trim().toLowerCase(),
      getUrl: await params.storage.presignGet(row.s3_key, SYNC_QUOTAS.PRESIGN_TTL_SECONDS),
      mimeType: row.mime_type ?? 'image/png',
      fileExt: sanitizeAssetExtension(row.file_ext),
      expiresInSeconds: SYNC_QUOTAS.PRESIGN_TTL_SECONDS
    }))
  );

  return { downloadUrls, missing };
}

// Zero-dependency label image sanitizer, pixel-bomb validator & content-addressed PNG store.
// Mirrors Summon/Persistence/ImageAssetStore.swift (25 MB / 16,384 px / 64 MP / <= 1024 px sRGB PNG + 48 MB / 256-entry cache).

import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { isValidAssetId } from '../../shared/types';

export const MAX_IMAGE_INPUT_BYTES = 25 * 1024 * 1024; // 25 MB
export const MAX_VAULT_FILE_BYTES = 25 * 1024 * 1024; // 25 MB per Managed Vault file
export const MAX_VAULT_BOARD_BYTES = 100 * 1024 * 1024; // 100 MB per File Board
export const MAX_IMAGE_DIMENSION = 16_384; // 16,384 px per side
export const MAX_IMAGE_TOTAL_PIXELS = 64_000_000; // 64 MP pixel-bomb defense
export const MAX_STORED_DIMENSION = 1024; // Normalized <= 1024 px sRGB PNG
export const MAX_THUMBNAIL_CACHE_BYTES = 48 * 1024 * 1024; // 48 MB
export const MAX_THUMBNAIL_CACHE_ENTRIES = 256;

export type DetectedImageFormat = 'png' | 'jpeg' | 'gif' | 'webp' | 'bmp';

export interface ParsedImageHeader {
  format: DetectedImageFormat;
  width: number;
  height: number;
}

export class ImageAssetError extends Error {
  public readonly code:
    | 'fileTooLarge'
    | 'unsupportedFormat'
    | 'corruptHeader'
    | 'dimensionsTooLarge'
    | 'pixelBomb'
    | 'decodeFailed'
    | 'invalidAssetId';

  constructor(code: ImageAssetError['code'], message: string) {
    super(message);
    this.name = 'ImageAssetError';
    this.code = code;
  }
}

/**
 * Pure TypeScript magic-byte + header-dimension parser for PNG, JPEG, GIF, WebP, and BMP.
 * Runs BEFORE decoding any pixel buffer so malformed files or 65,000x65,000 pixel bombs are
 * rejected in microseconds with zero native allocation.
 */
export function parseImageHeaderBounds(buf: Uint8Array): ParsedImageHeader {
  if (buf.byteLength === 0) {
    throw new ImageAssetError('unsupportedFormat', 'Image file is empty.');
  }
  if (buf.byteLength > MAX_IMAGE_INPUT_BYTES) {
    throw new ImageAssetError('fileTooLarge', 'Image exceeds the 25 MB safety limit.');
  }

  const view = new DataView(buf.buffer, buf.byteOffset, buf.byteLength);
  let header: ParsedImageHeader | null = null;

  // 1. PNG: 89 50 4E 47 0D 0A 1A 0A + IHDR (bytes 12..15 = 'IHDR', width @16, height @20 BE)
  if (
    buf.byteLength >= 24 &&
    buf[0] === 0x89 &&
    buf[1] === 0x50 &&
    buf[2] === 0x4e &&
    buf[3] === 0x47 &&
    buf[4] === 0x0d &&
    buf[5] === 0x0a &&
    buf[6] === 0x1a &&
    buf[7] === 0x0a
  ) {
    const isIhdr =
      buf[12] === 0x49 && buf[13] === 0x48 && buf[14] === 0x44 && buf[15] === 0x52;
    if (!isIhdr) {
      throw new ImageAssetError('corruptHeader', 'PNG is missing a valid IHDR chunk.');
    }
    const width = view.getUint32(16, false);
    const height = view.getUint32(20, false);
    header = { format: 'png', width, height };
  }
  // 2. GIF: GIF87a / GIF89a (width @6 LE, height @8 LE)
  else if (
    buf.byteLength >= 10 &&
    buf[0] === 0x47 &&
    buf[1] === 0x49 &&
    buf[2] === 0x46 &&
    buf[3] === 0x38 &&
    (buf[4] === 0x37 || buf[4] === 0x39) &&
    buf[5] === 0x61
  ) {
    header = {
      format: 'gif',
      width: view.getUint16(6, true),
      height: view.getUint16(8, true),
    };
  }
  // 3. BMP: 'BM' + DIB header (width @18 LE, signed height @22 LE)
  else if (buf.byteLength >= 26 && buf[0] === 0x42 && buf[1] === 0x4d) {
    const width = Math.abs(view.getInt32(18, true));
    const height = Math.abs(view.getInt32(22, true));
    header = { format: 'bmp', width, height };
  }
  // 4. WebP: 'RIFF' + size + 'WEBP' + VP8 / VP8L / VP8X chunk
  else if (
    buf.byteLength >= 30 &&
    buf[0] === 0x52 &&
    buf[1] === 0x49 &&
    buf[2] === 0x46 &&
    buf[3] === 0x46 &&
    buf[8] === 0x57 &&
    buf[9] === 0x45 &&
    buf[10] === 0x42 &&
    buf[11] === 0x50
  ) {
    const chunk = String.fromCharCode(buf[12], buf[13], buf[14], buf[15]);
    if (chunk === 'VP8X') {
      const width = 1 + (buf[24] | (buf[25] << 8) | (buf[26] << 16));
      const height = 1 + (buf[27] | (buf[28] << 8) | (buf[29] << 16));
      header = { format: 'webp', width, height };
    } else if (chunk === 'VP8L' && buf[20] === 0x2f) {
      const bits = view.getUint32(21, true);
      const width = 1 + (bits & 0x3fff);
      const height = 1 + ((bits >> 14) & 0x3fff);
      header = { format: 'webp', width, height };
    } else if (chunk === 'VP8 ' && buf[23] === 0x9d && buf[24] === 0x01 && buf[25] === 0x2a) {
      const width = view.getUint16(26, true) & 0x3fff;
      const height = view.getUint16(28, true) & 0x3fff;
      header = { format: 'webp', width, height };
    } else {
      throw new ImageAssetError('corruptHeader', 'Unsupported or corrupted WebP header.');
    }
  }
  // 5. JPEG: FF D8 ... scan markers to SOF0/1/2/3/5/6/7/9/10/11/13/14/15
  else if (buf.byteLength >= 4 && buf[0] === 0xff && buf[1] === 0xd8) {
    let offset = 2;
    while (offset + 4 <= buf.byteLength) {
      if (buf[offset] !== 0xff) {
        offset += 1;
        continue;
      }
      while (offset < buf.byteLength && buf[offset] === 0xff) offset += 1;
      if (offset >= buf.byteLength) break;
      const marker = buf[offset++];
      // Standalone markers without length
      if (marker === 0x01 || (marker >= 0xd0 && marker <= 0xd9)) {
        if (marker === 0xd9) break; // EOI
        continue;
      }
      if (offset + 2 > buf.byteLength) break;
      const segmentLen = view.getUint16(offset, false);
      if (segmentLen < 2 || offset + segmentLen > buf.byteLength) break;

      const isSof =
        (marker >= 0xc0 && marker <= 0xc3) ||
        (marker >= 0xc5 && marker <= 0xc7) ||
        (marker >= 0xc9 && marker <= 0xcb) ||
        (marker >= 0xcd && marker <= 0xcf);
      if (isSof && segmentLen >= 7) {
        const height = view.getUint16(offset + 3, false);
        const width = view.getUint16(offset + 5, false);
        header = { format: 'jpeg', width, height };
        break;
      }
      offset += segmentLen;
    }
    if (!header) {
      throw new ImageAssetError('corruptHeader', 'JPEG image is missing a valid Start-of-Frame header.');
    }
  } else {
    throw new ImageAssetError(
      'unsupportedFormat',
      'Unsupported image format. Please choose a PNG, JPEG, WebP, GIF, or BMP image.'
    );
  }

  if (header.width <= 0 || header.height <= 0) {
    throw new ImageAssetError('corruptHeader', 'Image has zero width or height.');
  }
  if (header.width > MAX_IMAGE_DIMENSION || header.height > MAX_IMAGE_DIMENSION) {
    throw new ImageAssetError(
      'dimensionsTooLarge',
      `Image dimensions (${header.width}×${header.height}) exceed the ${MAX_IMAGE_DIMENSION} px limit.`
    );
  }
  if (header.width * header.height > MAX_IMAGE_TOTAL_PIXELS) {
    throw new ImageAssetError(
      'pixelBomb',
      `Image exceeds the ${MAX_IMAGE_TOTAL_PIXELS / 1_000_000} MP safety limit.`
    );
  }

  return header;
}

/**
 * Injectable PNG re-encoder strips EXIF/GPS/XMP and downscales proportionally to `<= maxDimension`.
 * Defaults to Electron's built-in `nativeImage` in runtime; tests can pass a pure re-encoder without Electron.
 */
export type ImagePngSanitizer = (rawBytes: Buffer, header: ParsedImageHeader, maxDimension: number) => Buffer;

export function createElectronNativeImageSanitizer(): ImagePngSanitizer {
  return (rawBytes, _header, maxDimension) => {
    // Dynamic require keeps this module importable in pure Node Vitest suites without Electron runtime.
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    const electron = require('electron') as typeof import('electron');
    const img = electron.nativeImage.createFromBuffer(rawBytes);
    if (img.isEmpty()) {
      throw new ImageAssetError('decodeFailed', 'Could not decode image pixels.');
    }
    const { width, height } = img.getSize();
    if (width <= 0 || height <= 0) {
      throw new ImageAssetError('decodeFailed', 'Decoded image has zero size.');
    }
    let output = img;
    if (width > maxDimension || height > maxDimension) {
      const scale = maxDimension / Math.max(width, height);
      output = img.resize({
        width: Math.max(1, Math.round(width * scale)),
        height: Math.max(1, Math.round(height * scale)),
        quality: 'best',
      });
    }
    const png = output.toPNG();
    if (png.byteLength === 0) {
      throw new ImageAssetError('decodeFailed', 'Failed to re-encode image to PNG.');
    }
    return png;
  };
}

/** Pure Node fallback sanitizer for unit tests when Electron's nativeImage is absent (accepts valid PNG passthrough). */
export const testPassthroughPngSanitizer: ImagePngSanitizer = (rawBytes, header) => {
  if (header.format !== 'png') {
    throw new ImageAssetError('decodeFailed', 'Test sanitizer requires Electron nativeImage for non-PNG re-encoding.');
  }
  return Buffer.from(rawBytes);
};

interface CacheEntry {
  dataUrl: string;
  byteSize: number;
}

export function sanitizeVaultExtension(raw?: string | null): string {
  if (!raw) return 'bin';
  const cleaned = raw.trim().toLowerCase().replace(/[^a-z0-9]/g, '');
  if (!cleaned || cleaned.length > 16) return 'bin';
  return cleaned;
}

export class ImageAssetStore {
  public readonly assetsDirectory: string;
  public readonly vaultDirectory: string;
  private readonly sanitizer: ImagePngSanitizer;
  private readonly cache = new Map<string, CacheEntry>();
  private cacheBytes = 0;

  constructor(baseDirectory: string, sanitizer?: ImagePngSanitizer) {
    this.assetsDirectory = path.join(baseDirectory, 'assets');
    this.vaultDirectory = path.join(baseDirectory, 'vault');
    fs.mkdirSync(this.assetsDirectory, { recursive: true, mode: 0o700 });
    this.sanitizer = sanitizer ?? this.resolveDefaultSanitizer();
  }

  private resolveDefaultSanitizer(): ImagePngSanitizer {
    if (process.versions.electron) {
      return createElectronNativeImageSanitizer();
    }
    return testPassthroughPngSanitizer;
  }

  public assetPath(assetId: string): string | null {
    if (!isValidAssetId(assetId)) return null;
    return path.join(this.assetsDirectory, `${assetId}.png`);
  }

  /** Returns true only when `assetId` is a valid SHA-256 hex ID AND its sanitized PNG file exists on disk. */
  public hasAsset(assetId: string): boolean {
    const p = this.assetPath(assetId);
    return Boolean(p && fs.existsSync(p));
  }

  public readAssetBytes(assetId: string): Buffer | null {
    const p = this.assetPath(assetId);
    if (!p || !fs.existsSync(p)) return null;
    try {
      return fs.readFileSync(p);
    } catch {
      return null;
    }
  }

  /** Returns the byte size of an existing sanitized PNG asset without reading its contents into RAM. */
  public statAssetByteSize(assetId: string): number | null {
    const p = this.assetPath(assetId);
    if (!p) return null;
    try {
      const st = fs.statSync(p);
      return st.isFile() ? st.size : null;
    } catch {
      return null;
    }
  }

  /**
   * Validates header bounds -> strips metadata & downscales to `<= 1024 px` PNG -> SHA-256 content-addresses
   * atomically into `assets/<sha256>.png`.
   */
  public importImageBuffer(rawBytes: Buffer): string {
    const header = parseImageHeaderBounds(rawBytes);
    const sanitizedPng = this.sanitizer(rawBytes, header, MAX_STORED_DIMENSION);
    // Double-check sanitized output is a valid PNG
    parseImageHeaderBounds(sanitizedPng);

    const sha256 = crypto.createHash('sha256').update(sanitizedPng).digest('hex');
    const finalPath = path.join(this.assetsDirectory, `${sha256}.png`);

    if (!fs.existsSync(finalPath)) {
      this.writeFileAtomically(this.assetsDirectory, sha256, finalPath, sanitizedPng);
    }

    this.putInCache(sha256, sanitizedPng);
    return sha256;
  }

  /**
   * Stores already-normalized PNG bytes downloaded from Cloud Sync after verifying PNG header bounds
   * and exact SHA-256 content match against `expectedAssetId`.
   */
  public storeVerifiedAsset(expectedAssetId: string, pngBytes: Buffer): boolean {
    if (!isValidAssetId(expectedAssetId)) return false;
    try {
      const header = parseImageHeaderBounds(pngBytes);
      if (header.format !== 'png') return false;
    } catch {
      return false;
    }
    const actualHash = crypto.createHash('sha256').update(pngBytes).digest('hex');
    if (actualHash !== expectedAssetId) return false;

    const finalPath = path.join(this.assetsDirectory, `${expectedAssetId}.png`);
    if (!fs.existsSync(finalPath)) {
      this.writeFileAtomically(this.assetsDirectory, expectedAssetId, finalPath, pngBytes);
    }
    this.putInCache(expectedAssetId, pngBytes);
    return true;
  }

  /** Atomically writes `data` via temp file + `fsync` + `rename` inside `dir`. */
  private writeFileAtomically(dir: string, prefix: string, finalPath: string, data: Buffer): void {
    const tmpPath = path.join(dir, `${prefix}.${process.pid}.${crypto.randomBytes(4).toString('hex')}.tmp`);
    let fd: number | null = null;
    try {
      fd = fs.openSync(tmpPath, 'w', 0o600);
      fs.writeFileSync(fd, data);
      fs.fsyncSync(fd);
      fs.closeSync(fd);
      fd = null;
      fs.renameSync(tmpPath, finalPath);
    } catch (err) {
      if (fd !== null) {
        try {
          fs.closeSync(fd);
        } catch {
          // ignore
        }
      }
      try {
        if (fs.existsSync(tmpPath)) fs.unlinkSync(tmpPath);
      } catch {
        // ignore
      }
      throw err;
    }
  }

  public importImageFile(filePath: string): string {
    const stat = fs.statSync(filePath);
    if (!stat.isFile()) {
      throw new ImageAssetError('unsupportedFormat', 'Selected path is not a regular file.');
    }
    if (stat.size > MAX_IMAGE_INPUT_BYTES) {
      throw new ImageAssetError('fileTooLarge', 'Image exceeds the 25 MB safety limit.');
    }
    const raw = fs.readFileSync(filePath);
    return this.importImageBuffer(raw);
  }

  public getDataUrl(assetId: string): string | null {
    if (!isValidAssetId(assetId)) return null;
    const cached = this.cache.get(assetId);
    if (cached) {
      // LRU refresh
      this.cache.delete(assetId);
      this.cache.set(assetId, cached);
      return cached.dataUrl;
    }
    const bytes = this.readAssetBytes(assetId);
    if (!bytes || bytes.byteLength === 0) return null;
    return this.putInCache(assetId, bytes);
  }

  public vaultAssetPath(sha256: string, fileExt: string): string | null {
    const normalized = sha256.trim().toLowerCase();
    if (!isValidAssetId(normalized)) return null;
    const ext = sanitizeVaultExtension(fileExt);
    return path.join(this.vaultDirectory, `${normalized}.${ext}`);
  }

  public findVaultAssetPath(sha256: string, preferredExt?: string): string | null {
    const normalized = sha256.trim().toLowerCase();
    if (!isValidAssetId(normalized)) return null;
    if (preferredExt) {
      const direct = this.vaultAssetPath(normalized, preferredExt);
      if (direct && fs.existsSync(direct)) return direct;
    }
    if (!fs.existsSync(this.vaultDirectory)) return null;
    for (const entry of fs.readdirSync(this.vaultDirectory)) {
      const dot = entry.lastIndexOf('.');
      const stem = dot > 0 ? entry.slice(0, dot) : entry;
      if (stem === normalized) return path.join(this.vaultDirectory, entry);
    }
    return null;
  }

  public async findVaultAssetPathAsync(sha256: string, preferredExt?: string): Promise<string | null> {
    const normalized = sha256.trim().toLowerCase();
    if (!isValidAssetId(normalized)) return null;
    if (preferredExt) {
      const direct = this.vaultAssetPath(normalized, preferredExt);
      if (direct) {
        try {
          await fs.promises.access(direct);
          return direct;
        } catch {
          // Fall through to directory scan
        }
      }
    }
    try {
      const entries = await fs.promises.readdir(this.vaultDirectory);
      for (const entry of entries) {
        const dot = entry.lastIndexOf('.');
        const stem = dot > 0 ? entry.slice(0, dot) : entry;
        if (stem === normalized) return path.join(this.vaultDirectory, entry);
      }
    } catch {
      return null;
    }
    return null;
  }

  public importVaultBuffer(data: Buffer, fileExt: string): string {
    if (data.byteLength === 0) {
      throw new ImageAssetError('unsupportedFormat', 'File is empty.');
    }
    if (data.byteLength > MAX_VAULT_FILE_BYTES) {
      throw new ImageAssetError('fileTooLarge', 'File exceeds the 25 MB Managed Vault limit.');
    }
    const sha256 = crypto.createHash('sha256').update(data).digest('hex');
    const ext = sanitizeVaultExtension(fileExt);
    fs.mkdirSync(this.vaultDirectory, { recursive: true, mode: 0o700 });
    const finalPath = path.join(this.vaultDirectory, `${sha256}.${ext}`);
    if (!fs.existsSync(finalPath)) {
      this.writeFileAtomically(this.vaultDirectory, sha256, finalPath, data);
    }
    return sha256;
  }

  /** Returns byte size and sanitized extension of a Managed Vault asset without reading it into RAM. */
  public statVaultAsset(sha256: string, preferredExt?: string): { byteSize: number; fileExt: string } | null {
    const filePath = this.findVaultAssetPath(sha256, preferredExt);
    if (!filePath) return null;
    try {
      const st = fs.statSync(filePath);
      if (!st.isFile()) return null;
      const ext = sanitizeVaultExtension(path.extname(filePath).replace(/^\./, ''));
      return { byteSize: st.size, fileExt: ext };
    } catch {
      return null;
    }
  }

  /**
   * Stages a Managed Vault blob under a temporary directory with its human-readable `displayName`
   * (using hard-link with copy fallback) so dragging out of a File Board into Slack/VS Code/Explorer
   * drops `"Spec.pdf"` instead of `"<sha256>.pdf"`.
   */
  public stageVaultFileForOutwardDrag(sourcePath: string, displayName: string, batchDir?: string): {
    stagedPath: string;
    tempDir: string;
  } {
    const dir = batchDir ?? fs.mkdtempSync(path.join(os.tmpdir(), 'summon-drag-'));
    const rawBase = path.basename(displayName || path.basename(sourcePath));
    const safeName =
      rawBase
        .replace(/[<>:"/\\|?*\x00-\x1f]/g, '_')
        .replace(/^\.+$/, 'file')
        .slice(0, 160) || path.basename(sourcePath);
    let candidate = path.join(dir, safeName);
    if (fs.existsSync(candidate)) {
      const ext = path.extname(safeName);
      const stem = ext ? safeName.slice(0, -ext.length) : safeName;
      let idx = 2;
      while (fs.existsSync(candidate)) {
        candidate = path.join(dir, `${stem} (${idx})${ext}`);
        idx += 1;
      }
    }
    try {
      fs.linkSync(sourcePath, candidate);
    } catch {
      fs.copyFileSync(sourcePath, candidate);
    }
    return { stagedPath: candidate, tempDir: dir };
  }

  /** Reads a Managed Vault asset from disk along with its sanitized file extension. */
  public readVaultAssetBytes(sha256: string, preferredExt?: string): { bytes: Buffer; fileExt: string } | null {
    const filePath = this.findVaultAssetPath(sha256, preferredExt);
    if (!filePath || !fs.existsSync(filePath)) return null;
    try {
      const bytes = fs.readFileSync(filePath);
      const ext = sanitizeVaultExtension(path.extname(filePath).replace(/^\./, ''));
      return { bytes, fileExt: ext };
    } catch {
      return null;
    }
  }

  /**
   * Stores arbitrary Managed Vault bytes downloaded from Cloud Sync after verifying byte-size limit
   * and exact SHA-256 content match against `expectedSha256`.
   */
  public storeVerifiedVaultAsset(expectedSha256: string, fileExt: string, rawBytes: Buffer): boolean {
    const normalized = expectedSha256.trim().toLowerCase();
    if (!isValidAssetId(normalized)) return false;
    if (rawBytes.byteLength === 0 || rawBytes.byteLength > MAX_VAULT_FILE_BYTES) return false;
    const actualHash = crypto.createHash('sha256').update(rawBytes).digest('hex');
    if (actualHash !== normalized) return false;

    const ext = sanitizeVaultExtension(fileExt);
    fs.mkdirSync(this.vaultDirectory, { recursive: true, mode: 0o700 });
    const finalPath = path.join(this.vaultDirectory, `${normalized}.${ext}`);
    if (!fs.existsSync(finalPath)) {
      this.writeFileAtomically(this.vaultDirectory, normalized, finalPath, rawBytes);
    }
    return true;
  }

  /** Removes any `assets/<sha256>.png` and `vault/<sha256>.<ext>` files no longer referenced by any card, revision, trash, or outbox. */
  public pruneUnusedAssets(referencedAssetIds: ReadonlySet<string>): number {
    let removed = 0;
    if (fs.existsSync(this.assetsDirectory)) {
      for (const entry of fs.readdirSync(this.assetsDirectory)) {
        if (!entry.endsWith('.png')) continue;
        const assetId = entry.slice(0, -4);
        if (!isValidAssetId(assetId)) continue;
        if (!referencedAssetIds.has(assetId)) {
          try {
            fs.unlinkSync(path.join(this.assetsDirectory, entry));
            const cached = this.cache.get(assetId);
            if (cached) {
              this.cacheBytes -= cached.byteSize;
              this.cache.delete(assetId);
            }
            removed += 1;
          } catch {
            // Ignore locked/already removed file
          }
        }
      }
    }
    if (fs.existsSync(this.vaultDirectory)) {
      for (const entry of fs.readdirSync(this.vaultDirectory)) {
        const dot = entry.lastIndexOf('.');
        const assetId = dot > 0 ? entry.slice(0, dot) : entry;
        if (!isValidAssetId(assetId)) continue;
        if (!referencedAssetIds.has(assetId)) {
          try {
            fs.unlinkSync(path.join(this.vaultDirectory, entry));
            removed += 1;
          } catch {
            // Ignore locked/already removed file
          }
        }
      }
    }
    return removed;
  }

  private putInCache(assetId: string, pngBytes: Buffer): string {
    const dataUrl = `data:image/png;base64,${pngBytes.toString('base64')}`;
    const byteSize = dataUrl.length * 2;
    const existing = this.cache.get(assetId);
    if (existing) {
      this.cacheBytes -= existing.byteSize;
      this.cache.delete(assetId);
    }
    this.cache.set(assetId, { dataUrl, byteSize });
    this.cacheBytes += byteSize;

    while (
      this.cache.size > MAX_THUMBNAIL_CACHE_ENTRIES ||
      (this.cacheBytes > MAX_THUMBNAIL_CACHE_BYTES && this.cache.size > 1)
    ) {
      const oldestKey = this.cache.keys().next().value;
      if (!oldestKey) break;
      const oldest = this.cache.get(oldestKey);
      this.cache.delete(oldestKey);
      if (oldest) this.cacheBytes -= oldest.byteSize;
    }
    return dataUrl;
  }
}

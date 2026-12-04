// Atomic dual-file persistence (`store.json` + `.bak` and `local.json`) mirroring CanvasStorePersistence.swift.
// Uses one shared atomic JSON writer (temp -> fsync -> optional .bak -> rename) and a serial async write queue.

import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {
  CURRENT_SCHEMA_VERSION,
  Card,
  LocalDeviceSettings,
  PortableStoreSnapshot,
  Profile,
  SpatialZone,
  createDefaultLocalDeviceSettings,
  createFirstLaunchSnapshot,
  decodeCard,
  decodeLocalDeviceSettings,
  decodePortableSettings,
  decodeProfile,
  decodeSpatialZone,
  seedLocalFromLegacyStoreRaw,
  serializeLocalDeviceSettings,
  serializePortableStoreSnapshot,
  stringifySortedJson,
} from '../../shared/types';

export interface LoadedWorkspaceResult {
  portable: PortableStoreSnapshot;
  local: LocalDeviceSettings;
  status: 'fresh' | 'loaded' | 'recoveredFromBackup' | 'resetDueToCorruption';
  notice: string | null;
  seededLocalFromLegacy: boolean;
}

export function resolveDefaultStorageDirectory(): string {
  if (process.platform === 'win32') {
    const localAppData = process.env.LOCALAPPDATA || path.join(os.homedir(), 'AppData', 'Local');
    return path.join(localAppData, 'Summon');
  }
  if (process.platform === 'darwin') {
    return path.join(os.homedir(), 'Library', 'Application Support', 'Summon-WindowsDev');
  }
  const xdg = process.env.XDG_DATA_HOME || path.join(os.homedir(), '.local', 'share');
  return path.join(xdg, 'Summon');
}

const DEFAULT_SAVE_DEBOUNCE_MS = 250;

function encodeJsonPayload(value: unknown, options: { pretty?: boolean; sortKeys?: boolean }): string {
  if (options.sortKeys) {
    return stringifySortedJson(value, options.pretty ?? false);
  }
  return JSON.stringify(value, null, options.pretty ? 2 : undefined);
}

/**
 * Shared crash-safe synchronous atomic JSON writer reserved for startup recovery, pre-import backup,
 * and `before-quit` orderly flush.
 * Performs: write to unique sibling `.tmp` (0600) -> `fsyncSync` -> optional `.bak` copy -> atomic `renameSync`.
 */
export function writeAtomicJsonSync(
  targetPath: string,
  value: unknown,
  options: { keepBackup?: boolean; pretty?: boolean; sortKeys?: boolean } = {}
): void {
  const dir = path.dirname(targetPath);
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 });

  const json = encodeJsonPayload(value, options);
  const tmpName = `${path.basename(targetPath)}.${process.pid}.${crypto.randomBytes(6).toString('hex')}.tmp`;
  const tmpPath = path.join(dir, tmpName);

  let fd: number | null = null;
  try {
    fd = fs.openSync(tmpPath, 'w', 0o600);
    fs.writeFileSync(fd, json, 'utf8');
    fs.fsyncSync(fd);
    fs.closeSync(fd);
    fd = null;

    if (options.keepBackup && fs.existsSync(targetPath)) {
      const bakPath = `${targetPath}.bak`;
      try {
        fs.copyFileSync(targetPath, bakPath);
      } catch {
        // Backup copy failure should not prevent committing validated temp file
      }
    }

    // On Windows NTFS, renameSync overwrites existing targets atomically in Node 22 via MoveFileExW(MOVEFILE_REPLACE_EXISTING)
    fs.renameSync(tmpPath, targetPath);
  } catch (err) {
    if (fd !== null) {
      try {
        fs.closeSync(fd);
      } catch {
        // Ignore close error during cleanup
      }
    }
    try {
      if (fs.existsSync(tmpPath)) fs.unlinkSync(tmpPath);
    } catch {
      // Ignore cleanup error
    }
    throw err;
  }
}

/**
 * Non-blocking crash-safe atomic text writer using `fs.promises` (`open` -> `writeFile` -> `sync` ->
 * optional `.bak` copy -> `rename`) so interactive autosaves and `.summon.json` exports never stall the Main event loop.
 */
export async function writeAtomicTextAsync(
  targetPath: string,
  text: string,
  options: { keepBackup?: boolean } = {}
): Promise<void> {
  const dir = path.dirname(targetPath);
  await fs.promises.mkdir(dir, { recursive: true, mode: 0o700 });

  const tmpName = `${path.basename(targetPath)}.${process.pid}.${crypto.randomBytes(6).toString('hex')}.tmp`;
  const tmpPath = path.join(dir, tmpName);

  let handle: fs.promises.FileHandle | null = null;
  try {
    handle = await fs.promises.open(tmpPath, 'w', 0o600);
    await handle.writeFile(text, 'utf8');
    await handle.sync();
    await handle.close();
    handle = null;

    if (options.keepBackup) {
      try {
        await fs.promises.copyFile(targetPath, `${targetPath}.bak`);
      } catch {
        // Ignore ENOENT on first write or transient backup copy errors
      }
    }

    await fs.promises.rename(tmpPath, targetPath);
  } catch (err) {
    if (handle !== null) {
      try {
        await handle.close();
      } catch {
        // Ignore close error during cleanup
      }
    }
    try {
      await fs.promises.unlink(tmpPath);
    } catch {
      // Ignore cleanup error
    }
    throw err;
  }
}

export async function writeAtomicJsonAsync(
  targetPath: string,
  value: unknown,
  options: { keepBackup?: boolean; pretty?: boolean; sortKeys?: boolean } = {}
): Promise<void> {
  const json = encodeJsonPayload(value, options);
  await writeAtomicTextAsync(targetPath, json, { keepBackup: options.keepBackup });
}

function parsePortableStoreRaw(raw: unknown): {
  snapshot: PortableStoreSnapshot;
  rawObject: Record<string, unknown>;
} | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const obj = raw as Record<string, unknown>;
  if (!Array.isArray(obj.profiles) || !Array.isArray(obj.cards)) return null;

  const schemaVersion =
    typeof obj.schemaVersion === 'number' && Number.isFinite(obj.schemaVersion)
      ? obj.schemaVersion
      : CURRENT_SCHEMA_VERSION;
  if (schemaVersion > CURRENT_SCHEMA_VERSION) {
    return null;
  }

  const seenProfileIds = new Set<string>();
  const profiles: Profile[] = [];
  for (const rawP of obj.profiles) {
    const p = decodeProfile(rawP);
    if (p && !seenProfileIds.has(p.id)) {
      seenProfileIds.add(p.id);
      profiles.push(p);
    }
  }
  if (profiles.length === 0) return null;

  const seenCardIds = new Set<string>();
  const cards: Card[] = [];
  for (const rawC of obj.cards) {
    const c = decodeCard(rawC);
    if (c && seenProfileIds.has(c.profileId) && !seenCardIds.has(c.id)) {
      seenCardIds.add(c.id);
      cards.push(c);
    }
  }

  const seenZoneIds = new Set<string>();
  const zones: SpatialZone[] = [];
  if (Array.isArray(obj.zones)) {
    for (const rawZ of obj.zones) {
      const z = decodeSpatialZone(rawZ);
      if (z && seenProfileIds.has(z.profileId) && !seenZoneIds.has(z.id)) {
        seenZoneIds.add(z.id);
        zones.push(z);
      }
    }
  }

  const knownRoot = new Set(['schemaVersion', 'profiles', 'zones', 'cards', 'settings', 'drafts']);
  let unknownFields: Record<string, unknown> | undefined;
  for (const key of Object.keys(obj)) {
    if (!knownRoot.has(key)) {
      if (!unknownFields) unknownFields = {};
      unknownFields[key] = obj[key];
    }
  }

  return {
    snapshot: {
      schemaVersion: CURRENT_SCHEMA_VERSION,
      profiles,
      zones,
      cards,
      settings: decodePortableSettings(obj.settings),
      ...(unknownFields ? { _unknownFields: unknownFields } : {}),
    },
    rawObject: obj,
  };
}

export class StorePersistence {
  public readonly baseDirectory: string;
  public readonly storePath: string;
  public readonly backupPath: string;
  public readonly preImportBackupPath: string;
  public readonly localPath: string;

  private writeChain: Promise<void> = Promise.resolve();
  private pendingPortable: PortableStoreSnapshot | null = null;
  private pendingLocal: LocalDeviceSettings | null = null;
  private debounceTimer: ReturnType<typeof setTimeout> | null = null;
  private pendingFlushPromise: Promise<void> | null = null;
  private resolvePendingFlush: (() => void) | null = null;
  private readonly saveDebounceMs: number;
  private onWriteError?: (message: string) => void;

  constructor(
    baseDirectory: string = resolveDefaultStorageDirectory(),
    onWriteError?: (message: string) => void,
    options?: { saveDebounceMs?: number }
  ) {
    this.baseDirectory = baseDirectory;
    this.storePath = path.join(baseDirectory, 'store.json');
    this.backupPath = path.join(baseDirectory, 'store.json.bak');
    this.preImportBackupPath = path.join(baseDirectory, 'store.pre-import.bak');
    this.localPath = path.join(baseDirectory, 'local.json');
    this.onWriteError = onWriteError;
    this.saveDebounceMs = Math.max(0, options?.saveDebounceMs ?? DEFAULT_SAVE_DEBOUNCE_MS);
    fs.mkdirSync(this.baseDirectory, { recursive: true, mode: 0o700 });
  }

  /**
   * Loads `store.json` (falling back to `store.json.bak` on corruption) and `local.json`.
   * If `local.json` is absent on an existing legacy store, seeds `local.json` automatically
   * without altering `store.json` on load.
   */
  public loadAll(): LoadedWorkspaceResult {
    const hasStore = fs.existsSync(this.storePath);
    const hasBackup = fs.existsSync(this.backupPath);

    if (!hasStore && !hasBackup) {
      const fresh = createFirstLaunchSnapshot();
      try {
        this.savePortableSync(fresh.portable);
        this.saveLocalSync(fresh.local);
      } catch {
        // Surface via health on subsequent save if read-only
      }
      return {
        portable: fresh.portable,
        local: fresh.local,
        status: 'fresh',
        notice: null,
        seededLocalFromLegacy: false,
      };
    }

    let parsed: { snapshot: PortableStoreSnapshot; rawObject: Record<string, unknown> } | null = null;
    let status: LoadedWorkspaceResult['status'] = 'loaded';
    let notice: string | null = null;

    if (hasStore) {
      parsed = this.tryReadPortableFile(this.storePath);
    }

    if (!parsed && hasBackup) {
      parsed = this.tryReadPortableFile(this.backupPath);
      if (parsed) {
        status = 'recoveredFromBackup';
        notice = 'Primary store.json was unreadable and was recovered from store.json.bak.';
        this.quarantineCorruptFile(this.storePath);
        try {
          this.savePortableSync(parsed.snapshot);
        } catch {
          // Non-fatal during recovery
        }
      }
    }

    if (!parsed) {
      // Preserve corrupt file for manual inspection; start clean
      if (hasStore) this.quarantineCorruptFile(this.storePath);
      const fresh = createFirstLaunchSnapshot();
      try {
        this.savePortableSync(fresh.portable);
        this.saveLocalSync(fresh.local);
      } catch {
        // Ignore
      }
      return {
        portable: fresh.portable,
        local: fresh.local,
        status: 'resetDueToCorruption',
        notice: 'Workspace storage was corrupted and could not be recovered. A fresh workspace was initialized.',
        seededLocalFromLegacy: false,
      };
    }

    const { local, seededFromLegacy } = this.loadOrSeedLocal(parsed.snapshot, parsed.rawObject);
    return {
      portable: parsed.snapshot,
      local,
      status,
      notice,
      seededLocalFromLegacy: seededFromLegacy,
    };
  }

  public savePortableSync(snapshot: PortableStoreSnapshot): void {
    writeAtomicJsonSync(this.storePath, serializePortableStoreSnapshot(snapshot), {
      keepBackup: true,
      pretty: false,
      sortKeys: false,
    });
  }

  public saveLocalSync(local: LocalDeviceSettings): void {
    writeAtomicJsonSync(this.localPath, serializeLocalDeviceSettings(local), {
      keepBackup: false,
      pretty: false,
      sortKeys: false,
    });
  }

  public async savePortableAsync(snapshot: PortableStoreSnapshot): Promise<void> {
    await writeAtomicJsonAsync(this.storePath, serializePortableStoreSnapshot(snapshot), {
      keepBackup: true,
      pretty: false,
      sortKeys: false,
    });
  }

  public async saveLocalAsync(local: LocalDeviceSettings): Promise<void> {
    await writeAtomicJsonAsync(this.localPath, serializeLocalDeviceSettings(local), {
      keepBackup: false,
      pretty: false,
      sortKeys: false,
    });
  }

  /**
   * Writes a single overwritten recovery snapshot (`store.pre-import.bak`) before `replaceWorkspace` import.
   * Throws on failure so the caller aborts replace cleanly without touching live data.
   */
  public writePreImportBackupSync(snapshot: PortableStoreSnapshot): void {
    writeAtomicJsonSync(this.preImportBackupPath, serializePortableStoreSnapshot(snapshot), {
      keepBackup: false,
      pretty: false,
      sortKeys: false,
    });
  }

  public hasPendingWrites(): boolean {
    return Boolean(this.pendingPortable || this.pendingLocal || this.debounceTimer);
  }

  /**
   * Coalesces rapid mutations behind a 250 ms debounce window and writes asynchronously off the Main thread
   * via a serial queue so local-only writes (profile switches) never rewrite 3,000-card `store.json`
   * and writes never interleave.
   */
  public enqueueSave(opts: { portable?: PortableStoreSnapshot; local?: LocalDeviceSettings }): Promise<void> {
    if (opts.portable) this.pendingPortable = opts.portable;
    if (opts.local) this.pendingLocal = opts.local;

    if (this.saveDebounceMs === 0) {
      return this.scheduleAsyncFlush();
    }

    if (!this.pendingFlushPromise) {
      this.pendingFlushPromise = new Promise<void>((resolve) => {
        this.resolvePendingFlush = resolve;
      });
    }

    if (this.debounceTimer) {
      clearTimeout(this.debounceTimer);
    }
    this.debounceTimer = setTimeout(() => {
      this.debounceTimer = null;
      this.triggerDebouncedFlush();
    }, this.saveDebounceMs);

    return this.pendingFlushPromise;
  }

  private triggerDebouncedFlush(): void {
    const resolve = this.resolvePendingFlush;
    this.pendingFlushPromise = null;
    this.resolvePendingFlush = null;
    void this.scheduleAsyncFlush().finally(() => {
      resolve?.();
    });
  }

  private scheduleAsyncFlush(): Promise<void> {
    this.writeChain = this.writeChain
      .then(async () => {
        const portableToWrite = this.pendingPortable;
        const localToWrite = this.pendingLocal;
        this.pendingPortable = null;
        this.pendingLocal = null;

        if (portableToWrite) {
          await this.savePortableAsync(portableToWrite);
        }
        if (localToWrite) {
          await this.saveLocalAsync(localToWrite);
        }
      })
      .catch((err) => {
        const msg = err instanceof Error ? err.message : String(err);
        this.onWriteError?.(msg);
      });

    return this.writeChain;
  }

  /**
   * Cancels any queued debounced save and writes exact authoritative snapshots immediately.
   * Used by `replaceWorkspace` import so an earlier debounced timer can never overwrite the newly committed workspace.
   */
  public commitImmediateSync(portable: PortableStoreSnapshot, local: LocalDeviceSettings): void {
    if (this.debounceTimer) {
      clearTimeout(this.debounceTimer);
      this.debounceTimer = null;
    }
    const resolve = this.resolvePendingFlush;
    this.pendingFlushPromise = null;
    this.resolvePendingFlush = null;
    this.pendingPortable = null;
    this.pendingLocal = null;

    try {
      this.savePortableSync(portable);
      this.saveLocalSync(local);
    } finally {
      resolve?.();
    }
  }

  /** Synchronous flush called during `before-quit` so the exact latest state hits disk cleanly. */
  public flushPendingSync(fallbackPortable?: PortableStoreSnapshot, fallbackLocal?: LocalDeviceSettings): void {
    if (this.debounceTimer) {
      clearTimeout(this.debounceTimer);
      this.debounceTimer = null;
    }
    const resolve = this.resolvePendingFlush;
    this.pendingFlushPromise = null;
    this.resolvePendingFlush = null;

    const portableToWrite = this.pendingPortable ?? fallbackPortable ?? null;
    const localToWrite = this.pendingLocal ?? fallbackLocal ?? null;
    this.pendingPortable = null;
    this.pendingLocal = null;

    try {
      if (portableToWrite) {
        this.savePortableSync(portableToWrite);
      }
      if (localToWrite) {
        this.saveLocalSync(localToWrite);
      }
    } finally {
      resolve?.();
    }
  }

  public async waitForIdle(): Promise<void> {
    if (this.debounceTimer) {
      clearTimeout(this.debounceTimer);
      this.debounceTimer = null;
      this.triggerDebouncedFlush();
    } else if (this.pendingPortable || this.pendingLocal) {
      this.triggerDebouncedFlush();
    }
    await this.writeChain;
  }

  private tryReadPortableFile(filePath: string): {
    snapshot: PortableStoreSnapshot;
    rawObject: Record<string, unknown>;
  } | null {
    try {
      const rawText = fs.readFileSync(filePath, 'utf8');
      if (!rawText.trim()) return null;
      const parsedJson: unknown = JSON.parse(rawText);
      return parsePortableStoreRaw(parsedJson);
    } catch {
      return null;
    }
  }

  private loadOrSeedLocal(
    portable: PortableStoreSnapshot,
    rawStoreObject: Record<string, unknown>
  ): { local: LocalDeviceSettings; seededFromLegacy: boolean } {
    if (fs.existsSync(this.localPath)) {
      try {
        const rawText = fs.readFileSync(this.localPath, 'utf8');
        const parsed: unknown = JSON.parse(rawText);
        const decoded = decodeLocalDeviceSettings(parsed);
        return { local: decoded, seededFromLegacy: false };
      } catch {
        // Silent fallback for regenerable local.json without alarming workspace recovery banners
        const fallback = createDefaultLocalDeviceSettings(portable.profiles[0]?.id ?? null);
        try {
          this.saveLocalSync(fallback);
        } catch {
          // Non-fatal
        }
        return { local: fallback, seededFromLegacy: false };
      }
    }

    // Seed local.json cleanly from pre-split legacy store.json if legacy keys exist
    const seeded = seedLocalFromLegacyStoreRaw(rawStoreObject);
    if (!seeded.lastSelectedProfileId && portable.profiles.length > 0) {
      seeded.lastSelectedProfileId = portable.profiles[0].id;
    }
    try {
      this.saveLocalSync(seeded);
    } catch {
      // Non-fatal on load
    }
    return { local: seeded, seededFromLegacy: true };
  }

  private quarantineCorruptFile(filePath: string): void {
    try {
      if (!fs.existsSync(filePath)) return;
      const stamp = new Date().toISOString().replace(/[:.]/g, '-');
      const corruptPath = `${filePath}.corrupt-${stamp}`;
      fs.copyFileSync(filePath, corruptPath);
    } catch {
      // Best-effort quarantine
    }
  }
}

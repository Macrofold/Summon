// Windows Main-Process Sync Coordinator bridging `SummonSqliteStore`, `WindowsAuthSessionManager`,
// and `https://api.getsummon.app/v1` (identical HTTP wire contract to macOS Swift & Backend TS).

import os from 'node:os';
import { WindowsSyncStatusSnapshot } from '../../shared/ipcContract';
import {
  CardRevisionRecord,
  TrashItemRecord,
  WorkspaceActivityRecord,
} from '../../shared/syncConflictResolver';
import {
  Card,
  FileBoardPayload,
  decodeCard,
  decodeCustomTheme,
  decodeProfile,
  decodeSpatialZone,
  isValidAssetId,
  newUpperUUID,
} from '../../shared/types';
import type { ImageAssetStore } from '../persistence/imageAssetStore';
import { WindowsAuthSessionManager } from './authSession';
import { LocalSyncDeviceMetadata, SummonSqliteStore } from './sqliteStore';

export type { WindowsSyncStatusSnapshot };

export class WindowsSyncCoordinator {
  public readonly sqlite: SummonSqliteStore;
  public readonly auth: WindowsAuthSessionManager;
  private readonly apiBaseUrl: string;
  private readonly appVersion: string;
  private readonly fetchImpl: typeof fetch;
  private readonly imageStore?: ImageAssetStore;
  private readonly onRemoteChangesApplied?: () => void;
  private readonly onStatusChanged?: (status: WindowsSyncStatusSnapshot) => void;
  private status: WindowsSyncStatusSnapshot;
  private cachedMeta: LocalSyncDeviceMetadata;
  private activeSyncPromise: Promise<WindowsSyncStatusSnapshot> | null = null;
  private debounceTimer: NodeJS.Timeout | null = null;
  private lastOverlaySyncAtMs = 0;
  private readonly pendingMissingDownloads = new Map<
    string,
    { sha256: string; kind: 'image' | 'vault'; fileExt: string }
  >();
  private pendingCheckoutInBrowser = false;
  private authEpoch = 0;
  private activeAbortController: AbortController | null = null;

  private parseOptionalTimestampMs(raw: unknown): number | null {
    if (typeof raw !== 'string' || !raw.trim()) return null;
    const ms = Date.parse(raw);
    return Number.isFinite(ms) ? ms : null;
  }

  private getCurrentAbortSignal(): AbortSignal {
    if (!this.activeAbortController || this.activeAbortController.signal.aborted) {
      this.activeAbortController = new AbortController();
    }
    return this.activeAbortController.signal;
  }

  private createTimedFetchSignal(timeoutMs: number): { signal: AbortSignal; cleanup: () => void } {
    const controller = new AbortController();
    const sessionSignal = this.getCurrentAbortSignal();
    const onSessionAbort = () => controller.abort();
    if (sessionSignal.aborted) {
      controller.abort();
    } else {
      sessionSignal.addEventListener('abort', onSessionAbort, { once: true });
    }
    const timer = setTimeout(() => controller.abort(), timeoutMs);
    timer.unref?.();
    return {
      signal: controller.signal,
      cleanup: () => {
        clearTimeout(timer);
        sessionSignal.removeEventListener('abort', onSessionAbort);
      },
    };
  }

  constructor(opts: {
    sqlite: SummonSqliteStore;
    auth: WindowsAuthSessionManager;
    imageStore?: ImageAssetStore;
    apiBaseUrl?: string;
    appVersion?: string;
    fetchImpl?: typeof fetch;
    onRemoteChangesApplied?: () => void;
    onStatusChanged?: (status: WindowsSyncStatusSnapshot) => void;
  }) {
    this.sqlite = opts.sqlite;
    this.auth = opts.auth;
    this.imageStore = opts.imageStore;
    this.apiBaseUrl = (opts.apiBaseUrl ?? process.env.SUMMON_API_BASE_URL ?? 'https://api.getsummon.app/v1').replace(/\/$/, '');
    this.appVersion = opts.appVersion ?? '1.5.0';
    this.fetchImpl = opts.fetchImpl ?? fetch;
    this.onRemoteChangesApplied = opts.onRemoteChangesApplied;
    this.onStatusChanged = opts.onStatusChanged;

    const meta = this.sqlite.getSyncMetadata();
    this.cachedMeta = { ...meta };
    const hasSession = Boolean(this.auth.loadSession());
    const cloudSyncActive = this.computeHasCloudSync(meta);
    const localProActive = meta.cachedProUnlocked || cloudSyncActive;
    const tier: WindowsSyncStatusSnapshot['tier'] = cloudSyncActive
      ? 'cloud_sync'
      : localProActive
        ? 'pro'
        : 'free';

    this.status = {
      accountState: !hasSession
        ? 'signedOut'
        : cloudSyncActive
          ? 'activeCloudSync'
          : localProActive
            ? 'localProOnly'
            : 'freeOrLapsed',
      email: null,
      displayName: null,
      tier,
      hasLocalPro: localProActive,
      hasCloudSync: cloudSyncActive,
      proUnlockedPermanently: meta.cachedProUnlocked,
      entitlementSource: meta.cachedEntitlementSource,
      entitlementStatus: meta.cachedEntitlementStatus,
      billingInterval: meta.cachedBillingInterval,
      cancelAtPeriodEnd: meta.cachedCancelAtPeriodEnd,
      currentPeriodEnd: meta.cachedPeriodEndMs ? new Date(meta.cachedPeriodEndMs).toISOString() : null,
      cloudArchiveUntil: meta.cachedArchiveUntilMs ? new Date(meta.cachedArchiveUntilMs).toISOString() : null,
      syncLine: !hasSession
        ? 'Signed out'
        : cloudSyncActive
          ? 'Ready to sync'
          : localProActive
            ? 'Summon Pro unlocked locally (Cloud Sync off)'
            : 'Summon Free (Cloud Sync off)',
      syncActiveAppearance: meta.syncActiveAppearance,
      storageBytesUsed: 0,
      storageBytesLimit: 2 * 1024 * 1024 * 1024,
      devices: [],
      errorMessage: null,
    };
  }

  private persistSyncMetadata(meta: LocalSyncDeviceMetadata): void {
    this.sqlite.updateSyncMetadata(meta);
    this.cachedMeta = { ...meta };
  }

  private computeHasCloudSync(meta: LocalSyncDeviceMetadata): boolean {
    if (meta.cachedEntitlementSource !== 'stripe' && meta.cachedEntitlementSource !== 'apple_iap') {
      return false;
    }
    if (meta.cachedEntitlementStatus !== 'active' && meta.cachedEntitlementStatus !== 'grace_period') {
      return false;
    }
    if (meta.cachedPeriodEndMs !== null && meta.cachedPeriodEndMs <= Date.now()) {
      return false;
    }
    return true;
  }

  /** O(1) RAM check: true when unlimited local workspaces/cards and 500 local revisions are active ($29 Pro OR Cloud Sync). */
  public hasLocalPro(): boolean {
    return this.cachedMeta.cachedProUnlocked || this.computeHasCloudSync(this.cachedMeta);
  }

  /** O(1) RAM check: true only when an active or grace-period Cloud Sync subscription is present. */
  public hasCloudSync(): boolean {
    return this.computeHasCloudSync(this.cachedMeta);
  }

  /** O(1) RAM check: true when signed in AND actively subscribed to Cloud Sync (strictly orthogonal to $29 local Pro). */
  public isSignedInAndCloudSync(): boolean {
    return Boolean(this.auth.loadSession()) && this.hasCloudSync();
  }

  public get hasPendingCheckoutInBrowser(): boolean {
    return this.pendingCheckoutInBrowser;
  }

  public markPendingCheckoutInBrowser(): void {
    this.pendingCheckoutInBrowser = true;
  }

  /** Guarded focus refresh: ONLY calls `/v1/me` after user launched external checkout in browser. */
  public async refreshEntitlementOnFocusIfPendingCheckout(): Promise<WindowsSyncStatusSnapshot | null> {
    if (!this.pendingCheckoutInBrowser) return null;
    this.pendingCheckoutInBrowser = false;
    if (!this.auth.loadSession()) return null;
    const wasLocalPro = this.hasLocalPro();
    const wasCloudSync = this.hasCloudSync();
    const refreshed = await this.bootstrapAndSync();
    if (!wasCloudSync && refreshed.hasCloudSync) {
      this.status.syncLine = 'Summon Cloud Sync active';
      return this.emitStatus();
    }
    if (!wasLocalPro && refreshed.proUnlockedPermanently) {
      this.status.syncLine = 'Summon Pro unlocked permanently';
      return this.emitStatus();
    }
    return refreshed;
  }

  /** Handles `summon://auth/verified` and `summon://billing/refresh` deep links (Signed-In + Guest). */
  public async handleDeepLinkUrl(
    urlString: string,
    opts?: { openSettings?: (tab?: 'account') => void; revealApp?: () => void }
  ): Promise<WindowsSyncStatusSnapshot | null> {
    let parsed: URL;
    try {
      parsed = new URL(urlString);
    } catch {
      return null;
    }
    if (parsed.protocol !== 'summon:') return null;
    const host = parsed.hostname.toLowerCase();
    const pathname = parsed.pathname.toLowerCase();

    if (host === 'auth' && pathname.includes('verified')) {
      if (!this.auth.loadSession()) return null;
      return this.bootstrapAndSync();
    }

    if (host === 'billing' && pathname.includes('refresh')) {
      this.pendingCheckoutInBrowser = false;
      if (this.auth.loadSession()) {
        opts?.revealApp?.();
        const refreshed = await this.bootstrapAndSync();
        if (refreshed.hasCloudSync) {
          this.status.syncLine = 'Summon Cloud Sync active';
        } else if (refreshed.proUnlockedPermanently) {
          this.status.syncLine = 'Summon Pro unlocked permanently';
        }
        return this.emitStatus();
      }
      opts?.openSettings?.('account');
      return this.signIn();
    }
    return null;
  }

  public async resendVerificationEmail(): Promise<{ ok: boolean; error?: string }> {
    try {
      const token = await this.auth.validAccessToken();
      const meta = this.sqlite.getSyncMetadata();
      await this.apiFetch('/account/resend-verification', { method: 'POST', body: '{}' }, token, meta.deviceId);
      return { ok: true };
    } catch (err) {
      return { ok: false, error: err instanceof Error ? err.message : String(err) };
    }
  }

  /** Permanent cloud account deletion (Guideline 5.1.1(v) parity) keeping all local workspaces untouched. */
  public async deleteAccount(): Promise<{ ok: boolean; status: WindowsSyncStatusSnapshot; error?: string }> {
    try {
      // Require fresh interactive authentication so backend `requireRecentAuth` (`auth_time <= 15m`) passes.
      const freshSession = await this.auth.signInWithSystemBrowser({ forceFreshAuth: true });
      const meta = this.sqlite.getSyncMetadata();
      await this.apiFetch(
        '/account',
        {
          method: 'DELETE',
          body: JSON.stringify({ confirm: 'DELETE' }),
        },
        freshSession.accessToken,
        meta.deviceId
      );
      this.sqlite.runInTransaction(() => {
        this.sqlite.clearAllOutbox();
        this.sqlite.resetAllSyncRevisionsToZero();
        meta.deviceId = newUpperUUID();
        meta.ownerUserId = null;
        meta.syncCursor = 0;
        meta.lastSyncedAtMs = null;
        meta.cachedTier = 'free';
        meta.cachedProUnlocked = false;
        meta.cachedEntitlementStatus = 'inactive';
        meta.cachedEntitlementSource = 'none';
        meta.cachedBillingInterval = null;
        meta.cachedCancelAtPeriodEnd = false;
        meta.cachedPeriodEndMs = null;
        meta.cachedArchiveUntilMs = null;
        this.persistSyncMetadata(meta);
      });
      this.pendingMissingDownloads.clear();
      const nextStatus = this.signOut();
      return { ok: true, status: nextStatus };
    } catch (err) {
      return {
        ok: false,
        status: this.getStatus(),
        error: err instanceof Error ? err.message : String(err),
      };
    }
  }

  public getStatus(): WindowsSyncStatusSnapshot {
    return { ...this.status, devices: [...this.status.devices] };
  }

  public scheduleDebouncedSync(delayMs = 2_000): void {
    if (!this.isSignedInAndCloudSync()) return;
    if (this.debounceTimer) {
      clearTimeout(this.debounceTimer);
    }
    this.debounceTimer = setTimeout(() => {
      this.debounceTimer = null;
      if (this.isSignedInAndCloudSync()) {
        void this.syncNow();
      }
    }, delayMs);
    this.debounceTimer.unref?.();
  }

  public triggerOverlayShownSync(minIntervalMs = 10_000): void {
    if (!this.isSignedInAndCloudSync()) return;
    const now = Date.now();
    if (now - this.lastOverlaySyncAtMs < minIntervalMs) return;
    this.lastOverlaySyncAtMs = now;
    void this.syncNow();
  }

  public dispose(): void {
    this.authEpoch += 1;
    if (this.activeAbortController) {
      this.activeAbortController.abort();
      this.activeAbortController = null;
    }
    this.auth.cancelPendingSignIn();
    if (this.debounceTimer) {
      clearTimeout(this.debounceTimer);
      this.debounceTimer = null;
    }
  }

  public cancelSignIn(): void {
    this.auth.cancelPendingSignIn();
  }

  private emitStatus(): WindowsSyncStatusSnapshot {
    const snap = this.getStatus();
    this.onStatusChanged?.(snap);
    return snap;
  }

  public setSyncActiveAppearance(enabled: boolean): WindowsSyncStatusSnapshot {
    const meta = this.sqlite.getSyncMetadata();
    meta.syncActiveAppearance = enabled;
    this.persistSyncMetadata(meta);
    this.status.syncActiveAppearance = enabled;
    return this.emitStatus();
  }

  public async signIn(): Promise<WindowsSyncStatusSnapshot> {
    this.status.errorMessage = null;
    try {
      await this.auth.signInWithSystemBrowser();
      return await this.bootstrapAndSync();
    } catch (err) {
      this.status.errorMessage = err instanceof Error ? err.message : String(err);
      return this.emitStatus();
    }
  }

  public signOut(): WindowsSyncStatusSnapshot {
    this.dispose();
    this.pendingCheckoutInBrowser = false;
    this.auth.clearSession();
    this.pendingMissingDownloads.clear();
    // Clear cached Pro/Cloud Sync entitlement on Sign Out while keeping all local workspaces and cards intact.
    const meta = this.sqlite.getSyncMetadata();
    meta.cachedTier = 'free';
    meta.cachedProUnlocked = false;
    meta.cachedEntitlementStatus = 'inactive';
    meta.cachedEntitlementSource = 'none';
    meta.cachedBillingInterval = null;
    meta.cachedCancelAtPeriodEnd = false;
    meta.cachedPeriodEndMs = null;
    meta.cachedArchiveUntilMs = null;
    this.persistSyncMetadata(meta);

    this.status = {
      ...this.status,
      accountState: 'signedOut',
      email: null,
      displayName: null,
      tier: 'free',
      hasLocalPro: false,
      hasCloudSync: false,
      proUnlockedPermanently: false,
      entitlementSource: 'none',
      entitlementStatus: 'inactive',
      billingInterval: null,
      cancelAtPeriodEnd: false,
      currentPeriodEnd: null,
      cloudArchiveUntil: null,
      syncLine: 'Signed out',
      devices: [],
      errorMessage: null,
    };
    return this.emitStatus();
  }

  private async registerDeviceWithConflictRecovery(
    token: string,
    meta: LocalSyncDeviceMetadata
  ): Promise<void> {
    const registerBody = (deviceId: string) =>
      JSON.stringify({
        deviceId,
        deviceName: os.hostname(),
        platform: 'windows',
        edition: 'Summon Windows',
        osVersion: `${os.type()} ${os.release()}`,
        appVersion: this.appVersion,
      });
    try {
      await this.apiFetch('/devices/register', { method: 'POST', body: registerBody(meta.deviceId) }, token, meta.deviceId);
    } catch (err) {
      const typed = err as Error & { status?: number; code?: string };
      if (typed.status === 403 && typed.code === 'DEVICE_ID_CONFLICT') {
        meta.deviceId = newUpperUUID();
        this.persistSyncMetadata(meta);
        await this.apiFetch(
          '/devices/register',
          { method: 'POST', body: registerBody(meta.deviceId) },
          token,
          meta.deviceId
        );
        return;
      }
      throw err;
    }
  }

  public async bootstrapAndSync(): Promise<WindowsSyncStatusSnapshot> {
    const capturedEpoch = this.authEpoch;
    try {
      const token = await this.auth.validAccessToken();
      if (this.authEpoch !== capturedEpoch) return this.getStatus();
      const meta = this.sqlite.getSyncMetadata();

      // Register device FIRST so a previously revoked device un-revokes via fresh-auth re-registration
      // and cross-account `DEVICE_ID_CONFLICT` rotates `deviceId` before calling `/me`.
      await this.registerDeviceWithConflictRecovery(token, meta);
      if (this.authEpoch !== capturedEpoch) return this.getStatus();

      const meRes = await this.apiFetch('/me', { method: 'GET' }, token, meta.deviceId);
      if (this.authEpoch !== capturedEpoch) return this.getStatus();
      const me = (await meRes.json()) as {
        user: { id: string; email: string; emailVerified: boolean; displayName: string };
        entitlement: {
          tier?: 'free' | 'pro' | 'cloud_sync';
          hasLocalPro?: boolean;
          hasCloudSync?: boolean;
          proUnlockedPermanently?: boolean;
          source: LocalSyncDeviceMetadata['cachedEntitlementSource'];
          status: LocalSyncDeviceMetadata['cachedEntitlementStatus'];
          billingInterval?: 'monthly' | 'annual' | null;
          cancelAtPeriodEnd?: boolean;
          currentPeriodEnd?: string | null;
          cloudArchiveUntil?: string | null;
        };
        quota?: { storageBytesUsed: number; storageBytesLimit: number };
        cloudWorkspaceCount?: number;
        cloudCardCount?: number;
      };
      if (this.authEpoch !== capturedEpoch) return this.getStatus();

      const periodEndMs = this.parseOptionalTimestampMs(me.entitlement.currentPeriodEnd);
      const archiveUntilMs = this.parseOptionalTimestampMs(me.entitlement.cloudArchiveUntil);
      const proPermanent = Boolean(me.entitlement.proUnlockedPermanently);
      const hasCloudSync =
        typeof me.entitlement.hasCloudSync === 'boolean'
          ? me.entitlement.hasCloudSync
          : (me.entitlement.source === 'stripe' || me.entitlement.source === 'apple_iap') &&
            (me.entitlement.status === 'active' || me.entitlement.status === 'grace_period') &&
            (periodEndMs === null || periodEndMs > Date.now());
      const hasLocalPro =
        typeof me.entitlement.hasLocalPro === 'boolean'
          ? me.entitlement.hasLocalPro
          : proPermanent || hasCloudSync;
      const tier: LocalSyncDeviceMetadata['cachedTier'] =
        me.entitlement.tier ?? (hasCloudSync ? 'cloud_sync' : hasLocalPro ? 'pro' : 'free');

      // Re-read fresh metadata so concurrent toggles (e.g. syncActiveAppearance) are never overwritten by stale snapshots.
      const freshMeta = this.sqlite.getSyncMetadata();
      const previousOwner = freshMeta.ownerUserId;
      const switchedAccount = Boolean(previousOwner && previousOwner !== me.user.id);
      if (switchedAccount) {
        // Scenario D: Switching to a different account — clear old account's cursor, outbox, and serverRevs
        this.sqlite.runInTransaction(() => {
          this.sqlite.clearAllOutbox();
          this.sqlite.resetAllSyncRevisionsToZero();
        });
        freshMeta.syncCursor = 0;
        freshMeta.lastSyncedAtMs = null;
        this.pendingMissingDownloads.clear();
      }

      freshMeta.deviceId = meta.deviceId;
      freshMeta.ownerUserId = me.user.id;
      freshMeta.cachedTier = tier;
      freshMeta.cachedProUnlocked = proPermanent;
      freshMeta.cachedEntitlementSource = me.entitlement.source;
      freshMeta.cachedEntitlementStatus = me.entitlement.status;
      freshMeta.cachedBillingInterval = me.entitlement.billingInterval ?? null;
      freshMeta.cachedCancelAtPeriodEnd = Boolean(me.entitlement.cancelAtPeriodEnd);
      freshMeta.cachedPeriodEndMs = periodEndMs;
      freshMeta.cachedArchiveUntilMs = archiveUntilMs;
      this.persistSyncMetadata(freshMeta);

      // Scenario A: First sign-in into an empty cloud account — enqueue existing local synced entities for initial upload
      if (hasCloudSync && me.user.emailVerified && me.cloudWorkspaceCount === 0 && (previousOwner === null || switchedAccount)) {
        this.sqlite.enqueueAllSyncedEntitiesForInitialUpload();
      }

      this.status.email = me.user.email;
      this.status.displayName = me.user.displayName;
      this.status.tier = tier;
      this.status.hasLocalPro = hasLocalPro;
      this.status.hasCloudSync = hasCloudSync;
      this.status.proUnlockedPermanently = proPermanent;
      this.status.entitlementSource = me.entitlement.source;
      this.status.entitlementStatus = me.entitlement.status;
      this.status.billingInterval = me.entitlement.billingInterval ?? null;
      this.status.cancelAtPeriodEnd = Boolean(me.entitlement.cancelAtPeriodEnd);
      this.status.currentPeriodEnd = me.entitlement.currentPeriodEnd ?? null;
      this.status.cloudArchiveUntil = me.entitlement.cloudArchiveUntil ?? null;
      if (me.quota) {
        this.status.storageBytesUsed = me.quota.storageBytesUsed;
        this.status.storageBytesLimit = me.quota.storageBytesLimit;
      }

      // Populate connected devices list (best-effort)
      try {
        const devRes = await this.apiFetch('/devices', { method: 'GET' }, token, freshMeta.deviceId);
        if (this.authEpoch !== capturedEpoch) return this.getStatus();
        const devBody = (await devRes.json()) as { devices?: WindowsSyncStatusSnapshot['devices'] };
        if (Array.isArray(devBody.devices)) {
          this.status.devices = devBody.devices;
        }
      } catch {
        // Non-fatal: keep existing devices cache
      }
      if (this.authEpoch !== capturedEpoch) return this.getStatus();

      if (!me.user.emailVerified) {
        this.status.accountState = 'verificationPending';
        this.status.syncLine = 'Verify your email to activate Cloud Sync';
        return this.emitStatus();
      }
      if (!hasCloudSync) {
        this.status.accountState = hasLocalPro ? 'localProOnly' : 'freeOrLapsed';
        this.status.syncLine = hasLocalPro
          ? 'Summon Pro unlocked permanently (Cloud Sync off)'
          : me.entitlement.status === 'lapsed'
            ? 'Cloud Sync paused (Lapsed)'
            : 'Summon Free (Cloud Sync off)';
        return this.emitStatus();
      }

      this.status.accountState = 'activeCloudSync';
      this.emitStatus();
      return await this.syncNow();
    } catch (err) {
      if (this.authEpoch !== capturedEpoch) return this.getStatus();
      return this.handleError(err);
    }
  }

  public syncNow(): Promise<WindowsSyncStatusSnapshot> {
    if (this.status.accountState === 'verificationPending') {
      return this.bootstrapAndSync();
    }
    if (this.activeSyncPromise) {
      return this.activeSyncPromise;
    }
    this.activeSyncPromise = this.runSyncNowInternal().finally(() => {
      this.activeSyncPromise = null;
    });
    return this.activeSyncPromise;
  }

  private async runSyncNowInternal(): Promise<WindowsSyncStatusSnapshot> {
    const capturedEpoch = this.authEpoch;
    try {
      const token = await this.auth.validAccessToken();
      if (this.authEpoch !== capturedEpoch) return this.getStatus();
      const initialMeta = this.sqlite.getSyncMetadata();
      const deviceId = initialMeta.deviceId;
      const uploadedAssetsThisRun = new Set<string>();

      // 1. Drain ready outbox in batches of up to 100 mutations (bounded against runaway loops).
      for (let batch = 0; batch < 50; batch++) {
        if (this.authEpoch !== capturedEpoch) return this.getStatus();
        const ready = this.sqlite.fetchReadyOutbox(100);
        if (ready.length === 0) break;
        this.status.syncLine = `Syncing ${ready.length} changes…`;

        // Filter out any corrupt outbox JSON row so one bad row can never wedge the entire 100-item batch.
        const validRows: typeof ready = [];
        const parsedPayloads: Array<Record<string, unknown>> = [];
        const corruptIds: string[] = [];
        for (const r of ready) {
          try {
            parsedPayloads.push(JSON.parse(r.payloadJSON) as Record<string, unknown>);
            validRows.push(r);
          } catch {
            corruptIds.push(r.mutationId);
          }
        }
        if (corruptIds.length > 0) {
          this.sqlite.removeOutboxMutations(corruptIds);
        }
        if (validRows.length === 0) continue;

        try {
          // Batch-upload any referenced local PNG label assets AND File Board Managed Vault blobs before pushing card metadata
          if (this.imageStore) {
            const pendingUploads = new Map<
              string,
              { sha256: string; kind: 'image' | 'vault'; mimeType: string; fileExt: string }
            >();
            for (let i = 0; i < validRows.length; i++) {
              if (validRows[i].entityType !== 'card' || validRows[i].operation !== 'upsert') continue;
              const payload = parsedPayloads[i];
              const assetId = payload?.imageAssetId;
              if (typeof assetId === 'string' && isValidAssetId(assetId) && !uploadedAssetsThisRun.has(assetId)) {
                pendingUploads.set(assetId, {
                  sha256: assetId,
                  kind: 'image',
                  mimeType: 'image/png',
                  fileExt: 'png',
                });
              }
              const tp = payload?.typePayload as Partial<FileBoardPayload> | undefined;
              if (payload?.cardType === 'file_board' && tp && Array.isArray(tp.items)) {
                for (const item of tp.items) {
                  if (item?.mode === 'managed' && typeof item.assetSha256 === 'string') {
                    const sha = item.assetSha256.trim().toLowerCase();
                    if (isValidAssetId(sha) && !uploadedAssetsThisRun.has(sha) && !pendingUploads.has(sha)) {
                      pendingUploads.set(sha, {
                        sha256: sha,
                        kind: 'vault',
                        mimeType: item.mimeType || 'application/octet-stream',
                        fileExt: item.fileExt || 'bin',
                      });
                    }
                  }
                }
              }
            }
            if (pendingUploads.size > 0) {
              await this.uploadMissingAssets(
                [...pendingUploads.values()],
                token,
                deviceId,
                uploadedAssetsThisRun
              );
              if (this.authEpoch !== capturedEpoch) return this.getStatus();
            }
          }

          const pushRes = await this.apiFetch(
            '/sync/push',
            {
              method: 'POST',
              body: JSON.stringify({
                mutations: validRows.map((r, i) => ({
                  mutationId: r.mutationId,
                  entityType: r.entityType,
                  entityId: r.entityId,
                  operation: r.operation,
                  baseRev: r.baseRev,
                  clientTimestamp: new Date(r.clientTimestampMs).toISOString(),
                  changedFields: r.changedFields,
                  payload: parsedPayloads[i],
                })),
              }),
            },
            token,
            deviceId
          );
          if (this.authEpoch !== capturedEpoch) return this.getStatus();
          const pushed = (await pushRes.json()) as {
            results: Array<{ mutationId: string; status?: string; serverRev?: number }>;
          };
          if (this.authEpoch !== capturedEpoch) return this.getStatus();
          const readyById = new Map(validRows.map((r) => [r.mutationId, r]));
          const ackedIds: string[] = [];
          this.sqlite.runInTransaction(() => {
            for (const res of pushed.results ?? []) {
              ackedIds.push(res.mutationId);
              const src = readyById.get(res.mutationId);
              if (src && typeof res.serverRev === 'number' && res.serverRev > 0) {
                this.sqlite.updateEntityServerRev(src.entityType, src.entityId, res.serverRev);
              }
            }
            if (ackedIds.length > 0) {
              this.sqlite.removeOutboxMutations(ackedIds);
            }
          });
          if (ackedIds.length === 0) break;
          if (validRows.length < 100) break;
        } catch (pushErr) {
          if (this.authEpoch !== capturedEpoch) return this.getStatus();
          const typedPushErr = pushErr as Error & { status?: number };
          if ((typedPushErr.status === 400 || typedPushErr.status === 422) && validRows.length === 1) {
            // Quarantine a single permanently invalid mutation so subsequent local edits keep syncing.
            this.sqlite.removeOutboxMutations([validRows[0].mutationId]);
            continue;
          }
          const maxRetry = Math.max(...validRows.map((r) => r.retryCount), 0);
          const delayMs = Math.min(300_000, Math.pow(2, Math.min(maxRetry, 6)) * 5_000);
          this.sqlite.markOutboxRetry(
            validRows.map((r) => r.mutationId),
            delayMs
          );
          throw pushErr;
        }
      }

      // 2. Paginate `/sync/pull` until `hasMore === false` and persist each page inside ONE atomic transaction.
      let cursor = initialMeta.syncCursor;
      let appliedRemoteEntities = 0;
      const missingDownloads = new Map<string, { sha256: string; kind: 'image' | 'vault'; fileExt: string }>();
      for (let page = 0; page < 100; page++) {
        if (this.authEpoch !== capturedEpoch) return this.getStatus();
        const pullRes = await this.apiFetch(
          `/sync/pull?cursor=${cursor}&limit=500`,
          { method: 'GET' },
          token,
          deviceId
        );
        if (this.authEpoch !== capturedEpoch) return this.getStatus();
        const pulled = (await pullRes.json()) as {
          changes: {
            workspaces?: Array<Record<string, unknown>>;
            zones?: Array<Record<string, unknown>>;
            cards?: Array<Record<string, unknown>>;
            customThemes?: Array<Record<string, unknown>>;
            revisions?: Array<Record<string, unknown>>;
            trash?: Array<Record<string, unknown>>;
            preferences?: {
              ergonomics?: Record<string, unknown> | null;
              activeAppearance?: Record<string, unknown> | null;
              shortcutsByOS?: Record<string, unknown> | null;
              serverRev?: number;
            } | null;
          };
          nextCursor: number;
          hasMore?: boolean;
        };
        if (this.authEpoch !== capturedEpoch) return this.getStatus();

        this.sqlite.runInTransaction(() => {
          const decodedWorkspaces: Array<{
            profile: NonNullable<ReturnType<typeof decodeProfile>>;
            serverRev: number;
            fieldTimestamps: Record<string, number>;
            deletedAtMs: number | null;
          }> = [];
          const liveIncomingWorkspaceIds = new Set<string>();
          for (const wsRaw of pulled.changes.workspaces ?? []) {
            const profile = decodeProfile(wsRaw);
            if (!profile) continue;
            const deletedAtMs = this.parseOptionalTimestampMs(wsRaw.deletedAt);
            decodedWorkspaces.push({
              profile,
              serverRev: Number(wsRaw.serverRev ?? 1),
              fieldTimestamps:
                wsRaw.fieldTimestamps && typeof wsRaw.fieldTimestamps === 'object'
                  ? (wsRaw.fieldTimestamps as Record<string, number>)
                  : {},
              deletedAtMs,
            });
            if (deletedAtMs === null) {
              liveIncomingWorkspaceIds.add(profile.id);
            }
          }
          if (liveIncomingWorkspaceIds.size > 0) {
            this.sqlite.dropUntouchedDefaultPlaceholderIfNeeded(liveIncomingWorkspaceIds);
          }
          // Apply live workspace upserts BEFORE tombstones so deleting a replaced workspace never leaves 0 profiles
          for (const ws of decodedWorkspaces) {
            if (ws.deletedAtMs !== null) continue;
            this.sqlite.applyPulledProfile(ws.profile, {
              serverRev: ws.serverRev,
              fieldTimestamps: ws.fieldTimestamps,
              deletedAtMs: null,
            });
            appliedRemoteEntities += 1;
          }
          for (const ws of decodedWorkspaces) {
            if (ws.deletedAtMs === null) continue;
            this.sqlite.applyPulledProfile(ws.profile, {
              serverRev: ws.serverRev,
              fieldTimestamps: ws.fieldTimestamps,
              deletedAtMs: ws.deletedAtMs,
            });
            appliedRemoteEntities += 1;
          }

          for (const zoneRaw of pulled.changes.zones ?? []) {
            const zone = decodeSpatialZone(zoneRaw);
            if (!zone) continue;
            const deletedAtMs = this.parseOptionalTimestampMs(zoneRaw.deletedAt);
            this.sqlite.applyPulledZone(zone, {
              serverRev: Number(zoneRaw.serverRev ?? 1),
              fieldTimestamps:
                zoneRaw.fieldTimestamps && typeof zoneRaw.fieldTimestamps === 'object'
                  ? (zoneRaw.fieldTimestamps as Record<string, number>)
                  : {},
              deletedAtMs,
            });
            appliedRemoteEntities += 1;
          }

          for (const cardRaw of pulled.changes.cards ?? []) {
            const card = decodeCard(cardRaw);
            if (!card) continue;
            const deletedAtMs = this.parseOptionalTimestampMs(cardRaw.deletedAt);
            this.sqlite.applyPulledCard(card, {
              serverRev: Number(cardRaw.serverRev ?? 1),
              fieldTimestamps:
                cardRaw.fieldTimestamps && typeof cardRaw.fieldTimestamps === 'object'
                  ? (cardRaw.fieldTimestamps as Record<string, number>)
                  : {},
              deletedAtMs,
            });
            appliedRemoteEntities += 1;
            if (deletedAtMs === null && this.imageStore) {
              if (card.imageAssetId && isValidAssetId(card.imageAssetId) && !this.imageStore.hasAsset(card.imageAssetId)) {
                missingDownloads.set(card.imageAssetId, {
                  sha256: card.imageAssetId,
                  kind: 'image',
                  fileExt: 'png',
                });
              }
              if (card.cardType === 'file_board' && card.typePayload && 'items' in card.typePayload) {
                const fb = card.typePayload as FileBoardPayload;
                for (const item of fb.items ?? []) {
                  if (item.mode === 'managed' && item.assetSha256) {
                    const sha = item.assetSha256.trim().toLowerCase();
                    if (isValidAssetId(sha) && !this.imageStore.findVaultAssetPath(sha, item.fileExt)) {
                      missingDownloads.set(sha, {
                        sha256: sha,
                        kind: 'vault',
                        fileExt: item.fileExt || 'bin',
                      });
                    }
                  }
                }
              }
            }
          }

          for (const themeRaw of pulled.changes.customThemes ?? []) {
            const decodedTheme = decodeCustomTheme(themeRaw);
            if (!decodedTheme) continue;
            this.sqlite.applyPulledCustomTheme(decodedTheme, {
              serverRev: Number(themeRaw.serverRev ?? 1),
              deletedAtMs: this.parseOptionalTimestampMs(themeRaw.deletedAt),
            });
            appliedRemoteEntities += 1;
          }

          if (pulled.changes.preferences) {
            this.sqlite.applyPulledPreferences(pulled.changes.preferences);
            appliedRemoteEntities += 1;
          }

          for (const revRaw of pulled.changes.revisions ?? []) {
            if (!revRaw.snapshot || typeof revRaw.snapshot !== 'object') continue;
            const createdAtMs =
              typeof revRaw.createdAtMs === 'number'
                ? revRaw.createdAtMs
                : typeof revRaw.createdAt === 'string'
                  ? Date.parse(revRaw.createdAt) || Date.now()
                  : Date.now();
            this.sqlite.upsertRevision({
              id: String(revRaw.id ?? newUpperUUID()),
              cardId: String(revRaw.cardId ?? ''),
              profileId: String(revRaw.profileId ?? ''),
              actorDeviceId: String(revRaw.actorDeviceId ?? ''),
              actorDeviceName: String(revRaw.actorDeviceName ?? 'Another Computer'),
              revisionKind: String(revRaw.revisionKind ?? 'auto') as CardRevisionRecord['revisionKind'],
              label: typeof revRaw.label === 'string' ? revRaw.label : null,
              isPinned: Boolean(revRaw.isPinned),
              summary: String(revRaw.summary ?? 'Edited card'),
              contentHash: String(revRaw.contentHash ?? ''),
              snapshot: revRaw.snapshot as CardRevisionRecord['snapshot'],
              conflictDismissed: Boolean(revRaw.conflictDismissed),
              syncedToCloud: true,
              createdAtMs,
            });
            appliedRemoteEntities += 1;
          }

          for (const trashRaw of pulled.changes.trash ?? []) {
            if (trashRaw.purged === true && typeof trashRaw.id === 'string' && trashRaw.id.trim()) {
              this.sqlite.deleteTrashItem(trashRaw.id.trim().toUpperCase());
              appliedRemoteEntities += 1;
              continue;
            }
            const deletedAtMs =
              typeof trashRaw.deletedAtMs === 'number'
                ? trashRaw.deletedAtMs
                : typeof trashRaw.deletedAt === 'string'
                  ? Date.parse(trashRaw.deletedAt) || Date.now()
                  : Date.now();
            const expiresAtMs =
              typeof trashRaw.expiresAtMs === 'number'
                ? trashRaw.expiresAtMs
                : typeof trashRaw.expiresAt === 'string'
                  ? Date.parse(trashRaw.expiresAt) || deletedAtMs + 30 * 86_400_000
                  : deletedAtMs + 30 * 86_400_000;
            const rawType = String(trashRaw.itemType ?? 'card');
            const snapshotJSON =
              typeof trashRaw.snapshotJSON === 'string'
                ? trashRaw.snapshotJSON
                : trashRaw.snapshot && typeof trashRaw.snapshot === 'object'
                  ? JSON.stringify(trashRaw.snapshot)
                  : '{}';
            this.sqlite.upsertTrashItem({
              id: String(trashRaw.id ?? newUpperUUID()),
              itemType: rawType === 'workspace' || rawType === 'profile' ? 'profile' : 'card',
              profileId: String(trashRaw.profileId ?? trashRaw.id ?? ''),
              title: String(trashRaw.title ?? 'Deleted Item'),
              cardType: typeof trashRaw.cardType === 'string' ? (trashRaw.cardType as Card['cardType']) : null,
              snapshotJSON,
              deletedByDevice: String(trashRaw.deletedByDevice ?? 'Another Computer'),
              deletedAtMs,
              expiresAtMs,
              syncedToCloud: true,
            });
            appliedRemoteEntities += 1;
          }
        });

        const nextCursor = Math.max(cursor, Number(pulled.nextCursor ?? cursor));
        if (!pulled.hasMore || nextCursor <= cursor) {
          cursor = nextCursor;
          break;
        }
        cursor = nextCursor;
      }

      // Merge newly discovered missing assets with any previously pending retry queue
      for (const [sha, info] of missingDownloads.entries()) {
        this.pendingMissingDownloads.set(sha, info);
      }
      if (this.imageStore && this.pendingMissingDownloads.size > 0) {
        const downloaded = await this.downloadMissingAssets(
          [...this.pendingMissingDownloads.values()],
          token,
          deviceId
        );
        if (this.authEpoch !== capturedEpoch) return this.getStatus();
        if (downloaded > 0) {
          appliedRemoteEntities += downloaded;
        }
      }

      if (this.authEpoch !== capturedEpoch) return this.getStatus();
      // Re-read fresh metadata before persisting cursor so concurrent toggles (e.g. syncActiveAppearance) stay intact.
      const freshMeta = this.sqlite.getSyncMetadata();
      freshMeta.syncCursor = cursor;
      freshMeta.lastSyncedAtMs = Date.now();
      this.persistSyncMetadata(freshMeta);

      if (appliedRemoteEntities > 0) {
        this.onRemoteChangesApplied?.();
      }

      this.status.accountState = 'activeCloudSync';
      this.status.syncLine = 'Synced · Just now';
      this.status.errorMessage = null;
      return this.emitStatus();
    } catch (err) {
      if (this.authEpoch !== capturedEpoch) return this.getStatus();
      return this.handleError(err);
    }
  }

  /**
   * Batches `POST /v1/assets/presign-upload` (`{ assets: [{ sha256, byteSize, mimeType, fileExt }] }`, up to 100/request)
   * matching `backend/src/sync/assetsHandler.ts` and macOS `SyncCoordinator` (supporting 5 MB PNG labels and 25 MB Managed Vault files).
   * Stats file sizes first and reads raw bytes ONLY for hashes not already present in S3 so large Vault files never spike RAM.
   */
  private async uploadMissingAssets(
    assets: Array<{ sha256: string; kind: 'image' | 'vault'; mimeType: string; fileExt: string }>,
    token: string,
    deviceId: string,
    confirmedSet: Set<string>
  ): Promise<void> {
    if (!this.imageStore || assets.length === 0) return;
    const maxBytes = 25 * 1024 * 1024;
    const localMeta = new Map<
      string,
      { kind: 'image' | 'vault'; byteSize: number; mimeType: string; fileExt: string }
    >();
    for (const asset of assets) {
      if (asset.kind === 'image') {
        const byteSize = this.imageStore.statAssetByteSize(asset.sha256);
        if (byteSize !== null && byteSize > 0 && byteSize <= maxBytes) {
          localMeta.set(asset.sha256, {
            kind: 'image',
            byteSize,
            mimeType: 'image/png',
            fileExt: 'png',
          });
        }
      } else {
        const stat = this.imageStore.statVaultAsset(asset.sha256, asset.fileExt);
        if (stat && stat.byteSize > 0 && stat.byteSize <= maxBytes) {
          localMeta.set(asset.sha256, {
            kind: 'vault',
            byteSize: stat.byteSize,
            mimeType: asset.mimeType || 'application/octet-stream',
            fileExt: stat.fileExt || asset.fileExt || 'bin',
          });
        }
      }
    }
    const descriptors = [...localMeta.entries()].map(([sha256, entry]) => ({
      sha256,
      byteSize: entry.byteSize,
      mimeType: entry.mimeType,
      fileExt: entry.fileExt,
    }));
    for (let i = 0; i < descriptors.length; i += 100) {
      const chunk = descriptors.slice(i, i + 100);
      const presignRes = await this.apiFetch(
        '/assets/presign-upload',
        {
          method: 'POST',
          body: JSON.stringify({ assets: chunk }),
        },
        token,
        deviceId
      );
      const presign = (await presignRes.json()) as {
        alreadyExists?: string[];
        uploadUrls?: Array<{ sha256: string; putUrl: string }>;
      };
      for (const existingHash of presign.alreadyExists ?? []) {
        confirmedSet.add(existingHash.trim().toLowerCase());
      }
      for (const item of presign.uploadUrls ?? []) {
        const hash = item.sha256.trim().toLowerCase();
        const entry = localMeta.get(hash);
        if (!entry || !item.putUrl) continue;
        const bytes =
          entry.kind === 'image'
            ? this.imageStore.readAssetBytes(hash)
            : this.imageStore.readVaultAssetBytes(hash, entry.fileExt)?.bytes ?? null;
        if (!bytes || bytes.byteLength === 0) continue;
        const timed = this.createTimedFetchSignal(60_000);
        let putRes: Response;
        try {
          putRes = await this.fetchImpl(item.putUrl, {
            method: 'PUT',
            headers: { 'Content-Type': entry.mimeType },
            body: new Uint8Array(bytes),
            signal: timed.signal,
          });
        } finally {
          timed.cleanup();
        }
        if (!putRes.ok) {
          throw new Error(`Asset upload failed (HTTP ${putRes.status})`);
        }
        confirmedSet.add(hash);
      }
    }
  }

  /**
   * Batches `POST /v1/assets/presign-download` (`{ hashes: [...] }`, up to 200/request)
   * matching `backend/src/sync/assetsHandler.ts` and verifies SHA-256 (plus PNG header bounds for label images) before writing.
   * Retains unfulfilled hashes in `pendingMissingDownloads` so they retry automatically on subsequent sync cycles.
   */
  private async downloadMissingAssets(
    assets: Array<{ sha256: string; kind: 'image' | 'vault'; fileExt: string }>,
    token: string,
    deviceId: string
  ): Promise<number> {
    if (!this.imageStore || assets.length === 0) return 0;
    const byHash = new Map(assets.map((a) => [a.sha256, a]));
    let downloadedCount = 0;
    for (let i = 0; i < assets.length; i += 200) {
      const chunk = assets.slice(i, i + 200).map((a) => a.sha256);
      try {
        const presignRes = await this.apiFetch(
          '/assets/presign-download',
          {
            method: 'POST',
            body: JSON.stringify({ hashes: chunk }),
          },
          token,
          deviceId
        );
        const presign = (await presignRes.json()) as {
          downloadUrls?: Array<{ sha256: string; getUrl: string; fileExt?: string }>;
        };
        for (const item of presign.downloadUrls ?? []) {
          const hash = item.sha256.trim().toLowerCase();
          const expected = byHash.get(hash);
          if (!item.getUrl || !expected) continue;
          try {
            const timed = this.createTimedFetchSignal(60_000);
            let dlRes: Response;
            try {
              dlRes = await this.fetchImpl(item.getUrl, { method: 'GET', signal: timed.signal });
            } finally {
              timed.cleanup();
            }
            if (!dlRes.ok) continue;
            const bytes = Buffer.from(await dlRes.arrayBuffer());
            const stored =
              expected.kind === 'image'
                ? this.imageStore.storeVerifiedAsset(hash, bytes)
                : this.imageStore.storeVerifiedVaultAsset(hash, item.fileExt || expected.fileExt, bytes);
            if (stored) {
              this.pendingMissingDownloads.delete(hash);
              downloadedCount += 1;
            }
          } catch {
            // Non-fatal: retained in pendingMissingDownloads for next sync cycle
          }
        }
      } catch {
        // Non-fatal: retained in pendingMissingDownloads for next sync cycle
      }
    }
    return downloadedCount;
  }

  public recordCardRevision(
    card: Card,
    kind: CardRevisionRecord['revisionKind'] = 'auto',
    label: string | null = null
  ): CardRevisionRecord | null {
    return this.sqlite.recordCardRevision(card, kind, label, this.hasLocalPro(), this.hasCloudSync());
  }

  public listRevisions(cardId: string, pinnedOnly = false): CardRevisionRecord[] {
    return this.sqlite.fetchRevisions(cardId, pinnedOnly);
  }

  public listTrash(profileId?: string): TrashItemRecord[] {
    return this.sqlite.fetchTrashItems(profileId);
  }

  public listActivity(profileId: string): WorkspaceActivityRecord[] {
    return this.sqlite.fetchActivity(profileId);
  }

  private async apiFetch(
    endpointPath: string,
    init: RequestInit,
    accessToken: string,
    deviceId: string
  ): Promise<Response> {
    const timed = this.createTimedFetchSignal(25_000);
    let res: Response;
    try {
      res = await this.fetchImpl(`${this.apiBaseUrl}${endpointPath}`, {
        ...init,
        signal: init.signal ?? timed.signal,
        headers: {
          Authorization: `Bearer ${accessToken}`,
          'X-Summon-Device-Id': deviceId,
          'Content-Type': 'application/json',
          ...(init.headers ?? {}),
        },
      });
    } finally {
      timed.cleanup();
    }
    if (!res.ok) {
      const errBody = (await res.json().catch(() => null)) as { error?: { code?: string; message?: string } } | null;
      const err = new Error(errBody?.error?.message ?? `HTTP ${res.status}`) as Error & { status?: number; code?: string };
      err.status = res.status;
      err.code = errBody?.error?.code;
      throw err;
    }
    return res;
  }

  private handleError(err: unknown): WindowsSyncStatusSnapshot {
    const typed = err as Error & { status?: number; code?: string };
    if (typed.status === 401) {
      this.status.accountState = 'sessionExpired';
      this.status.syncLine = 'Sign in again to sync';
    } else if (typed.status === 402) {
      const meta = this.sqlite.getSyncMetadata();
      const proPermanent = meta.cachedProUnlocked;
      meta.cachedTier = proPermanent ? 'pro' : 'free';
      meta.cachedEntitlementStatus = 'lapsed';
      this.persistSyncMetadata(meta);
      this.status.tier = meta.cachedTier;
      this.status.hasLocalPro = proPermanent;
      this.status.hasCloudSync = false;
      this.status.entitlementStatus = 'lapsed';
      this.status.accountState = proPermanent ? 'localProOnly' : 'freeOrLapsed';
      this.status.syncLine = proPermanent
        ? 'Summon Pro unlocked permanently (Cloud Sync paused)'
        : 'Cloud Sync paused (Summon Free)';
    } else if (typed.status === 403 && typed.code === 'EMAIL_UNVERIFIED') {
      this.status.accountState = 'verificationPending';
      this.status.syncLine = 'Verify your email to activate Cloud Sync';
    } else {
      this.status.syncLine = 'Offline — edits queued locally';
    }
    this.status.errorMessage = typed.message ?? String(err);
    return this.emitStatus();
  }
}

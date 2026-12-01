// Windows Main-Process Sync Coordinator bridging `SummonSqliteStore`, `WindowsAuthSessionManager`,
// and `https://api.getsummon.app/v1` (identical HTTP wire contract to macOS Swift & Backend TS).

import os from 'node:os';
import {
  CardRevisionRecord,
  TrashItemRecord,
  WorkspaceActivityRecord,
  decideCoalescingAction,
  makeCardRevisionSnapshot,
} from '../../shared/syncConflictResolver';
import { Card, CustomTheme, decodeCard, decodeProfile, newUpperUUID } from '../../shared/types';
import { WindowsAuthSessionManager } from './authSession';
import { LocalSyncDeviceMetadata, SummonSqliteStore, computeRevisionContentHash } from './sqliteStore';

export interface WindowsSyncStatusSnapshot {
  accountState: 'signedOut' | 'verificationPending' | 'activePro' | 'syncPausedBasic' | 'sessionExpired';
  email: string | null;
  displayName: string | null;
  plan: 'basic' | 'pro';
  trialDaysLeft: number | null;
  syncLine: string;
  syncActiveAppearance: boolean;
  storageBytesUsed: number;
  storageBytesLimit: number;
  devices: Array<{
    id: string;
    deviceName: string;
    platform: string;
    edition: string;
    osVersion: string;
    appVersion: string;
    lastSyncedAt: string;
  }>;
  errorMessage: string | null;
}

export class WindowsSyncCoordinator {
  public readonly sqlite: SummonSqliteStore;
  public readonly auth: WindowsAuthSessionManager;
  private readonly apiBaseUrl: string;
  private readonly fetchImpl: typeof fetch;
  private readonly onRemoteChangesApplied?: () => void;
  private status: WindowsSyncStatusSnapshot;

  constructor(opts: {
    sqlite: SummonSqliteStore;
    auth: WindowsAuthSessionManager;
    apiBaseUrl?: string;
    fetchImpl?: typeof fetch;
    onRemoteChangesApplied?: () => void;
  }) {
    this.sqlite = opts.sqlite;
    this.auth = opts.auth;
    this.apiBaseUrl = (opts.apiBaseUrl ?? process.env.SUMMON_API_BASE_URL ?? 'https://api.getsummon.app/v1').replace(/\/$/, '');
    this.fetchImpl = opts.fetchImpl ?? fetch;
    this.onRemoteChangesApplied = opts.onRemoteChangesApplied;

    const meta = this.sqlite.getSyncMetadata();
    const hasSession = Boolean(this.auth.loadSession());
    const initiallyPro =
      (meta.cachedPlan === 'pro' &&
        (meta.cachedEntitlementStatus === 'active' || meta.cachedEntitlementStatus === 'grace_period')) ||
      (meta.cachedEntitlementSource === 'trial' &&
        meta.cachedTrialEndsAtMs !== null &&
        meta.cachedTrialEndsAtMs > Date.now());
    this.status = {
      accountState: hasSession ? (initiallyPro ? 'activePro' : 'syncPausedBasic') : 'signedOut',
      email: null,
      displayName: null,
      plan: meta.cachedPlan,
      trialDaysLeft: meta.cachedTrialEndsAtMs
        ? Math.max(0, Math.ceil((meta.cachedTrialEndsAtMs - Date.now()) / 86_400_000))
        : null,
      syncLine: hasSession ? (initiallyPro ? 'Ready to sync' : 'Sync paused on Basic plan') : 'Signed out',
      syncActiveAppearance: meta.syncActiveAppearance,
      storageBytesUsed: 0,
      storageBytesLimit: 2 * 1024 * 1024 * 1024,
      devices: [],
      errorMessage: null,
    };
  }

  public isProEntitled(): boolean {
    const meta = this.sqlite.getSyncMetadata();
    if (
      meta.cachedPlan === 'pro' &&
      (meta.cachedEntitlementStatus === 'active' || meta.cachedEntitlementStatus === 'grace_period')
    ) {
      return true;
    }
    return meta.cachedEntitlementSource === 'trial' && meta.cachedTrialEndsAtMs !== null && meta.cachedTrialEndsAtMs > Date.now();
  }

  public isSignedInAndPro(): boolean {
    return Boolean(this.auth.loadSession()) && this.isProEntitled();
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
      const token = await this.auth.validAccessToken();
      const meta = this.sqlite.getSyncMetadata();
      await this.apiFetch('/account', { method: 'DELETE' }, token, meta.deviceId);
      meta.ownerUserId = null;
      meta.syncCursor = 0;
      meta.cachedPlan = 'basic';
      meta.cachedEntitlementStatus = 'inactive';
      meta.cachedEntitlementSource = 'none';
      meta.cachedTrialEndsAtMs = null;
      meta.cachedArchiveUntilMs = null;
      this.sqlite.updateSyncMetadata(meta);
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

  public setSyncActiveAppearance(enabled: boolean): WindowsSyncStatusSnapshot {
    const meta = this.sqlite.getSyncMetadata();
    meta.syncActiveAppearance = enabled;
    this.sqlite.updateSyncMetadata(meta);
    this.status.syncActiveAppearance = enabled;
    return this.getStatus();
  }

  public async signIn(): Promise<WindowsSyncStatusSnapshot> {
    this.status.errorMessage = null;
    try {
      await this.auth.signInWithSystemBrowser();
      return await this.bootstrapAndSync();
    } catch (err) {
      this.status.errorMessage = err instanceof Error ? err.message : String(err);
      return this.getStatus();
    }
  }

  public signOut(): WindowsSyncStatusSnapshot {
    this.auth.clearSession();
    this.status = {
      ...this.status,
      accountState: 'signedOut',
      email: null,
      displayName: null,
      plan: 'basic',
      trialDaysLeft: null,
      syncLine: 'Signed out',
      devices: [],
      errorMessage: null,
    };
    return this.getStatus();
  }

  public async bootstrapAndSync(): Promise<WindowsSyncStatusSnapshot> {
    try {
      const token = await this.auth.validAccessToken();
      const meta = this.sqlite.getSyncMetadata();
      const meRes = await this.apiFetch('/me', { method: 'GET' }, token, meta.deviceId);
      const me = (await meRes.json()) as {
        user: { id: string; email: string; emailVerified: boolean; displayName: string };
        entitlement: {
          plan: 'basic' | 'pro';
          source: LocalSyncDeviceMetadata['cachedEntitlementSource'];
          status: LocalSyncDeviceMetadata['cachedEntitlementStatus'];
          trialEndsAt?: string | null;
          cloudArchiveUntil?: string | null;
        };
        quota?: { storageBytesUsed: number; storageBytesLimit: number };
      };

      const trialMs = me.entitlement.trialEndsAt ? Date.parse(me.entitlement.trialEndsAt) : null;
      const isPro =
        (me.entitlement.plan === 'pro' &&
          (me.entitlement.status === 'active' || me.entitlement.status === 'grace_period')) ||
        (me.entitlement.source === 'trial' && trialMs !== null && trialMs > Date.now());

      meta.ownerUserId = me.user.id;
      meta.cachedPlan = me.entitlement.plan;
      meta.cachedEntitlementSource = me.entitlement.source;
      meta.cachedEntitlementStatus = me.entitlement.status;
      meta.cachedTrialEndsAtMs = trialMs;
      meta.cachedArchiveUntilMs = me.entitlement.cloudArchiveUntil ? Date.parse(me.entitlement.cloudArchiveUntil) : null;
      this.sqlite.updateSyncMetadata(meta);

      this.status.email = me.user.email;
      this.status.displayName = me.user.displayName;
      this.status.plan = me.entitlement.plan;
      this.status.trialDaysLeft = trialMs && trialMs > Date.now() ? Math.max(1, Math.ceil((trialMs - Date.now()) / 86_400_000)) : null;
      if (me.quota) {
        this.status.storageBytesUsed = me.quota.storageBytesUsed;
        this.status.storageBytesLimit = me.quota.storageBytesLimit;
      }

      // Register Windows device
      await this.apiFetch(
        '/devices/register',
        {
          method: 'POST',
          body: JSON.stringify({
            deviceId: meta.deviceId,
            deviceName: os.hostname(),
            platform: 'windows',
            edition: 'Summon Windows',
            osVersion: `${os.type()} ${os.release()}`,
            appVersion: '1.5.0',
          }),
        },
        token,
        meta.deviceId
      ).catch(() => {});

      if (!me.user.emailVerified) {
        this.status.accountState = 'verificationPending';
        this.status.syncLine = 'Verify your email to activate Cloud Sync';
        return this.getStatus();
      }
      if (!isPro) {
        this.status.accountState = 'syncPausedBasic';
        this.status.syncLine = 'Cloud Sync paused (Basic)';
        return this.getStatus();
      }

      this.status.accountState = 'activePro';
      return await this.syncNow();
    } catch (err) {
      return this.handleError(err);
    }
  }

  public async syncNow(): Promise<WindowsSyncStatusSnapshot> {
    try {
      const token = await this.auth.validAccessToken();
      const meta = this.sqlite.getSyncMetadata();

      // 1. Drain ready outbox in batches of up to 100 mutations (bounded against runaway loops).
      for (let batch = 0; batch < 50; batch++) {
        const ready = this.sqlite.fetchReadyOutbox(100);
        if (ready.length === 0) break;
        this.status.syncLine = `Syncing ${ready.length} changes…`;
        try {
          const pushRes = await this.apiFetch(
            '/sync/push',
            {
              method: 'POST',
              body: JSON.stringify({
                mutations: ready.map((r) => ({
                  mutationId: r.mutationId,
                  entityType: r.entityType,
                  entityId: r.entityId,
                  operation: r.operation,
                  baseRev: r.baseRev,
                  clientTimestamp: new Date(r.clientTimestampMs).toISOString(),
                  changedFields: r.changedFields,
                  payload: JSON.parse(r.payloadJSON),
                })),
              }),
            },
            token,
            meta.deviceId
          );
          const pushed = (await pushRes.json()) as { results: Array<{ mutationId: string }> };
          const ackedIds = (pushed.results ?? []).map((r) => r.mutationId);
          if (ackedIds.length === 0) break;
          this.sqlite.removeOutboxMutations(ackedIds);
          if (ready.length < 100) break;
        } catch (pushErr) {
          const maxRetry = Math.max(...ready.map((r) => r.retryCount), 0);
          const delayMs = Math.min(300_000, Math.pow(2, Math.min(maxRetry, 6)) * 5_000);
          this.sqlite.markOutboxRetry(
            ready.map((r) => r.mutationId),
            delayMs
          );
          throw pushErr;
        }
      }

      // 2. Paginate `/sync/pull` until `hasMore === false` and persist all deltas into SQLite.
      let cursor = meta.syncCursor;
      let appliedRemoteEntities = 0;
      for (let page = 0; page < 100; page++) {
        const pullRes = await this.apiFetch(
          `/sync/pull?cursor=${cursor}&limit=500`,
          { method: 'GET' },
          token,
          meta.deviceId
        );
        const pulled = (await pullRes.json()) as {
          changes: {
            workspaces?: Array<Record<string, unknown>>;
            cards?: Array<Record<string, unknown>>;
            customThemes?: Array<Record<string, unknown>>;
            revisions?: Array<Record<string, unknown>>;
            trash?: Array<Record<string, unknown>>;
          };
          nextCursor: number;
          hasMore?: boolean;
        };

        for (const wsRaw of pulled.changes.workspaces ?? []) {
          const profile = decodeProfile(wsRaw);
          if (!profile) continue;
          this.sqlite.applyPulledProfile(profile, {
            serverRev: Number(wsRaw.serverRev ?? 1),
            fieldTimestamps:
              wsRaw.fieldTimestamps && typeof wsRaw.fieldTimestamps === 'object'
                ? (wsRaw.fieldTimestamps as Record<string, number>)
                : {},
            deletedAtMs: typeof wsRaw.deletedAt === 'string' ? Date.parse(wsRaw.deletedAt) : null,
          });
          appliedRemoteEntities += 1;
        }

        for (const cardRaw of pulled.changes.cards ?? []) {
          const card = decodeCard(cardRaw);
          if (!card) continue;
          this.sqlite.applyPulledCard(card, {
            serverRev: Number(cardRaw.serverRev ?? 1),
            fieldTimestamps:
              cardRaw.fieldTimestamps && typeof cardRaw.fieldTimestamps === 'object'
                ? (cardRaw.fieldTimestamps as Record<string, number>)
                : {},
            deletedAtMs: typeof cardRaw.deletedAt === 'string' ? Date.parse(cardRaw.deletedAt) : null,
          });
          appliedRemoteEntities += 1;
        }

        for (const themeRaw of pulled.changes.customThemes ?? []) {
          if (typeof themeRaw.id !== 'string' || typeof themeRaw.name !== 'string') continue;
          this.sqlite.applyPulledCustomTheme(themeRaw as unknown as CustomTheme, {
            serverRev: Number(themeRaw.serverRev ?? 1),
            deletedAtMs: typeof themeRaw.deletedAt === 'string' ? Date.parse(themeRaw.deletedAt) : null,
          });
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
        }

        for (const trashRaw of pulled.changes.trash ?? []) {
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
        }

        const nextCursor = Math.max(cursor, Number(pulled.nextCursor ?? cursor));
        if (!pulled.hasMore || nextCursor <= cursor) {
          cursor = nextCursor;
          break;
        }
        cursor = nextCursor;
      }

      meta.syncCursor = cursor;
      meta.lastSyncedAtMs = Date.now();
      this.sqlite.updateSyncMetadata(meta);

      if (appliedRemoteEntities > 0) {
        this.onRemoteChangesApplied?.();
      }

      this.status.syncLine = 'Synced · Just now';
      this.status.errorMessage = null;
      return this.getStatus();
    } catch (err) {
      return this.handleError(err);
    }
  }

  public recordCardRevision(card: Card, kind: CardRevisionRecord['revisionKind'] = 'auto', label: string | null = null): CardRevisionRecord | null {
    const meta = this.sqlite.getSyncMetadata();
    const snapshot = makeCardRevisionSnapshot(card);
    const hash = computeRevisionContentHash(snapshot);
    const existing = this.sqlite.fetchRevisions(card.id, false, 1)[0] ?? null;
    const nowMs = Date.now();

    const action = decideCoalescingAction({
      lastRevision: existing
        ? {
            kind: existing.revisionKind,
            deviceId: existing.actorDeviceId,
            createdAtMs: existing.createdAtMs,
            contentHash: existing.contentHash,
          }
        : null,
      newDeviceId: meta.deviceId,
      newTimestampMs: nowMs,
      newContentHash: hash,
      requestedKind: kind,
    });
    if (action === 'skip_noop') return null;

    const record: CardRevisionRecord = {
      id: action === 'update_in_place' && existing ? existing.id : newUpperUUID(),
      cardId: card.id,
      profileId: card.profileId,
      actorDeviceId: meta.deviceId,
      actorDeviceName: os.hostname(),
      revisionKind: kind,
      label: label ?? (action === 'update_in_place' ? existing?.label ?? null : null),
      isPinned: kind === 'named' || (action === 'update_in_place' && Boolean(existing?.isPinned)),
      summary: kind === 'pre_restore' ? 'Saved automatically before restore' : 'Edited card',
      contentHash: hash,
      snapshot,
      conflictDismissed: false,
      syncedToCloud: false,
      createdAtMs: nowMs,
    };
    this.sqlite.upsertRevision(record);
    this.sqlite.pruneRevisionsForCard(card.id, this.isProEntitled());
    return record;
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
    const res = await this.fetchImpl(`${this.apiBaseUrl}${endpointPath}`, {
      ...init,
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'X-Summon-Device-Id': deviceId,
        'Content-Type': 'application/json',
        ...(init.headers ?? {}),
      },
    });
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
      this.status.accountState = 'syncPausedBasic';
      this.status.syncLine = 'Cloud Sync paused (Basic)';
    } else if (typed.status === 403 && typed.code === 'EMAIL_UNVERIFIED') {
      this.status.accountState = 'verificationPending';
      this.status.syncLine = 'Verify your email to activate Cloud Sync';
    } else {
      this.status.syncLine = 'Offline — edits queued locally';
    }
    this.status.errorMessage = typed.message ?? String(err);
    return this.getStatus();
  }
}

import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import { resolveBlurExperimentStrategy } from '../../src/main/backdropBlurService';
import { ImageAssetStore } from '../../src/main/persistence/imageAssetStore';
import { StorePersistence } from '../../src/main/persistence/storePersistence';
import { inspectImportBytes } from '../../src/main/persistence/workspaceExchange';
import {
  SafeStorageLike,
  WindowsAuthSessionManager,
  generatePkcePair,
  parseLoopbackAuthCallback,
} from '../../src/main/sync/authSession';
import { SummonSqliteStore } from '../../src/main/sync/sqliteStore';
import { WindowsSyncCoordinator } from '../../src/main/sync/syncCoordinator';
import { WindowsUpdateService, compareSemver } from '../../src/main/updateService';
import { WorkspaceController } from '../../src/main/workspaceController';
import {
  evaluatePlanCapacity,
  extractSummonDeepLinkFromArgv,
  shouldReplaceEmptySingleWorkspace,
} from '../../src/shared/planCapacityPolicy';
import {
  ALL_CARD_FIELD_GROUPS,
  CardFieldGroup,
  decideCoalescingAction,
  duplicateCardAsLocalOnly,
  makeCardRevisionSnapshot,
  mergeCardDeterministic,
} from '../../src/shared/syncConflictResolver';
import {
  ALL_BACKDROP_BLUR_STYLES,
  resolveBackdropBlurFilterSpec,
} from '../../src/shared/themes';
import {
  CANONICAL_EXPORT_FORMAT,
  CURRENT_EXPORT_VERSION,
  CURRENT_SCHEMA_VERSION,
  Card,
  CustomTheme,
  createFirstLaunchSnapshot,
} from '../../src/shared/types';

const VECTORS_PATH = path.resolve(__dirname, '../../../shared/sync-contract/conflict-test-vectors.json');
const FIXTURES_DIR = path.resolve(__dirname, '../../../shared/test-fixtures');

const tempDirs: string[] = [];
function makeTempDir(): string {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-win-sync-'));
  tempDirs.push(dir);
  return dir;
}

afterEach(() => {
  while (tempDirs.length > 0) {
    fs.rmSync(tempDirs.pop()!, { recursive: true, force: true });
  }
});

describe('Windows SYN06: Shared Golden Vectors, SQLite WAL, Auth0 Loopback & Sync Coordinator', () => {
  it('passes 100% of shared/sync-contract/conflict-test-vectors.json merge & coalescing vectors', () => {
    const raw = JSON.parse(fs.readFileSync(VECTORS_PATH, 'utf8')) as {
      mergeVectors: Array<{
        id: string;
        serverCard: {
          id: string;
          title: string;
          cardDescription: string;
          bodyText: string;
          frameX: number;
          frameY: number;
          serverRev: number;
          deletedAtMs: number | null;
          fieldTimestamps: Record<string, number>;
        };
        incoming: {
          baseRev: number;
          clientTimestampMs: number;
          actorDeviceName: string;
          changedFields: CardFieldGroup[];
          patch: Record<string, string>;
        };
        expected: {
          status: string;
          serverRev: number;
          winningTitle: string;
          winningBodyText: string;
          winningFrameX: number;
          conflictBackupCreated: boolean;
          conflictBackupBodyText: string | null;
          revived: boolean;
        };
      }>;
      coalescingVectors: Array<{
        id: string;
        lastKind: 'auto' | 'named';
        lastDeviceId: string;
        lastCreatedAtMs: number;
        lastContentHash: string;
        newDeviceId: string;
        newTimestampMs: number;
        newContentHash: string;
        requestedKind: 'auto' | 'named';
        expectedAction: string;
      }>;
    };

    for (const vec of raw.mergeVectors) {
      const baseCard: Card = {
        id: vec.serverCard.id,
        profileId: 'PROFILE-1',
        cardType: 'snippet',
        title: vec.serverCard.title,
        cardDescription: vec.serverCard.cardDescription,
        segments: [{ type: 'text', text: vec.serverCard.bodyText }],
        labelMode: 'text',
        showTitleOnCard: true,
        symbolName: null,
        imageAssetId: null,
        terminalDirectory: '',
        terminalCommand: '',
        terminalShell: null,
        showMiniTerminalOnCard: false,
        browserURL: 'https://google.com',
        browserExpandedFrame: null,
        backgroundColorHex: '#FFFFFF',
        foregroundColorHex: '#111111',
        colorPresetId: null,
        isDedicatedVisible: true,
        hasBeenDisplayedOnCanvas: true,
        frame: { x: vec.serverCard.frameX, y: vec.serverCard.frameY, width: 240, height: 144 },
        zIndex: 0,
        createdAt: '2026-11-28T00:00:00Z',
        updatedAt: '2026-11-28T00:00:00Z',
      };
      const incomingCard: Card = {
        ...baseCard,
        title: vec.incoming.patch.title ?? baseCard.title,
        segments: vec.incoming.patch.bodyText
          ? [{ type: 'text', text: vec.incoming.patch.bodyText }]
          : baseCard.segments,
      };
      const out = mergeCardDeterministic(
        {
          card: baseCard,
          serverRev: vec.serverCard.serverRev,
          deletedAtMs: vec.serverCard.deletedAtMs,
          fieldTimestamps: vec.serverCard.fieldTimestamps,
        },
        {
          baseRev: vec.incoming.baseRev,
          clientTimestampMs: vec.incoming.clientTimestampMs,
          actorDeviceId: 'DEV-WIN',
          actorDeviceName: vec.incoming.actorDeviceName,
          changedFields: vec.incoming.changedFields,
          incomingCard,
        }
      );

      expect(out.status, vec.id).toBe(vec.expected.status);
      expect(out.newServerRev, vec.id).toBe(vec.expected.serverRev);
      expect(out.winningCard.title, vec.id).toBe(vec.expected.winningTitle);
      const winBody = out.winningCard.segments.map((s) => (s.type === 'text' ? s.text : '')).join('');
      expect(winBody, vec.id).toBe(vec.expected.winningBodyText);
      expect(out.winningCard.frame.x, vec.id).toBe(vec.expected.winningFrameX);
      expect(Boolean(out.conflictBackup), vec.id).toBe(vec.expected.conflictBackupCreated);
      expect(out.revived, vec.id).toBe(vec.expected.revived);
      if (vec.expected.conflictBackupBodyText) {
        const bBody = out.conflictBackup!.snapshot.segments.map((s) => (s.type === 'text' ? s.text : '')).join('');
        expect(bBody, vec.id).toBe(vec.expected.conflictBackupBodyText);
      }
    }

    for (const vec of raw.coalescingVectors) {
      const action = decideCoalescingAction({
        lastRevision: {
          kind: vec.lastKind,
          deviceId: vec.lastDeviceId,
          createdAtMs: vec.lastCreatedAtMs,
          contentHash: vec.lastContentHash,
        },
        newDeviceId: vec.newDeviceId,
        newTimestampMs: vec.newTimestampMs,
        newContentHash: vec.newContentHash,
        requestedKind: vec.requestedKind,
      });
      expect(action, vec.id).toBe(vec.expectedAction);
    }
  });

  it('runs unified summon.sqlite WAL, legacy JSON import, VACUUM backup, corruption quarantine, and asset union', () => {
    const dir = makeTempDir();
    fs.copyFileSync(path.join(FIXTURES_DIR, 'legacy-mac-store-v1.json'), path.join(dir, 'store.json'));

    const sqlite = new SummonSqliteStore(dir);
    expect(sqlite.importLegacyJsonIfEmpty()).toBe(true);
    const loaded = sqlite.loadWorkspace();
    expect(loaded.portable.profiles[0].name).toBe('Legacy Personal');

    // Protect PNG asset referenced ONLY in trash_items via allReferencedImageAssetIds() union
    const assetHash = 'a'.repeat(64);
    sqlite.upsertTrashItem({
      id: 'TRASH-1',
      itemType: 'card',
      profileId: loaded.portable.profiles[0].id,
      title: 'Deleted Image Card',
      cardType: 'snippet',
      snapshotJSON: JSON.stringify({ imageAssetId: assetHash }),
      deletedByDevice: 'WinPC',
      deletedAtMs: Date.now(),
      expiresAtMs: Date.now() + 86_400_000,
      syncedToCloud: false,
    });
    expect(sqlite.allReferencedImageAssetIds().has(assetHash)).toBe(true);

    sqlite.vacuumInto();
    expect(fs.existsSync(sqlite.preImportBackupPath)).toBe(true);
    sqlite.closeAndCheckpoint();

    // Corrupt summon.sqlite -> automatic quarantine and clean recovery
    fs.writeFileSync(sqlite.dbPath, 'corrupt sqlite bytes', 'utf8');
    const recovered = new SummonSqliteStore(dir);
    expect(recovered.recoveredFromCorruption).toBe(true);
    recovered.closeAndCheckpoint();
  });

  it('encrypts Windows sessions via DPAPI safeStorage, validates PKCE loopback callbacks, and syncs push/pull', async () => {
    const dir = makeTempDir();
    const fakeSafeStorage: SafeStorageLike = {
      isEncryptionAvailable: () => true,
      encryptString: (s) => Buffer.from(`dpapi:${s}`, 'utf8'),
      decryptString: (b) => b.toString('utf8').replace(/^dpapi:/, ''),
    };
    const pkce = generatePkcePair();
    expect(pkce.verifier.length).toBeGreaterThanOrEqual(43);
    expect(() =>
      parseLoopbackAuthCallback('/callback?error=account_link_required&email=a@b.com', 's1')
    ).toThrow(/already exists/i);

    const mockFetch: typeof fetch = async (input, init) => {
      const url = String(input);
      if (url.endsWith('/oauth/token')) {
        return new Response(JSON.stringify({ access_token: 'win-jwt', refresh_token: 'win-ref', expires_in: 900 }), { status: 200 });
      }
      if (url.endsWith('/me')) {
        return new Response(
          JSON.stringify({
            user: { id: 'USER-1', email: 'alex@getsummon.app', emailVerified: true, displayName: 'Alex' },
            entitlement: {
              tier: 'cloud_sync',
              hasLocalPro: true,
              hasCloudSync: true,
              proUnlockedPermanently: false,
              source: 'stripe',
              status: 'active',
              billingInterval: 'annual',
              cancelAtPeriodEnd: false,
              currentPeriodEnd: new Date(Date.now() + 86_400_000 * 365).toISOString(),
            },
          }),
          { status: 200 }
        );
      }
      if (url.endsWith('/devices/register')) {
        return new Response(JSON.stringify({ device: { id: 'DEV' } }), { status: 200 });
      }
      if (url.endsWith('/sync/push')) {
        const body = JSON.parse(String(init?.body ?? '{}')) as { mutations: Array<{ mutationId: string }> };
        return new Response(
          JSON.stringify({ results: body.mutations.map((m) => ({ mutationId: m.mutationId, status: 'applied', serverRev: 1 })), latestCursor: 1 }),
          { status: 200 }
        );
      }
      return new Response(JSON.stringify({ changes: { revisions: [], trash: [] }, nextCursor: 2, hasMore: false }), { status: 200 });
    };

    const auth = new WindowsAuthSessionManager({
      baseDirectory: dir,
      safeStorage: fakeSafeStorage,
      fetchImpl: mockFetch,
      openExternal: async (authUrl) => {
        const u = new URL(authUrl);
        const redirect = u.searchParams.get('redirect_uri')!;
        const state = u.searchParams.get('state')!;
        await fetch(`${redirect}?code=CODE123&state=${state}`);
      },
    });

    const sqlite = new SummonSqliteStore(dir);
    const coordinator = new WindowsSyncCoordinator({ sqlite, auth, fetchImpl: mockFetch });
    const signedIn = await coordinator.signIn();
    expect(signedIn.accountState).toBe('activeCloudSync');
    expect(signedIn.email).toBe('alex@getsummon.app');
    expect(auth.loadSession()?.accessToken).toBe('win-jwt');

    // Verify Option-B local duplicate helper & revision coalescing
    const fresh = createFirstLaunchSnapshot();
    const card: Card = {
      id: 'CARD-1',
      profileId: fresh.portable.profiles[0].id,
      cardType: 'snippet',
      title: 'Deploy',
      cardDescription: '',
      segments: [{ type: 'text', text: 'Run deploy' }],
      labelMode: 'text',
      showTitleOnCard: true,
      symbolName: null,
      imageAssetId: null,
      terminalDirectory: '',
      terminalCommand: '',
      terminalShell: null,
      showMiniTerminalOnCard: false,
      browserURL: 'https://google.com',
      browserExpandedFrame: null,
      backgroundColorHex: '#FFFFFF',
      foregroundColorHex: '#111111',
      colorPresetId: null,
      isDedicatedVisible: true,
      hasBeenDisplayedOnCanvas: true,
      frame: { x: 40, y: 40, width: 240, height: 144 },
      zIndex: 1,
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    };
    const dup = duplicateCardAsLocalOnly(card, new Set(['deploy']));
    expect(dup.title).toBe('Deploy (Local)');
    const rev1 = coordinator.recordCardRevision(card);
    expect(rev1).not.toBeNull();
    expect(makeCardRevisionSnapshot(card).title).toBe('Deploy');
    sqlite.closeAndCheckpoint();
  });

  it('coalesces outbox mutations safely, coalesces concurrent token refreshes, and paginates pull persistence into SQLite', async () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const now = Date.now();

    // 1. Outbox coalescing: unpushed upsert + delete cancels cleanly; pushed upsert -> delete -> upsert keeps 3 ordered rows.
    sqlite.enqueueOutbox({
      mutationId: 'M-UNPUSHED-1',
      entityType: 'card',
      entityId: 'CARD-TEMP',
      operation: 'upsert',
      changedFields: ['title'],
      payloadJSON: '{"title":"Draft"}',
      baseRev: 0,
      clientTimestampMs: now,
      retryCount: 0,
      nextRetryAtMs: 0,
    });
    sqlite.enqueueOutbox({
      mutationId: 'M-UNPUSHED-2',
      entityType: 'card',
      entityId: 'CARD-TEMP',
      operation: 'delete',
      changedFields: [],
      payloadJSON: '{}',
      baseRev: 0,
      clientTimestampMs: now + 1000,
      retryCount: 0,
      nextRetryAtMs: 0,
    });
    expect(sqlite.fetchReadyOutbox()).toHaveLength(0);

    sqlite.enqueueOutbox({
      mutationId: 'M-SEQ-1',
      entityType: 'card',
      entityId: 'CARD-LIVE',
      operation: 'upsert',
      changedFields: ['title'],
      payloadJSON: '{"title":"V1"}',
      baseRev: 1,
      clientTimestampMs: now,
      retryCount: 0,
      nextRetryAtMs: 0,
    });
    sqlite.enqueueOutbox({
      mutationId: 'M-SEQ-2',
      entityType: 'card',
      entityId: 'CARD-LIVE',
      operation: 'delete',
      changedFields: [],
      payloadJSON: '{}',
      baseRev: 1,
      clientTimestampMs: now + 1000,
      retryCount: 0,
      nextRetryAtMs: 0,
    });
    sqlite.enqueueOutbox({
      mutationId: 'M-SEQ-3',
      entityType: 'card',
      entityId: 'CARD-LIVE',
      operation: 'upsert',
      changedFields: ['title'],
      payloadJSON: '{"title":"Restored"}',
      baseRev: 1,
      clientTimestampMs: now + 2000,
      retryCount: 0,
      nextRetryAtMs: 0,
    });
    expect(sqlite.fetchReadyOutbox().map((r) => r.operation)).toEqual(['upsert', 'delete', 'upsert']);
    sqlite.removeOutboxMutations(['M-SEQ-1', 'M-SEQ-2', 'M-SEQ-3']);

    // 2. Concurrent refresh token coalescing fires only 1 `/oauth/token` network call.
    let refreshCalls = 0;
    const pulledWsId = '11111111-1111-4111-8111-111111111111';
    const pulledCardId = '22222222-2222-4222-8222-222222222222';
    const mockFetch: typeof fetch = async (input) => {
      const url = String(input);
      if (url.endsWith('/oauth/token')) {
        refreshCalls += 1;
        await new Promise((r) => setTimeout(r, 15));
        return new Response(
          JSON.stringify({ access_token: 'fresh-jwt', refresh_token: 'rot-ref-2', expires_in: 900 }),
          { status: 200 }
        );
      }
      if (url.includes('/sync/pull?cursor=0')) {
        return new Response(
          JSON.stringify({
            changes: {
              workspaces: [
                {
                  id: pulledWsId,
                  name: 'Synced Cloud WS',
                  creationOrder: 5,
                  masterListFrame: { x: 20, y: 20, width: 320, height: 520 },
                  masterListScrollOffset: 0,
                  serverRev: 2,
                  createdAt: '2026-11-29T10:00:00Z',
                },
              ],
            },
            nextCursor: 10,
            hasMore: true,
          }),
          { status: 200 }
        );
      }
      return new Response(
        JSON.stringify({
          changes: {
            cards: [
              {
                id: pulledCardId,
                profileId: pulledWsId,
                cardType: 'snippet',
                title: 'Pulled From Cloud',
                cardDescription: '',
                segments: [{ type: 'text', text: 'Cloud body' }],
                labelMode: 'text',
                showTitleOnCard: true,
                backgroundColorHex: '#2B2F3A',
                foregroundColorHex: '#FFFFFF',
                isDedicatedVisible: true,
                hasBeenDisplayedOnCanvas: true,
                frame: { x: 40, y: 40, width: 240, height: 144 },
                zIndex: 1,
                serverRev: 3,
                createdAt: '2026-11-29T10:01:00Z',
                updatedAt: '2026-11-29T10:01:00Z',
              },
            ],
          },
          nextCursor: 11,
          hasMore: false,
        }),
        { status: 200 }
      );
    };

    const auth = new WindowsAuthSessionManager({ baseDirectory: dir, fetchImpl: mockFetch });
    auth.saveSession({
      accessToken: 'expired-jwt',
      refreshToken: 'rot-ref-1',
      idToken: null,
      expiresAtMs: Date.now() - 10_000,
    });
    const [t1, t2] = await Promise.all([auth.validAccessToken(), auth.validAccessToken()]);
    expect(t1).toBe('fresh-jwt');
    expect(t2).toBe('fresh-jwt');
    expect(refreshCalls).toBe(1);

    // 3. Paginated pull persists both page 1 (workspace) and page 2 (card) into SQLite.
    const coordinator = new WindowsSyncCoordinator({ sqlite, auth, fetchImpl: mockFetch });
    await coordinator.syncNow();
    const loaded = sqlite.loadWorkspace();
    expect(loaded.portable.profiles.some((p) => p.id === pulledWsId && p.name === 'Synced Cloud WS')).toBe(true);
    expect(loaded.portable.cards.some((c) => c.id === pulledCardId && c.title === 'Pulled From Cloud')).toBe(true);
    expect(loaded.syncMetadata.syncCursor).toBe(11);
    sqlite.closeAndCheckpoint();
  });

  it('runs WorkspaceController live on summon.sqlite with plan caps, version history restore, 30-day trash, outbox, and custom theme CRUD', () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const persistence = new StorePersistence(dir);
    const images = new ImageAssetStore(dir);
    let proEntitled = false;
    let outboxEnabled = true;
    const deltas: string[] = [];

    const controller = new WorkspaceController(persistence, images, {
      sqliteStore: sqlite,
      enforcePlanLimits: true,
      hasLocalPro: () => proEntitled,
      hasCloudSync: () => outboxEnabled,
      isSyncOutboxEnabled: () => outboxEnabled,
    });
    controller.subscribeDelta((d) => deltas.push(d.kind));

    const usable = { width: 1280, height: 800 };

    // 1. Summon Free workspace cap (max 1)
    const p2Blocked = controller.applyMutation({ type: 'createProfile', name: 'Work', usableSize: usable });
    expect(p2Blocked.ok).toBe(false);
    expect(p2Blocked.error).toMatch(/1 workspace/i);

    // 2. Create card, edit, save named revision, edit again, restore -> pre_restore snapshot created
    const created = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: usable,
      initialTitle: 'Prompt V1',
    });
    expect(created.ok && created.createdCardId).toBeTruthy();
    const cardId = created.createdCardId!;
    controller.applyMutation({
      type: 'updateCard',
      cardId,
      patch: { segments: [{ type: 'text', text: 'Original body text' }] },
    });
    const named = controller.saveNamedRevision(cardId, 'Milestone 1');
    expect(named.ok).toBe(true);

    const revs = sqlite.fetchRevisions(cardId, true);
    expect(revs).toHaveLength(1);
    expect(revs[0].label).toBe('Milestone 1');

    controller.applyMutation({
      type: 'updateCard',
      cardId,
      patch: { title: 'Prompt V2', segments: [{ type: 'text', text: 'Edited body text' }] },
    });
    expect(controller.getCard(cardId)?.title).toBe('Prompt V2');

    const restored = controller.restoreRevision(cardId, revs[0].id);
    expect(restored.ok).toBe(true);
    expect(controller.getCard(cardId)?.title).toBe('Prompt V1');
    expect(sqlite.fetchRevisions(cardId, false).some((r) => r.revisionKind === 'pre_restore')).toBe(true);

    // 3. Soft-delete into 30-day Trash & restore back onto canvas
    const deleted = controller.applyMutation({ type: 'deleteCard', cardId, forceRemoveReferences: false });
    expect(deleted.ok).toBe(true);
    expect(controller.getCard(cardId)).toBeUndefined();
    const trashItems = sqlite.fetchTrashItems();
    expect(trashItems.some((t) => t.title === 'Prompt V1')).toBe(true);
    const restoreTrash = controller.restoreTrashItem(trashItems[0].id);
    expect(restoreTrash.ok).toBe(true);
    expect(controller.getCard(cardId)?.title).toBe('Prompt V1');

    // 4. Custom theme save, rename & duplicate round-trip
    const customTheme: CustomTheme = {
      id: 'CUSTOM-TEST-1',
      name: 'Studio Midnight',
      baseThemeId: 'studio',
      surfaceEffect: 'prismGlass',
      backdropBlurStyle: 'etchedGlass',
      backdropBlurIntensity: 0.6,
      backdropTintLight: 0.2,
      backdropTintDark: 0.45,
      runningGlowColorHex: '#34D399',
      overrides: { darkAccentHex: '#22D3EE' },
      createdAt: '2026-11-30T00:00:00Z',
      updatedAt: '2026-11-30T00:00:00Z',
    };
    expect(controller.applyMutation({ type: 'saveCustomTheme', theme: customTheme }).ok).toBe(true);
    expect(controller.applyMutation({ type: 'renameCustomTheme', themeId: 'CUSTOM-TEST-1', name: 'Renamed Glass' }).ok).toBe(true);
    expect(controller.applyMutation({ type: 'duplicateCustomTheme', themeId: 'CUSTOM-TEST-1' }).ok).toBe(true);
    expect(controller.getPortableSettings().customThemes).toHaveLength(2);
    expect(controller.getPortableSettings().customThemes[0].name).toBe('Renamed Glass');

    // 5. Outbox received mutations & Activity Log recorded entries
    expect(sqlite.fetchReadyOutbox().length).toBeGreaterThan(0);
    expect(sqlite.fetchActivity(controller.getActiveProfileId()).length).toBeGreaterThan(0);

    // 6. Pro entitlement unlocks > 1 workspace & reloadFromSqlite emits fullReset
    proEntitled = true;
    outboxEnabled = false;
    expect(controller.applyMutation({ type: 'createProfile', name: 'Fourth Pro', usableSize: usable }).ok).toBe(true);
    controller.reloadFromSqlite();
    expect(deltas).toContain('fullReset');

    sqlite.closeAndCheckpoint();
  });

  it('resolves EXP-W2-BLUR filter specs across all 6 presets with Reduce Transparency fallback & validates WindowsUpdateService', async () => {
    for (const style of ALL_BACKDROP_BLUR_STYLES) {
      const reduced = resolveBackdropBlurFilterSpec(style, 0.8, true);
      expect(reduced.blurPx, style).toBe(0);
      expect(reduced.hasEtchedGrain, style).toBe(false);
    }
    const mist = resolveBackdropBlurFilterSpec('softMist', 0.5, false, true);
    const clear = resolveBackdropBlurFilterSpec('clearFrost', 0.5, false, true);
    const vibrant = resolveBackdropBlurFilterSpec('appleVibrancy', 0.5, false, true);
    const etched = resolveBackdropBlurFilterSpec('etchedGlass', 0.5, false, true);
    const cinema = resolveBackdropBlurFilterSpec('cinemaBokeh', 0.5, false, true);

    expect(resolveBackdropBlurFilterSpec('none', 1, false).blurPx).toBe(0);
    expect(mist.blurPx).toBeLessThan(clear.blurPx - 6);
    expect(mist.mistHazeOpacity).toBeGreaterThan(0.03);
    expect(vibrant.saturate).toBeGreaterThan(1.85);
    expect(vibrant.vibrancySheenOpacity).toBeGreaterThan(0.03);
    expect(etched.hasEtchedGrain).toBe(true);
    expect(etched.etchedMatteLiftOpacity).toBeGreaterThan(0.02);
    expect(cinema.blurPx).toBeGreaterThan(clear.blurPx * 2.2);
    expect(cinema.cinemaVignetteOpacity).toBeGreaterThan(0.05);
    expect(resolveBlurExperimentStrategy('snapshot-filter')).toBe('snapshot-filter');
    expect(resolveBlurExperimentStrategy(undefined)).toBe('dwm-acrylic');

    expect(compareSemver('1.2.0', '1.1.9')).toBeGreaterThan(0);
    expect(compareSemver('1.0.0', '1.0.0')).toBe(0);

    // Privacy invariant: unconfigured update service makes ZERO network calls
    let networkCalls = 0;
    const disabledUpdater = new WindowsUpdateService({
      currentVersion: '1.0.0',
      feedUrl: null,
      fetchImpl: async () => {
        networkCalls += 1;
        return new Response('{}', { status: 200 });
      },
    });
    const disabledStatus = await disabledUpdater.checkForUpdates();
    expect(disabledStatus.enabled).toBe(false);
    expect(disabledStatus.state).toBe('disabled');
    expect(networkCalls).toBe(0);

    // Configured HTTPS update feed detects newer release, strictly validates HTTPS downloadUrl, and never falsely arms install-on-quit
    const enabledUpdater = new WindowsUpdateService({
      currentVersion: '1.0.0',
      feedUrl: 'https://updates.getsummon.app/windows/latest.json',
      fetchImpl: async () =>
        new Response(
          JSON.stringify({
            version: '1.2.0',
            downloadUrl: 'https://updates.getsummon.app/releases/Summon-1.2.0.exe',
            notes: 'Windows W3 polish',
          }),
          { status: 200 }
        ),
    });
    const availableStatus = await enabledUpdater.checkForUpdates();
    expect(availableStatus.enabled).toBe(true);
    expect(availableStatus.state).toBe('updateAvailable');
    expect(availableStatus.availableVersion).toBe('1.2.0');
    expect(availableStatus.releaseUrl).toBe('https://updates.getsummon.app/releases/Summon-1.2.0.exe');
    expect(availableStatus.deferredInstallArmed).toBe(false);

    // Non-HTTPS downloadUrl (javascript:, http:) is stripped to null
    const unsafeUrlUpdater = new WindowsUpdateService({
      currentVersion: '1.0.0',
      feedUrl: 'https://updates.getsummon.app/windows/latest.json',
      fetchImpl: async () =>
        new Response(
          JSON.stringify({ version: '1.2.0', downloadUrl: 'javascript:alert(1)' }),
          { status: 200 }
        ),
    });
    const unsafeStatus = await unsafeUrlUpdater.checkForUpdates();
    expect(unsafeStatus.state).toBe('updateAvailable');
    expect(unsafeStatus.releaseUrl).toBeNull();
  });

  it('emits canonical sync outbox field groups, updates serverRev on push ack, and deduplicates concurrent syncNow()', async () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const controller = new WorkspaceController(new StorePersistence(dir), new ImageAssetStore(dir), {
      sqliteStore: sqlite,
      isSyncOutboxEnabled: () => true,
    });
    const usable = { width: 1280, height: 800 };
    const created = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: usable,
      initialTitle: 'Sync Canonical',
    });
    const cardId = created.createdCardId!;
    controller.applyMutation({
      type: 'updateCard',
      cardId,
      patch: {
        cardDescription: 'Updated desc',
        segments: [{ type: 'text', text: 'Updated body' }],
        frame: { x: 100, y: 120, width: 260, height: 150 },
        terminalDirectory: '~/dev',
        browserURL: 'https://example.com',
      },
    });

    const outbox = sqlite.fetchReadyOutbox().filter((m) => m.entityType === 'card' && m.entityId === cardId);
    expect(outbox).toHaveLength(1);
    const validCardGroups = new Set<string>(ALL_CARD_FIELD_GROUPS);
    for (const fg of outbox[0].changedFields) {
      expect(validCardGroups.has(fg), `invalid field group "${fg}"`).toBe(true);
    }
    expect(outbox[0].changedFields).toContain('frame');
    expect(outbox[0].changedFields).toContain('segments');
    expect(outbox[0].changedFields).toContain('cardDescription');
    expect(outbox[0].changedFields).toContain('terminalConfig');
    expect(outbox[0].changedFields).toContain('browserConfig');

    let pushCount = 0;
    const mockFetch: typeof fetch = async (input, init) => {
      const url = String(input);
      if (url.endsWith('/sync/push')) {
        pushCount += 1;
        await new Promise((r) => setTimeout(r, 25));
        const body = JSON.parse(String(init?.body ?? '{}')) as { mutations: Array<{ mutationId: string }> };
        return new Response(
          JSON.stringify({
            results: body.mutations.map((m) => ({ mutationId: m.mutationId, status: 'applied', serverRev: 7 })),
            latestCursor: 5,
          }),
          { status: 200 }
        );
      }
      return new Response(JSON.stringify({ changes: {}, nextCursor: 5, hasMore: false }), { status: 200 });
    };

    const auth = new WindowsAuthSessionManager({ baseDirectory: dir, fetchImpl: mockFetch });
    auth.saveSession({
      accessToken: 'live-jwt',
      refreshToken: 'live-ref',
      idToken: null,
      expiresAtMs: Date.now() + 600_000,
    });
    const coordinator = new WindowsSyncCoordinator({ sqlite, auth, fetchImpl: mockFetch });

    // Single-flight deduplication: two overlapping syncNow() calls execute only ONE /sync/push
    await Promise.all([coordinator.syncNow(), coordinator.syncNow()]);
    expect(pushCount).toBe(1);
    expect(sqlite.fetchReadyOutbox()).toHaveLength(0);
    expect(sqlite.getCardServerRev(cardId)).toBe(7);
    sqlite.closeAndCheckpoint();
  });

  it('rejects cyclic Version History restores and handles colliding Trash card restore IDs safely', () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const controller = new WorkspaceController(new StorePersistence(dir), new ImageAssetStore(dir), {
      sqliteStore: sqlite,
      isSyncOutboxEnabled: () => true,
    });
    const usable = { width: 1280, height: 800 };

    const cardAId = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: usable,
      initialTitle: 'Card A',
    }).createdCardId!;
    const cardBId = controller.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: usable,
      initialTitle: 'Card B',
    }).createdCardId!;

    // A -> B, save named revision on A
    expect(
      controller.applyMutation({
        type: 'updateCard',
        cardId: cardAId,
        patch: { segments: [{ type: 'reference', reference: { targetCardId: cardBId, occurrenceId: 'OCC-1' } }] },
      }).ok
    ).toBe(true);
    expect(controller.saveNamedRevision(cardAId, 'A points to B').ok).toBe(true);
    const revId = sqlite.fetchRevisions(cardAId, true)[0].id;

    // Remove A -> B, then add B -> A
    expect(
      controller.applyMutation({
        type: 'updateCard',
        cardId: cardAId,
        patch: { segments: [{ type: 'text', text: 'Plain A' }] },
      }).ok
    ).toBe(true);
    expect(
      controller.applyMutation({
        type: 'updateCard',
        cardId: cardBId,
        patch: { segments: [{ type: 'reference', reference: { targetCardId: cardAId, occurrenceId: 'OCC-2' } }] },
      }).ok
    ).toBe(true);

    // Attempting to restore A's older revision (A -> B) must fail because B -> A now exists
    const restoreRes = controller.restoreRevision(cardAId, revId);
    expect(restoreRes.ok).toBe(false);
    expect(restoreRes.error).toMatch(/circular reference/i);
    expect(controller.getCard(cardAId)?.segments).toEqual([{ type: 'text', text: 'Plain A' }]);

    // Trash restore with colliding card ID allocates a fresh ID cleanly and enqueues it
    const activeProfileId = controller.getActiveProfileId();
    const existingCardB = controller.getCard(cardBId)!;
    sqlite.upsertTrashItem({
      id: 'TRASH-COLLIDE-1',
      itemType: 'card',
      profileId: activeProfileId,
      title: 'Colliding Clone',
      cardType: 'snippet',
      snapshotJSON: JSON.stringify({ ...existingCardB, title: 'Restored From Collision' }),
      deletedByDevice: 'WinPC',
      deletedAtMs: Date.now(),
      expiresAtMs: Date.now() + 86_400_000,
      syncedToCloud: false,
    });
    const trashRes = controller.restoreTrashItem('TRASH-COLLIDE-1');
    expect(trashRes.ok).toBe(true);
    const allCards = controller.getPortableSnapshot().cards;
    const restoredClone = allCards.find((c) => c.title === 'Restored From Collision');
    expect(restoredClone).toBeDefined();
    expect(restoredClone!.id).not.toBe(cardBId);
    expect(sqlite.fetchReadyOutbox().some((m) => m.entityType === 'card' && m.entityId === restoredClone!.id)).toBe(true);
    sqlite.closeAndCheckpoint();
  });

  it('pre-validates imports before staging PNGs, preserves customThemes on replaceWorkspace when unchecked, and enqueues additive imports', () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const images = new ImageAssetStore(dir);
    let proEntitled = false;

    const controller = new WorkspaceController(new StorePersistence(dir), images, {
      sqliteStore: sqlite,
      enforcePlanLimits: true,
      hasLocalPro: () => proEntitled,
      hasCloudSync: () => true,
      isSyncOutboxEnabled: () => true,
    });

    const existingTheme: CustomTheme = {
      id: 'CUSTOM-KEEP-1',
      name: 'Keep Me',
      baseThemeId: 'studio',
      surfaceEffect: 'prismGlass',
      backdropBlurStyle: 'softMist',
      backdropBlurIntensity: 0.4,
      backdropTintLight: 0.2,
      backdropTintDark: 0.4,
      runningGlowColorHex: '#34D399',
      overrides: {},
      createdAt: '2026-11-30T00:00:00Z',
      updatedAt: '2026-11-30T00:00:00Z',
    };
    expect(controller.applyMutation({ type: 'saveCustomTheme', theme: existingTheme }).ok).toBe(true);
    expect(controller.applyMutation({ type: 'updatePortableSettings', patch: { themeId: 'nordic' } }).ok).toBe(true);

    // Construct an export payload with 4 profiles (exceeds Basic cap of 3) + embedded 16x16 PNG
    const validPngBase64 =
      'iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAAGUlEQVR4nGOwbvr2nxLMMGrAqAGjBgwXAwCGGLIfFYFKqwAAAABJRU5ErkJggg==';
    const pngHash = '8a45727c554848f4072b3f11420b103b8e593abc464861977b3273a815b737e1';
    const fourProfiles = [0, 1, 2, 3].map((i) => ({
      id: `00000000-0000-4000-8000-00000000000${i + 1}`,
      name: `Imported ${i + 1}`,
      creationOrder: i,
      masterListFrame: { x: 20, y: 20, width: 320, height: 520 },
      masterListScrollOffset: 0,
      createdAt: '2026-11-30T00:00:00Z',
    }));
    const rawPayload = Buffer.from(
      JSON.stringify({
        format: CANONICAL_EXPORT_FORMAT,
        exportVersion: CURRENT_EXPORT_VERSION,
        schemaVersion: CURRENT_SCHEMA_VERSION,
        exportedAt: '2026-11-30T00:00:00Z',
        sourceOS: 'macos',
        scope: 'workspace',
        profiles: fourProfiles,
        cards: [
          {
            id: '10000000-0000-4000-8000-000000000001',
            profileId: fourProfiles[0].id,
            cardType: 'snippet',
            title: 'With Missing Image',
            cardDescription: '',
            segments: [{ type: 'text', text: 'Hello' }],
            labelMode: 'image',
            showTitleOnCard: true,
            symbolName: null,
            imageAssetId: 'f'.repeat(64), // missing from embeddedImages -> must fall back to 'text'
            terminalDirectory: '',
            terminalCommand: '',
            terminalShell: null,
            showMiniTerminalOnCard: false,
            browserURL: 'https://google.com',
            browserExpandedFrame: null,
            backgroundColorHex: '#FFFFFF',
            foregroundColorHex: '#111111',
            colorPresetId: null,
            isDedicatedVisible: true,
            hasBeenDisplayedOnCanvas: true,
            frame: { x: 40, y: 40, width: 240, height: 144 },
            zIndex: 1,
            createdAt: '2026-11-30T00:00:00Z',
            updatedAt: '2026-11-30T00:00:00Z',
          },
        ],
        customThemes: [],
        embeddedAssets: {
          [pngHash]: validPngBase64,
        },
      }),
      'utf8'
    );
    const validated = inspectImportBytes(rawPayload);

    // 1. Basic plan cap MUST reject BEFORE staging PNGs (zero orphan files written to assets/)
    expect(() =>
      controller.commitValidatedImport(validated, {
        mode: 'importAsNewProfiles',
        importCustomThemes: false,
        applyImportedActiveTheme: false,
      })
    ).toThrow(/1 workspace/i);
    const assetsDir = path.join(dir, 'assets');
    expect(fs.existsSync(assetsDir) ? fs.readdirSync(assetsDir) : []).toHaveLength(0);

    // 2. Unlock Pro: replaceWorkspace with importCustomThemes=false & applyImportedActiveTheme=false
    //    preserves existing customThemes & themeId, falls back missing-image labelMode to 'text', and enqueues outbox.
    proEntitled = true;
    sqlite.removeOutboxMutations(sqlite.fetchReadyOutbox().map((m) => m.mutationId));
    const replaceRes = controller.commitValidatedImport(validated, {
      mode: 'replaceWorkspace',
      importCustomThemes: false,
      applyImportedActiveTheme: false,
    });
    expect(replaceRes.importedProfileCount).toBe(4);
    expect(controller.getPortableSettings().customThemes.some((t) => t.id === 'CUSTOM-KEEP-1')).toBe(true);
    expect(controller.getPortableSettings().themeId).toBe('nordic');
    const replacedCard = controller.getCard('10000000-0000-4000-8000-000000000001');
    expect(replacedCard?.labelMode).toBe('text');
    expect(replacedCard?.imageAssetId).toBeNull();
    expect(sqlite.fetchReadyOutbox().some((m) => m.entityType === 'card' && m.operation === 'upsert')).toBe(true);

    // 3. Additive mode enqueues ONLY newly added cards into outbox without deleting existing cards
    sqlite.removeOutboxMutations(sqlite.fetchReadyOutbox().map((m) => m.mutationId));
    const addRes = controller.commitValidatedImport(validated, {
      mode: 'addIntoActiveProfile',
      importCustomThemes: false,
      applyImportedActiveTheme: false,
    });
    expect(addRes.importedCardCount).toBe(1);
    const addOutbox = sqlite.fetchReadyOutbox();
    expect(addOutbox).toHaveLength(1);
    expect(addOutbox[0].entityType).toBe('card');
    expect(addOutbox[0].operation).toBe('upsert');

    // 4. replaceWorkspace with importCustomThemes=true enqueues deletes for removed custom themes
    sqlite.removeOutboxMutations(sqlite.fetchReadyOutbox().map((m) => m.mutationId));
    controller.commitValidatedImport(validated, {
      mode: 'replaceWorkspace',
      importCustomThemes: true,
      applyImportedActiveTheme: false,
    });
    expect(controller.getPortableSettings().customThemes).toHaveLength(0);
    expect(
      sqlite
        .fetchReadyOutbox()
        .some((m) => m.entityType === 'custom_theme' && m.entityId === 'CUSTOM-KEEP-1' && m.operation === 'delete')
    ).toBe(true);
    sqlite.closeAndCheckpoint();
  });

  it('registers device before /me with DEVICE_ID_CONFLICT rotation, syncs preferences & verified PNG assets, and requires fresh auth + confirm DELETE on account deletion', async () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const images = new ImageAssetStore(dir);

    // Seed an untouched first-launch default placeholder profile so pulling remote workspaces drops it cleanly
    const initial = createFirstLaunchSnapshot();
    sqlite.replaceWorkspaceAtomic(initial.portable, initial.local, sqlite.getSyncMetadata());
    const untouchedDefaultId = initial.portable.profiles[0].id;
    const initialDeviceId = sqlite.getSyncMetadata().deviceId;

    // Valid 1x1 PNG bytes for verified asset download + tampered bytes for SHA-256 tamper rejection
    const validPng = Buffer.from(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      'base64'
    );
    const validAssetId = crypto.createHash('sha256').update(validPng).digest('hex');
    const tamperedAssetId = 'a'.repeat(64);
    expect(images.storeVerifiedAsset(tamperedAssetId, validPng)).toBe(false);

    const callOrder: string[] = [];
    const registerDeviceIds: string[] = [];
    const seenAuthUrls: string[] = [];
    let deleteRequestBody: Record<string, unknown> | null = null;

    const remoteWsId = '33333333-3333-4333-8333-333333333333';
    const remoteCardId = '44444444-4444-4444-8444-444444444444';

    const mockFetch: typeof fetch = async (input, init) => {
      const url = String(input);
      if (url.endsWith('/oauth/token')) {
        return new Response(
          JSON.stringify({ access_token: 'fresh-win-jwt', refresh_token: 'win-ref-2', expires_in: 900 }),
          { status: 200 }
        );
      }
      if (url.endsWith('/devices/register')) {
        callOrder.push('/devices/register');
        const body = JSON.parse(String(init?.body ?? '{}')) as { deviceId: string };
        registerDeviceIds.push(body.deviceId);
        if (registerDeviceIds.length === 1) {
          return new Response(
            JSON.stringify({ error: { code: 'DEVICE_ID_CONFLICT', message: 'Device belongs to another account' } }),
            { status: 403 }
          );
        }
        return new Response(JSON.stringify({ device: { id: body.deviceId } }), { status: 200 });
      }
      if (url.endsWith('/me')) {
        callOrder.push('/me');
        return new Response(
          JSON.stringify({
            user: { id: 'USER-2', email: 'mike@getsummon.app', emailVerified: true, displayName: 'Mike' },
            entitlement: {
              tier: 'cloud_sync',
              hasLocalPro: true,
              hasCloudSync: true,
              proUnlockedPermanently: false,
              source: 'stripe',
              status: 'active',
            },
          }),
          { status: 200 }
        );
      }
      if (url.endsWith('/devices')) {
        callOrder.push('/devices');
        return new Response(
          JSON.stringify({
            devices: [
              {
                id: registerDeviceIds[1] ?? initialDeviceId,
                deviceName: 'Windows-PC',
                platform: 'windows',
                edition: 'Summon Windows',
                osVersion: 'Windows 11',
                appVersion: '1.5.0',
                lastSyncedAt: '2026-11-30T20:00:00Z',
              },
            ],
          }),
          { status: 200 }
        );
      }
      if (url.includes('/sync/pull')) {
        return new Response(
          JSON.stringify({
            changes: {
              workspaces: [
                {
                  id: remoteWsId,
                  name: 'Mac Studio Workspace',
                  creationOrder: 0,
                  masterListFrame: { x: 24, y: 24, width: 320, height: 520 },
                  masterListScrollOffset: 0,
                  serverRev: 4,
                  createdAt: '2026-11-30T00:00:00Z',
                },
              ],
              cards: [
                {
                  id: remoteCardId,
                  profileId: remoteWsId,
                  cardType: 'snippet',
                  title: 'Icon Card',
                  cardDescription: '',
                  segments: [{ type: 'text', text: 'Synced PNG card' }],
                  labelMode: 'image',
                  showTitleOnCard: true,
                  imageAssetId: validAssetId,
                  backgroundColorHex: '#FFFFFF',
                  foregroundColorHex: '#111111',
                  isDedicatedVisible: true,
                  hasBeenDisplayedOnCanvas: true,
                  frame: { x: 40, y: 40, width: 240, height: 144 },
                  zIndex: 1,
                  serverRev: 5,
                  createdAt: '2026-11-30T00:00:00Z',
                  updatedAt: '2026-11-30T00:00:00Z',
                },
              ],
              preferences: {
                activeAppearance: { themeId: 'tokyoNight', appearanceMode: 'dark' },
                ergonomics: { recentCardTypes: ['terminal', 'snippet'] },
              },
            },
            nextCursor: 9,
            hasMore: false,
          }),
          { status: 200 }
        );
      }
      if (url.endsWith('/assets/presign-download') && init?.method === 'POST') {
        const body = JSON.parse(String(init?.body ?? '{}')) as { hashes?: string[] };
        expect(body.hashes).toContain(validAssetId);
        return new Response(
          JSON.stringify({
            downloadUrls: [{ sha256: validAssetId, getUrl: 'https://s3.mock.local/asset.png', expiresInSeconds: 300 }],
            missing: [],
          }),
          { status: 200 }
        );
      }
      if (url === 'https://s3.mock.local/asset.png') {
        return new Response(new Uint8Array(validPng), { status: 200 });
      }
      if (url.endsWith('/account') && init?.method === 'DELETE') {
        deleteRequestBody = JSON.parse(String(init?.body ?? '{}')) as Record<string, unknown>;
        return new Response(JSON.stringify({ ok: true }), { status: 200 });
      }
      return new Response(JSON.stringify({ ok: true }), { status: 200 });
    };

    const auth = new WindowsAuthSessionManager({
      baseDirectory: dir,
      fetchImpl: mockFetch,
      openExternal: async (authUrl) => {
        seenAuthUrls.push(authUrl);
        const u = new URL(authUrl);
        const redirect = u.searchParams.get('redirect_uri')!;
        const state = u.searchParams.get('state')!;
        await fetch(`${redirect}?code=FRESH_CODE&state=${state}`);
      },
    });
    auth.saveSession({
      accessToken: 'existing-jwt',
      refreshToken: 'existing-ref',
      idToken: null,
      expiresAtMs: Date.now() + 600_000,
    });

    const coordinator = new WindowsSyncCoordinator({
      sqlite,
      auth,
      imageStore: images,
      fetchImpl: mockFetch,
    });

    const bootstrapped = await coordinator.bootstrapAndSync();
    expect(bootstrapped.accountState).toBe('activeCloudSync');
    // Device registered BEFORE /me, rotated on 403 DEVICE_ID_CONFLICT, and populated devices list
    expect(callOrder.slice(0, 4)).toEqual(['/devices/register', '/devices/register', '/me', '/devices']);
    expect(registerDeviceIds[0]).toBe(initialDeviceId);
    expect(registerDeviceIds[1]).not.toBe(initialDeviceId);
    expect(bootstrapped.devices).toHaveLength(1);
    expect(bootstrapped.devices[0].deviceName).toBe('Windows-PC');

    // Placeholder dropped, ergonomics synced while activeAppearance stayed local (opt-in OFF), PNG asset verified & saved
    const loaded = sqlite.loadWorkspace();
    expect(loaded.portable.profiles.some((p) => p.id === untouchedDefaultId)).toBe(false);
    expect(loaded.portable.profiles.some((p) => p.id === remoteWsId)).toBe(true);
    expect(loaded.portable.settings.recentCardTypes).toEqual(['terminal', 'snippet']);
    expect(loaded.portable.settings.themeId).not.toBe('tokyoNight');
    expect(images.hasAsset(validAssetId)).toBe(true);

    // Enqueue a pending outbox row and test Guideline 5.1.1(v) deleteAccount
    sqlite.enqueueOutbox({
      mutationId: 'M-PRE-DEL',
      entityType: 'card',
      entityId: remoteCardId,
      operation: 'upsert',
      changedFields: ['title'],
      payloadJSON: '{"title":"Pending"}',
      baseRev: 5,
      clientTimestampMs: Date.now(),
      retryCount: 0,
      nextRetryAtMs: 0,
    });
    const deviceIdBeforeDelete = sqlite.getSyncMetadata().deviceId;
    const delRes = await coordinator.deleteAccount();
    expect(delRes.ok).toBe(true);
    expect(delRes.status.accountState).toBe('signedOut');
    expect(seenAuthUrls.some((u) => u.includes('max_age=0') && u.includes('prompt=login'))).toBe(true);
    expect(deleteRequestBody).toEqual({ confirm: 'DELETE' });
    expect(sqlite.fetchReadyOutbox()).toHaveLength(0);
    expect(sqlite.getSyncMetadata().deviceId).not.toBe(deviceIdBeforeDelete);
    expect(sqlite.getSyncMetadata().ownerUserId).toBeNull();
    expect(sqlite.getSyncMetadata().syncCursor).toBe(0);
    expect(sqlite.getCardServerRev(remoteCardId)).toBe(0);
    // Local card stays preserved on disk
    expect(sqlite.loadWorkspace().portable.cards.some((c) => c.id === remoteCardId)).toBe(true);
    sqlite.closeAndCheckpoint();
  });

  it('batches asset presign-upload, clears purged Trash on pull, normalizes terminal paths & drafts, falls back to baseThemeId, and enqueues preferences/revision/trash outbox mutations', async () => {
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const images = new ImageAssetStore(dir);
    const controller = new WorkspaceController(new StorePersistence(dir), images, {
      sqliteStore: sqlite,
      isSyncOutboxEnabled: () => true,
    });
    const usable = { width: 1280, height: 800 };

    // 1. Store a real PNG asset, create a card referencing it, normalize home terminalDirectory, and auto-clear draft on title commit.
    const validPng = Buffer.from(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      'base64'
    );
    const assetHash = crypto.createHash('sha256').update(validPng).digest('hex');
    expect(images.storeVerifiedAsset(assetHash, validPng)).toBe(true);

    const created = controller.applyMutation({
      type: 'createCard',
      cardType: 'terminal',
      usableSize: usable,
      initialTitle: 'Draft Terminal',
    });
    const cardId = created.createdCardId!;
    const activeProfileId = controller.getActiveProfileId();
    controller.applyMutation({
      type: 'setDraft',
      draft: { cardId, profileId: activeProfileId, unfinishedTitle: 'Unsaved Title', updatedAt: '2026-12-01T00:00:00Z' },
    });
    expect(controller.getLocalSettings().drafts).toHaveLength(1);

    const homeSubdir = path.join(os.homedir(), 'projects', 'summon-app');
    controller.applyMutation({
      type: 'updateCard',
      cardId,
      patch: { title: 'Committed Terminal', terminalDirectory: homeSubdir, imageAssetId: assetHash, labelMode: 'image' },
    });
    expect(controller.getCard(cardId)?.terminalDirectory).toBe('~/projects/summon-app');
    expect(controller.getLocalSettings().drafts).toHaveLength(0);

    // 2. Named revision, pin toggle, portable settings, shortcut update, custom theme fallback, and Trash purge all enqueue outbox mutations.
    expect(controller.saveNamedRevision(cardId, 'V1').ok).toBe(true);
    const namedRev = sqlite.fetchRevisions(cardId, true)[0];
    expect(controller.setRevisionPinned(namedRev.id, false, 'Unpinned').ok).toBe(true);

    const customTheme: CustomTheme = {
      id: 'CUSTOM-NORD-1',
      name: 'My Nord',
      baseThemeId: 'nordic',
      surfaceEffect: 'frostedGlass',
      backdropBlurStyle: 'softMist',
      backdropBlurIntensity: 0.4,
      backdropTintLight: 0.2,
      backdropTintDark: 0.4,
      runningGlowColorHex: '#34D399',
      overrides: {},
      createdAt: '2026-12-01T00:00:00Z',
      updatedAt: '2026-12-01T00:00:00Z',
    };
    expect(controller.applyMutation({ type: 'saveCustomTheme', theme: customTheme }).ok).toBe(true);
    expect(controller.applyMutation({ type: 'deleteCustomTheme', themeId: 'CUSTOM-NORD-1' }).ok).toBe(true);
    const activeAfterDelete = controller.getBootstrapState().profiles.find((p) => p.id === activeProfileId);
    expect(activeAfterDelete?.themeSettings?.themeId).toBe('nordic');

    expect(
      controller.applyMutation({
        type: 'updateLocalSettings',
        patch: { shortcutsByOS: { windows: { accelerator: 'Alt+Space' } } },
      }).ok
    ).toBe(true);

    // Seed a local Trash item and verify permanent delete enqueues 'trash' 'delete'
    const purgedId = '55555555-5555-4555-8555-555555555555';
    sqlite.upsertTrashItem({
      id: purgedId,
      itemType: 'card',
      profileId: activeProfileId,
      title: 'Trash Me',
      cardType: 'snippet',
      snapshotJSON: '{}',
      deletedByDevice: 'WinPC',
      deletedAtMs: Date.now(),
      expiresAtMs: Date.now() + 86_400_000,
      syncedToCloud: true,
    });
    expect(controller.deleteTrashItemPermanently(purgedId).ok).toBe(true);

    const outbox = sqlite.fetchReadyOutbox();
    expect(outbox.some((m) => m.entityType === 'preferences' && m.operation === 'upsert')).toBe(true);
    expect(outbox.some((m) => m.entityType === 'revision' && m.operation === 'upsert')).toBe(true);
    expect(outbox.some((m) => m.entityType === 'revision' && m.operation === 'pin')).toBe(true);
    expect(outbox.some((m) => m.entityType === 'trash' && m.entityId === purgedId && m.operation === 'delete')).toBe(true);

    // 3. Seed another Trash row that gets purged remotely, then run syncNow() to verify batched POST /assets/presign-upload + purged Trash pull removal.
    const remotelyPurgedId = '66666666-6666-4666-8666-666666666666';
    sqlite.upsertTrashItem({
      id: remotelyPurgedId,
      itemType: 'card',
      profileId: activeProfileId,
      title: 'Remotely Purged',
      cardType: 'snippet',
      snapshotJSON: '{}',
      deletedByDevice: 'Mac',
      deletedAtMs: Date.now(),
      expiresAtMs: Date.now() + 86_400_000,
      syncedToCloud: true,
    });

    let presignUploadBody: { assets?: Array<{ sha256: string; byteSize: number }> } | null = null;
    let uploadedBytesCount = 0;
    const mockFetch: typeof fetch = async (input, init) => {
      const url = String(input);
      if (url.endsWith('/assets/presign-upload') && init?.method === 'POST') {
        presignUploadBody = JSON.parse(String(init?.body ?? '{}')) as {
          assets?: Array<{ sha256: string; byteSize: number }>;
        };
        return new Response(
          JSON.stringify({
            alreadyExists: [],
            uploadUrls: [{ sha256: assetHash, putUrl: 'https://s3.mock.local/upload.png', expiresInSeconds: 300 }],
          }),
          { status: 200 }
        );
      }
      if (url === 'https://s3.mock.local/upload.png' && init?.method === 'PUT') {
        uploadedBytesCount = init.body ? (init.body as Uint8Array).byteLength : 0;
        return new Response('', { status: 200 });
      }
      if (url.endsWith('/sync/push')) {
        const body = JSON.parse(String(init?.body ?? '{}')) as { mutations: Array<{ mutationId: string }> };
        return new Response(
          JSON.stringify({
            results: body.mutations.map((m) => ({ mutationId: m.mutationId, status: 'applied', serverRev: 2 })),
            latestCursor: 15,
          }),
          { status: 200 }
        );
      }
      if (url.includes('/sync/pull')) {
        return new Response(
          JSON.stringify({
            changes: {
              trash: [{ id: remotelyPurgedId, purged: true }],
            },
            nextCursor: 16,
            hasMore: false,
          }),
          { status: 200 }
        );
      }
      return new Response(JSON.stringify({ ok: true }), { status: 200 });
    };

    const auth = new WindowsAuthSessionManager({ baseDirectory: dir, fetchImpl: mockFetch });
    auth.saveSession({
      accessToken: 'live-jwt',
      refreshToken: 'live-ref',
      idToken: null,
      expiresAtMs: Date.now() + 600_000,
    });
    const coordinator = new WindowsSyncCoordinator({
      sqlite,
      auth,
      imageStore: images,
      fetchImpl: mockFetch,
    });

    await coordinator.syncNow();
    expect(presignUploadBody).toEqual({
      assets: [{ sha256: assetHash, byteSize: validPng.byteLength, mimeType: 'image/png', fileExt: 'png' }],
    });
    expect(uploadedBytesCount).toBe(validPng.byteLength);
    expect(sqlite.getTrashItemById(remotelyPurgedId)).toBeNull();
    sqlite.closeAndCheckpoint();
  });

  it('matches shared/sync-contract/plan-capacity-vectors.json, handles empty-default import replacement, offline Pro durability, and summon://billing/refresh', async () => {
    // 1. Golden cross-platform capacity vectors
    const vectorsPath = path.resolve(__dirname, '../../../shared/sync-contract/plan-capacity-vectors.json');
    const vectors = JSON.parse(fs.readFileSync(vectorsPath, 'utf8')) as {
      capacityVectors: Array<{
        id: string;
        hasLocalPro: boolean;
        enforcePlanLimits: boolean;
        activeWorkspaces: number;
        activeCards: number;
        addWorkspaces: number;
        addCards: number;
        expectedViolation: 'workspaces' | 'cards' | null;
      }>;
      emptyDefaultReplacementVectors: Array<{
        id: string;
        profileCount: number;
        activeCardCount: number;
        zoneCount: number;
        expectedReplaceable: boolean;
      }>;
    };

    for (const v of vectors.capacityVectors) {
      expect(
        evaluatePlanCapacity({
          hasLocalPro: v.hasLocalPro,
          enforcePlanLimits: v.enforcePlanLimits,
          activeWorkspaces: v.activeWorkspaces,
          activeCards: v.activeCards,
          addWorkspaces: v.addWorkspaces,
          addCards: v.addCards,
        }),
        v.id
      ).toBe(v.expectedViolation);
    }
    for (const r of vectors.emptyDefaultReplacementVectors) {
      expect(
        shouldReplaceEmptySingleWorkspace({
          profileCount: r.profileCount,
          activeCardCount: r.activeCardCount,
          zoneCount: r.zoneCount,
        }),
        r.id
      ).toBe(r.expectedReplaceable);
    }

    // 2. Empty default workspace replacement on 1-workspace import under Summon Free (<=15 cards succeeds)
    const dir = makeTempDir();
    const sqlite = new SummonSqliteStore(dir);
    const images = new ImageAssetStore(dir);
    const starterController = new WorkspaceController(new StorePersistence(dir), images, {
      sqliteStore: sqlite,
      enforcePlanLimits: true,
      hasLocalPro: () => false,
      hasCloudSync: () => false,
      isSyncOutboxEnabled: () => false,
    });
    const starterWsId = '00000000-0000-4000-8000-0000000000A1';
    const starterBytes = Buffer.from(
      JSON.stringify({
        format: CANONICAL_EXPORT_FORMAT,
        exportVersion: CURRENT_EXPORT_VERSION,
        schemaVersion: CURRENT_SCHEMA_VERSION,
        exportedAt: '2026-12-01T00:00:00Z',
        sourceOS: 'windows',
        scope: 'profile',
        profiles: [
          {
            id: starterWsId,
            name: 'Starter Prompts',
            creationOrder: 0,
            masterListFrame: { x: 20, y: 20, width: 320, height: 520 },
            masterListScrollOffset: 0,
            createdAt: '2026-12-01T00:00:00Z',
          },
        ],
        cards: Array.from({ length: 10 }, (_, idx) => ({
          id: `10000000-0000-4000-8000-0000000000${String(idx).padStart(2, '0')}`,
          profileId: starterWsId,
          cardType: 'snippet',
          title: `Starter ${idx}`,
          cardDescription: '',
          segments: [{ type: 'text', text: `Body ${idx}` }],
          labelMode: 'text',
          showTitleOnCard: true,
          backgroundColorHex: '#FFFFFF',
          foregroundColorHex: '#111111',
          isDedicatedVisible: true,
          hasBeenDisplayedOnCanvas: true,
          frame: { x: 40, y: 40, width: 240, height: 144 },
          zIndex: idx + 1,
          createdAt: '2026-12-01T00:00:00Z',
          updatedAt: '2026-12-01T00:00:00Z',
        })),
        appearance: null,
        customThemes: [],
        embeddedAssets: {},
      }),
      'utf8'
    );
    const inspectedStarter = inspectImportBytes(starterBytes);
    const importRes = starterController.commitValidatedImport(inspectedStarter, {
      mode: 'importAsNewProfiles',
      importCustomThemes: false,
      applyImportedActiveTheme: false,
    });
    expect(importRes.importedCardCount).toBe(10);
    expect(starterController.getProfiles()).toHaveLength(1);
    expect(starterController.getProfiles()[0].name).toBe('Starter Prompts');
    const wsBlocked = starterController.applyMutation({
      type: 'createProfile',
      name: 'Second Board',
      usableSize: { width: 1280, height: 800 },
    });
    expect(wsBlocked.ok).toBe(false);
    expect(wsBlocked.planLimitViolation).toBe('workspaces');
    for (let i = 0; i < 5; i++) {
      expect(
        starterController.applyMutation({
          type: 'createCard',
          cardType: 'snippet',
          usableSize: { width: 1280, height: 800 },
        }).ok
      ).toBe(true);
    }
    const cardBlocked = starterController.applyMutation({
      type: 'createCard',
      cardType: 'snippet',
      usableSize: { width: 1280, height: 800 },
    });
    expect(cardBlocked.ok).toBe(false);
    expect(cardBlocked.planLimitViolation).toBe('cards');

    // 3. Offline $29 Summon Pro durability + Sign-Out reset + summon://billing/refresh + focus guard
    expect(extractSummonDeepLinkFromArgv(['summon.exe', '--flag', 'summon://billing/refresh'])).toBe(
      'summon://billing/refresh'
    );

    let meCalls = 0;
    const mockFetch: typeof fetch = async (input) => {
      const url = String(input);
      if (url.endsWith('/devices/register')) {
        return new Response(JSON.stringify({ device: { id: 'DEV' } }), { status: 200 });
      }
      if (url.endsWith('/devices')) {
        return new Response(JSON.stringify({ devices: [] }), { status: 200 });
      }
      if (url.endsWith('/me')) {
        meCalls += 1;
        return new Response(
          JSON.stringify({
            user: { id: 'USER-PRO', email: 'pro@example.com', emailVerified: true, displayName: 'Pro User' },
            entitlement: {
              tier: 'pro',
              hasLocalPro: true,
              hasCloudSync: false,
              proUnlockedPermanently: true,
              source: 'stripe',
              status: 'inactive',
              billingInterval: null,
              cancelAtPeriodEnd: false,
            },
          }),
          { status: 200 }
        );
      }
      return new Response(JSON.stringify({ ok: true }), { status: 200 });
    };

    const auth = new WindowsAuthSessionManager({ baseDirectory: dir, fetchImpl: mockFetch });
    auth.saveSession({
      accessToken: 'pro-jwt',
      refreshToken: 'pro-ref',
      idToken: null,
      expiresAtMs: Date.now() + 600_000,
    });

    const coord = new WindowsSyncCoordinator({ sqlite, auth, fetchImpl: mockFetch });
    // Guarded focus refresh makes ZERO calls unless checkout was launched!
    await coord.refreshEntitlementOnFocusIfPendingCheckout();
    expect(meCalls).toBe(0);

    // summon://billing/refresh refreshes /me, reveals Summon when signed in, and activates localProOnly (orthogonal to Cloud Sync!)
    let revealed = false;
    const refreshed = await coord.handleDeepLinkUrl('summon://billing/refresh', {
      revealApp: () => {
        revealed = true;
      },
    });
    expect(revealed).toBe(true);
    expect(meCalls).toBe(1);
    expect(refreshed?.accountState).toBe('localProOnly');
    expect(coord.hasLocalPro()).toBe(true);
    expect(coord.hasCloudSync()).toBe(false);
    expect(coord.isSignedInAndCloudSync()).toBe(false);

    // Offline reopen preserves cached_pro_unlocked = true!
    sqlite.closeAndCheckpoint();
    const reopenedSqlite = new SummonSqliteStore(dir);
    const reopenedCoord = new WindowsSyncCoordinator({ sqlite: reopenedSqlite, auth, fetchImpl: mockFetch });
    expect(reopenedCoord.hasLocalPro()).toBe(true);
    expect(reopenedCoord.hasCloudSync()).toBe(false);

    // Sign out clears cached_pro_unlocked while keeping local data untouched!
    const signedOut = reopenedCoord.signOut();
    expect(signedOut.accountState).toBe('signedOut');
    expect(reopenedCoord.hasLocalPro()).toBe(false);
    expect(reopenedSqlite.getSyncMetadata().cachedProUnlocked).toBe(false);

    // Guest summon://billing/refresh opens Settings directly to the Account tab and triggers PKCE sign-in
    let openedTab: string | undefined;
    let signInTriggered = false;
    auth.signInWithSystemBrowser = async () => {
      signInTriggered = true;
      throw new Error('Cancelled in unit test');
    };
    await reopenedCoord.handleDeepLinkUrl('summon://billing/refresh', {
      openSettings: (tab) => {
        openedTab = tab;
      },
    });
    expect(openedTab).toBe('account');
    expect(signInTriggered).toBe(true);
    reopenedSqlite.closeAndCheckpoint();
  });
});

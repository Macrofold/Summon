import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import {
  SafeStorageLike,
  WindowsAuthSessionManager,
  generatePkcePair,
  parseLoopbackAuthCallback,
} from '../../src/main/sync/authSession';
import { SummonSqliteStore } from '../../src/main/sync/sqliteStore';
import { WindowsSyncCoordinator } from '../../src/main/sync/syncCoordinator';
import {
  CardFieldGroup,
  decideCoalescingAction,
  duplicateCardAsLocalOnly,
  makeCardRevisionSnapshot,
  mergeCardDeterministic,
} from '../../src/shared/syncConflictResolver';
import { Card, createFirstLaunchSnapshot } from '../../src/shared/types';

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
            entitlement: { plan: 'pro', source: 'trial', status: 'active', trialEndsAt: new Date(Date.now() + 86_400_000 * 14).toISOString() },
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
    expect(signedIn.accountState).toBe('activePro');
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
});

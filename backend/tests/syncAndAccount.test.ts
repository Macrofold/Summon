import * as crypto from 'node:crypto';
import type {
  JWSTransactionDecodedPayload,
  ResponseBodyV2DecodedPayload
} from '@apple/app-store-server-library';
import type Stripe from 'stripe';
import { describe, expect, it } from 'vitest';
import type { EmailNotificationService } from '../src/account/deleteAccountHandler';
import { checkHibpPassword, evaluatePreHijackingPolicy } from '../src/auth/auth0Actions';
import type { Auth0ManagementService } from '../src/auth/auth0Management';
import type { VerifiedJwtClaims } from '../src/auth/jwtVerifier';
import type { AppleBillingVerifier } from '../src/billing/appleStoreKit';
import type { StripeGateway } from '../src/billing/stripeBilling';
import { loadConfigFromEnv } from '../src/config';
import { createApiRouter, type HttpResponse } from '../src/http/router';
import { runNightlyCleanup } from '../src/jobs/nightlyCleanup';
import type { ObjectStorageService } from '../src/sync/assetsHandler';
import { sortMutationsForFkSafety } from '../src/sync/pushHandler';
import { SYNC_QUOTAS } from '../src/types';
import { InMemoryDbPool } from './inMemoryDb';

interface TestHarness {
  db: InMemoryDbPool;
  s3Objects: Map<string, Buffer>;
  calls: {
    linkedIdentities: string[];
    unlinkedIdentities: string[];
    revokedAppleTokens: string[];
    revokedGoogleTokens: string[];
    deletedAuth0Users: string[];
    canceledStripeSubs: string[];
    deletionEmails: string[];
    verificationEmails: string[];
    revokedUserSessions: string[];
  };
  setNow(date: Date): void;
  setClaims(token: string, claims: VerifiedJwtClaims): void;
  request(params: {
    method: string;
    path: string;
    token?: string;
    deviceId?: string;
    headers?: Record<string, string>;
    query?: Record<string, string>;
    body?: unknown;
    rawBody?: string;
  }): Promise<{ status: number; json: Record<string, unknown>; raw: HttpResponse }>;
  appleTransactions: Map<string, JWSTransactionDecodedPayload>;
  appleNotifications: Map<string, ResponseBodyV2DecodedPayload>;
  stripeEvents: Map<string, Stripe.Event>;
  stripeReceiptUrls: Map<string, string>;
  idpRefreshTokens: Map<string, { appleRefreshToken?: string; googleRefreshToken?: string }>;
  grantCloudSync(userId: string, durationDays?: number): void;
}

function createHarness(): TestHarness {
  const db = new InMemoryDbPool();
  const s3Objects = new Map<string, Buffer>();
  const tokenMap = new Map<string, VerifiedJwtClaims>();
  const appleTransactions = new Map<string, JWSTransactionDecodedPayload>();
  const appleNotifications = new Map<string, ResponseBodyV2DecodedPayload>();
  const stripeEvents = new Map<string, Stripe.Event>();
  const stripeReceiptUrls = new Map<string, string>();
  const idpRefreshTokens = new Map<string, { appleRefreshToken?: string; googleRefreshToken?: string }>();
  let currentNow = new Date('2026-11-29T12:00:00Z');

  const calls: TestHarness['calls'] = {
    linkedIdentities: [],
    unlinkedIdentities: [],
    revokedAppleTokens: [],
    revokedGoogleTokens: [],
    deletedAuth0Users: [],
    canceledStripeSubs: [],
    deletionEmails: [],
    verificationEmails: [],
    revokedUserSessions: []
  };

  const storage: ObjectStorageService = {
    presignPut: async (key) => `https://s3.test/put/${encodeURIComponent(key)}`,
    presignGet: async (key) => `https://s3.test/get/${encodeURIComponent(key)}`,
    getObjectBuffer: async (key) => s3Objects.get(key) ?? null,
    listKeysByPrefix: async (prefix) =>
      Array.from(s3Objects.keys()).filter((k) => k.startsWith(prefix)),
    deleteKeys: async (keys) => {
      let n = 0;
      for (const k of keys) {
        if (s3Objects.delete(k)) n++;
      }
      return n;
    }
  };

  const auth0: Auth0ManagementService = {
    linkIdentity: async (primary, provider, secId) => {
      calls.linkedIdentities.push(`${primary}:${provider}:${secId}`);
    },
    unlinkIdentity: async (primary, provider, secId) => {
      calls.unlinkedIdentities.push(`${primary}:${provider}:${secId}`);
    },
    getUserIdpRefreshTokens: async (sub) => idpRefreshTokens.get(sub) ?? {},
    revokeUserSessions: async (sub) => {
      calls.revokedUserSessions.push(sub);
    },
    revokeAppleRefreshToken: async (token) => {
      calls.revokedAppleTokens.push(token);
    },
    revokeGoogleRefreshToken: async (token) => {
      calls.revokedGoogleTokens.push(token);
    },
    sendVerificationEmail: async (sub) => {
      calls.verificationEmails.push(sub);
    },
    deleteUser: async (sub) => {
      calls.deletedAuth0Users.push(sub);
    },
    encryptToken: async (plain) => Buffer.from(`enc:${plain}`, 'utf8').toString('base64'),
    decryptToken: async (cipher) =>
      Buffer.from(cipher, 'base64').toString('utf8').replace(/^enc:/, '')
  };

  const appleBilling: AppleBillingVerifier = {
    verifyTransaction: async (jws) => {
      const tx = appleTransactions.get(jws);
      if (!tx) throw new Error('Invalid Apple JWS');
      return tx;
    },
    verifyNotification: async (jws) => {
      const n = appleNotifications.get(jws);
      if (!n) throw new Error('Invalid Apple Notification JWS');
      return n;
    }
  };

  const stripe: StripeGateway = {
    createCheckoutSession: async (p) => ({
      url: `https://checkout.stripe.test/${p.sku}`,
      sessionId: `cs_test_${p.sku}`
    }),
    createPortalSession: async (p) => ({
      url: `https://billing.stripe.test/${p.customerId}`
    }),
    getPaymentIntentReceiptUrl: async (piId) => stripeReceiptUrls.get(piId) ?? null,
    cancelSubscription: async (subId) => {
      calls.canceledStripeSubs.push(subId);
    },
    verifyWebhookEvent: async (rawBody, sig) => {
      if (sig !== 't=1,v1=valid') throw new Error('Bad Stripe signature');
      const evt = stripeEvents.get(rawBody);
      if (!evt) throw new Error('Unknown test event');
      return evt;
    }
  };

  const email: EmailNotificationService = {
    sendAccountDeletedConfirmation: async (to) => {
      calls.deletionEmails.push(to);
    }
  };

  const config = loadConfigFromEnv({
    SUMMON_STAGE: 'test',
    APPLE_BUNDLE_ID: 'com.summon.app',
    WEB_PORTAL_ORIGIN: 'https://account.getsummon.app'
  });

  const router = createApiRouter({
    config,
    db,
    verifyJwt: async (token) => {
      const claims = tokenMap.get(token);
      if (!claims) throw new Error('Invalid token');
      return claims;
    },
    auth0,
    storage,
    appleBilling,
    stripe,
    email,
    now: () => currentNow
  });

  return {
    db,
    s3Objects,
    calls,
    appleTransactions,
    appleNotifications,
    stripeEvents,
    stripeReceiptUrls,
    idpRefreshTokens,
    grantCloudSync: (userId: string, durationDays = 30) => {
      const periodEnd = new Date(currentNow.getTime() + durationDays * 24 * 60 * 60 * 1000);
      const archiveUntil = new Date(periodEnd.getTime() + 90 * 24 * 60 * 60 * 1000);
      const existing = db.state.entitlements.find(
        (e) => e.user_id.toUpperCase() === userId.toUpperCase()
      );
      if (existing) {
        existing.source = 'stripe';
        existing.status = 'active';
        existing.billing_interval = 'monthly';
        existing.stripe_customer_id = existing.stripe_customer_id ?? `cus_${userId.slice(0, 8)}`;
        existing.stripe_subscription_id = existing.stripe_subscription_id ?? `sub_${userId.slice(0, 8)}`;
        existing.current_period_end = periodEnd.toISOString();
        existing.cloud_archive_until = archiveUntil.toISOString();
        existing.updated_at = currentNow.toISOString();
      } else {
        db.state.entitlements.push({
          user_id: userId.toUpperCase(),
          pro_unlocked_permanently: false,
          stripe_pro_payment_intent_id: null,
          source: 'stripe',
          status: 'active',
          billing_interval: 'monthly',
          cancel_at_period_end: false,
          stripe_customer_id: `cus_${userId.slice(0, 8)}`,
          stripe_subscription_id: `sub_${userId.slice(0, 8)}`,
          apple_original_transaction_id: null,
          current_period_end: periodEnd.toISOString(),
          cloud_archive_until: archiveUntil.toISOString(),
          updated_at: currentNow.toISOString()
        });
      }
    },
    setNow: (d) => {
      currentNow = d;
    },
    setClaims: (token, claims) => {
      tokenMap.set(token, claims);
    },
    request: async (params) => {
      const headers: Record<string, string | undefined> = { ...(params.headers ?? {}) };
      if (params.token) headers.authorization = `Bearer ${params.token}`;
      if (params.deviceId) headers['x-summon-device-id'] = params.deviceId;
      const raw = await router({
        method: params.method,
        path: params.path,
        headers,
        query: params.query ?? {},
        rawBody:
          params.rawBody !== undefined
            ? params.rawBody
            : params.body !== undefined
              ? JSON.stringify(params.body)
              : undefined
      });
      return {
        status: raw.statusCode,
        json: raw.body ? (JSON.parse(raw.body) as Record<string, unknown>) : {},
        raw
      };
    }
  };
}

describe('Summon Personal Cloud Sync Backend API', () => {
  it('starts every new account on Summon Free (no auto-trial), enforces orthogonal hasLocalPro vs hasCloudSync, and blocks unverified sync writes', async () => {
    const h = createHarness();
    const nowSec = Math.floor(new Date('2026-11-29T12:00:00Z').getTime() / 1000);

    h.setClaims('tok-unverified', {
      sub: 'auth0|u1',
      email: 'alex@example.com',
      emailVerified: false,
      displayName: 'Alex',
      authTimeSeconds: nowSec
    });

    const unverifiedMe = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-unverified' });
    expect(unverifiedMe.status).toBe(200);
    const unvEnt = unverifiedMe.json.entitlement as Record<string, unknown>;
    expect(unvEnt.tier).toBe('free');
    expect(unvEnt.hasLocalPro).toBe(false);
    expect(unvEnt.hasCloudSync).toBe(false);
    expect(unvEnt.proUnlockedPermanently).toBe(false);

    const unverifiedPush = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-unverified',
      body: { mutations: [] }
    });
    expect(unverifiedPush.status).toBe(403);
    expect((unverifiedPush.json.error as Record<string, unknown>).code).toBe('EMAIL_UNVERIFIED');

    // Verify email -> remains on Summon Free (zero automatic 14-day countdown trial!).
    h.setClaims('tok-verified', {
      sub: 'auth0|u1',
      email: 'alex@example.com',
      emailVerified: true,
      displayName: 'Alex',
      authTimeSeconds: nowSec
    });

    const verifiedMe = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-verified' });
    expect(verifiedMe.status).toBe(200);
    const userId = String((verifiedMe.json.user as Record<string, unknown>).id);
    const ent = verifiedMe.json.entitlement as Record<string, unknown>;
    expect(ent.tier).toBe('free');
    expect(ent.source).toBe('none');
    expect(ent.status).toBe('inactive');
    expect(ent.hasLocalPro).toBe(false);
    expect(ent.hasCloudSync).toBe(false);
    expect(ent.isSyncAllowed).toBe(false);

    // Free verified user cannot sync without Cloud Sync subscription.
    const freePush = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-verified',
      body: { mutations: [] }
    });
    expect(freePush.status).toBe(402);
    expect((freePush.json.error as Record<string, unknown>).code).toBe('PRO_REQUIRED');

    // $29 Summon Pro unlocks local Pro permanently, while Cloud Sync stays strictly orthogonal!
    const entRow = h.db.state.entitlements.find((e) => e.user_id === userId)!;
    entRow.pro_unlocked_permanently = true;
    const proOnlyMe = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-verified' });
    const proEnt = proOnlyMe.json.entitlement as Record<string, unknown>;
    expect(proEnt.tier).toBe('pro');
    expect(proEnt.hasLocalPro).toBe(true);
    expect(proEnt.hasCloudSync).toBe(false);
    expect(proEnt.isSyncAllowed).toBe(false);

    const proOnlyPush = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-verified',
      body: { mutations: [] }
    });
    expect(proOnlyPush.status).toBe(402);
  });

  it('registers devices, updates edition on switch, and rejects revoked devices with 401 SESSION_REVOKED', async () => {
    const h = createHarness();
    const nowSec = Math.floor(new Date('2026-11-29T12:00:00Z').getTime() / 1000);
    h.setClaims('tok-a', {
      sub: 'google-oauth2|g1',
      email: 'maya@studio.io',
      emailVerified: true,
      displayName: 'Maya',
      authTimeSeconds: nowSec
    });

    const devA = '11111111-1111-4111-8111-111111111111';
    const devB = '22222222-2222-4222-8222-222222222222';

    await h.request({ method: 'GET', path: '/v1/me', token: 'tok-a' });
    await h.request({
      method: 'POST',
      path: '/v1/devices/register',
      token: 'tok-a',
      deviceId: devA,
      body: {
        deviceId: devA,
        deviceName: "Maya's MacBook Pro",
        platform: 'macos',
        edition: 'Summon',
        osVersion: 'macOS 15.7',
        appVersion: '1.5.0'
      }
    });
    // Switch from Mac App Store edition to Direct edition on same Mac.
    const switched = await h.request({
      method: 'POST',
      path: '/v1/devices/register',
      token: 'tok-a',
      deviceId: devA,
      body: {
        deviceId: devA,
        deviceName: "Maya's MacBook Pro",
        platform: 'macos',
        edition: 'Summon Direct',
        osVersion: 'macOS 15.7',
        appVersion: '1.5.0'
      }
    });
    expect((switched.json.device as Record<string, unknown>).edition).toBe('Summon Direct');

    await h.request({
      method: 'POST',
      path: '/v1/devices/register',
      token: 'tok-a',
      deviceId: devB,
      body: {
        deviceId: devB,
        deviceName: 'Work Windows PC',
        platform: 'windows',
        edition: 'Summon Windows',
        osVersion: 'Windows 11',
        appVersion: '1.5.0'
      }
    });

    // Remotely sign out devB from devA.
    const revoke = await h.request({
      method: 'DELETE',
      path: `/v1/devices/${devB}`,
      token: 'tok-a',
      deviceId: devA
    });
    expect(revoke.status).toBe(200);

    // Next API request from devB is rejected immediately with 401 SESSION_REVOKED.
    const blocked = await h.request({
      method: 'GET',
      path: '/v1/sync/pull',
      token: 'tok-a',
      deviceId: devB
    });
    expect(blocked.status).toBe(401);
    expect((blocked.json.error as Record<string, unknown>).code).toBe('SESSION_REVOKED');
  });

  it('sorts batch push in FK parent->child order, replays idempotent mutations, merges disjoint edits, and syncs conflict_backup to Device B', async () => {
    const h = createHarness();
    const nowSec = Math.floor(new Date('2026-11-29T12:00:00Z').getTime() / 1000);
    h.setClaims('tok-sync', {
      sub: 'auth0|syncuser',
      email: 'dev@getsummon.app',
      emailVerified: true,
      displayName: 'Devon',
      authTimeSeconds: nowSec
    });

    const devA = 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA';
    const devB = 'BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBBB';
    const wsId = '10000000-0000-4000-8000-000000000001';
    const cardId = '20000000-0000-4000-8000-000000000001';

    const syncMe = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-sync' });
    h.grantCloudSync(String((syncMe.json.user as Record<string, unknown>).id));
    await h.request({
      method: 'POST',
      path: '/v1/devices/register',
      token: 'tok-sync',
      deviceId: devA,
      body: { deviceId: devA, deviceName: 'Home Mac Studio', platform: 'macos', edition: 'Summon Direct', osVersion: '15.7', appVersion: '1.5.0' }
    });
    await h.request({
      method: 'POST',
      path: '/v1/devices/register',
      token: 'tok-sync',
      deviceId: devB,
      body: { deviceId: devB, deviceName: 'MacBook Air', platform: 'macos', edition: 'Summon', osVersion: '15.7', appVersion: '1.5.0' }
    });

    // Submit CARD BEFORE WORKSPACE in the same batch — FK-safe sorter must insert workspace first!
    const push1Body = {
      mutations: [
        {
          mutationId: '30000000-0000-4000-8000-000000000001',
          entityType: 'card',
          entityId: cardId,
          operation: 'upsert',
          baseRev: 0,
          clientTimestamp: '2026-11-29T12:00:00Z',
          changedFields: ['title', 'segments', 'frame'],
          payload: {
            profileId: wsId,
            cardType: 'snippet',
            title: 'Code Review',
            segments: [{ type: 'text', text: 'Initial checklist' }],
            frame: { x: 100, y: 100, width: 240, height: 144 }
          }
        },
        {
          mutationId: '30000000-0000-4000-8000-000000000002',
          entityType: 'workspace',
          entityId: wsId,
          operation: 'upsert',
          baseRev: 0,
          clientTimestamp: '2026-11-29T12:00:00Z',
          changedFields: ['name'],
          payload: {
            name: 'Engineering',
            creationOrder: 0,
            masterListFrame: { x: 20, y: 20, width: 320, height: 520 }
          }
        }
      ]
    };

    const push1 = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-sync',
      deviceId: devA,
      body: push1Body
    });
    expect(push1.status).toBe(200);
    const results1 = push1.json.results as Array<Record<string, unknown>>;
    expect(results1[0].status).toBe('applied');
    expect(results1[0].serverRev).toBe(1);
    expect(results1[1].status).toBe('applied');

    // Idempotency replay returns exact cached results without bumping serverRev.
    const replay = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-sync',
      deviceId: devA,
      body: push1Body
    });
    expect(replay.status).toBe(200);
    expect((replay.json.results as Array<Record<string, unknown>>)[0].serverRev).toBe(1);

    // Device A moves frame (rev 1 -> 2).
    const moveRes = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-sync',
      deviceId: devA,
      body: {
        mutations: [
          {
            mutationId: '30000000-0000-4000-8000-000000000003',
            entityType: 'card',
            entityId: cardId,
            operation: 'upsert',
            baseRev: 1,
            clientTimestamp: '2026-11-29T12:05:00Z',
            changedFields: ['frame'],
            payload: {
              profileId: wsId,
              frame: { x: 450, y: 220, width: 240, height: 144 }
            }
          }
        ]
      }
    });
    expect((moveRes.json.results as Array<Record<string, unknown>>)[0].serverRev).toBe(2);

    // Offline Device B (still on baseRev 1) edits segments -> clean disjoint merge (rev 2 -> 3)!
    const disjointRes = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-sync',
      deviceId: devB,
      body: {
        mutations: [
          {
            mutationId: '30000000-0000-4000-8000-000000000004',
            entityType: 'card',
            entityId: cardId,
            operation: 'upsert',
            baseRev: 1,
            clientTimestamp: '2026-11-29T12:04:00Z',
            changedFields: ['segments'],
            payload: {
              profileId: wsId,
              segments: [{ type: 'text', text: 'MacBook Air offline edit' }]
            }
          }
        ]
      }
    });
    const disjointItem = (disjointRes.json.results as Array<Record<string, unknown>>)[0];
    expect(disjointItem.status).toBe('merged');
    expect(disjointItem.serverRev).toBe(3);
    expect(disjointItem.conflictRevisionId).toBeNull();

    // Now Device A (still on baseRev 2) ALSO edits segments offline -> conflict_backup_saved (rev 3 -> 4)!
    const cursorBeforeConflict = Number(disjointRes.json.latestCursor);
    const conflictRes = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-sync',
      deviceId: devA,
      body: {
        mutations: [
          {
            mutationId: '30000000-0000-4000-8000-000000000005',
            entityType: 'card',
            entityId: cardId,
            operation: 'upsert',
            baseRev: 2,
            clientTimestamp: '2026-11-29T12:10:00Z',
            changedFields: ['segments'],
            payload: {
              profileId: wsId,
              segments: [{ type: 'text', text: 'Home Mac Studio newer edit' }]
            }
          }
        ]
      }
    });
    const conflictItem = (conflictRes.json.results as Array<Record<string, unknown>>)[0];
    expect(conflictItem.status).toBe('conflict_backup_saved');
    expect(conflictItem.serverRev).toBe(4);
    expect(typeof conflictItem.conflictRevisionId).toBe('string');

    // Device B pulls since `cursorBeforeConflict` and receives BOTH updated card AND conflict_backup revision!
    const pull = await h.request({
      method: 'GET',
      path: '/v1/sync/pull',
      token: 'tok-sync',
      deviceId: devB,
      query: { cursor: String(cursorBeforeConflict), limit: '50' }
    });
    expect(pull.status).toBe(200);
    const changes = pull.json.changes as Record<string, unknown[]>;
    expect(changes.cards).toHaveLength(1);
    expect(changes.revisions).toHaveLength(1);
    const pulledRev = changes.revisions[0] as Record<string, unknown>;
    expect(pulledRev.revisionKind).toBe('conflict_backup');
    expect(pulledRev.id).toBe(conflictItem.conflictRevisionId);
    expect(pulledRev.snapshot).toBeDefined();

    // Revision metadata list omits snapshot; single revision GET includes snapshot.
    const revList = await h.request({
      method: 'GET',
      path: `/v1/cards/${cardId}/revisions`,
      token: 'tok-sync',
      deviceId: devB
    });
    const listedRev = (revList.json.revisions as Array<Record<string, unknown>>)[0];
    expect(listedRev.snapshot).toBeUndefined();

    const revSingle = await h.request({
      method: 'GET',
      path: `/v1/revisions/${String(conflictItem.conflictRevisionId)}`,
      token: 'tok-sync',
      deviceId: devB
    });
    expect((revSingle.json.revision as Record<string, unknown>).snapshot).toBeDefined();
  });

  it('enforces quotas (2 GB storage, 5 MB asset cap, 200 pinned revisions, 25k cards) and deduplicates assets', async () => {
    const h = createHarness();
    const nowSec = Math.floor(new Date('2026-11-29T12:00:00Z').getTime() / 1000);
    h.setClaims('tok-q', {
      sub: 'auth0|quota',
      email: 'quota@example.com',
      emailVerified: true,
      displayName: 'Quota',
      authTimeSeconds: nowSec
    });
    const me = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-q' });
    const userId = String((me.json.user as Record<string, unknown>).id);
    h.grantCloudSync(userId);

    const hashA = 'a'.repeat(64);
    const hashB = 'b'.repeat(64);

    // > 5 MB single PNG rejected cleanly.
    const tooLarge = await h.request({
      method: 'POST',
      path: '/v1/assets/presign-upload',
      token: 'tok-q',
      body: { assets: [{ sha256: hashA, byteSize: SYNC_QUOTAS.MAX_ASSET_BYTES + 1 }] }
    });
    expect(tooLarge.status).toBe(400);

    // Valid upload + dedupe on second call.
    const firstUpload = await h.request({
      method: 'POST',
      path: '/v1/assets/presign-upload',
      token: 'tok-q',
      body: { assets: [{ sha256: hashA, byteSize: 4096 }] }
    });
    expect(firstUpload.status).toBe(200);
    expect((firstUpload.json.uploadUrls as unknown[]).length).toBe(1);

    const secondUpload = await h.request({
      method: 'POST',
      path: '/v1/assets/presign-upload',
      token: 'tok-q',
      body: { assets: [{ sha256: hashA, byteSize: 4096 }] }
    });
    expect(secondUpload.json.alreadyExists).toEqual([hashA]);
    expect(secondUpload.json.uploadUrls).toEqual([]);

    // Push user near 2 GB limit -> next asset fails with 413 QUOTA_EXCEEDED.
    const u = h.db.state.users.find((x) => x.id === userId)!;
    u.storage_bytes_used = SYNC_QUOTAS.MAX_STORAGE_BYTES - 1024;
    const overStorage = await h.request({
      method: 'POST',
      path: '/v1/assets/presign-upload',
      token: 'tok-q',
      body: { assets: [{ sha256: hashB, byteSize: 2048 }] }
    });
    expect(overStorage.status).toBe(413);
    expect((overStorage.json.error as Record<string, unknown>).code).toBe('QUOTA_EXCEEDED');
    u.storage_bytes_used = 4096;

    // Seed workspace + card + 200 pinned revisions -> 201st pinned revision returns 413 QUOTA_EXCEEDED.
    const wsId = '40000000-0000-4000-8000-000000000001';
    const cardId = '40000000-0000-4000-8000-000000000002';
    await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-q',
      body: {
        mutations: [
          {
            mutationId: '40000000-0000-4000-8000-000000000010',
            entityType: 'workspace',
            entityId: wsId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: '2026-11-29T12:00:00Z',
            changedFields: ['name'],
            payload: { name: 'Main', creationOrder: 0, masterListFrame: { x: 0, y: 0, width: 320, height: 520 } }
          },
          {
            mutationId: '40000000-0000-4000-8000-000000000011',
            entityType: 'card',
            entityId: cardId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: '2026-11-29T12:00:00Z',
            changedFields: ['title'],
            payload: { profileId: wsId, cardType: 'snippet', title: 'Prompt', segments: [] }
          }
        ]
      }
    });

    for (let i = 0; i < SYNC_QUOTAS.MAX_PINNED_REVISIONS_PER_CARD; i++) {
      h.db.state.cardRevisions.push({
        id: crypto.randomUUID().toUpperCase(),
        card_id: cardId,
        workspace_id: wsId,
        owner_user_id: userId,
        actor_user_id: userId,
        actor_device_id: null,
        actor_device_name: 'Mac',
        revision_kind: 'named',
        label: `v${i}`,
        is_pinned: true,
        summary: 'Named',
        content_hash: 'c'.repeat(64),
        snapshot: { title: `v${i}` },
        byte_size: 20,
        created_at: '2026-11-29T12:00:00Z'
      });
    }

    const overPins = await h.request({
      method: 'POST',
      path: `/v1/cards/${cardId}/revisions`,
      token: 'tok-q',
      body: {
        revisionKind: 'named',
        isPinned: true,
        label: 'v201',
        snapshot: { title: 'v201' }
      }
    });
    expect(overPins.status).toBe(413);
    expect((overPins.json.error as Record<string, unknown>).code).toBe('QUOTA_EXCEEDED');

    // Enforce 25,000 live cards cap -> 25,001st card returns 413 QUOTA_EXCEEDED.
    const templateCard = h.db.state.cards[0];
    while (h.db.state.cards.length < SYNC_QUOTAS.MAX_CARDS) {
      h.db.state.cards.push({
        ...templateCard,
        id: `CARD-${h.db.state.cards.length}`
      });
    }
    const overCards = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-q',
      body: {
        mutations: [
          {
            mutationId: '40000000-0000-4000-8000-000000000099',
            entityType: 'card',
            entityId: '40000000-0000-4000-8000-000000000999',
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: '2026-11-29T12:00:00Z',
            changedFields: ['title'],
            payload: { profileId: wsId, cardType: 'snippet', title: 'Over Cap', segments: [] }
          }
        ]
      }
    });
    expect(overCards.status).toBe(413);
    expect((overCards.json.error as Record<string, unknown>).code).toBe('QUOTA_EXCEEDED');
  });

  it('supports Trash restore with original UUID, Empty Trash, and 90-day lapse read-only .summon.json export', async () => {
    const h = createHarness();
    const baseDate = new Date('2026-11-29T12:00:00Z');
    h.setNow(baseDate);
    h.setClaims('tok-lapse', {
      sub: 'auth0|lapse',
      email: 'lapse@example.com',
      emailVerified: true,
      displayName: 'Lapse',
      authTimeSeconds: Math.floor(baseDate.getTime() / 1000)
    });

    const me = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-lapse' });
    const userId = String((me.json.user as Record<string, unknown>).id);
    h.grantCloudSync(userId, 14);
    const wsId = '50000000-0000-4000-8000-000000000001';
    const cardId = '50000000-0000-4000-8000-000000000002';
    const pngHash = 'd'.repeat(64);

    // Upload a label image PNG into fake S3 + assets table.
    await h.request({
      method: 'POST',
      path: '/v1/assets/presign-upload',
      token: 'tok-lapse',
      body: { assets: [{ sha256: pngHash, byteSize: 16 }] }
    });
    h.s3Objects.set(`users/${userId}/assets/${pngHash}.png`, Buffer.from('PNG_BYTES'));

    // Create workspace + card referencing pngHash, then soft-delete card into Trash.
    await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-lapse',
      body: {
        mutations: [
          {
            mutationId: '50000000-0000-4000-8000-000000000010',
            entityType: 'workspace',
            entityId: wsId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: '2026-11-29T12:00:00Z',
            changedFields: ['name'],
            payload: { name: 'Personal', creationOrder: 0, masterListFrame: { x: 0, y: 0, width: 320, height: 520 } }
          },
          {
            mutationId: '50000000-0000-4000-8000-000000000011',
            entityType: 'card',
            entityId: cardId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: '2026-11-29T12:00:00Z',
            changedFields: ['title', 'appearance'],
            payload: {
              profileId: wsId,
              cardType: 'snippet',
              title: 'Saved Prompt',
              labelMode: 'image',
              imageAssetId: pngHash,
              segments: [{ type: 'text', text: 'Keep me safe' }]
            }
          }
        ]
      }
    });

    await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-lapse',
      body: {
        mutations: [
          {
            mutationId: '50000000-0000-4000-8000-000000000012',
            entityType: 'card',
            entityId: cardId,
            operation: 'delete',
            baseRev: 1,
            clientTimestamp: '2026-11-29T12:01:00Z',
            changedFields: [],
            payload: {}
          }
        ]
      }
    });

    const trashList = await h.request({ method: 'GET', path: '/v1/trash', token: 'tok-lapse' });
    expect((trashList.json.cards as unknown[]).length).toBe(1);

    // Restore card from Trash -> original UUID preserved!
    const restore = await h.request({
      method: 'POST',
      path: `/v1/trash/${cardId}/restore`,
      token: 'tok-lapse'
    });
    expect(restore.status).toBe(200);
    expect(restore.json.id).toBe(cardId);

    const activity = await h.request({
      method: 'GET',
      path: `/v1/workspaces/${wsId}/activity`,
      token: 'tok-lapse'
    });
    expect((activity.json.events as Array<Record<string, unknown>>).some((e) => e.eventType === 'card_restored')).toBe(true);

    // Soft-delete an extra scratch card and empty Trash -> frees storage immediately.
    const scratchId = '50000000-0000-4000-8000-000000000009';
    await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-lapse',
      body: {
        mutations: [
          {
            mutationId: '50000000-0000-4000-8000-000000000013',
            entityType: 'card',
            entityId: scratchId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: '2026-11-29T12:02:00Z',
            changedFields: ['title'],
            payload: { profileId: wsId, cardType: 'snippet', title: 'Scratch', segments: [] }
          }
        ]
      }
    });
    await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-lapse',
      body: {
        mutations: [
          {
            mutationId: '50000000-0000-4000-8000-000000000014',
            entityType: 'card',
            entityId: scratchId,
            operation: 'delete',
            baseRev: 1,
            clientTimestamp: '2026-11-29T12:03:00Z',
            changedFields: [],
            payload: {}
          }
        ]
      }
    });
    const emptied = await h.request({ method: 'POST', path: '/v1/trash/empty', token: 'tok-lapse' });
    expect(emptied.status).toBe(200);
    expect(emptied.json.deletedCards).toBe(1);
    expect(Number(emptied.json.freedBytes)).toBeGreaterThan(0);

    // Advance clock 20 days (past the 14-day Cloud Sync period end, inside the 90-day lapse archive window).
    const lapsedDate = new Date(baseDate.getTime() + 20 * 24 * 60 * 60 * 1000);
    h.setNow(lapsedDate);

    // Sync write is blocked with 402 PRO_REQUIRED.
    const blockedWrite = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-lapse',
      body: { mutations: [] }
    });
    expect(blockedWrite.status).toBe(402);
    expect((blockedWrite.json.error as Record<string, unknown>).code).toBe('PRO_REQUIRED');

    // Cloud .summon.json export STILL succeeds during the 90-day archive window!
    const exported = await h.request({
      method: 'GET',
      path: '/v1/account/export',
      token: 'tok-lapse'
    });
    expect(exported.status).toBe(200);
    expect(exported.json.format).toBe('summon-export');
    expect(exported.json.exportVersion).toBe(1);
    expect((exported.json.profiles as unknown[]).length).toBe(1);
    expect((exported.json.cards as unknown[]).length).toBe(1);
    expect((exported.json.embeddedAssets as Record<string, string>)[pngHash]).toBe(
      Buffer.from('PNG_BYTES').toString('base64')
    );
  });

  it('unifies Apple StoreKit 2 JWS and Stripe webhooks into entitlements, guards linking/unlinking, and runs Guideline 5.1.1(v) full account deletion', async () => {
    const h = createHarness();
    const now = new Date('2026-11-29T12:00:00Z');
    const nowSec = Math.floor(now.getTime() / 1000);
    h.setNow(now);

    h.setClaims('tok-fresh', {
      sub: 'apple|001234.abc',
      email: 'priv@privaterelay.appleid.com',
      emailVerified: true,
      displayName: 'Sam',
      authTimeSeconds: nowSec - 60 // 1 min ago (fresh!)
    });
    h.setClaims('tok-stale', {
      sub: 'apple|001234.abc',
      email: 'priv@privaterelay.appleid.com',
      emailVerified: true,
      displayName: 'Sam',
      authTimeSeconds: nowSec - 600 // 10 min ago (stale!)
    });

    const me = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-fresh' });
    const userId = String((me.json.user as Record<string, unknown>).id);

    // 1. Apple StoreKit 2 JWS verify unlocks Pro across all platforms.
    h.appleTransactions.set('jws-apple-pro', {
      bundleId: 'com.summon.app',
      originalTransactionId: '1000000999',
      appAccountToken: userId,
      expiresDate: now.getTime() + 30 * 24 * 60 * 60 * 1000
    });
    const appleVerify = await h.request({
      method: 'POST',
      path: '/v1/billing/apple/verify',
      token: 'tok-fresh',
      body: { signedTransactionInfo: 'jws-apple-pro' }
    });
    expect(appleVerify.status).toBe(200);
    expect((appleVerify.json.entitlement as Record<string, unknown>).source).toBe('apple_iap');
    expect((appleVerify.json.entitlement as Record<string, unknown>).tier).toBe('cloud_sync');
    expect((appleVerify.json.entitlement as Record<string, unknown>).hasCloudSync).toBe(true);

    // Apple Server Notification V2 EXPIRED webhook transitions to lapsed with 90-day archive.
    h.appleTransactions.set('jws-apple-expired', {
      bundleId: 'com.summon.app',
      originalTransactionId: '1000000999',
      expiresDate: now.getTime() - 1000
    });
    h.appleNotifications.set('notif-expired', {
      notificationType: 'EXPIRED',
      data: { signedTransactionInfo: 'jws-apple-expired' }
    });
    const appleWebhook = await h.request({
      method: 'POST',
      path: '/v1/billing/webhooks/apple',
      body: { signedPayload: 'notif-expired' }
    });
    expect(appleWebhook.status).toBe(200);
    expect(appleWebhook.json.updatedUserId).toBe(userId);

    // 2. Stripe checkout & webhook re-activates unified Cloud Sync entitlement.
    const checkout = await h.request({
      method: 'POST',
      path: '/v1/billing/stripe/checkout',
      token: 'tok-fresh',
      body: { sku: 'cloud_sync_annual' }
    });
    expect(checkout.status).toBe(200);
    expect(String(checkout.json.url)).toContain('cloud_sync_annual');

    const stripeRawBody = JSON.stringify({ id: 'evt_1' });
    h.stripeEvents.set(stripeRawBody, {
      id: 'evt_1',
      type: 'checkout.session.completed',
      data: {
        object: {
          mode: 'subscription',
          payment_status: 'paid',
          customer: 'cus_123',
          subscription: 'sub_123',
          metadata: { summon_user_id: userId, summon_sku: 'cloud_sync_annual' }
        }
      }
    } as unknown as Stripe.Event);

    const badSig = await h.request({
      method: 'POST',
      path: '/v1/billing/webhooks/stripe',
      headers: { 'stripe-signature': 'bad' },
      rawBody: stripeRawBody
    });
    expect(badSig.status).toBe(400);

    const goodStripe = await h.request({
      method: 'POST',
      path: '/v1/billing/webhooks/stripe',
      headers: { 'stripe-signature': 't=1,v1=valid' },
      rawBody: stripeRawBody
    });
    expect(goodStripe.status).toBe(200);

    // 3. Linking & unlinking guards (stale auth rejected, last method rejected).
    const staleLink = await h.request({
      method: 'POST',
      path: '/v1/account/link-identity',
      token: 'tok-stale',
      body: { provider: 'google-oauth2', providerSub: 'google-oauth2|999', email: 'sam@gmail.com' }
    });
    expect(staleLink.status).toBe(401);
    expect((staleLink.json.error as Record<string, unknown>).code).toBe('FRESH_AUTH_REQUIRED');

    const lastUnlink = await h.request({
      method: 'DELETE',
      path: `/v1/account/identities/apple/${encodeURIComponent('apple|001234.abc')}`,
      token: 'tok-fresh'
    });
    expect(lastUnlink.status).toBe(400);
    expect((lastUnlink.json.error as Record<string, unknown>).code).toBe('LAST_AUTH_METHOD');

    // Link Google requires a cryptographically verified secondaryAccessToken (spoofed raw provider/sub is rejected).
    const spoofedLink = await h.request({
      method: 'POST',
      path: '/v1/account/link-identity',
      token: 'tok-fresh',
      body: {
        provider: 'google-oauth2',
        providerSub: 'google-oauth2|victim',
        email: 'victim@gmail.com'
      }
    });
    expect(spoofedLink.status).toBe(400);
    expect((spoofedLink.json.error as Record<string, unknown>).code).toBe('SECONDARY_TOKEN_REQUIRED');

    h.setClaims('tok-google-fresh', {
      sub: 'google-oauth2|999',
      email: 'sam@gmail.com',
      emailVerified: true,
      displayName: 'Sam',
      authTimeSeconds: nowSec
    });
    const linked = await h.request({
      method: 'POST',
      path: '/v1/account/link-identity',
      token: 'tok-fresh',
      body: {
        secondaryAccessToken: 'tok-google-fresh',
        idpRefreshToken: 'google-refresh-tok'
      }
    });
    expect(linked.status).toBe(200);
    h.idpRefreshTokens.set('apple|001234.abc', { appleRefreshToken: 'apple-refresh-tok' });
    h.s3Objects.set(`users/${userId}/assets/${'e'.repeat(64)}.png`, Buffer.from('IMG'));

    // 4. Permanent Account Deletion (Guideline 5.1.1(v)).
    const staleDel = await h.request({
      method: 'DELETE',
      path: '/v1/account',
      token: 'tok-stale',
      body: { confirm: 'DELETE' }
    });
    expect(staleDel.status).toBe(401);

    const wrongConfirm = await h.request({
      method: 'DELETE',
      path: '/v1/account',
      token: 'tok-fresh',
      body: { confirm: 'nope' }
    });
    expect(wrongConfirm.status).toBe(400);

    const deleted = await h.request({
      method: 'DELETE',
      path: '/v1/account',
      token: 'tok-fresh',
      body: { confirm: 'DELETE' }
    });
    expect(deleted.status).toBe(200);
    expect(deleted.json.deleted).toBe(true);
    expect(deleted.json.canceledStripeSubscription).toBe(true);
    expect(deleted.json.revokedAppleToken).toBe(true);
    expect(deleted.json.revokedGoogleToken).toBe(true);
    expect(deleted.json.purgedS3Objects).toBe(1);
    expect(deleted.json.confirmationEmailSent).toBe(true);
    expect(h.db.state.users).toHaveLength(0);
    expect(h.db.state.authIdentities).toHaveLength(0);
    expect(h.calls.canceledStripeSubs).toEqual(['sub_123']);
    expect(h.calls.revokedAppleTokens).toEqual(['apple-refresh-tok']);
    expect(h.calls.revokedGoogleTokens).toEqual(['google-refresh-tok']);
    expect(h.calls.deletionEmails).toEqual(['priv@privaterelay.appleid.com']);
  });

  it('prunes expired revisions, Trash, lapse archives, idempotency rows, and orphan S3 PNGs in nightly cleanup', async () => {
    const h = createHarness();
    const now = new Date('2026-11-29T12:00:00Z');
    const daysAgo = (d: number) => new Date(now.getTime() - d * 24 * 60 * 60 * 1000).toISOString();

    const uActive = '90000000-0000-4000-8000-000000000001';
    const uExpired = '90000000-0000-4000-8000-000000000002';
    const wsActive = '91000000-0000-4000-8000-000000000001';
    const wsOldTrash = '91000000-0000-4000-8000-000000000002';
    const wsExpiredUser = '91000000-0000-4000-8000-000000000003';
    const liveHash = '1'.repeat(64);
    const revHash = '2'.repeat(64);
    const orphanHash = '3'.repeat(64);

    h.db.state.users.push(
      {
        id: uActive, email: 'a@x.com', email_normalized: 'a@x.com', email_verified: true,
        display_name: 'A',
        storage_bytes_used: 3000, created_at: daysAgo(120), updated_at: daysAgo(1)
      },
      {
        id: uExpired, email: 'b@x.com', email_normalized: 'b@x.com', email_verified: true,
        display_name: 'B',
        storage_bytes_used: 1000, created_at: daysAgo(120), updated_at: daysAgo(100)
      }
    );
    h.db.state.entitlements.push({
      user_id: uExpired, pro_unlocked_permanently: false, stripe_pro_payment_intent_id: null,
      source: 'stripe', status: 'lapsed', billing_interval: 'monthly', cancel_at_period_end: false,
      stripe_customer_id: 'cus_expired', stripe_subscription_id: 'sub_expired', apple_original_transaction_id: null,
      current_period_end: daysAgo(106), cloud_archive_until: daysAgo(10), updated_at: daysAgo(100)
    });
    h.db.state.processedStripeEvents.push({
      event_id: 'evt_old_95d',
      event_type: 'invoice.paid',
      processed_at: daysAgo(95)
    });
    h.db.state.workspaces.push(
      {
        id: wsActive, owner_user_id: uActive, name: 'Active', creation_order: 0,
        master_list_frame: { x: 0, y: 0, width: 320, height: 520 }, master_list_scroll_offset: 0,
        app_bindings: [], extra_fields: {}, server_rev: 1, field_timestamps: {}, deleted_at: null,
        deleted_by_device_id: null, created_at: daysAgo(100), updated_at: daysAgo(1)
      },
      {
        id: wsOldTrash, owner_user_id: uActive, name: 'OldTrash', creation_order: 1,
        master_list_frame: { x: 0, y: 0, width: 320, height: 520 }, master_list_scroll_offset: 0,
        app_bindings: [], extra_fields: {}, server_rev: 1, field_timestamps: {}, deleted_at: daysAgo(40),
        deleted_by_device_id: null, created_at: daysAgo(100), updated_at: daysAgo(40)
      },
      {
        id: wsExpiredUser, owner_user_id: uExpired, name: 'ExpiredArchive', creation_order: 0,
        master_list_frame: { x: 0, y: 0, width: 320, height: 520 }, master_list_scroll_offset: 0,
        app_bindings: [], extra_fields: {}, server_rev: 1, field_timestamps: {}, deleted_at: null,
        deleted_by_device_id: null, created_at: daysAgo(120), updated_at: daysAgo(100)
      }
    );
    h.db.state.cards.push({
      id: '92000000-0000-4000-8000-000000000001', workspace_id: wsActive, owner_user_id: uActive,
      card_type: 'snippet', title: 'Live', card_description: '', segments: [], label_mode: 'image',
      show_title_on_card: true, symbol_name: null, image_asset_id: liveHash,
      terminal_directory: '', terminal_command: '', terminal_shell: null, show_mini_terminal: false,
      browser_url: 'https://google.com', browser_expanded_frame: null,
      background_color_hex: '#000', foreground_color_hex: '#fff', color_preset_id: null,
      is_dedicated_visible: true, has_been_displayed: true, frame: { x: 0, y: 0, width: 240, height: 144 },
      z_index: 0, presets: [], type_payload: {}, extra_fields: {}, server_rev: 1, field_timestamps: {}, deleted_at: null,
      deleted_by_device_id: null, created_at: daysAgo(50), updated_at: daysAgo(1)
    });
    h.db.state.cardRevisions.push(
      {
        id: '93000000-0000-4000-8000-000000000001', card_id: '92000000-0000-4000-8000-000000000001',
        workspace_id: wsActive, owner_user_id: uActive, actor_user_id: uActive, actor_device_id: null,
        actor_device_name: 'Mac', revision_kind: 'auto', label: null, is_pinned: false,
        summary: 'Old auto', content_hash: 'a'.repeat(64), snapshot: {}, byte_size: 100,
        created_at: daysAgo(95)
      },
      {
        id: '93000000-0000-4000-8000-000000000002', card_id: '92000000-0000-4000-8000-000000000001',
        workspace_id: wsActive, owner_user_id: uActive, actor_user_id: uActive, actor_device_id: null,
        actor_device_name: 'Mac', revision_kind: 'named', label: 'Baseline', is_pinned: true,
        summary: 'Pinned baseline', content_hash: 'b'.repeat(64), snapshot: { imageAssetId: revHash },
        byte_size: 100, created_at: daysAgo(120)
      }
    );
    h.db.state.appliedMutations.push({
      mutation_id: '94000000-0000-4000-8000-000000000001',
      owner_user_id: uActive,
      response_json: { mutationId: 'm1', status: 'applied', serverRev: 1, conflictRevisionId: null },
      applied_at: daysAgo(10)
    });
    for (const hash of [liveHash, revHash, orphanHash]) {
      const key = `users/${uActive}/assets/${hash}.png`;
      h.db.state.assets.push({
        owner_user_id: uActive, sha256: hash, byte_size: 1000, s3_key: key, uploaded_at: daysAgo(50)
      });
      h.s3Objects.set(key, Buffer.from('PNG'));
    }

    const summary = await runNightlyCleanup({
      db: h.db,
      storage: {
        presignPut: async () => '',
        presignGet: async () => '',
        getObjectBuffer: async () => null,
        listKeysByPrefix: async () => [],
        deleteKeys: async (keys) => {
          let n = 0;
          for (const k of keys) if (h.s3Objects.delete(k)) n++;
          return n;
        }
      },
      now
    });

    expect(summary.prunedAutoRevisions).toBe(1);
    expect(summary.purgedTrashWorkspaces).toBe(1);
    expect(summary.purgedExpiredArchives).toBe(1);
    expect(summary.prunedAppliedMutations).toBe(1);
    expect(summary.prunedStripeEvents).toBe(1);
    expect(summary.purgedOrphanAssets).toBe(1);

    // Pinned revision and its referenced PNG (`revHash`) + live card PNG (`liveHash`) MUST survive!
    expect(h.db.state.cardRevisions).toHaveLength(1);
    expect(h.db.state.cardRevisions[0].is_pinned).toBe(true);
    expect(h.s3Objects.has(`users/${uActive}/assets/${liveHash}.png`)).toBe(true);
    expect(h.s3Objects.has(`users/${uActive}/assets/${revHash}.png`)).toBe(true);
    expect(h.s3Objects.has(`users/${uActive}/assets/${orphanHash}.png`)).toBe(false);
    // Storage bytes for uActive must drop after pruning the 100-byte auto revision, expired Trash workspace, and 1000-byte orphan asset!
    const activeUserAfter = h.db.state.users.find((u) => u.id === uActive)!;
    expect(activeUserAfter.storage_bytes_used).toBeLessThan(1900);
  });

  it('enforces tenant isolation on workspaces/devices, guards revoked device re-registration, exposes resend-verification, and preserves referenceHints + trash snapshots', async () => {
    const h = createHarness();
    const now = new Date('2026-11-29T12:00:00Z');
    const nowSec = Math.floor(now.getTime() / 1000);
    h.setNow(now);

    h.setClaims('tok-u1-unverified', {
      sub: 'auth0|u-iso-1',
      email: 'iso1@example.com',
      emailVerified: false,
      displayName: 'Iso One',
      authTimeSeconds: nowSec
    });
    h.setClaims('tok-u1-fresh', {
      sub: 'auth0|u-iso-1',
      email: 'iso1@example.com',
      emailVerified: true,
      displayName: 'Iso One',
      authTimeSeconds: nowSec - 30
    });
    h.setClaims('tok-u1-stale', {
      sub: 'auth0|u-iso-1',
      email: 'iso1@example.com',
      emailVerified: true,
      displayName: 'Iso One',
      authTimeSeconds: nowSec - 600
    });
    h.setClaims('tok-u2', {
      sub: 'auth0|u-iso-2',
      email: 'iso2@example.com',
      emailVerified: true,
      displayName: 'Iso Two',
      authTimeSeconds: nowSec
    });

    // Resend verification works when unverified and becomes a no-op once verified.
    await h.request({ method: 'GET', path: '/v1/me', token: 'tok-u1-unverified' });
    const resend1 = await h.request({
      method: 'POST',
      path: '/v1/account/resend-verification',
      token: 'tok-u1-unverified'
    });
    expect(resend1.status).toBe(200);
    expect(resend1.json.sent).toBe(true);
    expect(h.calls.verificationEmails).toEqual(['auth0|u-iso-1']);

    const me1 = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-u1-fresh' });
    h.grantCloudSync(String((me1.json.user as Record<string, unknown>).id));
    expect((me1.json.quota as Record<string, unknown>).storageBytesLimit).toBe(SYNC_QUOTAS.MAX_STORAGE_BYTES);
    expect(me1.json.cloudCardCount).toBe(0);

    const resend2 = await h.request({
      method: 'POST',
      path: '/v1/account/resend-verification',
      token: 'tok-u1-fresh'
    });
    expect(resend2.status).toBe(200);
    expect(resend2.json.alreadyVerified).toBe(true);

    // Register devices for User 1; verify revoking dev2 does NOT nuke Auth0 sessions for dev1.
    const dev1 = '11111111-1111-4111-8111-000000000001';
    const dev2 = '11111111-1111-4111-8111-000000000002';
    await h.request({
      method: 'POST',
      path: '/v1/devices/register',
      token: 'tok-u1-fresh',
      deviceId: dev1,
      body: { deviceId: dev1, deviceName: 'Mac 1', platform: 'macos', edition: 'Summon' }
    });
    await h.request({
      method: 'POST',
      path: '/v1/devices/register',
      token: 'tok-u1-fresh',
      deviceId: dev2,
      body: { deviceId: dev2, deviceName: 'Mac 2', platform: 'macos', edition: 'Summon' }
    });
    const revRes = await h.request({
      method: 'DELETE',
      path: `/v1/devices/${dev2}`,
      token: 'tok-u1-fresh',
      deviceId: dev1
    });
    expect(revRes.status).toBe(200);
    expect(h.calls.revokedUserSessions).toHaveLength(0);

    // Re-registering revoked dev2 with a stale token is rejected, while fresh auth succeeds.
    const staleReReg = await h.request({
      method: 'POST',
      path: '/v1/devices/register',
      token: 'tok-u1-stale',
      deviceId: dev2,
      body: { deviceId: dev2, deviceName: 'Mac 2', platform: 'macos', edition: 'Summon' }
    });
    expect(staleReReg.status).toBe(401);

    const freshReReg = await h.request({
      method: 'POST',
      path: '/v1/devices/register',
      token: 'tok-u1-fresh',
      deviceId: dev2,
      body: { deviceId: dev2, deviceName: 'Mac 2', platform: 'macos', edition: 'Summon' }
    });
    expect(freshReReg.status).toBe(200);

    // User 2 cannot hijack User 1's device ID or push cards into User 1's workspace.
    const me2 = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-u2' });
    h.grantCloudSync(String((me2.json.user as Record<string, unknown>).id));
    const hijackDev = await h.request({
      method: 'POST',
      path: '/v1/devices/register',
      token: 'tok-u2',
      body: { deviceId: dev1, deviceName: 'Attacker', platform: 'macos', edition: 'Summon' }
    });
    expect(hijackDev.status).toBe(403);
    expect((hijackDev.json.error as Record<string, unknown>).code).toBe('DEVICE_ID_CONFLICT');

    const ws1 = 'A1000000-0000-4000-8000-000000000001';
    const card1 = 'A2000000-0000-4000-8000-000000000001';
    await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-u1-fresh',
      deviceId: dev1,
      body: {
        mutations: [
          {
            mutationId: 'A3000000-0000-4000-8000-000000000001',
            entityType: 'workspace',
            entityId: ws1,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['name'],
            payload: { name: 'Private WS' }
          },
          {
            mutationId: 'A3000000-0000-4000-8000-000000000002',
            entityType: 'card',
            entityId: card1,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['title', 'segments'],
            payload: {
              profileId: ws1,
              cardType: 'snippet',
              title: 'Prompt',
              segments: [{ type: 'text', text: 'Hello' }],
              referenceHints: [{ targetCardId: 'A2000000-0000-4000-8000-000000000099', targetTitle: 'Local Secret', targetWorkspaceName: 'Local WS' }]
            }
          }
        ]
      }
    });

    const crossTenantPush = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-u2',
      body: {
        mutations: [
          {
            mutationId: 'A3000000-0000-4000-8000-000000000003',
            entityType: 'card',
            entityId: 'A2000000-0000-4000-8000-000000000002',
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['title'],
            payload: { profileId: ws1, cardType: 'snippet', title: 'Injected', segments: [] }
          }
        ]
      }
    });
    expect(crossTenantPush.status).toBe(404);
    expect((crossTenantPush.json.error as Record<string, unknown>).code).toBe('WORKSPACE_NOT_FOUND');

    // Soft-delete card1 and pull from cursor 0: verify referenceHints + enriched trash snapshot.
    await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-u1-fresh',
      deviceId: dev1,
      body: {
        mutations: [
          {
            mutationId: 'A3000000-0000-4000-8000-000000000004',
            entityType: 'card',
            entityId: card1,
            operation: 'delete',
            baseRev: 1,
            clientTimestamp: now.toISOString(),
            changedFields: [],
            payload: {}
          }
        ]
      }
    });

    const pulled = await h.request({
      method: 'GET',
      path: '/v1/sync/pull',
      token: 'tok-u1-fresh',
      deviceId: dev2,
      query: { cursor: '0', limit: '50' }
    });
    expect(pulled.status).toBe(200);
    const changes = pulled.json.changes as Record<string, unknown>;
    const pulledCards = changes.cards as Array<Record<string, unknown>>;
    expect(pulledCards[0].referenceHints).toHaveLength(1);
    const pulledTrash = changes.trash as Array<Record<string, unknown>>;
    expect(pulledTrash).toHaveLength(1);
    expect(pulledTrash[0].deletedByDevice).toBe('Mac 1');
    expect(typeof pulledTrash[0].expiresAt).toBe('string');
    expect((pulledTrash[0].snapshot as Record<string, unknown>).title).toBe('Prompt');

    // Pushing a permanent Trash delete via outbox reclaims storage bytes and removes card revisions.
    const storageBeforeTrashPurge = Number(h.db.state.users.find((u) => u.email === 'iso1@example.com')!.storage_bytes_used);
    const purgePush = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-u1-fresh',
      deviceId: dev1,
      body: {
        mutations: [
          {
            mutationId: 'A3000000-0000-4000-8000-000000000005',
            entityType: 'trash',
            entityId: card1,
            operation: 'delete',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['deleted'],
            payload: {}
          }
        ]
      }
    });
    expect(purgePush.status).toBe(200);
    const storageAfterTrashPurge = Number(h.db.state.users.find((u) => u.email === 'iso1@example.com')!.storage_bytes_used);
    expect(storageAfterTrashPurge).toBeLessThan(storageBeforeTrashPurge);

    // Cross-account Apple StoreKit receipt replay is rejected with 409 TRANSACTION_ALREADY_LINKED.
    h.appleTransactions.set('jws-shared-tx', {
      bundleId: 'com.summon.app',
      originalTransactionId: '1000000777',
      expiresDate: now.getTime() + 30 * 24 * 60 * 60 * 1000
    });
    const firstClaim = await h.request({
      method: 'POST',
      path: '/v1/billing/apple/verify',
      token: 'tok-u1-fresh',
      body: { signedTransactionInfo: 'jws-shared-tx' }
    });
    expect(firstClaim.status).toBe(200);
    const replayAttempt = await h.request({
      method: 'POST',
      path: '/v1/billing/apple/verify',
      token: 'tok-u2',
      body: { signedTransactionInfo: 'jws-shared-tx' }
    });
    expect(replayAttempt.status).toBe(409);
    expect((replayAttempt.json.error as Record<string, unknown>).code).toBe('TRANSACTION_ALREADY_LINKED');
  });

  it('validates Auth0 HIBP k-anonymity helper and pre-hijacking policy', async () => {
    const sha1 = crypto.createHash('sha1').update('correct horse battery staple').digest('hex').toUpperCase();
    const suffix = sha1.slice(5);
    const breached = await checkHibpPassword('correct horse battery staple', async () =>
      new Response(`${suffix}:42\nOTHER:1\n`, { status: 200 })
    );
    expect(breached).toEqual({ breached: true, breachCount: 42 });

    expect(
      evaluatePreHijackingPolicy({
        incomingProvider: 'google-oauth2',
        incomingProviderSub: 'google-oauth2|new',
        incomingEmailVerified: true,
        existingSameEmailUsers: [
          { userId: 'U1', provider: 'auth0', providerSub: 'auth0|old', emailVerified: false }
        ]
      }).action
    ).toBe('claim_unverified_squat');

    expect(
      evaluatePreHijackingPolicy({
        incomingProvider: 'google-oauth2',
        incomingProviderSub: 'google-oauth2|new',
        incomingEmailVerified: true,
        existingSameEmailUsers: [
          { userId: 'U1', provider: 'auth0', providerSub: 'auth0|old', emailVerified: true }
        ]
      }).action
    ).toBe('require_explicit_link');
  });

  it('preserves same-entity delete->restore order, logs revived workspace sync_changes, and allows fresh-auth DELETE /account from a revoked device', async () => {
    const now = new Date('2026-11-30T15:00:00Z');
    const h = createHarness();
    h.setNow(now);
    const devA = 'D9000000-0000-4000-8000-000000000001';
    const devB = 'D9000000-0000-4000-8000-000000000002';
    const wsId = 'E9000000-0000-4000-8000-000000000001';
    const cardId = 'F9000000-0000-4000-8000-000000000001';

    h.setClaims('tok-fresh', {
      sub: 'auth0|wave-user',
      email: 'wave@example.com',
      emailVerified: true,
      displayName: 'Wave User',
      authTimeSeconds: Math.floor(now.getTime() / 1000) - 10
    });

    // 1. Unit check: sortMutationsForFkSafety preserves upsert -> delete -> upsert on the same card.
    const ordered = sortMutationsForFkSafety([
      {
        mutationId: '10000000-0000-4000-8000-000000000001',
        entityType: 'card',
        entityId: cardId,
        operation: 'upsert',
        baseRev: 0,
        clientTimestamp: now.toISOString(),
        changedFields: ['title'],
        payload: { title: 'v1' }
      },
      {
        mutationId: '10000000-0000-4000-8000-000000000002',
        entityType: 'card',
        entityId: cardId,
        operation: 'delete',
        baseRev: 1,
        clientTimestamp: now.toISOString(),
        changedFields: ['deleted'],
        payload: {}
      },
      {
        mutationId: '10000000-0000-4000-8000-000000000003',
        entityType: 'card',
        entityId: cardId,
        operation: 'upsert',
        baseRev: 1,
        clientTimestamp: now.toISOString(),
        changedFields: ['title'],
        payload: { title: 'restored' }
      }
    ]);
    expect(ordered.map((m) => m.operation)).toEqual(['upsert', 'delete', 'upsert']);

    // Bootstrap account and register devices A & B.
    const waveMe = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-fresh' });
    expect(waveMe.status).toBe(200);
    h.grantCloudSync(String((waveMe.json.user as Record<string, unknown>).id));
    expect(
      (await h.request({
        method: 'POST',
        path: '/v1/devices/register',
        token: 'tok-fresh',
        deviceId: devA,
        body: { deviceId: devA, deviceName: 'Mac A', platform: 'macos', edition: 'Summon Direct', osVersion: '15.0', appVersion: '1.5.0' }
      })).status
    ).toBe(200);
    expect(
      (await h.request({
        method: 'POST',
        path: '/v1/devices/register',
        token: 'tok-fresh',
        deviceId: devB,
        body: { deviceId: devB, deviceName: 'Mac B', platform: 'macos', edition: 'Summon', osVersion: '15.0', appVersion: '1.5.0' }
      })).status
    ).toBe(200);

    // 2. Create workspace + card, soft-delete workspace on Dev A, then edit card offline from Dev B (revives workspace + card!).
    const createPush = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-fresh',
      deviceId: devA,
      body: {
        mutations: [
          {
            mutationId: '20000000-0000-4000-8000-000000000001',
            entityType: 'workspace',
            entityId: wsId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['name', 'creationOrder', 'masterListFrame'],
            payload: { name: 'Revivable', creationOrder: 0, masterListFrame: { x: 0, y: 0, width: 320, height: 500 } }
          },
          {
            mutationId: '20000000-0000-4000-8000-000000000002',
            entityType: 'card',
            entityId: cardId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['title'],
            payload: { profileId: wsId, cardType: 'snippet', title: 'Keep Me', segments: [{ type: 'text', text: 'v1' }] }
          }
        ]
      }
    });
    expect(createPush.status).toBe(200);

    const deleteWsPush = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-fresh',
      deviceId: devA,
      body: {
        mutations: [
          {
            mutationId: '20000000-0000-4000-8000-000000000003',
            entityType: 'workspace',
            entityId: wsId,
            operation: 'delete',
            baseRev: 1,
            clientTimestamp: now.toISOString(),
            changedFields: ['deleted'],
            payload: {}
          }
        ]
      }
    });
    expect(deleteWsPush.status).toBe(200);
    const cursorAfterDelete = Number(deleteWsPush.json.latestCursor);

    const revivePush = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-fresh',
      deviceId: devB,
      body: {
        mutations: [
          {
            mutationId: '20000000-0000-4000-8000-000000000004',
            entityType: 'card',
            entityId: cardId,
            operation: 'upsert',
            baseRev: 1,
            clientTimestamp: new Date(now.getTime() + 5_000).toISOString(),
            changedFields: ['title'],
            payload: { profileId: wsId, cardType: 'snippet', title: 'Edited Offline', segments: [{ type: 'text', text: 'v2' }] }
          }
        ]
      }
    });
    expect(revivePush.status).toBe(200);

    // Pull since delete cursor must emit BOTH the revived workspace (deletedAt === null) AND the revived card!
    const pullAfterRevive = await h.request({
      method: 'GET',
      path: '/v1/sync/pull',
      query: { cursor: String(cursorAfterDelete), limit: '100' },
      token: 'tok-fresh',
      deviceId: devA
    });
    expect(pullAfterRevive.status).toBe(200);
    const pulledChanges = pullAfterRevive.json.changes as {
      workspaces: Array<{ id: string; deletedAt: string | null }>;
      cards: Array<{ id: string; deletedAt: string | null; title: string }>;
    };
    expect(pulledChanges.workspaces.some((w) => w.id === wsId && w.deletedAt === null)).toBe(true);
    expect(pulledChanges.cards.some((c) => c.id === cardId && c.deletedAt === null && c.title === 'Edited Offline')).toBe(true);

    // 3. Revoke Dev A, then verify fresh-auth DELETE /v1/account still succeeds (Guideline 5.1.1(v)).
    expect(
      (await h.request({ method: 'DELETE', path: `/v1/devices/${devA}`, token: 'tok-fresh', deviceId: devB })).status
    ).toBe(200);
    const delAccountRes = await h.request({
      method: 'DELETE',
      path: '/v1/account',
      token: 'tok-fresh',
      deviceId: devA,
      body: { confirm: 'DELETE' }
    });
    expect(delAccountRes.status).toBe(200);
    expect(delAccountRes.json.deleted).toBe(true);
  });

  it('emits purged Trash tombstones on /sync/pull after permanent delete & restore, and exports null empty appearance with concurrent S3 PNGs', async () => {
    const now = new Date('2026-12-01T10:00:00Z');
    const h = createHarness();
    h.setNow(now);
    const devA = 'D8000000-0000-4000-8000-000000000001';
    const wsId = 'E8000000-0000-4000-8000-000000000001';
    const cardPurge = 'F8000000-0000-4000-8000-000000000001';
    const cardRestore = 'F8000000-0000-4000-8000-000000000002';

    h.setClaims('tok-tomb', {
      sub: 'auth0|tomb-user',
      email: 'tomb@example.com',
      emailVerified: true,
      displayName: 'Tomb User',
      authTimeSeconds: Math.floor(now.getTime() / 1000) - 10
    });

    const me = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-tomb' });
    const userId = String((me.json.user as Record<string, unknown>).id);
    h.grantCloudSync(userId);
    await h.request({
      method: 'POST',
      path: '/v1/devices/register',
      token: 'tok-tomb',
      deviceId: devA,
      body: { deviceId: devA, deviceName: 'Mac A', platform: 'macos', edition: 'Summon', osVersion: '15.0', appVersion: '1.5.0' }
    });

    // Seed workspace + 2 cards with distinct PNG assets
    const hash1 = '1'.repeat(64);
    const hash2 = '2'.repeat(64);
    const key1 = `users/${userId}/assets/${hash1}.png`;
    const key2 = `users/${userId}/assets/${hash2}.png`;
    h.s3Objects.set(key1, Buffer.from('PNG_ONE'));
    h.s3Objects.set(key2, Buffer.from('PNG_TWO'));
    h.db.state.assets.push(
      { owner_user_id: userId, sha256: hash1, byte_size: 7, s3_key: key1, uploaded_at: now.toISOString() },
      { owner_user_id: userId, sha256: hash2, byte_size: 7, s3_key: key2, uploaded_at: now.toISOString() }
    );

    const pushCreate = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-tomb',
      deviceId: devA,
      body: {
        mutations: [
          {
            mutationId: '30000000-0000-4000-8000-000000000001',
            entityType: 'workspace',
            entityId: wsId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['name', 'creationOrder', 'masterListFrame'],
            payload: { name: 'Main', creationOrder: 0, masterListFrame: { x: 0, y: 0, width: 320, height: 500 } }
          },
          {
            mutationId: '30000000-0000-4000-8000-000000000002',
            entityType: 'card',
            entityId: cardPurge,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['title', 'appearance'],
            payload: { profileId: wsId, cardType: 'snippet', title: 'To Purge', imageAssetId: hash1, segments: [] }
          },
          {
            mutationId: '30000000-0000-4000-8000-000000000003',
            entityType: 'card',
            entityId: cardRestore,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['title', 'appearance'],
            payload: { profileId: wsId, cardType: 'snippet', title: 'To Restore', imageAssetId: hash2, segments: [] }
          }
        ]
      }
    });
    expect(pushCreate.status).toBe(200);

    // Account export before any preferences push returns appearance: null and embeds both S3 PNGs concurrently
    const exported = await h.request({ method: 'GET', path: '/v1/account/export', token: 'tok-tomb' });
    expect(exported.status).toBe(200);
    expect(exported.json.appearance).toBeNull();
    const embedded = exported.json.embeddedAssets as Record<string, string>;
    expect(Buffer.from(embedded[hash1], 'base64').toString('utf8')).toBe('PNG_ONE');
    expect(Buffer.from(embedded[hash2], 'base64').toString('utf8')).toBe('PNG_TWO');

    // Soft-delete both cards into Trash
    const pushDelete = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-tomb',
      deviceId: devA,
      body: {
        mutations: [
          {
            mutationId: '30000000-0000-4000-8000-000000000004',
            entityType: 'card',
            entityId: cardPurge,
            operation: 'delete',
            baseRev: 1,
            clientTimestamp: now.toISOString(),
            changedFields: ['deleted'],
            payload: {}
          },
          {
            mutationId: '30000000-0000-4000-8000-000000000005',
            entityType: 'card',
            entityId: cardRestore,
            operation: 'delete',
            baseRev: 1,
            clientTimestamp: now.toISOString(),
            changedFields: ['deleted'],
            payload: {}
          }
        ]
      }
    });
    expect(pushDelete.status).toBe(200);
    const cursorAfterSoftDelete = Number(pushDelete.json.latestCursor);

    // Permanently purge cardPurge and restore cardRestore
    expect((await h.request({ method: 'DELETE', path: `/v1/trash/${cardPurge}`, token: 'tok-tomb', deviceId: devA })).status).toBe(200);
    expect((await h.request({ method: 'POST', path: `/v1/trash/${cardRestore}/restore`, token: 'tok-tomb', deviceId: devA })).status).toBe(200);

    // Pulling since soft-delete must emit `{ id, purged: true }` for BOTH cards so other devices clear stale Trash rows
    const pullRes = await h.request({
      method: 'GET',
      path: '/v1/sync/pull',
      query: { cursor: String(cursorAfterSoftDelete), limit: '100' },
      token: 'tok-tomb',
      deviceId: devA
    });
    expect(pullRes.status).toBe(200);
    const pulledTrash = (pullRes.json.changes as { trash: Array<{ id: string; purged?: boolean }> }).trash;
    expect(pulledTrash).toContainEqual({ id: cardPurge, purged: true });
    expect(pulledTrash).toContainEqual({ id: cardRestore, purged: true });
  });

  it('syncs and field-merges per-profile themeSettings independently of workspace name updates', async () => {
    const h = createHarness();
    const now = new Date('2026-12-06T12:00:00Z');
    const nowSec = Math.floor(now.getTime() / 1000);
    h.setClaims('tok-theme', {
      sub: 'auth0|per-profile-theme',
      email: 'theme@example.com',
      emailVerified: true,
      displayName: 'Theme User',
      authTimeSeconds: nowSec
    });

    const me = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-theme' });
    const userId = String((me.json.user as Record<string, unknown>).id);
    await h.grantCloudSync(userId);
    const devA = '40000000-0000-4000-8000-000000000001';
    const devB = '40000000-0000-4000-8000-000000000002';
    const wsId = '40000000-0000-4000-8000-000000000010';

    const initialTheme = {
      themeId: 'golden-hour',
      surfaceEffect: 'themeDefault',
      backdropTintLight: 0.2,
      backdropTintDark: 0.25,
      backdropBlurStyle: 'none',
      backdropBlurIntensity: 0.5,
      runningGlowColorHex: '#D9480F',
      themeOverrides: {},
      hasUnsavedThemeEdits: false
    };

    const createRes = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-theme',
      deviceId: devA,
      body: {
        mutations: [
          {
            mutationId: '40000000-0000-4000-8000-000000000101',
            entityType: 'workspace',
            entityId: wsId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['name', 'creationOrder', 'masterListFrame', 'themeSettings'],
            payload: {
              name: 'Life',
              creationOrder: 0,
              masterListFrame: { x: 900, y: 48, width: 320, height: 520 },
              themeSettings: initialTheme
            }
          }
        ]
      }
    });
    expect(createRes.status).toBe(200);

    // Device A renames workspace while Device B concurrently changes its themeSettings at baseRev 1
    const renameRes = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-theme',
      deviceId: devA,
      body: {
        mutations: [
          {
            mutationId: '40000000-0000-4000-8000-000000000102',
            entityType: 'workspace',
            entityId: wsId,
            operation: 'upsert',
            baseRev: 1,
            clientTimestamp: new Date(now.getTime() + 1000).toISOString(),
            changedFields: ['name'],
            payload: { name: 'Personal Focus' }
          }
        ]
      }
    });
    expect(renameRes.status).toBe(200);

    const updatedTheme = {
      ...initialTheme,
      themeId: 'gridline',
      backdropBlurStyle: 'clearFrost',
      backdropBlurIntensity: 0.65,
      runningGlowColorHex: '#2B5BFF'
    };
    const themeRes = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-theme',
      deviceId: devB,
      body: {
        mutations: [
          {
            mutationId: '40000000-0000-4000-8000-000000000103',
            entityType: 'workspace',
            entityId: wsId,
            operation: 'upsert',
            baseRev: 1,
            clientTimestamp: new Date(now.getTime() + 2000).toISOString(),
            changedFields: ['themeSettings'],
            payload: { themeSettings: updatedTheme }
          }
        ]
      }
    });
    expect(themeRes.status).toBe(200);

    // Pull must preserve BOTH the new name AND the new per-profile themeSettings
    const pullRes = await h.request({
      method: 'GET',
      path: '/v1/sync/pull',
      query: { cursor: '0', limit: '50' },
      token: 'tok-theme',
      deviceId: devA
    });
    expect(pullRes.status).toBe(200);
    const pulledWorkspaces = (pullRes.json.changes as { workspaces: Array<Record<string, unknown>> }).workspaces;
    expect(pulledWorkspaces).toHaveLength(1);
    expect(pulledWorkspaces[0].name).toBe('Personal Focus');
    expect(pulledWorkspaces[0].themeSettings).toEqual(updatedTheme);

    // Account export also preserves per-profile themeSettings
    const exported = await h.request({ method: 'GET', path: '/v1/account/export', token: 'tok-theme' });
    expect(exported.status).toBe(200);
    const exportedProfiles = exported.json.profiles as Array<Record<string, unknown>>;
    expect(exportedProfiles[0].themeSettings).toEqual(updatedTheme);

    // Spatial Zone push/pull + concurrent field-level merge of `zoneDescription` and `appearance`
    const zoneId = '50000000-0000-4000-8000-000000000201';
    const createZoneRes = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-theme',
      deviceId: devA,
      body: {
        mutations: [
          {
            mutationId: '50000000-0000-4000-8000-000000000202',
            entityType: 'zone',
            entityId: zoneId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['title', 'zoneDescription', 'tint', 'appearance', 'frame', 'minimized'],
            payload: {
              profileId: wsId,
              title: 'Focus Cluster',
              zoneDescription: 'Initial notes',
              tint: 'blue',
              surfaceStyle: 'frosted_blur',
              expandedFrame: { x: 40, y: 40, width: 420, height: 300 },
              collapsedFrame: { x: 40, y: 40, width: 120, height: 120 },
              isMinimized: false,
              minimizedCardIds: [],
              zIndex: 1
            }
          }
        ]
      }
    });
    expect(createZoneRes.status).toBe(200);

    // Device A updates description while Device B concurrently switches to clean_flat + custom Light/Dark colors at baseRev 1
    const descRes = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-theme',
      deviceId: devA,
      body: {
        mutations: [
          {
            mutationId: '50000000-0000-4000-8000-000000000203',
            entityType: 'zone',
            entityId: zoneId,
            operation: 'upsert',
            baseRev: 1,
            clientTimestamp: new Date(now.getTime() + 1000).toISOString(),
            changedFields: ['zoneDescription'],
            payload: { profileId: wsId, zoneDescription: 'Updated on Mac' }
          }
        ]
      }
    });
    expect(descRes.status).toBe(200);

    const appRes = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-theme',
      deviceId: devB,
      body: {
        mutations: [
          {
            mutationId: '50000000-0000-4000-8000-000000000204',
            entityType: 'zone',
            entityId: zoneId,
            operation: 'upsert',
            baseRev: 1,
            clientTimestamp: new Date(now.getTime() + 2000).toISOString(),
            changedFields: ['appearance'],
            payload: {
              profileId: wsId,
              surfaceStyle: 'clean_flat',
              backgroundColorHex: '#EEF2FF',
              foregroundColorHex: '#1E1B4B',
              darkBackgroundColorHex: '#1E1B4B',
              darkForegroundColorHex: '#EEF2FF',
              colorPresetId: null
            }
          }
        ]
      }
    });
    expect(appRes.status).toBe(200);

    const pullZonesRes = await h.request({
      method: 'GET',
      path: '/v1/sync/pull',
      query: { cursor: '0', limit: '50' },
      token: 'tok-theme',
      deviceId: devA
    });
    expect(pullZonesRes.status).toBe(200);
    const pulledZones = (pullZonesRes.json.changes as { zones: Array<Record<string, unknown>> }).zones;
    expect(pulledZones).toHaveLength(1);
    expect(pulledZones[0].zoneDescription).toBe('Updated on Mac');
    expect(pulledZones[0].surfaceStyle).toBe('clean_flat');
    expect(pulledZones[0].backgroundColorHex).toBe('#EEF2FF');
    expect(pulledZones[0].darkForegroundColorHex).toBe('#EEF2FF');
  });

  it('persists and merges unified 3-state card.appearance and zone.appearance across push and pull', async () => {
    const h = createHarness();
    const now = new Date('2026-12-08T18:00:00Z');
    h.setNow(now);
    h.setClaims('tok-app', {
      sub: 'auth0|unified-app',
      email: 'unified-app@example.com',
      emailVerified: true,
      displayName: 'Unified',
      authTimeSeconds: Math.floor(now.getTime() / 1000)
    });
    const me = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-app' });
    const userId = String((me.json.user as Record<string, unknown>).id);
    h.grantCloudSync(userId, 30);

    const wsId = '60000000-0000-4000-8000-000000000001';
    const cardId = '60000000-0000-4000-8000-000000000002';
    const zoneId = '60000000-0000-4000-8000-000000000003';
    const devA = '60000000-0000-4000-8000-0000000000AA';
    const devB = '60000000-0000-4000-8000-0000000000BB';

    const cardAppearance = {
      source: 'custom',
      customStyle: {
        light: { backgroundColorHex: '#FFF8EB', foregroundColorHex: '#1E1B18', backgroundOpacity: 1 },
        dark: { backgroundColorHex: '#1A2233', foregroundColorHex: '#F8FAFC', backgroundOpacity: 0.9 },
        blurStyle: 'softMist',
        blurIntensity: 0.35,
        frameStyle: 'decoDouble'
      }
    };
    const zoneAppearance = {
      source: 'theme',
      themeId: 'phosphor'
    };

    const seedRes = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-app',
      deviceId: devA,
      body: {
        mutations: [
          {
            mutationId: '60000000-0000-4000-8000-000000000101',
            entityType: 'workspace',
            entityId: wsId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['name'],
            payload: { name: 'Craft Board', creationOrder: 0 }
          },
          {
            mutationId: '60000000-0000-4000-8000-000000000102',
            entityType: 'card',
            entityId: cardId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['title', 'appearance'],
            payload: {
              profileId: wsId,
              cardType: 'snippet',
              title: 'Styled Card',
              segments: [],
              appearance: cardAppearance
            }
          },
          {
            mutationId: '60000000-0000-4000-8000-000000000103',
            entityType: 'zone',
            entityId: zoneId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['title', 'appearance'],
            payload: {
              profileId: wsId,
              title: 'Phosphor Zone',
              tint: 'neutral',
              appearance: zoneAppearance
            }
          }
        ]
      }
    });
    expect(seedRes.status).toBe(200);

    // Concurrent disjoint update: Device A edits card title while Device B rebinds card.appearance to "sunday-comics"
    const titleEdit = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-app',
      deviceId: devA,
      body: {
        mutations: [
          {
            mutationId: '60000000-0000-4000-8000-000000000104',
            entityType: 'card',
            entityId: cardId,
            operation: 'upsert',
            baseRev: 1,
            clientTimestamp: new Date(now.getTime() + 1000).toISOString(),
            changedFields: ['title'],
            payload: { profileId: wsId, title: 'Renamed Styled Card' }
          }
        ]
      }
    });
    expect(titleEdit.status).toBe(200);

    const appEdit = await h.request({
      method: 'POST',
      path: '/v1/sync/push',
      token: 'tok-app',
      deviceId: devB,
      body: {
        mutations: [
          {
            mutationId: '60000000-0000-4000-8000-000000000105',
            entityType: 'card',
            entityId: cardId,
            operation: 'upsert',
            baseRev: 1,
            clientTimestamp: new Date(now.getTime() + 2000).toISOString(),
            changedFields: ['appearance'],
            payload: {
              profileId: wsId,
              appearance: { source: 'theme', themeId: 'sunday-comics' }
            }
          }
        ]
      }
    });
    expect(appEdit.status).toBe(200);

    const pullRes = await h.request({
      method: 'GET',
      path: '/v1/sync/pull',
      query: { cursor: '0', limit: '50' },
      token: 'tok-app',
      deviceId: devA
    });
    expect(pullRes.status).toBe(200);
    const changes = pullRes.json.changes as {
      cards: Array<Record<string, unknown>>;
      zones: Array<Record<string, unknown>>;
    };
    expect(changes.cards[0].title).toBe('Renamed Styled Card');
    expect(changes.cards[0].appearance).toEqual({ source: 'theme', themeId: 'sunday-comics' });
    expect(changes.zones[0].appearance).toEqual(zoneAppearance);
  });
});

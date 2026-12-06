import { describe, expect, it } from 'vitest';
import type Stripe from 'stripe';
import { handleAccountExport } from '../src/account/accountHandler';
import { handleDeleteAccount } from '../src/account/deleteAccountHandler';
import {
  handleAppleVerifyTransaction,
  handleAppleWebhook,
  type AppleBillingVerifier
} from '../src/billing/appleStoreKit';
import { computeResolvedEntitlement, ensureInitialTrialIfEligible } from '../src/billing/entitlements';
import {
  handleCreateStripeCheckout,
  handleStripeWebhook,
  ProductionStripeGateway,
  type BillingSku,
  type StripeGateway
} from '../src/billing/stripeBilling';
import { loadConfigFromEnv } from '../src/config';
import { runNightlyCleanup } from '../src/jobs/nightlyCleanup';
import { handlePresignDownload, handlePresignUpload, type ObjectStorageService } from '../src/sync/assetsHandler';
import {
  evaluateRevisionCoalescing,
  mergeChecklistTypePayloads,
  resolveCustomThemeMerge
} from '../src/sync/conflictResolver';
import { handleSyncPull } from '../src/sync/pullHandler';
import { handleSyncPush } from '../src/sync/pushHandler';
import { handlePatchRevision } from '../src/sync/revisionsHandler';
import { handleRestoreTrashItem } from '../src/sync/trashHandler';
import { InMemoryDbPool } from './inMemoryDb';
import { SYNC_QUOTAS, type AuthenticatedContext, type UserRow } from '../src/types';

function makeFakeStripe(eventsByRawBody: Map<string, Stripe.Event>): {
  gateway: StripeGateway;
  checkoutCalls: Array<{ mode?: string; sku?: BillingSku; priceId: string }>;
} {
  const checkoutCalls: Array<{ mode?: string; sku?: BillingSku; priceId: string }> = [];
  const gateway: StripeGateway = {
    getPriceId(sku) {
      if (sku === 'pro_lifetime') return 'price_pro_29_onetime';
      if (sku === 'cloud_sync_annual' || sku === 'annual') return 'price_sync_annual';
      return 'price_sync_399_monthly';
    },
    async createCheckoutSession(params) {
      checkoutCalls.push({ mode: params.mode, sku: params.sku, priceId: params.priceId });
      return { url: `https://checkout.stripe.test/${params.sku}`, sessionId: 'cs_test_1' };
    },
    async createPortalSession() {
      return { url: 'https://billing.stripe.test/portal' };
    },
    async cancelSubscription() {},
    verifyWebhookEvent(rawBody) {
      const ev = eventsByRawBody.get(rawBody);
      if (!ev) throw new Error('Invalid sig');
      return ev;
    }
  };
  return { gateway, checkoutCalls };
}

describe('EXP11: $29 One-Time Summon Pro + $3.99/mo Cloud Sync Entitlement Split', () => {
  it('creates payment checkout for pro_lifetime, subscription checkout for cloud_sync_monthly, and preserves permanent Pro after sync cancellation', async () => {
    const db = new InMemoryDbPool();
    const userId = '11111111-1111-4111-8111-111111111111';
    const user: UserRow = {
      id: userId,
      email: 'builder@example.com',
      email_normalized: 'builder@example.com',
      email_verified: true,
      display_name: 'Builder',
      trial_started_at: '2026-01-01T00:00:00Z',
      trial_ends_at: '2026-01-15T00:00:00Z',
      storage_bytes_used: 0,
      created_at: '2026-01-01T00:00:00Z',
      updated_at: '2026-01-01T00:00:00Z'
    };
    db.state.users.push(user);

    const events = new Map<string, Stripe.Event>();
    const { gateway, checkoutCalls } = makeFakeStripe(events);
    const config = loadConfigFromEnv({});
    const ctx: AuthenticatedContext = {
      userId,
      provider: 'auth0',
      providerSub: 'auth0|builder',
      email: user.email,
      emailVerified: true,
      displayName: user.display_name,
      authTimeSeconds: Math.floor(Date.now() / 1000),
      deviceId: '22222222-2222-4222-8222-222222222222',
      deviceName: 'Test Mac'
    };

    // 1. Checkout for $29 one-time Pro unlock uses mode: 'payment'
    const proCheckout = await handleCreateStripeCheckout({
      db,
      stripe: gateway,
      config,
      ctx,
      body: { sku: 'pro_lifetime' }
    });
    expect(proCheckout.url).toContain('pro_lifetime');
    expect(checkoutCalls[0]).toEqual({
      mode: 'payment',
      sku: 'pro_lifetime',
      priceId: 'price_pro_29_onetime'
    });

    // 2. Webhook completes $29 one-time payment -> hasLocalPro = true, hasCloudSync = false!
    events.set('ev_pro', {
      type: 'checkout.session.completed',
      data: {
        object: {
          mode: 'payment',
          customer: 'cus_123',
          payment_intent: 'pi_pro_29',
          metadata: { summon_user_id: userId, summon_sku: 'pro_lifetime' }
        }
      }
    } as unknown as Stripe.Event);

    await handleStripeWebhook({
      db,
      stripe: gateway,
      rawBody: 'ev_pro',
      signatureHeader: 'sig_ok',
      now: new Date('2026-02-01T00:00:00Z')
    });

    let ent = computeResolvedEntitlement(
      user,
      db.state.entitlements.find((e) => e.user_id === userId),
      new Date('2026-02-01T00:00:00Z')
    );
    expect(ent.proUnlockedPermanently).toBe(true);
    expect(ent.hasLocalPro).toBe(true);
    expect(ent.hasCloudSync).toBe(false);
    expect(ent.isSyncAllowed).toBe(false);

    // 3. Checkout for $3.99/mo Cloud Sync uses mode: 'subscription'
    await handleCreateStripeCheckout({
      db,
      stripe: gateway,
      config,
      ctx,
      body: { sku: 'cloud_sync_monthly' }
    });
    expect(checkoutCalls[1]).toEqual({
      mode: 'subscription',
      sku: 'cloud_sync_monthly',
      priceId: 'price_sync_399_monthly'
    });

    // 4. Activate Cloud Sync subscription -> BOTH hasLocalPro and hasCloudSync are true
    events.set('ev_sync_start', {
      type: 'checkout.session.completed',
      data: {
        object: {
          mode: 'subscription',
          customer: 'cus_123',
          subscription: 'sub_sync_399',
          metadata: { summon_user_id: userId, summon_sku: 'cloud_sync_monthly' }
        }
      }
    } as unknown as Stripe.Event);

    await handleStripeWebhook({
      db,
      stripe: gateway,
      rawBody: 'ev_sync_start',
      signatureHeader: 'sig_ok',
      now: new Date('2026-02-05T00:00:00Z')
    });

    ent = computeResolvedEntitlement(
      user,
      db.state.entitlements.find((e) => e.user_id === userId),
      new Date('2026-02-05T00:00:00Z')
    );
    expect(ent.proUnlockedPermanently).toBe(true);
    expect(ent.hasLocalPro).toBe(true);
    expect(ent.hasCloudSync).toBe(true);
    expect(ent.isSyncAllowed).toBe(true);

    // 5. Cancel Cloud Sync subscription -> hasCloudSync becomes false, but proUnlockedPermanently & hasLocalPro REMAIN TRUE!
    events.set('ev_sync_cancel', {
      type: 'customer.subscription.deleted',
      data: {
        object: {
          id: 'sub_sync_399',
          customer: 'cus_123',
          status: 'canceled',
          metadata: { summon_user_id: userId }
        }
      }
    } as unknown as Stripe.Event);

    await handleStripeWebhook({
      db,
      stripe: gateway,
      rawBody: 'ev_sync_cancel',
      signatureHeader: 'sig_ok',
      now: new Date('2026-03-10T00:00:00Z')
    });

    ent = computeResolvedEntitlement(
      user,
      db.state.entitlements.find((e) => e.user_id === userId),
      new Date('2026-03-10T00:00:00Z')
    );
    expect(ent.hasCloudSync).toBe(false);
    expect(ent.isSyncAllowed).toBe(false);
    expect(ent.proUnlockedPermanently).toBe(true);
    expect(ent.hasLocalPro).toBe(true);
    expect(ent.hasStripeCustomer).toBe(true);

    // 6. Duplicate $29 Pro purchase is rejected with 409 PRO_ALREADY_UNLOCKED
    await expect(
      handleCreateStripeCheckout({
        db,
        stripe: gateway,
        config,
        ctx,
        body: { sku: 'pro_lifetime' }
      })
    ).rejects.toMatchObject({ statusCode: 409, code: 'PRO_ALREADY_UNLOCKED' });

    // 7. Full refund on the one-time Pro payment revokes proUnlockedPermanently cleanly
    events.set('ev_pro_refund', {
      type: 'charge.refunded',
      data: {
        object: {
          payment_intent: 'pi_pro_29',
          refunded: true,
          amount: 2900,
          amount_refunded: 2900
        }
      }
    } as unknown as Stripe.Event);

    await handleStripeWebhook({
      db,
      stripe: gateway,
      rawBody: 'ev_pro_refund',
      signatureHeader: 'sig_ok',
      now: new Date('2026-03-15T00:00:00Z')
    });

    ent = computeResolvedEntitlement(
      user,
      db.state.entitlements.find((e) => e.user_id === userId),
      new Date('2026-03-15T00:00:00Z')
    );
    expect(ent.proUnlockedPermanently).toBe(false);
    expect(ent.hasLocalPro).toBe(false);
  });

  it('fails fast when proLifetimePriceId is missing, gates async unpaid sessions, and tolerates already-canceled Stripe sub on account deletion', async () => {
    const prodStripe = new ProductionStripeGateway({
      secretKey: 'sk_test_123',
      webhookSecret: 'whsec_123',
      proMonthlyPriceId: 'price_monthly',
      proAnnualPriceId: 'price_annual'
    });
    expect(() => prodStripe.getPriceId('pro_lifetime')).toThrow(/proLifetimePriceId/);

    const db = new InMemoryDbPool();
    const userId = '33333333-3333-4333-8333-333333333333';
    const now = new Date('2026-04-01T12:00:00Z');
    const user: UserRow = {
      id: userId,
      email: 'async@example.com',
      email_normalized: 'async@example.com',
      email_verified: true,
      display_name: 'Async User',
      trial_started_at: '2026-01-01T00:00:00Z',
      trial_ends_at: '2026-01-15T00:00:00Z',
      storage_bytes_used: 0,
      created_at: '2026-01-01T00:00:00Z',
      updated_at: '2026-01-01T00:00:00Z'
    };
    db.state.users.push(user);

    const events = new Map<string, Stripe.Event>();
    const { gateway } = makeFakeStripe(events);

    // Async payment (payment_status: 'unpaid') must NOT unlock Pro on checkout.session.completed
    events.set('ev_unpaid', {
      type: 'checkout.session.completed',
      data: {
        object: {
          mode: 'payment',
          payment_status: 'unpaid',
          customer: 'cus_async',
          payment_intent: 'pi_async',
          metadata: { summon_user_id: userId, summon_sku: 'pro_lifetime' }
        }
      }
    } as unknown as Stripe.Event);

    await handleStripeWebhook({
      db,
      stripe: gateway,
      rawBody: 'ev_unpaid',
      signatureHeader: 'sig_ok',
      now
    });
    expect(db.state.entitlements.find((e) => e.user_id === userId)).toBeUndefined();

    // Once checkout.session.async_payment_succeeded fires, Pro unlocks permanently
    events.set('ev_async_paid', {
      type: 'checkout.session.async_payment_succeeded',
      data: {
        object: {
          mode: 'payment',
          payment_status: 'paid',
          customer: 'cus_async',
          payment_intent: 'pi_async',
          metadata: { summon_user_id: userId, summon_sku: 'pro_lifetime' }
        }
      }
    } as unknown as Stripe.Event);
    await handleStripeWebhook({
      db,
      stripe: gateway,
      rawBody: 'ev_async_paid',
      signatureHeader: 'sig_ok',
      now
    });
    expect(db.state.entitlements.find((e) => e.user_id === userId)?.pro_unlocked_permanently).toBe(true);

    // Account deletion tolerates Stripe 404 resource_missing on an already-canceled subscription
    db.state.entitlements[0].source = 'stripe';
    db.state.entitlements[0].status = 'active';
    db.state.entitlements[0].stripe_subscription_id = 'sub_already_gone';
    const ctx: AuthenticatedContext = {
      userId,
      provider: 'auth0',
      providerSub: 'auth0|async',
      email: user.email,
      emailVerified: true,
      displayName: user.display_name,
      authTimeSeconds: Math.floor(now.getTime() / 1000) - 10,
      deviceId: null,
      deviceName: 'Web'
    };
    const res = await handleDeleteAccount({
      db,
      storage: {
        presignPut: async () => '',
        presignGet: async () => '',
        getObjectBuffer: async () => null,
        listKeysByPrefix: async () => [],
        deleteKeys: async () => 0
      },
      auth0: {
        linkIdentity: async () => {},
        unlinkIdentity: async () => {},
        sendVerificationEmail: async () => {},
        getUserIdpRefreshTokens: async () => ({}),
        decryptToken: async (x) => x,
        encryptToken: async (x) => x,
        revokeAppleRefreshToken: async () => {},
        revokeGoogleRefreshToken: async () => {},
        revokeUserSessions: async () => {},
        deleteUser: async () => {}
      },
      stripe: {
        ...gateway,
        async cancelSubscription() {
          const err = Object.assign(new Error('No such subscription'), {
            statusCode: 404,
            code: 'resource_missing'
          });
          throw err;
        }
      },
      email: { sendAccountDeletedConfirmation: async () => {} },
      ctx,
      body: { confirm: 'DELETE' },
      now
    });
    expect(res.deleted).toBe(true);
    expect(res.canceledStripeSubscription).toBe(false);
    expect(db.state.users).toHaveLength(0);
  });

  it('enforces cumulative 2 GB batch quota, exports zones + File Board vault assets, preserves symmetric checklist deletes, and respects orphan grace window', async () => {
    const db = new InMemoryDbPool();
    const userId = '44444444-4444-4444-8444-444444444444';
    const wsId = '55555555-5555-4555-8555-555555555555';
    const zoneId = '66666666-6666-4666-8666-666666666666';
    const cardId = '77777777-7777-4777-8777-777777777777';
    const now = new Date('2026-05-01T12:00:00Z');
    const vaultHash = 'a'.repeat(64);
    const freshOrphanHash = 'b'.repeat(64);
    const oldOrphanHash = 'c'.repeat(64);

    db.state.users.push({
      id: userId,
      email: 'sync@example.com',
      email_normalized: 'sync@example.com',
      email_verified: true,
      display_name: 'Sync Tester',
      trial_started_at: '2026-04-25T00:00:00Z',
      trial_ends_at: '2026-05-09T00:00:00Z',
      storage_bytes_used: SYNC_QUOTAS.MAX_STORAGE_BYTES - 1_200,
      created_at: '2026-04-25T00:00:00Z',
      updated_at: '2026-04-25T00:00:00Z'
    });
    db.state.entitlements.push({
      user_id: userId,
      plan: 'pro',
      source: 'trial',
      status: 'active',
      stripe_customer_id: null,
      stripe_subscription_id: null,
      apple_original_transaction_id: null,
      current_period_end: '2026-05-09T00:00:00Z',
      cloud_archive_until: '2026-08-07T00:00:00Z',
      updated_at: '2026-04-25T00:00:00Z'
    });
    const ctx: AuthenticatedContext = {
      userId,
      provider: 'auth0',
      providerSub: 'auth0|sync',
      email: 'sync@example.com',
      emailVerified: true,
      displayName: 'Sync Tester',
      authTimeSeconds: Math.floor(now.getTime() / 1000),
      deviceId: '88888888-8888-4888-8888-888888888888',
      deviceName: 'Work Mac'
    };

    // Cumulative batch quota: two 900-byte cards in one batch must fail with 402 QUOTA_EXCEEDED even though each alone fits in 1200 bytes
    await expect(
      handleSyncPush({
        db,
        ctx,
        now,
        body: {
          mutations: [
            {
              mutationId: '10000000-0000-4000-8000-000000000001',
              entityType: 'workspace',
              entityId: wsId,
              operation: 'upsert',
              baseRev: 0,
              clientTimestamp: now.toISOString(),
              changedFields: ['name'],
              payload: { name: 'Tight Quota' }
            },
            {
              mutationId: '10000000-0000-4000-8000-000000000002',
              entityType: 'card',
              entityId: '11000000-0000-4000-8000-000000000001',
              operation: 'upsert',
              baseRev: 0,
              clientTimestamp: now.toISOString(),
              changedFields: ['title', 'segments'],
              payload: { profileId: wsId, title: 'C1', segments: [{ type: 'text', text: 'x'.repeat(700) }] }
            },
            {
              mutationId: '10000000-0000-4000-8000-000000000003',
              entityType: 'card',
              entityId: '11000000-0000-4000-8000-000000000002',
              operation: 'upsert',
              baseRev: 0,
              clientTimestamp: now.toISOString(),
              changedFields: ['title', 'segments'],
              payload: { profileId: wsId, title: 'C2', segments: [{ type: 'text', text: 'y'.repeat(700) }] }
            }
          ]
        }
      })
    ).rejects.toMatchObject({ code: 'QUOTA_EXCEEDED' });

    // Free space and push workspace + zone + File Board card with vaultAssetHash
    db.state.users[0].storage_bytes_used = 0;
    const objects = new Map<string, Buffer>([
      [`users/${userId}/assets/${vaultHash}.pdf`, Buffer.from('%PDF-1.7')]
    ]);
    const storage: ObjectStorageService = {
      presignPut: async (key) => `https://s3.test/put/${key}`,
      presignGet: async (key) => `https://s3.test/get/${key}`,
      getObjectBuffer: async (key) => objects.get(key) ?? null,
      listKeysByPrefix: async () => Array.from(objects.keys()),
      deleteKeys: async (keys) => {
        let deleted = 0;
        for (const k of keys) if (objects.delete(k)) deleted++;
        return deleted;
      }
    };

    const uploadRes = await handlePresignUpload({
      db,
      storage,
      ctx,
      now,
      body: {
        assets: [{ sha256: vaultHash, byteSize: 8, mimeType: 'application/pdf', fileExt: 'pdf' }]
      }
    });
    expect(uploadRes.uploadUrls).toHaveLength(1);

    const downloadRes = await handlePresignDownload({
      db,
      storage,
      ctx,
      now,
      body: { hashes: [vaultHash] }
    });
    expect(downloadRes.downloadUrls[0]).toMatchObject({
      sha256: vaultHash,
      mimeType: 'application/pdf',
      fileExt: 'pdf'
    });

    await handleSyncPush({
      db,
      ctx,
      now,
      body: {
        mutations: [
          {
            mutationId: '20000000-0000-4000-8000-000000000001',
            entityType: 'workspace',
            entityId: wsId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['name'],
            payload: { name: 'Desk' }
          },
          {
            mutationId: '20000000-0000-4000-8000-000000000002',
            entityType: 'zone',
            entityId: zoneId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['title'],
            payload: { profileId: wsId, title: 'Docs Zone' }
          },
          {
            mutationId: '20000000-0000-4000-8000-000000000003',
            entityType: 'card',
            entityId: cardId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['title', 'typePayload'],
            payload: {
              profileId: wsId,
              cardType: 'file_board',
              title: 'Spec Shelf',
              typePayload: {
                items: [{ id: 'f1', displayName: 'spec.pdf', vaultAssetHash: vaultHash }]
              }
            }
          }
        ]
      }
    });

    const exported = await handleAccountExport({ db, storage, ctx, now });
    expect((exported.zones as Array<Record<string, unknown>>)).toHaveLength(1);
    expect((exported.zones as Array<Record<string, unknown>>)[0].title).toBe('Docs Zone');
    const exportedVault = exported.embeddedVaultAssets as Record<
      string,
      { base64: string; mimeType: string; fileExt: string }
    >;
    expect(exportedVault[vaultHash]).toMatchObject({
      base64: Buffer.from('%PDF-1.7').toString('base64'),
      mimeType: 'application/pdf',
      fileExt: 'pdf'
    });

    // Nightly cleanup preserves vaultHash AND freshOrphanHash (< 1 hr old), while pruning oldOrphanHash (> 1 hr old)
    db.state.assets.push(
      {
        owner_user_id: userId,
        sha256: freshOrphanHash,
        byte_size: 100,
        mime_type: 'image/png',
        file_ext: 'png',
        s3_key: `users/${userId}/assets/${freshOrphanHash}.png`,
        uploaded_at: new Date(now.getTime() - 10 * 60 * 1000).toISOString()
      },
      {
        owner_user_id: userId,
        sha256: oldOrphanHash,
        byte_size: 100,
        mime_type: 'image/png',
        file_ext: 'png',
        s3_key: `users/${userId}/assets/${oldOrphanHash}.png`,
        uploaded_at: new Date(now.getTime() - 2 * 60 * 60 * 1000).toISOString()
      }
    );
    objects.set(`users/${userId}/assets/${freshOrphanHash}.png`, Buffer.from('PNG'));
    objects.set(`users/${userId}/assets/${oldOrphanHash}.png`, Buffer.from('PNG'));

    const cleanup = await runNightlyCleanup({ db, storage, now });
    expect(cleanup.purgedOrphanAssets).toBe(1);
    expect(objects.has(`users/${userId}/assets/${vaultHash}.pdf`)).toBe(true);
    expect(objects.has(`users/${userId}/assets/${freshOrphanHash}.png`)).toBe(true);
    expect(objects.has(`users/${userId}/assets/${oldOrphanHash}.png`)).toBe(false);

    // Checklist merge symmetry: an item deleted on server at t=200 must NOT be resurrected by a stale incoming payload at t=100
    const mergedChecklist = mergeChecklistTypePayloads(
      { items: [{ id: 'A', text: 'Keep', isChecked: true, updatedAtMs: 200 }] },
      {
        items: [
          { id: 'A', text: 'Keep', isChecked: false, updatedAtMs: 100 },
          { id: 'B', text: 'Deleted on server', isChecked: false, updatedAtMs: 90 }
        ]
      },
      200,
      100
    );
    expect((mergedChecklist.items as Array<{ id: string }>).map((i) => i.id)).toEqual(['A']);
  });

  it('hardens Pass-2 sync, billing, export spill, vault assetSha256, and trash/revision contracts', async () => {
    const db = new InMemoryDbPool();
    const userId = '55555555-5555-4555-8555-555555555551';
    const ws1 = '55555555-5555-4555-8555-555555555510';
    const ws2 = '55555555-5555-4555-8555-555555555520';
    const cardMove = '55555555-5555-4555-8555-555555555530';
    const cardOldTrash = '55555555-5555-4555-8555-555555555531';
    const now = new Date('2026-06-01T12:00:00.500Z');

    const user: UserRow = {
      id: userId,
      email: 'hardened@example.com',
      email_normalized: 'hardened@example.com',
      email_verified: true,
      display_name: 'Hardened',
      trial_started_at: null,
      trial_ends_at: null,
      storage_bytes_used: 0,
      created_at: now.toISOString(),
      updated_at: now.toISOString()
    };
    db.state.users.push(user);

    const ctx: AuthenticatedContext = {
      userId,
      provider: 'auth0',
      providerSub: 'auth0|hardened',
      email: user.email,
      emailVerified: true,
      displayName: user.display_name,
      authTimeSeconds: Math.floor(now.getTime() / 1000),
      deviceId: '55555555-5555-4555-8555-555555555599',
      deviceName: 'Mac Studio'
    };

    // H4: Separate Apple Pro lifetime tx ID vs Cloud Sync subscription tx ID + 14-day trial not forfeited after Pro purchase
    const appleVerifier: AppleBillingVerifier = {
      verifyTransaction: async (jws) => JSON.parse(jws),
      verifyNotification: async (jws) => JSON.parse(jws)
    };
    await handleAppleVerifyTransaction({
      db,
      verifier: appleVerifier,
      expectedBundleId: 'com.summon.app',
      ctx,
      now,
      body: {
        signedTransactionInfo: JSON.stringify({
          bundleId: 'com.summon.app',
          productId: 'com.summon.pro.lifetime',
          originalTransactionId: 'apple_pro_tx_1',
          appAccountToken: userId
        })
      }
    });
    // First verified /v1/me still grants the 14-day Cloud Sync trial even after $29 Pro was unlocked first!
    const { entitlement: postTrialEnt } = await ensureInitialTrialIfEligible(db, user, now);
    expect(postTrialEnt.source).toBe('trial');
    expect(postTrialEnt.status).toBe('active');
    expect(postTrialEnt.pro_unlocked_permanently).toBe(true);
    expect(postTrialEnt.apple_pro_original_transaction_id).toBe('apple_pro_tx_1');

    // Buying Apple Cloud Sync stores its subscription tx ID separately without clobbering apple_pro_original_transaction_id
    await handleAppleVerifyTransaction({
      db,
      verifier: appleVerifier,
      expectedBundleId: 'com.summon.app',
      ctx,
      now,
      body: {
        signedTransactionInfo: JSON.stringify({
          bundleId: 'com.summon.app',
          productId: 'com.summon.cloudsync.monthly',
          originalTransactionId: 'apple_sync_tx_2',
          appAccountToken: userId,
          expiresDate: now.getTime() + 30 * 24 * 60 * 60 * 1000
        })
      }
    });
    expect(db.state.entitlements[0].apple_original_transaction_id).toBe('apple_sync_tx_2');
    expect(db.state.entitlements[0].apple_pro_original_transaction_id).toBe('apple_pro_tx_1');

    // Refunding one-time Pro via webhook finds user via apple_pro_original_transaction_id without appAccountToken
    await handleAppleWebhook({
      db,
      verifier: appleVerifier,
      expectedBundleId: 'com.summon.app',
      now,
      body: {
        signedPayload: JSON.stringify({
          notificationType: 'REFUND',
          data: {
            signedTransactionInfo: JSON.stringify({
              bundleId: 'com.summon.app',
              productId: 'com.summon.pro.lifetime',
              originalTransactionId: 'apple_pro_tx_1',
              revocationDate: now.getTime()
            })
          }
        })
      }
    });
    expect(db.state.entitlements[0].pro_unlocked_permanently).toBe(false);
    expect(db.state.entitlements[0].apple_original_transaction_id).toBe('apple_sync_tx_2');

    // H3: Same-second Stripe annual customer.subscription.created must NOT be dropped after checkout.session.completed,
    // and failed initial subscription_create invoice must NOT grant grace_period!
    const stripeEvents = new Map<string, Stripe.Event>();
    const { gateway } = makeFakeStripe(stripeEvents);
    const uStripe = '55555555-5555-4555-8555-555555555552';
    db.state.users.push({ ...user, id: uStripe, email: 'stripe@example.com', email_normalized: 'stripe@example.com' });
    const eventCreatedSec = Math.floor(now.getTime() / 1000);
    const annualEndSec = eventCreatedSec + 365 * 24 * 60 * 60;
    stripeEvents.set('ev_fail_initial', {
      type: 'invoice.payment_failed',
      created: eventCreatedSec,
      data: { object: { customer: 'cus_s', subscription: 'sub_s', billing_reason: 'subscription_create' } }
    } as unknown as Stripe.Event);
    const failInitialRes = await handleStripeWebhook({
      db,
      stripe: gateway,
      rawBody: 'ev_fail_initial',
      signatureHeader: 'sig_ok',
      now
    });
    expect(failInitialRes.updatedUserId).toBeNull();

    stripeEvents.set('ev_cs_annual', {
      type: 'checkout.session.completed',
      created: eventCreatedSec,
      data: {
        object: {
          mode: 'subscription',
          customer: 'cus_s',
          subscription: 'sub_annual',
          metadata: { summon_user_id: uStripe, summon_sku: 'cloud_sync_annual' }
        }
      }
    } as unknown as Stripe.Event);
    stripeEvents.set('ev_sub_annual', {
      type: 'customer.subscription.created',
      created: eventCreatedSec,
      data: {
        object: {
          id: 'sub_annual',
          customer: 'cus_s',
          status: 'active',
          current_period_end: annualEndSec,
          metadata: { summon_user_id: uStripe }
        }
      }
    } as unknown as Stripe.Event);
    await handleStripeWebhook({ db, stripe: gateway, rawBody: 'ev_cs_annual', signatureHeader: 'sig_ok', now });
    await handleStripeWebhook({ db, stripe: gateway, rawBody: 'ev_sub_annual', signatureHeader: 'sig_ok', now });
    const stripeEnt = db.state.entitlements.find((e) => e.user_id === uStripe)!;
    expect(new Date(stripeEnt.current_period_end!).getTime()).toBe(annualEndSec * 1000);

    // Repeated renewal invoice.payment_failed keeps the original 7-day grace deadline instead of extending forever
    stripeEvents.set('ev_fail_renew', {
      type: 'invoice.payment_failed',
      created: eventCreatedSec + 100,
      data: { object: { customer: 'cus_s', subscription: 'sub_annual', billing_reason: 'subscription_cycle' } }
    } as unknown as Stripe.Event);
    await handleStripeWebhook({ db, stripe: gateway, rawBody: 'ev_fail_renew', signatureHeader: 'sig_ok', now });
    const firstGraceEnd = db.state.entitlements.find((e) => e.user_id === uStripe)!.current_period_end;
    await handleStripeWebhook({
      db,
      stripe: gateway,
      rawBody: 'ev_fail_renew',
      signatureHeader: 'sig_ok',
      now: new Date(now.getTime() + 3 * 24 * 60 * 60 * 1000)
    });
    expect(db.state.entitlements.find((e) => e.user_id === uStripe)!.current_period_end).toBe(firstGraceEnd);

    // C5 & H1: Custom theme changedFields:['payload'] merges cleanly, and coalescing compares deviceId case-insensitively
    const themeMerge = resolveCustomThemeMerge({
      serverName: 'Nord',
      serverPayload: { accent: '#111111', blur: 10 },
      serverRev: 1,
      serverDeletedAtMs: null,
      serverFieldTimestamps: { name: 100, accent: 100, blur: 100 },
      serverFieldRevs: { name: 1, accent: 1, blur: 1 },
      incomingBaseRev: 1,
      incomingTimestampMs: 200,
      incomingChangedFields: ['payload'],
      incomingName: 'Nord Updated',
      incomingPayload: { accent: '#222222', blur: 10 },
      actorDeviceName: 'Mac'
    });
    expect(themeMerge.winningName).toBe('Nord Updated');
    expect(themeMerge.winningPayload.accent).toBe('#222222');

    expect(
      evaluateRevisionCoalescing({
        lastKind: 'auto',
        lastDeviceId: '55555555-5555-4555-8555-555555555599',
        lastCreatedAtMs: 1_000_000,
        lastContentHash: 'a'.repeat(64),
        newDeviceId: '55555555-5555-4555-8555-555555555599'.toLowerCase(),
        newTimestampMs: 1_030_000,
        newContentHash: 'b'.repeat(64),
        requestedKind: 'auto'
      })
    ).toBe('update_in_place');

    // H2: presign-upload re-issues putUrl without double-billing if S3 object is missing (failed prior PUT)
    const retryHash = 'd'.repeat(64);
    const s3Objects = new Map<string, Buffer>();
    const storage: ObjectStorageService = {
      presignPut: async (key) => `https://s3.test/put/${key}`,
      presignGet: async (key) => `https://s3.test/get/${key}`,
      getObjectBuffer: async (key) => s3Objects.get(key) ?? null,
      putObjectBuffer: async (key, body) => {
        s3Objects.set(key, body);
      },
      objectExists: async (key) => s3Objects.has(key),
      listKeysByPrefix: async (prefix) => Array.from(s3Objects.keys()).filter((k) => k.startsWith(prefix)),
      deleteKeys: async (keys) => {
        let n = 0;
        for (const k of keys) if (s3Objects.delete(k)) n++;
        return n;
      }
    };
    const firstUp = await handlePresignUpload({
      db,
      storage,
      ctx,
      now,
      body: { assets: [{ sha256: retryHash, byteSize: 512, mimeType: 'application/pdf', fileExt: 'pdf' }] }
    });
    expect(firstUp.uploadUrls).toHaveLength(1);
    const bytesAfterFirst = db.state.users.find((u) => u.id === userId)!.storage_bytes_used;
    // Simulate client never completing S3 PUT -> retry must return putUrl again without double-charging quota!
    const retryUp = await handlePresignUpload({
      db,
      storage,
      ctx,
      now,
      body: { assets: [{ sha256: retryHash, byteSize: 512, mimeType: 'application/pdf', fileExt: 'pdf' }] }
    });
    expect(retryUp.uploadUrls).toHaveLength(1);
    expect(db.state.users.find((u) => u.id === userId)!.storage_bytes_used).toBe(bytesAfterFirst);
    // Once S3 object actually exists, next presign deduplicates cleanly
    s3Objects.set(`users/${userId}/assets/${retryHash}.pdf`, Buffer.from('PDF'));
    const dedupUp = await handlePresignUpload({
      db,
      storage,
      ctx,
      now,
      body: { assets: [{ sha256: retryHash, byteSize: 512, mimeType: 'application/pdf', fileExt: 'pdf' }] }
    });
    expect(dedupUp.alreadyExists).toContain(retryHash);
    expect(dedupUp.uploadUrls).toHaveLength(0);

    // H8, H6, C2, H9, L1: invalid UUID 400, card move workspace_id, shortcutsByOS shallow merge,
    // canonical assetSha256 protection, unpinned revision pull snapshot, and workspace restore timestamp filter
    await expect(
      handleSyncPush({
        db,
        ctx,
        now,
        body: {
          mutations: [
            {
              mutationId: 'not-a-uuid',
              entityType: 'workspace',
              entityId: ws1,
              operation: 'upsert',
              baseRev: 0,
              clientTimestamp: now.toISOString(),
              changedFields: ['name'],
              payload: { name: 'Bad' }
            }
          ]
        }
      })
    ).rejects.toMatchObject({ statusCode: 400, code: 'INVALID_UUID' });

    await handleSyncPush({
      db,
      ctx,
      now,
      body: {
        mutations: [
          {
            mutationId: '60000000-0000-4000-8000-000000000001',
            entityType: 'workspace',
            entityId: ws1,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['name'],
            payload: { name: 'W1' }
          },
          {
            mutationId: '60000000-0000-4000-8000-000000000002',
            entityType: 'workspace',
            entityId: ws2,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['name'],
            payload: { name: 'W2' }
          },
          {
            mutationId: '60000000-0000-4000-8000-000000000003',
            entityType: 'card',
            entityId: cardMove,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['title', 'typePayload'],
            payload: {
              profileId: ws1,
              cardType: 'file_board',
              title: 'Vault Shelf',
              typePayload: { items: [{ id: 'i1', name: 'doc.pdf', assetSha256: retryHash }] }
            }
          },
          {
            mutationId: '60000000-0000-4000-8000-000000000004',
            entityType: 'card',
            entityId: cardOldTrash,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['title'],
            payload: { profileId: ws1, title: 'Deleted Early' }
          },
          {
            mutationId: '60000000-0000-4000-8000-000000000005',
            entityType: 'preferences',
            entityId: userId,
            operation: 'upsert',
            baseRev: 0,
            clientTimestamp: now.toISOString(),
            changedFields: ['shortcutsByOS'],
            payload: { shortcutsByOS: { macos: { toggle: 'Option+Space' } } }
          }
        ]
      }
    });

    // Move cardMove from ws1 -> ws2 AND push Windows shortcuts without wiping macOS shortcuts
    await handleSyncPush({
      db,
      ctx,
      now: new Date(now.getTime() + 1_000),
      body: {
        mutations: [
          {
            mutationId: '60000000-0000-4000-8000-000000000006',
            entityType: 'card',
            entityId: cardMove,
            operation: 'upsert',
            baseRev: 1,
            clientTimestamp: new Date(now.getTime() + 1_000).toISOString(),
            changedFields: ['title'],
            payload: { profileId: ws2, title: 'Moved Shelf' }
          },
          {
            mutationId: '60000000-0000-4000-8000-000000000007',
            entityType: 'preferences',
            entityId: userId,
            operation: 'upsert',
            baseRev: 1,
            clientTimestamp: new Date(now.getTime() + 1_000).toISOString(),
            changedFields: ['shortcutsByOS'],
            payload: { shortcutsByOS: { windows: { toggle: 'Alt+Space' } } }
          }
        ]
      }
    });
    expect(db.state.cards.find((c) => c.id === cardMove)?.workspace_id).toBe(ws2);
    expect(db.state.userPreferences[0].shortcuts_by_os).toEqual({
      macos: { toggle: 'Option+Space' },
      windows: { toggle: 'Alt+Space' }
    });

    // C2: assetSha256 (canonical key) is protected from orphan cleanup!
    db.state.assets[0].uploaded_at = new Date(now.getTime() - 3 * 60 * 60 * 1000).toISOString();
    const cleanAfterCanon = await runNightlyCleanup({ db, storage, now });
    expect(cleanAfterCanon.purgedOrphanAssets).toBe(0);
    expect(s3Objects.has(`users/${userId}/assets/${retryHash}.pdf`)).toBe(true);

    // L1: Delete cardOldTrash at T+2s, delete ws1 at T+30s -> restoring ws1 must NOT resurrect cardOldTrash!
    await handleSyncPush({
      db,
      ctx,
      now: new Date(now.getTime() + 2_000),
      body: {
        mutations: [
          {
            mutationId: '60000000-0000-4000-8000-000000000008',
            entityType: 'card',
            entityId: cardOldTrash,
            operation: 'delete',
            baseRev: 1,
            clientTimestamp: new Date(now.getTime() + 2_000).toISOString(),
            changedFields: [],
            payload: {}
          }
        ]
      }
    });
    await handleSyncPush({
      db,
      ctx,
      now: new Date(now.getTime() + 30_000),
      body: {
        mutations: [
          {
            mutationId: '60000000-0000-4000-8000-000000000009',
            entityType: 'workspace',
            entityId: ws1,
            operation: 'delete',
            baseRev: 1,
            clientTimestamp: new Date(now.getTime() + 30_000).toISOString(),
            changedFields: [],
            payload: {}
          }
        ]
      }
    });
    const wsRestored = await handleRestoreTrashItem({
      db,
      ctx,
      itemId: ws1,
      now: new Date(now.getTime() + 60_000)
    });
    expect(wsRestored.restoredCardCount).toBe(0);
    expect(db.state.cards.find((c) => c.id === cardOldTrash)?.deleted_at).not.toBeNull();

    // H9: Unpinned revision still includes snapshot on pull so other devices clear isPinned locally
    const revId = db.state.cardRevisions[0].id;
    const cursorBeforeUnpin = db.state.nextSeq - 1;
    await handlePatchRevision({
      db,
      ctx,
      revisionId: revId,
      body: { isPinned: false, label: 'Unpinned' },
      now: new Date(now.getTime() + 70_000)
    });
    const pulledAfterUnpin = await handleSyncPull({
      db,
      ctx,
      cursor: cursorBeforeUnpin,
      limit: 50,
      now: new Date(now.getTime() + 71_000)
    });
    const revChange = pulledAfterUnpin.changes.revisions.find((r) => r.id === revId);
    expect(revChange?.snapshot).toBeDefined();

    // C4: Export > 4 MB spills cleanly to S3 exports/ prefix and returns downloadUrl
    const bigBlob = 'Z'.repeat(4_500_000);
    db.state.cards.find((c) => c.id === cardMove)!.segments = [{ type: 'text', text: bigBlob }];
    const spilledExport = await handleAccountExport({ db, storage, ctx, now });
    expect(typeof spilledExport.downloadUrl).toBe('string');
    expect(String(spilledExport.downloadUrl)).toContain(`exports/${userId}/`);
    expect(Number(spilledExport.byteSize)).toBeGreaterThan(4 * 1024 * 1024);

    // H5: Expired 14-day active trial past cloud_archive_until is purged by nightlyCleanup along with user_preferences
    const uExpiredTrial = '55555555-5555-4555-8555-555555555553';
    db.state.users.push({
      ...user,
      id: uExpiredTrial,
      email: 'expiredtrial@example.com',
      email_normalized: 'expiredtrial@example.com'
    });
    db.state.entitlements.push({
      user_id: uExpiredTrial,
      plan: 'pro',
      source: 'trial',
      status: 'active',
      stripe_customer_id: null,
      stripe_subscription_id: null,
      apple_original_transaction_id: null,
      current_period_end: new Date(now.getTime() - 100 * 24 * 60 * 60 * 1000).toISOString(),
      cloud_archive_until: new Date(now.getTime() - 5 * 24 * 60 * 60 * 1000).toISOString(),
      updated_at: now.toISOString()
    });
    db.state.userPreferences.push({
      user_id: uExpiredTrial,
      ergonomics: { snapToGrid: true },
      active_appearance: {},
      shortcuts_by_os: {},
      server_rev: 1,
      field_timestamps: {},
      updated_at: now.toISOString()
    });
    const trialPurge = await runNightlyCleanup({ db, storage, now });
    expect(trialPurge.purgedExpiredArchives).toBe(1);
    expect(db.state.userPreferences.some((p) => p.user_id === uExpiredTrial)).toBe(false);
  });
});

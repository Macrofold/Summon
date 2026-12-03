import { describe, expect, it } from 'vitest';
import type Stripe from 'stripe';
import { handleAccountExport } from '../src/account/accountHandler';
import { handleDeleteAccount } from '../src/account/deleteAccountHandler';
import { computeResolvedEntitlement } from '../src/billing/entitlements';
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
import { mergeChecklistTypePayloads } from '../src/sync/conflictResolver';
import { handleSyncPush } from '../src/sync/pushHandler';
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
    const exportedVault = exported.embeddedVaultAssets as Record<string, { mimeType: string; fileExt: string }>;
    expect(exportedVault[vaultHash]).toMatchObject({ mimeType: 'application/pdf', fileExt: 'pdf' });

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
});

import { describe, expect, it } from 'vitest';
import type Stripe from 'stripe';
import { computeResolvedEntitlement } from '../src/billing/entitlements';
import {
  handleCreateStripeCheckout,
  handleStripeWebhook,
  type BillingSku,
  type StripeGateway
} from '../src/billing/stripeBilling';
import { loadConfigFromEnv } from '../src/config';
import { InMemoryDbPool } from './inMemoryDb';
import type { UserRow } from '../src/types';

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
    const ctx = {
      userId,
      email: user.email,
      emailVerified: true,
      authSub: 'auth0|builder',
      authTime: Math.floor(Date.now() / 1000)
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
  });
});

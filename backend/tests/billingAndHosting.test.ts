import * as crypto from 'node:crypto';
import type Stripe from 'stripe';
import { describe, expect, it } from 'vitest';
import {
  ResendEmailNotificationService,
  type EmailNotificationService
} from '../src/account/deleteAccountHandler';
import { evaluatePreHijackingPolicy } from '../src/auth/auth0Actions';
import {
  decryptTokenWithAesGcm,
  encryptTokenWithAesGcm,
  type Auth0ManagementService
} from '../src/auth/auth0Management';
import type { VerifiedJwtClaims } from '../src/auth/jwtVerifier';
import type { AppleBillingVerifier } from '../src/billing/appleStoreKit';
import type { StripeGateway } from '../src/billing/stripeBilling';
import { loadConfigFromEnv } from '../src/config';
import { createApiRouter, type HttpResponse } from '../src/http/router';
import { R2ObjectStorageService, type ObjectStorageService } from '../src/sync/assetsHandler';
import worker from '../src/worker';
import { InMemoryDbPool } from './inMemoryDb';

interface BillingTestHarness {
  db: InMemoryDbPool;
  stripeEvents: Map<string, Stripe.Event>;
  stripeReceiptUrls: Map<string, string>;
  stripeChargeCustomers: Map<string, string>;
  canceledStripeSubs: string[];
  auth0VerifiedSubs: Set<string>;
  auth0VerifyCheckCount(): number;
  setNow(date: Date): void;
  setClaims(token: string, claims: VerifiedJwtClaims): void;
  request(params: {
    method: string;
    path: string;
    token?: string;
    headers?: Record<string, string>;
    body?: unknown;
    rawBody?: string;
  }): Promise<{ status: number; json: Record<string, unknown>; raw: HttpResponse }>;
}

function createBillingHarness(): BillingTestHarness {
  const db = new InMemoryDbPool();
  const tokenMap = new Map<string, VerifiedJwtClaims>();
  const stripeEvents = new Map<string, Stripe.Event>();
  const stripeReceiptUrls = new Map<string, string>();
  const stripeChargeCustomers = new Map<string, string>();
  const canceledStripeSubs: string[] = [];
  const auth0VerifiedSubs = new Set<string>();
  let verifyCheckCalls = 0;
  let currentNow = new Date('2026-12-01T12:00:00Z');

  const storage: ObjectStorageService = {
    presignPut: async (key) => `https://r2.test/put/${encodeURIComponent(key)}`,
    presignGet: async (key) => `https://r2.test/get/${encodeURIComponent(key)}`,
    getObjectBuffer: async () => null,
    listKeysByPrefix: async () => [],
    deleteKeys: async () => 0
  };

  const auth0: Auth0ManagementService = {
    linkIdentity: async () => {},
    unlinkIdentity: async () => {},
    getUserIdpRefreshTokens: async () => ({}),
    revokeUserSessions: async () => {},
    revokeAppleRefreshToken: async () => {},
    revokeGoogleRefreshToken: async () => {},
    sendVerificationEmail: async () => {},
    isEmailVerified: async (sub) => {
      verifyCheckCalls += 1;
      return auth0VerifiedSubs.has(sub);
    },
    deleteUser: async () => {},
    encryptToken: async (p) => p,
    decryptToken: async (c) => c
  };

  const appleBilling: AppleBillingVerifier = {
    verifyTransaction: async () => {
      throw new Error('Unused');
    },
    verifyNotification: async () => {
      throw new Error('Unused');
    }
  };

  const stripe: StripeGateway = {
    createCheckoutSession: async (p) => ({
      url: `https://checkout.stripe.test/${p.sku}?customer=${p.customerId ?? 'new'}`,
      sessionId: `cs_test_${p.sku}`
    }),
    createPortalSession: async (p) => ({
      url: `https://billing.stripe.test/portal/${p.customerId}?return=${encodeURIComponent(p.returnUrl)}`
    }),
    getPaymentIntentReceiptUrl: async (piId) => stripeReceiptUrls.get(piId) ?? null,
    getChargeCustomerId: async (chargeId) => stripeChargeCustomers.get(chargeId) ?? null,
    cancelSubscription: async (subId) => {
      canceledStripeSubs.push(subId);
    },
    verifyWebhookEvent: async (rawBody, sig) => {
      if (sig !== 't=1,v1=valid') throw new Error('Bad sig');
      const evt = stripeEvents.get(rawBody);
      if (!evt) throw new Error('Unknown event');
      return evt;
    }
  };

  const email: EmailNotificationService = {
    sendAccountDeletedConfirmation: async () => {}
  };

  const config = loadConfigFromEnv({
    SUMMON_STAGE: 'test',
    WEB_PORTAL_ORIGIN: 'https://account.getsummon.app',
    CORS_ALLOWED_ORIGINS: 'https://account.getsummon.app,https://getsummon.app'
  });

  const router = createApiRouter({
    config,
    db,
    verifyJwt: async (token) => {
      const c = tokenMap.get(token);
      if (!c) throw new Error('Invalid token');
      return c;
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
    stripeEvents,
    stripeReceiptUrls,
    stripeChargeCustomers,
    canceledStripeSubs,
    auth0VerifiedSubs,
    auth0VerifyCheckCount: () => verifyCheckCalls,
    setNow: (d) => {
      currentNow = d;
    },
    setClaims: (t, c) => {
      tokenMap.set(t, c);
    },
    request: async (params) => {
      const headers: Record<string, string | undefined> = { ...(params.headers ?? {}) };
      if (params.token) headers.authorization = `Bearer ${params.token}`;
      const raw = await router({
        method: params.method,
        path: params.path,
        headers,
        query: {},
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

async function sendStripeEvent(
  h: BillingTestHarness,
  event: Record<string, unknown>
): Promise<{ status: number; json: Record<string, unknown> }> {
  const rawBody = JSON.stringify(event);
  h.stripeEvents.set(rawBody, event as unknown as Stripe.Event);
  const res = await h.request({
    method: 'POST',
    path: '/v1/billing/webhooks/stripe',
    headers: { 'stripe-signature': 't=1,v1=valid' },
    rawBody
  });
  return { status: res.status, json: res.json };
}

describe('EXP-BILLING-WEBHOOK-IDEMPOTENCY & Stripe Multi-SKU Lifecycle', () => {
  it('handles all 10 Stripe events idempotently, preserves $29 Pro across Cloud Sync lapse, protects stale subs, and handles refunds/disputes', async () => {
    const h = createBillingHarness();
    const base = new Date('2026-12-01T12:00:00Z');
    h.setNow(base);
    h.setClaims('tok-buyer', {
      sub: 'auth0|buyer1',
      email: 'buyer@example.com',
      emailVerified: true,
      displayName: 'Buyer',
      authTimeSeconds: Math.floor(base.getTime() / 1000)
    });

    const me0 = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-buyer' });
    const userId = String((me0.json.user as Record<string, unknown>).id);

    // 1. Delayed async payment (`payment_status: 'unpaid'`) binds customer only without unlocking Pro.
    const unpaidEvt = await sendStripeEvent(h, {
      id: 'evt_unpaid_1',
      type: 'checkout.session.completed',
      data: {
        object: {
          mode: 'payment',
          payment_status: 'unpaid',
          customer: 'cus_buyer1',
          payment_intent: 'pi_pro_async',
          metadata: { summon_user_id: userId, summon_sku: 'pro_lifetime' }
        }
      }
    });
    expect(unpaidEvt.status).toBe(200);
    const meUnpaid = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-buyer' });
    expect((meUnpaid.json.entitlement as Record<string, unknown>).proUnlockedPermanently).toBe(false);
    expect(h.db.state.entitlements[0].stripe_customer_id).toBe('cus_buyer1');

    // 2. Async payment succeeds -> permanently unlocks $29 Summon Pro.
    const asyncOk = await sendStripeEvent(h, {
      id: 'evt_async_ok',
      type: 'checkout.session.async_payment_succeeded',
      data: {
        object: {
          mode: 'payment',
          payment_status: 'paid',
          customer: 'cus_buyer1',
          payment_intent: 'pi_pro_async',
          metadata: { summon_user_id: userId, summon_sku: 'pro_lifetime' }
        }
      }
    });
    expect(asyncOk.status).toBe(200);

    // Replay same event ID -> deduplicated cleanly with zero mutations.
    const asyncDup = await sendStripeEvent(h, {
      id: 'evt_async_ok',
      type: 'checkout.session.async_payment_succeeded',
      data: { object: {} }
    });
    expect(asyncDup.status).toBe(200);
    expect(asyncDup.json.duplicate).toBe(true);

    // Unrelated async payment failure never revokes existing Pro.
    await sendStripeEvent(h, {
      id: 'evt_async_fail',
      type: 'checkout.session.async_payment_failed',
      data: { object: { customer: 'cus_buyer1' } }
    });

    const mePro = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-buyer' });
    const entPro = mePro.json.entitlement as Record<string, unknown>;
    expect(entPro.tier).toBe('pro');
    expect(entPro.hasLocalPro).toBe(true);
    expect(entPro.hasCloudSync).toBe(false);
    expect(entPro.proUnlockedPermanently).toBe(true);

    // Duplicate $29 checkout is blocked with 409 PRO_ALREADY_UNLOCKED.
    const dupPro = await h.request({
      method: 'POST',
      path: '/v1/billing/stripe/checkout',
      token: 'tok-buyer',
      body: { sku: 'pro_lifetime' }
    });
    expect(dupPro.status).toBe(409);
    expect((dupPro.json.error as Record<string, unknown>).code).toBe('PRO_ALREADY_UNLOCKED');

    // Fresh hosted receipt URL endpoint works on demand.
    h.stripeReceiptUrls.set('pi_pro_async', 'https://pay.stripe.com/receipts/fresh-1');
    const receiptRes = await h.request({
      method: 'GET',
      path: '/v1/billing/stripe/pro-receipt',
      token: 'tok-buyer'
    });
    expect(receiptRes.status).toBe(200);
    expect(receiptRes.json.receiptUrl).toBe('https://pay.stripe.com/receipts/fresh-1');

    // 3. Initial subscription card decline (`billing_reason: 'subscription_create'`) grants ZERO grace!
    await sendStripeEvent(h, {
      id: 'evt_declined_signup',
      type: 'invoice.payment_failed',
      data: {
        object: {
          billing_reason: 'subscription_create',
          customer: 'cus_buyer1',
          subscription: 'sub_declined'
        }
      }
    });
    const meAfterDecline = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-buyer' });
    expect((meAfterDecline.json.entitlement as Record<string, unknown>).hasCloudSync).toBe(false);
    expect((meAfterDecline.json.entitlement as Record<string, unknown>).status).toBe('inactive');

    // 4. User subscribes to Cloud Sync annual (`sub_1`) -> `cloud_sync` tier, duplicate blocked with 409.
    const period1EndSec = Math.floor((base.getTime() + 365 * 86_400_000) / 1000);
    await sendStripeEvent(h, {
      id: 'evt_sub_created',
      type: 'customer.subscription.created',
      data: {
        object: {
          id: 'sub_1',
          customer: 'cus_buyer1',
          status: 'active',
          cancel_at_period_end: false,
          current_period_end: period1EndSec,
          metadata: { summon_user_id: userId, summon_sku: 'cloud_sync_annual' },
          items: { data: [{ price: { recurring: { interval: 'year' } } }] }
        }
      }
    });

    const dupSync = await h.request({
      method: 'POST',
      path: '/v1/billing/stripe/checkout',
      token: 'tok-buyer',
      body: { sku: 'cloud_sync_monthly' }
    });
    expect(dupSync.status).toBe(409);
    expect((dupSync.json.error as Record<string, unknown>).code).toBe('CLOUD_SYNC_ALREADY_ACTIVE');

    // 5. Renewal payment fails -> enters 7-day grace; Smart Retry 3 days later does NOT reset deadline!
    const renewalDay = new Date(base.getTime() + 365 * 86_400_000);
    h.setNow(renewalDay);
    await sendStripeEvent(h, {
      id: 'evt_fail_1',
      type: 'invoice.payment_failed',
      data: {
        object: {
          billing_reason: 'subscription_cycle',
          customer: 'cus_buyer1',
          subscription: 'sub_1'
        }
      }
    });
    const meGrace1 = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-buyer' });
    const entGrace1 = meGrace1.json.entitlement as Record<string, unknown>;
    expect(entGrace1.status).toBe('grace_period');
    expect(entGrace1.hasCloudSync).toBe(true);
    const firstGraceEnd = entGrace1.currentPeriodEnd;

    h.setNow(new Date(renewalDay.getTime() + 3 * 86_400_000));
    await sendStripeEvent(h, {
      id: 'evt_fail_retry_2',
      type: 'invoice.payment_failed',
      data: {
        object: {
          billing_reason: 'subscription_cycle',
          customer: 'cus_buyer1',
          subscription: 'sub_1'
        }
      }
    });
    const meGrace2 = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-buyer' });
    expect((meGrace2.json.entitlement as Record<string, unknown>).currentPeriodEnd).toBe(firstGraceEnd);

    // 6. `invoice.paid` recovers from grace back to active!
    const renewedEndSec = Math.floor((renewalDay.getTime() + 365 * 86_400_000) / 1000);
    await sendStripeEvent(h, {
      id: 'evt_inv_paid',
      type: 'invoice.paid',
      data: {
        object: {
          customer: 'cus_buyer1',
          subscription: 'sub_1',
          lines: { data: [{ period: { end: renewedEndSec } }] }
        }
      }
    });
    const meRecovered = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-buyer' });
    expect((meRecovered.json.entitlement as Record<string, unknown>).status).toBe('active');

    // 7. Canceling Cloud Sync (`sub_1` deleted) lapses sync while PRESERVING `$29` Pro permanently!
    await sendStripeEvent(h, {
      id: 'evt_sub1_deleted',
      type: 'customer.subscription.deleted',
      data: {
        object: {
          id: 'sub_1',
          customer: 'cus_buyer1',
          status: 'canceled',
          current_period_end: Math.floor(renewalDay.getTime() / 1000),
          metadata: { summon_user_id: userId }
        }
      }
    });
    const meAfterCancel = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-buyer' });
    const entAfterCancel = meAfterCancel.json.entitlement as Record<string, unknown>;
    expect(entAfterCancel.hasCloudSync).toBe(false);
    expect(entAfterCancel.hasLocalPro).toBe(true);
    expect(entAfterCancel.proUnlockedPermanently).toBe(true);
    expect(entAfterCancel.tier).toBe('pro');
    expect(entAfterCancel.isCloudExportAllowed).toBe(true);

    // 8. Resubscribe to `sub_2` -> stale delayed `sub_1` canceled webhook must NOT clobber `sub_2`!
    const sub2EndSec = Math.floor((renewalDay.getTime() + 31 * 86_400_000) / 1000);
    await sendStripeEvent(h, {
      id: 'evt_sub2_active',
      type: 'customer.subscription.updated',
      data: {
        object: {
          id: 'sub_2',
          customer: 'cus_buyer1',
          status: 'active',
          cancel_at_period_end: true,
          current_period_end: sub2EndSec,
          metadata: { summon_user_id: userId, summon_sku: 'cloud_sync_monthly' },
          items: { data: [{ price: { recurring: { interval: 'month' } } }] }
        }
      }
    });
    await sendStripeEvent(h, {
      id: 'evt_sub1_stale',
      type: 'customer.subscription.updated',
      data: {
        object: {
          id: 'sub_1',
          customer: 'cus_buyer1',
          status: 'canceled',
          metadata: { summon_user_id: userId }
        }
      }
    });
    const meSub2 = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-buyer' });
    const entSub2 = meSub2.json.entitlement as Record<string, unknown>;
    expect(entSub2.hasCloudSync).toBe(true);
    expect(entSub2.cancelAtPeriodEnd).toBe(true);
    expect(entSub2.billingInterval).toBe('monthly');

    // 9. Partial refund preserves Pro; full refund revokes Pro while leaving active Cloud Sync intact.
    await sendStripeEvent(h, {
      id: 'evt_partial_refund',
      type: 'charge.refunded',
      data: {
        object: {
          payment_intent: 'pi_pro_async',
          refunded: false,
          amount: 2900,
          amount_refunded: 500
        }
      }
    });
    expect(h.db.state.entitlements[0].pro_unlocked_permanently).toBe(true);

    await sendStripeEvent(h, {
      id: 'evt_full_refund',
      type: 'charge.refunded',
      data: {
        object: {
          payment_intent: 'pi_pro_async',
          refunded: true,
          amount: 2900,
          amount_refunded: 2900
        }
      }
    });
    expect(h.db.state.entitlements[0].pro_unlocked_permanently).toBe(false);
    expect(h.db.state.entitlements[0].status).toBe('active');

    // 10. Dispute revokes Pro (re-granted for test) AND cancels active Cloud Sync subscription.
    h.db.state.entitlements[0].pro_unlocked_permanently = true;
    await sendStripeEvent(h, {
      id: 'evt_dispute',
      type: 'charge.dispute.created',
      data: {
        object: {
          payment_intent: 'pi_pro_async',
          charge: { id: 'ch_1', customer: 'cus_buyer1' }
        }
      }
    });
    expect(h.db.state.entitlements[0].pro_unlocked_permanently).toBe(false);
    expect(h.db.state.entitlements[0].status).toBe('lapsed');
    expect(h.canceledStripeSubs).toEqual(['sub_2']);
  });

  it('protects unverified paid buyers from pre-hijacking cascade deletion while still reclaiming $0 unverified squats', async () => {
    const h = createBillingHarness();
    const nowSec = Math.floor(new Date('2026-12-01T12:00:00Z').getTime() / 1000);

    // Case A: Unverified buyer pays $29 -> Google login with same email gets 409 and preserves paid row!
    h.setClaims('tok-unv-paid', {
      sub: 'auth0|unv-paid',
      email: 'paidbuyer@example.com',
      emailVerified: false,
      displayName: 'Paid Buyer',
      authTimeSeconds: nowSec
    });
    const mePaid = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-unv-paid' });
    const paidUserId = String((mePaid.json.user as Record<string, unknown>).id);
    await sendStripeEvent(h, {
      id: 'evt_unv_paid_pro',
      type: 'checkout.session.completed',
      data: {
        object: {
          mode: 'payment',
          payment_status: 'paid',
          customer: 'cus_unv_paid',
          payment_intent: 'pi_unv_paid',
          metadata: { summon_user_id: paidUserId, summon_sku: 'pro_lifetime' }
        }
      }
    });

    h.setClaims('tok-google-same', {
      sub: 'google-oauth2|same-paid',
      email: 'paidbuyer@example.com',
      emailVerified: true,
      displayName: 'Paid Buyer',
      authTimeSeconds: nowSec
    });
    const blockedClaim = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-google-same' });
    expect(blockedClaim.status).toBe(409);
    expect((blockedClaim.json.error as Record<string, unknown>).code).toBe('ACCOUNT_LINK_REQUIRED');
    expect(h.db.state.entitlements.find((e) => e.user_id === paidUserId)?.pro_unlocked_permanently).toBe(true);

    // Pure policy helper also returns require_explicit_link when hasPaidEntitlement is true.
    expect(
      evaluatePreHijackingPolicy({
        incomingProvider: 'google-oauth2',
        incomingProviderSub: 'google-oauth2|same-paid',
        incomingEmailVerified: true,
        existingSameEmailUsers: [
          {
            userId: paidUserId,
            provider: 'auth0',
            providerSub: 'auth0|unv-paid',
            emailVerified: false,
            hasPaidEntitlement: true
          }
        ]
      }).action
    ).toBe('require_explicit_link');

    // Case B: $0 unverified squatter is still safely reclaimed by verified Google login.
    h.setClaims('tok-unv-free', {
      sub: 'auth0|squat',
      email: 'squat@example.com',
      emailVerified: false,
      displayName: 'Squat',
      authTimeSeconds: nowSec
    });
    const meSquat = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-unv-free' });
    const squatId = String((meSquat.json.user as Record<string, unknown>).id);

    h.setClaims('tok-google-real', {
      sub: 'google-oauth2|real-owner',
      email: 'squat@example.com',
      emailVerified: true,
      displayName: 'Real Owner',
      authTimeSeconds: nowSec
    });
    const reclaimed = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-google-real' });
    expect(reclaimed.status).toBe(200);
    expect(String((reclaimed.json.user as Record<string, unknown>).id)).not.toBe(squatId);
  });

  it('validates AES-256-GCM token encryption, R2 presigning/bucket IO, Resend email HTTP call, and CORS allowlist', async () => {
    // 1. Web Crypto AES-256-GCM round-trip + unique IV + tamper rejection
    const keyBase64 = crypto.randomBytes(32).toString('base64');
    const c1 = await encryptTokenWithAesGcm('apple-refresh-secret-token', keyBase64);
    const c2 = await encryptTokenWithAesGcm('apple-refresh-secret-token', keyBase64);
    expect(c1).not.toBe(c2);
    expect(c1.startsWith('v1:')).toBe(true);
    expect(await decryptTokenWithAesGcm(c1, keyBase64)).toBe('apple-refresh-secret-token');
    await expect(decryptTokenWithAesGcm(`${c1.slice(0, -2)}AA`, keyBase64)).rejects.toThrow();

    // 2. R2ObjectStorageService S3v4 query presign (omits volatile Content-Length) + R2Bucket IO
    const fakeStore = new Map<string, Uint8Array>();
    const fakeBucket = {
      get: async (key: string) => {
        const bytes = fakeStore.get(key);
        if (!bytes) return null;
        return { arrayBuffer: async () => bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) };
      },
      list: async ({ prefix }: { prefix?: string }) => ({
        objects: Array.from(fakeStore.keys())
          .filter((k) => !prefix || k.startsWith(prefix))
          .map((key) => ({ key })),
        truncated: false
      }),
      delete: async (keys: string | string[]) => {
        for (const k of Array.isArray(keys) ? keys : [keys]) fakeStore.delete(k);
      }
    } as unknown as R2Bucket;

    const r2Config = loadConfigFromEnv({
      R2_ACCOUNT_ID: 'acc123',
      R2_BUCKET_NAME: 'summon-assets',
      R2_ACCESS_KEY_ID: 'AKIAEXAMPLE',
      R2_SECRET_ACCESS_KEY: 'secretkeyexample'
    });
    const r2 = new R2ObjectStorageService(r2Config, fakeBucket);
    const putUrl = new URL(await r2.presignPut('users/U1/assets/abc.png', 'image/png', 1234, 300));
    expect(putUrl.hostname).toBe('acc123.r2.cloudflarestorage.com');
    expect(putUrl.searchParams.get('X-Amz-Signature')).toBeTruthy();
    expect((putUrl.searchParams.get('X-Amz-SignedHeaders') ?? '').toLowerCase()).not.toContain('content-length');

    const getUrl = new URL(await r2.presignGet('users/U1/assets/abc.png', 300));
    expect(getUrl.searchParams.get('X-Amz-Signature')).toBeTruthy();

    fakeStore.set('users/U1/assets/abc.png', new Uint8Array([1, 2, 3]));
    expect((await r2.getObjectBuffer('users/U1/assets/abc.png'))?.equals(Buffer.from([1, 2, 3]))).toBe(true);
    expect(await r2.listKeysByPrefix('users/U1/')).toEqual(['users/U1/assets/abc.png']);
    expect(await r2.deleteKeys(['users/U1/assets/abc.png'])).toBe(1);
    expect(await r2.getObjectBuffer('users/U1/assets/abc.png')).toBeNull();

    // 3. Resend HTTP API client
    const sentPayloads: Array<{ url: string; auth: string | null; body: Record<string, unknown> }> = [];
    const resend = new ResendEmailNotificationService(
      loadConfigFromEnv({ RESEND_API_KEY: 're_test_key', EMAIL_FROM: 'no-reply@getsummon.app' }),
      async (input, init) => {
        const headers = new Headers(init?.headers);
        sentPayloads.push({
          url: String(input),
          auth: headers.get('authorization'),
          body: JSON.parse(String(init?.body ?? '{}')) as Record<string, unknown>
        });
        return new Response(JSON.stringify({ id: 'email_123' }), { status: 200 });
      }
    );
    await resend.sendAccountDeletedConfirmation('mike@example.com', 'Mike');
    expect(sentPayloads).toHaveLength(1);
    expect(sentPayloads[0].url).toBe('https://api.resend.com/emails');
    expect(sentPayloads[0].auth).toBe('Bearer re_test_key');
    expect(sentPayloads[0].body.from).toBe('no-reply@getsummon.app');

    // 4. CORS allowlist reflects allowed origins with Vary: Origin and omits untrusted origins
    const h = createBillingHarness();
    const okCors = await h.request({
      method: 'OPTIONS',
      path: '/v1/me',
      headers: { origin: 'https://account.getsummon.app' }
    });
    expect(okCors.status).toBe(204);
    expect(okCors.raw.headers['Access-Control-Allow-Origin']).toBe('https://account.getsummon.app');
    expect(okCors.raw.headers['Vary']).toBe('Origin');

    const badCors = await h.request({
      method: 'OPTIONS',
      path: '/v1/me',
      headers: { origin: 'https://evil.example.com' }
    });
    expect(badCors.raw.headers['Access-Control-Allow-Origin']).toBeUndefined();

    // 5. Cloudflare Worker fetch() entrypoint handles 204 OPTIONS (null body) & GET /health cleanly
    const waitUntilPromises: Promise<unknown>[] = [];
    const ctx = {
      waitUntil: (p: Promise<unknown>) => {
        waitUntilPromises.push(p);
      },
      passThroughOnException: () => {}
    } as unknown as ExecutionContext;
    const workerEnv = {
      SUMMON_STAGE: 'test',
      WEB_PORTAL_ORIGIN: 'https://account.getsummon.app'
    };
    const optRes = await worker.fetch(
      new Request('https://api.getsummon.app/v1/me', {
        method: 'OPTIONS',
        headers: { origin: 'https://account.getsummon.app' }
      }),
      workerEnv,
      ctx
    );
    expect(optRes.status).toBe(204);
    expect(optRes.headers.get('access-control-allow-origin')).toBe('https://account.getsummon.app');

    const healthRes = await worker.fetch(
      new Request('https://api.getsummon.app/health', { method: 'GET' }),
      workerEnv,
      ctx
    );
    expect(healthRes.status).toBe(200);
    expect(await healthRes.json()).toEqual({ ok: true, stage: 'test' });
    await Promise.all(waitUntilPromises);
  });

  it('handles Apple IAP + $29 Pro coexistence, out-of-order checkout webhooks, proration invoice periods, and unexpanded charge disputes', async () => {
    const h = createBillingHarness();
    const base = new Date('2026-12-03T12:00:00Z');
    h.setNow(base);
    h.setClaims('tok-edge', {
      sub: 'apple|edge-user',
      email: 'edge@getsummon.app',
      emailVerified: true,
      displayName: 'Edge',
      authTimeSeconds: Math.floor(base.getTime() / 1000)
    });
    const meInit = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-edge' });
    const userId = (meInit.json.user as Record<string, string>).id;

    // 1. Active Apple IAP Cloud Sync blocks Stripe Cloud Sync (409) but ALLOWS purchasing $29 permanent offline Pro!
    const appleEnd = new Date(base.getTime() + 30 * 86_400_000).toISOString();
    await h.db.query(
      `/* query:entitlements.upsertBilling */
       INSERT INTO entitlements (
         user_id, pro_unlocked_permanently, source, status, billing_interval, cancel_at_period_end,
         stripe_customer_id, stripe_subscription_id, apple_original_transaction_id,
         current_period_end, cloud_archive_until, updated_at
       )
       VALUES ($1, FALSE, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
       ON CONFLICT (user_id) DO UPDATE SET
         source = EXCLUDED.source, status = EXCLUDED.status, billing_interval = EXCLUDED.billing_interval,
         apple_original_transaction_id = EXCLUDED.apple_original_transaction_id,
         current_period_end = EXCLUDED.current_period_end, cloud_archive_until = EXCLUDED.cloud_archive_until,
         updated_at = EXCLUDED.updated_at
       RETURNING *`,
      [userId, 'apple_iap', 'active', 'monthly', false, null, null, 'orig_apple_1', appleEnd, appleEnd, base.toISOString()]
    );
    const blockedSync = await h.request({
      method: 'POST',
      path: '/v1/billing/stripe/checkout',
      token: 'tok-edge',
      body: { sku: 'cloud_sync_annual' }
    });
    expect(blockedSync.status).toBe(409);
    expect((blockedSync.json.error as Record<string, string>).code).toBe('APPLE_SUBSCRIPTION_ACTIVE');

    const allowedPro = await h.request({
      method: 'POST',
      path: '/v1/billing/stripe/checkout',
      token: 'tok-edge',
      body: { sku: 'pro_lifetime' }
    });
    expect(allowedPro.status).toBe(200);
    expect(String(allowedPro.json.url)).toContain('pro_lifetime');

    // 2. Out-of-order `checkout.session.completed` arriving AFTER `customer.subscription.updated` must NOT overwrite exact period end or cancelAtPeriodEnd!
    h.setClaims('tok-ooo', {
      sub: 'google-oauth2|ooo-user',
      email: 'ooo@getsummon.app',
      emailVerified: true,
      displayName: 'OOO',
      authTimeSeconds: Math.floor(base.getTime() / 1000)
    });
    const meOoo = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-ooo' });
    const oooUserId = (meOoo.json.user as Record<string, string>).id;

    const exactPeriodEnd = new Date('2027-01-15T00:00:00Z');
    await sendStripeEvent(h, {
      id: 'evt_ooo_sub_first',
      type: 'customer.subscription.updated',
      data: {
        object: {
          id: 'sub_ooo',
          customer: 'cus_ooo',
          status: 'active',
          cancel_at_period_end: true,
          current_period_end: Math.floor(exactPeriodEnd.getTime() / 1000),
          metadata: { summon_user_id: oooUserId, summon_sku: 'cloud_sync_monthly' },
          items: { data: [{ price: { recurring: { interval: 'month' } } }] }
        }
      }
    });
    await sendStripeEvent(h, {
      id: 'evt_ooo_checkout_late',
      type: 'checkout.session.completed',
      data: {
        object: {
          mode: 'subscription',
          payment_status: 'paid',
          customer: 'cus_ooo',
          subscription: 'sub_ooo',
          client_reference_id: oooUserId,
          metadata: { summon_user_id: oooUserId, summon_sku: 'cloud_sync_monthly' }
        }
      }
    });
    const afterOoo = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-ooo' });
    const entOoo = afterOoo.json.entitlement as Record<string, unknown>;
    expect(entOoo.currentPeriodEnd).toBe('2027-01-15T00:00:00Z');
    expect(entOoo.cancelAtPeriodEnd).toBe(true);

    // 3. Multi-line proration `invoice.paid` (old credit line first, new annual line second) picks the maximum period.end!
    const annualProratedEnd = new Date('2027-12-03T12:00:00Z');
    await sendStripeEvent(h, {
      id: 'evt_proration_paid',
      type: 'invoice.paid',
      data: {
        object: {
          customer: 'cus_ooo',
          subscription: 'sub_ooo',
          lines: {
            data: [
              { period: { end: Math.floor(new Date('2026-12-20T00:00:00Z').getTime() / 1000) } },
              { period: { end: Math.floor(annualProratedEnd.getTime() / 1000) } }
            ]
          }
        }
      }
    });
    const afterProration = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-ooo' });
    expect((afterProration.json.entitlement as Record<string, unknown>).currentPeriodEnd).toBe(
      '2027-12-03T12:00:00Z'
    );

    // 4. `charge.dispute.created` with unexpanded string `charge: "ch_ooo_sub"` resolves customer via Stripe API and cancels sub!
    h.stripeChargeCustomers.set('ch_ooo_sub', 'cus_ooo');
    await sendStripeEvent(h, {
      id: 'evt_dispute_unexpanded',
      type: 'charge.dispute.created',
      data: {
        object: {
          id: 'dp_unexpanded',
          payment_intent: 'pi_recurring_invoice_99',
          charge: 'ch_ooo_sub'
        }
      }
    });
    expect(h.canceledStripeSubs).toContain('sub_ooo');
    const afterDispute = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-ooo' });
    expect((afterDispute.json.entitlement as Record<string, unknown>).hasCloudSync).toBe(false);
    expect((afterDispute.json.entitlement as Record<string, unknown>).status).toBe('lapsed');
  });

  it('heals stale JWT email_verified=false via Auth0 on GET /v1/me and stops querying once persisted', async () => {
    const h = createBillingHarness();
    h.setClaims('tok-stale', {
      sub: 'auth0|stale-verify-user',
      email: 'verify-test@example.com',
      emailVerified: false,
      displayName: 'Verify User',
      authTimeSeconds: Math.floor(new Date('2026-12-01T12:00:00Z').getTime() / 1000)
    });

    // Before clicking verification link: still unverified, 1 Auth0 lookup
    const before = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-stale' });
    expect(before.status).toBe(200);
    expect((before.json.user as Record<string, unknown>).emailVerified).toBe(false);
    expect(h.auth0VerifyCheckCount()).toBe(1);

    // User clicks verification link in Gmail -> Auth0 marks user verified while browser still holds stale JWT
    h.auth0VerifiedSubs.add('auth0|stale-verify-user');
    const healed = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-stale' });
    expect(healed.status).toBe(200);
    expect((healed.json.user as Record<string, unknown>).emailVerified).toBe(true);
    expect(h.auth0VerifyCheckCount()).toBe(2);

    // Subsequent GET /v1/me reads persisted TRUE from DB with zero Auth0 Management calls
    const after = await h.request({ method: 'GET', path: '/v1/me', token: 'tok-stale' });
    expect(after.status).toBe(200);
    expect((after.json.user as Record<string, unknown>).emailVerified).toBe(true);
    expect(h.auth0VerifyCheckCount()).toBe(2);
  });
});

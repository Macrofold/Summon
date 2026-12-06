import Stripe from 'stripe';
import type { BackendConfig } from '../config';
import type { DbPool } from '../db/pool';
import { Errors } from '../http/errors';
import { upsertBillingEntitlement } from './entitlements';
import type { AuthenticatedContext, EntitlementRow, EntitlementStatus, PlanTier } from '../types';

export type BillingSku = 'pro_lifetime' | 'cloud_sync_monthly' | 'cloud_sync_annual';

export interface StripeSecretConfig {
  secretKey: string;
  webhookSecret: string;
  proLifetimePriceId?: string;
  proMonthlyPriceId: string;
  proAnnualPriceId: string;
}

export interface StripeGateway {
  createCheckoutSession(params: {
    userId: string;
    email: string;
    customerId?: string | null;
    priceId: string;
    mode?: 'payment' | 'subscription';
    sku?: BillingSku;
    successUrl: string;
    cancelUrl: string;
  }): Promise<{ url: string; sessionId: string }>;
  createPortalSession(params: {
    customerId: string;
    returnUrl: string;
  }): Promise<{ url: string }>;
  cancelSubscription(subscriptionId: string): Promise<void>;
  verifyWebhookEvent(rawBody: string, signature: string): Stripe.Event;
  getPriceId(intervalOrSku: 'monthly' | 'annual' | BillingSku): string;
}

export class ProductionStripeGateway implements StripeGateway {
  private readonly stripe: Stripe;
  private readonly secretConfig: StripeSecretConfig;

  constructor(secretConfig: StripeSecretConfig) {
    this.secretConfig = secretConfig;
    this.stripe = new Stripe(secretConfig.secretKey);
  }

  getPriceId(intervalOrSku: 'monthly' | 'annual' | BillingSku): string {
    if (intervalOrSku === 'pro_lifetime') {
      const lifetimePrice = this.secretConfig.proLifetimePriceId?.trim();
      if (!lifetimePrice || lifetimePrice === 'REPLACE_ME') {
        throw Errors.internal('Stripe one-time Pro price ID (proLifetimePriceId) is not configured.');
      }
      return lifetimePrice;
    }
    const priceId =
      intervalOrSku === 'annual' || intervalOrSku === 'cloud_sync_annual'
        ? this.secretConfig.proAnnualPriceId?.trim()
        : this.secretConfig.proMonthlyPriceId?.trim();
    if (!priceId || priceId === 'REPLACE_ME') {
      throw Errors.internal(`Stripe price ID for "${intervalOrSku}" is not configured.`);
    }
    return priceId;
  }

  async createCheckoutSession(params: {
    userId: string;
    email: string;
    customerId?: string | null;
    priceId: string;
    mode?: 'payment' | 'subscription';
    sku?: BillingSku;
    successUrl: string;
    cancelUrl: string;
  }): Promise<{ url: string; sessionId: string }> {
    const checkoutMode = params.mode ?? 'subscription';
    const sku = params.sku ?? (checkoutMode === 'payment' ? 'pro_lifetime' : 'cloud_sync_monthly');
    const session = await this.stripe.checkout.sessions.create({
      mode: checkoutMode,
      customer: params.customerId ?? undefined,
      customer_email: params.customerId ? undefined : params.email,
      ...(checkoutMode === 'payment' && !params.customerId ? { customer_creation: 'always' as const } : {}),
      line_items: [{ price: params.priceId, quantity: 1 }],
      success_url: params.successUrl,
      cancel_url: params.cancelUrl,
      client_reference_id: params.userId,
      metadata: { summon_user_id: params.userId, summon_sku: sku },
      ...(checkoutMode === 'subscription'
        ? {
            subscription_data: {
              metadata: { summon_user_id: params.userId, summon_sku: sku }
            }
          }
        : {
            payment_intent_data: {
              metadata: { summon_user_id: params.userId, summon_sku: sku }
            }
          })
    });
    if (!session.url) {
      throw Errors.internal('Stripe Checkout did not return a session URL.');
    }
    return { url: session.url, sessionId: session.id };
  }

  async createPortalSession(params: {
    customerId: string;
    returnUrl: string;
  }): Promise<{ url: string }> {
    const session = await this.stripe.billingPortal.sessions.create({
      customer: params.customerId,
      return_url: params.returnUrl
    });
    return { url: session.url };
  }

  async cancelSubscription(subscriptionId: string): Promise<void> {
    await this.stripe.subscriptions.cancel(subscriptionId);
  }

  verifyWebhookEvent(rawBody: string, signature: string): Stripe.Event {
    return this.stripe.webhooks.constructEvent(
      rawBody,
      signature,
      this.secretConfig.webhookSecret
    );
  }
}

/**
 * `POST /v1/billing/stripe/checkout` — Creates a Stripe Checkout session for Web/Direct/Windows Pro upgrades.
 */
export async function handleCreateStripeCheckout(params: {
  db: DbPool;
  stripe: StripeGateway;
  config: BackendConfig;
  ctx: AuthenticatedContext;
  body: Record<string, unknown>;
}): Promise<{ url: string; sessionId: string }> {
  const rawSku = params.body.sku;
  const sku: BillingSku =
    rawSku === 'pro_lifetime'
      ? 'pro_lifetime'
      : rawSku === 'cloud_sync_annual'
        ? 'cloud_sync_annual'
        : rawSku === 'cloud_sync_monthly'
          ? 'cloud_sync_monthly'
          : params.body.interval === 'annual'
            ? 'cloud_sync_annual'
            : 'cloud_sync_monthly';
  const mode: 'payment' | 'subscription' = sku === 'pro_lifetime' ? 'payment' : 'subscription';
  const entRes = await params.db.query<EntitlementRow>(
    `/* query:entitlements.findByUserId */
     SELECT * FROM entitlements WHERE user_id = $1`,
    [params.ctx.userId]
  );
  const existing = entRes.rows[0];
  if (sku === 'pro_lifetime' && existing?.pro_unlocked_permanently) {
    throw Errors.conflict(
      'PRO_ALREADY_UNLOCKED',
      'Summon Pro is already permanently unlocked on this account.'
    );
  }
  if (mode === 'subscription' && existing?.source === 'apple_iap' && existing.status === 'active') {
    throw Errors.conflict(
      'APPLE_SUBSCRIPTION_ACTIVE',
      'Your Cloud Sync subscription is currently managed via the Mac App Store.'
    );
  }

  const priceLookupKey: 'monthly' | 'annual' | BillingSku =
    rawSku === 'pro_lifetime' || rawSku === 'cloud_sync_monthly' || rawSku === 'cloud_sync_annual'
      ? rawSku
      : params.body.interval === 'annual'
        ? 'annual'
        : 'monthly';

  const origin = params.config.webPortalOrigin.replace(/\/$/, '');
  return params.stripe.createCheckoutSession({
    userId: params.ctx.userId,
    email: params.ctx.email,
    customerId: existing?.stripe_customer_id ?? null,
    priceId: params.stripe.getPriceId(priceLookupKey),
    mode,
    sku,
    successUrl: `${origin}/billing?status=success&sku=${sku}`,
    cancelUrl: `${origin}/billing?status=canceled`
  });
}

/**
 * `POST /v1/billing/stripe/portal` — Creates a Stripe Customer Portal session for managing invoices/cards.
 */
export async function handleCreateStripePortal(params: {
  db: DbPool;
  stripe: StripeGateway;
  config: BackendConfig;
  ctx: AuthenticatedContext;
}): Promise<{ url: string }> {
  const entRes = await params.db.query<EntitlementRow>(
    `/* query:entitlements.findByUserId */
     SELECT * FROM entitlements WHERE user_id = $1`,
    [params.ctx.userId]
  );
  const customerId = entRes.rows[0]?.stripe_customer_id;
  if (!customerId) {
    throw Errors.badRequest(
      'NO_STRIPE_CUSTOMER',
      'No Stripe billing profile exists for this account.'
    );
  }

  const origin = params.config.webPortalOrigin.replace(/\/$/, '');
  return params.stripe.createPortalSession({
    customerId,
    returnUrl: `${origin}/billing`
  });
}

function mapStripeSubscriptionStatus(
  stripeStatus: string
): { plan: PlanTier; status: EntitlementStatus } {
  switch (stripeStatus) {
    case 'active':
    case 'trialing':
      return { plan: 'pro', status: 'active' };
    case 'past_due':
      return { plan: 'pro', status: 'grace_period' };
    case 'canceled':
    case 'unpaid':
    case 'incomplete_expired':
      return { plan: 'basic', status: 'lapsed' };
    default:
      return { plan: 'basic', status: 'inactive' };
  }
}

async function resolveUserIdFromStripeRefs(
  db: DbPool,
  metadataUserId: string | undefined,
  customerId: string | null,
  subscriptionId: string | null
): Promise<string | null> {
  if (metadataUserId) {
    return metadataUserId.toUpperCase();
  }
  if (subscriptionId) {
    const bySub = await db.query<EntitlementRow>(
      `/* query:entitlements.findByStripeSubscriptionId */
       SELECT * FROM entitlements WHERE stripe_subscription_id = $1`,
      [subscriptionId]
    );
    if (bySub.rows[0]) return bySub.rows[0].user_id;
  }
  if (customerId) {
    const byCust = await db.query<EntitlementRow>(
      `/* query:entitlements.findByStripeCustomerId */
       SELECT * FROM entitlements WHERE stripe_customer_id = $1`,
      [customerId]
    );
    if (byCust.rows[0]) return byCust.rows[0].user_id;
  }
  return null;
}

/**
 * `POST /v1/billing/webhooks/stripe` — Verifies Stripe webhook signatures and upserts `entitlements`.
 */
export async function handleStripeWebhook(params: {
  db: DbPool;
  stripe: StripeGateway;
  rawBody: string;
  signatureHeader?: string;
  now?: Date;
}): Promise<{ received: true; eventType: string; updatedUserId: string | null }> {
  if (!params.signatureHeader) {
    throw Errors.badRequest('MISSING_STRIPE_SIGNATURE', 'Stripe-Signature header is required.');
  }

  let event: Stripe.Event;
  try {
    event = params.stripe.verifyWebhookEvent(params.rawBody, params.signatureHeader);
  } catch {
    throw Errors.badRequest('INVALID_STRIPE_SIGNATURE', 'Stripe webhook signature verification failed.');
  }

  const now = params.now ?? new Date();
  let updatedUserId: string | null = null;

  if (
    event.type === 'checkout.session.completed' ||
    event.type === 'checkout.session.async_payment_succeeded'
  ) {
    const session = event.data.object as Stripe.Checkout.Session;
    // Wait for async_payment_succeeded before granting access when payment_status is explicitly unpaid.
    if (
      event.type === 'checkout.session.completed' &&
      session.payment_status !== undefined &&
      session.payment_status !== 'paid' &&
      session.payment_status !== 'no_payment_required'
    ) {
      return { received: true, eventType: event.type, updatedUserId: null };
    }

    const customerId = typeof session.customer === 'string' ? session.customer : session.customer?.id ?? null;
    const subscriptionId =
      typeof session.subscription === 'string' ? session.subscription : session.subscription?.id ?? null;
    const paymentIntentId =
      typeof session.payment_intent === 'string'
        ? session.payment_intent
        : session.payment_intent?.id ?? null;
    const userId = await resolveUserIdFromStripeRefs(
      params.db,
      session.metadata?.summon_user_id ?? session.client_reference_id ?? undefined,
      customerId,
      subscriptionId
    );
    if (userId) {
      const existingRes = await params.db.query<EntitlementRow>(
        `/* query:entitlements.findByUserId */
         SELECT * FROM entitlements WHERE user_id = $1`,
        [userId]
      );
      const existing = existingRes.rows[0];
      const isOneTimePro = session.mode === 'payment' || session.metadata?.summon_sku === 'pro_lifetime';
      if (isOneTimePro) {
        // $29 one-time Summon Pro unlock: preserve any existing Cloud Sync subscription status/period!
        await upsertBillingEntitlement(params.db, {
          userId,
          plan: existing?.plan ?? 'basic',
          source: existing?.source && existing.source !== 'none' ? existing.source : 'stripe',
          status: existing?.status ?? 'inactive',
          proUnlockedPermanently: true,
          stripeCustomerId: customerId,
          stripeSubscriptionId: existing?.stripe_subscription_id ?? null,
          stripeProPaymentIntentId: paymentIntentId,
          currentPeriodEnd: existing?.current_period_end ? new Date(existing.current_period_end) : null,
          now
        });
        updatedUserId = userId;
      } else {
        // Never overwrite an active Mac App Store subscription with a stray Stripe checkout webhook.
        if (
          existing?.source === 'apple_iap' &&
          (existing.status === 'active' || existing.status === 'grace_period')
        ) {
          return { received: true, eventType: event.type, updatedUserId: null };
        }
        // Preserve a further-future period end (e.g. annual subscription already set by customer.subscription.created).
        const existingPeriodEnd = existing?.current_period_end ? new Date(existing.current_period_end) : null;
        const fallbackPeriodEnd = new Date(now.getTime() + 31 * 24 * 60 * 60 * 1000);
        const currentPeriodEnd =
          existingPeriodEnd && existingPeriodEnd.getTime() > fallbackPeriodEnd.getTime()
            ? existingPeriodEnd
            : fallbackPeriodEnd;
        await upsertBillingEntitlement(params.db, {
          userId,
          plan: 'pro',
          source: 'stripe',
          status: 'active',
          stripeCustomerId: customerId,
          stripeSubscriptionId: subscriptionId,
          currentPeriodEnd,
          now
        });
        updatedUserId = userId;
      }
    }
  } else if (
    event.type === 'customer.subscription.created' ||
    event.type === 'customer.subscription.updated' ||
    event.type === 'customer.subscription.deleted'
  ) {
    const sub = event.data.object as Stripe.Subscription;
    const customerId = typeof sub.customer === 'string' ? sub.customer : sub.customer?.id ?? null;
    const userId = await resolveUserIdFromStripeRefs(
      params.db,
      sub.metadata?.summon_user_id,
      customerId,
      sub.id
    );
    if (userId) {
      const existingRes = await params.db.query<EntitlementRow>(
        `/* query:entitlements.findByUserId */
         SELECT * FROM entitlements WHERE user_id = $1`,
        [userId]
      );
      const existing = existingRes.rows[0];
      // Do not clobber an active Apple StoreKit subscription.
      if (
        existing?.source === 'apple_iap' &&
        (existing.status === 'active' || existing.status === 'grace_period')
      ) {
        return { received: true, eventType: event.type, updatedUserId: null };
      }
      // Do not let a delayed deletion for an old subscription revoke a newer active subscription.
      if (
        event.type === 'customer.subscription.deleted' &&
        existing?.stripe_subscription_id &&
        existing.stripe_subscription_id !== sub.id &&
        (existing.status === 'active' || existing.status === 'grace_period')
      ) {
        return { received: true, eventType: event.type, updatedUserId: null };
      }

      const mapped =
        event.type === 'customer.subscription.deleted'
          ? { plan: 'basic' as PlanTier, status: 'lapsed' as EntitlementStatus }
          : mapStripeSubscriptionStatus(sub.status);
      const periodEndSec = (sub as unknown as { current_period_end?: number }).current_period_end;
      const currentPeriodEnd =
        typeof periodEndSec === 'number'
          ? new Date(periodEndSec * 1000)
          : existing?.current_period_end
            ? new Date(existing.current_period_end)
            : null;
      await upsertBillingEntitlement(params.db, {
        userId,
        plan: mapped.plan,
        source: 'stripe',
        status: mapped.status,
        stripeCustomerId: customerId,
        stripeSubscriptionId: sub.id,
        currentPeriodEnd,
        now
      });
      updatedUserId = userId;
    }
  } else if (event.type === 'invoice.payment_failed') {
    const invoice = event.data.object as Stripe.Invoice;
    // Never grant a 7-day Pro grace period when an initial checkout payment fails before activation.
    if (invoice.billing_reason === 'subscription_create') {
      return { received: true, eventType: event.type, updatedUserId: null };
    }
    const customerId = typeof invoice.customer === 'string' ? invoice.customer : invoice.customer?.id ?? null;
    const subscriptionId =
      typeof invoice.subscription === 'string' ? invoice.subscription : invoice.subscription?.id ?? null;
    const userId = await resolveUserIdFromStripeRefs(
      params.db,
      undefined,
      customerId,
      subscriptionId
    );
    if (userId) {
      const existingRes = await params.db.query<EntitlementRow>(
        `/* query:entitlements.findByUserId */
         SELECT * FROM entitlements WHERE user_id = $1`,
        [userId]
      );
      const existing = existingRes.rows[0];
      if (
        existing?.source === 'apple_iap' &&
        (existing.status === 'active' || existing.status === 'grace_period')
      ) {
        return { received: true, eventType: event.type, updatedUserId: null };
      }
      if (
        existing?.stripe_subscription_id &&
        subscriptionId &&
        existing.stripe_subscription_id !== subscriptionId
      ) {
        return { received: true, eventType: event.type, updatedUserId: null };
      }
      // Keep the original 7-day grace deadline across payment retries so repeated failures cannot extend Pro forever.
      const graceEnd =
        existing?.status === 'grace_period' && existing.current_period_end
          ? new Date(existing.current_period_end)
          : new Date(now.getTime() + 7 * 24 * 60 * 60 * 1000);
      await upsertBillingEntitlement(params.db, {
        userId,
        plan: 'pro',
        source: 'stripe',
        status: 'grace_period',
        stripeCustomerId: customerId,
        stripeSubscriptionId: subscriptionId,
        currentPeriodEnd: graceEnd,
        now
      });
      updatedUserId = userId;
    }
  } else if (event.type === 'charge.refunded' || event.type === 'charge.dispute.created') {
    const obj = event.data.object as Stripe.Charge | Stripe.Dispute;
    const isFullRefund =
      event.type === 'charge.dispute.created' ||
      Boolean((obj as Stripe.Charge).refunded) ||
      ((obj as Stripe.Charge).amount > 0 &&
        (obj as Stripe.Charge).amount_refunded >= (obj as Stripe.Charge).amount);
    const paymentIntentId =
      typeof obj.payment_intent === 'string'
        ? obj.payment_intent
        : obj.payment_intent?.id ?? null;

    if (isFullRefund && paymentIntentId) {
      const entRes = await params.db.query<EntitlementRow>(
        `/* query:entitlements.findByStripeProPaymentIntentId */
         SELECT * FROM entitlements WHERE stripe_pro_payment_intent_id = $1`,
        [paymentIntentId]
      );
      const existing = entRes.rows[0];
      if (existing && existing.pro_unlocked_permanently) {
        await upsertBillingEntitlement(params.db, {
          userId: existing.user_id,
          plan: existing.plan,
          source: existing.source,
          status: existing.status,
          revokePermanentPro: true,
          stripeCustomerId: existing.stripe_customer_id,
          stripeSubscriptionId: existing.stripe_subscription_id,
          appleOriginalTransactionId: existing.apple_original_transaction_id,
          currentPeriodEnd: existing.current_period_end ? new Date(existing.current_period_end) : null,
          cloudArchiveUntil: existing.cloud_archive_until ? new Date(existing.cloud_archive_until) : null,
          now
        });
        updatedUserId = existing.user_id;
      }
    }
  }

  return { received: true, eventType: event.type, updatedUserId };
}

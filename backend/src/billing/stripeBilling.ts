import Stripe from 'stripe';
import type { BackendConfig } from '../config';
import type { DbPool } from '../db/pool';
import { Errors } from '../http/errors';
import { upsertBillingEntitlement } from './entitlements';
import type { AuthenticatedContext, EntitlementRow, EntitlementStatus, PlanTier } from '../types';

export interface StripeSecretConfig {
  secretKey: string;
  webhookSecret: string;
  proMonthlyPriceId: string;
  proAnnualPriceId: string;
}

export interface StripeGateway {
  createCheckoutSession(params: {
    userId: string;
    email: string;
    customerId?: string | null;
    priceId: string;
    successUrl: string;
    cancelUrl: string;
  }): Promise<{ url: string; sessionId: string }>;
  createPortalSession(params: {
    customerId: string;
    returnUrl: string;
  }): Promise<{ url: string }>;
  cancelSubscription(subscriptionId: string): Promise<void>;
  verifyWebhookEvent(rawBody: string, signature: string): Stripe.Event;
  getPriceId(interval: 'monthly' | 'annual'): string;
}

export class ProductionStripeGateway implements StripeGateway {
  private readonly stripe: Stripe;
  private readonly secretConfig: StripeSecretConfig;

  constructor(secretConfig: StripeSecretConfig) {
    this.secretConfig = secretConfig;
    this.stripe = new Stripe(secretConfig.secretKey);
  }

  getPriceId(interval: 'monthly' | 'annual'): string {
    return interval === 'annual'
      ? this.secretConfig.proAnnualPriceId
      : this.secretConfig.proMonthlyPriceId;
  }

  async createCheckoutSession(params: {
    userId: string;
    email: string;
    customerId?: string | null;
    priceId: string;
    successUrl: string;
    cancelUrl: string;
  }): Promise<{ url: string; sessionId: string }> {
    const session = await this.stripe.checkout.sessions.create({
      mode: 'subscription',
      customer: params.customerId ?? undefined,
      customer_email: params.customerId ? undefined : params.email,
      line_items: [{ price: params.priceId, quantity: 1 }],
      success_url: params.successUrl,
      cancel_url: params.cancelUrl,
      client_reference_id: params.userId,
      metadata: { summon_user_id: params.userId },
      subscription_data: {
        metadata: { summon_user_id: params.userId }
      }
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
  const interval = params.body.interval === 'annual' ? 'annual' : 'monthly';
  const entRes = await params.db.query<EntitlementRow>(
    `/* query:entitlements.findByUserId */
     SELECT * FROM entitlements WHERE user_id = $1`,
    [params.ctx.userId]
  );
  const existing = entRes.rows[0];
  if (existing?.source === 'apple_iap' && existing.status === 'active') {
    throw Errors.conflict(
      'APPLE_SUBSCRIPTION_ACTIVE',
      'Your Pro subscription is currently managed via the Mac App Store.'
    );
  }

  const origin = params.config.webPortalOrigin.replace(/\/$/, '');
  return params.stripe.createCheckoutSession({
    userId: params.ctx.userId,
    email: params.ctx.email,
    customerId: existing?.stripe_customer_id ?? null,
    priceId: params.stripe.getPriceId(interval),
    successUrl: `${origin}/billing?status=success`,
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

  if (event.type === 'checkout.session.completed') {
    const session = event.data.object as Stripe.Checkout.Session;
    const customerId = typeof session.customer === 'string' ? session.customer : session.customer?.id ?? null;
    const subscriptionId =
      typeof session.subscription === 'string' ? session.subscription : session.subscription?.id ?? null;
    const userId = await resolveUserIdFromStripeRefs(
      params.db,
      session.metadata?.summon_user_id ?? session.client_reference_id ?? undefined,
      customerId,
      subscriptionId
    );
    if (userId) {
      await upsertBillingEntitlement(params.db, {
        userId,
        plan: 'pro',
        source: 'stripe',
        status: 'active',
        stripeCustomerId: customerId,
        stripeSubscriptionId: subscriptionId,
        currentPeriodEnd: new Date(now.getTime() + 31 * 24 * 60 * 60 * 1000),
        now
      });
      updatedUserId = userId;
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
      const mapped =
        event.type === 'customer.subscription.deleted'
          ? { plan: 'basic' as PlanTier, status: 'lapsed' as EntitlementStatus }
          : mapStripeSubscriptionStatus(sub.status);
      const periodEndSec = (sub as unknown as { current_period_end?: number }).current_period_end;
      const currentPeriodEnd =
        typeof periodEndSec === 'number' ? new Date(periodEndSec * 1000) : null;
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
      await upsertBillingEntitlement(params.db, {
        userId,
        plan: 'pro',
        source: 'stripe',
        status: 'grace_period',
        stripeCustomerId: customerId,
        stripeSubscriptionId: subscriptionId,
        currentPeriodEnd: new Date(now.getTime() + 7 * 24 * 60 * 60 * 1000),
        now
      });
      updatedUserId = userId;
    }
  }

  return { received: true, eventType: event.type, updatedUserId };
}

import Stripe from 'stripe';
import type { BackendConfig } from '../config';
import type { DbPool, QueryExecutor } from '../db/pool';
import { Errors } from '../http/errors';
import {
  bindStripeCustomerId,
  grantPermanentProEntitlement,
  loadResolvedEntitlement,
  revokePermanentProEntitlement,
  upsertBillingEntitlement
} from './entitlements';
import {
  SYNC_QUOTAS,
  type AuthenticatedContext,
  type BillingInterval,
  type BillingSku,
  type EntitlementRow,
  type EntitlementStatus
} from '../types';

const VALID_SKUS = new Set<BillingSku>([
  'pro_lifetime',
  'cloud_sync_monthly',
  'cloud_sync_annual'
]);

const DAY_MS = 24 * 60 * 60 * 1000;

export type { BillingSku };

export interface StripeSecretConfig {
  secretKey: string;
  webhookSecret: string;
  proLifetimePriceId: string;
  cloudSyncMonthlyPriceId: string;
  cloudSyncAnnualPriceId: string;
  billingPortalConfigId: string;
  automaticTaxEnabled: boolean;
}

export interface StripeGateway {
  createCheckoutSession(params: {
    userId: string;
    email: string;
    sku: BillingSku;
    customerId?: string | null;
    successUrl: string;
    cancelUrl: string;
  }): Promise<{ url: string; sessionId: string }>;
  createPortalSession(params: {
    customerId: string;
    returnUrl: string;
  }): Promise<{ url: string }>;
  getPaymentIntentReceiptUrl(paymentIntentId: string): Promise<string | null>;
  getChargeCustomerId?(chargeId: string): Promise<string | null>;
  cancelSubscription(subscriptionId: string): Promise<void>;
  verifyWebhookEvent(rawBody: string, signature: string): Promise<Stripe.Event>;
}

/**
 * Cloudflare Workers-compatible Stripe gateway using Fetch HTTP client and Web Crypto SubtleCrypto
 * HMAC webhook verification (zero Node `https.request` sockets or synchronous crypto).
 */
export class ProductionStripeGateway implements StripeGateway {
  private readonly stripe: Stripe;
  private readonly secretConfig: StripeSecretConfig;
  private readonly cryptoProvider: Stripe.CryptoProvider;

  constructor(secretConfig: StripeSecretConfig) {
    this.secretConfig = secretConfig;
    this.stripe = new Stripe(secretConfig.secretKey, {
      apiVersion: '2025-02-24.acacia' as Stripe.LatestApiVersion,
      httpClient: Stripe.createFetchHttpClient()
    });
    this.cryptoProvider = Stripe.createSubtleCryptoProvider();
  }

  private getPriceId(sku: BillingSku): string {
    switch (sku) {
      case 'pro_lifetime':
        return this.secretConfig.proLifetimePriceId;
      case 'cloud_sync_annual':
        return this.secretConfig.cloudSyncAnnualPriceId;
      case 'cloud_sync_monthly':
        return this.secretConfig.cloudSyncMonthlyPriceId;
    }
  }

  async createCheckoutSession(params: {
    userId: string;
    email: string;
    sku: BillingSku;
    customerId?: string | null;
    successUrl: string;
    cancelUrl: string;
  }): Promise<{ url: string; sessionId: string }> {
    const isLifetime = params.sku === 'pro_lifetime';
    const priceId = this.getPriceId(params.sku);

    const session = await this.stripe.checkout.sessions.create({
      mode: isLifetime ? 'payment' : 'subscription',
      customer: params.customerId ?? undefined,
      customer_email: params.customerId ? undefined : params.email,
      // Always create a reusable Stripe Customer on first $29 purchase without enabling paid 0.4% invoice_creation.
      customer_creation: !params.customerId && isLifetime ? 'always' : undefined,
      customer_update: params.customerId ? { address: 'auto', name: 'auto' } : undefined,
      line_items: [{ price: priceId, quantity: 1 }],
      automatic_tax: { enabled: this.secretConfig.automaticTaxEnabled },
      billing_address_collection: 'required',
      tax_id_collection: { enabled: true },
      allow_promotion_codes: true,
      client_reference_id: params.userId,
      metadata: {
        summon_user_id: params.userId,
        summon_sku: params.sku
      },
      payment_intent_data: isLifetime
        ? {
            statement_descriptor: 'SUMMON PRO',
            metadata: {
              summon_user_id: params.userId,
              summon_sku: params.sku
            }
          }
        : undefined,
      subscription_data: !isLifetime
        ? {
            metadata: {
              summon_user_id: params.userId,
              summon_sku: params.sku
            }
          }
        : undefined,
      success_url: params.successUrl,
      cancel_url: params.cancelUrl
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
      configuration: this.secretConfig.billingPortalConfigId || undefined,
      return_url: params.returnUrl
    });
    return { url: session.url };
  }

  async getPaymentIntentReceiptUrl(paymentIntentId: string): Promise<string | null> {
    const pi = await this.stripe.paymentIntents.retrieve(paymentIntentId, {
      expand: ['latest_charge']
    });
    const charge = pi.latest_charge;
    if (charge && typeof charge !== 'string') {
      return charge.receipt_url ?? null;
    }
    return null;
  }

  async getChargeCustomerId(chargeId: string): Promise<string | null> {
    const charge = await this.stripe.charges.retrieve(chargeId);
    return toStringId(charge.customer);
  }

  async cancelSubscription(subscriptionId: string): Promise<void> {
    await this.stripe.subscriptions.cancel(subscriptionId);
  }

  async verifyWebhookEvent(rawBody: string, signature: string): Promise<Stripe.Event> {
    return this.stripe.webhooks.constructEventAsync(
      rawBody,
      signature,
      this.secretConfig.webhookSecret,
      undefined,
      this.cryptoProvider
    );
  }
}

export function isValidBillingSku(value: unknown): value is BillingSku {
  return typeof value === 'string' && VALID_SKUS.has(value as BillingSku);
}

/**
 * `POST /v1/billing/stripe/checkout` — Creates a multi-SKU Stripe Checkout session (`pro_lifetime`,
 * `cloud_sync_monthly`, `cloud_sync_annual`) with pre-checkout duplicate-purchase guards.
 * Intentionally allows unverified new sign-ups to pay immediately; Cloud Sync remains gated on email verification.
 */
export async function handleCreateStripeCheckout(params: {
  db: DbPool;
  stripe: StripeGateway;
  config: BackendConfig;
  ctx: AuthenticatedContext;
  body: Record<string, unknown>;
  now?: Date;
}): Promise<{ url: string; sessionId: string }> {
  const rawSku = params.body.sku;
  if (!isValidBillingSku(rawSku)) {
    throw Errors.badRequest(
      'INVALID_BILLING_SKU',
      'sku must be one of "pro_lifetime", "cloud_sync_monthly", or "cloud_sync_annual".'
    );
  }

  const now = params.now ?? new Date();
  const { row: existing, resolved } = await loadResolvedEntitlement(params.db, params.ctx.userId, now);

  if (rawSku === 'pro_lifetime' && resolved.proUnlockedPermanently) {
    throw Errors.conflict(
      'PRO_ALREADY_UNLOCKED',
      'Summon Pro is already permanently unlocked on this account.'
    );
  }
  if (rawSku === 'cloud_sync_monthly' || rawSku === 'cloud_sync_annual') {
    if (existing?.source === 'apple_iap' && resolved.hasCloudSync) {
      throw Errors.conflict(
        'APPLE_SUBSCRIPTION_ACTIVE',
        'Your Cloud Sync subscription is currently managed via the Mac App Store.'
      );
    }
    if (resolved.hasCloudSync) {
      throw Errors.conflict(
        'CLOUD_SYNC_ALREADY_ACTIVE',
        'Summon Cloud Sync is already active on this account. Open the Billing Portal to switch intervals.'
      );
    }
  }

  const origin = params.config.webPortalOrigin.replace(/\/$/, '');
  return params.stripe.createCheckoutSession({
    userId: params.ctx.userId,
    email: params.ctx.email,
    sku: rawSku,
    customerId: existing?.stripe_customer_id ?? null,
    successUrl: `${origin}/billing?status=success&sku=${rawSku}&session_id={CHECKOUT_SESSION_ID}`,
    cancelUrl: `${origin}/billing?status=canceled&sku=${rawSku}`
  });
}

/**
 * `POST /v1/billing/stripe/portal` — Opens Macrofold's isolated Summon Billing Portal (`bpc_*`).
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

/**
 * `GET /v1/billing/stripe/pro-receipt` — Fetches a fresh hosted Stripe payment receipt URL on click
 * for `$29` one-time `Summon Pro` buyers (`$0` extra Stripe invoicing fee; never expires in DB).
 */
export async function handleGetStripeProReceipt(params: {
  db: DbPool;
  stripe: StripeGateway;
  ctx: AuthenticatedContext;
}): Promise<{ receiptUrl: string }> {
  const entRes = await params.db.query<EntitlementRow>(
    `/* query:entitlements.findByUserId */
     SELECT * FROM entitlements WHERE user_id = $1`,
    [params.ctx.userId]
  );
  const row = entRes.rows[0];
  if (!row?.pro_unlocked_permanently || !row.stripe_pro_payment_intent_id) {
    throw Errors.notFound(
      'NO_PRO_RECEIPT',
      'No one-time Summon Pro receipt was found for this account.'
    );
  }
  const receiptUrl = await params.stripe.getPaymentIntentReceiptUrl(
    row.stripe_pro_payment_intent_id
  );
  if (!receiptUrl) {
    throw Errors.notFound('RECEIPT_UNAVAILABLE', 'Stripe receipt URL is currently unavailable.');
  }
  return { receiptUrl };
}

function mapStripeSubscriptionStatus(stripeStatus: string): EntitlementStatus {
  switch (stripeStatus) {
    case 'active':
    case 'trialing':
      return 'active';
    case 'past_due':
      return 'grace_period';
    case 'canceled':
    case 'unpaid':
    case 'incomplete_expired':
      return 'lapsed';
    default:
      return 'inactive';
  }
}

function extractSubscriptionInterval(sub: Stripe.Subscription): BillingInterval | null {
  const recurringInterval = sub.items?.data?.[0]?.price?.recurring?.interval;
  if (recurringInterval === 'year') return 'annual';
  if (recurringInterval === 'month') return 'monthly';
  const sku = sub.metadata?.summon_sku;
  if (sku === 'cloud_sync_annual') return 'annual';
  if (sku === 'cloud_sync_monthly') return 'monthly';
  return null;
}

function extractSubscriptionPeriodEnd(sub: Stripe.Subscription): Date | null {
  const topLevel = (sub as unknown as { current_period_end?: number }).current_period_end;
  const itemLevel = (
    sub.items?.data?.[0] as unknown as { current_period_end?: number } | undefined
  )?.current_period_end;
  const sec = typeof topLevel === 'number' ? topLevel : itemLevel;
  return typeof sec === 'number' ? new Date(sec * 1000) : null;
}

function toStringId(ref: string | { id: string } | null | undefined): string | null {
  if (!ref) return null;
  return typeof ref === 'string' ? ref : ref.id ?? null;
}

async function resolveUserAndRowFromStripeRefs(
  tx: QueryExecutor,
  refs: {
    metadataUserId?: string;
    customerId?: string | null;
    subscriptionId?: string | null;
    paymentIntentId?: string | null;
  }
): Promise<{ userId: string | null; row: EntitlementRow | null }> {
  if (refs.metadataUserId) {
    const userId = refs.metadataUserId.toUpperCase();
    const res = await tx.query<EntitlementRow>(
      `/* query:entitlements.findByUserId */
       SELECT * FROM entitlements WHERE user_id = $1`,
      [userId]
    );
    return { userId, row: res.rows[0] ?? null };
  }
  if (refs.paymentIntentId) {
    const byPi = await tx.query<EntitlementRow>(
      `/* query:entitlements.findByStripeProPaymentIntentId */
       SELECT * FROM entitlements WHERE stripe_pro_payment_intent_id = $1`,
      [refs.paymentIntentId]
    );
    if (byPi.rows[0]) return { userId: byPi.rows[0].user_id, row: byPi.rows[0] };
  }
  if (refs.subscriptionId) {
    const bySub = await tx.query<EntitlementRow>(
      `/* query:entitlements.findByStripeSubscriptionId */
       SELECT * FROM entitlements WHERE stripe_subscription_id = $1`,
      [refs.subscriptionId]
    );
    if (bySub.rows[0]) return { userId: bySub.rows[0].user_id, row: bySub.rows[0] };
  }
  if (refs.customerId) {
    const byCust = await tx.query<EntitlementRow>(
      `/* query:entitlements.findByStripeCustomerId */
       SELECT * FROM entitlements WHERE stripe_customer_id = $1`,
      [refs.customerId]
    );
    if (byCust.rows[0]) return { userId: byCust.rows[0].user_id, row: byCust.rows[0] };
  }
  return { userId: null, row: null };
}

async function applyPaidCheckoutSession(
  tx: QueryExecutor,
  session: Stripe.Checkout.Session,
  now: Date
): Promise<string | null> {
  const customerId = toStringId(session.customer);
  const subscriptionId = toStringId(session.subscription);
  const paymentIntentId = toStringId(session.payment_intent);

  const { userId, row } = await resolveUserAndRowFromStripeRefs(tx, {
    metadataUserId: session.metadata?.summon_user_id ?? session.client_reference_id ?? undefined,
    customerId,
    subscriptionId,
    paymentIntentId
  });
  if (!userId) return null;

  if (session.payment_status !== 'paid') {
    // Delayed payment method (bank redirect/SEPA): bind customer only and wait for async_payment_succeeded.
    if (customerId) {
      await bindStripeCustomerId(tx, userId, customerId, now);
    }
    return userId;
  }

  if (session.mode === 'payment') {
    await grantPermanentProEntitlement(tx, {
      userId,
      stripeCustomerId: customerId,
      stripeProPaymentIntentId: paymentIntentId,
      now
    });
    return userId;
  }

  if (session.mode === 'subscription') {
    // Out-of-order delivery guard: if `customer.subscription.*` or `invoice.paid` already recorded
    // authoritative state for this exact subscription ID, never overwrite it with provisional estimates.
    if (subscriptionId && row?.stripe_subscription_id === subscriptionId) {
      if (customerId && !row.stripe_customer_id) {
        await bindStripeCustomerId(tx, userId, customerId, now);
      }
      return userId;
    }

    const sku = session.metadata?.summon_sku;
    const billingInterval: BillingInterval =
      sku === 'cloud_sync_annual' ? 'annual' : 'monthly';
    const provisionalDays = billingInterval === 'annual' ? 366 : 31;
    await upsertBillingEntitlement(tx, {
      userId,
      source: 'stripe',
      status: 'active',
      billingInterval,
      cancelAtPeriodEnd: false,
      stripeCustomerId: customerId,
      stripeSubscriptionId: subscriptionId,
      currentPeriodEnd: new Date(now.getTime() + provisionalDays * DAY_MS),
      now
    });
    return userId;
  }

  return null;
}

/**
 * `POST /v1/billing/webhooks/stripe` — Cryptographically verifies `Stripe-Signature`, deduplicates
 * `event.id` in `processed_stripe_events`, and executes Summon's 10-event billing state machine.
 */
export async function handleStripeWebhook(params: {
  db: DbPool;
  stripe: StripeGateway;
  rawBody: string;
  signatureHeader?: string;
  now?: Date;
}): Promise<{ received: true; duplicate?: true; eventType: string; updatedUserId: string | null }> {
  if (!params.signatureHeader) {
    throw Errors.badRequest('MISSING_STRIPE_SIGNATURE', 'Stripe-Signature header is required.');
  }

  let event: Stripe.Event;
  try {
    event = await params.stripe.verifyWebhookEvent(params.rawBody, params.signatureHeader);
  } catch {
    throw Errors.badRequest('INVALID_STRIPE_SIGNATURE', 'Stripe webhook signature verification failed.');
  }

  const now = params.now ?? new Date();
  let duplicate = false;
  let updatedUserId: string | null = null;
  let subscriptionToCancelAfterTx: string | null = null;

  // Real Stripe `charge.dispute.created` payloads carry an unexpanded `dispute.charge` string ID (`ch_...`).
  // Resolve the charge's Stripe customer BEFORE opening the DB transaction so subscription disputes match reliably.
  let prefetchedDisputeCustomerId: string | null = null;
  if (event.type === 'charge.dispute.created') {
    const dispute = event.data.object as Stripe.Dispute;
    if (dispute.charge && typeof dispute.charge !== 'string') {
      prefetchedDisputeCustomerId = toStringId(dispute.charge.customer);
    } else if (typeof dispute.charge === 'string' && params.stripe.getChargeCustomerId) {
      try {
        prefetchedDisputeCustomerId = await params.stripe.getChargeCustomerId(dispute.charge);
      } catch {
        prefetchedDisputeCustomerId = null;
      }
    }
  }

  await params.db.withTransaction(async (tx) => {
    const dedup = await tx.query<{ event_id: string }>(
      `/* query:processed_stripe_events.insertIfNew */
       INSERT INTO processed_stripe_events (event_id, event_type, processed_at)
       VALUES ($1, $2, $3)
       ON CONFLICT (event_id) DO NOTHING
       RETURNING event_id`,
      [event.id, event.type, now.toISOString()]
    );
    if (dedup.rowCount === 0) {
      duplicate = true;
      return;
    }

    switch (event.type) {
      case 'checkout.session.completed': {
        const session = event.data.object as Stripe.Checkout.Session;
        updatedUserId = await applyPaidCheckoutSession(tx, session, now);
        break;
      }

      case 'checkout.session.async_payment_succeeded': {
        const session = {
          ...(event.data.object as Stripe.Checkout.Session),
          payment_status: 'paid' as const
        };
        updatedUserId = await applyPaidCheckoutSession(tx, session, now);
        break;
      }

      case 'checkout.session.async_payment_failed': {
        // Never revoke existing entitlements when an unrelated async checkout attempt fails.
        break;
      }

      case 'customer.subscription.created':
      case 'customer.subscription.updated': {
        const sub = event.data.object as Stripe.Subscription;
        const customerId = toStringId(sub.customer);
        const { userId, row } = await resolveUserAndRowFromStripeRefs(tx, {
          metadataUserId: sub.metadata?.summon_user_id,
          customerId,
          subscriptionId: sub.id
        });
        if (!userId) break;

        const mappedStatus = mapStripeSubscriptionStatus(sub.status);
        // Stale-subscription guard: an old canceled sub must never clobber a newer active resubscription.
        if (
          row?.stripe_subscription_id &&
          row.stripe_subscription_id !== sub.id &&
          (row.status === 'active' || row.status === 'grace_period') &&
          (mappedStatus === 'lapsed' || mappedStatus === 'inactive')
        ) {
          break;
        }

        const currentPeriodEnd = extractSubscriptionPeriodEnd(sub);
        await upsertBillingEntitlement(tx, {
          userId,
          source: 'stripe',
          status: mappedStatus,
          billingInterval: extractSubscriptionInterval(sub),
          cancelAtPeriodEnd: Boolean(sub.cancel_at_period_end),
          stripeCustomerId: customerId,
          stripeSubscriptionId: sub.id,
          currentPeriodEnd,
          now
        });
        updatedUserId = userId;
        break;
      }

      case 'customer.subscription.deleted': {
        const sub = event.data.object as Stripe.Subscription;
        const customerId = toStringId(sub.customer);
        const { userId, row } = await resolveUserAndRowFromStripeRefs(tx, {
          metadataUserId: sub.metadata?.summon_user_id,
          customerId,
          subscriptionId: sub.id
        });
        if (!userId) break;

        if (row?.stripe_subscription_id && row.stripe_subscription_id !== sub.id) {
          break;
        }

        const periodEnd = extractSubscriptionPeriodEnd(sub) ?? now;
        await upsertBillingEntitlement(tx, {
          userId,
          source: 'stripe',
          status: 'lapsed',
          billingInterval: extractSubscriptionInterval(sub),
          cancelAtPeriodEnd: false,
          stripeCustomerId: customerId,
          stripeSubscriptionId: sub.id,
          currentPeriodEnd: periodEnd,
          now
        });
        updatedUserId = userId;
        break;
      }

      case 'invoice.paid': {
        const invoice = event.data.object as Stripe.Invoice;
        const customerId = toStringId(invoice.customer);
        const subscriptionId = toStringId(invoice.subscription);
        if (!subscriptionId) break;

        const { userId, row } = await resolveUserAndRowFromStripeRefs(tx, {
          customerId,
          subscriptionId
        });
        if (!userId) break;
        if (row?.stripe_subscription_id && row.stripe_subscription_id !== subscriptionId) {
          break;
        }

        // Use the maximum `period.end` across all invoice lines so Monthly <-> Annual proration
        // invoices (which put the unused-time credit line first) never read an older period end.
        let maxLinePeriodEndSec: number | null = null;
        for (const line of invoice.lines?.data ?? []) {
          const endSec = line.period?.end;
          if (typeof endSec === 'number' && (maxLinePeriodEndSec === null || endSec > maxLinePeriodEndSec)) {
            maxLinePeriodEndSec = endSec;
          }
        }
        const currentPeriodEnd =
          maxLinePeriodEndSec !== null
            ? new Date(maxLinePeriodEndSec * 1000)
            : row?.current_period_end
              ? new Date(row.current_period_end)
              : new Date(now.getTime() + 31 * DAY_MS);

        await upsertBillingEntitlement(tx, {
          userId,
          source: 'stripe',
          status: 'active',
          stripeCustomerId: customerId,
          stripeSubscriptionId: subscriptionId,
          cancelAtPeriodEnd: row?.cancel_at_period_end ?? false,
          currentPeriodEnd,
          now
        });
        updatedUserId = userId;
        break;
      }

      case 'invoice.payment_failed': {
        const invoice = event.data.object as Stripe.Invoice;
        // Declined card on initial signup must never grant a free 7-day grace window.
        if (invoice.billing_reason === 'subscription_create') {
          break;
        }
        const customerId = toStringId(invoice.customer);
        const subscriptionId = toStringId(invoice.subscription);
        const { userId, row } = await resolveUserAndRowFromStripeRefs(tx, {
          customerId,
          subscriptionId
        });
        if (!userId || !row) break;
        if (row.stripe_subscription_id && subscriptionId && row.stripe_subscription_id !== subscriptionId) {
          break;
        }
        // Only enter grace_period from active; repeated Smart Retries keep the original 7-day deadline.
        if (row.status !== 'active') {
          break;
        }

        const existingEnd = row.current_period_end ? new Date(row.current_period_end) : now;
        const graceEnd = new Date(
          Math.max(existingEnd.getTime(), now.getTime() + SYNC_QUOTAS.GRACE_PERIOD_DAYS * DAY_MS)
        );
        await upsertBillingEntitlement(tx, {
          userId,
          source: 'stripe',
          status: 'grace_period',
          stripeCustomerId: customerId,
          stripeSubscriptionId: subscriptionId ?? row.stripe_subscription_id,
          cancelAtPeriodEnd: row.cancel_at_period_end,
          currentPeriodEnd: graceEnd,
          now
        });
        updatedUserId = userId;
        break;
      }

      case 'charge.refunded': {
        const charge = event.data.object as Stripe.Charge;
        const paymentIntentId = toStringId(charge.payment_intent);
        if (!paymentIntentId) break;
        const isFullRefund =
          Boolean(charge.refunded) ||
          (typeof charge.amount_refunded === 'number' &&
            typeof charge.amount === 'number' &&
            charge.amount > 0 &&
            charge.amount_refunded >= charge.amount);
        if (!isFullRefund) break;

        const { userId, row } = await resolveUserAndRowFromStripeRefs(tx, { paymentIntentId });
        if (userId && row?.stripe_pro_payment_intent_id === paymentIntentId) {
          await revokePermanentProEntitlement(tx, userId, now);
          updatedUserId = userId;
        }
        break;
      }

      case 'charge.dispute.created': {
        const dispute = event.data.object as Stripe.Dispute;
        const paymentIntentId = toStringId(dispute.payment_intent);
        const chargeCustomerId =
          prefetchedDisputeCustomerId ??
          (dispute.charge && typeof dispute.charge !== 'string'
            ? toStringId(dispute.charge.customer)
            : null);

        const { userId, row } = await resolveUserAndRowFromStripeRefs(tx, {
          paymentIntentId,
          customerId: chargeCustomerId
        });
        if (!userId || !row) break;

        if (paymentIntentId && row.stripe_pro_payment_intent_id === paymentIntentId) {
          await revokePermanentProEntitlement(tx, userId, now);
          updatedUserId = userId;
        }
        if (
          row.stripe_subscription_id &&
          (row.status === 'active' || row.status === 'grace_period')
        ) {
          subscriptionToCancelAfterTx = row.stripe_subscription_id;
          await upsertBillingEntitlement(tx, {
            userId,
            source: 'stripe',
            status: 'lapsed',
            cancelAtPeriodEnd: false,
            stripeCustomerId: row.stripe_customer_id,
            stripeSubscriptionId: row.stripe_subscription_id,
            currentPeriodEnd: now,
            now
          });
          updatedUserId = userId;
        }
        break;
      }

      default:
        break;
    }
  });

  if (subscriptionToCancelAfterTx) {
    try {
      await params.stripe.cancelSubscription(subscriptionToCancelAfterTx);
    } catch {
      // Best-effort Stripe subscription cancellation after DB revocation is committed.
    }
  }

  return duplicate
    ? { received: true, duplicate: true, eventType: event.type, updatedUserId: null }
    : { received: true, eventType: event.type, updatedUserId };
}

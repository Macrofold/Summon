import type { QueryExecutor } from '../db/pool';
import { Errors } from '../http/errors';
import {
  FREE_TIER_LIMITS,
  SYNC_QUOTAS,
  toIsoWholeSecond,
  type BillingInterval,
  type EntitlementRow,
  type EntitlementSource,
  type EntitlementStatus,
  type PlanTier,
  type UserRow
} from '../types';

export interface ResolvedEntitlement {
  tier: PlanTier;
  hasLocalPro: boolean;
  hasCloudSync: boolean;
  proUnlockedPermanently: boolean;
  source: EntitlementSource;
  status: EntitlementStatus;
  billingInterval: BillingInterval | null;
  cancelAtPeriodEnd: boolean;
  isSyncAllowed: boolean;
  isCloudExportAllowed: boolean;
  currentPeriodEnd: string | null;
  cloudArchiveUntil: string | null;
  limits: {
    maxFreeWorkspaces: 1;
    maxFreeCards: 15;
  };
}

const DAY_MS = 24 * 60 * 60 * 1000;

function toDateOrNull(val: Date | string | null | undefined): Date | null {
  if (!val) return null;
  return val instanceof Date ? val : new Date(val);
}

/**
 * Ensures every Summon user has an `entitlements` row starting cleanly on `Summon Free`
 * (`1` workspace / `15` cards, all local features unlocked, zero automatic countdown trial).
 */
export async function ensureEntitlementRow(
  db: QueryExecutor,
  userId: string,
  now: Date = new Date()
): Promise<EntitlementRow> {
  const entRes = await db.query<EntitlementRow>(
    `/* query:entitlements.findByUserId */
     SELECT * FROM entitlements WHERE user_id = $1`,
    [userId]
  );
  if (entRes.rows[0]) {
    return entRes.rows[0];
  }

  const inserted = await db.query<EntitlementRow>(
    `/* query:entitlements.insertDefault */
     INSERT INTO entitlements (user_id, pro_unlocked_permanently, source, status, cancel_at_period_end, updated_at)
     VALUES ($1, FALSE, 'none', 'inactive', FALSE, $2)
     ON CONFLICT (user_id) DO UPDATE SET updated_at = entitlements.updated_at
     RETURNING *`,
    [userId, now.toISOString()]
  );
  return inserted.rows[0];
}

/**
 * Computes Summon's orthogonal entitlements (`hasLocalPro` vs. `hasCloudSync`) from `users` + `entitlements`.
 * Cancelling or lapsing Cloud Sync never clears `proUnlockedPermanently`.
 */
export function computeResolvedEntitlement(
  user: UserRow,
  row: EntitlementRow | undefined,
  now: Date = new Date()
): ResolvedEntitlement {
  const periodEnd = toDateOrNull(row?.current_period_end);
  const archiveUntil = toDateOrNull(row?.cloud_archive_until);
  const proUnlockedPermanently = Boolean(row?.pro_unlocked_permanently);

  if (!row) {
    return {
      tier: 'free',
      hasLocalPro: false,
      hasCloudSync: false,
      proUnlockedPermanently: false,
      source: 'none',
      status: 'inactive',
      billingInterval: null,
      cancelAtPeriodEnd: false,
      isSyncAllowed: false,
      isCloudExportAllowed: false,
      currentPeriodEnd: null,
      cloudArchiveUntil: null,
      limits: {
        maxFreeWorkspaces: FREE_TIER_LIMITS.maxFreeWorkspaces,
        maxFreeCards: FREE_TIER_LIMITS.maxFreeCards
      }
    };
  }

  const isPeriodExpired = periodEnd !== null && periodEnd.getTime() <= now.getTime();
  const hasRecurringRef = Boolean(row.stripe_subscription_id || row.apple_original_transaction_id);

  let effectiveStatus: EntitlementStatus = row.status;
  let effectiveArchiveUntil = archiveUntil;

  if (
    hasRecurringRef &&
    (effectiveStatus === 'active' || effectiveStatus === 'grace_period') &&
    isPeriodExpired
  ) {
    effectiveStatus = 'lapsed';
    if (!effectiveArchiveUntil && periodEnd) {
      effectiveArchiveUntil = new Date(
        periodEnd.getTime() + SYNC_QUOTAS.LAPSE_ARCHIVE_DAYS * DAY_MS
      );
    }
  }

  const hasCloudSync =
    hasRecurringRef &&
    (effectiveStatus === 'active' || effectiveStatus === 'grace_period') &&
    !isPeriodExpired;

  const hasLocalPro = proUnlockedPermanently || hasCloudSync;
  const tier: PlanTier = hasCloudSync ? 'cloud_sync' : hasLocalPro ? 'pro' : 'free';
  const isInArchiveWindow =
    effectiveArchiveUntil !== null && effectiveArchiveUntil.getTime() > now.getTime();

  return {
    tier,
    hasLocalPro,
    hasCloudSync,
    proUnlockedPermanently,
    source: row.source,
    status: effectiveStatus,
    billingInterval: hasCloudSync || effectiveStatus === 'lapsed' ? row.billing_interval ?? null : null,
    cancelAtPeriodEnd: hasCloudSync ? Boolean(row.cancel_at_period_end) : false,
    isSyncAllowed: hasCloudSync && user.email_verified,
    isCloudExportAllowed: hasCloudSync || isInArchiveWindow,
    currentPeriodEnd: periodEnd ? toIsoWholeSecond(periodEnd) : null,
    cloudArchiveUntil: effectiveArchiveUntil ? toIsoWholeSecond(effectiveArchiveUntil) : null,
    limits: {
      maxFreeWorkspaces: FREE_TIER_LIMITS.maxFreeWorkspaces,
      maxFreeCards: FREE_TIER_LIMITS.maxFreeCards
    }
  };
}

export async function loadResolvedEntitlement(
  db: QueryExecutor,
  userId: string,
  now: Date = new Date()
): Promise<{ user: UserRow; row: EntitlementRow | undefined; resolved: ResolvedEntitlement }> {
  const [userRes, entRes] = await Promise.all([
    db.query<UserRow>(
      `/* query:users.findById */
       SELECT * FROM users WHERE id = $1`,
      [userId]
    ),
    db.query<EntitlementRow>(
      `/* query:entitlements.findByUserId */
       SELECT * FROM entitlements WHERE user_id = $1`,
      [userId]
    )
  ]);
  const user = userRes.rows[0];
  if (!user) {
    throw Errors.unauthorized('USER_NOT_FOUND', 'Account does not exist.');
  }
  const row = entRes.rows[0];
  return {
    user,
    row,
    resolved: computeResolvedEntitlement(user, row, now)
  };
}

export async function assertActiveSyncEntitlement(
  db: QueryExecutor,
  userId: string,
  now: Date = new Date()
): Promise<ResolvedEntitlement> {
  const { user, resolved } = await loadResolvedEntitlement(db, userId, now);
  if (!user.email_verified) {
    throw Errors.emailUnverified();
  }
  if (!resolved.isSyncAllowed) {
    throw Errors.proRequired('Subscribe to Summon Cloud Sync to sync changes across devices.');
  }
  return resolved;
}

/**
 * Permanently grants `$29` `Summon Pro` (`pro_unlocked_permanently = TRUE`) without overwriting
 * any existing Cloud Sync subscription fields.
 */
export async function grantPermanentProEntitlement(
  db: QueryExecutor,
  params: {
    userId: string;
    stripeCustomerId?: string | null;
    stripeProPaymentIntentId?: string | null;
    now?: Date;
  }
): Promise<EntitlementRow> {
  const now = params.now ?? new Date();
  const res = await db.query<EntitlementRow>(
    `/* query:entitlements.grantPermanentPro */
     INSERT INTO entitlements (
       user_id, pro_unlocked_permanently, stripe_pro_payment_intent_id,
       source, status, stripe_customer_id, cancel_at_period_end, updated_at
     )
     VALUES ($1, TRUE, $2, 'stripe', 'inactive', $3, FALSE, $4)
     ON CONFLICT (user_id) DO UPDATE SET
       pro_unlocked_permanently = TRUE,
       stripe_pro_payment_intent_id = COALESCE(EXCLUDED.stripe_pro_payment_intent_id, entitlements.stripe_pro_payment_intent_id),
       stripe_customer_id = COALESCE(EXCLUDED.stripe_customer_id, entitlements.stripe_customer_id),
       source = CASE WHEN entitlements.source = 'none' THEN 'stripe' ELSE entitlements.source END,
       updated_at = EXCLUDED.updated_at
     RETURNING *`,
    [
      params.userId,
      params.stripeProPaymentIntentId ?? null,
      params.stripeCustomerId ?? null,
      now.toISOString()
    ]
  );
  return res.rows[0];
}

/**
 * Revokes `$29` `Summon Pro` on full refund or chargeback without altering any separate Cloud Sync subscription.
 */
export async function revokePermanentProEntitlement(
  db: QueryExecutor,
  userId: string,
  now: Date = new Date()
): Promise<EntitlementRow | null> {
  const res = await db.query<EntitlementRow>(
    `/* query:entitlements.revokePermanentPro */
     UPDATE entitlements
     SET pro_unlocked_permanently = FALSE, updated_at = $2
     WHERE user_id = $1
     RETURNING *`,
    [userId, now.toISOString()]
  );
  return res.rows[0] ?? null;
}

/**
 * Binds `stripe_customer_id` onto an account (used for pending/async checkouts before funds settle).
 */
export async function bindStripeCustomerId(
  db: QueryExecutor,
  userId: string,
  stripeCustomerId: string,
  now: Date = new Date()
): Promise<EntitlementRow> {
  const res = await db.query<EntitlementRow>(
    `/* query:entitlements.bindStripeCustomer */
     INSERT INTO entitlements (
       user_id, pro_unlocked_permanently, source, status, stripe_customer_id, cancel_at_period_end, updated_at
     )
     VALUES ($1, FALSE, 'none', 'inactive', $2, FALSE, $3)
     ON CONFLICT (user_id) DO UPDATE SET
       stripe_customer_id = COALESCE(entitlements.stripe_customer_id, EXCLUDED.stripe_customer_id),
       updated_at = EXCLUDED.updated_at
     RETURNING *`,
    [userId, stripeCustomerId, now.toISOString()]
  );
  return res.rows[0];
}

/**
 * Upserts recurring Cloud Sync subscription state (Stripe or Apple StoreKit 2) while strictly
 * preserving any existing `pro_unlocked_permanently` and `stripe_pro_payment_intent_id`.
 */
export async function upsertBillingEntitlement(
  db: QueryExecutor,
  params: {
    userId: string;
    source: EntitlementSource;
    status: EntitlementStatus;
    billingInterval?: BillingInterval | null;
    cancelAtPeriodEnd?: boolean;
    proUnlockedPermanently?: boolean;
    revokePermanentPro?: boolean;
    stripeCustomerId?: string | null;
    stripeSubscriptionId?: string | null;
    stripeProPaymentIntentId?: string | null;
    appleOriginalTransactionId?: string | null;
    appleProOriginalTransactionId?: string | null;
    currentPeriodEnd?: Date | null;
    cloudArchiveUntil?: Date | null;
    now?: Date;
  }
): Promise<EntitlementRow> {
  const now = params.now ?? new Date();
  let cloudArchiveUntil = params.cloudArchiveUntil ?? null;
  if (params.status === 'lapsed' && !cloudArchiveUntil) {
    const anchor =
      params.currentPeriodEnd && params.currentPeriodEnd > now ? params.currentPeriodEnd : now;
    cloudArchiveUntil = new Date(anchor.getTime() + SYNC_QUOTAS.LAPSE_ARCHIVE_DAYS * DAY_MS);
  } else if (
    (params.status === 'active' || params.status === 'grace_period') &&
    params.currentPeriodEnd
  ) {
    cloudArchiveUntil = new Date(
      params.currentPeriodEnd.getTime() + SYNC_QUOTAS.LAPSE_ARCHIVE_DAYS * DAY_MS
    );
  }

  const revokePermanentPro = Boolean(params.revokePermanentPro);
  const res = await db.query<EntitlementRow>(
    `/* query:entitlements.upsertBilling */
     INSERT INTO entitlements (
       user_id, source, status, billing_interval, cancel_at_period_end,
       stripe_customer_id, stripe_subscription_id, apple_original_transaction_id,
       current_period_end, cloud_archive_until, updated_at,
       pro_unlocked_permanently, stripe_pro_payment_intent_id, apple_pro_original_transaction_id
     )
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $15)
     ON CONFLICT (user_id) DO UPDATE SET
       source = EXCLUDED.source,
       status = EXCLUDED.status,
       billing_interval = COALESCE(EXCLUDED.billing_interval, entitlements.billing_interval),
       cancel_at_period_end = EXCLUDED.cancel_at_period_end,
       pro_unlocked_permanently = CASE
         WHEN $14 THEN FALSE
         ELSE (entitlements.pro_unlocked_permanently OR EXCLUDED.pro_unlocked_permanently)
       END,
       stripe_customer_id = COALESCE(EXCLUDED.stripe_customer_id, entitlements.stripe_customer_id),
       stripe_subscription_id = COALESCE(EXCLUDED.stripe_subscription_id, entitlements.stripe_subscription_id),
       stripe_pro_payment_intent_id = CASE
         WHEN $14 THEN NULL
         ELSE COALESCE(EXCLUDED.stripe_pro_payment_intent_id, entitlements.stripe_pro_payment_intent_id)
       END,
       apple_original_transaction_id = COALESCE(EXCLUDED.apple_original_transaction_id, entitlements.apple_original_transaction_id),
       apple_pro_original_transaction_id = CASE
         WHEN $14 THEN NULL
         ELSE COALESCE(EXCLUDED.apple_pro_original_transaction_id, entitlements.apple_pro_original_transaction_id)
       END,
       current_period_end = EXCLUDED.current_period_end,
       cloud_archive_until = GREATEST(
         COALESCE(entitlements.cloud_archive_until, EXCLUDED.cloud_archive_until),
         COALESCE(EXCLUDED.cloud_archive_until, entitlements.cloud_archive_until)
       ),
       updated_at = EXCLUDED.updated_at
     RETURNING *`,
    [
      params.userId,
      params.source,
      params.status,
      params.billingInterval ?? null,
      Boolean(params.cancelAtPeriodEnd),
      params.stripeCustomerId ?? null,
      params.stripeSubscriptionId ?? null,
      params.appleOriginalTransactionId ?? null,
      params.currentPeriodEnd ? params.currentPeriodEnd.toISOString() : null,
      cloudArchiveUntil ? cloudArchiveUntil.toISOString() : null,
      now.toISOString(),
      revokePermanentPro ? false : Boolean(params.proUnlockedPermanently),
      revokePermanentPro ? null : (params.stripeProPaymentIntentId ?? null),
      revokePermanentPro,
      revokePermanentPro ? null : (params.appleProOriginalTransactionId ?? null)
    ]
  );

  return res.rows[0];
}

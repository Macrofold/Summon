import type { QueryExecutor } from '../db/pool';
import { Errors } from '../http/errors';
import {
  SYNC_QUOTAS,
  toIsoWholeSecond,
  type EntitlementRow,
  type EntitlementSource,
  type EntitlementStatus,
  type PlanTier,
  type UserRow
} from '../types';

export interface ResolvedEntitlement {
  plan: PlanTier;
  source: EntitlementSource;
  status: EntitlementStatus;
  proUnlockedPermanently: boolean;
  hasLocalPro: boolean;
  hasCloudSync: boolean;
  hasStripeCustomer: boolean;
  isProOrTrial: boolean;
  isSyncAllowed: boolean;
  isCloudExportAllowed: boolean;
  trialStartedAt: string | null;
  trialEndsAt: string | null;
  currentPeriodEnd: string | null;
  cloudArchiveUntil: string | null;
}

const DAY_MS = 24 * 60 * 60 * 1000;

function toDateOrNull(val: Date | string | null | undefined): Date | null {
  if (!val) return null;
  return val instanceof Date ? val : new Date(val);
}

/**
 * Automatically activates the 14-day Pro free trial on a user's first verified API session
 * (when `users.trial_started_at IS NULL` and no paid subscription is already active).
 */
export async function ensureInitialTrialIfEligible(
  db: QueryExecutor,
  user: UserRow,
  now: Date = new Date()
): Promise<{ user: UserRow; entitlement: EntitlementRow }> {
  const entRes = await db.query<EntitlementRow>(
    `/* query:entitlements.findByUserId */
     SELECT * FROM entitlements WHERE user_id = $1`,
    [user.id]
  );

  let entitlement = entRes.rows[0];
  if (!entitlement) {
    const inserted = await db.query<EntitlementRow>(
      `/* query:entitlements.insertDefault */
       INSERT INTO entitlements (user_id, plan, source, status, updated_at)
       VALUES ($1, 'basic', 'none', 'inactive', $2)
       ON CONFLICT (user_id) DO UPDATE SET updated_at = entitlements.updated_at
       RETURNING *`,
      [user.id, now.toISOString()]
    );
    entitlement = inserted.rows[0];
  }

  let updatedUser = user;
  if (user.email_verified && !user.trial_started_at) {
    const trialEndsAt = new Date(now.getTime() + SYNC_QUOTAS.TRIAL_DAYS * DAY_MS);
    const userRes = await db.query<UserRow>(
      `/* query:users.startTrial */
       UPDATE users
       SET trial_started_at = $2, trial_ends_at = $3, updated_at = $2
       WHERE id = $1 AND trial_started_at IS NULL
       RETURNING *`,
      [user.id, now.toISOString(), trialEndsAt.toISOString()]
    );
    if (userRes.rows[0]) {
      updatedUser = userRes.rows[0];
    }

    if (entitlement.status === 'inactive' && !entitlement.current_period_end) {
      const cloudArchiveUntil = new Date(
        trialEndsAt.getTime() + SYNC_QUOTAS.LAPSE_ARCHIVE_DAYS * DAY_MS
      );
      const trialEntRes = await db.query<EntitlementRow>(
        `/* query:entitlements.activateTrial */
         UPDATE entitlements
         SET plan = 'pro',
             source = 'trial',
             status = 'active',
             current_period_end = $2,
             cloud_archive_until = $3,
             updated_at = $4
         WHERE user_id = $1
         RETURNING *`,
        [user.id, trialEndsAt.toISOString(), cloudArchiveUntil.toISOString(), now.toISOString()]
      );
      if (trialEntRes.rows[0]) {
        entitlement = trialEntRes.rows[0];
      }
    }
  }

  return { user: updatedUser, entitlement };
}

/**
 * Computes the effective entitlement from the authoritative `entitlements` + `users` rows,
 * transitioning expired trials/subscriptions cleanly into the 90-day read-only cloud archive window.
 */
export function computeResolvedEntitlement(
  user: UserRow,
  row: EntitlementRow | undefined,
  now: Date = new Date()
): ResolvedEntitlement {
  const trialStart = toDateOrNull(user.trial_started_at);
  const trialEnd = toDateOrNull(user.trial_ends_at);
  const periodEnd = toDateOrNull(row?.current_period_end);
  const archiveUntil = toDateOrNull(row?.cloud_archive_until);

  const proUnlockedPermanently = Boolean(row?.pro_unlocked_permanently);
  const hasStripeCustomer = Boolean(row?.stripe_customer_id);

  if (!row || (row.source === 'none' && !proUnlockedPermanently)) {
    return {
      plan: proUnlockedPermanently ? 'pro' : 'basic',
      source: 'none',
      status: 'inactive',
      proUnlockedPermanently,
      hasLocalPro: proUnlockedPermanently,
      hasCloudSync: false,
      hasStripeCustomer,
      isProOrTrial: proUnlockedPermanently,
      isSyncAllowed: false,
      isCloudExportAllowed: archiveUntil !== null && archiveUntil.getTime() > now.getTime(),
      trialStartedAt: trialStart ? toIsoWholeSecond(trialStart) : null,
      trialEndsAt: trialEnd ? toIsoWholeSecond(trialEnd) : null,
      currentPeriodEnd: null,
      cloudArchiveUntil: archiveUntil ? toIsoWholeSecond(archiveUntil) : null
    };
  }

  const isPeriodExpired = periodEnd !== null && periodEnd.getTime() <= now.getTime();
  let effectivePlan: PlanTier = row.plan;
  let effectiveStatus: EntitlementStatus = row.status;
  let effectiveArchiveUntil = archiveUntil;

  if (
    (effectiveStatus === 'active' || effectiveStatus === 'grace_period') &&
    isPeriodExpired
  ) {
    effectivePlan = 'basic';
    effectiveStatus = 'lapsed';
    if (!effectiveArchiveUntil && periodEnd) {
      effectiveArchiveUntil = new Date(
        periodEnd.getTime() + SYNC_QUOTAS.LAPSE_ARCHIVE_DAYS * DAY_MS
      );
    }
  }

  // Orthogonal entitlements (`EXP11`):
  // - `hasCloudSync`: active/grace-period $3.99/mo subscription or active 14-day trial
  // - `hasLocalPro`: permanent $29 one-time Pro unlock OR active Cloud Sync / trial
  const hasCloudSync =
    effectivePlan === 'pro' &&
    (effectiveStatus === 'active' || effectiveStatus === 'grace_period');
  const hasLocalPro = proUnlockedPermanently || hasCloudSync;

  const isInArchiveWindow =
    effectiveArchiveUntil !== null && effectiveArchiveUntil.getTime() > now.getTime();

  return {
    plan: hasLocalPro ? 'pro' : 'basic',
    source: row.source,
    status: effectiveStatus,
    proUnlockedPermanently,
    hasLocalPro,
    hasCloudSync,
    hasStripeCustomer,
    isProOrTrial: hasLocalPro,
    isSyncAllowed: hasCloudSync && user.email_verified,
    isCloudExportAllowed: hasCloudSync || isInArchiveWindow,
    trialStartedAt: trialStart ? toIsoWholeSecond(trialStart) : null,
    trialEndsAt: trialEnd ? toIsoWholeSecond(trialEnd) : null,
    currentPeriodEnd: periodEnd ? toIsoWholeSecond(periodEnd) : null,
    cloudArchiveUntil: effectiveArchiveUntil ? toIsoWholeSecond(effectiveArchiveUntil) : null
  };
}

export async function loadResolvedEntitlement(
  db: QueryExecutor,
  userId: string,
  now: Date = new Date()
): Promise<{ user: UserRow; row: EntitlementRow | undefined; resolved: ResolvedEntitlement }> {
  const userRes = await db.query<UserRow>(
    `/* query:users.findById */
     SELECT * FROM users WHERE id = $1`,
    [userId]
  );
  const user = userRes.rows[0];
  if (!user) {
    throw Errors.unauthorized('USER_NOT_FOUND', 'Account does not exist.');
  }
  const entRes = await db.query<EntitlementRow>(
    `/* query:entitlements.findByUserId */
     SELECT * FROM entitlements WHERE user_id = $1`,
    [userId]
  );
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
    throw Errors.proRequired('Upgrade to Cloud Sync to sync changes.');
  }
  return resolved;
}

export async function upsertBillingEntitlement(
  db: QueryExecutor,
  params: {
    userId: string;
    plan: PlanTier;
    source: EntitlementSource;
    status: EntitlementStatus;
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
    const anchor = params.currentPeriodEnd && params.currentPeriodEnd > now ? params.currentPeriodEnd : now;
    cloudArchiveUntil = new Date(anchor.getTime() + SYNC_QUOTAS.LAPSE_ARCHIVE_DAYS * DAY_MS);
  } else if ((params.status === 'active' || params.status === 'grace_period') && params.currentPeriodEnd) {
    cloudArchiveUntil = new Date(
      params.currentPeriodEnd.getTime() + SYNC_QUOTAS.LAPSE_ARCHIVE_DAYS * DAY_MS
    );
  }

  const revokePermanentPro = Boolean(params.revokePermanentPro);
  const res = await db.query<EntitlementRow>(
    `/* query:entitlements.upsertBilling */
     INSERT INTO entitlements (
       user_id, plan, source, status,
       stripe_customer_id, stripe_subscription_id, apple_original_transaction_id,
       current_period_end, cloud_archive_until, updated_at,
       pro_unlocked_permanently, stripe_pro_payment_intent_id, apple_pro_original_transaction_id
     )
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $14)
     ON CONFLICT (user_id) DO UPDATE SET
       plan = EXCLUDED.plan,
       source = EXCLUDED.source,
       status = EXCLUDED.status,
       pro_unlocked_permanently = CASE
         WHEN $13 THEN FALSE
         ELSE (entitlements.pro_unlocked_permanently OR EXCLUDED.pro_unlocked_permanently)
       END,
       stripe_customer_id = COALESCE(EXCLUDED.stripe_customer_id, entitlements.stripe_customer_id),
       stripe_subscription_id = COALESCE(EXCLUDED.stripe_subscription_id, entitlements.stripe_subscription_id),
       stripe_pro_payment_intent_id = CASE
         WHEN $13 THEN NULL
         ELSE COALESCE(EXCLUDED.stripe_pro_payment_intent_id, entitlements.stripe_pro_payment_intent_id)
       END,
       apple_original_transaction_id = COALESCE(EXCLUDED.apple_original_transaction_id, entitlements.apple_original_transaction_id),
       apple_pro_original_transaction_id = CASE
         WHEN $13 THEN NULL
         ELSE COALESCE(EXCLUDED.apple_pro_original_transaction_id, entitlements.apple_pro_original_transaction_id)
       END,
       current_period_end = EXCLUDED.current_period_end,
       cloud_archive_until = COALESCE(EXCLUDED.cloud_archive_until, entitlements.cloud_archive_until),
       updated_at = EXCLUDED.updated_at
     RETURNING *`,
    [
      params.userId,
      params.plan,
      params.source,
      params.status,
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

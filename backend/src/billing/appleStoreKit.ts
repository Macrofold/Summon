import type {
  JWSTransactionDecodedPayload,
  ResponseBodyV2DecodedPayload,
  SignedDataVerifier
} from '@apple/app-store-server-library';
import type { DbPool } from '../db/pool';
import { Errors } from '../http/errors';
import {
  computeResolvedEntitlement,
  loadResolvedEntitlement,
  upsertBillingEntitlement,
  type ResolvedEntitlement
} from './entitlements';
import {
  isValidUuid,
  normalizeUuid,
  type AuthenticatedContext,
  type BillingInterval,
  type EntitlementRow,
  type EntitlementStatus,
  type UserRow
} from '../types';

export interface AppleBillingVerifier {
  verifyTransaction(signedTransactionInfo: string): Promise<JWSTransactionDecodedPayload>;
  verifyNotification(signedPayload: string): Promise<ResponseBodyV2DecodedPayload>;
}

/**
 * Production StoreKit 2 JWS verifier backed by `@apple/app-store-server-library` (`SignedDataVerifier`).
 * Constructed lazily on first Apple IAP call so cold Worker boots skip certificate setup until needed.
 */
export class StoreKitSignedDataVerifier implements AppleBillingVerifier {
  private readonly params: {
    appleRootCAs: Buffer[];
    enableOnlineChecks?: boolean;
    environment: 'PRODUCTION' | 'SANDBOX';
    bundleId: string;
    appAppleId?: number;
  };
  private verifier: SignedDataVerifier | null = null;

  constructor(params: {
    appleRootCAs: Buffer[];
    enableOnlineChecks?: boolean;
    environment: 'PRODUCTION' | 'SANDBOX';
    bundleId: string;
    appAppleId?: number;
  }) {
    this.params = params;
  }

  private async getVerifier(): Promise<SignedDataVerifier> {
    if (!this.verifier) {
      if (this.params.appleRootCAs.length === 0) {
        throw new Error('APPLE_STOREKIT_CONFIG_JSON root CAs are not configured.');
      }
      // Load dynamically inside a request handler because `@apple/app-store-server-library`
      // pulls in `jsrsasign`, which seeds randomness at module evaluation time and triggers
      // Cloudflare Workers global-scope validation error 10021 if imported statically.
      const { Environment, SignedDataVerifier: AppleSignedDataVerifier } = await import(
        '@apple/app-store-server-library'
      );
      const env =
        this.params.environment === 'PRODUCTION' ? Environment.PRODUCTION : Environment.SANDBOX;
      this.verifier = new AppleSignedDataVerifier(
        this.params.appleRootCAs,
        this.params.enableOnlineChecks ?? true,
        env,
        this.params.bundleId,
        this.params.appAppleId
      );
    }
    return this.verifier;
  }

  async verifyTransaction(signedTransactionInfo: string): Promise<JWSTransactionDecodedPayload> {
    const verifier = await this.getVerifier();
    return verifier.verifyAndDecodeTransaction(signedTransactionInfo);
  }

  async verifyNotification(signedPayload: string): Promise<ResponseBodyV2DecodedPayload> {
    const verifier = await this.getVerifier();
    return verifier.verifyAndDecodeNotification(signedPayload);
  }
}

const APPLE_PRO_LIFETIME_PRODUCT_IDS = new Set(['com.summon.pro.lifetime']);
const APPLE_CLOUD_SYNC_PRODUCT_IDS = new Set([
  'com.summon.pro.monthly',
  'com.summon.pro.annual',
  'com.summon.cloudsync.monthly',
  'com.summon.cloudsync.annual'
]);

function classifyAppleProductId(productId: string | undefined): 'pro_lifetime' | 'cloud_sync' {
  if (!productId) {
    return 'cloud_sync';
  }
  if (APPLE_PRO_LIFETIME_PRODUCT_IDS.has(productId)) {
    return 'pro_lifetime';
  }
  if (APPLE_CLOUD_SYNC_PRODUCT_IDS.has(productId)) {
    return 'cloud_sync';
  }
  throw Errors.badRequest('UNSUPPORTED_PRODUCT_ID', `Unsupported App Store productId "${productId}".`);
}

function deriveAppleEntitlementState(
  tx: JWSTransactionDecodedPayload,
  notificationType: string | undefined,
  now: Date
): { status: EntitlementStatus; billingInterval: BillingInterval | null; currentPeriodEnd: Date | null } {
  const expiresDate = typeof tx.expiresDate === 'number' ? new Date(tx.expiresDate) : null;
  const productId = (tx.productId ?? '').toLowerCase();
  const billingInterval: BillingInterval | null = productId.includes('annual')
    ? 'annual'
    : productId.includes('month')
      ? 'monthly'
      : null;
  const isRevoked =
    typeof tx.revocationDate === 'number' ||
    notificationType === 'REVOKE' ||
    notificationType === 'REFUND';

  if (isRevoked) {
    return { status: 'lapsed', billingInterval, currentPeriodEnd: expiresDate ?? now };
  }

  if (notificationType === 'DID_FAIL_TO_RENEW') {
    return { status: 'grace_period', billingInterval, currentPeriodEnd: expiresDate };
  }

  if (notificationType === 'EXPIRED' || notificationType === 'GRACE_PERIOD_EXPIRED') {
    return { status: 'lapsed', billingInterval, currentPeriodEnd: expiresDate ?? now };
  }

  const active = expiresDate === null || expiresDate.getTime() > now.getTime();
  return {
    status: active ? 'active' : 'lapsed',
    billingInterval,
    currentPeriodEnd: expiresDate
  };
}

/**
 * `POST /v1/billing/apple/verify` — Verifies a StoreKit 2 JWS transaction submitted by the macOS
 * Mac App Store build and activates unified `pro` entitlement across all of the user's platforms.
 */
export async function handleAppleVerifyTransaction(params: {
  db: DbPool;
  verifier: AppleBillingVerifier;
  expectedBundleId: string;
  ctx: AuthenticatedContext;
  body: Record<string, unknown>;
  now?: Date;
}): Promise<{ entitlement: ResolvedEntitlement; originalTransactionId: string }> {
  const signedTransactionInfo =
    typeof params.body.signedTransactionInfo === 'string'
      ? params.body.signedTransactionInfo.trim()
      : '';
  if (!signedTransactionInfo) {
    throw Errors.badRequest('INVALID_JWS', 'signedTransactionInfo is required.');
  }

  let decoded: JWSTransactionDecodedPayload;
  try {
    decoded = await params.verifier.verifyTransaction(signedTransactionInfo);
  } catch {
    throw Errors.badRequest('INVALID_APPLE_JWS', 'StoreKit 2 transaction signature could not be verified.');
  }

  if (decoded.bundleId && decoded.bundleId !== params.expectedBundleId) {
    throw Errors.badRequest('BUNDLE_ID_MISMATCH', 'Transaction bundleId does not match Summon.');
  }

  if (
    decoded.appAccountToken &&
    decoded.appAccountToken.toUpperCase() !== params.ctx.userId.toUpperCase()
  ) {
    throw Errors.forbidden('ACCOUNT_TOKEN_MISMATCH', 'Transaction belongs to a different Summon account.');
  }

  const originalTransactionId = decoded.originalTransactionId;
  if (!originalTransactionId) {
    throw Errors.badRequest('MISSING_TRANSACTION_ID', 'Transaction is missing originalTransactionId.');
  }

  // Prevent cross-account receipt replay across both Cloud Sync subscriptions and one-time Pro receipts.
  const boundRes = await params.db.query<EntitlementRow>(
    `/* query:entitlements.findByAppleOriginalTxId */
     SELECT * FROM entitlements
     WHERE apple_original_transaction_id = $1 OR apple_pro_original_transaction_id = $1`,
    [originalTransactionId]
  );
  const bound = boundRes.rows[0];
  if (bound && bound.user_id.toUpperCase() !== params.ctx.userId.toUpperCase()) {
    throw Errors.conflict(
      'TRANSACTION_ALREADY_LINKED',
      'This App Store purchase is already linked to another Summon account.'
    );
  }

  const now = params.now ?? new Date();
  const productKind = classifyAppleProductId(decoded.productId);
  const state = deriveAppleEntitlementState(decoded, undefined, now);

  let row: EntitlementRow;
  if (productKind === 'pro_lifetime') {
    const existingRes = await params.db.query<EntitlementRow>(
      `/* query:entitlements.findByUserId */
       SELECT * FROM entitlements WHERE user_id = $1`,
      [params.ctx.userId]
    );
    const existing = existingRes.rows[0];
    const isRevoked = typeof decoded.revocationDate === 'number';
    row = await upsertBillingEntitlement(params.db, {
      userId: params.ctx.userId,
      source: existing?.source && existing.source !== 'none' ? existing.source : 'apple_iap',
      status: existing?.status ?? 'inactive',
      billingInterval: existing?.billing_interval ?? null,
      cancelAtPeriodEnd: Boolean(existing?.cancel_at_period_end),
      proUnlockedPermanently: !isRevoked,
      revokePermanentPro: isRevoked,
      appleProOriginalTransactionId: originalTransactionId,
      currentPeriodEnd: existing?.current_period_end ? new Date(existing.current_period_end) : null,
      now
    });
  } else {
    row = await upsertBillingEntitlement(params.db, {
      userId: params.ctx.userId,
      source: 'apple_iap',
      status: state.status,
      billingInterval: state.billingInterval,
      appleOriginalTransactionId: originalTransactionId,
      currentPeriodEnd: state.currentPeriodEnd,
      now
    });
  }

  const { user } = await loadResolvedEntitlement(params.db, params.ctx.userId, now);
  return {
    entitlement: computeResolvedEntitlement(user, row, now),
    originalTransactionId
  };
}

/**
 * `POST /v1/billing/webhooks/apple` — Processes Apple App Store Server Notifications V2 JWS webhooks.
 */
export async function handleAppleWebhook(params: {
  db: DbPool;
  verifier: AppleBillingVerifier;
  expectedBundleId: string;
  body: Record<string, unknown>;
  now?: Date;
}): Promise<{ received: true; updatedUserId: string | null }> {
  const signedPayload =
    typeof params.body.signedPayload === 'string' ? params.body.signedPayload.trim() : '';
  if (!signedPayload) {
    throw Errors.badRequest('INVALID_WEBHOOK', 'signedPayload is required.');
  }

  let notification: ResponseBodyV2DecodedPayload;
  try {
    notification = await params.verifier.verifyNotification(signedPayload);
  } catch {
    throw Errors.badRequest('INVALID_APPLE_SIGNATURE', 'Invalid Apple Server Notification V2 JWS.');
  }

  const signedTx = notification.data?.signedTransactionInfo;
  if (!signedTx) {
    return { received: true, updatedUserId: null };
  }

  let tx: JWSTransactionDecodedPayload;
  try {
    tx = await params.verifier.verifyTransaction(signedTx);
  } catch {
    throw Errors.badRequest('INVALID_APPLE_JWS', 'Invalid signedTransactionInfo inside Apple notification.');
  }
  if (tx.bundleId && tx.bundleId !== params.expectedBundleId) {
    throw Errors.badRequest('BUNDLE_ID_MISMATCH', 'Notification bundleId does not match Summon.');
  }

  const originalTransactionId = tx.originalTransactionId;
  let userId: string | null =
    tx.appAccountToken && isValidUuid(tx.appAccountToken)
      ? normalizeUuid(tx.appAccountToken)
      : null;

  if (!userId && originalTransactionId) {
    const existing = await params.db.query<EntitlementRow>(
      `/* query:entitlements.findByAppleOriginalTxId */
       SELECT * FROM entitlements
       WHERE apple_original_transaction_id = $1 OR apple_pro_original_transaction_id = $1`,
      [originalTransactionId]
    );
    userId = existing.rows[0]?.user_id ?? null;
  }

  if (!userId || !originalTransactionId) {
    return { received: true, updatedUserId: null };
  }

  // Verify the account still exists (e.g., deleted accounts ignore stale Apple webhooks cleanly with 200 OK).
  const userCheck = await params.db.query<UserRow>(
    `/* query:users.findById */
     SELECT * FROM users WHERE id = $1`,
    [userId]
  );
  if (!userCheck.rows[0]) {
    return { received: true, updatedUserId: null };
  }

  const now = params.now ?? new Date();
  const productKind = classifyAppleProductId(tx.productId);
  const notificationType = notification.notificationType ? String(notification.notificationType) : undefined;
  const state = deriveAppleEntitlementState(tx, notificationType, now);

  const existingRes = await params.db.query<EntitlementRow>(
    `/* query:entitlements.findByUserId */
     SELECT * FROM entitlements WHERE user_id = $1`,
    [userId]
  );
  const existing = existingRes.rows[0];

  if (productKind === 'pro_lifetime') {
    const isRevoked =
      typeof tx.revocationDate === 'number' ||
      notificationType === 'REVOKE' ||
      notificationType === 'REFUND';
    await upsertBillingEntitlement(params.db, {
      userId,
      source: existing?.source && existing.source !== 'none' ? existing.source : 'apple_iap',
      status: existing?.status ?? 'inactive',
      billingInterval: existing?.billing_interval ?? null,
      cancelAtPeriodEnd: Boolean(existing?.cancel_at_period_end),
      proUnlockedPermanently: !isRevoked,
      revokePermanentPro: isRevoked,
      appleProOriginalTransactionId: originalTransactionId,
      currentPeriodEnd: existing?.current_period_end ? new Date(existing.current_period_end) : null,
      now
    });
  } else {
    // Do not let a delayed/lapsed Apple webhook clobber an active Stripe Cloud Sync subscription.
    if (
      state.status !== 'active' &&
      existing?.source === 'stripe' &&
      (existing.status === 'active' || existing.status === 'grace_period')
    ) {
      return { received: true, updatedUserId: null };
    }
    await upsertBillingEntitlement(params.db, {
      userId,
      source: 'apple_iap',
      status: state.status,
      billingInterval: state.billingInterval,
      appleOriginalTransactionId: originalTransactionId,
      currentPeriodEnd: state.currentPeriodEnd,
      now
    });
  }

  return { received: true, updatedUserId: userId };
}

import {
  Environment,
  SignedDataVerifier,
  type JWSTransactionDecodedPayload,
  type ResponseBodyV2DecodedPayload
} from '@apple/app-store-server-library';
import type { DbPool } from '../db/pool';
import { Errors } from '../http/errors';
import {
  computeResolvedEntitlement,
  loadResolvedEntitlement,
  upsertBillingEntitlement,
  type ResolvedEntitlement
} from './entitlements';
import type { AuthenticatedContext, EntitlementRow, EntitlementStatus, PlanTier } from '../types';

export interface AppleBillingVerifier {
  verifyTransaction(signedTransactionInfo: string): Promise<JWSTransactionDecodedPayload>;
  verifyNotification(signedPayload: string): Promise<ResponseBodyV2DecodedPayload>;
}

/**
 * Production StoreKit 2 JWS verifier backed by `@apple/app-store-server-library` (`SignedDataVerifier`).
 */
export class StoreKitSignedDataVerifier implements AppleBillingVerifier {
  private readonly verifier: SignedDataVerifier;

  constructor(params: {
    appleRootCAs: Buffer[];
    enableOnlineChecks?: boolean;
    environment: 'PRODUCTION' | 'SANDBOX';
    bundleId: string;
    appAppleId?: number;
  }) {
    const env =
      params.environment === 'PRODUCTION' ? Environment.PRODUCTION : Environment.SANDBOX;
    this.verifier = new SignedDataVerifier(
      params.appleRootCAs,
      params.enableOnlineChecks ?? true,
      env,
      params.bundleId,
      params.appAppleId
    );
  }

  async verifyTransaction(signedTransactionInfo: string): Promise<JWSTransactionDecodedPayload> {
    return this.verifier.verifyAndDecodeTransaction(signedTransactionInfo);
  }

  async verifyNotification(signedPayload: string): Promise<ResponseBodyV2DecodedPayload> {
    return this.verifier.verifyAndDecodeNotification(signedPayload);
  }
}

function deriveAppleEntitlementState(
  tx: JWSTransactionDecodedPayload,
  notificationType: string | undefined,
  now: Date
): { plan: PlanTier; status: EntitlementStatus; currentPeriodEnd: Date | null } {
  const expiresDate = typeof tx.expiresDate === 'number' ? new Date(tx.expiresDate) : null;
  const isRevoked =
    typeof tx.revocationDate === 'number' ||
    notificationType === 'REVOKE' ||
    notificationType === 'REFUND';

  if (isRevoked) {
    return { plan: 'basic', status: 'lapsed', currentPeriodEnd: expiresDate ?? now };
  }

  if (notificationType === 'DID_FAIL_TO_RENEW') {
    return { plan: 'pro', status: 'grace_period', currentPeriodEnd: expiresDate };
  }

  if (notificationType === 'EXPIRED' || notificationType === 'GRACE_PERIOD_EXPIRED') {
    return { plan: 'basic', status: 'lapsed', currentPeriodEnd: expiresDate ?? now };
  }

  const active = expiresDate === null || expiresDate.getTime() > now.getTime();
  return {
    plan: active ? 'pro' : 'basic',
    status: active ? 'active' : 'lapsed',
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

  // Prevent cross-account receipt replay when an Apple transaction is already bound to another active Summon account.
  const boundRes = await params.db.query<EntitlementRow>(
    `/* query:entitlements.findByAppleOriginalTxId */
     SELECT * FROM entitlements WHERE apple_original_transaction_id = $1`,
    [originalTransactionId]
  );
  const bound = boundRes.rows[0];
  if (bound && bound.user_id.toUpperCase() !== params.ctx.userId.toUpperCase()) {
    throw Errors.conflict(
      'TRANSACTION_ALREADY_LINKED',
      'This App Store subscription is already linked to another Summon account.'
    );
  }

  const now = params.now ?? new Date();
  const state = deriveAppleEntitlementState(decoded, undefined, now);

  const row = await upsertBillingEntitlement(params.db, {
    userId: params.ctx.userId,
    plan: state.plan,
    source: 'apple_iap',
    status: state.status,
    appleOriginalTransactionId: originalTransactionId,
    currentPeriodEnd: state.currentPeriodEnd,
    now
  });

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
  let userId: string | null = tx.appAccountToken ? tx.appAccountToken.toUpperCase() : null;

  if (!userId && originalTransactionId) {
    const existing = await params.db.query<EntitlementRow>(
      `/* query:entitlements.findByAppleOriginalTxId */
       SELECT * FROM entitlements WHERE apple_original_transaction_id = $1`,
      [originalTransactionId]
    );
    userId = existing.rows[0]?.user_id ?? null;
  }

  if (!userId || !originalTransactionId) {
    return { received: true, updatedUserId: null };
  }

  const now = params.now ?? new Date();
  const state = deriveAppleEntitlementState(
    tx,
    notification.notificationType ? String(notification.notificationType) : undefined,
    now
  );

  await upsertBillingEntitlement(params.db, {
    userId,
    plan: state.plan,
    source: 'apple_iap',
    status: state.status,
    appleOriginalTransactionId: originalTransactionId,
    currentPeriodEnd: state.currentPeriodEnd,
    now
  });

  return { received: true, updatedUserId: userId };
}

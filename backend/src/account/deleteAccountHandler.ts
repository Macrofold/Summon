import type { Auth0ManagementService } from '../auth/auth0Management';
import { assertFreshAuth } from '../auth/jwtVerifier';
import type { StripeGateway } from '../billing/stripeBilling';
import type { BackendConfig } from '../config';
import type { DbPool } from '../db/pool';
import { Errors } from '../http/errors';
import type { ObjectStorageService } from '../sync/assetsHandler';
import type { AuthIdentityRow, AuthenticatedContext, EntitlementRow } from '../types';

export interface EmailNotificationService {
  sendAccountDeletedConfirmation(toEmail: string, displayName: string): Promise<void>;
}

/**
 * Sends transactional account confirmation emails via Resend's HTTP API (`no-reply@getsummon.app`).
 */
export class ResendEmailNotificationService implements EmailNotificationService {
  private readonly apiKey: string | undefined;
  private readonly fromAddress: string;
  private readonly fetchImpl: typeof fetch;

  constructor(config: BackendConfig, fetchImpl: typeof fetch = fetch) {
    this.apiKey = config.resendApiKey;
    this.fromAddress = config.emailFrom;
    this.fetchImpl = fetchImpl;
  }

  async sendAccountDeletedConfirmation(toEmail: string, displayName: string): Promise<void> {
    if (!this.apiKey) {
      throw new Error('RESEND_API_KEY is not configured.');
    }
    const greeting = displayName ? `Hi ${displayName},` : 'Hello,';
    const text = [
      greeting,
      '',
      'Your Summon account and all cloud-synced workspaces, cards, custom themes, label images, and version history have been permanently deleted.',
      '',
      'Any active Summon Cloud Sync Stripe subscription has been canceled, and any permanent Summon Pro license attached to this account has been closed.',
      '',
      'If you subscribed through the Mac App Store, please make sure to cancel your subscription in Apple Account Settings if you have not already done so.',
      '',
      '— The Summon Team'
    ].join('\n');

    const res = await this.fetchImpl('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${this.apiKey}`,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        from: this.fromAddress,
        to: [toEmail],
        subject: 'Your Summon account has been permanently deleted',
        text
      })
    });
    if (!res.ok) {
      throw new Error(`Resend email delivery failed with status ${res.status}.`);
    }
  }
}

export interface DeleteAccountResult {
  deleted: true;
  purgedS3Objects: number;
  canceledStripeSubscription: boolean;
  revokedAppleToken: boolean;
  revokedGoogleToken: boolean;
  deletedAuth0Users: number;
  confirmationEmailSent: boolean;
}

/**
 * `DELETE /v1/account` — Permanent Account Deletion (Apple Guideline 5.1.1(v)).
 * Requires fresh re-authentication (`auth_time <= 5 min`) and `{ confirm: "DELETE" }`.
 * Cancels Stripe Cloud Sync subscriptions, revokes Apple/Google OAuth refresh tokens, purges R2
 * `users/<id>/`, cascades PostgreSQL deletion from `users`, deletes Auth0 users, and emails confirmation.
 */
export async function handleDeleteAccount(params: {
  db: DbPool;
  storage: ObjectStorageService;
  auth0: Auth0ManagementService;
  stripe: StripeGateway;
  email: EmailNotificationService;
  ctx: AuthenticatedContext;
  body: Record<string, unknown>;
  now?: Date;
}): Promise<DeleteAccountResult> {
  const now = params.now ?? new Date();
  assertFreshAuth(params.ctx, now.getTime());

  if (params.body.confirm !== 'DELETE') {
    throw Errors.badRequest(
      'CONFIRMATION_REQUIRED',
      'Permanent account deletion requires { "confirm": "DELETE" }.'
    );
  }

  const userId = params.ctx.userId;
  const [identitiesRes, entRes] = await Promise.all([
    params.db.query<AuthIdentityRow>(
      `/* query:auth_identities.listByUser */
       SELECT * FROM auth_identities WHERE user_id = $1 ORDER BY created_at ASC`,
      [userId]
    ),
    params.db.query<EntitlementRow>(
      `/* query:entitlements.findByUserId */
       SELECT * FROM entitlements WHERE user_id = $1`,
      [userId]
    )
  ]);

  // 1. Cancel any recorded Stripe subscription regardless of cached source/status so retrying/lapsed
  // subscriptions never keep billing after deletion; tolerate already-canceled / 404 responses cleanly.
  let canceledStripeSubscription = false;
  const entRow = entRes.rows[0];
  const stripeSubId = entRow?.stripe_subscription_id;
  if (stripeSubId) {
    try {
      await params.stripe.cancelSubscription(stripeSubId);
      canceledStripeSubscription = true;
    } catch (err) {
      const e = err as { statusCode?: number; code?: string; message?: string };
      const msg = (e?.message ?? '').toLowerCase();
      const isAlreadyGone =
        e?.statusCode === 404 ||
        e?.statusCode === 400 ||
        e?.code === 'resource_missing' ||
        msg.includes('no such subscription') ||
        msg.includes('already canceled');
      if (!isAlreadyGone) {
        throw err;
      }
    }
  }

  // 2. Revoke Sign in with Apple and Google OAuth refresh tokens (Guideline 5.1.1(v)).
  let revokedAppleToken = false;
  let revokedGoogleToken = false;
  const auth0Subs = new Set<string>([params.ctx.providerSub]);

  for (const identity of identitiesRes.rows) {
    auth0Subs.add(identity.provider_sub);
    if (identity.apple_refresh_token_enc) {
      try {
        const decrypted = await params.auth0.decryptToken(identity.apple_refresh_token_enc);
        if (identity.provider === 'apple') {
          await params.auth0.revokeAppleRefreshToken(decrypted);
          revokedAppleToken = true;
        } else if (identity.provider === 'google-oauth2') {
          await params.auth0.revokeGoogleRefreshToken(decrypted);
          revokedGoogleToken = true;
        }
      } catch {
        // An already-expired or remotely revoked IdP refresh token must never block deletion.
      }
    }
  }

  for (const sub of auth0Subs) {
    try {
      const idpTokens = await params.auth0.getUserIdpRefreshTokens(sub);
      if (idpTokens.appleRefreshToken && !revokedAppleToken) {
        await params.auth0.revokeAppleRefreshToken(idpTokens.appleRefreshToken);
        revokedAppleToken = true;
      }
      if (idpTokens.googleRefreshToken && !revokedGoogleToken) {
        await params.auth0.revokeGoogleRefreshToken(idpTokens.googleRefreshToken);
        revokedGoogleToken = true;
      }
    } catch {
      // Best-effort secondary IdP revocation; continue deleting user data and Auth0 profile.
    }
  }

  // 3. Purge all user assets (`users/<userId>/`) and any temporary exports (`exports/<userId>/`) in R2.
  const upperUserId = userId.toUpperCase();
  const [userAssetKeys, tempExportKeys] = await Promise.all([
    params.storage.listKeysByPrefix(`users/${upperUserId}/`),
    params.storage.listKeysByPrefix(`exports/${upperUserId}/`)
  ]);
  const s3Keys = Array.from(new Set([...userAssetKeys, ...tempExportKeys]));
  const purgedS3Objects = s3Keys.length > 0 ? await params.storage.deleteKeys(s3Keys) : 0;

  // 4. Cascade-delete `users` row in PostgreSQL (removes entitlements, devices, workspaces, cards, revisions).
  await params.db.query(
    `/* query:users.deleteById */
     DELETE FROM users WHERE id = $1`,
    [userId]
  );

  // 5. Delete Auth0 user records.
  let deletedAuth0Users = 0;
  for (const sub of auth0Subs) {
    await params.auth0.deleteUser(sub);
    deletedAuth0Users += 1;
  }

  // 6. Send final Resend confirmation email (best-effort after irreversible deletion succeeds).
  let confirmationEmailSent = false;
  if (params.ctx.email) {
    try {
      await params.email.sendAccountDeletedConfirmation(params.ctx.email, params.ctx.displayName);
      confirmationEmailSent = true;
    } catch {
      confirmationEmailSent = false;
    }
  }

  return {
    deleted: true,
    purgedS3Objects,
    canceledStripeSubscription,
    revokedAppleToken,
    revokedGoogleToken,
    deletedAuth0Users,
    confirmationEmailSent
  };
}

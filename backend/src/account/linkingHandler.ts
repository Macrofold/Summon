import * as crypto from 'node:crypto';
import type { Auth0ManagementService } from '../auth/auth0Management';
import { assertFreshAuth, assertVerifiedEmail } from '../auth/jwtVerifier';
import type { DbPool } from '../db/pool';
import { Errors } from '../http/errors';
import { toIsoWholeSecond, type AuthIdentityRow, type AuthenticatedContext } from '../types';

const ALLOWED_PROVIDERS = new Set(['auth0', 'google-oauth2', 'apple']);

/**
 * `POST /v1/account/link-identity` — Explicitly links an additional sign-in method (Google, Apple,
 * or Email/Password) after verifying fresh authentication (`auth_time <= 5 min`) and verified email.
 */
export async function handleLinkIdentity(params: {
  db: DbPool;
  auth0: Auth0ManagementService;
  ctx: AuthenticatedContext;
  body: Record<string, unknown>;
  now?: Date;
}): Promise<{
  identity: { id: string; provider: string; providerSub: string; email: string | null; createdAt: string };
}> {
  const now = params.now ?? new Date();
  assertVerifiedEmail(params.ctx);
  assertFreshAuth(params.ctx, now.getTime());

  const provider = typeof params.body.provider === 'string' ? params.body.provider.trim() : '';
  const providerSub =
    typeof params.body.providerSub === 'string' ? params.body.providerSub.trim() : '';
  const email =
    typeof params.body.email === 'string' && params.body.email.trim()
      ? params.body.email.trim()
      : params.ctx.email;
  const idpRefreshToken =
    typeof params.body.idpRefreshToken === 'string' && params.body.idpRefreshToken.trim()
      ? params.body.idpRefreshToken.trim()
      : null;

  if (!ALLOWED_PROVIDERS.has(provider) || !providerSub) {
    throw Errors.badRequest(
      'INVALID_IDENTITY',
      'provider must be auth0, google-oauth2, or apple, and providerSub is required.'
    );
  }
  if (providerSub.includes('|') && providerSub.slice(0, providerSub.indexOf('|')) !== provider) {
    throw Errors.badRequest(
      'PROVIDER_SUB_MISMATCH',
      'providerSub prefix does not match provider.'
    );
  }

  const existing = await params.db.query<AuthIdentityRow>(
    `/* query:auth_identities.findByProviderSub */
     SELECT * FROM auth_identities WHERE provider = $1 AND provider_sub = $2`,
    [provider, providerSub]
  );
  if (existing.rows[0]) {
    if (existing.rows[0].user_id.toUpperCase() !== params.ctx.userId.toUpperCase()) {
      throw Errors.conflict(
        'IDENTITY_ALREADY_LINKED',
        'That sign-in method is already linked to another Summon account.'
      );
    }
    return {
      identity: {
        id: existing.rows[0].id.toUpperCase(),
        provider: existing.rows[0].provider,
        providerSub: existing.rows[0].provider_sub,
        email: existing.rows[0].email,
        createdAt: toIsoWholeSecond(existing.rows[0].created_at)
      }
    };
  }

  const secondaryUserId = providerSub.includes('|')
    ? providerSub.slice(providerSub.indexOf('|') + 1)
    : providerSub;

  await params.auth0.linkIdentity(params.ctx.providerSub, provider, secondaryUserId);

  let encryptedRefreshToken: string | null = null;
  if (idpRefreshToken) {
    encryptedRefreshToken = await params.auth0.encryptToken(idpRefreshToken);
  }

  const id = crypto.randomUUID().toUpperCase();
  const inserted = await params.db.query<AuthIdentityRow>(
    `/* query:auth_identities.insert */
     INSERT INTO auth_identities (id, user_id, provider, provider_sub, email, apple_refresh_token_enc, created_at)
     VALUES ($1, $2, $3, $4, $5, $6, $7)
     RETURNING *`,
    [id, params.ctx.userId, provider, providerSub, email, encryptedRefreshToken, now.toISOString()]
  );

  const row = inserted.rows[0];
  return {
    identity: {
      id: row.id.toUpperCase(),
      provider: row.provider,
      providerSub: row.provider_sub,
      email: row.email,
      createdAt: toIsoWholeSecond(row.created_at)
    }
  };
}

/**
 * `DELETE /v1/account/identities/:provider/:sub` — Unlinks a sign-in method after fresh re-auth,
 * enforcing the `400 LAST_AUTH_METHOD` guard so a user can never lock themselves out.
 */
export async function handleUnlinkIdentity(params: {
  db: DbPool;
  auth0: Auth0ManagementService;
  ctx: AuthenticatedContext;
  provider: string;
  providerSub: string;
  now?: Date;
}): Promise<{ unlinked: true; provider: string; providerSub: string }> {
  const now = params.now ?? new Date();
  assertVerifiedEmail(params.ctx);
  assertFreshAuth(params.ctx, now.getTime());

  const identitiesRes = await params.db.query<AuthIdentityRow>(
    `/* query:auth_identities.listByUser */
     SELECT * FROM auth_identities WHERE user_id = $1 ORDER BY created_at ASC`,
    [params.ctx.userId]
  );

  const target = identitiesRes.rows.find(
    (i) => i.provider === params.provider && i.provider_sub === params.providerSub
  );
  if (!target) {
    throw Errors.notFound('IDENTITY_NOT_FOUND', 'Linked sign-in method not found.');
  }

  if (identitiesRes.rows.length <= 1) {
    throw Errors.badRequest(
      'LAST_AUTH_METHOD',
      'Add another sign-in method before removing your last remaining sign-in method.'
    );
  }

  const rawProviderId = target.provider_sub.includes('|')
    ? target.provider_sub.slice(target.provider_sub.indexOf('|') + 1)
    : target.provider_sub;

  await params.auth0.unlinkIdentity(params.ctx.providerSub, target.provider, rawProviderId);

  await params.db.query(
    `/* query:auth_identities.deleteById */
     DELETE FROM auth_identities WHERE id = $1 AND user_id = $2`,
    [target.id, params.ctx.userId]
  );

  return {
    unlinked: true,
    provider: target.provider,
    providerSub: target.provider_sub
  };
}

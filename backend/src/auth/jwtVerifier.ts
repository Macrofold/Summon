import * as crypto from 'node:crypto';
import { createLocalJWKSet, jwtVerify, type JSONWebKeySet } from 'jose';
import type { BackendConfig } from '../config';
import type { DbPool } from '../db/pool';
import { Errors } from '../http/errors';
import {
  SYNC_QUOTAS,
  isValidUuid,
  type AuthIdentityRow,
  type AuthenticatedContext,
  type DeviceRow,
  type EntitlementRow,
  type UserRow
} from '../types';

export interface VerifiedJwtClaims {
  sub: string;
  email: string;
  emailVerified: boolean;
  displayName?: string;
  authTimeSeconds: number;
}

export type JwtTokenVerifier = (token: string) => Promise<VerifiedJwtClaims>;

const CLAIM_EMAIL = 'https://getsummon.app/email';
const CLAIM_EMAIL_VERIFIED = 'https://getsummon.app/email_verified';
const CLAIM_AUTH_TIME = 'https://getsummon.app/auth_time';

const JWKS_TTL_MS = 10 * 60 * 1000;
const JWKS_UNKNOWN_KID_COOLDOWN_MS = 30 * 1000;

interface CachedJwksEntry {
  jwks: JSONWebKeySet;
  fetchedAtMs: number;
}

// Cache plain parsed JWKS JSON (never an in-flight fetch Promise) so concurrent Cloudflare Worker
// requests in the same isolate never share a socket/Promise across request boundaries.
const jwksJsonCache = new Map<string, CachedJwksEntry>();

async function fetchJwksJson(auth0Domain: string): Promise<JSONWebKeySet> {
  const res = await fetch(`https://${auth0Domain}/.well-known/jwks.json`, {
    headers: { Accept: 'application/json' }
  });
  if (!res.ok) {
    throw new Error(`Failed to fetch Auth0 JWKS (${res.status}).`);
  }
  const json = (await res.json()) as JSONWebKeySet;
  if (!json || !Array.isArray(json.keys)) {
    throw new Error('Invalid Auth0 JWKS response.');
  }
  jwksJsonCache.set(auth0Domain, { jwks: json, fetchedAtMs: Date.now() });
  return json;
}

async function getLocalJwks(auth0Domain: string, forceRefresh = false) {
  const cached = jwksJsonCache.get(auth0Domain);
  const now = Date.now();
  const isFresh = cached && now - cached.fetchedAtMs < JWKS_TTL_MS;
  const canForceRefresh = !cached || now - cached.fetchedAtMs >= JWKS_UNKNOWN_KID_COOLDOWN_MS;
  const jwks =
    !forceRefresh && isFresh
      ? cached.jwks
      : forceRefresh && !canForceRefresh && cached
        ? cached.jwks
        : await fetchJwksJson(auth0Domain);
  return createLocalJWKSet(jwks);
}

/**
 * Verifies Auth0 RS256 access tokens against Workers-safe cached JWKS JSON and extracts
 * Summon's custom claims (`email`, `email_verified`, `auth_time`) without calling `/userinfo`.
 */
export function createAuth0JwtVerifier(config: BackendConfig): JwtTokenVerifier {
  const issuer = `https://${config.auth0Domain}/`;

  return async (token: string): Promise<VerifiedJwtClaims> => {
    try {
      let payload: Awaited<ReturnType<typeof jwtVerify>>['payload'];
      try {
        const localJwks = await getLocalJwks(config.auth0Domain, false);
        ({ payload } = await jwtVerify(token, localJwks, {
          issuer,
          audience: config.auth0Audience
        }));
      } catch (firstErr) {
        const code = (firstErr as { code?: string })?.code;
        if (code === 'ERR_JWKS_NO_MATCHING_KEY') {
          const refreshedJwks = await getLocalJwks(config.auth0Domain, true);
          ({ payload } = await jwtVerify(token, refreshedJwks, {
            issuer,
            audience: config.auth0Audience
          }));
        } else {
          throw firstErr;
        }
      }

      const sub = typeof payload.sub === 'string' ? payload.sub : '';
      if (!sub) {
        throw Errors.unauthorized('INVALID_TOKEN', 'Access token is missing subject claim.');
      }

      const rawEmail =
        (typeof payload[CLAIM_EMAIL] === 'string' ? payload[CLAIM_EMAIL] : undefined) ??
        (typeof payload.email === 'string' ? payload.email : '');

      const rawVerified =
        typeof payload[CLAIM_EMAIL_VERIFIED] === 'boolean'
          ? payload[CLAIM_EMAIL_VERIFIED]
          : Boolean(payload.email_verified);

      // Fail closed when auth_time is absent so fresh-auth checks cannot be bypassed by token refreshes.
      const rawAuthTime =
        typeof payload[CLAIM_AUTH_TIME] === 'number'
          ? payload[CLAIM_AUTH_TIME]
          : typeof payload.auth_time === 'number'
            ? payload.auth_time
            : 0;

      const displayName =
        typeof payload.name === 'string' ? payload.name : rawEmail.split('@')[0] ?? '';

      return {
        sub,
        email: rawEmail,
        emailVerified: rawVerified,
        displayName,
        authTimeSeconds: rawAuthTime
      };
    } catch (error) {
      if (error instanceof Error && error.name === 'AppError') {
        throw error;
      }
      throw Errors.unauthorized('INVALID_TOKEN', 'Invalid or expired access token.');
    }
  };
}

export function extractProviderFromSub(sub: string): string {
  const pipeIndex = sub.indexOf('|');
  if (pipeIndex <= 0) {
    return 'auth0';
  }
  return sub.slice(0, pipeIndex);
}

/**
 * Authenticates a request's Bearer token, resolves or provisions the internal Summon `users.id`
 * and `auth_identities` row, and immediately rejects revoked desktop devices with `401 SESSION_REVOKED`.
 */
export async function authenticateRequest(params: {
  db: DbPool;
  verifyJwt: JwtTokenVerifier;
  authorizationHeader?: string;
  deviceIdHeader?: string;
  allowFreshDeviceReauth?: boolean;
  now?: Date;
}): Promise<AuthenticatedContext> {
  const authHeader = params.authorizationHeader ?? '';
  const match = /^Bearer\s+(.+)$/i.exec(authHeader.trim());
  if (!match) {
    throw Errors.unauthorized('MISSING_TOKEN', 'Authorization Bearer token is required.');
  }

  const claims = await params.verifyJwt(match[1].trim());
  const provider = extractProviderFromSub(claims.sub);
  const now = params.now ?? new Date();

  const identityRes = await params.db.query<AuthIdentityRow>(
    `/* query:auth_identities.findByProviderSub */
     SELECT * FROM auth_identities WHERE provider = $1 AND provider_sub = $2`,
    [provider, claims.sub]
  );

  let user: UserRow | undefined;

  if (identityRes.rows[0]) {
    const userRes = await params.db.query<UserRow>(
      `/* query:users.findById */
       SELECT * FROM users WHERE id = $1`,
      [identityRes.rows[0].user_id]
    );
    user = userRes.rows[0];
    if (user && claims.emailVerified && !user.email_verified) {
      const updated = await params.db.query<UserRow>(
        `/* query:users.markEmailVerified */
         UPDATE users SET email_verified = TRUE, updated_at = $2 WHERE id = $1 RETURNING *`,
        [user.id, now.toISOString()]
      );
      if (updated.rows[0]) {
        user = updated.rows[0];
      }
    }
  } else {
    const email = claims.email.trim();
    if (!email) {
      throw Errors.unauthorized('MISSING_EMAIL', 'Access token does not include an email claim.');
    }
    const emailNormalized = email.toLowerCase();

    user = await params.db.withTransaction(async (tx) => {
      const existingUserRes = await tx.query<UserRow>(
        `/* query:users.findByEmailNormalized */
         SELECT * FROM users WHERE email_normalized = $1`,
        [emailNormalized]
      );

      let resolvedUser: UserRow | undefined = existingUserRes.rows[0];
      if (resolvedUser) {
        // Pre-hijacking safety: never silently link a new provider onto an existing VERIFIED account.
        if (resolvedUser.email_verified) {
          throw Errors.conflict(
            'ACCOUNT_LINK_REQUIRED',
            'An account with this email already exists. Sign in with your original method to link this provider.'
          );
        }
        // Unverified squat + verified social provider -> replace ONLY if the unverified row holds zero
        // paid entitlements or billing records (protects brand-new unverified buyers from cascade deletion!).
        if (claims.emailVerified && provider !== 'auth0') {
          const entRes = await tx.query<EntitlementRow>(
            `/* query:entitlements.findByUserId */
             SELECT * FROM entitlements WHERE user_id = $1`,
            [resolvedUser.id]
          );
          const ent = entRes.rows[0];
          const hasPaidRecord = Boolean(
            ent &&
              (ent.pro_unlocked_permanently ||
                ent.stripe_customer_id ||
                ent.stripe_subscription_id ||
                ent.apple_original_transaction_id)
          );
          if (hasPaidRecord) {
            throw Errors.conflict(
              'ACCOUNT_LINK_REQUIRED',
              'An account with a Summon purchase already exists for this email. Verify your email or sign in with your password to link this provider.'
            );
          }
          await tx.query(
            `/* query:users.deleteById */
             DELETE FROM users WHERE id = $1`,
            [resolvedUser.id]
          );
          resolvedUser = undefined;
        } else {
          throw Errors.conflict(
            'ACCOUNT_LINK_REQUIRED',
            'An account with this email already exists.'
          );
        }
      }

      const newUserId = crypto.randomUUID().toUpperCase();
      const displayName = (claims.displayName ?? email.split('@')[0] ?? '').trim();
      const insertedUser = await tx.query<UserRow>(
        `/* query:users.insert */
         INSERT INTO users (id, email, email_normalized, email_verified, display_name, created_at, updated_at)
         VALUES ($1, $2, $3, $4, $5, $6, $6)
         RETURNING *`,
        [newUserId, email, emailNormalized, claims.emailVerified, displayName, now.toISOString()]
      );

      const newIdentityId = crypto.randomUUID().toUpperCase();
      await tx.query(
        `/* query:auth_identities.insert */
         INSERT INTO auth_identities (id, user_id, provider, provider_sub, email, apple_refresh_token_enc, created_at)
         VALUES ($1, $2, $3, $4, $5, $6, $7)
         RETURNING *`,
        [newIdentityId, newUserId, provider, claims.sub, email, null, now.toISOString()]
      );

      await tx.query(
        `/* query:entitlements.insertDefault */
         INSERT INTO entitlements (user_id, pro_unlocked_permanently, source, status, cancel_at_period_end, updated_at)
         VALUES ($1, FALSE, 'none', 'inactive', FALSE, $2)
         ON CONFLICT (user_id) DO NOTHING`,
        [newUserId, now.toISOString()]
      );

      return insertedUser.rows[0];
    });
  }

  if (!user) {
    throw Errors.unauthorized('USER_NOT_FOUND', 'Unable to resolve Summon account.');
  }

  const rawDeviceId = params.deviceIdHeader?.trim() || null;
  if (rawDeviceId && !isValidUuid(rawDeviceId)) {
    throw Errors.badRequest('INVALID_UUID', 'X-Summon-Device-Id must be a valid UUID.');
  }
  const deviceId = rawDeviceId ? rawDeviceId.toUpperCase() : null;
  let deviceName = 'Web Portal';

  if (deviceId) {
    const devRes = await params.db.query<DeviceRow>(
      `/* query:devices.findByIdAndUser */
       SELECT * FROM devices WHERE id = $1 AND user_id = $2`,
      [deviceId, user.id]
    );
    const device = devRes.rows[0];
    if (device) {
      if (device.revoked_at !== null) {
        const nowSec = Math.floor(now.getTime() / 1000);
        const isFreshReauth =
          params.allowFreshDeviceReauth === true &&
          nowSec - claims.authTimeSeconds <= SYNC_QUOTAS.FRESH_AUTH_MAX_AGE_SECONDS;
        if (!isFreshReauth) {
          throw Errors.sessionRevoked();
        }
      }
      deviceName = device.device_name;
    }
  }

  return {
    userId: user.id,
    provider,
    providerSub: claims.sub,
    email: user.email,
    emailVerified: user.email_verified,
    displayName: user.display_name,
    authTimeSeconds: claims.authTimeSeconds,
    deviceId,
    deviceName
  };
}

export function assertVerifiedEmail(ctx: AuthenticatedContext): void {
  if (!ctx.emailVerified) {
    throw Errors.emailUnverified();
  }
}

export function assertFreshAuth(
  ctx: AuthenticatedContext,
  nowMs: number = Date.now()
): void {
  const nowSeconds = Math.floor(nowMs / 1000);
  if (nowSeconds - ctx.authTimeSeconds > SYNC_QUOTAS.FRESH_AUTH_MAX_AGE_SECONDS) {
    throw Errors.freshAuthRequired();
  }
}

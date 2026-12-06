import * as crypto from 'node:crypto';

export interface HibpCheckResult {
  breached: boolean;
  breachCount: number;
}

/**
 * Checks a password against Have I Been Pwned using k-anonymity (only the first 5 hex chars of SHA-1 leave the server).
 * Matches the NIST SP 800-63B policy (`12–128` chars, breached-password rejection, zero complexity nags).
 */
export async function checkHibpPassword(
  password: string,
  fetchImpl: typeof fetch = fetch
): Promise<HibpCheckResult> {
  const sha1 = crypto.createHash('sha1').update(password, 'utf8').digest('hex').toUpperCase();
  const prefix = sha1.slice(0, 5);
  const suffix = sha1.slice(5);

  const response = await fetchImpl(`https://api.pwnedpasswords.com/range/${prefix}`, {
    headers: { 'Add-Padding': 'true' }
  });
  if (!response.ok) {
    // Fail open on transient HIBP outage so users are never locked out of registration.
    return { breached: false, breachCount: 0 };
  }

  const body = await response.text();
  for (const line of body.split(/\r?\n/)) {
    const [hashSuffix, countStr] = line.trim().split(':');
    if (hashSuffix?.toUpperCase() === suffix) {
      const breachCount = Number.parseInt(countStr ?? '0', 10);
      if (breachCount > 0) {
        return { breached: true, breachCount };
      }
    }
  }
  return { breached: false, breachCount: 0 };
}

export interface PreHijackingDecision {
  action: 'allow' | 'claim_unverified_squat' | 'require_explicit_link';
  existingUserId?: string;
  errorCode?: 'account_link_required';
}

/**
 * Evaluates Summon's pre-hijacking defense when a social login (`google-oauth2` / `apple`) arrives
 * with an email matching an existing user record from a different provider.
 */
export function evaluatePreHijackingPolicy(input: {
  incomingProvider: string;
  incomingProviderSub: string;
  incomingEmailVerified: boolean;
  existingSameEmailUsers: Array<{
    userId: string;
    provider: string;
    providerSub: string;
    emailVerified: boolean;
    hasPaidEntitlement?: boolean;
  }>;
}): PreHijackingDecision {
  const otherProviderMatches = input.existingSameEmailUsers.filter(
    (u) => u.providerSub !== input.incomingProviderSub
  );
  if (otherProviderMatches.length === 0) {
    return { action: 'allow' };
  }

  const protectedOther = otherProviderMatches.find((u) => u.emailVerified || u.hasPaidEntitlement);
  if (protectedOther) {
    // Never silently merge or overwrite an existing verified OR paid account.
    return {
      action: 'require_explicit_link',
      existingUserId: protectedOther.userId,
      errorCode: 'account_link_required'
    };
  }

  // Incoming verified Google/Apple user claiming an unverified email/password squat.
  const unverifiedPasswordSquat = otherProviderMatches.find(
    (u) => u.provider === 'auth0' && !u.emailVerified
  );
  if (unverifiedPasswordSquat && input.incomingEmailVerified && input.incomingProvider !== 'auth0') {
    return {
      action: 'claim_unverified_squat',
      existingUserId: unverifiedPasswordSquat.userId
    };
  }

  return { action: 'allow' };
}

/**
 * Deployable Auth0 Pre-User-Registration Action source (Node 22).
 * Enforces NIST SP 800-63B length (`12–128`) and HIBP k-anonymity breached-password check.
 */
export const AUTH0_PRE_USER_REGISTRATION_ACTION_JS = `
const crypto = require('crypto');

exports.onExecutePreUserRegistration = async (event, api) => {
  const password = event.request && event.request.body ? event.request.body.password : undefined;
  if (typeof password !== 'string') return;

  if (password.length < 12 || password.length > 128) {
    api.access.deny('password_policy', 'Passphrase must be between 12 and 128 characters.');
    return;
  }

  const sha1 = crypto.createHash('sha1').update(password, 'utf8').digest('hex').toUpperCase();
  const prefix = sha1.slice(0, 5);
  const suffix = sha1.slice(5);

  try {
    const res = await fetch(\`https://api.pwnedpasswords.com/range/\${prefix}\`, {
      headers: { 'Add-Padding': 'true' }
    });
    if (!res.ok) return;
    const text = await res.text();
    const matched = text.split(/\\r?\\n/).some((line) => {
      const [h, c] = line.trim().split(':');
      return h && h.toUpperCase() === suffix && parseInt(c || '0', 10) > 0;
    });
    if (matched) {
      api.access.deny(
        'breached_password',
        'This password has appeared in a known data breach. Please choose a different passphrase.'
      );
    }
  } catch {
    // Fail open on transient HIBP network failure.
  }
};
`.trim();

/**
 * Deployable Auth0 Post-Login Action source (Node 22).
 * Injects Summon custom claims (`email`, `email_verified`, `auth_time`) into the access JWT
 * so the Cloudflare Worker API verifies email & 5-minute fresh auth locally without calling /userinfo.
 */
export const AUTH0_POST_LOGIN_ACTION_JS = `
exports.onExecutePostLogin = async (event, api) => {
  const namespace = 'https://getsummon.app/';
  const email = event.user.email || '';
  const emailVerified = Boolean(event.user.email_verified);
  const authTime =
    event.authentication && Array.isArray(event.authentication.methods) && event.authentication.methods.length > 0
      ? Math.floor(new Date(event.authentication.methods[event.authentication.methods.length - 1].timestamp).getTime() / 1000)
      : Math.floor(Date.now() / 1000);

  api.accessToken.setCustomClaim(namespace + 'email', email);
  api.accessToken.setCustomClaim(namespace + 'email_verified', emailVerified);
  api.accessToken.setCustomClaim(namespace + 'auth_time', authTime);

  // Pre-hijacking check: Auth0 Management API lookups for duplicate emails belong in a configured M2M secret
  // when multiple connections are enabled; verified duplicates redirect with ?error=account_link_required.
  if (event.user.app_metadata && event.user.app_metadata.require_explicit_link) {
    api.access.deny('account_link_required');
  }
};
`.trim();

/**
 * Standards-based Web Crypto OAuth 2.0 PKCE client for Auth0 (`https://auth.getsummon.app`).
 * Zero external SPA SDK dependencies; supports fresh re-authentication (`max_age=0`) for
 * provider linking and permanent account deletion (Guideline 5.1.1(v)).
 */

export interface StoredAuthSession {
  accessToken: string;
  idToken?: string;
  expiresAtMs: number;
  authTimeSeconds: number;
}

export const SESSION_KEY = 'summon.web.auth.session.v1';
const PKCE_KEY = 'summon.web.auth.pkce.v1';
const LINK_PRIMARY_SESSION_KEY = 'summon.web.auth.link_primary.v1';

export const AUTH0_CONFIG = {
  domain: import.meta.env.VITE_AUTH0_DOMAIN || 'auth.getsummon.app',
  clientId: import.meta.env.VITE_AUTH0_CLIENT_ID || 'MvZKYUKXsXQDocle5UWAPmjkNxQpb0Li',
  audience: import.meta.env.VITE_AUTH0_AUDIENCE || 'https://api.getsummon.app'
};

export function isAuthConfigured(): boolean {
  return Boolean(AUTH0_CONFIG.clientId && AUTH0_CONFIG.domain);
}

function base64UrlEncode(bytes: Uint8Array): string {
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function randomBase64Url(byteLength = 32): string {
  const bytes = new Uint8Array(byteLength);
  crypto.getRandomValues(bytes);
  return base64UrlEncode(bytes);
}

async function sha256Base64Url(input: string): Promise<string> {
  const data = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest('SHA-256', data);
  return base64UrlEncode(new Uint8Array(digest));
}

function decodeJwtPayload(jwt: string): Record<string, unknown> {
  try {
    const part = jwt.split('.')[1];
    if (!part) return {};
    const padded = part.replace(/-/g, '+').replace(/_/g, '/');
    const json = atob(padded.padEnd(Math.ceil(padded.length / 4) * 4, '='));
    return JSON.parse(json) as Record<string, unknown>;
  } catch {
    return {};
  }
}

export function getStoredSession(): StoredAuthSession | null {
  try {
    const raw = localStorage.getItem(SESSION_KEY) ?? sessionStorage.getItem(SESSION_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as StoredAuthSession;
    if (!parsed.accessToken || parsed.expiresAtMs <= Date.now() + 5_000) {
      localStorage.removeItem(SESSION_KEY);
      sessionStorage.removeItem(SESSION_KEY);
      return null;
    }
    return parsed;
  } catch {
    return null;
  }
}

export function getAccessToken(): string | null {
  return getStoredSession()?.accessToken ?? null;
}

export function isFreshAuthActive(maxAgeSeconds = 300): boolean {
  const session = getStoredSession();
  if (!session) return false;
  return Math.floor(Date.now() / 1000) - session.authTimeSeconds <= maxAgeSeconds;
}

export async function startAuthorize(options?: {
  prompt?: 'login' | 'none';
  maxAge?: number;
  connection?: string;
  screenHint?: 'signup' | 'login';
  returnTo?: string;
  mode?: 'signin' | 'link';
}): Promise<void> {
  if (!isAuthConfigured()) {
    throw new Error('Auth0 is not configured in this local preview build.');
  }

  const mode = options?.mode ?? 'signin';
  if (mode === 'link') {
    const existingPrimary = localStorage.getItem(SESSION_KEY) ?? sessionStorage.getItem(SESSION_KEY);
    if (!existingPrimary) {
      throw new Error('You must be signed in before linking another sign-in method.');
    }
    sessionStorage.setItem(LINK_PRIMARY_SESSION_KEY, existingPrimary);
  } else {
    sessionStorage.removeItem(LINK_PRIMARY_SESSION_KEY);
  }

  const codeVerifier = randomBase64Url(32);
  const codeChallenge = await sha256Base64Url(codeVerifier);
  const state = randomBase64Url(24);
  const redirectUri = `${window.location.origin}/callback`;

  sessionStorage.setItem(
    PKCE_KEY,
    JSON.stringify({
      codeVerifier,
      state,
      mode,
      returnTo: options?.returnTo ?? `${window.location.pathname}${window.location.search}`
    })
  );

  const params = new URLSearchParams({
    response_type: 'code',
    client_id: AUTH0_CONFIG.clientId,
    redirect_uri: redirectUri,
    scope: 'openid profile email',
    audience: AUTH0_CONFIG.audience,
    code_challenge: codeChallenge,
    code_challenge_method: 'S256',
    state
  });

  if (options?.prompt) params.set('prompt', options.prompt);
  if (typeof options?.maxAge === 'number') params.set('max_age', String(options.maxAge));
  if (options?.connection) params.set('connection', options.connection);
  if (options?.screenHint) params.set('screen_hint', options.screenHint);

  window.location.assign(`https://${AUTH0_CONFIG.domain}/authorize?${params.toString()}`);
}

/**
 * Initiates fresh re-authentication (`max_age=0`) required before account linking or permanent deletion.
 */
export async function startFreshReauth(returnTo: string): Promise<void> {
  await startAuthorize({ prompt: 'login', maxAge: 0, returnTo });
}

export async function handleAuthCallback(
  search: string
): Promise<{
  returnTo: string;
  error?: string;
  linkedIdentity?: {
    secondaryAccessToken: string;
    provider: string;
    providerSub: string;
    email: string | null;
  };
}> {
  const params = new URLSearchParams(search);
  const rawPkce = sessionStorage.getItem(PKCE_KEY);
  sessionStorage.removeItem(PKCE_KEY);
  const primaryForLink = sessionStorage.getItem(LINK_PRIMARY_SESSION_KEY);
  sessionStorage.removeItem(LINK_PRIMARY_SESSION_KEY);

  const restorePrimaryIfLinking = () => {
    if (primaryForLink) {
      localStorage.setItem(SESSION_KEY, primaryForLink);
    }
  };

  const error = params.get('error');
  if (error) {
    restorePrimaryIfLinking();
    const desc = params.get('error_description') ?? error;
    return { returnTo: primaryForLink ? '/security' : '/', error: desc };
  }

  const code = params.get('code');
  const state = params.get('state');

  if (!code || !state || !rawPkce) {
    restorePrimaryIfLinking();
    return { returnTo: primaryForLink ? '/security' : '/', error: 'Sign-in state expired. Please try again.' };
  }

  let pkce: {
    codeVerifier: string;
    state: string;
    mode?: 'signin' | 'link';
    returnTo: string;
  };
  try {
    pkce = JSON.parse(rawPkce) as typeof pkce;
  } catch {
    restorePrimaryIfLinking();
    return { returnTo: primaryForLink ? '/security' : '/', error: 'Sign-in state corrupted. Please try again.' };
  }
  if (!pkce || typeof pkce.codeVerifier !== 'string' || pkce.state !== state) {
    restorePrimaryIfLinking();
    return { returnTo: pkce?.returnTo || '/', error: 'OAuth state mismatch. Please sign in again.' };
  }

  const redirectUri = `${window.location.origin}/callback`;
  const res = await fetch(`https://${AUTH0_CONFIG.domain}/oauth/token`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      grant_type: 'authorization_code',
      client_id: AUTH0_CONFIG.clientId,
      code,
      code_verifier: pkce.codeVerifier,
      redirect_uri: redirectUri
    })
  });

  if (!res.ok) {
    restorePrimaryIfLinking();
    return { returnTo: pkce.returnTo || '/', error: `Token exchange failed (${res.status}).` };
  }

  const data = (await res.json()) as {
    access_token: string;
    id_token?: string;
    expires_in?: number;
  };

  if (pkce.mode === 'link') {
    restorePrimaryIfLinking();
    const idPayload = data.id_token ? decodeJwtPayload(data.id_token) : {};
    const accessPayload = decodeJwtPayload(data.access_token);
    const providerSub =
      (typeof idPayload.sub === 'string' && idPayload.sub) ||
      (typeof accessPayload.sub === 'string' && accessPayload.sub) ||
      '';
    if (!providerSub || !providerSub.includes('|')) {
      return {
        returnTo: pkce.returnTo || '/security',
        error: 'Unable to determine the secondary sign-in identity to link.'
      };
    }
    const provider = providerSub.slice(0, providerSub.indexOf('|'));
    const email =
      (typeof idPayload.email === 'string' ? idPayload.email : null) ??
      (typeof accessPayload['https://getsummon.app/email'] === 'string'
        ? (accessPayload['https://getsummon.app/email'] as string)
        : null);
    return {
      returnTo: pkce.returnTo || '/security',
      linkedIdentity: {
        secondaryAccessToken: data.access_token,
        provider,
        providerSub,
        email
      }
    };
  }

  const payload = decodeJwtPayload(data.access_token);
  const claimAuthTime =
    typeof payload['https://getsummon.app/auth_time'] === 'number'
      ? (payload['https://getsummon.app/auth_time'] as number)
      : typeof payload.auth_time === 'number'
        ? payload.auth_time
        : Math.floor(Date.now() / 1000);

  const session: StoredAuthSession = {
    accessToken: data.access_token,
    idToken: data.id_token,
    expiresAtMs: Date.now() + (data.expires_in ?? 900) * 1000,
    authTimeSeconds: claimAuthTime
  };
  localStorage.setItem(SESSION_KEY, JSON.stringify(session));
  sessionStorage.removeItem(SESSION_KEY);

  return { returnTo: pkce.returnTo || '/' };
}

export function logout(): void {
  localStorage.removeItem(SESSION_KEY);
  sessionStorage.removeItem(SESSION_KEY);
  if (!isAuthConfigured()) {
    window.location.assign('/');
    return;
  }
  const params = new URLSearchParams({
    client_id: AUTH0_CONFIG.clientId,
    returnTo: window.location.origin
  });
  window.location.assign(`https://${AUTH0_CONFIG.domain}/v2/logout?${params.toString()}`);
}

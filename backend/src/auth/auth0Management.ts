import { SignJWT, importPKCS8 } from 'jose';
import type { BackendConfig } from '../config';

export interface AppleRevocationCredentials {
  teamId: string;
  keyId: string;
  clientId: string;
  privateKeyPem: string;
}

export interface IdpRefreshTokens {
  appleRefreshToken?: string;
  googleRefreshToken?: string;
}

export interface Auth0ManagementService {
  linkIdentity(
    primaryAuth0UserId: string,
    secondaryProvider: string,
    secondaryUserId: string
  ): Promise<void>;
  unlinkIdentity(
    primaryAuth0UserId: string,
    provider: string,
    providerUserId: string
  ): Promise<void>;
  getUserIdpRefreshTokens(auth0UserId: string): Promise<IdpRefreshTokens>;
  revokeUserSessions(auth0UserId: string): Promise<void>;
  revokeAppleRefreshToken(refreshToken: string): Promise<void>;
  revokeGoogleRefreshToken(refreshToken: string): Promise<void>;
  sendVerificationEmail(auth0UserId: string): Promise<void>;
  isEmailVerified?(auth0UserId: string): Promise<boolean>;
  deleteUser(auth0UserId: string): Promise<void>;
  encryptToken(plaintext: string): Promise<string>;
  decryptToken(ciphertext: string): Promise<string>;
}

/**
 * Mints a short-lived ES256 Apple client-secret JWT from Summon's `.p8` key
 * for Apple's Guideline 5.1.1(v) token revocation endpoint (`https://appleid.apple.com/auth/revoke`).
 */
export async function mintAppleClientSecretJwt(
  creds: AppleRevocationCredentials,
  nowSeconds: number = Math.floor(Date.now() / 1000)
): Promise<string> {
  const privateKey = await importPKCS8(creds.privateKeyPem, 'ES256');
  return new SignJWT({})
    .setProtectedHeader({ alg: 'ES256', kid: creds.keyId })
    .setIssuer(creds.teamId)
    .setIssuedAt(nowSeconds)
    .setExpirationTime(nowSeconds + 300)
    .setAudience('https://appleid.apple.com')
    .setSubject(creds.clientId)
    .sign(privateKey);
}

/**
 * Encrypts sensitive IdP refresh tokens at rest using Web Crypto `AES-256-GCM`
 * with a fresh 12-byte random IV (`v1:<iv_base64>:<ciphertext_base64>`).
 */
export async function encryptTokenWithAesGcm(
  plaintext: string,
  keyBase64: string
): Promise<string> {
  const rawKey = Buffer.from(keyBase64, 'base64');
  if (rawKey.byteLength !== 32) {
    throw new Error('TOKEN_ENCRYPTION_KEY_BASE64 must decode to exactly 32 bytes (256-bit key).');
  }
  const cryptoKey = await crypto.subtle.importKey('raw', rawKey, 'AES-GCM', false, ['encrypt']);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const encoded = new TextEncoder().encode(plaintext);
  const cipherBuf = await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, cryptoKey, encoded);
  return `v1:${Buffer.from(iv).toString('base64')}:${Buffer.from(cipherBuf).toString('base64')}`;
}

export async function decryptTokenWithAesGcm(
  encodedPayload: string,
  keyBase64: string
): Promise<string> {
  const parts = encodedPayload.split(':');
  if (parts.length !== 3 || parts[0] !== 'v1') {
    throw new Error('Invalid AES-GCM encrypted token format.');
  }
  const rawKey = Buffer.from(keyBase64, 'base64');
  if (rawKey.byteLength !== 32) {
    throw new Error('TOKEN_ENCRYPTION_KEY_BASE64 must decode to exactly 32 bytes (256-bit key).');
  }
  const cryptoKey = await crypto.subtle.importKey('raw', rawKey, 'AES-GCM', false, ['decrypt']);
  const iv = Buffer.from(parts[1], 'base64');
  const ciphertext = Buffer.from(parts[2], 'base64');
  const plainBuf = await crypto.subtle.decrypt({ name: 'AES-GCM', iv }, cryptoKey, ciphertext);
  return new TextDecoder().decode(plainBuf);
}

export class ProductionAuth0ManagementService implements Auth0ManagementService {
  private readonly config: BackendConfig;
  private readonly fetchImpl: typeof fetch;
  private cachedM2mToken: { token: string; expiresAtMs: number } | null = null;

  constructor(config: BackendConfig, fetchImpl: typeof fetch = fetch) {
    this.config = config;
    this.fetchImpl = fetchImpl;
  }

  private async getManagementToken(): Promise<string> {
    if (this.cachedM2mToken && this.cachedM2mToken.expiresAtMs > Date.now() + 30_000) {
      return this.cachedM2mToken.token;
    }

    if (!this.config.auth0M2mClientId || !this.config.auth0M2mClientSecret) {
      throw new Error('AUTH0_M2M_CLIENT_ID and AUTH0_M2M_CLIENT_SECRET are not configured.');
    }

    const response = await this.fetchImpl(`https://${this.config.auth0Domain}/oauth/token`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        grant_type: 'client_credentials',
        client_id: this.config.auth0M2mClientId,
        client_secret: this.config.auth0M2mClientSecret,
        audience: `https://${this.config.auth0CanonicalDomain}/api/v2/`
      })
    });

    if (!response.ok) {
      throw new Error(`Failed to fetch Auth0 Management token (${response.status}).`);
    }

    const data = (await response.json()) as { access_token: string; expires_in: number };
    this.cachedM2mToken = {
      token: data.access_token,
      expiresAtMs: Date.now() + (data.expires_in ?? 3600) * 1000
    };
    return this.cachedM2mToken.token;
  }

  private async mgmtRequest(
    method: string,
    path: string,
    body?: Record<string, unknown>
  ): Promise<Response> {
    const token = await this.getManagementToken();
    const res = await this.fetchImpl(`https://${this.config.auth0Domain}/api/v2${path}`, {
      method,
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json'
      },
      body: body ? JSON.stringify(body) : undefined
    });
    if (!res.ok && res.status !== 404) {
      throw new Error(`Auth0 Management API ${method} ${path} failed with ${res.status}.`);
    }
    return res;
  }

  async linkIdentity(
    primaryAuth0UserId: string,
    secondaryProvider: string,
    secondaryUserId: string
  ): Promise<void> {
    const encodedPrimary = encodeURIComponent(primaryAuth0UserId);
    await this.mgmtRequest('POST', `/users/${encodedPrimary}/identities`, {
      provider: secondaryProvider,
      user_id: secondaryUserId
    });
  }

  async unlinkIdentity(
    primaryAuth0UserId: string,
    provider: string,
    providerUserId: string
  ): Promise<void> {
    const encodedPrimary = encodeURIComponent(primaryAuth0UserId);
    const encodedProvider = encodeURIComponent(provider);
    const encodedUserId = encodeURIComponent(providerUserId);
    await this.mgmtRequest(
      'DELETE',
      `/users/${encodedPrimary}/identities/${encodedProvider}/${encodedUserId}`
    );
  }

  async getUserIdpRefreshTokens(auth0UserId: string): Promise<IdpRefreshTokens> {
    const encoded = encodeURIComponent(auth0UserId);
    const res = await this.mgmtRequest('GET', `/users/${encoded}`);
    if (res.status === 404) {
      return {};
    }
    const user = (await res.json()) as {
      identities?: Array<{ provider: string; refresh_token?: string }>;
    };
    const result: IdpRefreshTokens = {};
    for (const identity of user.identities ?? []) {
      if (identity.provider === 'apple' && identity.refresh_token) {
        result.appleRefreshToken = identity.refresh_token;
      }
      if (identity.provider === 'google-oauth2' && identity.refresh_token) {
        result.googleRefreshToken = identity.refresh_token;
      }
    }
    return result;
  }

  async revokeUserSessions(auth0UserId: string): Promise<void> {
    const encoded = encodeURIComponent(auth0UserId);
    await this.mgmtRequest('DELETE', `/users/${encoded}/refresh-tokens`);
  }

  async revokeAppleRefreshToken(refreshToken: string): Promise<void> {
    if (!this.config.appleRevocationCredentialsJson) {
      throw new Error('APPLE_REVOCATION_CREDENTIALS_JSON is not configured.');
    }
    const creds = JSON.parse(
      this.config.appleRevocationCredentialsJson
    ) as AppleRevocationCredentials;
    const clientSecret = await mintAppleClientSecretJwt(creds);
    const params = new URLSearchParams({
      client_id: creds.clientId,
      client_secret: clientSecret,
      token: refreshToken,
      token_type_hint: 'refresh_token'
    });
    const res = await this.fetchImpl('https://appleid.apple.com/auth/revoke', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: params.toString()
    });
    if (!res.ok) {
      throw new Error(`Apple token revocation failed with status ${res.status}.`);
    }
  }

  async revokeGoogleRefreshToken(refreshToken: string): Promise<void> {
    const params = new URLSearchParams({ token: refreshToken });
    const res = await this.fetchImpl('https://oauth2.googleapis.com/revoke', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: params.toString()
    });
    if (!res.ok && res.status !== 400) {
      throw new Error(`Google token revocation failed with status ${res.status}.`);
    }
  }

  async sendVerificationEmail(auth0UserId: string): Promise<void> {
    await this.mgmtRequest('POST', '/jobs/verification-email', {
      user_id: auth0UserId
    });
  }

  async isEmailVerified(auth0UserId: string): Promise<boolean> {
    const encoded = encodeURIComponent(auth0UserId);
    const res = await this.mgmtRequest(
      'GET',
      `/users/${encoded}?fields=email_verified&include_fields=true`
    );
    if (res.status === 404) {
      return false;
    }
    const user = (await res.json()) as { email_verified?: boolean };
    return Boolean(user.email_verified);
  }

  async deleteUser(auth0UserId: string): Promise<void> {
    const encoded = encodeURIComponent(auth0UserId);
    await this.mgmtRequest('DELETE', `/users/${encoded}`);
  }

  async encryptToken(plaintext: string): Promise<string> {
    if (!this.config.tokenEncryptionKeyBase64) {
      throw new Error('TOKEN_ENCRYPTION_KEY_BASE64 is not configured.');
    }
    return encryptTokenWithAesGcm(plaintext, this.config.tokenEncryptionKeyBase64);
  }

  async decryptToken(ciphertext: string): Promise<string> {
    if (!this.config.tokenEncryptionKeyBase64) {
      throw new Error('TOKEN_ENCRYPTION_KEY_BASE64 is not configured.');
    }
    return decryptTokenWithAesGcm(ciphertext, this.config.tokenEncryptionKeyBase64);
  }
}

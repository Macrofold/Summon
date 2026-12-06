import { DecryptCommand, EncryptCommand, KMSClient } from '@aws-sdk/client-kms';
import { SignJWT, importPKCS8 } from 'jose';
import { loadJsonSecret, type BackendConfig } from '../config';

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
  deleteUser(auth0UserId: string): Promise<void>;
  encryptToken(plaintext: string): Promise<string>;
  decryptToken(ciphertextBase64: string): Promise<string>;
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

export class ProductionAuth0ManagementService implements Auth0ManagementService {
  private readonly config: BackendConfig;
  private readonly kms: KMSClient;
  private readonly fetchImpl: typeof fetch;
  private cachedM2mToken: { token: string; expiresAtMs: number } | null = null;

  constructor(config: BackendConfig, fetchImpl: typeof fetch = fetch) {
    this.config = config;
    this.kms = new KMSClient({ region: config.awsRegion });
    this.fetchImpl = fetchImpl;
  }

  private async getManagementToken(): Promise<string> {
    if (this.cachedM2mToken && this.cachedM2mToken.expiresAtMs > Date.now() + 30_000) {
      return this.cachedM2mToken.token;
    }

    if (!this.config.auth0M2mSecretArn) {
      throw new Error('AUTH0_M2M_SECRET_ARN is not configured.');
    }

    const secret = await loadJsonSecret<{ clientId: string; clientSecret: string }>(
      this.config.auth0M2mSecretArn,
      this.config.awsRegion
    );

    const response = await this.fetchImpl(`https://${this.config.auth0Domain}/oauth/token`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        grant_type: 'client_credentials',
        client_id: secret.clientId,
        client_secret: secret.clientSecret,
        audience: `https://${this.config.auth0Domain}/api/v2/`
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
    if (!this.config.appleSecretArn) {
      throw new Error('APPLE_SECRET_ARN is not configured.');
    }
    const creds = await loadJsonSecret<AppleRevocationCredentials>(
      this.config.appleSecretArn,
      this.config.awsRegion
    );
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

  async deleteUser(auth0UserId: string): Promise<void> {
    const encoded = encodeURIComponent(auth0UserId);
    await this.mgmtRequest('DELETE', `/users/${encoded}`);
  }

  async encryptToken(plaintext: string): Promise<string> {
    if (!this.config.kmsKeyId) {
      if (process.env.NODE_ENV === 'test' || process.env.VITEST === 'true') {
        return Buffer.from(plaintext, 'utf8').toString('base64');
      }
      throw new Error('KMS_KEY_ID is required to encrypt stored OAuth refresh tokens.');
    }
    const out = await this.kms.send(
      new EncryptCommand({
        KeyId: this.config.kmsKeyId,
        Plaintext: Buffer.from(plaintext, 'utf8')
      })
    );
    if (!out.CiphertextBlob) {
      throw new Error('KMS Encrypt returned empty CiphertextBlob.');
    }
    return Buffer.from(out.CiphertextBlob).toString('base64');
  }

  async decryptToken(ciphertextBase64: string): Promise<string> {
    if (!this.config.kmsKeyId) {
      if (process.env.NODE_ENV === 'test' || process.env.VITEST === 'true') {
        return Buffer.from(ciphertextBase64, 'base64').toString('utf8');
      }
      throw new Error('KMS_KEY_ID is required to decrypt stored OAuth refresh tokens.');
    }
    const out = await this.kms.send(
      new DecryptCommand({
        CiphertextBlob: Buffer.from(ciphertextBase64, 'base64')
      })
    );
    if (!out.Plaintext) {
      throw new Error('KMS Decrypt returned empty Plaintext.');
    }
    return Buffer.from(out.Plaintext).toString('utf8');
  }
}

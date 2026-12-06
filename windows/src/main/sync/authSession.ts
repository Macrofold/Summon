// Windows Auth0 Universal Login PKCE flow via default system browser + ephemeral 127.0.0.1 loopback
// + Electron `safeStorage` (Windows DPAPI current-user scope, strictly non-roaming).

import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';

export interface WindowsAuthConfig {
  domain: string;
  clientId: string;
  audience: string;
}

export interface StoredWindowsSession {
  accessToken: string;
  refreshToken: string | null;
  idToken: string | null;
  expiresAtMs: number;
}

export interface SafeStorageLike {
  isEncryptionAvailable(): boolean;
  encryptString(plainText: string): Buffer;
  decryptString(encrypted: Buffer): string;
}

export const DEFAULT_WINDOWS_AUTH_CONFIG: WindowsAuthConfig = {
  domain: 'auth.getsummon.app',
  clientId: process.env.SUMMON_AUTH0_CLIENT_ID ?? 'rvYEXnIQOAJMXlwsCNqoB117OH18IPSs',
  audience: 'https://api.getsummon.app',
};

export function generatePkcePair(): { verifier: string; challenge: string } {
  const verifier = crypto.randomBytes(32).toString('base64url');
  const challenge = crypto.createHash('sha256').update(verifier).digest('base64url');
  return { verifier, challenge };
}

export function parseLoopbackAuthCallback(
  urlStr: string,
  expectedState: string
): { code: string } {
  const parsed = new URL(urlStr, 'http://127.0.0.1');
  const err = parsed.searchParams.get('error');
  const desc = parsed.searchParams.get('error_description');
  if (err === 'account_link_required' || desc?.includes('account_link_required')) {
    const email = parsed.searchParams.get('email') ?? 'this email';
    const provider = parsed.searchParams.get('existing_provider') ?? 'your existing sign-in method';
    throw new Error(
      `An account for ${email} already exists. Sign in with ${provider} first, then link additional providers in Account Security.`
    );
  }
  if (err) {
    throw new Error(desc ?? err);
  }
  if (parsed.searchParams.get('state') !== expectedState) {
    throw new Error('Sign-in security state mismatch.');
  }
  const code = parsed.searchParams.get('code');
  if (!code) {
    throw new Error('Missing authorization code in callback.');
  }
  return { code };
}

export class WindowsAuthSessionManager {
  private readonly sessionFilePath: string;
  private readonly config: WindowsAuthConfig;
  private readonly safeStorage: SafeStorageLike | null;
  private readonly openExternal: (url: string) => Promise<void>;
  private readonly fetchImpl: typeof fetch;
  private inFlightRefreshPromise: Promise<string> | null = null;
  /** In-memory cache preventing repeated synchronous disk reads + DPAPI decrypts on hot mutation paths. */
  private sessionCacheLoaded = false;
  private cachedSession: StoredWindowsSession | null = null;

  constructor(opts: {
    baseDirectory: string;
    config?: WindowsAuthConfig;
    safeStorage?: SafeStorageLike | null;
    openExternal?: (url: string) => Promise<void>;
    fetchImpl?: typeof fetch;
  }) {
    this.sessionFilePath = path.join(opts.baseDirectory, '.session.dpapi');
    this.config = opts.config ?? DEFAULT_WINDOWS_AUTH_CONFIG;
    this.safeStorage = opts.safeStorage ?? null;
    this.openExternal = opts.openExternal ?? (async () => {});
    this.fetchImpl = opts.fetchImpl ?? fetch;
  }

  /**
   * Loads the current session from an in-memory cache after first disk read so hot-path checks
   * (`isSignedInAndCloudSync`, overlay summons, edits) never perform synchronous disk/DPAPI I/O.
   */
  public loadSession(): StoredWindowsSession | null {
    if (this.sessionCacheLoaded) {
      return this.cachedSession ? { ...this.cachedSession } : null;
    }
    this.sessionCacheLoaded = true;
    if (!fs.existsSync(this.sessionFilePath)) {
      this.cachedSession = null;
      return null;
    }
    try {
      const raw = fs.readFileSync(this.sessionFilePath);
      const jsonText =
        this.safeStorage && this.safeStorage.isEncryptionAvailable()
          ? this.safeStorage.decryptString(raw)
          : raw.toString('utf8');
      this.cachedSession = JSON.parse(jsonText) as StoredWindowsSession;
      return { ...this.cachedSession };
    } catch {
      this.cachedSession = null;
      return null;
    }
  }

  public saveSession(session: StoredWindowsSession): void {
    const jsonText = JSON.stringify(session);
    const payload =
      this.safeStorage && this.safeStorage.isEncryptionAvailable()
        ? this.safeStorage.encryptString(jsonText)
        : Buffer.from(jsonText, 'utf8');
    fs.mkdirSync(path.dirname(this.sessionFilePath), { recursive: true, mode: 0o700 });
    fs.writeFileSync(this.sessionFilePath, payload, { mode: 0o600 });
    this.cachedSession = { ...session };
    this.sessionCacheLoaded = true;
  }

  public clearSession(): void {
    this.inFlightRefreshPromise = null;
    this.cachedSession = null;
    this.sessionCacheLoaded = true;
    if (fs.existsSync(this.sessionFilePath)) {
      fs.unlinkSync(this.sessionFilePath);
    }
  }

  public async validAccessToken(): Promise<string> {
    const existing = this.loadSession();
    if (!existing) throw new Error('Not signed in.');
    if (existing.expiresAtMs - Date.now() > 90_000) {
      return existing.accessToken;
    }
    if (!existing.refreshToken) {
      throw new Error('Session expired — please sign in again.');
    }
    if (this.inFlightRefreshPromise) {
      return this.inFlightRefreshPromise;
    }
    const refreshToken = existing.refreshToken;
    const refreshPromise = (async () => {
      const refreshed = await this.postTokenEndpoint(
        {
          grant_type: 'refresh_token',
          client_id: this.config.clientId,
          refresh_token: refreshToken,
        },
        refreshToken
      );
      this.saveSession(refreshed);
      return refreshed.accessToken;
    })();
    this.inFlightRefreshPromise = refreshPromise;
    try {
      return await refreshPromise;
    } finally {
      if (this.inFlightRefreshPromise === refreshPromise) {
        this.inFlightRefreshPromise = null;
      }
    }
  }

  /** Launches Auth0 Universal Login in the system default browser using an ephemeral 127.0.0.1 loopback callback. */
  public async signInWithSystemBrowser(opts?: { forceFreshAuth?: boolean; timeoutMs?: number }): Promise<StoredWindowsSession> {
    const pkce = generatePkcePair();
    const state = crypto.randomBytes(24).toString('base64url');
    const nonce = crypto.randomBytes(24).toString('base64url');
    const timeoutMs = opts?.timeoutMs ?? 180_000;

    const { code, redirectUri } = await new Promise<{ code: string; redirectUri: string }>((resolve, reject) => {
      let settled = false;
      const server = http.createServer((req, res) => {
        if (!req.url || !req.url.startsWith('/callback')) {
          res.writeHead(404);
          res.end();
          return;
        }
        try {
          const parsed = parseLoopbackAuthCallback(req.url, state);
          res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
          res.end('<html><body style="font-family:sans-serif;text-align:center;padding:48px"><h2>Signed in to Summon</h2><p>You can close this tab and return to Summon.</p></body></html>');
          if (!settled) {
            settled = true;
            clearTimeout(timer);
            server.close();
            resolve({ code: parsed.code, redirectUri });
          }
        } catch (err) {
          res.writeHead(400, { 'Content-Type': 'text/plain; charset=utf-8' });
          res.end(err instanceof Error ? err.message : 'Sign-in failed');
          if (!settled) {
            settled = true;
            clearTimeout(timer);
            server.close();
            reject(err);
          }
        }
      });

      let redirectUri = '';
      const timer = setTimeout(() => {
        if (!settled) {
          settled = true;
          server.close();
          reject(new Error('Sign-in timed out.'));
        }
      }, timeoutMs);

      server.on('error', (err) => {
        if (!settled) {
          settled = true;
          clearTimeout(timer);
          try {
            server.close();
          } catch {
            // Ignore
          }
          reject(err);
        }
      });

      server.listen(0, '127.0.0.1', () => {
        const addr = server.address();
        if (!addr || typeof addr === 'string') {
          settled = true;
          clearTimeout(timer);
          server.close();
          reject(new Error('Failed to bind ephemeral loopback port.'));
          return;
        }
        redirectUri = `http://127.0.0.1:${addr.port}/callback`;
        const authUrl = new URL(`https://${this.config.domain}/authorize`);
        authUrl.searchParams.set('response_type', 'code');
        authUrl.searchParams.set('client_id', this.config.clientId);
        authUrl.searchParams.set('redirect_uri', redirectUri);
        authUrl.searchParams.set('scope', 'openid profile email offline_access');
        authUrl.searchParams.set('audience', this.config.audience);
        authUrl.searchParams.set('code_challenge', pkce.challenge);
        authUrl.searchParams.set('code_challenge_method', 'S256');
        authUrl.searchParams.set('state', state);
        authUrl.searchParams.set('nonce', nonce);
        if (opts?.forceFreshAuth) {
          authUrl.searchParams.set('max_age', '0');
          authUrl.searchParams.set('prompt', 'login');
        }
        void this.openExternal(authUrl.toString()).catch((err) => {
          if (!settled) {
            settled = true;
            clearTimeout(timer);
            server.close();
            reject(err);
          }
        });
      });
    });

    const session = await this.postTokenEndpoint(
      {
        grant_type: 'authorization_code',
        client_id: this.config.clientId,
        code,
        code_verifier: pkce.verifier,
        redirect_uri: redirectUri,
      },
      null
    );
    this.saveSession(session);
    return session;
  }

  private async postTokenEndpoint(
    body: Record<string, string>,
    fallbackRefresh: string | null
  ): Promise<StoredWindowsSession> {
    const res = await this.fetchImpl(`https://${this.config.domain}/oauth/token`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
    if (!res.ok) {
      throw new Error(`Token exchange failed (HTTP ${res.status})`);
    }
    const data = (await res.json()) as {
      access_token: string;
      refresh_token?: string;
      id_token?: string;
      expires_in?: number;
    };
    return {
      accessToken: data.access_token,
      refreshToken: data.refresh_token ?? fallbackRefresh,
      idToken: data.id_token ?? null,
      expiresAtMs: Date.now() + (data.expires_in ?? 900) * 1000,
    };
  }
}

import { useState } from 'react';
import { portalApi, type AccountProfile } from '../api/client';
import { isAuthConfigured, isFreshAuthActive, startAuthorize, startFreshReauth } from '../auth/auth0Client';

interface SecurityPageProps {
  profile: AccountProfile;
  onProfileChange: (next: AccountProfile) => void;
  onNavigate: (path: string) => void;
}

const PROVIDERS = [
  { key: 'auth0', label: 'Email & Password', connection: 'Username-Password-Authentication' },
  { key: 'google-oauth2', label: 'Google', connection: 'google-oauth2' },
  { key: 'apple', label: 'Sign in with Apple', connection: 'apple' }
] as const;

export function SecurityPage({ profile, onProfileChange, onNavigate }: SecurityPageProps) {
  const [busyProvider, setBusyProvider] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const freshAuth = !isAuthConfigured() || isFreshAuthActive();
  const isSoleMethod = profile.identities.length <= 1;

  async function handleUnlink(provider: string, providerSub: string) {
    if (isSoleMethod) return;
    if (isAuthConfigured() && !isFreshAuthActive()) {
      await startFreshReauth('/security');
      return;
    }
    setBusyProvider(provider);
    setError(null);
    setNotice(null);
    try {
      await portalApi.unlinkIdentity(provider, providerSub);
      onProfileChange({
        ...profile,
        identities: profile.identities.filter(
          (i) => !(i.provider === provider && i.providerSub === providerSub)
        )
      });
      setNotice('Sign-in method unlinked.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to unlink sign-in method.');
    } finally {
      setBusyProvider(null);
    }
  }

  async function handleLink(connection: string) {
    if (!isAuthConfigured()) {
      setNotice('Connect Auth0 credentials to test live multi-provider linking.');
      return;
    }
    if (!isFreshAuthActive()) {
      await startFreshReauth('/security');
      return;
    }
    await startAuthorize({
      connection,
      screenHint: connection === 'Username-Password-Authentication' ? 'signup' : undefined,
      prompt: 'login',
      maxAge: 0,
      mode: 'link',
      returnTo: '/security'
    });
  }

  return (
    <>
      <header className="page-header">
        <h1 className="page-title">Security &amp; Sign-In Methods</h1>
        <p className="muted">
          Manage linked sign-in providers. Adding or removing a method requires fresh authentication
          within the last 5 minutes.
        </p>
      </header>

      {!freshAuth && (
        <div className="banner banner-amber" role="status">
          <span>Re-authenticate before linking or unlinking a sign-in method.</span>
          <button
            type="button"
            className="btn btn-sm btn-primary"
            onClick={() => void startFreshReauth('/security')}
          >
            Verify Identity
          </button>
        </div>
      )}

      {notice && (
        <div className="banner" role="status">
          <span>{notice}</span>
        </div>
      )}
      {error && (
        <div className="banner banner-danger" role="alert">
          <span>{error}</span>
        </div>
      )}

      <section className="card" aria-labelledby="providers-heading">
        <h2 id="providers-heading" className="section-title">
          Connected Providers
        </h2>

        <div>
          {PROVIDERS.map((p) => {
            const linked = profile.identities.find((i) => i.provider === p.key);
            return (
              <div key={p.key} className="provider-row">
                <div className="stack-sm" style={{ gap: 2 }}>
                  <div className="row-gap">
                    <strong>{p.label}</strong>
                    {linked ? (
                      <span className="pill pill-success">Connected</span>
                    ) : (
                      <span className="pill">Not connected</span>
                    )}
                  </div>
                  <p className="muted">
                    {linked
                      ? linked.email || linked.providerSub
                      : p.key === 'auth0'
                        ? 'Add a 12–128 character backup passphrase.'
                        : `Link ${p.label} for 1-click sign-in across macOS, Windows, and Web.`}
                  </p>
                </div>

                {linked ? (
                  <button
                    type="button"
                    className="btn btn-sm"
                    disabled={isSoleMethod || busyProvider === p.key}
                    title={
                      isSoleMethod
                        ? 'Add another sign-in method before removing this one.'
                        : `Unlink ${p.label}`
                    }
                    onClick={() => void handleUnlink(linked.provider, linked.providerSub)}
                  >
                    {busyProvider === p.key ? 'Unlinking…' : 'Unlink'}
                  </button>
                ) : (
                  <button
                    type="button"
                    className="btn btn-sm"
                    onClick={() => void handleLink(p.connection)}
                  >
                    {p.key === 'auth0' ? 'Add Password' : `Link ${p.label}`}
                  </button>
                )}
              </div>
            );
          })}
        </div>
      </section>

      <section className="card" aria-labelledby="password-heading">
        <div className="row-between">
          <div className="stack-sm" style={{ gap: 2 }}>
            <h2 id="password-heading" className="section-title">
              Password Management
            </h2>
            <p className="muted">
              Changing your password immediately signs out all other computers while keeping local
              files untouched.
            </p>
          </div>
          <button type="button" className="btn" onClick={() => onNavigate('/reset-password')}>
            Change Password
          </button>
        </div>
      </section>
    </>
  );
}

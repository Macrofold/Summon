import { useState } from 'react';
import { portalApi, type AccountProfile } from '../api/client';
import { isAuthConfigured, isFreshAuthActive, startAuthorize, startFreshReauth } from '../auth/auth0Client';
import {
  AlertBanner,
  Badge,
  Button,
  Card,
  PageHeader,
  ProviderIcon
} from '../design/primitives';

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
      <PageHeader
        eyebrow="Security"
        title="Security & Sign-In Methods"
        description="Manage linked sign-in providers. Adding or removing a method requires fresh authentication within the last 5 minutes."
      />

      {!freshAuth && (
        <AlertBanner
          tone="amber"
          action={
            <Button size="sm" variant="primary" onClick={() => void startFreshReauth('/security')}>
              Verify Identity
            </Button>
          }
        >
          Re-authenticate before linking or unlinking a sign-in method.
        </AlertBanner>
      )}

      {notice && <AlertBanner tone="success">{notice}</AlertBanner>}
      {error && <AlertBanner tone="danger">{error}</AlertBanner>}

      <Card labelledBy="providers-heading">
        <h2 id="providers-heading" className="lumen-section-title">
          Connected Providers
        </h2>

        <div>
          {PROVIDERS.map((p) => {
            const linked = profile.identities.find((i) => i.provider === p.key);
            return (
              <div key={p.key} className="lumen-provider-row">
                <div className="lumen-row" style={{ gap: 12, flex: 1, minWidth: 0 }}>
                  <ProviderIcon provider={p.key} />
                  <div className="lumen-stack-sm" style={{ gap: 2, minWidth: 0 }}>
                    <div className="lumen-row" style={{ gap: 8 }}>
                      <strong>{p.label}</strong>
                      {linked ? <Badge tone="success">Connected</Badge> : <Badge>Not connected</Badge>}
                    </div>
                    <p className="lumen-muted" style={{ fontSize: 12.5 }}>
                      {linked
                        ? linked.email || linked.providerSub
                        : p.key === 'auth0'
                          ? 'Add a 12–128 character backup passphrase.'
                          : `Link ${p.label} for 1-click sign-in across macOS, Windows, and Web.`}
                    </p>
                  </div>
                </div>

                {linked ? (
                  <Button
                    size="sm"
                    disabled={isSoleMethod || busyProvider === p.key}
                    title={
                      isSoleMethod
                        ? 'Add another sign-in method before removing this one.'
                        : `Unlink ${p.label}`
                    }
                    onClick={() => void handleUnlink(linked.provider, linked.providerSub)}
                  >
                    {busyProvider === p.key ? 'Unlinking…' : 'Unlink'}
                  </Button>
                ) : (
                  <Button size="sm" onClick={() => void handleLink(p.connection)}>
                    {p.key === 'auth0' ? 'Add Password' : `Link ${p.label}`}
                  </Button>
                )}
              </div>
            );
          })}
        </div>
      </Card>

      <Card labelledBy="password-heading">
        <div className="lumen-row-between">
          <div className="lumen-stack-sm" style={{ gap: 2 }}>
            <h2 id="password-heading" className="lumen-section-title">
              Password Management
            </h2>
            <p className="lumen-muted">
              Changing your password immediately signs out all other computers while keeping local
              files untouched.
            </p>
          </div>
          <Button onClick={() => onNavigate('/reset-password')}>Change Password</Button>
        </div>
      </Card>
    </>
  );
}

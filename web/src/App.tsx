import { useCallback, useEffect, useState } from 'react';
import { portalApi, type AccountProfile } from './api/client';
import {
  SESSION_KEY,
  getAccessToken,
  handleAuthCallback,
  isAuthConfigured,
  logout,
  startAuthorize
} from './auth/auth0Client';
import { BillingPage } from './pages/BillingPage';
import { DataDangerPage } from './pages/DataDangerPage';
import { DevicesPage } from './pages/DevicesPage';
import { OverviewPage } from './pages/OverviewPage';
import { ResetPasswordPage } from './pages/ResetPasswordPage';
import { SecurityPage } from './pages/SecurityPage';
import { VerifyPage } from './pages/VerifyPage';
import { SummonLogoMark } from './components/SummonLogoMark';

const NAV_ITEMS = [
  { path: '/', label: 'Overview' },
  { path: '/security', label: 'Security' },
  { path: '/devices', label: 'Devices' },
  { path: '/billing', label: 'Billing' },
  { path: '/data', label: 'Data & Danger Zone' }
] as const;

function checkoutHeading(search: string): { title: string; subtitle: string } | null {
  const sku = new URLSearchParams(search).get('checkout');
  switch (sku) {
    case 'pro_lifetime':
      return {
        title: 'Sign in to unlock Summon Pro ($29 one-time)',
        subtitle:
          'Create or sign in to your Summon account so your permanent Pro unlock attaches cleanly to your devices.'
      };
    case 'cloud_sync_annual':
      return {
        title: 'Sign in to subscribe to Cloud Sync ($36/year)',
        subtitle:
          'Create or sign in to your Summon account to enable cross-device sync and 90-day Version History.'
      };
    case 'cloud_sync_monthly':
      return {
        title: 'Sign in to subscribe to Cloud Sync ($3.99/month)',
        subtitle:
          'Create or sign in to your Summon account to enable cross-device sync and 90-day Version History.'
      };
    default:
      return null;
  }
}

export function App() {
  const [pathname, setPathname] = useState<string>(() => window.location.pathname || '/');
  const [search, setSearch] = useState<string>(() => window.location.search || '');
  const [profile, setProfile] = useState<AccountProfile | null>(null);
  const [profileRefreshTick, setProfileRefreshTick] = useState(0);
  const [isPreview, setIsPreview] = useState(false);
  const [loading, setLoading] = useState(true);
  const [authError, setAuthError] = useState<string | null>(null);

  const navigate = useCallback((nextUrl: string, preserveError = false) => {
    const parsed = new URL(nextUrl, window.location.origin);
    const nextPath = parsed.pathname || '/';
    const nextSearch = parsed.search || '';
    const full = `${nextPath}${nextSearch}`;
    if (`${window.location.pathname}${window.location.search}` !== full) {
      window.history.pushState({}, '', full);
    }
    if (!preserveError) {
      setAuthError(null);
    }
    setPathname(nextPath);
    setSearch(nextSearch);
  }, []);

  const replaceUrl = useCallback((nextUrl: string) => {
    const parsed = new URL(nextUrl, window.location.origin);
    const nextPath = parsed.pathname || '/';
    const nextSearch = parsed.search || '';
    const full = `${nextPath}${nextSearch}`;
    if (`${window.location.pathname}${window.location.search}` !== full) {
      window.history.replaceState({}, '', full);
    }
    setPathname(nextPath);
    setSearch(nextSearch);
  }, []);

  useEffect(() => {
    const onPopState = () => {
      setPathname(window.location.pathname || '/');
      setSearch(window.location.search || '');
    };
    const onStorage = (e: StorageEvent) => {
      if (e.key === SESSION_KEY && !e.newValue) {
        setProfile(null);
      }
    };
    window.addEventListener('popstate', onPopState);
    window.addEventListener('storage', onStorage);
    return () => {
      window.removeEventListener('popstate', onPopState);
      window.removeEventListener('storage', onStorage);
    };
  }, []);

  useEffect(() => {
    let active = true;

    async function bootstrap() {
      if (pathname === '/callback') {
        const res = await handleAuthCallback(window.location.search);
        if (!active) return;
        if (res.error) {
          setAuthError(res.error);
        } else if (res.linkedIdentity) {
          try {
            await portalApi.linkIdentity(res.linkedIdentity);
            setAuthError(null);
          } catch (err) {
            setAuthError(err instanceof Error ? err.message : 'Unable to link sign-in method.');
          }
        }
        setProfile(null);
        setProfileRefreshTick((t) => t + 1);
        navigate(res.returnTo || '/', true);
        return;
      }

      if (pathname === '/verify' || pathname === '/reset-password') {
        setLoading(false);
        return;
      }

      if (isAuthConfigured() && !getAccessToken()) {
        setLoading(false);
        return;
      }

      if (profile) {
        setLoading(false);
        return;
      }

      try {
        const res = await portalApi.getMe();
        if (active) {
          setProfile(res.data);
          setIsPreview(res.isPreview);
        }
      } catch (err) {
        if (active) {
          setAuthError(err instanceof Error ? err.message : 'Unable to load account.');
        }
      } finally {
        if (active) setLoading(false);
      }
    }

    void bootstrap();
    return () => {
      active = false;
    };
  }, [pathname, navigate, profile, profileRefreshTick]);

  useEffect(() => {
    if (!profile || profile.user.emailVerified || !getAccessToken()) return;
    let cancelled = false;
    let lastCheckedAt = 0;

    const refreshVerification = async () => {
      const now = Date.now();
      if (now - lastCheckedAt < 3000) return;
      lastCheckedAt = now;
      try {
        const res = await portalApi.getMe();
        if (!cancelled && res.data.user.emailVerified) {
          setProfile(res.data);
        }
      } catch {
        // Ignore transient background refresh errors; manual Refresh button stays available.
      }
    };

    const onFocus = () => void refreshVerification();
    const onVisibility = () => {
      if (document.visibilityState === 'visible') {
        void refreshVerification();
      }
    };
    window.addEventListener('focus', onFocus);
    document.addEventListener('visibilitychange', onVisibility);
    return () => {
      cancelled = true;
      window.removeEventListener('focus', onFocus);
      document.removeEventListener('visibilitychange', onVisibility);
    };
  }, [profile]);

  if (pathname === '/verify') {
    return <VerifyPage onNavigate={navigate} />;
  }

  if (pathname === '/reset-password') {
    return <ResetPasswordPage onNavigate={navigate} />;
  }

  if (isAuthConfigured() && !getAccessToken() && !loading) {
    const checkoutCopy = pathname === '/billing' ? checkoutHeading(search) : null;
    const returnTo = `${pathname}${search}`;
    return (
      <main className="centered-page">
        <section className="auth-card">
          <div className="brand-mark">
            <SummonLogoMark />
            <span>summon</span>
            <span className="brand-badge">Account</span>
          </div>
          <div className="stack-sm">
            <h1 className="page-title">
              {checkoutCopy ? checkoutCopy.title : 'Sign in to manage your account'}
            </h1>
            <p className="muted">
              {checkoutCopy
                ? checkoutCopy.subtitle
                : 'Manage linked sign-in methods, active devices, billing, and portable workspace backups.'}
            </p>
          </div>
          {authError && (
            <div className="banner banner-danger" role="alert">
              <span>{authError}</span>
            </div>
          )}
          <button
            type="button"
            className="btn btn-primary"
            style={{ width: '100%' }}
            onClick={() => void startAuthorize({ returnTo })}
          >
            Sign In or Create Account
          </button>
        </section>
      </main>
    );
  }

  return (
    <div className="portal-shell">
      <header className="portal-topbar">
        <div className="portal-topbar-inner">
          <a
            href="/"
            className="brand-mark"
            onClick={(e) => {
              e.preventDefault();
              navigate('/');
            }}
          >
            <SummonLogoMark />
            <span>summon</span>
            <span className="brand-badge">Account</span>
          </a>

          <div className="row-gap">
            {profile && <span className="muted">{profile.user.email}</span>}
            {isAuthConfigured() && (
              <button type="button" className="btn btn-sm" onClick={logout}>
                Sign Out
              </button>
            )}
          </div>
        </div>
      </header>

      <nav className="portal-nav" aria-label="Account sections">
        <div className="portal-nav-inner">
          {NAV_ITEMS.map((item) => (
            <button
              key={item.path}
              type="button"
              className={`nav-tab${pathname === item.path ? ' active' : ''}`}
              aria-current={pathname === item.path ? 'page' : undefined}
              onClick={() => navigate(item.path)}
            >
              {item.label}
            </button>
          ))}
        </div>
      </nav>

      <main className="portal-main">
        {isPreview && (
          <div className="banner" role="status">
            <span>
              <strong>Local Preview Mode:</strong> Set{' '}
              <span className="mono">VITE_AUTH0_CLIENT_ID</span> and{' '}
              <span className="mono">VITE_API_BASE_URL</span> to connect a live environment.
            </span>
          </div>
        )}

        {authError && (
          <div className="banner banner-danger" role="alert">
            <span>{authError}</span>
          </div>
        )}

        {loading ? (
          <section className="card">
            <p className="muted">Loading account…</p>
          </section>
        ) : !profile ? (
          <section className="card stack-sm" aria-label="Account load error">
            <h2 className="section-title">Unable to load your account</h2>
            <p className="muted">
              {authError || 'We could not connect to the Summon account service. Please try again.'}
            </p>
            <div className="row-gap">
              <button
                type="button"
                className="btn btn-primary"
                onClick={() => {
                  setLoading(true);
                  setAuthError(null);
                  setProfileRefreshTick((t) => t + 1);
                }}
              >
                Retry
              </button>
              {isAuthConfigured() && (
                <button
                  type="button"
                  className="btn"
                  onClick={() => void startAuthorize({ returnTo: pathname })}
                >
                  Sign In Again
                </button>
              )}
            </div>
          </section>
        ) : pathname === '/security' ? (
          <SecurityPage profile={profile} onProfileChange={setProfile} onNavigate={navigate} />
        ) : pathname === '/devices' ? (
          <DevicesPage />
        ) : pathname === '/billing' ? (
          <BillingPage
            profile={profile}
            search={search}
            onProfileChange={setProfile}
            onReplaceUrl={replaceUrl}
          />
        ) : pathname === '/data' ? (
          <DataDangerPage profile={profile} />
        ) : (
          <OverviewPage profile={profile} onProfileChange={setProfile} onNavigate={navigate} />
        )}
      </main>
    </div>
  );
}

import { useCallback, useEffect, useState } from 'react';
import { portalApi, type AccountProfile } from './api/client';
import {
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

export function SummonLogoMark() {
  return (
    <span className="brand-key" aria-hidden="true">
      <svg width="24" height="24" viewBox="0 0 24 24" fill="none" style={{ position: 'absolute', inset: 0 }}>
        <defs>
          <linearGradient id="web-summon-foil" x1="0" y1="0" x2="24" y2="24" gradientUnits="userSpaceOnUse">
            <stop offset="0%" stopColor="#94A8FF" />
            <stop offset="32%" stopColor="#C8A2FF" />
            <stop offset="65%" stopColor="#8EE3F5" />
            <stop offset="100%" stopColor="#FFC79A" />
          </linearGradient>
        </defs>
        <rect x="0.75" y="0.75" width="22.5" height="22.5" rx="6" stroke="url(#web-summon-foil)" strokeWidth="1.5" />
      </svg>
      <svg width="13" height="13" viewBox="0 0 16 16" fill="none" style={{ position: 'relative', zIndex: 1 }}>
        <path
          d="M11.6 4.7C11.6 3.55 10.1 2.75 8.1 2.75C6.1 2.75 4.75 3.6 4.75 4.85C4.75 6.05 5.85 6.65 8.05 7.15C10.35 7.65 11.75 8.35 11.75 10.05C11.75 11.75 10.25 12.85 8.0 12.85C5.75 12.85 4.35 11.95 4.25 10.55"
          stroke="currentColor"
          strokeWidth="1.85"
          strokeLinecap="round"
        />
      </svg>
    </span>
  );
}

const NAV_ITEMS = [
  { path: '/', label: 'Overview' },
  { path: '/security', label: 'Security' },
  { path: '/devices', label: 'Devices' },
  { path: '/billing', label: 'Billing' },
  { path: '/data', label: 'Data & Danger Zone' }
] as const;

export function App() {
  const [pathname, setPathname] = useState<string>(() => window.location.pathname || '/');
  const [profile, setProfile] = useState<AccountProfile | null>(null);
  const [profileRefreshTick, setProfileRefreshTick] = useState(0);
  const [isPreview, setIsPreview] = useState(false);
  const [loading, setLoading] = useState(true);
  const [authError, setAuthError] = useState<string | null>(null);

  const navigate = useCallback((nextPath: string, preserveError = false) => {
    if (window.location.pathname !== nextPath) {
      window.history.pushState({}, '', nextPath);
    }
    if (!preserveError) {
      setAuthError(null);
    }
    setPathname(nextPath);
  }, []);

  useEffect(() => {
    const onPopState = () => setPathname(window.location.pathname || '/');
    window.addEventListener('popstate', onPopState);
    return () => window.removeEventListener('popstate', onPopState);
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

  if (pathname === '/verify') {
    return <VerifyPage onNavigate={navigate} />;
  }

  if (pathname === '/reset-password') {
    return <ResetPasswordPage onNavigate={navigate} />;
  }

  if (isAuthConfigured() && !getAccessToken() && !loading) {
    return (
      <main className="centered-page">
        <section className="auth-card">
          <div className="brand-mark">
            <SummonLogoMark />
            <span>summon</span>
            <span className="brand-badge">Account</span>
          </div>
          <div className="stack-sm">
            <h1 className="page-title">Sign in to manage your account</h1>
            <p className="muted">
              Manage linked sign-in methods, active devices, billing, and portable workspace
              backups.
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
            onClick={() => void startAuthorize({ returnTo: pathname })}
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
          <BillingPage profile={profile} />
        ) : pathname === '/data' ? (
          <DataDangerPage profile={profile} />
        ) : (
          <OverviewPage profile={profile} onProfileChange={setProfile} onNavigate={navigate} />
        )}
      </main>
    </div>
  );
}

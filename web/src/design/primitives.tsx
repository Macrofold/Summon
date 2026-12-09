import type { ButtonHTMLAttributes, ReactNode } from 'react';
import { useThemePreference, type ThemePreference } from './theme';

/** Official Summon Lumen foil-key mark (`⌃` over `␣`) + Space Grotesk 600 wordmark. */
export function BrandLockup({
  badge,
  href,
  onClick,
}: {
  badge?: string;
  href?: string;
  onClick?: () => void;
}) {
  const content = (
    <>
      <span className="lumen-brand-key" aria-hidden="true">
        <span className="lumen-brand-key-foil" />
        <span className="lumen-brand-key-face">
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none">
            <path
              d="M7.5 10.5L12 6L16.5 10.5"
              stroke="currentColor"
              strokeWidth="2"
              strokeLinecap="round"
              strokeLinejoin="round"
            />
            <path
              d="M5 14V18H19V14"
              stroke="currentColor"
              strokeWidth="2"
              strokeLinecap="round"
              strokeLinejoin="round"
            />
          </svg>
        </span>
      </span>
      <span>summon</span>
      {badge && <span className="lumen-brand-tag">{badge}</span>}
    </>
  );

  if (href) {
    return (
      <a
        href={href}
        className="lumen-brand"
        onClick={(e) => {
          if (onClick) {
            e.preventDefault();
            onClick();
          }
        }}
      >
        {content}
      </a>
    );
  }

  return <div className="lumen-brand">{content}</div>;
}

export function ThemeSwitcher() {
  const { preference, setPreference } = useThemePreference();

  const items: ReadonlyArray<{ id: ThemePreference; label: string; icon: ReactNode }> = [
    {
      id: 'light',
      label: 'Light theme',
      icon: (
        <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
          <circle cx="12" cy="12" r="4" />
          <path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41" />
        </svg>
      ),
    },
    {
      id: 'system',
      label: 'System theme',
      icon: (
        <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
          <rect x="2" y="3" width="20" height="14" rx="2" />
          <path d="M8 21h8M12 17v4" />
        </svg>
      ),
    },
    {
      id: 'dark',
      label: 'Dark theme',
      icon: (
        <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
          <path d="M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z" />
        </svg>
      ),
    },
  ];

  return (
    <div className="lumen-theme-switch" role="group" aria-label="Appearance mode">
      {items.map((item) => (
        <button
          key={item.id}
          type="button"
          className={`lumen-theme-btn${preference === item.id ? ' is-active' : ''}`}
          aria-pressed={preference === item.id}
          aria-label={item.label}
          title={item.label}
          onClick={() => setPreference(item.id)}
        >
          {item.icon}
        </button>
      ))}
    </div>
  );
}

export function PageHeader({
  eyebrow,
  title,
  description,
  action,
}: {
  eyebrow?: string;
  title: string;
  description?: string;
  action?: ReactNode;
}) {
  return (
    <header className="lumen-page-header">
      <div className="lumen-stack-sm">
        {eyebrow && <span className="lumen-eyebrow">{eyebrow}</span>}
        <h1 className="lumen-page-title">{title}</h1>
        {description && <p className="lumen-muted">{description}</p>}
      </div>
      {action}
    </header>
  );
}

export function Card({
  variant = 'default',
  labelledBy,
  role,
  ariaLive,
  children,
}: {
  variant?: 'default' | 'featured' | 'danger';
  labelledBy?: string;
  role?: string;
  ariaLive?: 'polite' | 'assertive';
  children: ReactNode;
}) {
  const cls =
    variant === 'featured'
      ? 'lumen-card lumen-card--featured'
      : variant === 'danger'
        ? 'lumen-card lumen-card--danger'
        : 'lumen-card';
  return (
    <section className={cls} aria-labelledby={labelledBy} role={role} aria-live={ariaLive}>
      {children}
    </section>
  );
}

export function Badge({
  tone = 'neutral',
  children,
}: {
  tone?: 'neutral' | 'accent' | 'success' | 'amber' | 'danger';
  children: ReactNode;
}) {
  const cls = tone === 'neutral' ? 'lumen-badge' : `lumen-badge lumen-badge--${tone}`;
  return <span className={cls}>{children}</span>;
}

export function AlertBanner({
  tone = 'info',
  role,
  action,
  children,
}: {
  tone?: 'info' | 'amber' | 'danger' | 'success';
  role?: 'status' | 'alert';
  action?: ReactNode;
  children: ReactNode;
}) {
  const cls = tone === 'info' ? 'lumen-banner' : `lumen-banner lumen-banner--${tone}`;
  const effectiveRole = role ?? (tone === 'danger' ? 'alert' : 'status');
  return (
    <div className={cls} role={effectiveRole}>
      <span>{children}</span>
      {action}
    </div>
  );
}

export interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: 'default' | 'primary' | 'danger' | 'danger-outline';
  size?: 'md' | 'sm';
  fullWidth?: boolean;
}

export function Button({
  variant = 'default',
  size = 'md',
  fullWidth = false,
  className = '',
  type = 'button',
  ...rest
}: ButtonProps) {
  const parts = ['lumen-btn'];
  if (variant !== 'default') parts.push(`lumen-btn--${variant}`);
  if (size === 'sm') parts.push('lumen-btn--sm');
  if (fullWidth) parts.push('lumen-btn--full');
  if (className) parts.push(className);
  return <button type={type} className={parts.join(' ')} {...rest} />;
}

export function ProgressMeter({ percent, label }: { percent: number; label?: string }) {
  const clamped = Math.min(100, Math.max(0, percent));
  return (
    <div
      className="lumen-meter-track"
      role="progressbar"
      aria-label={label}
      aria-valuenow={clamped}
      aria-valuemin={0}
      aria-valuemax={100}
    >
      <div className="lumen-meter-fill" style={{ width: `${Math.max(clamped, 1)}%` }} />
    </div>
  );
}

export function ProviderIcon({ provider }: { provider: 'auth0' | 'google-oauth2' | 'apple' }) {
  if (provider === 'google-oauth2') {
    return (
      <span className="lumen-icon-well" aria-hidden="true">
        <svg width="16" height="16" viewBox="0 0 24 24">
          <path fill="#4285F4" d="M21.8 12.23c0-.72-.06-1.41-.18-2.08H12v3.94h5.5a4.7 4.7 0 0 1-2.04 3.09v2.56h3.3c1.93-1.78 3.04-4.4 3.04-7.51Z" />
          <path fill="#34A853" d="M12 22c2.76 0 5.07-.91 6.76-2.47l-3.3-2.56c-.91.61-2.08.98-3.46.98-2.66 0-4.91-1.8-5.72-4.21H2.87v2.64A10.2 10.2 0 0 0 12 22Z" />
          <path fill="#FBBC05" d="M6.28 13.74A6.13 6.13 0 0 1 5.96 12c0-.6.11-1.19.32-1.74V7.62H2.87A10.2 10.2 0 0 0 1.8 12c0 1.65.4 3.21 1.07 4.38l3.41-2.64Z" />
          <path fill="#EA4335" d="M12 6.05c1.5 0 2.85.52 3.91 1.53l2.93-2.93C17.06 2.99 14.76 2 12 2a10.2 10.2 0 0 0-9.13 5.62l3.41 2.64C7.09 7.85 9.34 6.05 12 6.05Z" />
        </svg>
      </span>
    );
  }
  if (provider === 'apple') {
    return (
      <span className="lumen-icon-well" aria-hidden="true">
        <svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor">
          <path d="M16.37 12.68c-.02-2.1 1.72-3.12 1.8-3.17-.98-1.43-2.51-1.63-3.05-1.65-1.29-.13-2.53.76-3.19.76-.66 0-1.67-.74-2.75-.72-1.41.02-2.72.82-3.45 2.09-1.48 2.57-.38 6.37 1.06 8.45.7 1.02 1.54 2.16 2.64 2.12 1.06-.04 1.46-.68 2.74-.68 1.28 0 1.64.68 2.76.66 1.14-.02 1.86-1.03 2.55-2.05.81-1.18 1.14-2.32 1.16-2.38-.03-.01-2.25-.86-2.27-3.43ZM14.27 6.35c.58-.71.98-1.69.87-2.67-.84.03-1.86.56-2.46 1.26-.54.62-1.01 1.62-.88 2.58.94.07 1.89-.47 2.47-1.17Z" />
        </svg>
      </span>
    );
  }
  return (
    <span className="lumen-icon-well" aria-hidden="true">
      <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
        <rect x="3" y="5" width="18" height="14" rx="2" />
        <path d="m3 7 9 6 9-6" />
      </svg>
    </span>
  );
}

export function PlatformIcon({ edition, osVersion }: { edition: string; osVersion: string }) {
  const combined = `${edition} ${osVersion}`.toLowerCase();
  const isWindows = combined.includes('win');
  return (
    <span className="lumen-icon-well" aria-hidden="true">
      {isWindows ? (
        <svg width="15" height="15" viewBox="0 0 24 24" fill="currentColor">
          <path d="M3 5.5 10.5 4.4V11.5H3V5.5Zm8.5-1.25L21 3V11.5H11.5V4.25ZM3 12.5H10.5V19.6L3 18.5V12.5Zm8.5 0H21V21L11.5 19.75V12.5Z" />
        </svg>
      ) : (
        <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
          <rect x="3" y="4" width="18" height="12" rx="2" />
          <path d="M2 20h20" />
        </svg>
      )}
    </span>
  );
}

export interface PortalNavItem {
  readonly path: string;
  readonly label: string;
}

export function PortalLayout({
  navItems,
  currentPath,
  onNavigate,
  userEmail,
  onSignOut,
  children,
}: {
  navItems: readonly PortalNavItem[];
  currentPath: string;
  onNavigate: (path: string) => void;
  userEmail?: string;
  onSignOut?: () => void;
  children: ReactNode;
}) {
  return (
    <div className="lumen-shell">
      <header className="lumen-header">
        <div className="lumen-header-inner">
          <BrandLockup badge="Account" href="/" onClick={() => onNavigate('/')} />
          <div className="lumen-row">
            {userEmail && <span className="lumen-user-email">{userEmail}</span>}
            <ThemeSwitcher />
            {onSignOut && (
              <Button size="sm" onClick={onSignOut}>
                Sign Out
              </Button>
            )}
          </div>
        </div>
        <nav className="lumen-header-nav" aria-label="Account sections">
          {navItems.map((item) => (
            <button
              key={item.path}
              type="button"
              className={`lumen-nav-tab${currentPath === item.path ? ' is-active' : ''}`}
              aria-current={currentPath === item.path ? 'page' : undefined}
              onClick={() => onNavigate(item.path)}
            >
              {item.label}
            </button>
          ))}
        </nav>
      </header>

      <main className="lumen-main">{children}</main>

      <footer className="lumen-footer">
        <div className="lumen-footer-inner">
          <span>Summon by Macrofold · Local-first desktop workbench</span>
          <div className="lumen-footer-links">
            <a href="https://getsummon.app">getsummon.app</a>
            <a href="https://getsummon.app/download">Download</a>
            <a href="https://getsummon.app/privacy">Privacy</a>
            <a href="https://getsummon.app/terms">Terms</a>
            <a href="mailto:support@getsummon.app">Support</a>
          </div>
        </div>
      </footer>
    </div>
  );
}

export function AuthShell({ children }: { children: ReactNode }) {
  return (
    <main className="lumen-auth-shell">
      <div className="lumen-auth-topbar">
        <BrandLockup badge="Account" href="https://getsummon.app" />
        <ThemeSwitcher />
      </div>
      <section className="lumen-auth-card">{children}</section>
      <footer className="lumen-auth-footer">
        <span>Optional — Summon works 100% locally without an account.</span>
        <div className="lumen-row" style={{ justifyContent: 'center', gap: 14 }}>
          <a href="https://getsummon.app">getsummon.app</a>
          <a href="https://getsummon.app/privacy">Privacy</a>
          <a href="https://getsummon.app/terms">Terms</a>
        </div>
      </footer>
    </main>
  );
}

import { useState } from 'react';
import { portalApi, type AccountProfile } from '../api/client';

interface BillingPageProps {
  profile: AccountProfile;
}

function formatDate(iso: string | null): string {
  if (!iso) return '—';
  return new Date(iso).toLocaleDateString(undefined, {
    year: 'numeric',
    month: 'short',
    day: 'numeric'
  });
}

function daysRemaining(iso: string | null): number | null {
  if (!iso) return null;
  const diff = new Date(iso).getTime() - Date.now();
  return Math.max(0, Math.ceil(diff / (24 * 60 * 60 * 1000)));
}

export function BillingPage({ profile }: BillingPageProps) {
  const [busyAction, setBusyAction] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const searchParams = new URLSearchParams(window.location.search);
  const searchStatus = searchParams.get('status');
  const searchSku = searchParams.get('sku');
  const ent = profile.entitlement;
  const hasPermanentPro = Boolean(ent.proUnlockedPermanently);
  const hasCloudSync = Boolean(ent.hasCloudSync ?? ent.isSyncAllowed);
  const hasStripeCustomer = Boolean(ent.hasStripeCustomer || ent.source === 'stripe');
  const isActiveTrial = ent.source === 'trial' && hasCloudSync;
  const trialDays = isActiveTrial ? daysRemaining(ent.trialEndsAt) : null;

  async function launchCheckout(sku: 'pro_lifetime' | 'cloud_sync_monthly' | 'cloud_sync_annual') {
    setBusyAction(sku);
    setError(null);
    try {
      const { url } = await portalApi.createStripeCheckout(sku);
      if (!url.startsWith('https://')) {
        throw new Error('Unexpected checkout redirect URL.');
      }
      window.location.assign(url);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to start checkout.');
      setBusyAction(null);
    }
  }

  async function launchPortal() {
    setBusyAction('portal');
    setError(null);
    try {
      const { url } = await portalApi.createStripePortal();
      if (!url.startsWith('https://')) {
        throw new Error('Unexpected billing portal redirect URL.');
      }
      window.location.assign(url);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to open billing portal.');
      setBusyAction(null);
    }
  }

  return (
    <>
      <header className="page-header">
        <h1 className="page-title">Billing &amp; Plan</h1>
        <p className="muted">
          Own Summon Pro permanently with a single $29 payment, and optionally add $3.99/month
          Personal Cloud Sync across macOS and Windows. Cancelling Cloud Sync never revokes a
          one-time Pro unlock.
        </p>
      </header>

      {searchStatus === 'success' && (
        <div className="banner" role="status">
          <span>
            {searchSku === 'pro_lifetime'
              ? 'Summon Pro ($29 one-time) is now permanently unlocked on your account. Return to Summon on your computer to apply it immediately.'
              : 'Cloud Sync subscription confirmed. Return to Summon on your computer to apply your updated entitlement immediately.'}
          </span>
        </div>
      )}

      {searchStatus === 'canceled' && (
        <div className="banner" role="status">
          <span>Checkout was canceled. No charges were made.</span>
        </div>
      )}

      {error && (
        <div className="banner banner-danger" role="alert">
          <span>{error}</span>
        </div>
      )}

      {/* Card 1: $29 One-Time Summon Pro Unlock */}
      <section className="card" aria-labelledby="pro-lifetime-heading">
        <div className="row-between">
          <div className="stack-sm" style={{ gap: 2 }}>
            <div className="row-gap">
              <h2 id="pro-lifetime-heading" className="section-title">
                Summon Pro — $29 One-Time
              </h2>
              {hasPermanentPro ? (
                <span className="pill pill-success">Unlocked Permanently</span>
              ) : hasCloudSync ? (
                <span className="pill">Included with Active Sync / Trial</span>
              ) : (
                <span className="pill">Not Purchased</span>
              )}
            </div>
            <p className="muted">
              Permanent local Pro unlock across macOS &amp; Windows: unlimited workspaces &amp; cards,
              Launcher, Macro, File Board, AI Task &amp; Quick Chat cards, Git Worktree orchestration,
              Hold-to-Peek, Tear-Off Pinning, Spatial Zones, App Auto-Switching, Inline Placeholders &amp;
              Presets, all 18+ themes + Theme Studio, and Live Token Counter.
            </p>
          </div>
        </div>

        <hr className="divider" />

        {hasPermanentPro ? (
          <div className="row-between">
            <p className="muted">
              Your $29 one-time Summon Pro license is permanently linked to your account. No recurring fee required.
            </p>
            {hasStripeCustomer && (
              <button
                type="button"
                className="btn"
                disabled={busyAction === 'portal'}
                onClick={() => void launchPortal()}
              >
                {busyAction === 'portal' ? 'Opening…' : 'View Receipts & Billing'}
              </button>
            )}
          </div>
        ) : (
          <div className="row-between">
            <span className="muted">Pay once, keep forever — works 100% offline.</span>
            <button
              type="button"
              className="btn btn-primary"
              disabled={busyAction !== null}
              onClick={() => void launchCheckout('pro_lifetime')}
            >
              {busyAction === 'pro_lifetime' ? 'Redirecting…' : 'Buy Summon Pro ($29 One-Time)'}
            </button>
          </div>
        )}
      </section>

      {/* Card 2: Optional $3.99/mo Personal Cloud Sync */}
      <section className="card" aria-labelledby="cloud-sync-heading">
        <div className="row-between">
          <div className="stack-sm" style={{ gap: 2 }}>
            <div className="row-gap">
              <h2 id="cloud-sync-heading" className="section-title">
                Personal Cloud Sync — $3.99 / month (Optional)
              </h2>
              {isActiveTrial && trialDays !== null && (
                <span className="pill pill-success">14-Day Trial · {trialDays} days left</span>
              )}
              {ent.source === 'apple_iap' && hasCloudSync && (
                <span className="pill">Mac App Store</span>
              )}
              {ent.source === 'stripe' && hasCloudSync && (
                <span className="pill pill-success">
                  {ent.status === 'grace_period' ? 'Payment Retry (Grace Period)' : 'Active (Stripe)'}
                </span>
              )}
              {ent.status === 'grace_period' && ent.source !== 'stripe' && (
                <span className="pill pill-amber">Payment Issue — Grace Period</span>
              )}
              {ent.status === 'lapsed' && (
                <span className="pill pill-amber">Cloud Sync Paused</span>
              )}
            </div>
            {ent.status === 'grace_period' && (
              <div className="banner banner-amber" role="alert" style={{ marginTop: 8 }}>
                <span>
                  Your latest Cloud Sync renewal payment failed. Update your payment method before{' '}
                  {formatDate(ent.currentPeriodEnd)} to avoid interrupting cross-device sync.
                </span>
              </div>
            )}
            <p className="muted">
              {isActiveTrial && ent.trialEndsAt
                ? `Your free 14-day Cloud Sync + Pro trial runs through ${formatDate(ent.trialEndsAt)}.`
                : hasCloudSync && ent.currentPeriodEnd
                  ? `Continuous cross-device sync & 90-day Version History active through ${formatDate(ent.currentPeriodEnd)}.`
                  : ent.cloudArchiveUntil
                    ? `Cloud Sync is paused. Your cloud data stays archived and exportable until ${formatDate(ent.cloudArchiveUntil)}.`
                    : 'Optional encrypted cross-device sync across macOS & Windows, 2 GB cloud asset storage, 90-day Version History & 30-day Trash.'}
            </p>
          </div>
        </div>

        <hr className="divider" />

        {ent.source === 'apple_iap' && hasCloudSync ? (
          <div className="row-between">
            <p className="muted">
              Your Cloud Sync subscription is managed through Apple App Store Subscriptions.
            </p>
            <a
              href="https://apps.apple.com/account/subscriptions"
              target="_blank"
              rel="noreferrer"
              className="btn"
            >
              Manage in Apple Account ↗
            </a>
          </div>
        ) : ent.source === 'stripe' && hasCloudSync ? (
          <div className="row-between">
            <p className="muted">Update your card, download invoices, or cancel anytime.</p>
            <button
              type="button"
              className="btn btn-primary"
              disabled={busyAction === 'portal'}
              onClick={() => void launchPortal()}
            >
              {busyAction === 'portal' ? 'Opening…' : 'Manage Billing & Invoices'}
            </button>
          </div>
        ) : (
          <div className="row-between">
            <span className="muted">Cancel anytime — local workspaces &amp; Pro unlock stay intact.</span>
            <div className="row-gap">
              <button
                type="button"
                className="btn"
                disabled={busyAction !== null}
                onClick={() => void launchCheckout('cloud_sync_monthly')}
              >
                {busyAction === 'cloud_sync_monthly' ? 'Redirecting…' : 'Monthly ($3.99/mo)'}
              </button>
              <button
                type="button"
                className="btn btn-primary"
                disabled={busyAction !== null}
                onClick={() => void launchCheckout('cloud_sync_annual')}
              >
                {busyAction === 'cloud_sync_annual' ? 'Redirecting…' : 'Annual ($39.99/yr)'}
              </button>
            </div>
          </div>
        )}
      </section>
    </>
  );
}

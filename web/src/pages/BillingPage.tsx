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

  const searchStatus = new URLSearchParams(window.location.search).get('status');
  const ent = profile.entitlement;
  const trialDays = ent.source === 'trial' ? daysRemaining(ent.trialEndsAt) : null;

  async function launchCheckout(interval: 'monthly' | 'annual') {
    setBusyAction(interval);
    setError(null);
    try {
      const { url } = await portalApi.createStripeCheckout(interval);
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
          One Summon Pro entitlement unlocks unlimited workspaces, cards, Personal Cloud Sync, and
          90-day Version History across Mac App Store, Summon Direct, and Windows.
        </p>
      </header>

      {searchStatus === 'success' && (
        <div className="banner" role="status">
          <span>Subscription active. Return to Summon on your computer to sync right away.</span>
        </div>
      )}

      {error && (
        <div className="banner banner-danger" role="alert">
          <span>{error}</span>
        </div>
      )}

      <section className="card" aria-labelledby="plan-heading">
        <div className="row-between">
          <div className="stack-sm" style={{ gap: 2 }}>
            <div className="row-gap">
              <h2 id="plan-heading" className="section-title">
                {ent.isProOrTrial ? 'Summon Pro' : 'Summon Basic'}
              </h2>
              {ent.source === 'trial' && trialDays !== null && (
                <span className="pill pill-success">14-Day Trial · {trialDays} days left</span>
              )}
              {ent.source === 'apple_iap' && (
                <span className="pill">Mac App Store</span>
              )}
              {ent.source === 'stripe' && (
                <span className="pill">Direct / Web (Stripe)</span>
              )}
              {ent.status === 'lapsed' && (
                <span className="pill pill-amber">Plan Expired</span>
              )}
            </div>
            <p className="muted">
              {ent.source === 'trial' && ent.trialEndsAt
                ? `Your free Pro trial runs through ${formatDate(ent.trialEndsAt)}.`
                : ent.isProOrTrial && ent.currentPeriodEnd
                  ? `Current billing period ends ${formatDate(ent.currentPeriodEnd)}.`
                  : ent.cloudArchiveUntil
                    ? `Cloud Sync is paused. Your cloud data stays archived and exportable until ${formatDate(ent.cloudArchiveUntil)}.`
                    : 'Basic includes up to 3 workspaces and 50 cards locally.'}
            </p>
          </div>
        </div>

        <hr className="divider" />

        {ent.source === 'apple_iap' && ent.isProOrTrial ? (
          <div className="row-between">
            <p className="muted">
              Your subscription is billed and managed through Apple App Store Subscriptions.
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
        ) : ent.source === 'stripe' && ent.isProOrTrial ? (
          <div className="row-between">
            <p className="muted">Update your card, download receipts, or change billing interval.</p>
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
          <div className="stack-sm" style={{ gap: 12 }}>
            <p className="muted">
              Upgrade to Pro for unlimited workspaces &amp; cards, continuous Personal Cloud Sync
              (2 GB storage), 90-day Version History, and 200 pinned Named Versions per card.
            </p>
            <div className="row-gap">
              <button
                type="button"
                className="btn btn-primary"
                disabled={busyAction !== null}
                onClick={() => void launchCheckout('annual')}
              >
                {busyAction === 'annual' ? 'Redirecting…' : 'Upgrade to Pro (Annual)'}
              </button>
              <button
                type="button"
                className="btn"
                disabled={busyAction !== null}
                onClick={() => void launchCheckout('monthly')}
              >
                {busyAction === 'monthly' ? 'Redirecting…' : 'Upgrade Monthly'}
              </button>
            </div>
          </div>
        )}
      </section>
    </>
  );
}

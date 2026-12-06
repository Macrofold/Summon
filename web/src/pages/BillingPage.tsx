import { useCallback, useEffect, useRef, useState } from 'react';
import {
  isLiveApiMode,
  portalApi,
  type AccountProfile,
  type BillingSku
} from '../api/client';

interface BillingPageProps {
  profile: AccountProfile;
  search: string;
  onProfileChange: (next: AccountProfile) => void;
  onReplaceUrl: (nextUrl: string) => void;
}

const VALID_SKUS = new Set<BillingSku>([
  'pro_lifetime',
  'cloud_sync_monthly',
  'cloud_sync_annual'
]);

function parseSku(raw: string | null): BillingSku | null {
  return raw && VALID_SKUS.has(raw as BillingSku) ? (raw as BillingSku) : null;
}

function formatDate(iso: string | null): string {
  if (!iso) return '—';
  return new Date(iso).toLocaleDateString(undefined, {
    year: 'numeric',
    month: 'short',
    day: 'numeric'
  });
}

function isPurchaseReflected(sku: BillingSku | null, profile: AccountProfile): boolean {
  if (sku === 'pro_lifetime') return profile.entitlement.proUnlockedPermanently;
  if (sku === 'cloud_sync_monthly' || sku === 'cloud_sync_annual') {
    return profile.entitlement.hasCloudSync;
  }
  return profile.entitlement.hasLocalPro || profile.entitlement.hasCloudSync;
}

export function BillingPage({ profile, search, onProfileChange, onReplaceUrl }: BillingPageProps) {
  const [busyAction, setBusyAction] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [alreadyOwnedProBanner, setAlreadyOwnedProBanner] = useState(false);
  const [fallbackReceiptUrl, setFallbackReceiptUrl] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [pollingStatus, setPollingStatus] = useState<'idle' | 'polling' | 'confirmed' | 'pending'>(
    'idle'
  );
  const autoCheckoutHandledRef = useRef<string | null>(null);
  const profileRef = useRef(profile);
  profileRef.current = profile;

  const params = new URLSearchParams(search);
  const checkoutIntent = parseSku(params.get('checkout'));
  const returnStatus = params.get('status');
  const returnSku = parseSku(params.get('sku'));
  const ent = profile.entitlement;

  const launchCheckout = useCallback(async (sku: BillingSku) => {
    setBusyAction(sku);
    setError(null);
    setNotice(null);
    setAlreadyOwnedProBanner(false);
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
  }, []);

  const refreshProfile = useCallback(async () => {
    setBusyAction('refresh');
    setError(null);
    try {
      const res = await portalApi.getMe();
      onProfileChange(res.data);
      if (isPurchaseReflected(returnSku, res.data)) {
        setPollingStatus('confirmed');
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to refresh account status.');
    } finally {
      setBusyAction(null);
    }
  }, [onProfileChange, returnSku]);

  // Auto-checkout handoff for `account.getsummon.app/billing?checkout=<sku>` with loop guard + duplicate prevention.
  useEffect(() => {
    if (!checkoutIntent) return;
    if (autoCheckoutHandledRef.current === search) return;
    autoCheckoutHandledRef.current = search;

    // Strip `?checkout=...` immediately (and keep React search state synced) so Back button never loops.
    onReplaceUrl('/billing');

    if (checkoutIntent === 'pro_lifetime' && ent.proUnlockedPermanently) {
      setAlreadyOwnedProBanner(true);
      setNotice(null);
      return;
    }
    if (checkoutIntent === 'cloud_sync_monthly' || checkoutIntent === 'cloud_sync_annual') {
      if (ent.source === 'apple_iap' && ent.hasCloudSync) {
        setNotice('Your Cloud Sync subscription is currently managed via the Mac App Store.');
        return;
      }
      if (ent.hasCloudSync) {
        setNotice(
          'Summon Cloud Sync is already active on this account. Use Manage Billing & Invoices below to switch intervals.'
        );
        return;
      }
    }

    if (!isLiveApiMode()) {
      setNotice(
        `Preview mode: checkout intent "${checkoutIntent}" detected (connect live API + Auth0 to redirect to Stripe).`
      );
      return;
    }

    void launchCheckout(checkoutIntent);
  }, [
    checkoutIntent,
    ent.hasCloudSync,
    ent.proUnlockedPermanently,
    ent.source,
    launchCheckout,
    onReplaceUrl,
    search
  ]);

  // Bounded post-checkout short-poll (`1 s` interval, max `5` attempts) without restarting on `onProfileChange`.
  useEffect(() => {
    if (returnStatus !== 'success') return;
    if (isPurchaseReflected(returnSku, profileRef.current) || !isLiveApiMode()) {
      setPollingStatus('confirmed');
      return;
    }

    let cancelled = false;
    setPollingStatus('polling');

    (async () => {
      for (let attempt = 0; attempt < 5; attempt++) {
        await new Promise((resolve) => setTimeout(resolve, 1000));
        if (cancelled) return;
        try {
          const res = await portalApi.getMe();
          if (cancelled) return;
          onProfileChange(res.data);
          if (isPurchaseReflected(returnSku, res.data)) {
            setPollingStatus('confirmed');
            return;
          }
        } catch {
          // Retry until bounded 5-second poll window completes.
        }
      }
      if (!cancelled) {
        setPollingStatus('pending');
      }
    })();

    return () => {
      cancelled = true;
    };
  }, [onProfileChange, returnSku, returnStatus]);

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

  async function openProReceipt() {
    setBusyAction('receipt');
    setError(null);
    setFallbackReceiptUrl(null);
    // Pre-open blank tab synchronously within the click gesture so Safari/Chrome popup blockers allow it.
    const popup = window.open('', '_blank');
    if (popup) {
      popup.opener = null;
    }
    try {
      const { receiptUrl } = await portalApi.getProReceiptUrl();
      if (popup && !popup.closed) {
        popup.location.assign(receiptUrl);
      } else {
        setFallbackReceiptUrl(receiptUrl);
      }
    } catch (err) {
      if (popup && !popup.closed) {
        popup.close();
      }
      setError(err instanceof Error ? err.message : 'Unable to load payment receipt.');
    } finally {
      setBusyAction(null);
    }
  }

  return (
    <>
      <header className="page-header">
        <h1 className="page-title">Billing &amp; Plan</h1>
        <p className="muted">
          Start free with 1 workspace and 15 cards (all local features included). Unlock unlimited
          local boards once with Summon Pro, or add optional Personal Cloud Sync across Mac and
          Windows.
        </p>
      </header>

      {returnStatus === 'success' && (
        <section className="card" role="status" aria-live="polite">
          <div className="stack-sm" style={{ gap: 10 }}>
            <strong>
              {pollingStatus === 'polling'
                ? 'Confirming your purchase…'
                : pollingStatus === 'pending'
                  ? 'Payment received — finishing activation…'
                  : returnSku === 'pro_lifetime'
                    ? 'Summon Pro is permanently unlocked!'
                    : 'Summon Cloud Sync is active!'}
            </strong>
            <p className="muted">
              {pollingStatus === 'pending'
                ? 'Your payment went through and your entitlement will finish syncing in a few seconds.'
                : 'Open Summon on your computer to refresh your account automatically, or download the installer below.'}
            </p>
            <div className="row-gap" style={{ flexWrap: 'wrap' }}>
              <a href="summon://billing/refresh" className="btn btn-primary">
                Open Summon
              </a>
              <a
                href="https://getsummon.app/download/mac"
                target="_blank"
                rel="noreferrer"
                className="btn"
              >
                Download for Mac (Direct)
              </a>
              <a
                href="https://getsummon.app/download/windows"
                target="_blank"
                rel="noreferrer"
                className="btn"
              >
                Download for Windows
              </a>
              {pollingStatus === 'pending' && (
                <button
                  type="button"
                  className="btn"
                  disabled={busyAction === 'refresh'}
                  onClick={() => void refreshProfile()}
                >
                  {busyAction === 'refresh' ? 'Refreshing…' : 'Refresh Status'}
                </button>
              )}
            </div>
            {!profile.user.emailVerified && (
              <div className="banner banner-amber" style={{ marginTop: 4 }}>
                <span>
                  Your purchase is linked to <strong>{profile.user.email}</strong>. Verify your
                  email from your inbox when you&apos;re ready to start Cloud Sync.
                </span>
              </div>
            )}
          </div>
        </section>
      )}

      {returnStatus === 'canceled' && (
        <div className="banner" role="status">
          <span>Checkout was canceled — no charge was made.</span>
        </div>
      )}

      {alreadyOwnedProBanner && (
        <section className="card" role="status" aria-live="polite">
          <div className="stack-sm" style={{ gap: 10 }}>
            <strong>Summon Pro is already permanently unlocked on {profile.user.email}</strong>
            <p className="muted">
              No second charge was made. Open Summon to refresh your unlock automatically, or
              download the latest installer below.
            </p>
            <div className="row-gap" style={{ flexWrap: 'wrap' }}>
              <a href="summon://billing/refresh" className="btn btn-primary">
                Open Summon
              </a>
              <a
                href="https://getsummon.app/download/mac"
                target="_blank"
                rel="noreferrer"
                className="btn"
              >
                Download for Mac (Direct)
              </a>
              <a
                href="https://getsummon.app/download/windows"
                target="_blank"
                rel="noreferrer"
                className="btn"
              >
                Download for Windows
              </a>
            </div>
          </div>
        </section>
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

      {/* Card 1: Summon Pro ($29 One-Time Permanent Unlock) */}
      <section className="card" aria-labelledby="pro-plan-heading">
        <div className="row-between">
          <div className="stack-sm" style={{ gap: 4 }}>
            <div className="row-gap">
              <h2 id="pro-plan-heading" className="section-title">
                Summon Pro
              </h2>
              <span className="mono muted">$29 one-time</span>
              {ent.proUnlockedPermanently ? (
                <span className="pill pill-success">Unlocked Permanently ✓</span>
              ) : ent.hasCloudSync ? (
                <span className="pill">Included with Cloud Sync</span>
              ) : (
                <span className="pill">Free Tier (1 workspace · 15 cards)</span>
              )}
            </div>
            <p className="muted">
              Unlimited local workspaces and cards forever, up to 500 local card revisions, and full
              offline access on Summon Direct (macOS) and Windows — no recurring fee.
            </p>
          </div>
        </div>

        <hr className="divider" />

        {ent.proUnlockedPermanently ? (
          <div className="row-between">
            <p className="muted">
              Permanently unlocked on this account. Stays active even if you never subscribe to or
              later cancel Cloud Sync.
            </p>
            <div className="row-gap">
              {fallbackReceiptUrl && (
                <a
                  href={fallbackReceiptUrl}
                  target="_blank"
                  rel="noreferrer"
                  className="btn btn-primary"
                >
                  Open Stripe Receipt ↗
                </a>
              )}
              <button
                type="button"
                className="btn"
                disabled={busyAction === 'receipt'}
                onClick={() => void openProReceipt()}
              >
                {busyAction === 'receipt' ? 'Opening Receipt…' : 'View Receipt ↗'}
              </button>
            </div>
          </div>
        ) : (
          <div className="row-between">
            <p className="muted">
              {ent.hasCloudSync
                ? 'Unlimited local workspaces are included while Cloud Sync is active — or buy Pro once to keep them permanently if you ever cancel.'
                : 'Pay once and keep unlimited local workspaces and cards forever.'}
            </p>
            <button
              type="button"
              className="btn btn-primary"
              disabled={busyAction !== null}
              onClick={() => void launchCheckout('pro_lifetime')}
            >
              {busyAction === 'pro_lifetime' ? 'Redirecting…' : 'Unlock Summon Pro — $29 One-Time'}
            </button>
          </div>
        )}
      </section>

      {/* Card 2: Personal Cloud Sync ($3.99/mo or $36/yr) */}
      <section className="card" aria-labelledby="sync-plan-heading">
        <div className="row-between">
          <div className="stack-sm" style={{ gap: 4 }}>
            <div className="row-gap" style={{ flexWrap: 'wrap' }}>
              <h2 id="sync-plan-heading" className="section-title">
                Personal Cloud Sync
              </h2>
              <span className="mono muted">$3.99/mo · $36/yr</span>
              {ent.hasCloudSync && ent.status === 'active' && (
                <span className="pill pill-success">
                  Active{ent.billingInterval === 'annual' ? ' (Annual)' : ent.billingInterval === 'monthly' ? ' (Monthly)' : ''}
                </span>
              )}
              {ent.hasCloudSync && ent.cancelAtPeriodEnd && (
                <span className="pill pill-amber">
                  Cancels on {formatDate(ent.currentPeriodEnd)}
                </span>
              )}
              {ent.status === 'grace_period' && (
                <span className="pill pill-amber">Payment Issue — Grace Period</span>
              )}
              {ent.source === 'apple_iap' && ent.hasCloudSync && (
                <span className="pill">Mac App Store</span>
              )}
              {ent.status === 'lapsed' && (
                <span className="pill pill-amber">Cloud Sync Lapsed</span>
              )}
            </div>
            <p className="muted">
              Continuous sync across macOS and Windows (2 GB encrypted cloud storage), 90-day Cloud
              Version History, 200 pinned Named Versions per card, and unlimited local workspaces
              while active.
            </p>
          </div>
        </div>

        {ent.status === 'grace_period' && (
          <div className="banner banner-amber" role="alert" style={{ marginTop: 12 }}>
            <span>
              Your last renewal payment failed. Cloud Sync stays active during the 7-day grace
              period until <strong>{formatDate(ent.currentPeriodEnd)}</strong>. Update your payment
              method to avoid interruption.
            </span>
          </div>
        )}

        {ent.status === 'lapsed' && ent.cloudArchiveUntil && (
          <div className="banner banner-amber" role="status" style={{ marginTop: 12 }}>
            <span>
              Cloud Sync is paused. Your cloud data remains archived and downloadable as{' '}
              <span className="mono">.summon.json</span> until{' '}
              <strong>{formatDate(ent.cloudArchiveUntil)}</strong>.
            </span>
          </div>
        )}

        <hr className="divider" />

        {ent.source === 'apple_iap' && ent.hasCloudSync ? (
          <div className="row-between">
            <p className="muted">
              Billed through Apple App Store Subscriptions
              {ent.currentPeriodEnd ? ` · renews ${formatDate(ent.currentPeriodEnd)}` : ''}.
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
        ) : ent.source === 'stripe' && ent.hasCloudSync ? (
          <div className="row-between">
            <p className="muted">
              {ent.cancelAtPeriodEnd
                ? `Access continues through ${formatDate(ent.currentPeriodEnd)}.`
                : ent.currentPeriodEnd
                  ? `Next billing date: ${formatDate(ent.currentPeriodEnd)}.`
                  : 'Update your card, download invoices, or switch between monthly and yearly.'}
            </p>
            <button
              type="button"
              className="btn btn-primary"
              disabled={busyAction === 'portal'}
              onClick={() => void launchPortal()}
            >
              {busyAction === 'portal'
                ? 'Opening…'
                : ent.status === 'grace_period'
                  ? 'Update Payment Method'
                  : 'Manage Billing & Invoices'}
            </button>
          </div>
        ) : (
          <div className="row-gap" style={{ flexWrap: 'wrap' }}>
            <button
              type="button"
              className="btn btn-primary"
              disabled={busyAction !== null}
              onClick={() => void launchCheckout('cloud_sync_annual')}
            >
              {busyAction === 'cloud_sync_annual'
                ? 'Redirecting…'
                : 'Subscribe Yearly — $36/yr (Save 25%)'}
            </button>
            <button
              type="button"
              className="btn"
              disabled={busyAction !== null}
              onClick={() => void launchCheckout('cloud_sync_monthly')}
            >
              {busyAction === 'cloud_sync_monthly'
                ? 'Redirecting…'
                : 'Subscribe Monthly — $3.99/mo'}
            </button>
            {ent.source === 'stripe' && (
              <button
                type="button"
                className="btn"
                disabled={busyAction === 'portal'}
                onClick={() => void launchPortal()}
              >
                {busyAction === 'portal' ? 'Opening…' : 'Billing History'}
              </button>
            )}
          </div>
        )}
      </section>
    </>
  );
}

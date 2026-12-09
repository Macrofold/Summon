import { useCallback, useEffect, useRef, useState } from 'react';
import {
  isLiveApiMode,
  portalApi,
  type AccountProfile,
  type BillingSku
} from '../api/client';
import {
  AlertBanner,
  Badge,
  Button,
  Card,
  PageHeader
} from '../design/primitives';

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
      <PageHeader
        eyebrow="Plans"
        title="Billing & Plan"
        description="Start free with 1 workspace and 15 cards (all local features included). Unlock unlimited local boards once with Summon Pro, or add optional Personal Cloud Sync across Mac and Windows."
      />

      {returnStatus === 'success' && (
        <Card variant="featured" role="status" ariaLive="polite">
          <div className="lumen-stack-sm" style={{ gap: 8 }}>
            <Badge tone="success">
              {pollingStatus === 'polling'
                ? 'Confirming purchase…'
                : pollingStatus === 'pending'
                  ? 'Payment received'
                  : 'Purchase confirmed'}
            </Badge>
            <h2 className="lumen-section-title">
              {pollingStatus === 'polling'
                ? 'Confirming your purchase…'
                : pollingStatus === 'pending'
                  ? 'Payment received — finishing activation…'
                  : returnSku === 'pro_lifetime'
                    ? 'Summon Pro is permanently unlocked!'
                    : 'Summon Cloud Sync is active!'}
            </h2>
            <p className="lumen-muted">
              {pollingStatus === 'pending'
                ? 'Your payment went through and your entitlement will finish syncing in a few seconds.'
                : 'Open Summon on your computer to refresh your account automatically, or download the latest desktop build.'}
            </p>
            <div className="lumen-row">
              <a href="summon://billing/refresh" className="lumen-btn lumen-btn--primary">
                Open Summon
              </a>
              <a
                href="https://getsummon.app/download"
                target="_blank"
                rel="noreferrer"
                className="lumen-btn"
              >
                Download for Mac &amp; Windows
              </a>
              {pollingStatus === 'pending' && (
                <Button disabled={busyAction === 'refresh'} onClick={() => void refreshProfile()}>
                  {busyAction === 'refresh' ? 'Refreshing…' : 'Refresh Status'}
                </Button>
              )}
            </div>
            {!profile.user.emailVerified && (
              <AlertBanner tone="amber">
                Your purchase is linked to <strong>{profile.user.email}</strong>. Verify your email
                from your inbox when you&apos;re ready to start Cloud Sync.
              </AlertBanner>
            )}
          </div>
        </Card>
      )}

      {returnStatus === 'canceled' && (
        <AlertBanner>Checkout was canceled — no charge was made.</AlertBanner>
      )}

      {alreadyOwnedProBanner && (
        <Card variant="featured" role="status" ariaLive="polite">
          <div className="lumen-stack-sm" style={{ gap: 8 }}>
            <h2 className="lumen-section-title">
              Summon Pro is already permanently unlocked on {profile.user.email}
            </h2>
            <p className="lumen-muted">
              No second charge was made. Open Summon to refresh your unlock automatically, or
              download the latest installer below.
            </p>
            <div className="lumen-row">
              <a href="summon://billing/refresh" className="lumen-btn lumen-btn--primary">
                Open Summon
              </a>
              <a
                href="https://getsummon.app/download"
                target="_blank"
                rel="noreferrer"
                className="lumen-btn"
              >
                Download for Mac &amp; Windows
              </a>
            </div>
          </div>
        </Card>
      )}

      {notice && <AlertBanner>{notice}</AlertBanner>}
      {error && <AlertBanner tone="danger">{error}</AlertBanner>}

      <div className="lumen-plan-grid">
        {/* Plan 1: Summon Pro ($29 One-Time Permanent Unlock) */}
        <Card variant={ent.proUnlockedPermanently ? 'featured' : 'default'} labelledBy="pro-plan-heading">
          <div className="lumen-row-between">
            <span className="lumen-eyebrow">One-Time Local Unlock</span>
            {ent.proUnlockedPermanently ? (
              <Badge tone="success">Unlocked Forever ✓</Badge>
            ) : ent.hasCloudSync ? (
              <Badge tone="accent">Included with Sync</Badge>
            ) : (
              <Badge>Free Tier</Badge>
            )}
          </div>

          <div className="lumen-stack-sm">
            <h2 id="pro-plan-heading" className="lumen-section-title">
              Summon Pro
            </h2>
            <div className="lumen-price-figure">
              $29 <span className="lumen-price-unit">/ once</span>
            </div>
            <p className="lumen-muted">
              Pay once and own unlimited local workspaces and cards forever across macOS and Windows.
            </p>
          </div>

          <ul className="lumen-feature-list">
            <li>
              <span className="lumen-feature-check">✓</span>
              <span>Unlimited local workspaces and cards forever</span>
            </li>
            <li>
              <span className="lumen-feature-check">✓</span>
              <span>Up to 500 local card revisions per card</span>
            </li>
            <li>
              <span className="lumen-feature-check">✓</span>
              <span>100% offline — yours even without Cloud Sync</span>
            </li>
          </ul>

          <div style={{ flex: 1 }} />
          <hr className="lumen-divider" />

          {ent.proUnlockedPermanently ? (
            <div className="lumen-row-between">
              <span className="lumen-muted" style={{ fontSize: 12.5 }}>
                Permanently attached to this account.
              </span>
              <div className="lumen-row">
                {fallbackReceiptUrl && (
                  <a
                    href={fallbackReceiptUrl}
                    target="_blank"
                    rel="noreferrer"
                    className="lumen-btn lumen-btn--primary lumen-btn--sm"
                  >
                    Open Receipt ↗
                  </a>
                )}
                <Button size="sm" disabled={busyAction === 'receipt'} onClick={() => void openProReceipt()}>
                  {busyAction === 'receipt' ? 'Opening…' : 'View Receipt ↗'}
                </Button>
              </div>
            </div>
          ) : (
            <Button
              variant="primary"
              fullWidth
              disabled={busyAction !== null}
              onClick={() => void launchCheckout('pro_lifetime')}
            >
              {busyAction === 'pro_lifetime' ? 'Redirecting…' : 'Unlock Summon Pro — $29 Once'}
            </Button>
          )}
        </Card>

        {/* Plan 2: Personal Cloud Sync ($3.99/mo or $36/yr) */}
        <Card variant={ent.hasCloudSync ? 'featured' : 'default'} labelledBy="sync-plan-heading">
          <div className="lumen-row-between">
            <span className="lumen-eyebrow">Optional Sync</span>
            <div className="lumen-row" style={{ gap: 6 }}>
              {ent.hasCloudSync && ent.status === 'active' && (
                <Badge tone="success">
                  Active{ent.billingInterval === 'annual' ? ' · Yearly' : ent.billingInterval === 'monthly' ? ' · Monthly' : ''}
                </Badge>
              )}
              {ent.hasCloudSync && ent.cancelAtPeriodEnd && (
                <Badge tone="amber">Ends {formatDate(ent.currentPeriodEnd)}</Badge>
              )}
              {ent.status === 'grace_period' && <Badge tone="amber">Grace Period</Badge>}
              {ent.source === 'apple_iap' && ent.hasCloudSync && <Badge>Mac App Store</Badge>}
              {ent.status === 'lapsed' && <Badge tone="amber">Paused</Badge>}
            </div>
          </div>

          <div className="lumen-stack-sm">
            <h2 id="sync-plan-heading" className="lumen-section-title">
              Personal Cloud Sync
            </h2>
            <div className="lumen-price-figure">
              $36 <span className="lumen-price-unit">/ year · or $3.99/mo</span>
            </div>
            <p className="lumen-muted">
              Continuous encrypted sync across macOS and Windows plus cloud revision history.
            </p>
          </div>

          <ul className="lumen-feature-list">
            <li>
              <span className="lumen-feature-check">✓</span>
              <span>Continuous sync across Mac &amp; Windows (2 GB vault)</span>
            </li>
            <li>
              <span className="lumen-feature-check">✓</span>
              <span>90-day cloud version history &amp; 30-day synced Trash</span>
            </li>
            <li>
              <span className="lumen-feature-check">✓</span>
              <span>Includes unlimited local workspaces while active</span>
            </li>
          </ul>

          {ent.status === 'grace_period' && (
            <AlertBanner tone="amber" role="alert">
              Last renewal payment failed. Sync stays active until{' '}
              <strong>{formatDate(ent.currentPeriodEnd)}</strong> — update your payment method.
            </AlertBanner>
          )}

          {ent.status === 'lapsed' && ent.cloudArchiveUntil && (
            <AlertBanner tone="amber">
              Sync is paused. Your archive stays downloadable as{' '}
              <span className="lumen-mono">.summon.json</span> until{' '}
              <strong>{formatDate(ent.cloudArchiveUntil)}</strong>.
            </AlertBanner>
          )}

          <div style={{ flex: 1 }} />
          <hr className="lumen-divider" />

          {ent.source === 'apple_iap' && ent.hasCloudSync ? (
            <div className="lumen-row-between">
              <span className="lumen-muted" style={{ fontSize: 12.5 }}>
                Billed via Apple{ent.currentPeriodEnd ? ` · renews ${formatDate(ent.currentPeriodEnd)}` : ''}
              </span>
              <a
                href="https://apps.apple.com/account/subscriptions"
                target="_blank"
                rel="noreferrer"
                className="lumen-btn lumen-btn--sm"
              >
                Apple Subscriptions ↗
              </a>
            </div>
          ) : ent.source === 'stripe' && ent.hasCloudSync ? (
            <div className="lumen-row-between">
              <span className="lumen-muted" style={{ fontSize: 12.5 }}>
                {ent.cancelAtPeriodEnd
                  ? `Access through ${formatDate(ent.currentPeriodEnd)}`
                  : ent.currentPeriodEnd
                    ? `Renews ${formatDate(ent.currentPeriodEnd)}`
                    : 'Manage billing & invoices'}
              </span>
              <Button
                variant="primary"
                size="sm"
                disabled={busyAction === 'portal'}
                onClick={() => void launchPortal()}
              >
                {busyAction === 'portal'
                  ? 'Opening…'
                  : ent.status === 'grace_period'
                    ? 'Update Card'
                    : 'Manage Billing'}
              </Button>
            </div>
          ) : (
            <div className="lumen-stack" style={{ gap: 8 }}>
              <Button
                variant="primary"
                fullWidth
                disabled={busyAction !== null}
                onClick={() => void launchCheckout('cloud_sync_annual')}
              >
                {busyAction === 'cloud_sync_annual'
                  ? 'Redirecting…'
                  : 'Subscribe Yearly — $36/yr (Save 25%)'}
              </Button>
              <div className="lumen-row" style={{ gap: 8 }}>
                <Button
                  fullWidth
                  disabled={busyAction !== null}
                  onClick={() => void launchCheckout('cloud_sync_monthly')}
                >
                  {busyAction === 'cloud_sync_monthly'
                    ? 'Redirecting…'
                    : 'Monthly — $3.99/mo'}
                </Button>
                {ent.source === 'stripe' && (
                  <Button
                    disabled={busyAction === 'portal'}
                    onClick={() => void launchPortal()}
                  >
                    {busyAction === 'portal' ? 'Opening…' : 'Invoices'}
                  </Button>
                )}
              </div>
            </div>
          )}
        </Card>
      </div>
    </>
  );
}

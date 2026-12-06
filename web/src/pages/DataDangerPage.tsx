import { useState, type FormEvent } from 'react';
import { portalApi, triggerJsonDownload, type AccountProfile } from '../api/client';
import { isAuthConfigured, isFreshAuthActive, logout, startFreshReauth } from '../auth/auth0Client';

interface DataDangerPageProps {
  profile: AccountProfile;
}

export function DataDangerPage({ profile }: DataDangerPageProps) {
  const [exporting, setExporting] = useState(false);
  const [confirmText, setConfirmText] = useState('');
  const [deleting, setDeleting] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const freshAuth = !isAuthConfigured() || isFreshAuthActive();
  const hasAppleSub =
    profile.entitlement.source === 'apple_iap' && profile.entitlement.hasCloudSync;
  const hasStripeSub =
    profile.entitlement.source === 'stripe' && profile.entitlement.hasCloudSync;
  const hasLifetimePro = profile.entitlement.proUnlockedPermanently;
  const canExportCloudBackup =
    profile.entitlement.isCloudExportAllowed || profile.cloudWorkspaceCount > 0;

  async function handleExport() {
    setExporting(true);
    setError(null);
    setNotice(null);
    try {
      const data = await portalApi.exportWorkspaceBackup();
      triggerJsonDownload(data);
      setNotice('Downloaded canonical .summon.json backup.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to export backup.');
    } finally {
      setExporting(false);
    }
  }

  async function handleDelete(e: FormEvent) {
    e.preventDefault();
    if (confirmText !== 'DELETE') return;
    if (isAuthConfigured() && !isFreshAuthActive()) {
      await startFreshReauth('/data');
      return;
    }
    setDeleting(true);
    setError(null);
    try {
      await portalApi.deleteAccount();
      logout();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Permanent account deletion failed.');
      setDeleting(false);
    }
  }

  return (
    <>
      <header className="page-header">
        <h1 className="page-title">Data &amp; Danger Zone</h1>
        <p className="muted">
          Export your full portable workspace archive or permanently delete your Summon cloud
          account.
        </p>
      </header>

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

      <section className="card" aria-labelledby="export-heading">
        <div className="row-between">
          <div className="stack-sm" style={{ gap: 2 }}>
            <h2 id="export-heading" className="section-title">
              Download Workspace Backup (.summon.json)
            </h2>
            <p className="muted">
              Includes all synced workspaces, Spatial Zones, cards, My Themes, label images, and
              File Board Managed Vault files in Summon&apos;s standard portable format. Available
              even during the 90-day lapse archive window.
            </p>
          </div>
          <button
            type="button"
            className="btn"
            disabled={exporting || !canExportCloudBackup}
            title={
              !canExportCloudBackup
                ? 'No synced cloud backup is stored on this account yet.'
                : undefined
            }
            onClick={() => void handleExport()}
          >
            {exporting ? 'Preparing Backup…' : 'Download Backup'}
          </button>
        </div>
      </section>

      <section className="card card-danger" aria-labelledby="delete-heading">
        <div className="stack-sm">
          <h2 id="delete-heading" className="section-title" style={{ color: 'var(--danger)' }}>
            Delete Account Permanently
          </h2>
          <p className="muted">
            Permanently erases your Summon cloud account, all synced workspaces, Spatial Zones,
            cards, custom themes, uploaded label images, File Board Managed Vault files, and cloud
            version history, revokes connected Apple/Google tokens, and signs out every device
            immediately. Local copies on your computers stay intact unless wiped locally.
          </p>
        </div>

        {hasAppleSub && (
          <div className="banner banner-amber">
            <span>
              Deleting your Summon account does not automatically cancel your Apple App Store
              subscription.
            </span>
            <a
              href="https://apps.apple.com/account/subscriptions"
              target="_blank"
              rel="noreferrer"
              className="btn btn-sm"
            >
              Manage Subscription ↗
            </a>
          </div>
        )}

        {hasStripeSub && (
          <div className="banner">
            <span>
              Your active Stripe Cloud Sync subscription will be canceled automatically on deletion.
            </span>
          </div>
        )}

        {hasLifetimePro && (
          <div className="banner banner-amber">
            <span>
              Deleting your account permanently forfeits your one-time <strong>Summon Pro ($29)</strong>{' '}
              unlock attached to this account. If you only want to stop syncing, cancel Cloud Sync on
              the Billing tab instead.
            </span>
          </div>
        )}

        {!freshAuth && (
          <div className="banner banner-amber">
            <span>Fresh authentication (within the last 5 minutes) is required before deletion.</span>
            <button
              type="button"
              className="btn btn-sm btn-primary"
              onClick={() => void startFreshReauth('/data')}
            >
              Re-Authenticate Now
            </button>
          </div>
        )}

        <form onSubmit={handleDelete} className="stack-sm" style={{ gap: 12 }}>
          <div className="field">
            <label htmlFor="delete-confirm-input">
              Type <span className="mono">DELETE</span> to confirm permanent deletion
            </label>
            <input
              id="delete-confirm-input"
              className="input mono"
              type="text"
              autoComplete="off"
              placeholder="DELETE"
              value={confirmText}
              onChange={(e) => setConfirmText(e.target.value)}
            />
          </div>
          <div className="row-gap">
            <button
              type="submit"
              className="btn btn-danger"
              disabled={deleting || confirmText !== 'DELETE' || !freshAuth}
            >
              {deleting ? 'Deleting Account…' : 'Permanently Delete Account'}
            </button>
          </div>
        </form>
      </section>
    </>
  );
}

import { useState, type FormEvent } from 'react';
import { portalApi, triggerJsonDownload, type AccountProfile } from '../api/client';
import { isAuthConfigured, isFreshAuthActive, logout, startFreshReauth } from '../auth/auth0Client';
import {
  AlertBanner,
  Button,
  Card,
  PageHeader
} from '../design/primitives';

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
      <PageHeader
        eyebrow="Data"
        title="Data & Danger Zone"
        description="Export your full portable workspace archive or permanently delete your Summon cloud account."
      />

      {notice && <AlertBanner tone="success">{notice}</AlertBanner>}
      {error && <AlertBanner tone="danger">{error}</AlertBanner>}

      <Card labelledBy="export-heading">
        <div className="lumen-row-between">
          <div className="lumen-stack-sm" style={{ gap: 4, flex: '1 1 320px' }}>
            <h2 id="export-heading" className="lumen-section-title">
              Download Workspace Backup (.summon.json)
            </h2>
            <p className="lumen-muted">
              Includes all synced workspaces, Spatial Zones, cards, My Themes, label images, and
              File Board Managed Vault files in Summon&apos;s standard portable format. Available
              even during the 90-day lapse archive window.
            </p>
          </div>
          <Button
            disabled={exporting || !canExportCloudBackup}
            title={
              !canExportCloudBackup
                ? 'No synced cloud backup is stored on this account yet.'
                : undefined
            }
            onClick={() => void handleExport()}
          >
            {exporting ? 'Preparing Backup…' : 'Download Backup'}
          </Button>
        </div>
      </Card>

      <Card variant="danger" labelledBy="delete-heading">
        <div className="lumen-stack-sm">
          <h2 id="delete-heading" className="lumen-section-title" style={{ color: 'var(--lumen-danger)' }}>
            Delete Account Permanently
          </h2>
          <p className="lumen-muted">
            Permanently erases your Summon cloud account, all synced workspaces, Spatial Zones,
            cards, custom themes, uploaded label images, File Board Managed Vault files, and cloud
            version history, revokes connected Apple/Google tokens, and signs out every device
            immediately. Local copies on your computers stay intact unless wiped locally.
          </p>
        </div>

        {hasAppleSub && (
          <AlertBanner
            tone="amber"
            action={
              <a
                href="https://apps.apple.com/account/subscriptions"
                target="_blank"
                rel="noreferrer"
                className="lumen-btn lumen-btn--sm"
              >
                Manage Subscription ↗
              </a>
            }
          >
            Deleting your Summon account does not automatically cancel your Apple App Store
            subscription.
          </AlertBanner>
        )}

        {hasStripeSub && (
          <AlertBanner>
            Your active Stripe Cloud Sync subscription will be canceled automatically on deletion.
          </AlertBanner>
        )}

        {hasLifetimePro && (
          <AlertBanner tone="amber">
            Deleting your account permanently forfeits your one-time <strong>Summon Pro ($29)</strong>{' '}
            unlock attached to this account. If you only want to stop syncing, cancel Cloud Sync on
            the Billing tab instead.
          </AlertBanner>
        )}

        {!freshAuth && (
          <AlertBanner
            tone="amber"
            action={
              <Button size="sm" variant="primary" onClick={() => void startFreshReauth('/data')}>
                Re-Authenticate Now
              </Button>
            }
          >
            Fresh authentication (within the last 5 minutes) is required before deletion.
          </AlertBanner>
        )}

        <form onSubmit={handleDelete} className="lumen-stack">
          <div className="lumen-field">
            <label htmlFor="delete-confirm-input">
              Type <span className="lumen-mono">DELETE</span> to confirm permanent deletion
            </label>
            <input
              id="delete-confirm-input"
              className="lumen-input lumen-mono"
              type="text"
              autoComplete="off"
              placeholder="DELETE"
              value={confirmText}
              onChange={(e) => setConfirmText(e.target.value)}
            />
          </div>
          <div className="lumen-row">
            <Button
              type="submit"
              variant="danger"
              disabled={deleting || confirmText !== 'DELETE' || !freshAuth}
            >
              {deleting ? 'Deleting Account…' : 'Permanently Delete Account'}
            </Button>
          </div>
        </form>
      </Card>
    </>
  );
}

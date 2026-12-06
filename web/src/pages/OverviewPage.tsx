import { useState, type FormEvent } from 'react';
import {
  formatBytes,
  portalApi,
  triggerJsonDownload,
  type AccountProfile
} from '../api/client';

interface OverviewPageProps {
  profile: AccountProfile;
  onProfileChange: (next: AccountProfile) => void;
  onNavigate: (path: string) => void;
}

export function OverviewPage({ profile, onProfileChange, onNavigate }: OverviewPageProps) {
  const [displayName, setDisplayName] = useState(profile.user.displayName);
  const [saving, setSaving] = useState(false);
  const [exporting, setExporting] = useState(false);
  const [checkingVerification, setCheckingVerification] = useState(false);
  const [resendingVerification, setResendingVerification] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const initials = (profile.user.displayName || profile.user.email)
    .split(/\s+/)
    .slice(0, 2)
    .map((s) => s[0]?.toUpperCase() ?? '')
    .join('');

  const storageLimit = Math.max(1, profile.quota.storageBytesLimit || 2 * 1024 * 1024 * 1024);
  const usagePercent = Math.min(
    100,
    Math.round((profile.quota.storageBytesUsed / storageLimit) * 1000) / 10
  );
  const ent = profile.entitlement;

  async function handleSaveName(e: FormEvent) {
    e.preventDefault();
    const trimmed = displayName.trim();
    if (!trimmed || trimmed === profile.user.displayName) return;
    setSaving(true);
    setError(null);
    setNotice(null);
    try {
      const updated = await portalApi.updateDisplayName(trimmed);
      onProfileChange({
        ...profile,
        user: { ...profile.user, displayName: updated.displayName }
      });
      setNotice('Display name updated.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to update display name.');
    } finally {
      setSaving(false);
    }
  }

  async function handleQuickExport() {
    setExporting(true);
    setError(null);
    try {
      const payload = await portalApi.exportWorkspaceBackup();
      triggerJsonDownload(payload);
      setNotice('Downloaded .summon.json workspace backup.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Export failed.');
    } finally {
      setExporting(false);
    }
  }

  async function handleCheckVerification() {
    setCheckingVerification(true);
    setError(null);
    setNotice(null);
    try {
      const res = await portalApi.getMe();
      onProfileChange(res.data);
      if (res.data.user.emailVerified) {
        setNotice('Email verified — cross-device Personal Cloud Sync is ready.');
      } else {
        setNotice('Not verified yet — open the verification link in your inbox, then click Refresh again.');
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to refresh verification status.');
    } finally {
      setCheckingVerification(false);
    }
  }

  async function handleResendVerification() {
    setResendingVerification(true);
    setError(null);
    setNotice(null);
    try {
      await portalApi.resendVerificationEmail();
      setNotice(`Verification email sent to ${profile.user.email}.`);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to resend verification email.');
    } finally {
      setResendingVerification(false);
    }
  }

  return (
    <>
      <header className="page-header">
        <h1 className="page-title">Overview</h1>
        <p className="muted">Your Summon identity, plan status, and cloud storage summary.</p>
      </header>

      {!profile.user.emailVerified && (
        <div className="banner banner-amber row-between" role="status" style={{ gap: 12, flexWrap: 'wrap' }}>
          <span>
            Verify <strong>{profile.user.email}</strong> to enable cross-device Personal Cloud Sync.
          </span>
          <div className="row-gap">
            <button
              type="button"
              className="btn btn-sm"
              onClick={handleCheckVerification}
              disabled={checkingVerification}
            >
              {checkingVerification ? 'Checking…' : "I've Verified — Refresh"}
            </button>
            <button
              type="button"
              className="btn btn-sm"
              onClick={handleResendVerification}
              disabled={resendingVerification}
            >
              {resendingVerification ? 'Sending…' : 'Resend Email'}
            </button>
          </div>
        </div>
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

      <section className="card" aria-labelledby="identity-heading">
        <div className="row-between">
          <div className="row-gap">
            <div className="avatar" aria-hidden="true">
              {initials || 'S'}
            </div>
            <div className="stack-sm" style={{ gap: 2 }}>
              <h2 id="identity-heading" className="section-title">
                {profile.user.displayName || profile.user.email}
              </h2>
              <p className="muted">{profile.user.email}</p>
            </div>
          </div>

          <div className="row-gap">
            {ent.hasCloudSync ? (
              <span className="pill pill-success">
                {ent.status === 'grace_period' ? 'Cloud Sync (Grace Period)' : 'Cloud Sync Active'}
              </span>
            ) : ent.proUnlockedPermanently ? (
              <span className="pill pill-success">Summon Pro</span>
            ) : (
              <span className="pill">
                {ent.status === 'lapsed' ? 'Sync Lapsed · Free' : 'Summon Free'}
              </span>
            )}
            <button
              type="button"
              className="btn btn-sm"
              onClick={() => onNavigate('/billing')}
            >
              Manage Plan
            </button>
          </div>
        </div>

        <hr className="divider" />

        <form onSubmit={handleSaveName} className="row-between" style={{ alignItems: 'flex-end' }}>
          <div className="field" style={{ flex: '1 1 260px' }}>
            <label htmlFor="display-name-input">Display name</label>
            <input
              id="display-name-input"
              className="input"
              type="text"
              value={displayName}
              maxLength={100}
              onChange={(e) => setDisplayName(e.target.value)}
            />
          </div>
          <button
            type="submit"
            className="btn btn-primary"
            disabled={saving || !displayName.trim() || displayName.trim() === profile.user.displayName}
          >
            {saving ? 'Saving…' : 'Save Name'}
          </button>
        </form>
      </section>

      <section className="card" aria-labelledby="storage-heading">
        <div className="row-between">
          <div className="stack-sm" style={{ gap: 2 }}>
            <h2 id="storage-heading" className="section-title">
              Cloud Storage
            </h2>
            <p className="muted">
              Synced workspaces, Spatial Zones, cards, deduplicated label images, File Board Managed
              Vault files, and version history.
            </p>
          </div>
          <span className="mono">
            {formatBytes(profile.quota.storageBytesUsed)} of{' '}
            {formatBytes(storageLimit)}
          </span>
        </div>

        <div className="meter-track" role="progressbar" aria-valuenow={usagePercent} aria-valuemin={0} aria-valuemax={100}>
          <div className="meter-fill" style={{ width: `${Math.max(usagePercent, 1)}%` }} />
        </div>

        <div className="row-between">
          <span className="mono muted">
            {profile.cloudWorkspaceCount} workspaces · {profile.quota.cardCount.toLocaleString()} cards
          </span>
          <button
            type="button"
            className="btn btn-sm"
            onClick={handleQuickExport}
            disabled={exporting || (!ent.isCloudExportAllowed && profile.cloudWorkspaceCount === 0)}
            title={
              !ent.isCloudExportAllowed && profile.cloudWorkspaceCount === 0
                ? 'Cloud backups are available when Personal Cloud Sync is active or within the 90-day archive window.'
                : undefined
            }
          >
            {exporting ? 'Exporting…' : 'Download .summon.json Backup'}
          </button>
        </div>
      </section>
    </>
  );
}

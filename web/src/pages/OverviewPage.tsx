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

function getTrialDaysRemaining(iso: string | null): number | null {
  if (!iso) return null;
  const diff = new Date(iso).getTime() - Date.now();
  return Math.max(0, Math.ceil(diff / (24 * 60 * 60 * 1000)));
}

export function OverviewPage({ profile, onProfileChange, onNavigate }: OverviewPageProps) {
  const [displayName, setDisplayName] = useState(profile.user.displayName);
  const [saving, setSaving] = useState(false);
  const [exporting, setExporting] = useState(false);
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
  const trialDays =
    profile.entitlement.source === 'trial'
      ? getTrialDaysRemaining(profile.entitlement.trialEndsAt)
      : null;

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

  return (
    <>
      <header className="page-header">
        <h1 className="page-title">Overview</h1>
        <p className="muted">Your Summon identity, plan status, and cloud storage summary.</p>
      </header>

      {!profile.user.emailVerified && (
        <div className="banner banner-amber" role="status">
          <span>
            Verify <strong>{profile.user.email}</strong> to activate Cloud Sync and start your 14-day Pro trial.
          </span>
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
            {profile.entitlement.proUnlockedPermanently && (
              <span className="pill pill-success">Summon Pro · Lifetime</span>
            )}
            {(profile.entitlement.hasCloudSync ?? profile.entitlement.isSyncAllowed) ? (
              <span className="pill pill-success">
                {trialDays !== null ? `Cloud Sync Trial · ${trialDays}d left` : 'Cloud Sync Active'}
              </span>
            ) : !profile.entitlement.proUnlockedPermanently ? (
              <span className="pill">
                {profile.entitlement.status === 'lapsed' ? 'Cloud Sync Paused' : 'Basic (Free)'}
              </span>
            ) : (
              <span className="pill">Local-Only</span>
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
            disabled={exporting}
          >
            {exporting ? 'Exporting…' : 'Download .summon.json Backup'}
          </button>
        </div>
      </section>
    </>
  );
}

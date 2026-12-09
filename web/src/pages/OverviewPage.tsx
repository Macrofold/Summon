import { useState, type FormEvent } from 'react';
import {
  formatBytes,
  portalApi,
  triggerJsonDownload,
  type AccountProfile
} from '../api/client';
import {
  AlertBanner,
  Badge,
  Button,
  Card,
  PageHeader,
  ProgressMeter
} from '../design/primitives';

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
      <PageHeader
        eyebrow="Account"
        title="Overview"
        description="Your Summon identity, plan status, and cloud storage summary."
      />

      {!profile.user.emailVerified && (
        <AlertBanner
          tone="amber"
          action={
            <div className="lumen-row">
              <Button size="sm" onClick={handleCheckVerification} disabled={checkingVerification}>
                {checkingVerification ? 'Checking…' : "I've Verified — Refresh"}
              </Button>
              <Button size="sm" onClick={handleResendVerification} disabled={resendingVerification}>
                {resendingVerification ? 'Sending…' : 'Resend Email'}
              </Button>
            </div>
          }
        >
          Verify <strong>{profile.user.email}</strong> to enable cross-device Personal Cloud Sync.
        </AlertBanner>
      )}

      {notice && <AlertBanner tone="success">{notice}</AlertBanner>}
      {error && <AlertBanner tone="danger">{error}</AlertBanner>}

      <Card labelledBy="identity-heading">
        <div className="lumen-row-between">
          <div className="lumen-row">
            <div className="lumen-avatar" aria-hidden="true">
              {initials || 'S'}
            </div>
            <div className="lumen-stack-sm" style={{ gap: 2 }}>
              <h2 id="identity-heading" className="lumen-section-title">
                {profile.user.displayName || profile.user.email}
              </h2>
              <p className="lumen-muted">{profile.user.email}</p>
            </div>
          </div>

          <div className="lumen-row">
            {ent.hasCloudSync ? (
              <Badge tone="success">
                {ent.status === 'grace_period' ? 'Cloud Sync (Grace Period)' : 'Cloud Sync Active'}
              </Badge>
            ) : ent.proUnlockedPermanently ? (
              <Badge tone="success">Summon Pro</Badge>
            ) : (
              <Badge>{ent.status === 'lapsed' ? 'Sync Lapsed · Free' : 'Summon Free'}</Badge>
            )}
            <Button size="sm" onClick={() => onNavigate('/billing')}>
              Manage Plan
            </Button>
          </div>
        </div>

        <hr className="lumen-divider" />

        <form onSubmit={handleSaveName} className="lumen-row-between" style={{ alignItems: 'flex-end' }}>
          <div className="lumen-field" style={{ flex: '1 1 260px' }}>
            <label htmlFor="display-name-input">Display name</label>
            <input
              id="display-name-input"
              className="lumen-input"
              type="text"
              value={displayName}
              maxLength={100}
              onChange={(e) => setDisplayName(e.target.value)}
            />
          </div>
          <Button
            type="submit"
            variant="primary"
            disabled={saving || !displayName.trim() || displayName.trim() === profile.user.displayName}
          >
            {saving ? 'Saving…' : 'Save Name'}
          </Button>
        </form>
      </Card>

      <Card labelledBy="storage-heading">
        <div className="lumen-row-between">
          <div className="lumen-stack-sm" style={{ gap: 2 }}>
            <h2 id="storage-heading" className="lumen-section-title">
              Cloud Storage
            </h2>
            <p className="lumen-muted">
              Synced workspaces, Spatial Zones, cards, deduplicated label images, File Board Managed
              Vault files, and version history.
            </p>
          </div>
          <span className="lumen-mono">
            {formatBytes(profile.quota.storageBytesUsed)} / {formatBytes(storageLimit)}
          </span>
        </div>

        <ProgressMeter percent={usagePercent} label="Cloud storage usage" />

        <div className="lumen-stat-strip">
          <div className="lumen-stat-cell">
            <span className="lumen-mono lumen-muted">WORKSPACES</span>
            <span className="lumen-stat-value">{profile.cloudWorkspaceCount}</span>
          </div>
          <div className="lumen-stat-cell">
            <span className="lumen-mono lumen-muted">SYNCED CARDS</span>
            <span className="lumen-stat-value">{profile.quota.cardCount.toLocaleString()}</span>
          </div>
          <div className="lumen-stat-cell">
            <span className="lumen-mono lumen-muted">STORAGE USED</span>
            <span className="lumen-stat-value">{usagePercent}%</span>
          </div>
        </div>

        <div className="lumen-row-between">
          <span className="lumen-muted" style={{ fontSize: 12.5 }}>
            Portable <span className="lumen-mono">.summon.json</span> backups open in any Summon desktop app.
          </span>
          <Button
            size="sm"
            onClick={handleQuickExport}
            disabled={exporting || (!ent.isCloudExportAllowed && profile.cloudWorkspaceCount === 0)}
            title={
              !ent.isCloudExportAllowed && profile.cloudWorkspaceCount === 0
                ? 'Cloud backups are available when Personal Cloud Sync is active or within the 90-day archive window.'
                : undefined
            }
          >
            {exporting ? 'Exporting…' : 'Download .summon.json Backup'}
          </Button>
        </div>
      </Card>
    </>
  );
}

import { useEffect, useState } from 'react';
import { portalApi, type SignedInDevice } from '../api/client';
import {
  AlertBanner,
  Badge,
  Button,
  Card,
  PageHeader,
  PlatformIcon
} from '../design/primitives';

function formatRelativeTime(iso: string): string {
  const diffSec = Math.max(0, Math.floor((Date.now() - new Date(iso).getTime()) / 1000));
  if (diffSec < 60) return 'Just now';
  if (diffSec < 3600) return `${Math.floor(diffSec / 60)}m ago`;
  if (diffSec < 86400) return `${Math.floor(diffSec / 3600)}h ago`;
  return new Date(iso).toLocaleDateString();
}

export function DevicesPage() {
  const [devices, setDevices] = useState<SignedInDevice[]>([]);
  const [loading, setLoading] = useState(true);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [confirmSignOutAll, setConfirmSignOutAll] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    let active = true;
    portalApi
      .listDevices()
      .then((list) => {
        if (active) setDevices(list);
      })
      .catch((err) => {
        if (active) setError(err instanceof Error ? err.message : 'Unable to load devices.');
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, []);

  async function handleSignOutOne(deviceId: string) {
    setBusyId(deviceId);
    setError(null);
    setNotice(null);
    try {
      await portalApi.revokeDevice(deviceId);
      setDevices((prev) => prev.filter((d) => d.id !== deviceId));
      setNotice('Device signed out. Its next sync attempt will pause cleanly while keeping local data intact.');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to sign out device.');
    } finally {
      setBusyId(null);
    }
  }

  async function handleSignOutAll() {
    setBusyId('ALL');
    setConfirmSignOutAll(false);
    setError(null);
    setNotice(null);
    try {
      const count = await portalApi.revokeAllOtherDevices();
      setDevices([]);
      setNotice(`Signed out ${count} ${count === 1 ? 'device' : 'devices'}.`);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to sign out devices.');
    } finally {
      setBusyId(null);
    }
  }

  return (
    <>
      <PageHeader
        eyebrow="Devices"
        title="Signed-In Devices"
        description="Remotely sign out any Mac or Windows computer. Signing out a device stops cloud sync immediately without deleting its local copies."
      />

      {notice && <AlertBanner tone="success">{notice}</AlertBanner>}
      {error && <AlertBanner tone="danger">{error}</AlertBanner>}

      <Card labelledBy="devices-heading">
        <div className="lumen-row-between">
          <div className="lumen-row" style={{ gap: 8 }}>
            <h2 id="devices-heading" className="lumen-section-title">
              Active Computers
            </h2>
            <Badge>{devices.length}</Badge>
          </div>
          {devices.length > 0 && !confirmSignOutAll && (
            <Button
              size="sm"
              variant="danger-outline"
              disabled={busyId === 'ALL'}
              onClick={() => setConfirmSignOutAll(true)}
            >
              Sign Out All Other Devices
            </Button>
          )}
        </div>

        {confirmSignOutAll && (
          <AlertBanner
            tone="amber"
            action={
              <div className="lumen-row" style={{ gap: 8 }}>
                <Button size="sm" onClick={() => setConfirmSignOutAll(false)}>
                  Cancel
                </Button>
                <Button
                  size="sm"
                  variant="danger"
                  disabled={busyId === 'ALL'}
                  onClick={() => void handleSignOutAll()}
                >
                  {busyId === 'ALL' ? 'Signing out…' : 'Confirm Sign Out All'}
                </Button>
              </div>
            }
          >
            Sign out all {devices.length} connected desktop {devices.length === 1 ? 'computer' : 'computers'}? Local boards remain untouched on each machine.
          </AlertBanner>
        )}

        {loading ? (
          <p className="lumen-muted">Loading devices…</p>
        ) : devices.length === 0 ? (
          <div className="lumen-well">
            <p className="lumen-muted">No desktop computers are currently signed in.</p>
          </div>
        ) : (
          <div className="lumen-device-list">
            {devices.map((device) => (
              <div key={device.id} className="lumen-device-row">
                <div className="lumen-row" style={{ gap: 12, flex: '1 1 240px', minWidth: 0 }}>
                  <PlatformIcon edition={device.edition} osVersion={device.osVersion} />
                  <div className="lumen-stack-sm" style={{ gap: 2, minWidth: 0 }}>
                    <div className="lumen-row" style={{ gap: 8 }}>
                      <strong>{device.deviceName}</strong>
                      <Badge>{device.edition}</Badge>
                    </div>
                    <span className="lumen-mono lumen-muted">
                      {device.osVersion} · v{device.appVersion}
                    </span>
                  </div>
                </div>

                <div className="lumen-row" style={{ gap: 12 }}>
                  <span className="lumen-mono lumen-muted" title={device.lastSyncedAt}>
                    Synced {formatRelativeTime(device.lastSyncedAt)}
                  </span>
                  <Button
                    size="sm"
                    disabled={busyId === device.id}
                    onClick={() => void handleSignOutOne(device.id)}
                  >
                    {busyId === device.id ? 'Signing out…' : 'Sign Out'}
                  </Button>
                </div>
              </div>
            ))}
          </div>
        )}
      </Card>
    </>
  );
}

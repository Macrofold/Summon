import { useEffect, useState } from 'react';
import { portalApi, type SignedInDevice } from '../api/client';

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
      <header className="page-header">
        <h1 className="page-title">Signed-In Devices</h1>
        <p className="muted">
          Remotely sign out any Mac or Windows computer. Signing out a device stops cloud sync
          immediately without deleting its local copies.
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

      <section className="card">
        <div className="row-between">
          <h2 className="section-title">Active Computers ({devices.length})</h2>
          {devices.length > 0 && (
            <button
              type="button"
              className="btn btn-sm btn-danger-outline"
              disabled={busyId === 'ALL'}
              onClick={() => void handleSignOutAll()}
            >
              {busyId === 'ALL' ? 'Signing out…' : 'Sign Out All Other Devices'}
            </button>
          )}
        </div>

        {loading ? (
          <p className="muted">Loading devices…</p>
        ) : devices.length === 0 ? (
          <p className="muted">No desktop computers are currently signed in.</p>
        ) : (
          <div style={{ overflowX: 'auto' }}>
            <table className="data-table">
              <thead>
                <tr>
                  <th>Device</th>
                  <th>Platform &amp; Edition</th>
                  <th>Last Synced</th>
                  <th style={{ textAlign: 'right' }}>Action</th>
                </tr>
              </thead>
              <tbody>
                {devices.map((device) => (
                  <tr key={device.id}>
                    <td>
                      <div className="stack-sm" style={{ gap: 2 }}>
                        <strong>{device.deviceName}</strong>
                        <span className="mono muted">{device.osVersion}</span>
                      </div>
                    </td>
                    <td>
                      <div className="stack-sm" style={{ gap: 2 }}>
                        <span>{device.edition}</span>
                        <span className="mono muted">v{device.appVersion}</span>
                      </div>
                    </td>
                    <td>
                      <span className="mono" title={device.lastSyncedAt}>
                        {formatRelativeTime(device.lastSyncedAt)}
                      </span>
                    </td>
                    <td style={{ textAlign: 'right' }}>
                      <button
                        type="button"
                        className="btn btn-sm"
                        disabled={busyId === device.id}
                        onClick={() => void handleSignOutOne(device.id)}
                      >
                        {busyId === device.id ? 'Signing out…' : 'Sign Out'}
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </>
  );
}

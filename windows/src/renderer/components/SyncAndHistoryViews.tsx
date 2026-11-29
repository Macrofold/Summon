// Windows Settings → Account tab & Version History / Trash drawer harmonized with Summon's
// ResolvedTheme CSS variables (`--bg-panel`, `--bg-subtle`, `--border`, `--text-primary`, `--accent`).

import React, { useEffect, useState } from 'react';
import { CardRevisionRecord, TrashItemRecord, WorkspaceActivityRecord } from '../../shared/syncConflictResolver';
import type { WindowsSyncStatusSnapshot } from '../../main/sync/syncCoordinator';

export const AccountSettingsTab: React.FC<{
  profileCount: number;
  cardCount: number;
  activeProfileId: string;
}> = ({ profileCount, cardCount, activeProfileId }) => {
  const [status, setStatus] = useState<WindowsSyncStatusSnapshot | null>(null);
  const [busy, setBusy] = useState(false);
  const [showTrash, setShowTrash] = useState(false);

  const reload = async () => {
    const res = (await window.summon.syncGetStatus()) as WindowsSyncStatusSnapshot | null;
    setStatus(res);
  };

  useEffect(() => {
    void reload();
  }, []);

  const handleSignIn = async () => {
    setBusy(true);
    try {
      const next = (await window.summon.syncSignIn()) as WindowsSyncStatusSnapshot | null;
      setStatus(next);
    } finally {
      setBusy(false);
    }
  };

  const handleSignOut = async () => {
    const next = (await window.summon.syncSignOut()) as WindowsSyncStatusSnapshot | null;
    setStatus(next);
  };

  const handleSyncNow = async () => {
    setBusy(true);
    try {
      const next = (await window.summon.syncNow()) as WindowsSyncStatusSnapshot | null;
      setStatus(next);
    } finally {
      setBusy(false);
    }
  };

  const cardStyle: React.CSSProperties = {
    padding: 16,
    borderRadius: 10,
    background: 'var(--bg-subtle)',
    border: '1px solid var(--border)',
    display: 'flex',
    flexDirection: 'column',
    gap: 10,
  };

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 14, maxWidth: 560 }}>
      {!status || status.accountState === 'signedOut' ? (
        <>
          <div style={cardStyle}>
            <h2 style={{ margin: 0, fontSize: 16 }}>Back up and sync your workspaces</h2>
            <p style={{ margin: 0, fontSize: 13, color: 'var(--text-secondary)', lineHeight: 1.5 }}>
              Keep workspaces, cards, custom themes, and 90-day version history in sync across Mac and Windows.
              Includes a 14-day Pro free trial.
            </p>
            <div>
              <button type="button" className="summon-btn primary" disabled={busy} onClick={() => void handleSignIn()}>
                {busy ? 'Opening Browser…' : 'Sign In or Create Account'}
              </button>
            </div>
            <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
              Optional — Summon works 100% locally without an account.
            </span>
          </div>
          <div style={cardStyle}>
            <strong style={{ fontSize: 12.5 }}>Local Basic Plan Usage</strong>
            <span style={{ fontSize: 12, fontFamily: 'monospace', color: 'var(--text-secondary)' }}>
              {profileCount} of 3 workspaces · {cardCount} of 50 cards
            </span>
          </div>
        </>
      ) : (
        <>
          <div style={cardStyle}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10 }}>
              <div>
                <div style={{ fontWeight: 600, fontSize: 14 }}>
                  {status.displayName || status.email || 'Summon Account'}{' '}
                  <span style={{ fontSize: 11, padding: '2px 7px', borderRadius: 99, background: 'var(--bg-header)', border: '1px solid var(--border)' }}>
                    {status.trialDaysLeft ? `Pro Trial · ${status.trialDaysLeft}d left` : status.plan === 'pro' ? 'Pro' : 'Basic'}
                  </span>
                </div>
                {status.email && <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>{status.email}</div>}
              </div>
              <div style={{ display: 'flex', gap: 8 }}>
                <button
                  type="button"
                  className="summon-btn"
                  onClick={() => void window.summon.browserOpenExternal('https://account.getsummon.app')}
                >
                  Manage Account ↗
                </button>
                <button type="button" className="summon-btn" onClick={() => void handleSignOut()}>
                  Sign Out
                </button>
              </div>
            </div>
          </div>

          <div style={cardStyle}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
              <span style={{ fontSize: 13, fontWeight: 500 }}>{status.syncLine}</span>
              <button type="button" className="summon-btn" disabled={busy} onClick={() => void handleSyncNow()}>
                Sync Now
              </button>
            </div>

            <label style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: 12.5, cursor: 'pointer' }}>
              <input
                type="checkbox"
                checked={status.syncActiveAppearance}
                onChange={async (e) => {
                  const next = (await window.summon.syncSetActiveAppearance(e.target.checked)) as WindowsSyncStatusSnapshot | null;
                  setStatus(next);
                }}
              />
              Sync active appearance across computers (My Themes always sync)
            </label>

            {status.accountState === 'syncPausedBasic' && (
              <div>
                <button
                  type="button"
                  className="summon-btn primary"
                  onClick={() => void window.summon.browserOpenExternal('https://account.getsummon.app/billing')}
                >
                  Upgrade to Pro ↗
                </button>
              </div>
            )}
          </div>
        </>
      )}

      {status?.errorMessage && (
        <div style={{ ...cardStyle, borderColor: '#f59e0b', fontSize: 12 }}>
          {status.errorMessage}
        </div>
      )}

      <div>
        <button type="button" className="summon-btn" onClick={() => setShowTrash((v) => !v)}>
          {showTrash ? 'Hide Workspace History & Trash' : 'Open Workspace History & 30-Day Trash'}
        </button>
      </div>

      {showTrash && <WorkspaceTrashPanel profileId={activeProfileId} />}
    </div>
  );
};

export const WorkspaceTrashPanel: React.FC<{ profileId: string }> = ({ profileId }) => {
  const [tab, setTab] = useState<'trash' | 'activity'>('trash');
  const [trash, setTrash] = useState<TrashItemRecord[]>([]);
  const [activity, setActivity] = useState<WorkspaceActivityRecord[]>([]);

  useEffect(() => {
    void window.summon.syncListTrash(profileId).then((r) => setTrash(r as TrashItemRecord[]));
    void window.summon.syncListActivity(profileId).then((a) => setActivity(a as WorkspaceActivityRecord[]));
  }, [profileId]);

  return (
    <div style={{ padding: 14, borderRadius: 10, border: '1px solid var(--border)', background: 'var(--bg-header)', display: 'flex', flexDirection: 'column', gap: 10 }}>
      <div style={{ display: 'flex', gap: 8 }}>
        <button type="button" className={`summon-btn${tab === 'trash' ? ' primary' : ''}`} onClick={() => setTab('trash')}>
          Recently Deleted ({trash.length})
        </button>
        <button type="button" className={`summon-btn${tab === 'activity' ? ' primary' : ''}`} onClick={() => setTab('activity')}>
          Activity Log ({activity.length})
        </button>
      </div>
      {tab === 'trash' ? (
        trash.length === 0 ? (
          <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>Trash is empty.</div>
        ) : (
          trash.map((item) => (
            <div key={item.id} style={{ display: 'flex', justifyContent: 'space-between', fontSize: 12.5 }}>
              <span>{item.title}</span>
              <span style={{ color: 'var(--text-secondary)' }}>Deleted by {item.deletedByDevice}</span>
            </div>
          ))
        )
      ) : activity.length === 0 ? (
        <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>No recent workspace activity.</div>
      ) : (
        activity.map((entry) => (
          <div key={entry.id} style={{ display: 'flex', justifyContent: 'space-between', fontSize: 12 }}>
            <span>{entry.eventType}: {entry.targetTitle}</span>
            <span style={{ color: 'var(--text-secondary)' }}>{entry.actorDeviceName}</span>
          </div>
        ))
      )}
    </div>
  );
};

export const CardVersionHistoryList: React.FC<{ cardId: string }> = ({ cardId }) => {
  const [revisions, setRevisions] = useState<CardRevisionRecord[]>([]);

  useEffect(() => {
    void window.summon.syncListRevisions(cardId, false).then((r) => setRevisions(r as CardRevisionRecord[]));
  }, [cardId]);

  if (revisions.length === 0) {
    return <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>No saved versions yet.</div>;
  }

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
      {revisions.map((rev) => (
        <div key={rev.id} style={{ padding: 8, borderRadius: 8, border: '1px solid var(--border)', fontSize: 12 }}>
          <div style={{ fontWeight: 600 }}>{rev.label || new Date(rev.createdAtMs).toLocaleString()}</div>
          <div style={{ color: 'var(--text-secondary)' }}>{rev.actorDeviceName} · {rev.summary}</div>
        </div>
      ))}
    </div>
  );
};

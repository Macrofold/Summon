// Windows Settings -> Account tab, Floating Workspace Trash/Activity Modal, and Card Version History drawer.
// Harmonized with Summon's ResolvedTheme CSS variables (`--bg-panel`, `--bg-subtle`, `--border`, `--text-primary`, `--accent`).

import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { WindowsSyncStatusSnapshot } from '../../shared/ipcContract';
import {
  CardRevisionRecord,
  TrashItemRecord,
  WorkspaceActivityRecord,
  computeCardRevisionDiff,
} from '../../shared/syncConflictResolver';
import { Card } from '../../shared/types';

const ACTIVITY_EVENT_LABELS: Record<string, string> = {
  card_created: 'Created card',
  card_edited: 'Edited card',
  card_deleted: 'Deleted card',
  card_restored: 'Restored card',
  conflict_saved: 'Saved conflict backup',
  version_restored: 'Restored version',
  revision_restored: 'Restored version',
  version_saved: 'Saved named version',
  renamed: 'Renamed workspace',
  workspace_created: 'Created workspace',
  workspace_renamed: 'Renamed workspace',
  workspace_deleted: 'Deleted workspace',
  workspace_restored: 'Restored workspace',
  trash_emptied: 'Emptied Trash',
};

function formatActivityEventType(eventType: string): string {
  return (
    ACTIVITY_EVENT_LABELS[eventType] ??
    eventType
      .replace(/_/g, ' ')
      .replace(/^\w/, (c) => c.toUpperCase())
  );
}

export const AccountSettingsTab: React.FC<{
  profileCount: number;
  cardCount: number;
  activeProfileId: string;
}> = ({ profileCount, cardCount, activeProfileId }) => {
  const [status, setStatus] = useState<WindowsSyncStatusSnapshot | null>(null);
  const [busy, setBusy] = useState(false);
  const [signingIn, setSigningIn] = useState(false);
  const [showTrash, setShowTrash] = useState(false);
  const [confirmDeleteAccount, setConfirmDeleteAccount] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const mountedRef = useRef(true);

  useEffect(() => {
    mountedRef.current = true;
    return () => {
      mountedRef.current = false;
    };
  }, []);

  const reload = useCallback(async () => {
    try {
      const res = await window.summon.syncGetStatus();
      if (mountedRef.current) setStatus(res);
    } catch {
      // Ignore transient IPC read errors
    }
  }, []);

  useEffect(() => {
    void reload();
    const unsub = window.summon.onSyncStatusChanged((next) => {
      if (mountedRef.current) setStatus(next);
    });
    return unsub;
  }, [reload]);

  const handleSignIn = async () => {
    setBusy(true);
    setSigningIn(true);
    setNotice(null);
    try {
      const next = await window.summon.syncSignIn();
      if (mountedRef.current) setStatus(next);
    } catch (err) {
      if (mountedRef.current) {
        setNotice(err instanceof Error ? err.message : 'Sign-in could not be completed.');
      }
    } finally {
      if (mountedRef.current) {
        setBusy(false);
        setSigningIn(false);
      }
    }
  };

  const handleCancelSignIn = async () => {
    try {
      await window.summon.syncCancelSignIn();
      if (mountedRef.current) setNotice('Sign-in cancelled.');
    } catch {
      // Ignore
    }
  };

  const handleSignOut = async () => {
    setBusy(true);
    setNotice(null);
    try {
      const next = await window.summon.syncSignOut();
      if (mountedRef.current) setStatus(next);
    } catch (err) {
      if (mountedRef.current) {
        setNotice(err instanceof Error ? err.message : 'Could not sign out.');
      }
    } finally {
      if (mountedRef.current) setBusy(false);
    }
  };

  const handleSyncNow = async () => {
    setBusy(true);
    setNotice(null);
    try {
      const next = await window.summon.syncNow();
      if (mountedRef.current) setStatus(next);
    } catch (err) {
      if (mountedRef.current) {
        setNotice(err instanceof Error ? err.message : 'Sync failed.');
      }
    } finally {
      if (mountedRef.current) setBusy(false);
    }
  };

  const handleResendVerification = async () => {
    setBusy(true);
    setNotice(null);
    try {
      const res = await window.summon.syncResendVerification();
      if (mountedRef.current) {
        setNotice(res.ok ? 'Verification email sent. Check your inbox.' : (res.error ?? 'Could not send email.'));
      }
    } catch (err) {
      if (mountedRef.current) {
        setNotice(err instanceof Error ? err.message : 'Could not send verification email.');
      }
    } finally {
      if (mountedRef.current) setBusy(false);
    }
  };

  const handleDeleteAccount = async () => {
    setBusy(true);
    setNotice(null);
    try {
      const res = await window.summon.syncDeleteAccount();
      if (!mountedRef.current) return;
      setConfirmDeleteAccount(false);
      if (res.status) {
        setStatus(res.status);
      }
      setNotice(
        res.ok
          ? 'Account deletion scheduled. Your local workspaces remain safely on this PC.'
          : (res.error ?? 'Could not delete account.')
      );
    } catch (err) {
      if (mountedRef.current) {
        setNotice(err instanceof Error ? err.message : 'Could not delete account.');
      }
    } finally {
      if (mountedRef.current) setBusy(false);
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
    <div style={{ display: 'flex', flexDirection: 'column', gap: 14, maxWidth: 580 }}>
      {!status || status.accountState === 'signedOut' ? (
        <>
          <div style={cardStyle}>
            <h2 style={{ margin: 0, fontSize: 16 }}>Back up and sync your workspaces</h2>
            <p style={{ margin: 0, fontSize: 13, color: 'var(--text-secondary)', lineHeight: 1.5 }}>
              Keep workspaces, cards, custom themes, and 90-day version history in sync across Mac and Windows,
              or unlock unlimited local workspaces permanently with Summon Pro.
            </p>
            <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
              <button type="button" className="summon-btn primary" disabled={busy} onClick={() => void handleSignIn()}>
                {signingIn ? 'Waiting for Browser Sign-In…' : 'Sign In or Create Account'}
              </button>
              {signingIn && (
                <button type="button" className="summon-btn" onClick={() => void handleCancelSignIn()}>
                  Cancel
                </button>
              )}
              <button
                type="button"
                className="summon-btn"
                onClick={() =>
                  void window.summon.browserOpenExternal(
                    'https://account.getsummon.app/billing?checkout=pro_lifetime&source=desktop'
                  )
                }
              >
                Unlock Summon Pro — $29
              </button>
            </div>
            <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
              Optional — Summon works 100% locally without an account.
            </span>
          </div>
          <div style={cardStyle}>
            <strong style={{ fontSize: 12.5 }}>Summon Free Local Usage</strong>
            <span style={{ fontSize: 12, fontFamily: 'monospace', color: 'var(--text-secondary)' }}>
              {profileCount} of 1 workspace · {cardCount} of 15 cards
            </span>
          </div>
        </>
      ) : (
        <>
          <div style={cardStyle}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
              <div>
                <div style={{ fontWeight: 600, fontSize: 14, display: 'flex', alignItems: 'center', gap: 6, flexWrap: 'wrap' }}>
                  <span>{status.displayName || status.email || 'Summon Account'}</span>
                  <span
                    style={{
                      fontSize: 11,
                      padding: '2px 7px',
                      borderRadius: 99,
                      background: 'var(--bg-header)',
                      border: '1px solid var(--border)',
                    }}
                  >
                    {status.hasCloudSync
                      ? status.entitlementStatus === 'grace_period'
                        ? 'Cloud Sync · Grace Period'
                        : status.billingInterval === 'annual'
                          ? 'Cloud Sync · Annual'
                          : 'Cloud Sync'
                      : status.proUnlockedPermanently
                        ? 'Summon Pro'
                        : status.entitlementStatus === 'lapsed'
                          ? 'Sync Lapsed · Free'
                          : 'Summon Free'}
                  </span>
                </div>
                {status.email && (
                  <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>{status.email}</div>
                )}
              </div>
              <div style={{ display: 'flex', gap: 8 }}>
                <button
                  type="button"
                  className="summon-btn"
                  onClick={() => void window.summon.browserOpenExternal('https://account.getsummon.app/billing')}
                >
                  {status.proUnlockedPermanently ? 'Manage Billing ↗' : 'Pro ($29) / Sync ($3.99/mo) ↗'}
                </button>
                <button type="button" className="summon-btn" disabled={busy} onClick={() => void handleSignOut()}>
                  Sign Out
                </button>
              </div>
            </div>
          </div>

          {status.accountState === 'sessionExpired' && (
            <div style={{ ...cardStyle, borderColor: '#f59e0b' }}>
              <div style={{ fontSize: 13, fontWeight: 600 }}>Your session expired</div>
              <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                Your local workspaces are safe. Sign in again to resume Personal Cloud Sync.
              </div>
              <div style={{ display: 'flex', gap: 8 }}>
                <button
                  type="button"
                  className="summon-btn primary"
                  disabled={busy}
                  onClick={() => void handleSignIn()}
                >
                  {signingIn ? 'Waiting for Browser Sign-In…' : 'Sign In Again'}
                </button>
                {signingIn && (
                  <button type="button" className="summon-btn" onClick={() => void handleCancelSignIn()}>
                    Cancel
                  </button>
                )}
              </div>
            </div>
          )}

          {status.accountState === 'verificationPending' && (
            <div style={{ ...cardStyle, borderColor: '#f59e0b' }}>
              <div style={{ fontSize: 13, fontWeight: 600 }}>Verify your email to enable Personal Cloud Sync</div>
              <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                {status.proUnlockedPermanently
                  ? 'Summon Pro is already unlocked locally on this PC. Verify your email when you are ready to start Cloud Sync.'
                  : 'Your edits continue saving locally. Once verified, Cloud Sync is ready whenever you subscribe.'}
              </div>
              <div style={{ display: 'flex', gap: 8 }}>
                <button
                  type="button"
                  className="summon-btn primary"
                  disabled={busy}
                  onClick={() => void handleResendVerification()}
                >
                  Resend Verification Email
                </button>
                <button type="button" className="summon-btn" disabled={busy} onClick={() => void handleSyncNow()}>
                  Check Status
                </button>
              </div>
            </div>
          )}

          <div style={cardStyle}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
              <span style={{ fontSize: 13, fontWeight: 500 }}>{status.syncLine}</span>
              {status.hasCloudSync && (
                <button type="button" className="summon-btn" disabled={busy} onClick={() => void handleSyncNow()}>
                  Sync Now
                </button>
              )}
            </div>

            {status.hasCloudSync && (
              <label style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: 12.5, cursor: 'pointer' }}>
                <input
                  type="checkbox"
                  checked={status.syncActiveAppearance}
                  onChange={async (e) => {
                    const next = await window.summon.syncSetActiveAppearance(e.target.checked);
                    setStatus(next);
                  }}
                />
                Sync active appearance across computers (My Themes always sync)
              </label>
            )}

            {status.accountState === 'localProOnly' && (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                  Summon Pro is permanently unlocked — unlimited local workspaces, unlimited cards, and 500 local
                  revisions per card with no recurring fee.
                </div>
                <div>
                  <button
                    type="button"
                    className="summon-btn"
                    onClick={() =>
                      void window.summon.browserOpenExternal(
                        'https://account.getsummon.app/billing?source=desktop'
                      )
                    }
                  >
                    Add Personal Cloud Sync ($3.99/mo · $36/yr) ↗
                  </button>
                </div>
              </div>
            )}

            {status.accountState === 'freeOrLapsed' && (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                <span style={{ fontSize: 12, fontFamily: 'monospace', color: 'var(--text-secondary)' }}>
                  Usage: {profileCount} of 1 workspace · {cardCount} of 15 cards
                </span>
                <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                  <button
                    type="button"
                    className="summon-btn primary"
                    onClick={() =>
                      void window.summon.browserOpenExternal(
                        'https://account.getsummon.app/billing?checkout=pro_lifetime&source=desktop'
                      )
                    }
                  >
                    Unlock Summon Pro — $29 ↗
                  </button>
                  <button
                    type="button"
                    className="summon-btn"
                    onClick={() =>
                      void window.summon.browserOpenExternal(
                        'https://account.getsummon.app/billing?source=desktop'
                      )
                    }
                  >
                    Subscribe Cloud Sync ($3.99/mo · $36/yr) ↗
                  </button>
                </div>
              </div>
            )}
          </div>

          <div style={{ ...cardStyle, borderColor: 'rgba(239, 68, 68, 0.35)' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10 }}>
              <div>
                <div style={{ fontSize: 13, fontWeight: 600 }}>Delete Summon Account</div>
                <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                  Removes your cloud account and synced copies. Local workspaces on this PC are never deleted.
                  {status.proUnlockedPermanently
                    ? ' Warning: deleting your account permanently forfeits your one-time Summon Pro ($29) unlock.'
                    : ''}
                </div>
              </div>
              {!confirmDeleteAccount && (
                <button
                  type="button"
                  className="summon-btn danger"
                  disabled={busy}
                  onClick={() => setConfirmDeleteAccount(true)}
                >
                  Delete Account…
                </button>
              )}
            </div>
            {confirmDeleteAccount && (
              <div style={{ display: 'flex', alignItems: 'center', gap: 8, justifyContent: 'flex-end' }}>
                <span style={{ fontSize: 12, color: '#f87171', marginRight: 'auto' }}>
                  Permanently delete your cloud account?
                </span>
                <button
                  type="button"
                  className="summon-btn"
                  disabled={busy}
                  onClick={() => setConfirmDeleteAccount(false)}
                >
                  Cancel
                </button>
                <button
                  type="button"
                  className="summon-btn danger"
                  disabled={busy}
                  onClick={() => void handleDeleteAccount()}
                >
                  Confirm Delete Account
                </button>
              </div>
            )}
          </div>
        </>
      )}

      {notice && (
        <div style={{ ...cardStyle, borderColor: 'var(--accent)', fontSize: 12 }}>
          {notice}
        </div>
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

export const WorkspaceTrashPanel: React.FC<{
  profileId: string;
  onStatusToast?: (msg: string, tone?: 'info' | 'error') => void;
}> = ({ profileId, onStatusToast }) => {
  const [tab, setTab] = useState<'trash' | 'activity'>('trash');
  const [trash, setTrash] = useState<TrashItemRecord[]>([]);
  const [activity, setActivity] = useState<WorkspaceActivityRecord[]>([]);
  const [confirmEmpty, setConfirmEmpty] = useState(false);
  const [confirmDeleteId, setConfirmDeleteId] = useState<string | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [localMsg, setLocalMsg] = useState<string | null>(null);
  const reqSeqRef = useRef(0);

  const reload = useCallback(async () => {
    const seq = ++reqSeqRef.current;
    try {
      const [t, a] = await Promise.all([
        window.summon.syncListTrash(),
        window.summon.syncListActivity(profileId),
      ]);
      if (reqSeqRef.current !== seq) return;
      setTrash(t);
      setActivity(a);
    } catch {
      // Ignore transient IPC failures
    }
  }, [profileId]);

  useEffect(() => {
    void reload();
  }, [reload]);

  const report = (msg: string, tone: 'info' | 'error' = 'info') => {
    setLocalMsg(msg);
    onStatusToast?.(msg, tone);
  };

  const handleRestore = async (item: TrashItemRecord) => {
    setBusyId(item.id);
    try {
      const res = await window.summon.syncRestoreTrash(item.id);
      if (!res.ok) {
        report(res.error ?? 'Could not restore item.', 'error');
      } else {
        report(`Restored “${item.title}”.`);
        await reload();
      }
    } finally {
      setBusyId(null);
    }
  };

  const handleDeletePermanent = async (item: TrashItemRecord) => {
    setBusyId(item.id);
    setConfirmDeleteId(null);
    try {
      const res = await window.summon.syncDeleteTrash(item.id);
      if (!res.ok) {
        report(res.error ?? 'Could not delete item.', 'error');
      } else {
        report(`Permanently removed “${item.title}”.`);
        await reload();
      }
    } catch (err) {
      report(err instanceof Error ? err.message : 'Could not delete item.', 'error');
    } finally {
      setBusyId(null);
    }
  };

  const handleEmptyTrash = async () => {
    setBusyId('__empty__');
    try {
      const res = await window.summon.syncEmptyTrash();
      setConfirmEmpty(false);
      if (!res.ok) {
        report(res.error ?? 'Could not empty Trash.', 'error');
      } else {
        report('Emptied 30-day Trash.');
        await reload();
      }
    } finally {
      setBusyId(null);
    }
  };

  return (
    <div
      style={{
        padding: 14,
        borderRadius: 10,
        border: '1px solid var(--border)',
        background: 'var(--bg-header)',
        display: 'flex',
        flexDirection: 'column',
        gap: 10,
      }}
    >
      <div style={{ display: 'flex', gap: 8, alignItems: 'center', justifyContent: 'space-between', flexWrap: 'wrap' }}>
        <div style={{ display: 'flex', gap: 6 }}>
          <button
            type="button"
            className={`summon-btn${tab === 'trash' ? ' primary' : ''}`}
            style={{ padding: '4px 10px', fontSize: 12 }}
            onClick={() => setTab('trash')}
          >
            Recently Deleted ({trash.length})
          </button>
          <button
            type="button"
            className={`summon-btn${tab === 'activity' ? ' primary' : ''}`}
            style={{ padding: '4px 10px', fontSize: 12 }}
            onClick={() => setTab('activity')}
          >
            Activity Log ({activity.length})
          </button>
        </div>

        {tab === 'trash' && trash.length > 0 && (
          confirmEmpty ? (
            <div style={{ display: 'flex', gap: 6, alignItems: 'center' }}>
              <button
                type="button"
                className="summon-btn danger"
                style={{ padding: '3px 8px', fontSize: 11.5 }}
                disabled={busyId === '__empty__'}
                onClick={() => void handleEmptyTrash()}
              >
                Confirm Empty
              </button>
              <button
                type="button"
                className="summon-btn"
                style={{ padding: '3px 8px', fontSize: 11.5 }}
                onClick={() => setConfirmEmpty(false)}
              >
                Cancel
              </button>
            </div>
          ) : (
            <button
              type="button"
              className="summon-btn danger"
              style={{ padding: '3px 9px', fontSize: 11.5 }}
              onClick={() => setConfirmEmpty(true)}
            >
              Empty Trash…
            </button>
          )
        )}
      </div>

      {localMsg && (
        <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>{localMsg}</div>
      )}

      {tab === 'trash' ? (
        trash.length === 0 ? (
          <div style={{ fontSize: 12, color: 'var(--text-secondary)', padding: '8px 0' }}>
            Trash is empty. Deleted cards and workspaces stay recoverable here for 30 days.
          </div>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 6, maxHeight: 280, overflowY: 'auto' }}>
            {trash.map((item) => {
              const daysLeft = Math.max(0, Math.ceil((item.expiresAtMs - Date.now()) / (24 * 3600 * 1000)));
              return (
                <div
                  key={item.id}
                  style={{
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    gap: 8,
                    padding: '7px 9px',
                    borderRadius: 8,
                    background: 'var(--bg-subtle)',
                    border: '1px solid var(--border)',
                    fontSize: 12,
                  }}
                >
                  <div style={{ minWidth: 0 }}>
                    <div style={{ fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                      {item.title}{' '}
                      <span style={{ fontWeight: 400, fontSize: 11, color: 'var(--text-secondary)' }}>
                        ({item.itemType})
                      </span>
                    </div>
                    <div style={{ fontSize: 11, color: 'var(--text-secondary)' }}>
                      Deleted by {item.deletedByDevice} · {daysLeft}d left
                    </div>
                  </div>
                  <div style={{ display: 'flex', gap: 5, flexShrink: 0 }}>
                    {confirmDeleteId === item.id ? (
                      <>
                        <button
                          type="button"
                          className="summon-btn danger"
                          style={{ padding: '3px 7px', fontSize: 11 }}
                          disabled={busyId === item.id}
                          onClick={() => void handleDeletePermanent(item)}
                        >
                          Confirm
                        </button>
                        <button
                          type="button"
                          className="summon-btn"
                          style={{ padding: '3px 7px', fontSize: 11 }}
                          onClick={() => setConfirmDeleteId(null)}
                        >
                          Cancel
                        </button>
                      </>
                    ) : (
                      <>
                        <button
                          type="button"
                          className="summon-btn primary"
                          style={{ padding: '3px 8px', fontSize: 11 }}
                          disabled={busyId === item.id}
                          onClick={() => void handleRestore(item)}
                        >
                          Restore
                        </button>
                        <button
                          type="button"
                          className="summon-btn danger"
                          style={{ padding: '3px 7px', fontSize: 11 }}
                          disabled={busyId === item.id}
                          onClick={() => setConfirmDeleteId(item.id)}
                        >
                          Delete
                        </button>
                      </>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        )
      ) : activity.length === 0 ? (
        <div style={{ fontSize: 12, color: 'var(--text-secondary)', padding: '8px 0' }}>
          No recent workspace activity yet.
        </div>
      ) : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 6, maxHeight: 280, overflowY: 'auto' }}>
          {activity.map((entry) => (
            <div
              key={entry.id}
              style={{
                display: 'flex',
                justifyContent: 'space-between',
                alignItems: 'center',
                gap: 8,
                padding: '6px 8px',
                borderRadius: 7,
                background: 'var(--bg-subtle)',
                fontSize: 12,
              }}
            >
              <span style={{ minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                <strong>{formatActivityEventType(entry.eventType)}</strong>: {entry.targetTitle}
              </span>
              <span style={{ color: 'var(--text-secondary)', fontSize: 11, flexShrink: 0 }}>
                {entry.actorDeviceName} · {new Date(entry.createdAtMs).toLocaleTimeString()}
              </span>
            </div>
          ))}
        </div>
      )}
    </div>
  );
};

export const CardVersionHistoryList: React.FC<{
  cardId: string;
  currentCard?: Card;
  cardsById?: Record<string, Card>;
  onRestored?: () => void;
}> = ({ cardId, currentCard, cardsById, onRestored }) => {
  const [revisions, setRevisions] = useState<CardRevisionRecord[]>([]);
  const [totalCount, setTotalCount] = useState<number>(0);
  const [pinnedOnly, setPinnedOnly] = useState(false);
  const [namedLabel, setNamedLabel] = useState('');
  const [busyId, setBusyId] = useState<string | null>(null);
  const [selectedDiffRevId, setSelectedDiffRevId] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const reqSeqRef = useRef(0);

  const selectedDiffRev = useMemo(
    () => (selectedDiffRevId ? revisions.find((r) => r.id === selectedDiffRevId) ?? null : null),
    [revisions, selectedDiffRevId]
  );

  const activeDiff = useMemo(() => {
    if (!selectedDiffRev || !currentCard) return null;
    return computeCardRevisionDiff(selectedDiffRev.snapshot, currentCard, cardsById);
  }, [cardsById, currentCard, selectedDiffRev]);

  const reload = useCallback(async () => {
    const seq = ++reqSeqRef.current;
    try {
      const [allRevs, filtered] = await Promise.all([
        window.summon.syncListRevisions(cardId, false),
        pinnedOnly ? window.summon.syncListRevisions(cardId, true) : Promise.resolve(null),
      ]);
      if (reqSeqRef.current !== seq) return;
      setTotalCount(allRevs.length);
      setRevisions(filtered ?? allRevs);
    } catch {
      // Ignore transient IPC error
    }
  }, [cardId, pinnedOnly]);

  useEffect(() => {
    void reload();
  }, [reload]);

  const handleSaveNamed = async (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = namedLabel.trim();
    if (!trimmed) return;
    setBusyId('__save__');
    setNotice(null);
    try {
      const res = await window.summon.syncSaveNamedRevision(cardId, trimmed);
      if (!res.ok) {
        setNotice(res.error ?? 'Could not save version.');
      } else {
        setNamedLabel('');
        setNotice(`Saved pinned version “${trimmed}”.`);
        await reload();
      }
    } catch (err) {
      setNotice(err instanceof Error ? err.message : 'Could not save version.');
    } finally {
      setBusyId(null);
    }
  };

  const handleTogglePin = async (rev: CardRevisionRecord) => {
    setBusyId(rev.id);
    setNotice(null);
    try {
      const res = await window.summon.syncPinRevision(rev.id, !rev.isPinned, rev.label);
      if (!res.ok) {
        setNotice(res.error ?? 'Could not update pin state.');
      } else {
        await reload();
      }
    } catch (err) {
      setNotice(err instanceof Error ? err.message : 'Could not update pin state.');
    } finally {
      setBusyId(null);
    }
  };

  const handleRestore = async (rev: CardRevisionRecord) => {
    setBusyId(rev.id);
    setNotice(null);
    try {
      const res = await window.summon.syncRestoreRevision(cardId, rev.id);
      if (!res.ok) {
        setNotice(res.error ?? 'Restore failed.');
      } else {
        setNotice('Version restored (previous state saved as a safety snapshot).');
        await reload();
        onRestored?.();
      }
    } catch (err) {
      setNotice(err instanceof Error ? err.message : 'Restore failed.');
    } finally {
      setBusyId(null);
    }
  };

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
      <form onSubmit={(e) => void handleSaveNamed(e)} style={{ display: 'flex', gap: 6 }}>
        <input
          className="summon-input"
          value={namedLabel}
          onChange={(e) => setNamedLabel(e.target.value)}
          placeholder="Name a pinned snapshot (e.g. Before refactor)…"
          style={{ flex: 1, fontSize: 12, padding: '4px 8px' }}
        />
        <button
          type="submit"
          className="summon-btn primary"
          disabled={!namedLabel.trim() || busyId === '__save__'}
          style={{ padding: '4px 9px', fontSize: 11.5 }}
        >
          Save Version
        </button>
      </form>

      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
        <div style={{ display: 'flex', gap: 6 }}>
          <button
            type="button"
            className={`summon-btn${!pinnedOnly ? ' primary' : ''}`}
            style={{ padding: '2px 8px', fontSize: 11 }}
            onClick={() => setPinnedOnly(false)}
          >
            All ({totalCount})
          </button>
          <button
            type="button"
            className={`summon-btn${pinnedOnly ? ' primary' : ''}`}
            style={{ padding: '2px 8px', fontSize: 11 }}
            onClick={() => setPinnedOnly(true)}
          >
            Pinned
          </button>
        </div>
        {notice && <span style={{ fontSize: 11, color: 'var(--text-secondary)' }}>{notice}</span>}
      </div>

      {revisions.length === 0 ? (
        <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
          {pinnedOnly ? 'No pinned versions yet.' : 'No saved versions yet — edits automatically snapshot here.'}
        </div>
      ) : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 6, maxHeight: 200, overflowY: 'auto' }}>
          {revisions.map((rev) => (
            <div
              key={rev.id}
              style={{
                padding: '7px 9px',
                borderRadius: 8,
                border: '1px solid var(--border)',
                background: 'var(--bg-subtle)',
                fontSize: 12,
                display: 'flex',
                justifyContent: 'space-between',
                alignItems: 'center',
                gap: 8,
              }}
            >
              <div style={{ minWidth: 0 }}>
                <div style={{ fontWeight: 600, display: 'flex', alignItems: 'center', gap: 6 }}>
                  <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                    {rev.label || new Date(rev.createdAtMs).toLocaleString()}
                  </span>
                  {rev.isPinned && (
                    <span
                      style={{
                        fontSize: 10,
                        padding: '1px 5px',
                        borderRadius: 4,
                        background: 'var(--accent)',
                        color: 'var(--accent-text)',
                      }}
                    >
                      Pinned
                    </span>
                  )}
                </div>
                <div style={{ fontSize: 11, color: 'var(--text-secondary)' }}>
                  {rev.actorDeviceName} · {rev.summary} · {rev.revisionKind}
                </div>
              </div>
              <div style={{ display: 'flex', gap: 5, flexShrink: 0 }}>
                {currentCard && (
                  <button
                    type="button"
                    className={`summon-btn${selectedDiffRevId === rev.id ? ' primary' : ''}`}
                    style={{ padding: '2px 7px', fontSize: 11 }}
                    onClick={() => setSelectedDiffRevId((cur) => (cur === rev.id ? null : rev.id))}
                  >
                    {selectedDiffRevId === rev.id ? 'Hide Diff' : 'Diff'}
                  </button>
                )}
                <button
                  type="button"
                  className="summon-btn"
                  style={{ padding: '2px 7px', fontSize: 11 }}
                  disabled={busyId === rev.id}
                  onClick={() => void handleTogglePin(rev)}
                >
                  {rev.isPinned ? 'Unpin' : 'Pin'}
                </button>
                <button
                  type="button"
                  className="summon-btn primary"
                  style={{ padding: '2px 7px', fontSize: 11 }}
                  disabled={busyId === rev.id}
                  onClick={() => void handleRestore(rev)}
                >
                  Restore
                </button>
              </div>
            </div>
          ))}
        </div>
      )}

      {selectedDiffRev && activeDiff && (
        <div
          style={{
            padding: '9px 10px',
            borderRadius: 8,
            border: '1px solid var(--border)',
            background: 'var(--bg-panel)',
            display: 'flex',
            flexDirection: 'column',
            gap: 8,
            fontSize: 11.5,
          }}
        >
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
            <strong style={{ fontSize: 11.5 }}>
              Changes since “{selectedDiffRev.label || new Date(selectedDiffRev.createdAtMs).toLocaleString()}”
            </strong>
            <span style={{ fontSize: 10.5, color: 'var(--text-secondary)' }}>
              {activeDiff.usedLineFallback ? 'Line diff' : 'Word diff'} · Red = Snapshot · Green = Current
            </span>
          </div>

          {activeDiff.isIdentical ? (
            <div style={{ color: 'var(--text-secondary)', fontStyle: 'italic' }}>
              Identical to the current card.
            </div>
          ) : (
            <>
              {activeDiff.fieldChanges.length > 0 && (
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5 }}>
                  {activeDiff.fieldChanges.map((fc) => (
                    <span
                      key={fc.field}
                      style={{
                        fontSize: 10.5,
                        padding: '2px 7px',
                        borderRadius: 6,
                        background: 'var(--bg-subtle)',
                        border: '1px solid var(--border)',
                      }}
                    >
                      <strong>{fc.field}:</strong>{' '}
                      <span style={{ color: '#f87171', textDecoration: 'line-through' }}>{fc.oldValue}</span>{' '}
                      → <span style={{ color: '#22c55e', fontWeight: 600 }}>{fc.newValue}</span>
                    </span>
                  ))}
                </div>
              )}

              {activeDiff.textChunks.some((c) => c.kind !== 'equal') && (
                <div
                  style={{
                    maxHeight: 160,
                    overflowY: 'auto',
                    padding: '7px 9px',
                    borderRadius: 6,
                    background: 'var(--bg-subtle)',
                    border: '1px solid var(--border)',
                    whiteSpace: 'pre-wrap',
                    wordBreak: 'break-word',
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    lineHeight: 1.5,
                    userSelect: 'text',
                  }}
                >
                  {activeDiff.textChunks.map((chunk, idx) => {
                    if (chunk.kind === 'added') {
                      return (
                        <span
                          key={idx}
                          style={{
                            background: 'rgba(34, 197, 94, 0.22)',
                            color: '#16a34a',
                            borderRadius: 3,
                            padding: '0 2px',
                          }}
                        >
                          {chunk.text}
                        </span>
                      );
                    }
                    if (chunk.kind === 'removed') {
                      return (
                        <span
                          key={idx}
                          style={{
                            background: 'rgba(239, 68, 68, 0.22)',
                            color: '#ef4444',
                            textDecoration: 'line-through',
                            borderRadius: 3,
                            padding: '0 2px',
                          }}
                        >
                          {chunk.text}
                        </span>
                      );
                    }
                    return <React.Fragment key={idx}>{chunk.text}</React.Fragment>;
                  })}
                </div>
              )}
            </>
          )}
        </div>
      )}
    </div>
  );
};

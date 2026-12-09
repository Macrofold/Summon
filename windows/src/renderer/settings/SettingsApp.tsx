// Dedicated Settings Window (Themes & Appearance, Global Shortcut Recorder, General, Privacy & Storage).
// Subscribes live to Main WorkspaceController delta broadcasts via Zustand.

import React, { useEffect, useState } from 'react';
import { AvailableShellInfo } from '../../shared/terminalPathNormalizer';
import {
  ExportScope,
  ValidatedImportPayload,
} from '../../shared/types';
import { ExportModal, ImportPreviewModal } from '../components/ExchangeModals';
import { IconGlyph } from '../components/IconGlyph';
import { SummonBrandLockup, SummonKeycap } from '../components/SummonBrandMark';
import { AccountSettingsTab } from '../components/SyncAndHistoryViews';
import { ThemeStudio } from '../components/ThemeStudio';
import { AISettingsTab } from './AISettingsTab';
import { useCanvasStore } from '../store/useCanvasStore';

type SettingsTab = 'appearance' | 'shortcut' | 'general' | 'ai' | 'storage' | 'account';

const VALID_SETTINGS_TABS: ReadonlySet<SettingsTab> = new Set([
  'appearance',
  'shortcut',
  'general',
  'ai',
  'storage',
  'account',
]);

function readTabFromHash(): SettingsTab | null {
  if (typeof window === 'undefined') return null;
  const raw = window.location.hash.replace(/^#/, '').trim() as SettingsTab;
  return VALID_SETTINGS_TABS.has(raw) ? raw : null;
}

function readInitialSettingsTab(): SettingsTab {
  if (typeof window === 'undefined') return 'appearance';
  const param = new URLSearchParams(window.location.search).get('tab');
  if (param && VALID_SETTINGS_TABS.has(param as SettingsTab)) {
    return param as SettingsTab;
  }
  return readTabFromHash() ?? 'appearance';
}

const CODE_TO_ELECTRON_KEY: Record<string, string> = {
  Space: 'Space',
  Tab: 'Tab',
  Enter: 'Return',
  Backspace: 'Backspace',
  Delete: 'Delete',
  Insert: 'Insert',
  Home: 'Home',
  End: 'End',
  PageUp: 'PageUp',
  PageDown: 'PageDown',
  ArrowUp: 'Up',
  ArrowDown: 'Down',
  ArrowLeft: 'Left',
  ArrowRight: 'Right',
  Semicolon: ';',
  Equal: '=',
  Comma: ',',
  Minus: '-',
  Period: '.',
  Slash: '/',
  Backquote: '`',
  BracketLeft: '[',
  Backslash: '\\',
  BracketRight: ']',
  Quote: "'",
};

function keyboardEventToElectronAccelerator(e: KeyboardEvent): string | null {
  if (['Control', 'Shift', 'Alt', 'Meta'].includes(e.key)) return null;
  const parts: string[] = [];
  if (e.ctrlKey) parts.push('Control');
  if (e.altKey) parts.push('Alt');
  if (e.shiftKey) parts.push('Shift');
  if (e.metaKey) parts.push('Super');
  if (parts.length === 0) return null; // Require at least one modifier

  // Prefer physical `e.code` so Shift+punctuation (e.g. Ctrl+Shift+;) records `;` instead of shifted `:`
  let keyName: string | null = null;
  if (e.code && e.code in CODE_TO_ELECTRON_KEY) {
    keyName = CODE_TO_ELECTRON_KEY[e.code];
  } else if (/^Key([A-Z])$/.test(e.code)) {
    keyName = e.code.slice(3);
  } else if (/^Digit([0-9])$/.test(e.code)) {
    keyName = e.code.slice(5);
  } else if (/^F([1-9]|1[0-9]|2[0-4])$/.test(e.code)) {
    keyName = e.code;
  } else if (e.key.length === 1) {
    keyName = e.key.toUpperCase();
  } else if (e.key.startsWith('Arrow')) {
    keyName = e.key.replace('Arrow', '');
  } else {
    keyName = e.key;
  }

  parts.push(keyName);
  return parts.join('+');
}

export const SettingsApp: React.FC = () => {
  const local = useCanvasStore((s) => s.local);
  const health = useCanvasStore((s) => s.health);
  const profiles = useCanvasStore((s) => s.profiles);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const hotkeyStatus = useCanvasStore((s) => s.hotkeyStatus);
  const mutate = useCanvasStore((s) => s.mutate);

  const [tab, setTab] = useState<SettingsTab>(readInitialSettingsTab);
  const [recordingShortcut, setRecordingShortcut] = useState(false);
  const [liveHotkeyStatus, setLiveHotkeyStatus] = useState(hotkeyStatus);
  const [shells, setShells] = useState<AvailableShellInfo[]>([]);
  const [exportScope, setExportScope] = useState<ExportScope | null>(null);
  const [importPayload, setImportPayload] = useState<ValidatedImportPayload | null>(null);
  const [statusMessage, setStatusMessage] = useState<string | null>(null);
  const [confirmClearBrowser, setConfirmClearBrowser] = useState(false);
  const [updateStatus, setUpdateStatus] = useState<{
    enabled: boolean;
    state: string;
    availableVersion: string | null;
    releaseUrl: string | null;
    message: string | null;
  } | null>(null);
  const [checkingUpdate, setCheckingUpdate] = useState(false);

  useEffect(() => {
    const onHashChange = () => {
      const next = readTabFromHash();
      if (next) setTab(next);
    };
    window.addEventListener('hashchange', onHashChange);
    return () => window.removeEventListener('hashchange', onHashChange);
  }, []);

  useEffect(() => {
    setLiveHotkeyStatus(hotkeyStatus);
  }, [hotkeyStatus]);

  useEffect(() => {
    void window.summon.termListShells().then(setShells).catch(() => setShells([]));
    void window.summon.updateGetStatus().then(setUpdateStatus).catch(() => null);
    const unsubTab = window.summon.onSettingsSelectTab?.((nextTab) => {
      if (VALID_SETTINGS_TABS.has(nextTab as SettingsTab)) {
        setTab(nextTab as SettingsTab);
      }
    });
    return () => {
      unsubTab?.();
    };
  }, []);

  useEffect(() => {
    if (!recordingShortcut) return;
    const onKeyDown = (e: KeyboardEvent) => {
      e.preventDefault();
      e.stopPropagation();
      if (e.key === 'Escape') {
        setRecordingShortcut(false);
        return;
      }
      const accel = keyboardEventToElectronAccelerator(e);
      if (!accel) return;
      setRecordingShortcut(false);
      void window.summon
        .registerHotkey(accel)
        .then((st) => {
          setLiveHotkeyStatus(st);
        })
        .catch(() => {
          setStatusMessage('Could not register global shortcut.');
        });
    };
    window.addEventListener('keydown', onKeyDown, true);
    return () => window.removeEventListener('keydown', onKeyDown, true);
  }, [recordingShortcut]);

  const activeProfileName = profiles.find((p) => p.id === activeProfileId)?.name ?? 'Profile';

  const handleImportClick = async () => {
    const res = await window.summon.pickAndInspectImport();
    if (res.cancelled) return;
    if (!res.ok || !res.payload) {
      setStatusMessage(res.error ?? 'Import inspection failed.');
      return;
    }
    setImportPayload(res.payload);
  };

  return (
    <div
      style={{
        display: 'flex',
        width: '100%',
        height: '100%',
        background: 'var(--bg-panel)',
        color: 'var(--text-primary)',
      }}
    >
      {/* Left Navigation Sidebar */}
      <div
        style={{
          width: 210,
          padding: 14,
          background: 'var(--bg-header)',
          borderRight: '1px solid var(--border)',
          display: 'flex',
          flexDirection: 'column',
          gap: 4,
          flexShrink: 0,
        }}
      >
        <div style={{ padding: '4px 6px 14px', borderBottom: '1px solid var(--border)', marginBottom: 6 }}>
          <SummonBrandLockup markSize={22} titleSize={15} badgeText="SETTINGS" />
        </div>

        {(
          [
            { id: 'appearance', label: 'Themes & Appearance', icon: 'Palette' },
            { id: 'shortcut', label: 'Global Shortcut', icon: 'Command' },
            { id: 'general', label: 'General & Terminal', icon: 'SlidersHorizontal' },
            { id: 'ai', label: 'AI & Agents', icon: 'Sparkles' },
            { id: 'storage', label: 'Privacy & Storage', icon: 'HardDrive' },
            { id: 'account', label: 'Account & Sync', icon: 'User' },
          ] as const
        ).map((item) => (
          <button
            key={item.id}
            type="button"
            onClick={() => setTab(item.id)}
            style={{
              textAlign: 'left',
              padding: '8px 10px',
              borderRadius: 8,
              border: 'none',
              background: tab === item.id ? 'var(--accent)' : 'transparent',
              color: tab === item.id ? 'var(--accent-text)' : 'var(--text-primary)',
              fontWeight: tab === item.id ? 600 : 500,
              fontSize: 13,
              display: 'flex',
              alignItems: 'center',
              gap: 8,
            }}
          >
            <IconGlyph lucideName={item.icon} size={15} />
            {item.label}
          </button>
        ))}
      </div>

      {/* Right Content Pane */}
      <div style={{ flex: 1, overflowY: 'auto', padding: 22, display: 'flex', flexDirection: 'column', gap: 18 }}>
        {statusMessage && (
          <div
            style={{
              padding: '8px 12px',
              borderRadius: 8,
              background: 'var(--bg-subtle)',
              border: '1px solid var(--accent)',
              fontSize: 12.5,
              display: 'flex',
              justifyContent: 'space-between',
              alignItems: 'center',
            }}
          >
            <span>{statusMessage}</span>
            <button type="button" className="summon-icon-btn" onClick={() => setStatusMessage(null)}>
              <IconGlyph lucideName="X" size={14} />
            </button>
          </div>
        )}

        {tab === 'appearance' && <ThemeStudio compact={false} />}

        {tab === 'ai' && <AISettingsTab />}

        {tab === 'shortcut' && (
          <div className="summon-section-card">
            <span className="summon-eyebrow">Global Hotkey</span>
            <h2 style={{ margin: 0, fontSize: 16, fontFamily: 'var(--font-title)' }}>Global Summon Shortcut</h2>
            <p style={{ margin: 0, fontSize: 12.5, color: 'var(--text-secondary)' }}>
              Press this shortcut anywhere on Windows to summon or dismiss your floating spatial canvas.
              Default is <SummonKeycap label="Ctrl+Space" compact />.
            </p>

            <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
              <button
                type="button"
                className={`summon-btn${recordingShortcut ? ' primary' : ''}`}
                onClick={() => setRecordingShortcut((r) => !r)}
                style={{ minWidth: 210, padding: '9px 14px', fontSize: 13 }}
              >
                {recordingShortcut
                  ? 'Press shortcut keys… (Esc to cancel)'
                  : <SummonKeycap label={liveHotkeyStatus.accelerator} />}
              </button>
              <span
                className="summon-tag-pill"
                style={{
                  color: liveHotkeyStatus.registered ? '#22c55e' : '#ef4444',
                  borderColor: liveHotkeyStatus.registered ? 'rgba(34,197,94,0.4)' : 'rgba(239,68,68,0.45)',
                }}
              >
                {liveHotkeyStatus.registered ? 'ACTIVE' : 'CONFLICT'}
              </span>
            </div>

            {liveHotkeyStatus.conflictMessage && (
              <div
                style={{
                  padding: 12,
                  borderRadius: 9,
                  border: '1px solid rgba(239, 68, 68, 0.5)',
                  background: 'rgba(239, 68, 68, 0.1)',
                  fontSize: 12.5,
                  display: 'flex',
                  flexDirection: 'column',
                  gap: 8,
                }}
              >
                <div>{liveHotkeyStatus.conflictMessage}</div>
                <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                  {liveHotkeyStatus.suggestedAlternates.map((alt) => (
                    <button
                      key={alt}
                      type="button"
                      className="summon-btn"
                      onClick={() =>
                        void window.summon
                          .registerHotkey(alt)
                          .then(setLiveHotkeyStatus)
                          .catch(() => setStatusMessage('Could not register global shortcut.'))
                      }
                    >
                      Use {alt}
                    </button>
                  ))}
                </div>
              </div>
            )}
          </div>
        )}

        {tab === 'general' && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
            <div className="summon-section-card">
              <span className="summon-eyebrow">System &amp; Clipboard</span>
              <h2 style={{ margin: 0, fontSize: 16, fontFamily: 'var(--font-title)' }}>General &amp; Windows Direct Integration</h2>

            <label style={{ display: 'flex', gap: 10, alignItems: 'flex-start', cursor: 'pointer' }}>
              <input
                type="checkbox"
                checked={local.launchAtLogin}
                onChange={(e) =>
                  void mutate({ type: 'updateLocalSettings', patch: { launchAtLogin: e.target.checked } })
                }
                style={{ marginTop: 3 }}
              />
              <div>
                <div style={{ fontWeight: 600 }}>Launch Summon at Windows Sign-In</div>
                <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                  Starts silently in the System Tray so your global shortcut works immediately after login.
                </div>
              </div>
            </label>

            <label style={{ display: 'flex', gap: 10, alignItems: 'flex-start', cursor: 'pointer' }}>
              <input
                type="checkbox"
                checked={local.showInDockOrTaskbar}
                onChange={(e) =>
                  void mutate({
                    type: 'updateLocalSettings',
                    patch: { showInDockOrTaskbar: e.target.checked },
                  })
                }
                style={{ marginTop: 3 }}
              />
              <div>
                <div style={{ fontWeight: 600 }}>Show Overlay in Windows Taskbar</div>
                <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                  By default Summon lives cleanly in the System Tray so the floating HUD does not clutter your Taskbar.
                </div>
              </div>
            </label>

            <label style={{ display: 'flex', gap: 10, alignItems: 'flex-start', cursor: 'pointer' }}>
              <input
                type="checkbox"
                checked={local.autoPasteEnabled}
                onChange={(e) =>
                  void mutate({
                    type: 'updateLocalSettings',
                    patch: { autoPasteEnabled: e.target.checked },
                  })
                }
                style={{ marginTop: 3 }}
              />
              <div>
                <div style={{ fontWeight: 600 }}>Auto-Paste Snippet on Click (Ctrl+V)</div>
                <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                  Copies resolved text, restores your previous app, and sends Ctrl+V. Hold <strong>Alt+Click</strong>{' '}
                  anytime to copy without pasting. Elevated Administrator targets safely show a bottom toast instead.
                </div>
              </div>
            </label>

            <div style={{ fontSize: 12, color: 'var(--text-secondary)', paddingTop: 2 }}>
              <strong>Canvas tip:</strong> Cards, zones, and floating windows snap to the subtle 16-pt grid by default. Hold{' '}
              <strong>Shift</strong> while dragging or resizing for free placement.
            </div>

            </div>

            <div className="summon-section-card">
              <span className="summon-eyebrow">Flow Multipliers</span>
              <h3 style={{ margin: 0, fontSize: 14.5, fontFamily: 'var(--font-title)' }}>Peek, Pinning &amp; Auto-Switch</h3>

              <label style={{ display: 'flex', gap: 10, alignItems: 'flex-start', cursor: 'pointer' }}>
                <input
                  type="checkbox"
                  checked={local.holdToPeekEnabled}
                  onChange={(e) =>
                    void mutate({
                      type: 'updateLocalSettings',
                      patch: { holdToPeekEnabled: e.target.checked },
                    })
                  }
                  style={{ marginTop: 3 }}
                />
                <div style={{ flex: 1 }}>
                  <div style={{ fontWeight: 600 }}>Hold Global Shortcut to Peek (Zero Focus Theft)</div>
                  <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                    Quick tap opens Summon interactively; holding past {local.holdToPeekThresholdMs ?? 550} ms peeks at your board
                    without stealing focus from your active app and dismisses on key release.
                  </div>
                  {local.holdToPeekEnabled && (
                    <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 6 }}>
                      <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>Hold threshold:</span>
                      <input
                        type="range"
                        min={350}
                        max={1000}
                        step={50}
                        value={local.holdToPeekThresholdMs ?? 550}
                        onChange={(e) =>
                          void mutate({
                            type: 'updateLocalSettings',
                            patch: { holdToPeekThresholdMs: Number(e.target.value) },
                          })
                        }
                      />
                      <span style={{ fontSize: 11.5, fontFamily: 'monospace' }}>{local.holdToPeekThresholdMs ?? 550} ms</span>
                    </div>
                  )}
                </div>
              </label>

              <label style={{ display: 'flex', gap: 10, alignItems: 'flex-start', cursor: 'pointer' }}>
                <input
                  type="checkbox"
                  checked={local.autoSwitchProfiles}
                  onChange={(e) =>
                    void mutate({
                      type: 'updateLocalSettings',
                      patch: { autoSwitchProfiles: e.target.checked },
                    })
                  }
                  style={{ marginTop: 3 }}
                />
                <div>
                  <div style={{ fontWeight: 600 }}>Auto-Switch Profile by Frontmost App</div>
                  <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                    Automatically switches to the profile bound to your active app before the overlay appears.
                    Press <strong>Ctrl+L</strong> in Quick-Jump to lock the current profile temporarily.
                  </div>
                </div>
              </label>

              <label style={{ display: 'flex', gap: 10, alignItems: 'flex-start', cursor: 'pointer' }}>
                <input
                  type="checkbox"
                  checked={local.restorePinsOnLaunch}
                  onChange={(e) =>
                    void mutate({
                      type: 'updateLocalSettings',
                      patch: { restorePinsOnLaunch: e.target.checked },
                    })
                  }
                  style={{ marginTop: 3 }}
                />
                <div>
                  <div style={{ fontWeight: 600 }}>Restore Pinned Floating Cards on Launch</div>
                  <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                    Reopens pinned Tear-Off cards (up to 6) in their saved screen positions when Summon starts.
                  </div>
                </div>
              </label>

              <div className="summon-advanced-well">
                <span className="summon-eyebrow">Advanced</span>
                <label style={{ display: 'flex', gap: 10, alignItems: 'flex-start', cursor: 'pointer' }}>
                  <input
                    type="checkbox"
                    checked={Boolean(local.developerMode)}
                    onChange={(e) =>
                      void mutate({
                        type: 'updateLocalSettings',
                        patch: { developerMode: e.target.checked },
                      })
                    }
                    style={{ marginTop: 3 }}
                  />
                  <div>
                    <div style={{ fontWeight: 600 }}>Developer Mode</div>
                    <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                      Shows advanced diagnostics such as Raw Log view toggles inside AI chat and task windows.
                    </div>
                  </div>
                </label>
              </div>
            </div>

            <div className="summon-section-card">
              <span className="summon-eyebrow">Terminal</span>
              <h3 style={{ margin: 0, fontSize: 14.5, fontFamily: 'var(--font-title)' }}>Terminal Defaults (This PC)</h3>

              <label style={{ display: 'flex', flexDirection: 'column', gap: 5, maxWidth: 340 }}>
                <span style={{ fontSize: 12, fontWeight: 600 }}>Default Terminal Shell</span>
                <select
                  className="summon-input"
                  value={local.defaultTerminalShell ?? ''}
                  onChange={(e) =>
                    void mutate({
                      type: 'updateLocalSettings',
                      patch: { defaultTerminalShell: e.target.value || null },
                    })
                  }
                >
                  <option value="">Automatic (PowerShell 7 → Windows PowerShell)</option>
                  {local.defaultTerminalShell &&
                    !shells.some((sh) => sh.id === local.defaultTerminalShell) && (
                      <option value={local.defaultTerminalShell}>
                        {local.defaultTerminalShell} (Not currently installed)
                      </option>
                    )}
                  {shells.map((sh) => (
                    <option key={sh.id} value={sh.id}>
                      {sh.label}
                    </option>
                  ))}
                </select>
              </label>

              <label style={{ display: 'flex', gap: 10, alignItems: 'flex-start', cursor: 'pointer' }}>
                <input
                  type="checkbox"
                  checked={local.terminalCtrlCCopiesWhenSelected}
                  onChange={(e) =>
                    void mutate({
                      type: 'updateLocalSettings',
                      patch: { terminalCtrlCCopiesWhenSelected: e.target.checked },
                    })
                  }
                  style={{ marginTop: 3 }}
                />
                <div>
                  <div style={{ fontWeight: 600 }}>Ctrl+C Copies When Text Is Selected in Terminal</div>
                  <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                    Matches Windows Terminal: Ctrl+C copies when text is highlighted and sends SIGINT (stop) otherwise.
                    Ctrl+Shift+C / Ctrl+Shift+V always copy and paste.
                  </div>
                </div>
              </label>
            </div>

            <div className="summon-section-card">
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10 }}>
                <div>
                  <span className="summon-eyebrow">Updates</span>
                  <div style={{ fontWeight: 600, fontSize: 13.5, marginTop: 2 }}>App Updates</div>
                  <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                    {updateStatus?.message ||
                      (updateStatus?.enabled
                        ? 'Check for signed Windows releases on demand without interrupting open terminals or browsers.'
                        : 'Update feed not configured in this build — zero background network calls.')}
                  </div>
                </div>
                <div style={{ display: 'flex', gap: 6, flexShrink: 0 }}>
                  {updateStatus?.releaseUrl && (
                    <button
                      type="button"
                      className="summon-btn primary"
                      onClick={() => void window.summon.browserOpenExternal(updateStatus.releaseUrl!)}
                    >
                      Download Update ↗
                    </button>
                  )}
                  <button
                    type="button"
                    className="summon-btn"
                    disabled={checkingUpdate}
                    onClick={async () => {
                      setCheckingUpdate(true);
                      try {
                        const next = await window.summon.updateCheck();
                        setUpdateStatus(next);
                      } catch {
                        setStatusMessage('Could not check for updates right now.');
                      } finally {
                        setCheckingUpdate(false);
                      }
                    }}
                  >
                    {checkingUpdate ? 'Checking…' : 'Check for Updates'}
                  </button>
                </div>
              </div>
            </div>
          </div>
        )}

        {tab === 'storage' && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
            <div className="summon-section-card">
              <span className="summon-eyebrow">Local-First Storage</span>
              <h2 style={{ margin: 0, fontSize: 16, fontFamily: 'var(--font-title)' }}>Local-First Storage &amp; Cross-OS Transfer</h2>
              <p style={{ margin: 0, fontSize: 12.5, color: 'var(--text-secondary)' }}>
                All profiles, cards, themes, version history, and 30-day trash live locally in{' '}
                <code>summon.sqlite</code> with zero telemetry or background network calls. Machine-local settings and
                per-PC terminal overrides stay separate from portable workspace data and <code>.summon.json</code> exports.
              </p>

              <div
                style={{
                  padding: 12,
                  borderRadius: 9,
                  background: 'var(--bg-subtle)',
                  border: '1px solid var(--border)',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'space-between',
                  gap: 10,
                }}
              >
                <div style={{ minWidth: 0 }}>
                  <div style={{ fontSize: 11, color: 'var(--text-secondary)' }}>Data Folder</div>
                  <div style={{ fontFamily: 'var(--font-mono)', fontSize: 11.5, overflow: 'hidden', textOverflow: 'ellipsis' }}>
                    {health.storagePath || '%LOCALAPPDATA%\\Summon'}
                  </div>
                </div>
                <button
                  type="button"
                  className="summon-btn"
                  onClick={() => void window.summon.revealStorageFolder()}
                >
                  Open in Explorer
                </button>
              </div>

              <div style={{ display: 'flex', gap: 10, flexWrap: 'wrap' }}>
                <button
                  type="button"
                  className="summon-btn primary"
                  onClick={() => setExportScope({ kind: 'workspace' })}
                >
                  Export Full Workspace (.summon.json)…
                </button>
                <button type="button" className="summon-btn" onClick={() => void handleImportClick()}>
                  Import .summon.json…
                </button>
              </div>
            </div>

            <div className="summon-advanced-well">
              <span className="summon-eyebrow">Browser Cache</span>
              <h3 style={{ margin: 0, fontSize: 14, fontFamily: 'var(--font-title)' }}>Embedded Browser Data</h3>
              <p style={{ margin: '0 0 10px', fontSize: 12, color: 'var(--text-secondary)' }}>
                Browser cards share an isolated persistent Chromium session stored locally on this PC (never exported).
              </p>
              {confirmClearBrowser ? (
                <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
                  <span style={{ fontSize: 12, color: '#f87171' }}>Sign out of all Browser cards and clear cache?</span>
                  <button
                    type="button"
                    className="summon-btn danger"
                    onClick={async () => {
                      try {
                        await window.summon.browserClearData();
                        setConfirmClearBrowser(false);
                        setStatusMessage('Browser cookies and cache cleared.');
                      } catch {
                        setStatusMessage('Could not clear browser data.');
                      }
                    }}
                  >
                    Confirm Clear
                  </button>
                  <button type="button" className="summon-btn" onClick={() => setConfirmClearBrowser(false)}>
                    Cancel
                  </button>
                </div>
              ) : (
                <button
                  type="button"
                  className="summon-btn danger"
                  onClick={() => setConfirmClearBrowser(true)}
                >
                  Clear Browser Cookies &amp; Cache…
                </button>
              )}
            </div>
          </div>
        )}

        {tab === 'account' && (
          <AccountSettingsTab
            profileCount={profiles.length}
            cardCount={Object.keys(cardsById).length}
            activeProfileId={activeProfileId}
          />
        )}
      </div>

      {exportScope && (
        <ExportModal
          scope={exportScope}
          onClose={() => setExportScope(null)}
          onExported={(fp) => setStatusMessage(`Saved export to ${fp}`)}
        />
      )}

      {importPayload && (
        <ImportPreviewModal
          payload={importPayload}
          currentProfileCount={profiles.length}
          currentCardCount={Object.keys(cardsById).length}
          activeProfileName={activeProfileName}
          onClose={() => setImportPayload(null)}
          onCommitted={(res) =>
            setStatusMessage(
              `Imported ${res.importedCardCount} cards across ${res.importedProfileCount} profile(s) (${res.importedImageCount} images).`
            )
          }
        />
      )}
    </div>
  );
};

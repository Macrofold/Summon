// Dedicated Settings Window (Themes & Appearance, Global Shortcut Recorder, General, Privacy & Storage).
// Subscribes live to Main WorkspaceController delta broadcasts via Zustand.

import React, { useEffect, useState } from 'react';
import { AvailableShellInfo } from '../../shared/terminalPathNormalizer';
import {
  ALL_THEMES,
  THEME_CATEGORIES,
  ThemeCategory,
  getThemesInCategory,
} from '../../shared/themes';
import {
  AppearancePreference,
  ExportScope,
  ReadingTextScale,
  ValidatedImportPayload,
} from '../../shared/types';
import { ExportModal, ImportPreviewModal } from '../components/ExchangeModals';
import { IconGlyph } from '../components/IconGlyph';
import { useCanvasStore } from '../store/useCanvasStore';

type SettingsTab = 'appearance' | 'shortcut' | 'general' | 'storage';

function keyboardEventToElectronAccelerator(e: KeyboardEvent): string | null {
  if (['Control', 'Shift', 'Alt', 'Meta'].includes(e.key)) return null;
  const parts: string[] = [];
  if (e.ctrlKey) parts.push('Control');
  if (e.altKey) parts.push('Alt');
  if (e.shiftKey) parts.push('Shift');
  if (e.metaKey) parts.push('Super');
  if (parts.length === 0) return null; // Require at least one modifier

  let keyName = e.key;
  if (e.code === 'Space' || keyName === ' ') keyName = 'Space';
  else if (keyName.length === 1) keyName = keyName.toUpperCase();
  else if (keyName.startsWith('Arrow')) keyName = keyName.replace('Arrow', '');

  parts.push(keyName);
  return parts.join('+');
}

export const SettingsApp: React.FC = () => {
  const settings = useCanvasStore((s) => s.settings);
  const local = useCanvasStore((s) => s.local);
  const health = useCanvasStore((s) => s.health);
  const profiles = useCanvasStore((s) => s.profiles);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const hotkeyStatus = useCanvasStore((s) => s.hotkeyStatus);
  const mutate = useCanvasStore((s) => s.mutate);

  const [tab, setTab] = useState<SettingsTab>('appearance');
  const [themeCategory, setThemeCategory] = useState<ThemeCategory>('All');
  const [recordingShortcut, setRecordingShortcut] = useState(false);
  const [liveHotkeyStatus, setLiveHotkeyStatus] = useState(hotkeyStatus);
  const [shells, setShells] = useState<AvailableShellInfo[]>([]);
  const [exportScope, setExportScope] = useState<ExportScope | null>(null);
  const [importPayload, setImportPayload] = useState<ValidatedImportPayload | null>(null);
  const [statusMessage, setStatusMessage] = useState<string | null>(null);
  const [confirmClearBrowser, setConfirmClearBrowser] = useState(false);

  useEffect(() => {
    setLiveHotkeyStatus(hotkeyStatus);
  }, [hotkeyStatus]);

  useEffect(() => {
    void window.summon.termListShells().then(setShells);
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
      void window.summon.registerHotkey(accel).then((st) => {
        setLiveHotkeyStatus(st);
      });
    };
    window.addEventListener('keydown', onKeyDown, true);
    return () => window.removeEventListener('keydown', onKeyDown, true);
  }, [recordingShortcut]);

  const activeProfileName = profiles.find((p) => p.id === activeProfileId)?.name ?? 'Profile';
  const visibleThemes = getThemesInCategory(themeCategory);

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
        <div style={{ fontWeight: 700, fontSize: 15, padding: '4px 8px 12px', fontFamily: 'var(--font-title)' }}>
          Summon Settings
        </div>

        {(
          [
            { id: 'appearance', label: 'Themes & Appearance', icon: 'Palette' },
            { id: 'shortcut', label: 'Global Shortcut', icon: 'Command' },
            { id: 'general', label: 'General & Terminal', icon: 'SlidersHorizontal' },
            { id: 'storage', label: 'Privacy & Storage', icon: 'HardDrive' },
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

        {tab === 'appearance' && (
          <>
            <div>
              <h2 style={{ margin: '0 0 8px', fontSize: 16 }}>Appearance Mode</h2>
              <div style={{ display: 'flex', gap: 8 }}>
                {(['system', 'light', 'dark'] as AppearancePreference[]).map((mode) => (
                  <button
                    key={mode}
                    type="button"
                    className={`summon-btn${settings.appearancePreference === mode ? ' primary' : ''}`}
                    style={{ textTransform: 'capitalize' }}
                    onClick={() =>
                      void mutate({
                        type: 'updatePortableSettings',
                        patch: { appearancePreference: mode },
                      })
                    }
                  >
                    {mode}
                  </button>
                ))}
              </div>
            </div>

            <div>
              <h2 style={{ margin: '0 0 8px', fontSize: 16 }}>
                Themes ({ALL_THEMES.length} Dual-Mode Curated)
              </h2>
              <div style={{ display: 'flex', gap: 6, marginBottom: 10, flexWrap: 'wrap' }}>
                {THEME_CATEGORIES.map((cat) => (
                  <button
                    key={cat}
                    type="button"
                    className={`summon-btn${themeCategory === cat ? ' primary' : ''}`}
                    style={{ padding: '4px 9px', fontSize: 12 }}
                    onClick={() => setThemeCategory(cat)}
                  >
                    {cat}
                  </button>
                ))}
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(175px, 1fr))', gap: 10 }}>
                {visibleThemes.map((t) => {
                  const selected = settings.themeId === t.id;
                  return (
                    <button
                      key={t.id}
                      type="button"
                      onClick={() =>
                        void mutate({ type: 'updatePortableSettings', patch: { themeId: t.id } })
                      }
                      style={{
                        textAlign: 'left',
                        padding: 10,
                        borderRadius: 10,
                        border: selected ? '2px solid var(--accent)' : '1px solid var(--border)',
                        background: 'var(--bg-subtle)',
                        display: 'flex',
                        flexDirection: 'column',
                        gap: 6,
                      }}
                    >
                      <div style={{ display: 'flex', gap: 4 }}>
                        <span style={{ width: 16, height: 16, borderRadius: 4, background: t.light.panelSurfaceHex, border: '1px solid rgba(0,0,0,0.15)' }} />
                        <span style={{ width: 16, height: 16, borderRadius: 4, background: t.dark.panelSurfaceHex, border: '1px solid rgba(255,255,255,0.15)' }} />
                        <span style={{ width: 16, height: 16, borderRadius: 4, background: t.dark.accentHex }} />
                      </div>
                      <div style={{ fontWeight: 650, fontSize: 13 }}>{t.name}</div>
                      <div style={{ fontSize: 11, color: 'var(--text-secondary)', lineHeight: 1.3 }}>
                        {t.tagline}
                      </div>
                    </button>
                  );
                })}
              </div>
            </div>

            {settings.customThemes.length > 0 && (
              <div>
                <h2 style={{ margin: '0 0 8px', fontSize: 15 }}>My Themes ({settings.customThemes.length})</h2>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                  {settings.customThemes.map((ct) => (
                    <button
                      key={ct.id}
                      type="button"
                      className={`summon-btn${settings.themeId === ct.id ? ' primary' : ''}`}
                      onClick={() =>
                        void mutate({ type: 'updatePortableSettings', patch: { themeId: ct.id } })
                      }
                    >
                      {ct.name}
                    </button>
                  ))}
                </div>
              </div>
            )}

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 14 }}>
              <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
                <span style={{ fontSize: 12, fontWeight: 600 }}>
                  Light Backdrop Tint ({Math.round(settings.backdropTintLight * 100)}%)
                </span>
                <input
                  type="range"
                  min={0}
                  max={0.6}
                  step={0.02}
                  value={settings.backdropTintLight}
                  onChange={(e) =>
                    void mutate({
                      type: 'updatePortableSettings',
                      patch: { backdropTintLight: Number(e.target.value) },
                    })
                  }
                />
              </label>
              <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
                <span style={{ fontSize: 12, fontWeight: 600 }}>
                  Dark Backdrop Tint ({Math.round(settings.backdropTintDark * 100)}%)
                </span>
                <input
                  type="range"
                  min={0}
                  max={0.6}
                  step={0.02}
                  value={settings.backdropTintDark}
                  onChange={(e) =>
                    void mutate({
                      type: 'updatePortableSettings',
                      patch: { backdropTintDark: Number(e.target.value) },
                    })
                  }
                />
              </label>
            </div>

            <div style={{ display: 'flex', gap: 16, alignItems: 'center', flexWrap: 'wrap' }}>
              <div>
                <div style={{ fontSize: 12, fontWeight: 600, marginBottom: 6 }}>Reading Text Scale</div>
                <div style={{ display: 'flex', gap: 6 }}>
                  {(
                    [
                      { id: 'standard', label: 'Standard (1.0×)' },
                      { id: 'large', label: 'Large (1.18×)' },
                      { id: 'extraLarge', label: 'Extra Large (1.36×)' },
                    ] as Array<{ id: ReadingTextScale; label: string }>
                  ).map((item) => (
                    <button
                      key={item.id}
                      type="button"
                      className={`summon-btn${settings.readingTextScale === item.id ? ' primary' : ''}`}
                      onClick={() =>
                        void mutate({
                          type: 'updatePortableSettings',
                          patch: { readingTextScale: item.id },
                        })
                      }
                    >
                      {item.label}
                    </button>
                  ))}
                </div>
              </div>

              <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
                <span style={{ fontSize: 12, fontWeight: 600 }}>Running Glow Color</span>
                <input
                  type="color"
                  value={settings.runningGlowColorHex}
                  onChange={(e) =>
                    void mutate({
                      type: 'updatePortableSettings',
                      patch: { runningGlowColorHex: e.target.value },
                    })
                  }
                  style={{ width: 44, height: 28, border: 'none', background: 'transparent' }}
                />
              </label>
            </div>
          </>
        )}

        {tab === 'shortcut' && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
            <h2 style={{ margin: 0, fontSize: 16 }}>Global Summon Shortcut</h2>
            <p style={{ margin: 0, fontSize: 12.5, color: 'var(--text-secondary)' }}>
              Press this shortcut anywhere on Windows to summon or dismiss your floating spatial canvas.
              Default is <code>Control+Space</code>.
            </p>

            <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
              <button
                type="button"
                className={`summon-btn${recordingShortcut ? ' primary' : ''}`}
                onClick={() => setRecordingShortcut((r) => !r)}
                style={{ minWidth: 200, padding: '10px 14px', fontSize: 13.5 }}
              >
                {recordingShortcut
                  ? 'Press shortcut keys… (Esc to cancel)'
                  : liveHotkeyStatus.accelerator}
              </button>
              <span
                style={{
                  fontSize: 12,
                  color: liveHotkeyStatus.registered ? '#34d399' : '#f87171',
                  fontWeight: 600,
                }}
              >
                {liveHotkeyStatus.registered ? 'Active' : 'Conflict detected'}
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
                      onClick={() => void window.summon.registerHotkey(alt).then(setLiveHotkeyStatus)}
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
            <h2 style={{ margin: 0, fontSize: 16 }}>General &amp; Windows Direct Integration</h2>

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

            <div style={{ borderTop: '1px solid var(--border)', paddingTop: 14, display: 'flex', flexDirection: 'column', gap: 12 }}>
              <h3 style={{ margin: 0, fontSize: 14.5 }}>Terminal Defaults (This PC)</h3>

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
          </div>
        )}

        {tab === 'storage' && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
            <h2 style={{ margin: 0, fontSize: 16 }}>Local-First Storage &amp; Cross-OS Transfer</h2>
            <p style={{ margin: 0, fontSize: 12.5, color: 'var(--text-secondary)' }}>
              All profiles, cards, themes, and label images live locally on your PC with zero telemetry or background
              network calls. Machine-local settings stay in <code>local.json</code> separate from portable{' '}
              <code>store.json</code>.
            </p>

            <div
              style={{
                padding: 12,
                borderRadius: 10,
                background: 'var(--bg-subtle)',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'space-between',
                gap: 10,
              }}
            >
              <div style={{ minWidth: 0 }}>
                <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>Data Folder</div>
                <div style={{ fontFamily: 'monospace', fontSize: 12, overflow: 'hidden', textOverflow: 'ellipsis' }}>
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

            <div style={{ borderTop: '1px solid var(--border)', paddingTop: 14 }}>
              <h3 style={{ margin: '0 0 6px', fontSize: 14 }}>Embedded Browser Data</h3>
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
                      await window.summon.browserClearData();
                      setConfirmClearBrowser(false);
                      setStatusMessage('Browser cookies and cache cleared.');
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

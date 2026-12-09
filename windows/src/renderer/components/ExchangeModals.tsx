// Shared `.summon.json` Export Sheet and 3-Mode Import Preview Modal used by both Overlay and Settings.

import React, { useEffect, useState } from 'react';
import {
  CARD_TYPE_META,
  CardType,
  ExportOptions,
  ExportScope,
  ImportCommitResult,
  ImportMode,
  ImportOptions,
  ValidatedImportPayload,
} from '../../shared/types';
import { IconGlyph } from './IconGlyph';

export interface ExportModalProps {
  scope: ExportScope;
  profileName?: string;
  onClose: () => void;
  onExported?: (filePath: string) => void;
}

export const ExportModal: React.FC<ExportModalProps> = ({
  scope,
  profileName,
  onClose,
  onExported,
}) => {
  const [sanitizeForSharing, setSanitizeForSharing] = useState(false);
  const [clearTerminalCommands, setClearTerminalCommands] = useState(false);
  const [clearPrivateBrowserURLs, setClearPrivateBrowserURLs] = useState(true);
  const [omitImages, setOmitImages] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        if (!busy) onClose();
      }
    };
    window.addEventListener('keydown', onKeyDown, true);
    return () => window.removeEventListener('keydown', onKeyDown, true);
  }, [busy, onClose]);

  const handleExport = async () => {
    setBusy(true);
    setError(null);
    try {
      const options: ExportOptions = {
        sanitizeForSharing,
        clearTerminalCommands: sanitizeForSharing && clearTerminalCommands,
        clearPrivateBrowserURLs: sanitizeForSharing && clearPrivateBrowserURLs,
        omitImages,
      };
      const res = await window.summon.exportWorkspace(scope, options);
      if (res.cancelled) return;
      if (!res.ok) {
        setError(res.error ?? 'Export failed.');
        return;
      }
      if (res.filePath) onExported?.(res.filePath);
      onClose();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Export failed.');
    } finally {
      setBusy(false);
    }
  };

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 950,
        background: 'rgba(0,0,0,0.45)',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: 20,
      }}
      onMouseDown={(e) => {
        if (!busy && e.target === e.currentTarget) onClose();
      }}
    >
      <div
        className="summon-panel"
        style={{ width: 440, maxWidth: '100%', padding: 18, display: 'flex', flexDirection: 'column', gap: 14 }}
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <div>
            <div style={{ fontWeight: 700, fontSize: 15, fontFamily: 'var(--font-title)' }}>
              {scope.kind === 'workspace' ? 'Export Full Workspace' : `Export Profile “${profileName ?? ''}”`}
            </div>
            <div style={{ fontSize: 12, color: 'var(--text-secondary)', marginTop: 2 }}>
              Creates a single cross-OS <code>.summon.json</code> file compatible with macOS &amp; Windows.
            </div>
          </div>
          <button type="button" className="summon-icon-btn" onClick={() => !busy && onClose()} disabled={busy} aria-label="Close">
            <IconGlyph lucideName="X" size={16} />
          </button>
        </div>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
          <label style={{ display: 'flex', gap: 8, alignItems: 'flex-start', cursor: 'pointer' }}>
            <input
              type="checkbox"
              checked={sanitizeForSharing}
              onChange={(e) => setSanitizeForSharing(e.target.checked)}
              style={{ marginTop: 3 }}
            />
            <div>
              <div style={{ fontWeight: 600, fontSize: 13 }}>Sanitize for Sharing</div>
              <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                Strips local Terminal working directories so personal folder paths are not shared.
              </div>
            </div>
          </label>

          {sanitizeForSharing && (
            <div style={{ paddingLeft: 22, display: 'flex', flexDirection: 'column', gap: 8 }}>
              <label style={{ display: 'flex', gap: 8, alignItems: 'center', fontSize: 12.5, cursor: 'pointer' }}>
                <input
                  type="checkbox"
                  checked={clearTerminalCommands}
                  onChange={(e) => setClearTerminalCommands(e.target.checked)}
                />
                Clear Terminal commands as well
              </label>
              <label style={{ display: 'flex', gap: 8, alignItems: 'center', fontSize: 12.5, cursor: 'pointer' }}>
                <input
                  type="checkbox"
                  checked={clearPrivateBrowserURLs}
                  onChange={(e) => setClearPrivateBrowserURLs(e.target.checked)}
                />
                Strip localhost &amp; private-network Browser URLs
              </label>
            </div>
          )}

          <label style={{ display: 'flex', gap: 8, alignItems: 'flex-start', cursor: 'pointer' }}>
            <input
              type="checkbox"
              checked={omitImages}
              onChange={(e) => setOmitImages(e.target.checked)}
              style={{ marginTop: 3 }}
            />
            <div>
              <div style={{ fontWeight: 600, fontSize: 13 }}>Omit Embedded Label Images &amp; Vault Files</div>
              <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                Produces a smaller text-only file without Base64-encoded card PNGs or File Board vault attachments.
              </div>
            </div>
          </label>
        </div>

        {error && (
          <div style={{ fontSize: 12, color: '#f87171', padding: '8px 10px', borderRadius: 8, background: 'rgba(239,68,68,0.12)' }}>
            {error}
          </div>
        )}

        <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 8, marginTop: 4 }}>
          <button type="button" className="summon-btn" onClick={onClose} disabled={busy}>
            Cancel
          </button>
          <button type="button" className="summon-btn primary" onClick={handleExport} disabled={busy}>
            {busy ? 'Exporting…' : 'Save .summon.json…'}
          </button>
        </div>
      </div>
    </div>
  );
};

export interface ImportPreviewModalProps {
  payload: ValidatedImportPayload;
  currentProfileCount: number;
  currentCardCount: number;
  activeProfileName: string;
  onClose: () => void;
  onCommitted?: (result: ImportCommitResult) => void;
}

export const ImportPreviewModal: React.FC<ImportPreviewModalProps> = ({
  payload,
  currentProfileCount,
  currentCardCount,
  activeProfileName,
  onClose,
  onCommitted,
}) => {
  const { summary, advisories } = payload;
  const hasProfileThemes = payload.envelope.profiles.some((p) => Boolean(p.themeSettings));
  const [mode, setMode] = useState<ImportMode>('importAsNewProfiles');
  const [importCustomThemes, setImportCustomThemes] = useState(summary.customThemeCount > 0);
  const [applyImportedActiveTheme, setApplyImportedActiveTheme] = useState(
    !summary.isWorkspaceScope && (hasProfileThemes || Boolean(payload.envelope.appearance))
  );
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    const nextHasProfileThemes = payload.envelope.profiles.some((p) => Boolean(p.themeSettings));
    setMode('importAsNewProfiles');
    setImportCustomThemes(payload.summary.customThemeCount > 0);
    setApplyImportedActiveTheme(
      !payload.summary.isWorkspaceScope && (nextHasProfileThemes || Boolean(payload.envelope.appearance))
    );
    setError(null);
  }, [payload]);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        if (!busy) onClose();
      }
    };
    window.addEventListener('keydown', onKeyDown, true);
    return () => window.removeEventListener('keydown', onKeyDown, true);
  }, [busy, onClose]);

  const handleModeChange = (nextMode: ImportMode) => {
    setMode(nextMode);
    if (nextMode === 'replaceWorkspace') {
      setApplyImportedActiveTheme(true);
    } else if (nextMode === 'importAsNewProfiles') {
      setApplyImportedActiveTheme(!summary.isWorkspaceScope && (hasProfileThemes || Boolean(payload.envelope.appearance)));
    } else {
      setApplyImportedActiveTheme(false);
    }
  };

  const handleCommit = async () => {
    setBusy(true);
    setError(null);
    try {
      const options: ImportOptions = {
        mode,
        importCustomThemes,
        applyImportedActiveTheme,
      };
      const res = await window.summon.commitImport(payload, options);
      if (!res.ok) {
        setError(res.error ?? 'Import failed.');
        return;
      }
      if (res.result) onCommitted?.(res.result);
      onClose();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Import failed.');
    } finally {
      setBusy(false);
    }
  };

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 960,
        background: 'rgba(0,0,0,0.48)',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: 20,
      }}
      onMouseDown={(e) => {
        if (!busy && e.target === e.currentTarget) onClose();
      }}
    >
      <div
        className="summon-panel"
        style={{
          width: 520,
          maxWidth: '100%',
          maxHeight: '88vh',
          padding: 18,
          display: 'flex',
          flexDirection: 'column',
          gap: 12,
        }}
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <div>
            <div style={{ fontWeight: 700, fontSize: 15, fontFamily: 'var(--font-title)' }}>
              Import Preview
            </div>
            <div style={{ fontSize: 12, color: 'var(--text-secondary)', marginTop: 2 }}>
              {summary.isWorkspaceScope
                ? 'Full Workspace'
                : `Single Profile: “${summary.singleProfileName ?? 'Profile'}”`}{' '}
              · Source: {summary.sourcePlatform} · {new Date(summary.exportedAt).toLocaleString()}
            </div>
          </div>
          <button type="button" className="summon-icon-btn" onClick={() => !busy && onClose()} disabled={busy} aria-label="Close">
            <IconGlyph lucideName="X" size={16} />
          </button>
        </div>

        <div style={{ overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: 12, paddingRight: 2 }}>
          <div
            style={{
              display: 'grid',
              gridTemplateColumns: 'repeat(3, 1fr)',
              gap: 8,
              padding: 10,
              borderRadius: 10,
              background: 'var(--bg-subtle)',
              fontSize: 12,
            }}
          >
            <div><strong>{summary.profileCount}</strong> {summary.profileCount === 1 ? 'Profile' : 'Profiles'}</div>
            <div><strong>{summary.totalCardCount}</strong> {summary.totalCardCount === 1 ? 'Card' : 'Cards'}</div>
            <div><strong>{summary.zoneCount ?? 0}</strong> {(summary.zoneCount ?? 0) === 1 ? 'Zone' : 'Zones'}</div>
            {(Object.entries(summary.cardCountsByType ?? {}) as Array<[CardType, number]>)
              .filter(([, count]) => count > 0)
              .map(([cardType, count]) => (
                <div key={cardType}>
                  <strong>{count}</strong> {CARD_TYPE_META[cardType]?.displayName ?? cardType}
                </div>
              ))}
            {(!summary.cardCountsByType || Object.keys(summary.cardCountsByType).length === 0) && (
              <>
                <div><strong>{summary.snippetCount}</strong> Snippets</div>
                <div><strong>{summary.terminalCount}</strong> Terminals</div>
                <div><strong>{summary.browserCount}</strong> Browsers</div>
              </>
            )}
            <div><strong>{summary.embeddedImageCount}</strong> Label Images</div>
            {(summary.embeddedVaultFileCount ?? 0) > 0 && (
              <div><strong>{summary.embeddedVaultFileCount}</strong> Vault Files</div>
            )}
            <div><strong>{summary.customThemeCount}</strong> Custom Themes</div>
          </div>

          {advisories.length > 0 && (
            <div
              style={{
                padding: 10,
                borderRadius: 10,
                border: '1px solid rgba(245, 158, 11, 0.45)',
                background: 'rgba(245, 158, 11, 0.1)',
                display: 'flex',
                flexDirection: 'column',
                gap: 5,
                fontSize: 12,
              }}
            >
              <div style={{ fontWeight: 600, color: '#f59e0b' }}>Cross-OS &amp; Integrity Notes</div>
              {advisories.map((adv, idx) => (
                <div key={idx} style={{ color: 'var(--text-primary)' }}>• {adv}</div>
              ))}
            </div>
          )}

          <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
            <div style={{ fontWeight: 600, fontSize: 12.5 }}>Import Mode</div>

            <label
              style={{
                display: 'flex',
                gap: 8,
                padding: 9,
                borderRadius: 9,
                border: mode === 'importAsNewProfiles' ? '1.5px solid var(--accent)' : '1px solid var(--border)',
                cursor: 'pointer',
              }}
            >
              <input
                type="radio"
                name="import-mode"
                checked={mode === 'importAsNewProfiles'}
                onChange={() => handleModeChange('importAsNewProfiles')}
                style={{ marginTop: 2 }}
              />
              <div>
                <div style={{ fontWeight: 600, fontSize: 13 }}>Import as New Profile(s) (Recommended)</div>
                <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                  Adds imported profiles alongside your existing boards without modifying current cards.
                </div>
              </div>
            </label>

            {summary.canAddIntoActiveProfile && (
              <label
                style={{
                  display: 'flex',
                  gap: 8,
                  padding: 9,
                  borderRadius: 9,
                  border: mode === 'addIntoActiveProfile' ? '1.5px solid var(--accent)' : '1px solid var(--border)',
                  cursor: 'pointer',
                }}
              >
                <input
                  type="radio"
                  name="import-mode"
                  checked={mode === 'addIntoActiveProfile'}
                  onChange={() => handleModeChange('addIntoActiveProfile')}
                  style={{ marginTop: 2 }}
                />
                <div>
                  <div style={{ fontWeight: 600, fontSize: 13 }}>
                    Add Cards Into Active Profile (“{activeProfileName}”)
                  </div>
                  <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                    Adds {summary.totalCardCount} cards with fresh IDs and preserved @ references.
                  </div>
                </div>
              </label>
            )}

            {summary.canReplaceWorkspace && (
              <label
                style={{
                  display: 'flex',
                  gap: 8,
                  padding: 9,
                  borderRadius: 9,
                  border: mode === 'replaceWorkspace' ? '1.5px solid #ef4444' : '1px solid var(--border)',
                  background: mode === 'replaceWorkspace' ? 'rgba(239,68,68,0.08)' : 'transparent',
                  cursor: 'pointer',
                }}
              >
                <input
                  type="radio"
                  name="import-mode"
                  checked={mode === 'replaceWorkspace'}
                  onChange={() => handleModeChange('replaceWorkspace')}
                  style={{ marginTop: 2 }}
                />
                <div>
                  <div style={{ fontWeight: 600, fontSize: 13, color: mode === 'replaceWorkspace' ? '#f87171' : 'inherit' }}>
                    Replace Entire Workspace
                  </div>
                  <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                    Replaces your current {currentProfileCount} {currentProfileCount === 1 ? 'profile' : 'profiles'} and{' '}
                    {currentCardCount} {currentCardCount === 1 ? 'card' : 'cards'} after saving a local{' '}
                    <code>summon.pre-import.sqlite</code> backup. Your Windows hotkey &amp; local settings are preserved.
                  </div>
                </div>
              </label>
            )}
          </div>

          <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
            {summary.customThemeCount > 0 && (
              <label style={{ display: 'flex', gap: 8, alignItems: 'center', fontSize: 12.5, cursor: 'pointer' }}>
                <input
                  type="checkbox"
                  checked={importCustomThemes}
                  onChange={(e) => setImportCustomThemes(e.target.checked)}
                />
                Import {summary.customThemeCount} Custom {summary.customThemeCount === 1 ? 'Theme' : 'Themes'} into My Themes
              </label>
            )}
            {(payload.envelope.appearance || hasProfileThemes || summary.customThemeCount > 0) && (
              <label style={{ display: 'flex', gap: 8, alignItems: 'center', fontSize: 12.5, cursor: 'pointer' }}>
                <input
                  type="checkbox"
                  checked={applyImportedActiveTheme}
                  onChange={(e) => setApplyImportedActiveTheme(e.target.checked)}
                />
                {mode === 'importAsNewProfiles'
                  ? 'Keep Imported Profile Theme(s)'
                  : 'Apply Imported Active Theme & Appearance'}
              </label>
            )}
          </div>

          {error && (
            <div style={{ fontSize: 12, color: '#f87171', padding: '8px 10px', borderRadius: 8, background: 'rgba(239,68,68,0.12)' }}>
              {error}
            </div>
          )}
        </div>

        <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 8, paddingTop: 4 }}>
          <button type="button" className="summon-btn" onClick={onClose} disabled={busy}>
            Cancel
          </button>
          <button
            type="button"
            className={`summon-btn ${mode === 'replaceWorkspace' ? 'danger' : 'primary'}`}
            onClick={handleCommit}
            disabled={busy}
          >
            {busy ? 'Importing…' : mode === 'replaceWorkspace' ? 'Replace Workspace' : 'Import Now'}
          </button>
        </div>
      </div>
    </div>
  );
};

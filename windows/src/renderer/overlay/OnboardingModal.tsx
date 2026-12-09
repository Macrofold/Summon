// First-Run Welcome & Curated Starter Board Gallery (`EXP10`, `OQ-FLOW-05`):
// Zero account wall — opens over the live floating canvas and installs any bundled `.summon.json`
// board in < 150 ms via Summon's safe `Import as New Profile` pipeline.

import React, { useState } from 'react';
import { hexToRgba } from '../../shared/colorPalette';
import { STARTER_BOARDS, StarterBoardDescriptor } from '../../shared/starterBoards';
import { defaultRunningGlowHexForTheme, getIconAccentHex, getThemeById } from '../../shared/themes';
import { IconGlyph } from '../components/IconGlyph';
import { SummonBrandLockup, SummonKeycap } from '../components/SummonBrandMark';
import { useCanvasStore } from '../store/useCanvasStore';
import { useResolvedTheme } from '../theme/ThemeProvider';

interface OnboardingModalProps {
  isFirstRun: boolean;
  onDismiss: () => void;
}

export const OnboardingModal: React.FC<OnboardingModalProps> = ({ isFirstRun, onDismiss }) => {
  const resolvedTheme = useResolvedTheme();
  const shortcutAccel = useCanvasStore((s) => s.hotkeyStatus.accelerator || 'Ctrl+Space');
  const syncStatus = useCanvasStore((s) => s.syncStatus);
  const mutate = useCanvasStore((s) => s.mutate);
  const showToast = useCanvasStore((s) => s.showToast);
  const dismissOnboarding = useCanvasStore((s) => s.dismissOnboarding);
  const setActivePlanLimitPrompt = useCanvasStore((s) => s.setActivePlanLimitPrompt);
  const [installingId, setInstallingId] = useState<string | null>(null);
  const [applyBoardTheme, setApplyBoardTheme] = useState<boolean>(true);

  const handleInstall = async (board: StarterBoardDescriptor) => {
    if (installingId) return;
    setInstallingId(board.id);
    try {
      const res = await window.summon.starterInstallBoard(board.filename);
      if (!res.ok) {
        if (res.planLimitViolation) {
          setActivePlanLimitPrompt(res.planLimitViolation);
        }
        showToast(res.error ?? `Could not install ${board.title}.`, 'error');
        return;
      }
      if (applyBoardTheme) {
        await mutate({
          type: 'updateProfileTheme',
          profileId: res.result?.firstImportedProfileId ?? undefined,
          patch: {
            themeId: board.themeId,
            surfaceEffect: 'themeDefault',
            runningGlowColorHex: defaultRunningGlowHexForTheme(board.themeId),
            themeOverrides: {},
            hasUnsavedThemeEdits: false,
          },
        });
      }
      dismissOnboarding();
      showToast(`Installed “${board.title}” (${res.result?.importedCardCount ?? 0} cards)`, 'info');
      onDismiss();
    } catch (err) {
      showToast(err instanceof Error ? err.message : `Could not install ${board.title}.`, 'error');
    } finally {
      setInstallingId(null);
    }
  };

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 860,
        background: 'rgba(14,15,18,0.44)',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: 20,
      }}
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) {
          dismissOnboarding();
          onDismiss();
        }
      }}
    >
      <div
        className="summon-panel"
        style={{
          width: 720,
          maxWidth: '94vw',
          maxHeight: '88vh',
          overflowY: 'auto',
          padding: 22,
          display: 'flex',
          flexDirection: 'column',
          gap: 14,
        }}
        onPointerDown={(e) => e.stopPropagation()}
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: 12 }}>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
            <SummonBrandLockup markSize={24} titleSize={16} badgeText={isFirstRun ? 'STARTER BOARDS' : 'GALLERY'} />
            <div style={{ fontSize: 18, fontWeight: 700, fontFamily: 'var(--font-title)', letterSpacing: '-0.02em' }}>
              {isFirstRun ? 'Start from a curated workspace' : 'Curated Starter Boards'}
            </div>
            <div style={{ fontSize: 12.5, color: 'var(--text-secondary)', display: 'flex', alignItems: 'center', gap: 6, flexWrap: 'wrap' }}>
              {isFirstRun ? (
                <>
                  <span>Press</span>
                  <SummonKeycap label={shortcutAccel} compact />
                  <span>anytime to summon or hide. Pick any of the 8 role boards or start blank.</span>
                </>
              ) : (
                <span>Install any starter template safely as a brand-new profile without modifying your existing boards.</span>
              )}
            </div>
          </div>
          <button
            type="button"
            className="summon-icon-btn"
            onClick={() => {
              dismissOnboarding();
              onDismiss();
            }}
          >
            <IconGlyph lucideName="X" size={16} />
          </button>
        </div>

        <label style={{ display: 'inline-flex', alignItems: 'center', gap: 8, fontSize: 12, color: 'var(--text-secondary)', cursor: 'pointer' }}>
          <input
            type="checkbox"
            checked={applyBoardTheme}
            onChange={(e) => setApplyBoardTheme(e.target.checked)}
          />
          <span>Apply board&apos;s paired theme to this profile</span>
        </label>

        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(2, minmax(0, 1fr))', gap: 10 }}>
          {STARTER_BOARDS.map((board) => {
            const busy = installingId === board.id;
            const pairedTheme = getThemeById(board.themeId);
            const tileAccent = getIconAccentHex(resolvedTheme.isDark ? pairedTheme.dark : pairedTheme.light);
            return (
              <button
                key={board.id}
                type="button"
                disabled={Boolean(installingId)}
                onClick={() => void handleInstall(board)}
                style={{
                  textAlign: 'left',
                  padding: 12,
                  borderRadius: 10,
                  border: '1px solid var(--border)',
                  background: 'var(--bg-subtle)',
                  color: 'var(--text-primary)',
                  display: 'flex',
                  flexDirection: 'column',
                  gap: 6,
                  cursor: installingId ? 'wait' : 'pointer',
                }}
              >
                <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                  <div
                    style={{
                      width: 28,
                      height: 28,
                      borderRadius: 7,
                      background: hexToRgba(tileAccent, resolvedTheme.isDark ? 0.18 : 0.12),
                      border: `1px solid ${hexToRgba(tileAccent, 0.32)}`,
                      color: tileAccent,
                      display: 'flex',
                      alignItems: 'center',
                      justifyContent: 'center',
                      flexShrink: 0,
                    }}
                  >
                    <IconGlyph lucideName={board.iconName} size={14} />
                  </div>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontSize: 13, fontWeight: 650, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', fontFamily: 'var(--font-title)' }}>
                      {board.title}
                    </div>
                    <div style={{ fontSize: 10.5, color: 'var(--text-secondary)', display: 'flex', alignItems: 'center', gap: 6 }}>
                      <span>{board.audience}</span>
                      <span
                        className="summon-tag-pill"
                        style={{
                          padding: '0 5px',
                          fontSize: 9.5,
                          color: tileAccent,
                          borderColor: hexToRgba(tileAccent, 0.34),
                          background: hexToRgba(tileAccent, resolvedTheme.isDark ? 0.16 : 0.09),
                        }}
                      >
                        {pairedTheme.name}
                      </span>
                    </div>
                  </div>
                  <span style={{ fontSize: 11, fontWeight: 600, color: tileAccent, fontFamily: 'var(--font-mono)' }}>
                    {busy ? 'Installing…' : '+ Add'}
                  </span>
                </div>
                <div style={{ fontSize: 11.5, color: 'var(--text-secondary)', lineHeight: 1.38 }}>
                  {board.summary}
                </div>
              </button>
            );
          })}
        </div>

        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', paddingTop: 6, borderTop: '1px solid var(--border)' }}>
          {isFirstRun ? (
            <button
              type="button"
              className="summon-btn"
              onClick={() => {
                dismissOnboarding();
                onDismiss();
              }}
            >
              Start With Blank Canvas
            </button>
          ) : (
            <div />
          )}

          {isFirstRun && (!syncStatus || syncStatus.accountState === 'signedOut') ? (
            <button
              type="button"
              className="summon-btn"
              style={{ fontSize: 11.5 }}
              onClick={() => {
                dismissOnboarding();
                onDismiss();
                void window.summon.openSettings('account');
              }}
            >
              Already have a Summon account? Sign in
            </button>
          ) : (
            <button
              type="button"
              className="summon-btn primary"
              onClick={() => {
                dismissOnboarding();
                onDismiss();
              }}
            >
              Done
            </button>
          )}
        </div>
      </div>
    </div>
  );
};

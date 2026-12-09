// Shared movable & 8-edge-resizable Card Editor built on the unified `InspectorShell`,
// `ElementIdentitySection`, `CollapsibleSection`, and `ElementColorAppearanceSection` hierarchy.

import React, { useEffect, useMemo, useRef, useState } from 'react';
import { PRESET_THEME_DEFAULT } from '../../shared/colorPalette';
import {
  buildElementSurfaceCss,
  getEffectiveCardBinding,
  resolveCardAppearance,
} from '../../shared/elementAppearance';
import { ResolvedTerminalConfigResponse } from '../../shared/ipcContract';
import { AvailableShellInfo, normalizeForStorage } from '../../shared/terminalPathNormalizer';
import {
  CARD_TYPE_META,
  LabelMode,
  cardDisplayTitle,
  resolveProfileThemeSettings,
} from '../../shared/types';
import { IconGlyph, SymbolPicker } from '../components/IconGlyph';
import { CardVersionHistoryList } from '../components/SyncAndHistoryViews';
import { getSortedBacklinksForCard, useCanvasStore } from '../store/useCanvasStore';
import { useResolvedTheme } from '../theme/ThemeProvider';
import { SnippetEditor } from './SnippetEditor';
import { WorkbenchCardEditorPanel } from './cards/WorkbenchCardEditorPanel';
import { AICardEditorPanel, TokenMetricsFooter } from './ai/AICardEditorPanel';
import {
  AppearanceKnobsEditor,
  ElementAppearanceSourceBar,
  buildMutatedCustomAppearance,
} from './inspector/ElementAppearanceEditorSection';
import { InspectorShell } from './inspector/InspectorShell';
import {
  CollapsibleSection,
  ElementIdentitySection,
} from './inspector/InspectorSections';

export const CardEditorModal: React.FC = () => {
  const editingCardId = useCanvasStore((s) => s.editingCardId);
  const card = useCanvasStore((s) => (s.editingCardId ? s.cardsById[s.editingCardId] : undefined));
  const cardsById = useCanvasStore((s) => s.cardsById);
  const backlinksByTarget = useCanvasStore((s) => s.backlinksByTarget);
  const drafts = useCanvasStore((s) => s.local.drafts);
  const localOverride = useCanvasStore((s) =>
    s.editingCardId ? s.local.cardLocalOverrides[s.editingCardId] : undefined
  );
  const editorBackStack = useCanvasStore((s) => s.editorBackStack);
  const restoreCaretPos = useCanvasStore((s) => s.editorRestoreCaretPos);
  const settings = useCanvasStore((s) => s.settings);
  const profiles = useCanvasStore((s) => s.profiles);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const reduceTransparency = useCanvasStore((s) => s.reduceTransparency);

  const mutate = useCanvasStore((s) => s.mutate);
  const closeInspector = useCanvasStore((s) => s.closeInspector);
  const navigateEditorBack = useCanvasStore((s) => s.navigateEditorBack);
  const openCardEditor = useCanvasStore((s) => s.openCardEditor);
  const expandBrowserCard = useCanvasStore((s) => s.expandBrowserCard);
  const setHighlightedCardId = useCanvasStore((s) => s.setHighlightedCardId);
  const setDeleteConfirmCardId = useCanvasStore((s) => s.setDeleteConfirmCardId);
  const showToast = useCanvasStore((s) => s.showToast);
  const resolvedTheme = useResolvedTheme();

  const snippetInsertTextRef = useRef<((text: string) => void) | null>(null);
  const [titleInput, setTitleInput] = useState('');
  const titleFocusedRef = useRef(false);
  const [symbolPickerOpen, setSymbolPickerOpen] = useState(false);
  const [appearanceExpanded, setAppearanceExpanded] = useState(false);
  const [historyOpen, setHistoryOpen] = useState(false);
  const [availableShells, setAvailableShells] = useState<AvailableShellInfo[]>([]);
  const [termResolution, setTermResolution] = useState<ResolvedTerminalConfigResponse | null>(null);
  const lastResolvedCardIdRef = useRef<string | null>(null);

  useEffect(() => {
    if (!card) return;
    const draft = drafts.find((d) => d.cardId === card.id);
    setTitleInput(draft?.unfinishedTitle ?? card.title);
    setSymbolPickerOpen(false);
    setAppearanceExpanded(false);
    setHistoryOpen(false);
  }, [card?.id]);

  // Keep title input aligned when card title changes externally (cloud sync pull or Version History restore)
  // without clobbering fast local keystrokes while the Title field has focus.
  useEffect(() => {
    if (!card || titleFocusedRef.current) return;
    const hasDraft = drafts.some((d) => d.cardId === card.id);
    if (!hasDraft) {
      setTitleInput((prev) => (prev === card.title ? prev : card.title));
    }
  }, [card?.id, card?.title, drafts]);

  // Fetch installed shells once per opened Terminal card (cached 30 s & async in Main)
  useEffect(() => {
    if (card?.cardType !== 'terminal') {
      setTermResolution(null);
      lastResolvedCardIdRef.current = null;
      return;
    }
    let cancelled = false;
    void window.summon
      .termListShells()
      .then((shells) => {
        if (!cancelled) setAvailableShells(shells);
      })
      .catch(() => {
        if (!cancelled) setAvailableShells([]);
      });
    return () => {
      cancelled = true;
    };
  }, [card?.id, card?.cardType]);

  // Resolve effective directory/shell immediately on open, debounced 150 ms while typing paths
  useEffect(() => {
    if (!card || card.cardType !== 'terminal') return;
    let cancelled = false;
    const cardId = card.id;
    const isInitialOpen = lastResolvedCardIdRef.current !== cardId;
    lastResolvedCardIdRef.current = cardId;

    const run = () => {
      void window.summon.termResolveConfig(cardId).then((res) => {
        if (!cancelled) setTermResolution(res);
      });
    };

    if (isInitialOpen) {
      run();
      return () => {
        cancelled = true;
      };
    }

    const timer = setTimeout(run, 150);
    return () => {
      cancelled = true;
      clearTimeout(timer);
    };
  }, [
    card?.id,
    card?.cardType,
    card?.terminalDirectory,
    card?.terminalShell,
    localOverride?.terminalDirectoryOverride,
    localOverride?.terminalShellOverride,
  ]);

  const backlinks = useMemo(() => {
    if (!card) return [];
    return getSortedBacklinksForCard(card.id, backlinksByTarget, cardsById);
  }, [card, backlinksByTarget, cardsById]);

  if (!editingCardId || !card) return null;

  const ownerProfile =
    profiles.find((p) => p.id === card.profileId) ??
    profiles.find((p) => p.id === activeProfileId) ??
    profiles[0];
  const profileTheme = resolveProfileThemeSettings(ownerProfile, settings);
  const cardBinding = getEffectiveCardBinding(card);
  const resolvedCardAppearance = resolveCardAppearance(
    card,
    resolvedTheme.colorScheme,
    profileTheme,
    settings.customThemes,
    profileTheme.hasUnsavedThemeEdits ? profileTheme : null
  );
  const cardPreviewCss = buildElementSurfaceCss(resolvedCardAppearance, {
    reduceTransparency,
    includeShadow: true,
  });

  const handleTitleChange = (val: string) => {
    setTitleInput(val);
    void mutate({ type: 'updateCard', cardId: card.id, patch: { title: val } });
  };

  const handlePickImage = async () => {
    const res = await window.summon.pickAndImportImage();
    if (res.cancelled) return;
    if (!res.ok || !res.assetId) {
      showToast(res.error ?? 'Could not import image.', 'error');
      return;
    }
    await mutate({
      type: 'updateCard',
      cardId: card.id,
      patch: { labelMode: 'image', imageAssetId: res.assetId },
    });
  };

  const handlePickPortableDirectory = async () => {
    const picked = await window.summon.pickDirectory(termResolution?.effectiveDirectory);
    if (!picked) return;
    const home = termResolution?.homeDirectory ?? '';
    const normalized = home ? normalizeForStorage(picked, home) : picked;
    await mutate({
      type: 'updateCard',
      cardId: card.id,
      patch: { terminalDirectory: normalized },
    });
  };

  const handlePickLocalDirectoryOverride = async () => {
    const picked = await window.summon.pickDirectory(termResolution?.homeDirectory);
    if (!picked) return;
    await mutate({
      type: 'setCardLocalOverride',
      cardId: card.id,
      override: {
        ...(localOverride ?? {}),
        terminalDirectoryOverride: picked,
        terminalShellOverride: localOverride?.terminalShellOverride ?? null,
      },
    });
  };

  return (
    <InspectorShell
      surface={{ kind: 'cardEditor', cardId: card.id }}
      headerTitle="Edit Card"
      typeBadgeLabel={CARD_TYPE_META[card.cardType].displayName}
      headerIcon={
        <IconGlyph
          symbolName={CARD_TYPE_META[card.cardType].badgeIconName}
          fallbackCardType={card.cardType}
          size={15}
          style={{ color: 'var(--accent)' }}
        />
      }
      leadingHeader={
        editorBackStack.length > 0 ? (
          <button
            type="button"
            className="summon-btn"
            onClick={navigateEditorBack}
            style={{ padding: '3px 8px', fontSize: 12 }}
          >
            <IconGlyph lucideName="ChevronLeft" size={14} />
            Back
          </button>
        ) : undefined
      }
      deleteLabel="Delete Card"
      onDelete={() => setDeleteConfirmCardId(card.id)}
      footerCenter={<TokenMetricsFooter card={card} />}
      onClose={closeInspector}
    >
      {/* Shared Title & Description */}
      <ElementIdentitySection
        titleLabel="Title (optional)"
        titlePlaceholder={`Optional title (defaults to ${CARD_TYPE_META[card.cardType].displayName} in lists)…`}
        titleValue={titleInput}
        onTitleChange={handleTitleChange}
        onTitleFocus={() => {
          titleFocusedRef.current = true;
        }}
        onTitleBlur={() => {
          titleFocusedRef.current = false;
        }}
        descriptionLabel="Description (optional hover preview & search)"
        descriptionPlaceholder="Short explanation shown on hover and inside @ references…"
        descriptionValue={card.cardDescription}
        onDescriptionChange={(val) =>
          void mutate({
            type: 'updateCard',
            cardId: card.id,
            patch: { cardDescription: val },
          })
        }
      />

        {/* Type-Specific Content Section */}
        {card.cardType === 'snippet' && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            <div style={{ fontSize: 11.5, fontWeight: 600, color: 'var(--text-secondary)' }}>
              Snippet Body
            </div>
            <SnippetEditor
              cardId={card.id}
              profileId={card.profileId}
              cardTitle={card.title}
              segments={card.segments}
              restoreCaretPos={restoreCaretPos}
              insertTextRef={snippetInsertTextRef}
              onChangeSegments={(next) =>
                void mutate({ type: 'updateCard', cardId: card.id, patch: { segments: next } })
              }
            />

            {/* EXP01 Placeholder Quick-Insert & Options */}
            <div
              style={{
                display: 'flex',
                flexWrap: 'wrap',
                alignItems: 'center',
                gap: 6,
                padding: '6px 8px',
                borderRadius: 8,
                background: 'var(--bg-subtle)',
                fontSize: 11.5,
              }}
            >
              <span style={{ fontWeight: 600, color: 'var(--text-secondary)' }}>Insert:</span>
              {['{{Field}}', '{{multiline: Notes}}', '{{select: Tone | *Warm, Direct}}', '{{toggle+: Clause | Text}}', '{{clipboard}}', '{{date}}'].map(
                (tok) => (
                  <button
                    key={tok}
                    type="button"
                    className="summon-btn"
                    style={{ fontSize: 11, padding: '2px 6px' }}
                    onMouseDown={(e) => e.preventDefault()}
                    onClick={() => {
                      if (snippetInsertTextRef.current) {
                        snippetInsertTextRef.current(tok);
                      } else {
                        void mutate({
                          type: 'updateCard',
                          cardId: card.id,
                          patch: { segments: [...card.segments, { type: 'text', text: tok }] },
                        });
                      }
                    }}
                  >
                    {tok}
                  </button>
                )
              )}
            </div>

            {backlinks.length > 0 && (
              <div
                style={{
                  padding: 10,
                  borderRadius: 9,
                  background: 'var(--bg-subtle)',
                  display: 'flex',
                  flexDirection: 'column',
                  gap: 6,
                }}
              >
                <div style={{ fontSize: 11.5, fontWeight: 600, color: 'var(--text-secondary)' }}>
                  Used by ({backlinks.length})
                </div>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                  {backlinks.map((entry) => (
                    <button
                      key={entry.parentCard.id}
                      type="button"
                      className="summon-btn"
                      style={{ padding: '4px 8px', fontSize: 12 }}
                      onMouseEnter={() => setHighlightedCardId(entry.parentCard.id)}
                      onMouseLeave={() => setHighlightedCardId(null)}
                      onClick={() => openCardEditor(entry.parentCard.id, { caretPos: 1 })}
                    >
                      {cardDisplayTitle(entry.parentCard)}
                      {entry.occurrenceCount > 1 ? ` ×${entry.occurrenceCount}` : ''}
                    </button>
                  ))}
                </div>
              </div>
            )}
          </div>
        )}

        {card.cardType === 'terminal' && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
              <span style={{ fontSize: 11.5, fontWeight: 600, color: 'var(--text-secondary)' }}>
                Working Directory (stored portably as ~/… when inside Home)
              </span>
              <div style={{ display: 'flex', gap: 6 }}>
                <input
                  className="summon-input"
                  value={card.terminalDirectory}
                  onChange={(e) =>
                    void mutate({
                      type: 'updateCard',
                      cardId: card.id,
                      patch: { terminalDirectory: e.target.value },
                    })
                  }
                  placeholder="~/Projects/my-app"
                />
                <button type="button" className="summon-btn" onClick={() => void handlePickPortableDirectory()}>
                  Browse…
                </button>
              </div>
            </div>

            {termResolution?.isFallbackToHome && (
              <div
                style={{
                  padding: '8px 10px',
                  borderRadius: 8,
                  border: '1px solid rgba(245, 158, 11, 0.5)',
                  background: 'rgba(245, 158, 11, 0.12)',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'space-between',
                  gap: 8,
                  fontSize: 12,
                }}
              >
                <span style={{ color: '#fbbf24' }}>
                  Path not found on this PC ({termResolution.missingConfiguredPath}) — using Home folder.
                </span>
                <button
                  type="button"
                  className="summon-btn"
                  onClick={() => void handlePickLocalDirectoryOverride()}
                  style={{ flexShrink: 0 }}
                >
                  Choose local folder…
                </button>
              </div>
            )}

            {termResolution?.hasLocalDirectoryOverride && (
              <div
                style={{
                  padding: '6px 10px',
                  borderRadius: 8,
                  background: 'var(--bg-subtle)',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'space-between',
                  fontSize: 11.5,
                }}
              >
                <span>
                  This PC override: <code>{localOverride?.terminalDirectoryOverride}</code>
                </span>
                <button
                  type="button"
                  className="summon-btn"
                  style={{ padding: '2px 7px', fontSize: 11 }}
                  onClick={() =>
                    void mutate({
                      type: 'setCardLocalOverride',
                      cardId: card.id,
                      override: localOverride
                        ? { ...localOverride, terminalDirectoryOverride: null }
                        : null,
                    })
                  }
                >
                  Clear override
                </button>
              </div>
            )}

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8 }}>
              <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
                <span style={{ fontSize: 11.5, fontWeight: 600, color: 'var(--text-secondary)' }}>
                  Shell
                </span>
                <select
                  className="summon-input"
                  value={card.terminalShell ?? ''}
                  onChange={(e) =>
                    void mutate({
                      type: 'updateCard',
                      cardId: card.id,
                      patch: { terminalShell: e.target.value || null },
                    })
                  }
                >
                  <option value="">Default (Settings / PowerShell)</option>
                  {availableShells.map((sh) => (
                    <option key={sh.id} value={sh.id}>
                      {sh.label}
                    </option>
                  ))}
                  {card.terminalShell && !availableShells.some((s) => s.id === card.terminalShell) && (
                    <option value={card.terminalShell}>{card.terminalShell} (Not installed on this PC)</option>
                  )}
                </select>
              </label>

              <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
                <span style={{ fontSize: 11.5, fontWeight: 600, color: 'var(--text-secondary)' }}>
                  1-Click Command
                </span>
                <input
                  className="summon-input"
                  value={card.terminalCommand}
                  onChange={(e) =>
                    void mutate({
                      type: 'updateCard',
                      cardId: card.id,
                      patch: { terminalCommand: e.target.value },
                    })
                  }
                  placeholder="npm run dev"
                />
              </label>
            </div>

            {termResolution?.shellFallbackNotice && (
              <div style={{ fontSize: 11.5, color: '#fbbf24' }}>{termResolution.shellFallbackNotice}</div>
            )}

            <label style={{ display: 'flex', gap: 8, alignItems: 'center', fontSize: 12.5, cursor: 'pointer' }}>
              <input
                type="checkbox"
                checked={card.showMiniTerminalOnCard}
                onChange={(e) =>
                  void mutate({
                    type: 'updateCard',
                    cardId: card.id,
                    patch: { showMiniTerminalOnCard: e.target.checked },
                  })
                }
              />
              Show interactive mini-terminal directly on canvas card
            </label>
          </div>
        )}

        {card.cardType === 'browser' && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
            <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
              <span style={{ fontSize: 11.5, fontWeight: 600, color: 'var(--text-secondary)' }}>
                Home URL
              </span>
              <input
                className="summon-input"
                value={card.browserURL}
                onChange={(e) =>
                  void mutate({
                    type: 'updateCard',
                    cardId: card.id,
                    patch: { browserURL: e.target.value },
                  })
                }
                placeholder="https://example.com or localhost:3000"
              />
            </label>
            <div style={{ display: 'flex', gap: 8 }}>
              <button
                type="button"
                className="summon-btn primary"
                onClick={async () => {
                  closeInspector();
                  await expandBrowserCard(card.id);
                }}
              >
                Open Expanded Browser
              </button>
              <button
                type="button"
                className="summon-btn"
                onClick={() => void window.summon.browserOpenExternal(card.browserURL)}
              >
                Open in System Browser ↗
              </button>
            </div>
          </div>
        )}

        {(card.cardType === 'scratchpad' ||
          card.cardType === 'checklist' ||
          card.cardType === 'file_board' ||
          card.cardType === 'launcher' ||
          card.cardType === 'macro') && <WorkbenchCardEditorPanel card={card} />}

        {(card.cardType === 'ai_task' || card.cardType === 'ai_chat') && <AICardEditorPanel card={card} />}

        {/* Shared Dynamic Placeholder Behavior Options (Snippet, Terminal, Browser, Launcher, AI Task, AI Chat, Macro) */}
        {(card.cardType === 'snippet' ||
          card.cardType === 'terminal' ||
          card.cardType === 'browser' ||
          card.cardType === 'launcher' ||
          card.cardType === 'ai_task' ||
          card.cardType === 'ai_chat' ||
          card.cardType === 'macro') && (
          <div
            style={{
              display: 'flex',
              flexWrap: 'wrap',
              gap: 12,
              padding: '7px 10px',
              borderRadius: 8,
              background: 'var(--bg-subtle)',
              fontSize: 11.5,
            }}
          >
            <label style={{ display: 'inline-flex', alignItems: 'center', gap: 5, cursor: 'pointer' }}>
              <input
                type="checkbox"
                checked={Boolean((card.typePayload as { disablePlaceholders?: boolean } | null)?.disablePlaceholders)}
                onChange={(e) => {
                  const prev = (card.typePayload ?? {}) as Record<string, unknown>;
                  void mutate({
                    type: 'updateCard',
                    cardId: card.id,
                    patch: { typePayload: { ...prev, disablePlaceholders: e.target.checked } as typeof card.typePayload },
                  });
                }}
              />
              Disable {'{{…}}'} placeholders
            </label>
            <label style={{ display: 'inline-flex', alignItems: 'center', gap: 5, cursor: 'pointer' }}>
              <input
                type="checkbox"
                checked={(card.typePayload as { rememberLastUsedInputs?: boolean } | null)?.rememberLastUsedInputs !== false}
                onChange={(e) => {
                  const prev = (card.typePayload ?? {}) as Record<string, unknown>;
                  void mutate({
                    type: 'updateCard',
                    cardId: card.id,
                    patch: { typePayload: { ...prev, rememberLastUsedInputs: e.target.checked } as typeof card.typePayload },
                  });
                }}
              />
              Remember last-used placeholder inputs
            </label>
          </div>
        )}

      {/* Visual Appearance, Theme Binding, Label & Full Light/Dark Knobs */}
      <CollapsibleSection
        title="Appearance"
        iconName="Palette"
        expanded={appearanceExpanded}
        onToggle={() => setAppearanceExpanded((o) => !o)}
      >
        {/* Live Card Surface Preview */}
        <div
          style={{
            borderRadius: 10,
            padding: 8,
            background: resolvedTheme.isDark
              ? 'linear-gradient(135deg, #1E293B, #312E81)'
              : 'linear-gradient(135deg, #DBEAFE, #E0E7FF)',
            display: 'flex',
            justifyContent: 'center',
          }}
        >
          <div
            style={{
              ...cardPreviewCss,
              width: '100%',
              maxWidth: 240,
              padding: '8px 10px',
              display: 'flex',
              flexDirection: 'column',
              gap: 3,
            }}
          >
            <div style={{ display: 'flex', alignItems: 'center', gap: 5, fontSize: 10, opacity: 0.8 }}>
              <IconGlyph
                symbolName={CARD_TYPE_META[card.cardType].badgeIconName}
                fallbackCardType={card.cardType}
                size={11}
                style={{ color: resolvedCardAppearance.accentColorHex }}
              />
              <span style={{ fontWeight: 700, letterSpacing: '0.05em', textTransform: 'uppercase' }}>
                {CARD_TYPE_META[card.cardType].displayName}
              </span>
            </div>
            <div
              style={{
                fontFamily: resolvedCardAppearance.titleFontCss,
                fontWeight: 600,
                fontSize: 13,
                whiteSpace: 'nowrap',
                overflow: 'hidden',
                textOverflow: 'ellipsis',
              }}
            >
              {cardDisplayTitle(card)}
            </div>
            <div style={{ fontFamily: resolvedCardAppearance.bodyFontCss, fontSize: 10.5, opacity: 0.72 }}>
              {resolvedCardAppearance.effectiveThemeName}
              {resolvedCardAppearance.hasLiveBlur
                ? ` · Blur ${Math.round(resolvedCardAppearance.blurIntensity * 100)}%`
                : ''}
            </div>
          </div>
        </div>

        {/* 3-State Binding Source Bar (Workspace Theme / Theme / Custom + Save as Theme) */}
        <ElementAppearanceSourceBar
          binding={cardBinding}
          resolved={resolvedCardAppearance}
          profileTheme={profileTheme}
          customThemes={settings.customThemes}
          isZone={false}
          onSelectWorkspaceTheme={() =>
            void mutate({
              type: 'updateCard',
              cardId: card.id,
              patch: {
                appearance: { source: 'workspace' },
                backgroundColorHex: PRESET_THEME_DEFAULT.backgroundHex,
                foregroundColorHex: PRESET_THEME_DEFAULT.foregroundHex,
                darkBackgroundColorHex: null,
                darkForegroundColorHex: null,
                colorPresetId: PRESET_THEME_DEFAULT.id,
              },
            })
          }
          onSelectThemeId={(themeId) =>
            void mutate({
              type: 'updateCard',
              cardId: card.id,
              patch: {
                appearance: { source: 'theme', themeId },
                backgroundColorHex: PRESET_THEME_DEFAULT.backgroundHex,
                foregroundColorHex: PRESET_THEME_DEFAULT.foregroundHex,
                darkBackgroundColorHex: null,
                darkForegroundColorHex: null,
                colorPresetId: PRESET_THEME_DEFAULT.id,
              },
            })
          }
          onSaveAsCustomTheme={(customTheme) => {
            void mutate({ type: 'saveCustomTheme', theme: customTheme, applyToActiveProfile: false });
            void mutate({
              type: 'updateCard',
              cardId: card.id,
              patch: {
                appearance: { source: 'theme', themeId: customTheme.id },
                backgroundColorHex: PRESET_THEME_DEFAULT.backgroundHex,
                foregroundColorHex: PRESET_THEME_DEFAULT.foregroundHex,
                darkBackgroundColorHex: null,
                darkForegroundColorHex: null,
                colorPresetId: PRESET_THEME_DEFAULT.id,
              },
            });
            showToast(`Saved “${customTheme.name}” to My Themes.`, 'info');
          }}
        />

        {/* Label Mode (Text / Icon / Image) */}
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
          <div style={{ display: 'flex', gap: 5 }}>
            {(['text', 'icon', 'image'] as LabelMode[]).map((mode) => (
              <button
                key={mode}
                type="button"
                className={`summon-btn${card.labelMode === mode ? ' primary' : ''}`}
                style={{ padding: '4px 9px', fontSize: 12, textTransform: 'capitalize' }}
                onClick={() => {
                  if (mode === 'image' && !card.imageAssetId) {
                    void handlePickImage();
                  } else {
                    void mutate({ type: 'updateCard', cardId: card.id, patch: { labelMode: mode } });
                  }
                }}
              >
                {mode}
              </button>
            ))}
          </div>

          {card.labelMode !== 'text' && (
            <label style={{ display: 'flex', gap: 6, alignItems: 'center', fontSize: 12, cursor: 'pointer' }}>
              <input
                type="checkbox"
                checked={card.showTitleOnCard}
                onChange={(e) =>
                  void mutate({
                    type: 'updateCard',
                    cardId: card.id,
                    patch: { showTitleOnCard: e.target.checked },
                  })
                }
              />
              Show title
            </label>
          )}
        </div>

        {card.labelMode === 'icon' && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
            <button
              type="button"
              className="summon-btn"
              onClick={() => setSymbolPickerOpen((o) => !o)}
              style={{ alignSelf: 'flex-start' }}
            >
              <IconGlyph symbolName={card.symbolName} fallbackCardType={card.cardType} size={15} />
              {symbolPickerOpen ? 'Hide Icon Picker' : 'Choose Icon (142 curated)…'}
            </button>
            {symbolPickerOpen && (
              <SymbolPicker
                selectedSymbol={card.symbolName}
                onSelect={(symbolName) => {
                  void mutate({ type: 'updateCard', cardId: card.id, patch: { symbolName } });
                  setSymbolPickerOpen(false);
                }}
                onClose={() => setSymbolPickerOpen(false)}
              />
            )}
          </div>
        )}

        {card.labelMode === 'image' && (
          <div style={{ display: 'flex', gap: 8 }}>
            <button type="button" className="summon-btn" onClick={() => void handlePickImage()}>
              Choose Label Image…
            </button>
            {card.imageAssetId && (
              <button
                type="button"
                className="summon-btn"
                onClick={() =>
                  void mutate({
                    type: 'updateCard',
                    cardId: card.id,
                    patch: { labelMode: 'text', imageAssetId: null },
                  })
                }
              >
                Remove Image
              </button>
            )}
          </div>
        )}

        {/* Full Light & Dark Independent Appearance Knobs */}
        <AppearanceKnobsEditor
          spec={resolvedCardAppearance.fullSpec}
          defaultScheme={resolvedTheme.colorScheme}
          isZone={false}
          onMutateSpec={(mutator) => {
            const next = buildMutatedCustomAppearance(resolvedCardAppearance, mutator);
            void mutate({
              type: 'updateCard',
              cardId: card.id,
              patch: {
                appearance: next.appearance,
                ...next.legacyColors,
              },
            });
          }}
        />
      </CollapsibleSection>

      {/* Version History (Collapsible) */}
      <CollapsibleSection
        title="Version History"
        iconName="Clock"
        expanded={historyOpen}
        onToggle={() => setHistoryOpen((o) => !o)}
      >
        <CardVersionHistoryList
          cardId={card.id}
          currentCard={card}
          cardsById={cardsById}
          onRestored={() => {
            const refreshed = useCanvasStore.getState().cardsById[card.id];
            if (refreshed) setTitleInput(refreshed.title);
            showToast(`Restored previous version of “${cardDisplayTitle(refreshed ?? card)}”.`, 'info');
          }}
        />
      </CollapsibleSection>
    </InspectorShell>
  );
};

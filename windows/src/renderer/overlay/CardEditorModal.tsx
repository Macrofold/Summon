// Shared movable & 8-edge-resizable Card Editor Modal supporting Snippet (TipTap @ pills + backlinks),
// Terminal (dynamic shell selector, missing-path amber local override, live ConPTY embed), and Browser cards.

import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  ALL_CARD_COLOR_PRESETS_WITH_DEFAULT,
  PRESET_THEME_DEFAULT,
  isLowContrast,
} from '../../shared/colorPalette';
import { adaptedEditorFrame, clampedSnappedOrigin } from '../../shared/geometryAdapter';
import { resolveCardColorsForTheme } from '../../shared/themes';
import { ResolvedTerminalConfigResponse } from '../../shared/ipcContract';
import { AvailableShellInfo, normalizeForStorage } from '../../shared/terminalPathNormalizer';
import { CARD_TYPE_META, LabelMode, StoredRect, cardDisplayTitle } from '../../shared/types';
import { IconGlyph, SymbolPicker } from '../components/IconGlyph';
import { CardVersionHistoryList } from '../components/SyncAndHistoryViews';
import { getSortedBacklinksForCard, useCanvasStore } from '../store/useCanvasStore';
import { useResolvedTheme } from '../theme/ThemeProvider';
import { EdgeResizeOverlay } from './EdgeResizeOverlay';
import { SnippetEditor } from './SnippetEditor';
import { WorkbenchCardEditorPanel } from './cards/WorkbenchCardEditorPanel';
import { AICardEditorPanel, TokenMetricsFooter } from './ai/AICardEditorPanel';

export const CardEditorModal: React.FC = () => {
  const editingCardId = useCanvasStore((s) => s.editingCardId);
  const card = useCanvasStore((s) => (s.editingCardId ? s.cardsById[s.editingCardId] : undefined));
  const cardsById = useCanvasStore((s) => s.cardsById);
  const backlinksByTarget = useCanvasStore((s) => s.backlinksByTarget);
  const usableSize = useCanvasStore((s) => s.usableSize);
  const storedEditorFrame = useCanvasStore((s) => s.settings.editorFrame);
  const activeEditorAnchorFrame = useCanvasStore((s) => s.activeEditorAnchorFrame);
  const clearActiveEditorAnchorFrame = useCanvasStore((s) => s.clearActiveEditorAnchorFrame);
  const setActiveSnapGuide = useCanvasStore((s) => s.setActiveSnapGuide);
  const drafts = useCanvasStore((s) => s.local.drafts);
  const localOverride = useCanvasStore((s) =>
    s.editingCardId ? s.local.cardLocalOverrides[s.editingCardId] : undefined
  );
  const editorBackStack = useCanvasStore((s) => s.editorBackStack);
  const restoreCaretPos = useCanvasStore((s) => s.editorRestoreCaretPos);

  const mutate = useCanvasStore((s) => s.mutate);
  const closeCardEditor = useCanvasStore((s) => s.closeCardEditor);
  const navigateEditorBack = useCanvasStore((s) => s.navigateEditorBack);
  const openCardEditor = useCanvasStore((s) => s.openCardEditor);
  const expandBrowserCard = useCanvasStore((s) => s.expandBrowserCard);
  const setHighlightedCardId = useCanvasStore((s) => s.setHighlightedCardId);
  const setDeleteConfirmCardId = useCanvasStore((s) => s.setDeleteConfirmCardId);
  const showToast = useCanvasStore((s) => s.showToast);
  const resolvedTheme = useResolvedTheme();

  const panelElRef = useRef<HTMLDivElement | null>(null);
  const [liveFrame, setLiveFrame] = useState<StoredRect | null>(null);
  const pendingCommitFrameRef = useRef<StoredRect | null>(null);
  const snippetInsertTextRef = useRef<((text: string) => void) | null>(null);
  const [titleInput, setTitleInput] = useState('');
  const titleFocusedRef = useRef(false);
  const [symbolPickerOpen, setSymbolPickerOpen] = useState(false);
  const [appearanceExpanded, setAppearanceExpanded] = useState(false);
  const [historyOpen, setHistoryOpen] = useState(false);
  const [availableShells, setAvailableShells] = useState<AvailableShellInfo[]>([]);
  const [termResolution, setTermResolution] = useState<ResolvedTerminalConfigResponse | null>(null);

  const dragRef = useRef<{
    startX: number;
    startY: number;
    originX: number;
    originY: number;
    width: number;
    height: number;
    latest: StoredRect | null;
  } | null>(null);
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

  const adapted = adaptedEditorFrame(activeEditorAnchorFrame ?? storedEditorFrame, usableSize);

  useEffect(() => {
    const pending = pendingCommitFrameRef.current;
    if (!pending) return;
    if (
      Math.abs(adapted.x - pending.x) < 1 &&
      Math.abs(adapted.y - pending.y) < 1 &&
      Math.abs(adapted.width - pending.width) < 1 &&
      Math.abs(adapted.height - pending.height) < 1
    ) {
      pendingCommitFrameRef.current = null;
      setLiveFrame(null);
    }
  }, [adapted.x, adapted.y, adapted.width, adapted.height]);

  if (!editingCardId || !card) return null;

  const activeFrame = liveFrame ?? adapted;
  const resolvedColors = resolveCardColorsForTheme(card, resolvedTheme);
  const lowContrast = isLowContrast(resolvedColors.foregroundHex, resolvedColors.backgroundHex);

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

  const startDrag = (e: React.PointerEvent<HTMLDivElement>) => {
    if (e.button !== 0 || (e.target as HTMLElement).closest('button')) return;
    e.stopPropagation();
    e.currentTarget.setPointerCapture(e.pointerId);
    dragRef.current = {
      startX: e.clientX,
      startY: e.clientY,
      originX: activeFrame.x,
      originY: activeFrame.y,
      width: activeFrame.width,
      height: activeFrame.height,
      latest: null,
    };
  };

  const moveDrag = (e: React.PointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag) return;
    const shouldSnap = !(useCanvasStore.getState().shiftHeld || e.shiftKey);
    const clamped = clampedSnappedOrigin(
      {
        x: drag.originX + (e.clientX - drag.startX),
        y: drag.originY + (e.clientY - drag.startY),
      },
      { width: drag.width, height: drag.height },
      usableSize,
      shouldSnap,
      12
    );
    const next: StoredRect = { x: clamped.x, y: clamped.y, width: drag.width, height: drag.height };
    drag.latest = next;
    setActiveSnapGuide(shouldSnap ? { x: next.x, y: next.y } : null);
    // GPU-only DOM transform during drag (0 React reconciliations per pixel!)
    if (panelElRef.current) {
      panelElRef.current.style.transform = `translate3d(${next.x}px, ${next.y}px, 0)`;
    }
  };

  const endDrag = (e: React.PointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag) return;
    dragRef.current = null;
    setActiveSnapGuide(null);
    try {
      e.currentTarget.releasePointerCapture(e.pointerId);
    } catch {
      // Ignore
    }
    if (drag.latest) {
      const committed = drag.latest;
      clearActiveEditorAnchorFrame();
      pendingCommitFrameRef.current = committed;
      setLiveFrame(committed);
      void mutate({ type: 'updatePortableSettings', patch: { editorFrame: committed } }).then((res) => {
        if (!res.ok && pendingCommitFrameRef.current === committed) {
          pendingCommitFrameRef.current = null;
          setLiveFrame(null);
        }
      });
    } else {
      setLiveFrame(null);
    }
  };

  const cancelDrag = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!dragRef.current) return;
    dragRef.current = null;
    setActiveSnapGuide(null);
    if (panelElRef.current) {
      panelElRef.current.style.transform = `translate3d(${adapted.x}px, ${adapted.y}px, 0)`;
    }
    setLiveFrame(null);
    try {
      e.currentTarget.releasePointerCapture(e.pointerId);
    } catch {
      // Ignore
    }
  };

  return (
    <div
      ref={panelElRef}
      className="summon-panel"
      style={{
        position: 'absolute',
        left: 0,
        top: 0,
        transform: `translate3d(${activeFrame.x}px, ${activeFrame.y}px, 0)`,
        width: activeFrame.width,
        height: activeFrame.height,
        zIndex: 620,
        display: 'flex',
        flexDirection: 'column',
        overflow: 'hidden',
        boxShadow: '0 22px 54px rgba(0, 0, 0, 0.56), 0 4px 14px rgba(0, 0, 0, 0.32)',
      }}
      onPointerDown={(e) => {
        e.stopPropagation();
        useCanvasStore.getState().focusSurface({ kind: 'cardEditor', cardId: card.id });
      }}
    >
      {/* Draggable Header */}
      <div
        style={{
          height: 44,
          padding: '0 12px',
          background: 'var(--bg-header)',
          borderBottom: '1px solid var(--border)',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'space-between',
          gap: 8,
          cursor: 'grab',
          flexShrink: 0,
        }}
        onPointerDown={startDrag}
        onPointerMove={moveDrag}
        onPointerUp={endDrag}
        onPointerCancel={cancelDrag}
      >
        <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
          {editorBackStack.length > 0 && (
            <button
              type="button"
              className="summon-btn"
              onClick={navigateEditorBack}
              style={{ padding: '3px 8px', fontSize: 12 }}
            >
              <IconGlyph lucideName="ChevronLeft" size={14} />
              Back
            </button>
          )}
          <IconGlyph
            symbolName={CARD_TYPE_META[card.cardType].badgeIconName}
            fallbackCardType={card.cardType}
            size={15}
            style={{ color: 'var(--accent)' }}
          />
          <strong style={{ fontSize: 13.5, fontFamily: 'var(--font-title)' }}>
            Edit {CARD_TYPE_META[card.cardType].displayName} Card
          </strong>
        </div>

        <button
          type="button"
          className="summon-icon-btn"
          title="Close editor (Esc)"
          onClick={closeCardEditor}
        >
          <IconGlyph lucideName="X" size={16} />
        </button>
      </div>

      {/* Scrollable Editor Body */}
      <div
        style={{
          flex: 1,
          overflowY: 'auto',
          padding: 14,
          display: 'flex',
          flexDirection: 'column',
          gap: 14,
        }}
      >
        {/* Title & Description */}
        <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
          <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
            <span style={{ fontSize: 11.5, fontWeight: 600, color: 'var(--text-secondary)' }}>
              Title (optional)
            </span>
            <input
              className="summon-input"
              value={titleInput}
              onFocus={() => {
                titleFocusedRef.current = true;
              }}
              onBlur={() => {
                titleFocusedRef.current = false;
              }}
              onChange={(e) => handleTitleChange(e.target.value)}
              placeholder={`Optional title (defaults to ${CARD_TYPE_META[card.cardType].displayName} in lists)…`}
            />
          </label>

          <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
            <span style={{ fontSize: 11.5, fontWeight: 600, color: 'var(--text-secondary)' }}>
              Description (optional hover preview &amp; search)
            </span>
            <input
              className="summon-input"
              value={card.cardDescription}
              onChange={(e) =>
                void mutate({
                  type: 'updateCard',
                  cardId: card.id,
                  patch: { cardDescription: e.target.value },
                })
              }
              placeholder="Short explanation shown on hover and inside @ references…"
            />
          </label>
        </div>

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
                  closeCardEditor();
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

        {/* Visual Label & Colors Section (collapsed by default so editing stays calm & focused) */}
        <div
          style={{
            borderTop: '1px solid var(--border)',
            paddingTop: 10,
            display: 'flex',
            flexDirection: 'column',
            gap: 10,
          }}
        >
          <button
            type="button"
            className="summon-btn"
            style={{
              justifyContent: 'space-between',
              padding: '5px 9px',
              fontSize: 12,
              background: 'var(--bg-subtle)',
            }}
            onClick={() => setAppearanceExpanded((o) => !o)}
          >
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, fontWeight: 600 }}>
              <IconGlyph lucideName="Palette" size={13} />
              Appearance (Label &amp; Colors)
            </span>
            <IconGlyph lucideName={appearanceExpanded ? 'ChevronUp' : 'ChevronDown'} size={13} />
          </button>

          {appearanceExpanded && (
            <>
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

          {/* Curated Adaptive Light/Dark Card Color Presets (Default follows profile theme) */}
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, alignItems: 'center' }}>
            {ALL_CARD_COLOR_PRESETS_WITH_DEFAULT.map((preset) => {
              const isThemeDefault = preset.id === PRESET_THEME_DEFAULT.id;
              const selected = card.colorPresetId === preset.id;
              const swatchBg = isThemeDefault
                ? resolvedTheme.palette.panelSurfaceHex
                : resolvedTheme.isDark
                  ? (preset.darkBackgroundHex ?? preset.backgroundHex)
                  : preset.backgroundHex;
              const swatchFg = isThemeDefault
                ? resolvedTheme.palette.textPrimaryHex
                : resolvedTheme.isDark
                  ? (preset.darkForegroundHex ?? preset.foregroundHex)
                  : preset.foregroundHex;
              return (
                <button
                  key={preset.id}
                  type="button"
                  title={isThemeDefault ? 'Default (follows profile theme)' : preset.name}
                  onClick={() =>
                    void mutate({
                      type: 'updateCard',
                      cardId: card.id,
                      patch: {
                        backgroundColorHex: preset.backgroundHex,
                        foregroundColorHex: preset.foregroundHex,
                        darkBackgroundColorHex: isThemeDefault ? null : (preset.darkBackgroundHex ?? null),
                        darkForegroundColorHex: isThemeDefault ? null : (preset.darkForegroundHex ?? null),
                        colorPresetId: preset.id,
                      },
                    })
                  }
                  style={{
                    minWidth: isThemeDefault ? 54 : 24,
                    height: 24,
                    padding: isThemeDefault ? '0 7px' : 0,
                    borderRadius: 7,
                    background: swatchBg,
                    border: selected ? '2px solid var(--accent)' : '1px solid var(--border-strong)',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    color: swatchFg,
                    fontSize: 10,
                    fontWeight: 700,
                  }}
                >
                  {isThemeDefault ? 'Default' : 'A'}
                </button>
              );
            })}

            <label style={{ display: 'inline-flex', alignItems: 'center', gap: 4, fontSize: 11, marginLeft: 4 }}>
              {resolvedTheme.isDark ? 'Dark BG' : 'Light BG'}
              <input
                type="color"
                value={resolvedColors.backgroundHex}
                onChange={(e) => {
                  const wasDefault = card.colorPresetId === PRESET_THEME_DEFAULT.id;
                  void mutate({
                    type: 'updateCard',
                    cardId: card.id,
                    patch: resolvedTheme.isDark
                      ? {
                          ...(wasDefault
                            ? {
                                backgroundColorHex: resolvedTheme.theme.light.panelSurfaceHex,
                                foregroundColorHex: resolvedTheme.theme.light.textPrimaryHex,
                              }
                            : {}),
                          darkBackgroundColorHex: e.target.value,
                          colorPresetId: null,
                        }
                      : {
                          ...(wasDefault ? { foregroundColorHex: resolvedTheme.theme.light.textPrimaryHex } : {}),
                          backgroundColorHex: e.target.value,
                          colorPresetId: null,
                        },
                  });
                }}
                style={{ width: 22, height: 22, border: 'none', background: 'transparent', padding: 0 }}
              />
            </label>
            <label style={{ display: 'inline-flex', alignItems: 'center', gap: 4, fontSize: 11 }}>
              {resolvedTheme.isDark ? 'Dark Text' : 'Light Text'}
              <input
                type="color"
                value={resolvedColors.foregroundHex}
                onChange={(e) => {
                  const wasDefault = card.colorPresetId === PRESET_THEME_DEFAULT.id;
                  void mutate({
                    type: 'updateCard',
                    cardId: card.id,
                    patch: resolvedTheme.isDark
                      ? {
                          ...(wasDefault
                            ? {
                                backgroundColorHex: resolvedTheme.theme.light.panelSurfaceHex,
                                foregroundColorHex: resolvedTheme.theme.light.textPrimaryHex,
                                darkBackgroundColorHex: resolvedTheme.theme.dark.panelSurfaceHex,
                              }
                            : {}),
                          darkForegroundColorHex: e.target.value,
                          colorPresetId: null,
                        }
                      : {
                          ...(wasDefault ? { backgroundColorHex: resolvedTheme.theme.light.panelSurfaceHex } : {}),
                          foregroundColorHex: e.target.value,
                          colorPresetId: null,
                        },
                  });
                }}
                style={{ width: 22, height: 22, border: 'none', background: 'transparent', padding: 0 }}
              />
            </label>
          </div>

          {lowContrast && (
            <div style={{ fontSize: 11.5, color: '#fbbf24' }}>
              Low text contrast (&lt; 4.5:1 WCAG AA). Consider choosing a darker ink or lighter background.
            </div>
          )}
            </>
          )}
        </div>

        {/* Version History (Collapsible) */}
        <div
          style={{
            borderTop: '1px solid var(--border)',
            paddingTop: 10,
            display: 'flex',
            flexDirection: 'column',
            gap: 8,
          }}
        >
          <button
            type="button"
            className="summon-btn"
            style={{ alignSelf: 'flex-start', padding: '4px 9px', fontSize: 12 }}
            onClick={() => setHistoryOpen((o) => !o)}
          >
            <IconGlyph lucideName="Clock" size={14} />
            {historyOpen ? 'Hide Version History' : 'Version History…'}
          </button>
          {historyOpen && (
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
          )}
        </div>
      </div>

      {/* Footer Bar */}
      <div
        style={{
          padding: '10px 14px',
          background: 'var(--bg-header)',
          borderTop: '1px solid var(--border)',
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center',
          flexShrink: 0,
        }}
      >
        <button
          type="button"
          className="summon-btn danger"
          onClick={() => {
            setDeleteConfirmCardId(card.id);
          }}
        >
          Delete Card
        </button>

        <TokenMetricsFooter card={card} />

        <button type="button" className="summon-btn primary" onClick={closeCardEditor}>
          Done
        </button>
      </div>

      <EdgeResizeOverlay
        frame={activeFrame}
        minSize={{ width: 420, height: 440 }}
        usableSize={usableSize}
        onResizePreview={(next) => setLiveFrame(next)}
        onResizeCommit={(final) => {
          clearActiveEditorAnchorFrame();
          pendingCommitFrameRef.current = final;
          setLiveFrame(final);
          void mutate({ type: 'updatePortableSettings', patch: { editorFrame: final } }).then((res) => {
            if (!res.ok && pendingCommitFrameRef.current === final) {
              pendingCommitFrameRef.current = null;
              setLiveFrame(null);
            }
          });
        }}
      />
    </div>
  );
};

// Dedicated floating Canvas Card with atomic per-card Zustand selector, 4px drag threshold,
// live 16-pt Shift snapping (even while stationary), 8-edge resize, label modes (text/icon/image),
// interactive mini-terminal, live running/browser status glow, and Alt+Click copy-without-auto-paste.

import React, { useEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { resolveCardColors, subtleBorderCss } from '../../shared/colorPalette';
import {
  DRAG_THRESHOLD,
  adaptedCardFrame,
  clampedSnappedOrigin,
} from '../../shared/geometryAdapter';
import { CARD_TYPE_META, MIN_CARD_SIZE, StoredRect, truncateGraphemes } from '../../shared/types';
import { IconGlyph } from '../components/IconGlyph';
import { InstantTooltip, PlatformBrandBadge } from '../components/InstantTooltip';
import { useCanvasStore } from '../store/useCanvasStore';
import { useResolvedTheme } from '../theme/ThemeProvider';
import { EdgeResizeOverlay } from './EdgeResizeOverlay';
import { EmbeddedTerminal } from './EmbeddedTerminal';
import { ChecklistCardBody } from './cards/ChecklistCardBody';
import { FileBoardCardBody } from './cards/FileBoardCardBody';
import { ScratchpadCardBody } from './cards/ScratchpadCardBody';

export interface DedicatedCardProps {
  cardId: string;
}

export const DedicatedCard: React.FC<DedicatedCardProps> = React.memo(({ cardId }) => {
  const card = useCanvasStore((s) => s.cardsById[cardId]);
  const usableSize = useCanvasStore((s) => s.usableSize);
  const highContrast = useCanvasStore((s) => s.highContrast);
  const isHighlighted = useCanvasStore((s) => s.highlightedCardId === cardId);
  const termState = useCanvasStore((s) => s.terminalStatesByCardId[cardId]);
  const browserState = useCanvasStore((s) => s.browserStatesByCardId[cardId]);
  const aiBadge = useCanvasStore((s) => s.aiBadgeByCardId[cardId]);
  // Primitive selectors ensure non-member cards receive `0 === 0` and skip re-renders during 120 Hz zone drags.
  const zoneDragDx = useCanvasStore((s) =>
    s.activeZoneDrag?.memberCardIdSet.has(cardId) ? s.activeZoneDrag.delta.x : 0
  );
  const zoneDragDy = useCanvasStore((s) =>
    s.activeZoneDrag?.memberCardIdSet.has(cardId) ? s.activeZoneDrag.delta.y : 0
  );

  const isFocusedSurface = useCanvasStore(
    (s) => s.focusedSurface.kind === 'card' && s.focusedSurface.cardId === cardId
  );
  const focusSurface = useCanvasStore((s) => s.focusSurface);
  const mutate = useCanvasStore((s) => s.mutate);
  const activateCard = useCanvasStore((s) => s.activateCard);
  const openCardEditor = useCanvasStore((s) => s.openCardEditor);
  const setHoveredCardId = useCanvasStore((s) => s.setHoveredCardId);
  const setActiveSnapGuide = useCanvasStore((s) => s.setActiveSnapGuide);
  const setDeleteConfirmCardId = useCanvasStore((s) => s.setDeleteConfirmCardId);
  const showToast = useCanvasStore((s) => s.showToast);
  const resolvedTheme = useResolvedTheme();

  const cardElRef = useRef<HTMLDivElement | null>(null);
  const [liveFrame, setLiveFrame] = useState<StoredRect | null>(null);
  const [isCardHovering, setIsCardHovering] = useState(false);
  const [editingTitleInline, setEditingTitleInline] = useState(false);
  const [inlineTitleDraft, setInlineTitleDraft] = useState('');
  const [titleHovered, setTitleHovered] = useState(false);
  const [contextMenu, setContextMenu] = useState<{ x: number; y: number } | null>(null);
  const contextMenuRef = useRef<HTMLDivElement | null>(null);
  const pendingCommitFrameRef = useRef<StoredRect | null>(null);
  const [imageDataUrl, setImageDataUrl] = useState<string | null>(null);

  const shiftUnsubRef = useRef<(() => void) | null>(null);
  const dragRef = useRef<{
    pointerId: number;
    startX: number;
    startY: number;
    lastX: number;
    lastY: number;
    originX: number;
    originY: number;
    width: number;
    height: number;
    hasCrossedThreshold: boolean;
    latestFrame: StoredRect;
  } | null>(null);

  const stopShiftSubscription = () => {
    if (shiftUnsubRef.current) {
      shiftUnsubRef.current();
      shiftUnsubRef.current = null;
    }
  };

  useEffect(() => stopShiftSubscription, []);

  useEffect(() => {
    if (!contextMenu) return;
    const onDown = (ev: PointerEvent) => {
      if (contextMenuRef.current && !contextMenuRef.current.contains(ev.target as Node)) {
        setContextMenu(null);
      }
    };
    const onKey = (ev: KeyboardEvent) => {
      if (ev.key === 'Escape') {
        ev.preventDefault();
        ev.stopPropagation();
        setContextMenu(null);
      }
    };
    window.addEventListener('pointerdown', onDown, true);
    window.addEventListener('keydown', onKey, true);
    return () => {
      window.removeEventListener('pointerdown', onDown, true);
      window.removeEventListener('keydown', onKey, true);
    };
  }, [contextMenu]);

  // Load label image lazily via cached Main IPC
  useEffect(() => {
    let active = true;
    if (!card || card.labelMode !== 'image' || !card.imageAssetId) {
      setImageDataUrl(null);
      return;
    }
    void window.summon.getImageDataUrl(card.imageAssetId).then((url) => {
      if (active) setImageDataUrl(url);
    });
    return () => {
      active = false;
    };
  }, [card?.labelMode, card?.imageAssetId]);

  const adapted = card ? adaptedCardFrame(card.frame, usableSize) : null;

  useEffect(() => {
    const pending = pendingCommitFrameRef.current;
    if (!pending || !adapted) return;
    if (
      Math.abs(adapted.x - pending.x) < 1 &&
      Math.abs(adapted.y - pending.y) < 1 &&
      Math.abs(adapted.width - pending.width) < 1 &&
      Math.abs(adapted.height - pending.height) < 1
    ) {
      pendingCommitFrameRef.current = null;
      setLiveFrame(null);
    }
  }, [adapted?.x, adapted?.y, adapted?.width, adapted?.height]);

  if (!card || !card.isDedicatedVisible || !adapted) return null;

  const rawFrame = liveFrame ?? adapted;
  const activeFrame =
    zoneDragDx !== 0 || zoneDragDy !== 0
      ? { ...rawFrame, x: rawFrame.x + zoneDragDx, y: rawFrame.y + zoneDragDy }
      : rawFrame;

  const isLiveRunning =
    (card.cardType === 'terminal' && Boolean(termState?.running)) ||
    (card.cardType === 'browser' && Boolean(browserState?.isAlive)) ||
    aiBadge === 'running' ||
    aiBadge === 'needsInput';

  const handlePointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    focusSurface({ kind: 'card', cardId: card.id });
    if (e.button !== 0) return;
    if ((e.target as HTMLElement).closest('button, input, textarea, [data-resize-edge], .summon-xterm-host')) {
      return;
    }
    e.stopPropagation();
    e.currentTarget.setPointerCapture(e.pointerId);
    void mutate({ type: 'bringCardToFront', cardId: card.id });

    dragRef.current = {
      pointerId: e.pointerId,
      startX: e.clientX,
      startY: e.clientY,
      lastX: e.clientX,
      lastY: e.clientY,
      originX: adapted.x,
      originY: adapted.y,
      width: adapted.width,
      height: adapted.height,
      hasCrossedThreshold: false,
      latestFrame: { ...adapted },
    };

    // Subscribe to Shift ONLY while actively dragging so pressing Shift never re-renders 150 idle cards!
    stopShiftSubscription();
    shiftUnsubRef.current = useCanvasStore.subscribe((state, prev) => {
      if (state.shiftHeld === prev.shiftHeld) return;
      const drag = dragRef.current;
      if (!drag || !drag.hasCrossedThreshold) return;
      const rawOrigin = {
        x: drag.originX + (drag.lastX - drag.startX),
        y: drag.originY + (drag.lastY - drag.startY),
      };
      const clamped = clampedSnappedOrigin(rawOrigin, { width: drag.width, height: drag.height }, state.usableSize, state.shiftHeld);
      const next: StoredRect = { x: clamped.x, y: clamped.y, width: drag.width, height: drag.height };
      drag.latestFrame = next;
      if (cardElRef.current) {
        cardElRef.current.style.transform = `translate3d(${next.x}px, ${next.y}px, 0)`;
      }
      setActiveSnapGuide(state.shiftHeld ? { x: next.x, y: next.y } : null);
    });
  };

  const handlePointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag) return;
    drag.lastX = e.clientX;
    drag.lastY = e.clientY;
    const dx = e.clientX - drag.startX;
    const dy = e.clientY - drag.startY;
    if (!drag.hasCrossedThreshold) {
      if (Math.hypot(dx, dy) < DRAG_THRESHOLD) return;
      drag.hasCrossedThreshold = true;
      setHoveredCardId(null);
    }

    const isShift = useCanvasStore.getState().shiftHeld || e.shiftKey;
    const rawOrigin = { x: drag.originX + dx, y: drag.originY + dy };
    const clamped = clampedSnappedOrigin(rawOrigin, { width: drag.width, height: drag.height }, usableSize, isShift);
    const next: StoredRect = { x: clamped.x, y: clamped.y, width: drag.width, height: drag.height };
    drag.latestFrame = next;
    // GPU-only DOM transform during drag (0 React reconciliations per pixel!)
    if (cardElRef.current) {
      cardElRef.current.style.transform = `translate3d(${next.x}px, ${next.y}px, 0)`;
    }
    setActiveSnapGuide(isShift ? { x: next.x, y: next.y } : null);
  };

  const handlePointerUp = (e: React.PointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag) return;
    dragRef.current = null;
    stopShiftSubscription();
    setActiveSnapGuide(null);
    try {
      e.currentTarget.releasePointerCapture(e.pointerId);
    } catch {
      // Ignore
    }

    if (drag.hasCrossedThreshold) {
      const committed = drag.latestFrame;
      pendingCommitFrameRef.current = committed;
      setLiveFrame(committed);
      void mutate({ type: 'updateCard', cardId: card.id, patch: { frame: committed } });
    } else {
      void activateCard(card.id, { skipAutoPaste: e.altKey });
    }
  };

  const handlePointerCancel = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!dragRef.current) return;
    dragRef.current = null;
    stopShiftSubscription();
    setActiveSnapGuide(null);
    if (cardElRef.current) {
      cardElRef.current.style.transform = `translate3d(${adapted.x}px, ${adapted.y}px, 0)`;
    }
    setLiveFrame(null);
    try {
      e.currentTarget.releasePointerCapture(e.pointerId);
    } catch {
      // Ignore
    }
  };

  const showMiniTerminal = card.cardType === 'terminal' && card.showMiniTerminalOnCard && activeFrame.height >= 120;
  const showInlineScratchpad = card.cardType === 'scratchpad' && activeFrame.width >= 160 && activeFrame.height >= 100;
  const showInlineChecklist = card.cardType === 'checklist' && activeFrame.width >= 160 && activeFrame.height >= 100;
  const showInlineFileBoard = card.cardType === 'file_board' && activeFrame.width >= 170 && activeFrame.height >= 110;
  const showCompactHeaderTitle = showMiniTerminal || showInlineScratchpad || showInlineChecklist || showInlineFileBoard;
  const displayTitle = truncateGraphemes(card.title, 32);
  const resolvedColors = resolveCardColors(card, resolvedTheme.isDark);
  const borderCss = subtleBorderCss(resolvedColors.backgroundHex, highContrast);
  const aiProviderId =
    card.cardType === 'ai_task' || card.cardType === 'ai_chat'
      ? ((card.typePayload as { providerId?: string } | null)?.providerId ?? null)
      : null;

  const commitInlineTitle = () => {
    setEditingTitleInline(false);
    const trimmed = inlineTitleDraft.trim();
    const optional = card.cardType === 'scratchpad' || card.cardType === 'checklist' || card.cardType === 'file_board';
    if (!optional && !trimmed) return;
    if (trimmed !== card.title) {
      void mutate({ type: 'updateCard', cardId: card.id, patch: { title: trimmed } });
    }
  };

  return (
    <div
      ref={cardElRef}
      className={`dedicated-card${isFocusedSurface ? ' focused' : ''}${isHighlighted ? ' highlighted' : ''}${isLiveRunning ? ' running-glow' : ''}`}
      style={{
        transform: `translate3d(${activeFrame.x}px, ${activeFrame.y}px, 0)`,
        width: activeFrame.width,
        height: activeFrame.height,
        zIndex: Math.max(0, card.zIndex),
        pointerEvents: 'auto',
        background: resolvedColors.backgroundHex,
        color: resolvedColors.foregroundHex,
        border: isFocusedSurface ? '1.5px solid var(--accent)' : `1px solid ${borderCss}`,
        cursor: 'pointer',
      }}
      onPointerDownCapture={() => {
        focusSurface({ kind: 'card', cardId: card.id });
      }}
      onPointerDown={handlePointerDown}
      onPointerMove={handlePointerMove}
      onPointerUp={handlePointerUp}
      onPointerCancel={handlePointerCancel}
      onContextMenu={(e) => {
        e.preventDefault();
        e.stopPropagation();
        focusSurface({ kind: 'card', cardId: card.id });
        setContextMenu({
          x: Math.min(e.clientX, window.innerWidth - 156),
          y: Math.min(e.clientY, window.innerHeight - 116),
        });
      }}
      onMouseEnter={() => {
        setIsCardHovering(true);
        if (!dragRef.current && card.cardDescription.trim().length > 0) {
          setHoveredCardId(card.id);
        }
      }}
      onMouseLeave={() => {
        setIsCardHovering(false);
        if (useCanvasStore.getState().hoveredCardId === card.id) {
          setHoveredCardId(null);
        }
      }}
    >
      {/* Top Header Strip */}
      <div
        style={{
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'space-between',
          padding: '6px 8px 4px',
          gap: 6,
          flexShrink: 0,
        }}
      >
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: 5,
            minWidth: 0,
            opacity: isFocusedSurface ? 1 : 0.72,
          }}
        >
          {isLiveRunning ? (
            <InstantTooltip label={termState?.processName || 'Live session'}>
              <span className="live-status-dot" />
            </InstantTooltip>
          ) : aiProviderId ? (
            <PlatformBrandBadge providerId={aiProviderId} size={15} />
          ) : (
            <IconGlyph
              symbolName={CARD_TYPE_META[card.cardType].badgeIconName}
              fallbackCardType={card.cardType}
              size={13}
              style={{ opacity: 0.72, flexShrink: 0 }}
            />
          )}
          {showCompactHeaderTitle &&
            (editingTitleInline ? (
              <input
                type="text"
                autoFocus
                value={inlineTitleDraft}
                onChange={(e) => setInlineTitleDraft(e.target.value)}
                onBlur={commitInlineTitle}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') {
                    e.stopPropagation();
                    commitInlineTitle();
                  } else if (e.key === 'Escape') {
                    e.stopPropagation();
                    setEditingTitleInline(false);
                  }
                }}
                style={{
                  fontSize: 12,
                  fontWeight: 600,
                  width: Math.max(80, activeFrame.width - 96),
                  background: 'rgba(128,128,128,0.16)',
                  color: 'inherit',
                  border: '1px solid var(--accent)',
                  borderRadius: 4,
                  padding: '0 4px',
                }}
              />
            ) : (
              <div
                onMouseEnter={() => setTitleHovered(true)}
                onMouseLeave={() => setTitleHovered(false)}
                onDoubleClick={(e) => {
                  e.stopPropagation();
                  setInlineTitleDraft(card.title);
                  setEditingTitleInline(true);
                }}
                style={{ display: 'inline-flex', alignItems: 'center', gap: 3, minWidth: 0 }}
              >
                <span
                  style={{
                    fontWeight: 600,
                    fontSize: 12,
                    fontFamily: 'var(--font-title)',
                    overflow: 'hidden',
                    textOverflow: 'ellipsis',
                    whiteSpace: 'nowrap',
                    opacity: displayTitle ? 1 : 0.45,
                  }}
                >
                  {displayTitle || 'Add title…'}
                </span>
                {titleHovered && (
                  <InstantTooltip label="Rename card">
                    <button
                      type="button"
                      className="summon-icon-btn"
                      onClick={(e) => {
                        e.stopPropagation();
                        setInlineTitleDraft(card.title);
                        setEditingTitleInline(true);
                      }}
                      style={{ width: 16, height: 16, padding: 0, color: resolvedColors.foregroundHex }}
                    >
                      <IconGlyph lucideName="Pencil" size={9} />
                    </button>
                  </InstantTooltip>
                )}
              </div>
            ))}
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: 2 }}>
          <InstantTooltip label={`Pin ${card.title ? `“${card.title}”` : 'card'} as floating window`}>
            <button
              type="button"
              className="summon-icon-btn"
              onClick={async (e) => {
                e.stopPropagation();
                const res = await window.summon.pinToggle(card.id);
                if (!res.ok && res.error) {
                  showToast(res.error, 'error');
                }
              }}
              style={{ width: 22, height: 22, color: resolvedColors.foregroundHex }}
            >
              <IconGlyph lucideName="Pin" size={11} />
            </button>
          </InstantTooltip>
          <InstantTooltip label={`Edit ${card.title ? `“${card.title}”` : 'card'}`}>
            <button
              type="button"
              className="summon-icon-btn"
              onClick={(e) => {
                e.stopPropagation();
                openCardEditor(card.id);
              }}
              style={{ width: 22, height: 22, color: resolvedColors.foregroundHex }}
            >
              <IconGlyph lucideName="Pencil" size={12} />
            </button>
          </InstantTooltip>
        </div>
      </div>

      {/* Main Card Body: Live Mini-Terminal, Inline Workbench Body, OR Header-Only Visual Label */}
      {showMiniTerminal ? (
        <div style={{ flex: 1, padding: '0 6px 6px', minHeight: 0 }}>
          <EmbeddedTerminal cardId={card.id} compact />
        </div>
      ) : showInlineScratchpad ? (
        <ScratchpadCardBody card={card} />
      ) : showInlineChecklist ? (
        <ChecklistCardBody card={card} />
      ) : showInlineFileBoard ? (
        <FileBoardCardBody card={card} />
      ) : (
        <div
          style={{
            position: 'relative',
            flex: 1,
            padding: '2px 12px 10px',
            display: 'flex',
            flexDirection: 'column',
            alignItems: 'center',
            justifyContent: 'center',
            gap: 6,
            textAlign: 'center',
            minHeight: 0,
          }}
        >
          {isCardHovering && !dragRef.current && !editingTitleInline && (
            <div
              style={{
                position: 'absolute',
                inset: 0,
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                background: `${resolvedColors.backgroundHex}99`,
                pointerEvents: 'none',
                zIndex: 2,
              }}
            >
              <span
                style={{
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: 5,
                  padding: '5px 11px',
                  borderRadius: 999,
                  background: resolvedColors.backgroundHex,
                  color: resolvedColors.foregroundHex,
                  border: `1px solid ${borderCss}`,
                  fontSize: 11.5,
                  fontWeight: 650,
                  boxShadow: '0 4px 12px rgba(0,0,0,0.18)',
                }}
              >
                <IconGlyph
                  lucideName={
                    card.cardType === 'snippet'
                      ? 'Copy'
                      : card.cardType === 'browser'
                      ? 'Globe'
                      : card.cardType === 'ai_chat'
                      ? 'MessageSquare'
                      : 'Play'
                  }
                  size={13}
                />
                {activeFrame.width >= 120 &&
                  (card.cardType === 'snippet'
                    ? 'Copy'
                    : card.cardType === 'browser'
                    ? 'Open'
                    : card.cardType === 'ai_chat'
                    ? 'Chat'
                    : 'Run')}
              </span>
            </div>
          )}
          {card.labelMode === 'image' && imageDataUrl ? (
            <img
              src={imageDataUrl}
              alt={card.title}
              draggable={false}
              style={{
                maxWidth: '100%',
                maxHeight: card.showTitleOnCard ? '64%' : '88%',
                objectFit: 'contain',
                borderRadius: 6,
              }}
            />
          ) : card.labelMode === 'icon' ? (
            <IconGlyph
              symbolName={card.symbolName}
              fallbackCardType={card.cardType}
              size={activeFrame.height < 84 ? 22 : 30}
            />
          ) : null}

          {(card.labelMode === 'text' || card.showTitleOnCard) && (
            <div
              style={{
                fontFamily: 'var(--font-title)',
                fontWeight: 650,
                fontSize: activeFrame.height < 76 ? 12 : 14,
                lineHeight: 1.25,
                maxWidth: '100%',
                overflow: 'hidden',
                textOverflow: 'ellipsis',
                display: '-webkit-box',
                WebkitLineClamp: 2,
                WebkitBoxOrient: 'vertical',
              }}
            >
              {displayTitle}
            </div>
          )}

          {card.cardType === 'terminal' && termState?.running && termState.processName && (
            <div style={{ fontSize: 10.5, opacity: 0.78 }}>Running: {termState.processName}</div>
          )}
        </div>
      )}

      <EdgeResizeOverlay
        frame={activeFrame}
        minSize={MIN_CARD_SIZE}
        usableSize={usableSize}
        onResizePreview={(next) => setLiveFrame(next)}
        onResizeCommit={(final) => {
          pendingCommitFrameRef.current = final;
          setLiveFrame(final);
          void mutate({ type: 'updateCard', cardId: card.id, patch: { frame: final } });
        }}
      />

      {contextMenu &&
        createPortal(
          <div
            ref={contextMenuRef}
            className="summon-panel"
            style={{
              position: 'fixed',
              left: contextMenu.x,
              top: contextMenu.y,
              zIndex: 985,
              width: 148,
              padding: 5,
              display: 'flex',
              flexDirection: 'column',
              gap: 2,
              pointerEvents: 'auto',
            }}
            onPointerDown={(e) => e.stopPropagation()}
          >
            <button
              type="button"
              className="summon-btn"
              style={{ justifyContent: 'flex-start', border: 'none', background: 'transparent', fontSize: 12, padding: '5px 8px' }}
              onClick={() => {
                setContextMenu(null);
                openCardEditor(card.id);
              }}
            >
              <IconGlyph lucideName="Pencil" size={12} />
              Edit Card
            </button>
            <button
              type="button"
              className="summon-btn"
              style={{ justifyContent: 'flex-start', border: 'none', background: 'transparent', fontSize: 12, padding: '5px 8px' }}
              onClick={async () => {
                setContextMenu(null);
                const res = await window.summon.pinToggle(card.id);
                if (!res.ok && res.error) showToast(res.error, 'error');
              }}
            >
              <IconGlyph lucideName="Pin" size={12} />
              Pin / Unpin
            </button>
            <button
              type="button"
              className="summon-btn danger"
              style={{ justifyContent: 'flex-start', border: 'none', fontSize: 12, padding: '5px 8px' }}
              onClick={() => {
                setContextMenu(null);
                setDeleteConfirmCardId(card.id);
              }}
            >
              <IconGlyph lucideName="Trash2" size={12} />
              Delete Card
            </button>
          </div>,
          document.body
        )}
    </div>
  );
});

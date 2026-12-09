// Expanded Browser Card floating window chrome with WebContentsView bounds synchronization,
// Find-in-page bar, History drawer, Zoom/Mobile indicators, native `•••` menu, occlusion snapshot
// placeholder, and 8-edge window resize.

import React, { useCallback, useEffect, useRef, useState } from 'react';
import { adaptedBrowserExpandedFrame, clampedSnappedOrigin } from '../../shared/geometryAdapter';
import { BrowserStateEvent } from '../../shared/ipcContract';
import { Card, MIN_BROWSER_EXPANDED_SIZE, StoredRect } from '../../shared/types';
import { IconGlyph } from '../components/IconGlyph';
import { useCanvasStore } from '../store/useCanvasStore';
import { EdgeResizeOverlay } from './EdgeResizeOverlay';

export interface ExpandedBrowserChromeProps {
  card: Card;
  browserState: BrowserStateEvent;
  occludedSnapshot: string | null | undefined;
  isOccluded: boolean;
}

export const ExpandedBrowserChrome: React.FC<ExpandedBrowserChromeProps> = ({
  card,
  browserState,
  occludedSnapshot,
  isOccluded,
}) => {
  const usableSize = useCanvasStore((s) => s.usableSize);
  const mutate = useCanvasStore((s) => s.mutate);
  const findOpen = useCanvasStore((s) => Boolean(s.browserFindOpenByCardId[card.id]));
  const historyOpen = useCanvasStore((s) => Boolean(s.browserHistoryOpenByCardId[card.id]));
  const setBrowserFindOpen = useCanvasStore((s) => s.setBrowserFindOpen);
  const setBrowserHistoryOpen = useCanvasStore((s) => s.setBrowserHistoryOpen);
  const setActiveExpandedBrowserCardId = useCanvasStore((s) => s.setActiveExpandedBrowserCardId);
  const setActiveSnapGuide = useCanvasStore((s) => s.setActiveSnapGuide);
  const isFocusedSurface = useCanvasStore(
    (s) => s.focusedSurface.kind === 'expandedBrowser' && s.focusedSurface.cardId === card.id
  );
  const browserZIndexOffset = useCanvasStore((s) => Math.max(0, s.browserZOrder.indexOf(card.id)));

  const adapted = adaptedBrowserExpandedFrame(card.browserExpandedFrame, usableSize);
  const [liveFrame, setLiveFrame] = useState<StoredRect | null>(null);
  const pendingCommitRef = useRef<StoredRect | null>(null);
  const activeFrame = liveFrame ?? adapted;

  useEffect(() => {
    const pending = pendingCommitRef.current;
    if (!pending) return;
    if (
      Math.abs(adapted.x - pending.x) < 1 &&
      Math.abs(adapted.y - pending.y) < 1 &&
      Math.abs(adapted.width - pending.width) < 1 &&
      Math.abs(adapted.height - pending.height) < 1
    ) {
      pendingCommitRef.current = null;
      setLiveFrame(null);
    }
  }, [adapted.x, adapted.y, adapted.width, adapted.height]);

  const [addressInput, setAddressInput] = useState(browserState.url || card.browserURL);
  const [addressFocused, setAddressFocused] = useState(false);
  const [findQuery, setFindQuery] = useState('');

  const viewportHostRef = useRef<HTMLDivElement | null>(null);
  const dragRef = useRef<{
    startX: number;
    startY: number;
    originX: number;
    originY: number;
    width: number;
    height: number;
    latest: StoredRect | null;
  } | null>(null);

  useEffect(() => {
    if (!addressFocused) {
      setAddressInput(browserState.url || card.browserURL);
    }
  }, [browserState.url, card.browserURL, addressFocused]);

  const syncViewportBounds = useCallback(() => {
    const el = viewportHostRef.current;
    if (!el) return;
    const rect = el.getBoundingClientRect();
    if (rect.width < 40 || rect.height < 40) return;
    void window.summon.browserUpdateBounds(card.id, {
      x: Math.round(rect.left),
      y: Math.round(rect.top),
      width: Math.round(rect.width),
      height: Math.round(rect.height),
    });
  }, [card.id]);

  useEffect(() => {
    syncViewportBounds();
    const raf = requestAnimationFrame(syncViewportBounds);
    return () => cancelAnimationFrame(raf);
  }, [activeFrame.x, activeFrame.y, activeFrame.width, activeFrame.height, findOpen, historyOpen, syncViewportBounds]);

  // Ctrl+F shortcut inside expanded browser chrome (scoped strictly to the active/focused expanded browser)
  useEffect(() => {
    if (isOccluded) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (document.activeElement instanceof HTMLElement && document.activeElement.closest('.xterm')) {
        return;
      }
      if (e.ctrlKey && !e.shiftKey && !e.altKey && e.key.toLowerCase() === 'f') {
        const st = useCanvasStore.getState();
        const activeId = st.activeExpandedBrowserCardId;
        if (activeId && activeId !== card.id && st.browserStatesByCardId[activeId]?.isExpanded) {
          return;
        }
        e.preventDefault();
        setBrowserFindOpen(card.id, true);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [card.id, isOccluded, setBrowserFindOpen]);

  const startHeaderDrag = (e: React.PointerEvent<HTMLDivElement>) => {
    if (e.button !== 0 || (e.target as HTMLElement).closest('button, input')) return;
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

  const moveHeaderDrag = (e: React.PointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag) return;
    const shouldSnap = Boolean(useCanvasStore.getState().shiftHeld || e.shiftKey);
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
    setLiveFrame(next);
  };

  const endHeaderDrag = (e: React.PointerEvent<HTMLDivElement>) => {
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
      pendingCommitRef.current = drag.latest;
      setLiveFrame(drag.latest);
      void mutate({ type: 'updateCard', cardId: card.id, patch: { browserExpandedFrame: drag.latest } }).finally(() => {
        pendingCommitRef.current = null;
        setLiveFrame(null);
      });
    } else {
      setLiveFrame(null);
    }
  };

  const cancelHeaderDrag = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!dragRef.current) return;
    dragRef.current = null;
    setActiveSnapGuide(null);
    setLiveFrame(null);
    try {
      e.currentTarget.releasePointerCapture(e.pointerId);
    } catch {
      // Ignore
    }
  };

  const zoomPercent = Math.round(browserState.zoomFactor * 100);

  return (
    <div
      className="summon-panel"
      style={{
        position: 'absolute',
        left: 0,
        top: 0,
        transform: `translate3d(${activeFrame.x}px, ${activeFrame.y}px, 0)`,
        width: activeFrame.width,
        height: activeFrame.height,
        display: 'flex',
        flexDirection: 'column',
        overflow: 'hidden',
        zIndex: 420 + browserZIndexOffset,
        outline: isFocusedSurface ? '1.5px solid var(--accent)' : undefined,
      }}
      onPointerDown={(e) => {
        e.stopPropagation();
        setActiveExpandedBrowserCardId(card.id);
        void window.summon.browserBringToFront(card.id);
      }}
    >
      {/* Draggable Browser Toolbar */}
      <div
        style={{
          height: 44,
          padding: '0 10px',
          background: 'var(--bg-header)',
          borderBottom: '1px solid var(--border)',
          display: 'flex',
          alignItems: 'center',
          gap: 6,
          flexShrink: 0,
          cursor: 'grab',
        }}
        onPointerDown={startHeaderDrag}
        onPointerMove={moveHeaderDrag}
        onPointerUp={endHeaderDrag}
        onPointerCancel={cancelHeaderDrag}
      >
        <button
          type="button"
          className="summon-icon-btn"
          title="Back"
          disabled={!browserState.canGoBack}
          onClick={() => void window.summon.browserNavAction(card.id, 'back')}
        >
          <IconGlyph lucideName="ChevronLeft" size={16} />
        </button>
        <button
          type="button"
          className="summon-icon-btn"
          title="Forward"
          disabled={!browserState.canGoForward}
          onClick={() => void window.summon.browserNavAction(card.id, 'forward')}
        >
          <IconGlyph lucideName="ChevronRight" size={16} />
        </button>
        <button
          type="button"
          className="summon-icon-btn"
          title={browserState.isLoading ? 'Stop' : 'Reload'}
          onClick={() =>
            void window.summon.browserNavAction(card.id, browserState.isLoading ? 'stop' : 'reload')
          }
        >
          <IconGlyph lucideName={browserState.isLoading ? 'X' : 'RefreshCw'} size={14} />
        </button>

        {/* Smart URL / Search Bar */}
        <form
          style={{ flex: 1, minWidth: 120 }}
          onSubmit={(e) => {
            e.preventDefault();
            void window.summon.browserNavigate(card.id, addressInput);
            (document.activeElement as HTMLElement | null)?.blur();
          }}
        >
          <input
            className="summon-input"
            value={addressInput}
            onFocus={(e) => {
              setAddressFocused(true);
              e.currentTarget.select();
            }}
            onBlur={() => setAddressFocused(false)}
            onChange={(e) => setAddressInput(e.target.value)}
            placeholder="Enter URL or search…"
            style={{ height: 28, padding: '2px 9px', fontSize: 12 }}
          />
        </form>

        {zoomPercent !== 100 && (
          <button
            type="button"
            className="summon-btn"
            title="Reset zoom to 100%"
            onClick={() => void window.summon.browserSetZoom(card.id, 1)}
            style={{ padding: '2px 7px', fontSize: 11 }}
          >
            {zoomPercent}%
          </button>
        )}

        {browserState.isMobileMode && (
          <button
            type="button"
            className="summon-btn"
            title="Switch back to Desktop layout"
            onClick={() => void window.summon.browserSetMobile(card.id, false)}
            style={{ padding: '2px 7px', fontSize: 11 }}
          >
            390px
          </button>
        )}

        {/* Native Electron Menu.popup() `•••` button — always floats cleanly above WebContentsView */}
        <button
          type="button"
          className="summon-icon-btn"
          title="Browser options (Zoom, Mobile, Find, Screenshot, Print, History, Clear Data)"
          onClick={(e) => {
            const rect = e.currentTarget.getBoundingClientRect();
            void window.summon.browserPopupMenu(card.id, {
              x: Math.round(rect.left),
              y: Math.round(rect.bottom + 4),
            });
          }}
        >
          <IconGlyph lucideName="MoreHorizontal" size={16} />
        </button>

        <button
          type="button"
          className="summon-icon-btn"
          title="Open in default system browser"
          onClick={() => void window.summon.browserOpenExternal(browserState.url || card.browserURL)}
        >
          <IconGlyph lucideName="ExternalLink" size={14} />
        </button>

        <button
          type="button"
          className="summon-icon-btn"
          title="Minimize back to canvas card (keeps page running)"
          onClick={() => void window.summon.browserMinimize(card.id)}
        >
          <IconGlyph lucideName="Minus" size={15} />
        </button>

        <button
          type="button"
          className="summon-icon-btn"
          title="Close browser session"
          onClick={() => void window.summon.browserClose(card.id)}
        >
          <IconGlyph lucideName="X" size={15} />
        </button>
      </div>

      {/* Subtle Loading Progress Bar */}
      {browserState.isLoading && (
        <div style={{ height: 2, background: 'var(--bg-subtle)', flexShrink: 0 }}>
          <div
            style={{
              height: '100%',
              width: `${Math.round(browserState.progress * 100)}%`,
              background: 'var(--accent)',
              transition: 'width 180ms ease',
            }}
          />
        </div>
      )}

      {/* Optional Find in Page Bar */}
      {findOpen && (
        <div
          style={{
            height: 36,
            padding: '0 10px',
            background: 'var(--bg-header)',
            borderBottom: '1px solid var(--border)',
            display: 'flex',
            alignItems: 'center',
            gap: 6,
            flexShrink: 0,
          }}
        >
          <input
            className="summon-input"
            autoFocus
            value={findQuery}
            placeholder="Find in page…"
            onChange={(e) => {
              const q = e.target.value;
              setFindQuery(q);
              void window.summon.browserFind(card.id, q, { forward: true, findNext: false });
            }}
            onKeyDown={(e) => {
              if (e.key === 'Enter') {
                e.preventDefault();
                void window.summon.browserFind(card.id, findQuery, {
                  forward: !e.shiftKey,
                  findNext: true,
                });
              } else if (e.key === 'Escape') {
                e.preventDefault();
                e.stopPropagation();
                setBrowserFindOpen(card.id, false);
              }
            }}
            style={{ height: 24, maxWidth: 240, fontSize: 12, padding: '2px 8px' }}
          />
          <span style={{ fontSize: 11, color: 'var(--text-secondary)', minWidth: 46 }}>
            {findQuery
              ? `${browserState.findActiveOrdinal}/${browserState.findMatchCount}`
              : ''}
          </span>
          <button
            type="button"
            className="summon-icon-btn"
            title="Previous match"
            onClick={() =>
              void window.summon.browserFind(card.id, findQuery, { forward: false, findNext: true })
            }
          >
            <IconGlyph lucideName="ChevronUp" size={14} />
          </button>
          <button
            type="button"
            className="summon-icon-btn"
            title="Next match"
            onClick={() =>
              void window.summon.browserFind(card.id, findQuery, { forward: true, findNext: true })
            }
          >
            <IconGlyph lucideName="ChevronDown" size={14} />
          </button>
          <button
            type="button"
            className="summon-icon-btn"
            title="Close Find"
            onClick={() => setBrowserFindOpen(card.id, false)}
          >
            <IconGlyph lucideName="X" size={14} />
          </button>
        </div>
      )}

      {/* Main Content Row: Inset 8px on left/right/bottom so EdgeResizeOverlay handles stay clickable above Chromium WebContentsView */}
      <div style={{ flex: 1, display: 'flex', minHeight: 0, overflow: 'hidden', padding: '0 8px 8px 8px' }}>
        <div
          ref={viewportHostRef}
          style={{
            flex: 1,
            minWidth: 0,
            position: 'relative',
            background: browserState.isMobileMode ? 'var(--bg-subtle)' : 'var(--bg-input)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            overflow: 'hidden',
          }}
        >
          {isOccluded &&
            (occludedSnapshot ? (
              <img
                src={occludedSnapshot}
                alt={browserState.title || card.title}
                style={{ width: '100%', height: '100%', objectFit: 'contain', opacity: 0.92 }}
              />
            ) : (
              <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                {browserState.title || card.browserURL}
              </div>
            ))}
        </div>

        {/* Docked right side-by-side so WebContentsView cleanly shrinks without native z-order overlap */}
        {historyOpen && (
          <div
            style={{
              width: 280,
              flexShrink: 0,
              borderLeft: '1px solid var(--border)',
              background: 'var(--bg-panel)',
              padding: 10,
              overflowY: 'auto',
              display: 'flex',
              flexDirection: 'column',
              gap: 4,
            }}
          >
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 4 }}>
              <strong style={{ fontSize: 12.5 }}>Session History</strong>
              <button
                type="button"
                className="summon-icon-btn"
                onClick={() => setBrowserHistoryOpen(card.id, false)}
              >
                <IconGlyph lucideName="X" size={14} />
              </button>
            </div>
            {browserState.history.length === 0 ? (
              <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>No history entries yet.</div>
            ) : (
              [...browserState.history].reverse().map((entry, idx) => (
                <button
                  key={`${entry.url}-${idx}`}
                  type="button"
                  onClick={() => {
                    setBrowserHistoryOpen(card.id, false);
                    void window.summon.browserNavigate(card.id, entry.url);
                  }}
                  style={{
                    textAlign: 'left',
                    padding: '5px 7px',
                    borderRadius: 6,
                    border: 'none',
                    background: 'var(--bg-subtle)',
                    display: 'flex',
                    flexDirection: 'column',
                    gap: 1,
                  }}
                >
                  <span style={{ fontSize: 12, fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                    {entry.title}
                  </span>
                  <span style={{ fontSize: 10.5, color: 'var(--text-secondary)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                    {entry.url}
                  </span>
                </button>
              ))
            )}
          </div>
        )}
      </div>

      <EdgeResizeOverlay
        frame={activeFrame}
        minSize={MIN_BROWSER_EXPANDED_SIZE}
        usableSize={usableSize}
        onResizePreview={(next) => setLiveFrame(next)}
        onResizeCommit={(final) => {
          pendingCommitRef.current = final;
          setLiveFrame(final);
          void mutate({ type: 'updateCard', cardId: card.id, patch: { browserExpandedFrame: final } }).finally(() => {
            pendingCommitRef.current = null;
            setLiveFrame(null);
          });
        }}
      />
    </div>
  );
};

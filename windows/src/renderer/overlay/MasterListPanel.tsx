// Virtualized (@tanstack/react-virtual) movable & 8-edge-resizable Master List Panel.
// Handles 3,000+ cards smoothly at 60 FPS with 3-tier search, Profile switcher, +New, and Settings.

import React, { useEffect, useMemo, useRef, useState } from 'react';
import { useVirtualizer } from '@tanstack/react-virtual';
import { resolveCardColors } from '../../shared/colorPalette';
import {
  adaptedMasterListFrame,
  clampedSnappedOrigin,
} from '../../shared/geometryAdapter';
import { SEARCH_TIER_LABEL, searchIndexedCards } from '../../shared/searchEngine';
import { CARD_TYPE_META, MIN_MASTER_LIST_SIZE, StoredRect } from '../../shared/types';
import { IconGlyph } from '../components/IconGlyph';
import { PlatformBrandBadge } from '../components/InstantTooltip';
import { SummonLogoKeyMark } from '../components/SummonBrandMark';
import { useCanvasStore } from '../store/useCanvasStore';
import { useResolvedTheme } from '../theme/ThemeProvider';
import { EdgeResizeOverlay } from './EdgeResizeOverlay';

export const MasterListPanel: React.FC = () => {
  const profiles = useCanvasStore((s) => s.profiles);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const searchIndex = useCanvasStore((s) => s.searchIndex);
  const usableSize = useCanvasStore((s) => s.usableSize);
  const highContrast = useCanvasStore((s) => s.highContrast);
  const terminalStates = useCanvasStore((s) => s.terminalStatesByCardId);
  const browserStates = useCanvasStore((s) => s.browserStatesByCardId);
  const aiBadges = useCanvasStore((s) => s.aiBadgeByCardId);
  const cardOverrides = useCanvasStore((s) => s.local.cardLocalOverrides);
  const syncStatus = useCanvasStore((s) => s.syncStatus);
  const themePopoverOpen = useCanvasStore((s) => s.themePopoverOpen);
  const resolvedTheme = useResolvedTheme();

  const isFocusedSurface = useCanvasStore((s) => s.focusedSurface.kind === 'masterList');
  const focusSurface = useCanvasStore((s) => s.focusSurface);
  const mutate = useCanvasStore((s) => s.mutate);
  const openCardEditor = useCanvasStore((s) => s.openCardEditor);
  const setCardTypePickerOpen = useCanvasStore((s) => s.setCardTypePickerOpen);
  const createZone = useCanvasStore((s) => s.createZone);
  const setProfileModalOpen = useCanvasStore((s) => s.setProfileModalOpen);
  const setThemePopoverOpen = useCanvasStore((s) => s.setThemePopoverOpen);
  const setTrashModalOpen = useCanvasStore((s) => s.setTrashModalOpen);
  const setActiveSnapGuide = useCanvasStore((s) => s.setActiveSnapGuide);
  const setHighlightedCardId = useCanvasStore((s) => s.setHighlightedCardId);

  const activeProfile = profiles.find((p) => p.id === activeProfileId);
  const [query, setQuery] = useState('');
  const [liveFrame, setLiveFrame] = useState<StoredRect | null>(null);

  const scrollRef = useRef<HTMLDivElement | null>(null);
  const scrollSaveTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const dragRef = useRef<{
    startX: number;
    startY: number;
    originX: number;
    originY: number;
    latest: StoredRect;
  } | null>(null);

  const results = useMemo(
    () => searchIndexedCards(query, activeProfileId, searchIndex, null),
    [query, activeProfileId, searchIndex]
  );

  const virtualizer = useVirtualizer({
    count: results.length,
    getScrollElement: () => scrollRef.current,
    estimateSize: () => 52,
    overscan: 8,
  });

  // Restore saved scroll offset, reset search filter, and clear pending scroll-save debounce on profile switch
  useEffect(() => {
    setQuery('');
    if (scrollSaveTimerRef.current) {
      clearTimeout(scrollSaveTimerRef.current);
      scrollSaveTimerRef.current = null;
    }
    if (scrollRef.current && activeProfile) {
      scrollRef.current.scrollTop = activeProfile.masterListScrollOffset || 0;
    }
    return () => {
      if (scrollSaveTimerRef.current) {
        clearTimeout(scrollSaveTimerRef.current);
        scrollSaveTimerRef.current = null;
      }
    };
  }, [activeProfileId]);

  if (!activeProfile) return null;

  const adapted = adaptedMasterListFrame(activeProfile.masterListFrame, usableSize);
  const activeFrame = liveFrame ?? adapted;

  const beginDrag = (e: React.PointerEvent<HTMLDivElement>) => {
    if (e.button !== 0 || (e.target as HTMLElement).closest('button, select, input')) return;
    e.stopPropagation();
    e.currentTarget.setPointerCapture(e.pointerId);
    dragRef.current = {
      startX: e.clientX,
      startY: e.clientY,
      originX: activeFrame.x,
      originY: activeFrame.y,
      latest: { ...activeFrame },
    };
  };

  const moveDrag = (e: React.PointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag) return;
    const isShift = useCanvasStore.getState().shiftHeld || e.shiftKey;
    const raw = {
      x: drag.originX + (e.clientX - drag.startX),
      y: drag.originY + (e.clientY - drag.startY),
    };
    const clamped = clampedSnappedOrigin(
      raw,
      { width: activeFrame.width, height: activeFrame.height },
      usableSize,
      isShift
    );
    const next: StoredRect = { ...activeFrame, x: clamped.x, y: clamped.y };
    drag.latest = next;
    setLiveFrame(next);
    setActiveSnapGuide(isShift ? { x: next.x, y: next.y } : null);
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
    setLiveFrame(null);
    if (drag.latest.x !== drag.originX || drag.latest.y !== drag.originY) {
      void mutate({
        type: 'updateProfileMasterListFrame',
        profileId: activeProfile.id,
        frame: drag.latest,
      });
    }
  };

  const cancelDrag = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!dragRef.current) return;
    dragRef.current = null;
    setActiveSnapGuide(null);
    try {
      e.currentTarget.releasePointerCapture(e.pointerId);
    } catch {
      // Ignore
    }
    setLiveFrame(null);
  };

  return (
    <div
      className={`summon-panel${highContrast ? ' high-contrast' : ''}`}
      style={{
        position: 'absolute',
        left: 0,
        top: 0,
        transform: `translate3d(${activeFrame.x}px, ${activeFrame.y}px, 0)`,
        width: activeFrame.width,
        height: activeFrame.height,
        zIndex: 320,
        display: 'flex',
        flexDirection: 'column',
        overflow: 'hidden',
        outline: isFocusedSurface ? '1.5px solid var(--accent)' : undefined,
      }}
      onPointerDown={(e) => {
        e.stopPropagation();
        focusSurface({ kind: 'masterList' });
      }}
    >
      {/* Draggable Header Bar */}
      <div
        style={{
          padding: '10px 10px 8px',
          background: 'var(--bg-header)',
          borderBottom: '1px solid var(--border)',
          display: 'flex',
          flexDirection: 'column',
          gap: 8,
          cursor: 'grab',
          flexShrink: 0,
        }}
        onPointerDown={beginDrag}
        onPointerMove={moveDrag}
        onPointerUp={endDrag}
        onPointerCancel={cancelDrag}
      >
        <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
          <SummonLogoKeyMark size={22} />
          <select
            aria-label="Active Profile"
            value={activeProfileId}
            onChange={(e) => void mutate({ type: 'switchProfile', profileId: e.target.value })}
            className="summon-input"
            style={{ flex: 1, padding: '4px 8px', fontWeight: 600, fontSize: 12.5, cursor: 'pointer' }}
          >
            {profiles.map((p) => (
              <option key={p.id} value={p.id}>
                {p.name}
              </option>
            ))}
          </select>

          <button
            type="button"
            className="summon-icon-btn"
            title="Manage Profiles, Export & Import"
            onClick={() => setProfileModalOpen(true)}
          >
            <IconGlyph lucideName="Folder" size={15} />
          </button>

          <button
            type="button"
            className="summon-icon-btn"
            title="Quick Theme Studio"
            onClick={() => setThemePopoverOpen(!themePopoverOpen)}
            style={themePopoverOpen ? { background: 'var(--bg-subtle)', color: 'var(--accent)' } : undefined}
          >
            <IconGlyph lucideName="Palette" size={15} />
          </button>

          <button
            type="button"
            className="summon-icon-btn"
            title="Workspace History & 30-Day Trash"
            onClick={() => setTrashModalOpen(true)}
          >
            <IconGlyph lucideName="Trash2" size={14} />
          </button>

          <button
            type="button"
            className="summon-btn"
            title="Create new Spatial Zone"
            onClick={() => void createZone()}
            style={{ padding: '4px 8px', fontSize: 12 }}
          >
            + Zone
          </button>

          <button
            type="button"
            className="summon-btn primary"
            title="Create new card"
            onClick={() => setCardTypePickerOpen(true)}
            style={{ padding: '4px 9px', fontSize: 12 }}
          >
            <IconGlyph lucideName="Plus" size={14} />
            New
          </button>

          <button
            type="button"
            className="summon-icon-btn"
            title={
              syncStatus && syncStatus.accountState !== 'signedOut'
                ? `Settings · ${syncStatus.syncLine}`
                : 'Open Settings'
            }
            onClick={() => void window.summon.openSettings()}
            style={{ position: 'relative' }}
          >
            <IconGlyph lucideName="Settings" size={15} />
            {syncStatus && syncStatus.accountState !== 'signedOut' && (
              <span
                aria-hidden="true"
                style={{
                  position: 'absolute',
                  right: 3,
                  bottom: 3,
                  width: 6,
                  height: 6,
                  borderRadius: '50%',
                  background:
                    syncStatus.errorMessage || syncStatus.accountState === 'verificationPending'
                      ? '#f59e0b'
                      : syncStatus.accountState === 'syncPausedBasic'
                        ? '#94a3b8'
                        : '#22c55e',
                }}
              />
            )}
          </button>
        </div>

        <div style={{ position: 'relative', display: 'flex', alignItems: 'center' }}>
          <input
            className="summon-input"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Escape') {
                e.preventDefault();
                e.stopPropagation();
                if (query) setQuery('');
                else e.currentTarget.blur();
              }
            }}
            placeholder={`Search ${searchIndex.length} ${searchIndex.length === 1 ? 'card' : 'cards'}…`}
            style={{ padding: '5px 26px 5px 9px', fontSize: 12 }}
          />
          {query && (
            <button
              type="button"
              className="summon-icon-btn"
              onClick={() => setQuery('')}
              aria-label="Clear search"
              style={{ position: 'absolute', right: 2, width: 22, height: 22 }}
            >
              <IconGlyph lucideName="X" size={13} />
            </button>
          )}
        </div>
      </div>

      {/* Virtualized Card List */}
      <div
        ref={scrollRef}
        style={{ flex: 1, overflowY: 'auto', padding: '6px 6px' }}
        onScroll={(e) => {
          const top = Math.round(e.currentTarget.scrollTop);
          const profileId = activeProfile.id;
          if (scrollSaveTimerRef.current) clearTimeout(scrollSaveTimerRef.current);
          scrollSaveTimerRef.current = setTimeout(() => {
            scrollSaveTimerRef.current = null;
            void mutate({
              type: 'updateProfileMasterListScroll',
              profileId,
              scrollOffset: top,
            });
          }, 300);
        }}
      >
        {results.length === 0 ? (
          <div
            style={{
              padding: '28px 12px',
              textAlign: 'center',
              color: 'var(--text-secondary)',
              fontSize: 12,
              display: 'flex',
              flexDirection: 'column',
              alignItems: 'center',
              gap: 10,
            }}
          >
            <div>{query ? 'No matching cards found.' : 'This profile has no cards yet.'}</div>
            {!query && (
              <button
                type="button"
                className="summon-btn primary"
                onClick={() => setCardTypePickerOpen(true)}
              >
                Create your first card
              </button>
            )}
          </div>
        ) : (
          <div style={{ height: virtualizer.getTotalSize(), position: 'relative', width: '100%' }}>
            {virtualizer.getVirtualItems().map((vItem) => {
              const res = results[vItem.index];
              const card = res.card;
              const aiBadge = aiBadges[card.id];
              const isPinned = Boolean(cardOverrides[card.id]?.pinnedState?.isPinned);
              const isLive =
                (card.cardType === 'terminal' && Boolean(terminalStates[card.id]?.running)) ||
                (card.cardType === 'browser' && Boolean(browserStates[card.id]?.isAlive)) ||
                aiBadge === 'running' ||
                aiBadge === 'needsInput';

              return (
                <div
                  key={card.id}
                  style={{
                    position: 'absolute',
                    top: 0,
                    left: 0,
                    width: '100%',
                    height: vItem.size,
                    transform: `translateY(${vItem.start}px)`,
                    padding: '2px 0',
                  }}
                >
                  <div
                    role="button"
                    tabIndex={0}
                    onClick={() => {
                      if (card.isDedicatedVisible) {
                        void mutate({ type: 'bringCardToFront', cardId: card.id });
                        setHighlightedCardId(card.id);
                      }
                      focusSurface({ kind: 'card', cardId: card.id });
                    }}
                    onKeyDown={(e) => {
                      if (e.key === 'Enter' || e.key === ' ') {
                        e.preventDefault();
                        if (card.isDedicatedVisible) {
                          void mutate({ type: 'bringCardToFront', cardId: card.id });
                          setHighlightedCardId(card.id);
                        }
                        focusSurface({ kind: 'card', cardId: card.id });
                      }
                    }}
                    onMouseEnter={() => setHighlightedCardId(card.id)}
                    onMouseLeave={() => setHighlightedCardId(null)}
                    style={{
                      height: '100%',
                      padding: '0 8px',
                      borderRadius: 9,
                      border: '1px solid transparent',
                      background: 'var(--bg-subtle)',
                      display: 'flex',
                      alignItems: 'center',
                      gap: 8,
                      cursor: 'pointer',
                    }}
                  >
                    <div
                      style={{
                        width: 22,
                        height: 22,
                        borderRadius: 6,
                        background: resolveCardColors(card, resolvedTheme.isDark, {
                          lightBg: resolvedTheme.theme.light.panelSurfaceHex,
                          lightFg: resolvedTheme.theme.light.textPrimaryHex,
                          darkBg: resolvedTheme.theme.dark.panelSurfaceHex,
                          darkFg: resolvedTheme.theme.dark.textPrimaryHex,
                        }).backgroundHex,
                        color: resolveCardColors(card, resolvedTheme.isDark, {
                          lightBg: resolvedTheme.theme.light.panelSurfaceHex,
                          lightFg: resolvedTheme.theme.light.textPrimaryHex,
                          darkBg: resolvedTheme.theme.dark.panelSurfaceHex,
                          darkFg: resolvedTheme.theme.dark.textPrimaryHex,
                        }).foregroundHex,
                        border: '1px solid var(--border)',
                        display: 'flex',
                        alignItems: 'center',
                        justifyContent: 'center',
                        flexShrink: 0,
                      }}
                    >
                      {isLive ? (
                        <span className="live-status-dot" />
                      ) : card.cardType === 'ai_task' || card.cardType === 'ai_chat' ? (
                        <PlatformBrandBadge
                          providerId={(card.typePayload as { providerId?: string } | null)?.providerId}
                          size={14}
                        />
                      ) : (
                        <IconGlyph
                          symbolName={card.labelMode === 'icon' ? card.symbolName : CARD_TYPE_META[card.cardType].badgeIconName}
                          fallbackCardType={card.cardType}
                          size={12}
                        />
                      )}
                    </div>

                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div
                        style={{
                          fontWeight: 600,
                          fontSize: 12.5,
                          display: 'flex',
                          alignItems: 'center',
                          gap: 6,
                        }}
                      >
                        <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                          {card.title || CARD_TYPE_META[card.cardType].displayName}
                        </span>
                        {aiBadge === 'running' && (
                          <span style={{ fontSize: 10, color: 'var(--accent)', flexShrink: 0 }}>Running</span>
                        )}
                        {aiBadge === 'needsInput' && (
                          <span style={{ fontSize: 10, color: '#f59e0b', flexShrink: 0 }}>Needs input</span>
                        )}
                        {aiBadge === 'completed' && (
                          <span style={{ fontSize: 10, color: '#22c55e', flexShrink: 0 }}>✓ Ready</span>
                        )}
                      </div>
                      <div
                        style={{
                          fontSize: 11,
                          color: 'var(--text-secondary)',
                          overflow: 'hidden',
                          textOverflow: 'ellipsis',
                          whiteSpace: 'nowrap',
                        }}
                      >
                        {res.matchedExcerpt
                          ? `${res.tier ? `${SEARCH_TIER_LABEL[res.tier]}: ` : ''}${res.matchedExcerpt.text}`
                          : card.cardDescription || CARD_TYPE_META[card.cardType].displayName}
                      </div>
                    </div>

                    <button
                      type="button"
                      className="summon-icon-btn"
                      title={isPinned ? 'Unpin floating card' : 'Pin floating card'}
                      style={{ color: isPinned ? 'var(--accent)' : undefined }}
                      onClick={(e) => {
                        e.stopPropagation();
                        void window.summon.pinToggle(card.id);
                      }}
                    >
                      <IconGlyph lucideName={isPinned ? 'PinOff' : 'Pin'} size={13} />
                    </button>

                    <button
                      type="button"
                      className="summon-icon-btn"
                      title={card.isDedicatedVisible ? 'Hide from canvas' : 'Show on canvas'}
                      onClick={(e) => {
                        e.stopPropagation();
                        void mutate({ type: 'toggleCardVisibility', cardId: card.id, usableSize });
                      }}
                    >
                      <IconGlyph lucideName={card.isDedicatedVisible ? 'Eye' : 'EyeOff'} size={14} />
                    </button>

                    <button
                      type="button"
                      className="summon-icon-btn"
                      title={`Edit “${card.title}”`}
                      onClick={(e) => {
                        e.stopPropagation();
                        openCardEditor(card.id);
                      }}
                    >
                      <IconGlyph lucideName="Pencil" size={13} />
                    </button>
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>

      <EdgeResizeOverlay
        frame={activeFrame}
        minSize={MIN_MASTER_LIST_SIZE}
        usableSize={usableSize}
        onResizePreview={(next) => setLiveFrame(next)}
        onResizeCommit={(final) => {
          setLiveFrame(null);
          void mutate({
            type: 'updateProfileMasterListFrame',
            profileId: activeProfile.id,
            frame: final,
          });
        }}
      />
    </div>
  );
};

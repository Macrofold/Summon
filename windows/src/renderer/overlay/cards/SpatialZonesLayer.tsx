// Layer 2.5 Dual-Shape Minimizable Spatial Zones (`EXP08b`, `EXP-W3-ZONE-DRAG`, `OQ-FLOW-03`, `OQ-FLOW-04`):
// Rendered strictly ABOVE ShiftGridCanvasLayer (z=50) and BELOW DedicatedCardsLayer (z=100).
// - Interior fill uses `pointerEvents: 'none'` so clicking empty interior dismisses Summon cleanly!
// - 120 Hz GPU-only drag via `activeZoneDrag` (0 SQLite/IPC writes during drag; single commit on pointerup).
// - Holding Alt while dragging moves ONLY the Zone frame without moving member cards.

import React, { useEffect, useMemo, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { hexToRgba } from '../../../shared/colorPalette';
import { clampedSnappedOrigin } from '../../../shared/geometryAdapter';
import { SpatialZone, SpatialZoneTint, StoredRect } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { InstantTooltip } from '../../components/InstantTooltip';
import { useCanvasStore } from '../../store/useCanvasStore';
import { useResolvedTheme } from '../../theme/ThemeProvider';
import { EdgeResizeOverlay } from '../EdgeResizeOverlay';

const EMPTY_MEMBER_IDS: string[] = [];

const ZONE_TINT_RGB: Record<SpatialZoneTint, string> = {
  neutral: '148, 163, 184',
  slate: '100, 116, 139',
  blue: '59, 130, 246',
  teal: '20, 184, 166',
  green: '34, 197, 94',
  amber: '245, 158, 11',
  rose: '244, 63, 94',
  violet: '139, 92, 246',
};

const ALL_TINTS: SpatialZoneTint[] = ['neutral', 'slate', 'blue', 'teal', 'green', 'amber', 'rose', 'violet'];
const MIN_EXPANDED_ZONE = { width: 180, height: 120 };
const MIN_COLLAPSED_ZONE = { width: 150, height: 44 };

const SpatialZoneItem: React.FC<{ zone: SpatialZone }> = React.memo(({ zone }) => {
  const usableSize = useCanvasStore((s) => s.usableSize);
  // Precomputed O(1) membership avoids subscribing every zone to `cardsById` on unrelated card edits
  const memberIds = useCanvasStore((s) => s.zoneMemberCardIdsByZoneId[zone.id] ?? EMPTY_MEMBER_IDS);
  // Primitive selectors prevent dragging Zone A from re-rendering sibling Zone B at 120 Hz
  const dragDx = useCanvasStore((s) => (s.activeZoneDrag?.zoneId === zone.id ? s.activeZoneDrag.delta.x : 0));
  const dragDy = useCanvasStore((s) => (s.activeZoneDrag?.zoneId === zone.id ? s.activeZoneDrag.delta.y : 0));
  const setActiveZoneDrag = useCanvasStore((s) => s.setActiveZoneDrag);
  const commitZoneDrag = useCanvasStore((s) => s.commitZoneDrag);
  const toggleZoneMinimized = useCanvasStore((s) => s.toggleZoneMinimized);
  const mutate = useCanvasStore((s) => s.mutate);
  const setActiveSnapGuide = useCanvasStore((s) => s.setActiveSnapGuide);
  const shouldStartInlineRename = useCanvasStore((s) => s.pendingInlineRenameZoneId === zone.id);
  const clearPendingInlineRenameZone = useCanvasStore((s) => s.clearPendingInlineRenameZone);
  // Single primitive aggregate-status selector scoped to this zone's members avoids
  // re-rendering unrelated zones on every terminal/browser/AI tick across the workspace.
  const aggregateStatus = useCanvasStore((s): 'idle' | 'running' | 'needsInput' => {
    const ids = zone.isMinimized
      ? zone.minimizedCardIds
      : (s.zoneMemberCardIdsByZoneId[zone.id] ?? EMPTY_MEMBER_IDS);
    let hasRunning = false;
    for (const cid of ids) {
      const badge = s.aiBadgeByCardId[cid];
      if (badge === 'needsInput') return 'needsInput';
      if (
        badge === 'running' ||
        s.terminalStatesByCardId[cid]?.running ||
        s.browserStatesByCardId[cid]?.isAlive
      ) {
        hasRunning = true;
      }
    }
    return hasRunning ? 'running' : 'idle';
  });
  const glowHex = useCanvasStore((s) => {
    const owner = s.profiles.find((p) => p.id === zone.profileId) ?? s.profiles.find((p) => p.id === s.activeProfileId);
    return owner?.themeSettings?.runningGlowColorHex ?? s.settings.runningGlowColorHex;
  });

  const [liveResizeFrame, setLiveResizeFrame] = useState<StoredRect | null>(null);
  const pendingResizeRef = useRef<StoredRect | null>(null);
  const [editingTitle, setEditingTitle] = useState(false);
  const [draftTitle, setDraftTitle] = useState(zone.title);

  useEffect(() => {
    if (shouldStartInlineRename) {
      clearPendingInlineRenameZone(zone.id);
      setDraftTitle(zone.title);
      setEditingTitle(true);
    }
  }, [clearPendingInlineRenameZone, shouldStartInlineRename, zone.id, zone.title]);
  const [tintMenuAnchor, setTintMenuAnchor] = useState<{ left: number; top: number } | null>(null);
  const menuRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    if (!tintMenuAnchor) return;
    const onPointerDown = (e: PointerEvent) => {
      if (menuRef.current && !menuRef.current.contains(e.target as Node)) {
        setTintMenuAnchor(null);
      }
    };
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        setTintMenuAnchor(null);
      }
    };
    window.addEventListener('pointerdown', onPointerDown, true);
    window.addEventListener('keydown', onKeyDown, true);
    return () => {
      window.removeEventListener('pointerdown', onPointerDown, true);
      window.removeEventListener('keydown', onKeyDown, true);
    };
  }, [tintMenuAnchor]);

  const dragRef = useRef<{
    startX: number;
    startY: number;
    memberIds: string[];
    memberIdSet: ReadonlySet<string>;
    dx: number;
    dy: number;
  } | null>(null);

  const stored = zone.isMinimized ? zone.collapsedFrame : zone.expandedFrame;
  const minSize = zone.isMinimized ? MIN_COLLAPSED_ZONE : MIN_EXPANDED_ZONE;
  const baseFrame: StoredRect = {
    x: Math.min(Math.max(8, stored.x), Math.max(8, usableSize.width - Math.max(minSize.width, stored.width) - 8)),
    y: Math.min(Math.max(8, stored.y), Math.max(8, usableSize.height - Math.max(minSize.height, stored.height) - 8)),
    width: Math.min(Math.max(minSize.width, stored.width), Math.max(minSize.width, usableSize.width - 16)),
    height: Math.min(Math.max(minSize.height, stored.height), Math.max(minSize.height, usableSize.height - 16)),
  };

  useEffect(() => {
    const pending = pendingResizeRef.current;
    if (!pending) return;
    if (
      Math.abs(baseFrame.x - pending.x) < 1 &&
      Math.abs(baseFrame.y - pending.y) < 1 &&
      Math.abs(baseFrame.width - pending.width) < 1 &&
      Math.abs(baseFrame.height - pending.height) < 1
    ) {
      pendingResizeRef.current = null;
      setLiveResizeFrame(null);
    }
  }, [baseFrame.x, baseFrame.y, baseFrame.width, baseFrame.height]);

  const frame = liveResizeFrame ?? baseFrame;
  const rgb = ZONE_TINT_RGB[zone.tint] ?? ZONE_TINT_RGB.neutral;

  const onHeaderPointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    if (e.button !== 0) return;
    if ((e.target as HTMLElement).closest('button, input')) return;
    e.stopPropagation();
    e.currentTarget.setPointerCapture(e.pointerId);
    const frameOnly = e.altKey;
    const members = frameOnly || zone.isMinimized ? [] : memberIds;
    dragRef.current = {
      startX: e.clientX,
      startY: e.clientY,
      memberIds: members,
      memberIdSet: new Set(members),
      dx: 0,
      dy: 0,
    };
  };

  const onHeaderPointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag) return;
    const shouldSnap = !(e.shiftKey || useCanvasStore.getState().shiftHeld);
    const rawOrigin = {
      x: baseFrame.x + (e.clientX - drag.startX),
      y: baseFrame.y + (e.clientY - drag.startY),
    };
    const snapped = clampedSnappedOrigin(
      rawOrigin,
      { width: baseFrame.width, height: baseFrame.height },
      usableSize,
      shouldSnap
    );
    const dx = snapped.x - baseFrame.x;
    const dy = snapped.y - baseFrame.y;
    drag.dx = dx;
    drag.dy = dy;
    setActiveSnapGuide(shouldSnap ? { x: snapped.x, y: snapped.y } : null);
    setActiveZoneDrag({
      zoneId: zone.id,
      memberCardIds: drag.memberIds,
      memberCardIdSet: drag.memberIdSet,
      delta: { x: dx, y: dy },
    });
  };

  const onHeaderPointerUp = (e: React.PointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag) return;
    dragRef.current = null;
    setActiveSnapGuide(null);
    try {
      e.currentTarget.releasePointerCapture(e.pointerId);
    } catch {
      // ignore
    }
    if (Math.abs(drag.dx) > 1 || Math.abs(drag.dy) > 1) {
      void commitZoneDrag(zone.id, { x: drag.dx, y: drag.dy }, drag.memberIds);
    } else {
      setActiveZoneDrag(null);
    }
  };

  const onHeaderPointerCancel = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!dragRef.current) return;
    dragRef.current = null;
    setActiveSnapGuide(null);
    try {
      e.currentTarget.releasePointerCapture(e.pointerId);
    } catch {
      // ignore
    }
    setActiveZoneDrag(null);
  };

  const isZoneFocused = useCanvasStore(
    (s) => s.focusedSurface.kind === 'zone' && s.focusedSurface.zoneId === zone.id
  );
  const reduceTransparency = useCanvasStore((s) => s.reduceTransparency);
  const focusSurface = useCanvasStore((s) => s.focusSurface);
  const resolvedTheme = useResolvedTheme();
  const isCleanFlat = resolvedTheme.effectiveMaterialStyle === 'cleanFlat';
  const [titleHovered, setTitleHovered] = useState(false);

  const surfaceOpacity = isCleanFlat
    ? zone.isMinimized
      ? 0.96
      : resolvedTheme.isDark
        ? 0.56
        : 0.72
    : reduceTransparency
      ? 0.94
      : resolvedTheme.isDark
        ? 0.18
        : 0.22;
  const tintOverlayOpacity = zone.isMinimized
    ? resolvedTheme.isDark
      ? 0.14
      : 0.08
    : resolvedTheme.isDark
      ? 0.08
      : 0.05;
  const useFrostedBlur = !isCleanFlat && !reduceTransparency;

  return (
    <div
      tabIndex={-1}
      style={{
        position: 'fixed',
        left: 0,
        top: 0,
        transform: `translate3d(${frame.x + dragDx}px, ${frame.y + dragDy}px, 0)`,
        width: frame.width,
        height: frame.height,
        zIndex: Math.max(0, zone.zIndex),
        pointerEvents: 'auto',
        outline: 'none',
        cursor: 'grab',
      }}
      onPointerDown={(e) => {
        e.currentTarget.focus();
        focusSurface({ kind: 'zone', zoneId: zone.id });
        onHeaderPointerDown(e);
      }}
      onPointerMove={onHeaderPointerMove}
      onPointerUp={onHeaderPointerUp}
      onPointerCancel={onHeaderPointerCancel}
    >
      {/* Clean Lumen flat hairline frame OR translucent frosted blurred surface for glass themes */}
      <div
        style={{
          position: 'absolute',
          inset: 0,
          borderRadius: zone.isMinimized ? 'var(--radius-card, 10px)' : 'var(--radius-panel, 12px)',
          background: isCleanFlat
            ? `linear-gradient(0deg, rgba(${rgb}, ${tintOverlayOpacity}), rgba(${rgb}, ${tintOverlayOpacity})), ${hexToRgba(resolvedTheme.palette.panelSurfaceHex, surfaceOpacity)}`
            : resolvedTheme.isDark
              ? `linear-gradient(180deg, rgba(255,255,255,0.06) 0%, transparent 28%), rgba(${rgb}, 0.16)`
              : `linear-gradient(180deg, rgba(255,255,255,0.28) 0%, transparent 28%), rgba(${rgb}, 0.14)`,
          backdropFilter: useFrostedBlur ? 'blur(22px) saturate(1.25)' : 'none',
          WebkitBackdropFilter: useFrostedBlur ? 'blur(22px) saturate(1.25)' : 'none',
          border: isZoneFocused
            ? '1.5px dashed var(--icon-accent, var(--accent))'
            : isCleanFlat && zone.tint === 'neutral'
              ? '1px solid var(--border)'
              : `1px solid rgba(${rgb}, ${resolvedTheme.isDark ? 0.42 : 0.34})`,
          boxShadow: isZoneFocused
            ? '0 20px 46px rgba(0,0,0,0.34), 0 4px 12px rgba(0,0,0,0.18)'
            : aggregateStatus !== 'idle'
              ? `0 0 0 1.5px ${aggregateStatus === 'needsInput' ? '#f59e0b' : glowHex}`
              : isCleanFlat
                ? '0 4px 14px rgba(14,15,18,0.08)'
                : '0 6px 20px rgba(0,0,0,0.16), inset 0 1px 0 rgba(255,255,255,0.14)',
          pointerEvents: 'none',
        }}
      />

      {/* Seamless Floating Title Strip (no header bar fill!) */}
      <div
        style={{
          position: 'relative',
          height: zone.isMinimized ? '100%' : 30,
          display: 'flex',
          alignItems: 'center',
          gap: 6,
          padding: '4px 12px 0',
          background: 'transparent',
          pointerEvents: 'auto',
          cursor: 'grab',
          userSelect: 'none',
          color: 'var(--text-primary)',
        }}
      >
        {aggregateStatus !== 'idle' && (
          <span
            style={{
              width: 7,
              height: 7,
              borderRadius: '50%',
              background: aggregateStatus === 'needsInput' ? '#f59e0b' : glowHex,
              flexShrink: 0,
            }}
          />
        )}

        {editingTitle ? (
          <input
            type="text"
            value={draftTitle}
            autoFocus
            onChange={(e) => setDraftTitle(e.target.value)}
            onBlur={() => {
              setEditingTitle(false);
              void mutate({ type: 'upsertZone', zone: { ...zone, title: draftTitle.trim() || zone.title || 'Zone' } });
            }}
            onKeyDown={(e) => {
              if (e.key === 'Enter') {
                e.stopPropagation();
                setEditingTitle(false);
                void mutate({ type: 'upsertZone', zone: { ...zone, title: draftTitle.trim() || zone.title || 'Zone' } });
              } else if (e.key === 'Escape') {
                e.stopPropagation();
                setDraftTitle(zone.title);
                setEditingTitle(false);
              }
            }}
            style={{
              fontSize: 11.5,
              fontWeight: 600,
              width: Math.max(76, Math.min(200, frame.width - 110)),
              background: 'var(--bg-input)',
              color: 'var(--text-primary)',
              border: '1px solid var(--border)',
              borderRadius: 4,
              padding: '1px 4px',
            }}
          />
        ) : (
          <div
            onMouseEnter={() => setTitleHovered(true)}
            onMouseLeave={() => setTitleHovered(false)}
            onDoubleClick={() => {
              setDraftTitle(zone.title);
              setEditingTitle(true);
            }}
            style={{
              display: 'inline-flex',
              alignItems: 'center',
              gap: 4,
              minWidth: 0,
            }}
          >
            <span
              style={{
                fontSize: 11.5,
                fontWeight: 600,
                overflow: 'hidden',
                textOverflow: 'ellipsis',
                whiteSpace: 'nowrap',
              }}
            >
              {zone.title}
            </span>
            {titleHovered && (
              <InstantTooltip label="Rename zone">
                <button
                  type="button"
                  className="summon-icon-btn"
                  onClick={(e) => {
                    e.stopPropagation();
                    setDraftTitle(zone.title);
                    setEditingTitle(true);
                  }}
                  style={{ width: 18, height: 18, padding: 0 }}
                >
                  <IconGlyph lucideName="Pencil" size={10} />
                </button>
              </InstantTooltip>
            )}
          </div>
        )}

        <span style={{ fontSize: 10.5, opacity: 0.7 }}>· {memberIds.length}</span>
        <div style={{ flex: 1 }} />

        {!zone.isMinimized && (
          <div style={{ position: 'relative' }}>
            <button
              type="button"
              className="summon-icon-btn"
              title="Zone tint & options"
              onClick={(e) => {
                if (tintMenuAnchor) {
                  setTintMenuAnchor(null);
                  return;
                }
                const rect = e.currentTarget.getBoundingClientRect();
                setTintMenuAnchor({
                  left: Math.max(8, Math.min(rect.right - 168, window.innerWidth - 176)),
                  top: Math.max(8, Math.min(rect.bottom + 4, window.innerHeight - 130)),
                });
              }}
              style={{ padding: '1px 4px' }}
            >
              <IconGlyph lucideName="MoreHorizontal" size={12} />
            </button>
            {tintMenuAnchor &&
              createPortal(
                <div
                  ref={menuRef}
                  className="summon-panel"
                  style={{
                    position: 'fixed',
                    left: tintMenuAnchor.left,
                    top: tintMenuAnchor.top,
                    zIndex: 985,
                    padding: 8,
                    width: 168,
                    display: 'flex',
                    flexDirection: 'column',
                    gap: 6,
                    pointerEvents: 'auto',
                  }}
                  onPointerDown={(e) => e.stopPropagation()}
                >
                  <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5 }}>
                    {ALL_TINTS.map((t) => (
                      <button
                        key={t}
                        type="button"
                        title={t}
                        onClick={() => {
                          setTintMenuAnchor(null);
                          void mutate({ type: 'upsertZone', zone: { ...zone, tint: t } });
                        }}
                        style={{
                          width: 18,
                          height: 18,
                          borderRadius: '50%',
                          background: `rgb(${ZONE_TINT_RGB[t]})`,
                          border: zone.tint === t ? '2px solid white' : '1px solid rgba(0,0,0,0.2)',
                          cursor: 'pointer',
                        }}
                      />
                    ))}
                  </div>
                  <button
                    type="button"
                    className="summon-btn danger"
                    style={{ fontSize: 11, padding: '3px 6px' }}
                    onClick={() => {
                      setTintMenuAnchor(null);
                      void mutate({ type: 'deleteZone', zoneId: zone.id, deleteContainedCards: false });
                    }}
                  >
                    Delete Zone (Keep Cards)
                  </button>
                </div>,
                document.body
              )}
          </div>
        )}

        <button
          type="button"
          className="summon-icon-btn"
          title={zone.isMinimized ? 'Expand Spatial Zone' : 'Minimize Spatial Zone'}
          onClick={() => void toggleZoneMinimized(zone.id)}
          style={{ padding: '1px 4px' }}
        >
          <IconGlyph lucideName={zone.isMinimized ? 'Plus' : 'Minus'} size={12} />
        </button>
      </div>

      {/* 8-Edge Independent Resize Perimeter */}
      <EdgeResizeOverlay
        frame={frame}
        minSize={minSize}
        usableSize={usableSize}
        onResizePreview={(next) => setLiveResizeFrame(next)}
        onResizeCommit={(finalRect) => {
          pendingResizeRef.current = finalRect;
          setLiveResizeFrame(finalRect);
          const updated: SpatialZone = zone.isMinimized
            ? { ...zone, collapsedFrame: finalRect }
            : { ...zone, expandedFrame: finalRect };
          void mutate({ type: 'upsertZone', zone: updated });
        }}
      />
    </div>
  );
});

export const SpatialZonesLayer: React.FC = () => {
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const zonesById = useCanvasStore((s) => s.zonesById);

  const profileZones = useMemo(
    () =>
      Object.values(zonesById)
        .filter((z) => z.profileId === activeProfileId)
        .sort((a, b) => a.zIndex - b.zIndex),
    [zonesById, activeProfileId]
  );

  if (profileZones.length === 0) return null;
  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 75,
        isolation: 'isolate',
        pointerEvents: 'none',
      }}
    >
      {profileZones.map((zone) => (
        <SpatialZoneItem key={zone.id} zone={zone} />
      ))}
    </div>
  );
};

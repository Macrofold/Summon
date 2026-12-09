// Layer 2.5 Dual-Shape Minimizable Spatial Zones (`EXP08b`, `EXP-W3-ZONE-DRAG`, `OQ-FLOW-03`, `OQ-FLOW-04`):
// Rendered strictly ABOVE ShiftGridCanvasLayer (z=50) and BELOW DedicatedCardsLayer (z=100).
// - Frosted glass blur by default across all themes (including Lumen), configurable via the unified Zone Inspector.
// - 120 Hz GPU-only drag via `activeZoneDrag` (0 SQLite/IPC writes during drag; single commit on pointerup).
// - Holding Alt while dragging moves ONLY the Zone frame without moving member cards.

import React, { useEffect, useMemo, useRef, useState } from 'react';
import { hexToRgba } from '../../../shared/colorPalette';
import { clampedSnappedOrigin } from '../../../shared/geometryAdapter';
import { resolveZoneColorsForTheme, zoneHasCustomSurfaceColors } from '../../../shared/themes';
import { SpatialZone, SpatialZoneTint, StoredRect } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { InstantTooltip } from '../../components/InstantTooltip';
import { InlineEditableTitle } from '../../components/OverlayPrimitives';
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
  const openZoneEditor = useCanvasStore((s) => s.openZoneEditor);
  const bringZoneToFront = useCanvasStore((s) => s.bringZoneToFront);
  const mutate = useCanvasStore((s) => s.mutate);
  const setActiveSnapGuide = useCanvasStore((s) => s.setActiveSnapGuide);
  const shouldStartInlineRename = useCanvasStore((s) => s.pendingInlineRenameZoneId === zone.id);
  const clearPendingInlineRenameZone = useCanvasStore((s) => s.clearPendingInlineRenameZone);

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

  useEffect(() => {
    if (shouldStartInlineRename) {
      clearPendingInlineRenameZone(zone.id);
      setEditingTitle(true);
    }
  }, [clearPendingInlineRenameZone, shouldStartInlineRename, zone.id]);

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
    const shouldSnap = Boolean(e.shiftKey || useCanvasStore.getState().shiftHeld);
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

  // Frosted blur by default across ALL themes (including Lumen), unless explicitly set to `clean_flat`.
  const surfaceStyle = zone.surfaceStyle ?? 'frosted_blur';
  const usesFrostedSurface = surfaceStyle === 'frosted_blur';
  const useFrostedBlur = usesFrostedSurface && !reduceTransparency;
  const hasCustomColor = zoneHasCustomSurfaceColors(zone);
  const resolvedColors = resolveZoneColorsForTheme(zone, resolvedTheme);
  const baseBgHex = hasCustomColor ? resolvedColors.backgroundHex : resolvedTheme.palette.panelSurfaceHex;
  const primaryInk = hasCustomColor ? resolvedColors.foregroundHex : 'var(--text-primary)';

  const surfaceOpacity = !usesFrostedSurface
    ? zone.isMinimized
      ? 0.96
      : hasCustomColor
        ? resolvedTheme.isDark
          ? 0.78
          : 0.86
        : resolvedTheme.isDark
          ? 0.56
          : 0.72
    : reduceTransparency
      ? 0.94
      : hasCustomColor
        ? zone.isMinimized
          ? resolvedTheme.isDark
            ? 0.34
            : 0.38
          : resolvedTheme.isDark
            ? 0.14
            : 0.16
        : zone.isMinimized
          ? resolvedTheme.isDark
            ? 0.18
            : 0.22
          : resolvedTheme.isDark
            ? 0.05
            : 0.06;

  const tintOverlayOpacity =
    zone.tint === 'neutral'
      ? 0
      : hasCustomColor
        ? zone.isMinimized
          ? 0.06
          : 0.03
        : zone.isMinimized
          ? resolvedTheme.isDark
            ? 0.10
            : 0.07
          : resolvedTheme.isDark
            ? 0.05
            : 0.035;

  const backgroundLayers: string[] = [];
  if (useFrostedBlur) {
    backgroundLayers.push(
      resolvedTheme.isDark
        ? 'linear-gradient(180deg, rgba(255,255,255,0.04) 0%, transparent 32%)'
        : 'linear-gradient(180deg, rgba(255,255,255,0.10) 0%, transparent 32%)'
    );
  }
  if (tintOverlayOpacity > 0) {
    backgroundLayers.push(
      `linear-gradient(0deg, rgba(${rgb}, ${tintOverlayOpacity}), rgba(${rgb}, ${tintOverlayOpacity}))`
    );
  }
  backgroundLayers.push(hexToRgba(baseBgHex, surfaceOpacity));

  const trimmedDescription = (zone.zoneDescription ?? '').trim();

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
        void bringZoneToFront(zone.id);
        onHeaderPointerDown(e);
      }}
      onPointerMove={onHeaderPointerMove}
      onPointerUp={onHeaderPointerUp}
      onPointerCancel={onHeaderPointerCancel}
    >
      {/* Mostly-transparent subtle frosted glass (default across all themes) OR crisp flat surface */}
      <div
        style={{
          position: 'absolute',
          inset: 0,
          borderRadius: zone.isMinimized ? 'var(--radius-card, 10px)' : 'var(--radius-panel, 12px)',
          background: backgroundLayers.join(', '),
          backdropFilter: useFrostedBlur ? 'blur(3px) saturate(1.04)' : 'none',
          WebkitBackdropFilter: useFrostedBlur ? 'blur(3px) saturate(1.04)' : 'none',
          border: isZoneFocused
            ? '1.5px dashed var(--icon-accent, var(--accent))'
            : zone.tint === 'neutral' && !hasCustomColor
              ? usesFrostedSurface
                ? resolvedTheme.isDark
                  ? '1px solid rgba(255,255,255,0.18)'
                  : '1px solid rgba(14,15,18,0.12)'
                : '1px solid var(--border)'
              : `1px solid rgba(${rgb}, ${resolvedTheme.isDark ? 0.44 : 0.36})`,
          boxShadow: isZoneFocused
            ? '0 20px 46px rgba(0,0,0,0.34), 0 4px 12px rgba(0,0,0,0.18)'
            : aggregateStatus !== 'idle'
              ? `0 0 0 1.5px ${aggregateStatus === 'needsInput' ? '#f59e0b' : glowHex}`
              : useFrostedBlur
                ? '0 6px 20px rgba(0,0,0,0.16), inset 0 1px 0 rgba(255,255,255,0.16)'
                : '0 4px 14px rgba(14,15,18,0.08)',
          pointerEvents: 'none',
        }}
      />

      {/* Seamless Floating Title Strip */}
      <div
        onDoubleClick={(e) => {
          if (zone.isMinimized && !editingTitle && !(e.target as HTMLElement).closest('button, input')) {
            e.stopPropagation();
            void toggleZoneMinimized(zone.id);
          }
        }}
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
          color: primaryInk,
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

        <InlineEditableTitle
          title={zone.title}
          placeholder="Zone title"
          isEditing={editingTitle}
          onStartEditing={() => setEditingTitle(true)}
          onCancelEditing={() => setEditingTitle(false)}
          onCommit={(nextTitle) => {
            setEditingTitle(false);
            void mutate({ type: 'upsertZone', zone: { ...zone, title: nextTitle || 'Zone' } });
          }}
          inputWidth={Math.max(76, Math.min(200, frame.width - 120))}
          tooltipLabel={trimmedDescription || undefined}
          renameButtonTooltip="Rename zone"
          color={primaryInk}
        />

        <span style={{ fontSize: 10.5, opacity: 0.72, color: primaryInk }}>· {memberIds.length}</span>
        <div style={{ flex: 1 }} />

        <InstantTooltip label="Edit zone">
          <button
            type="button"
            className="summon-icon-btn"
            aria-label={`Edit ${zone.title || 'Zone'}`}
            onClick={(e) => {
              e.stopPropagation();
              openZoneEditor(zone.id);
            }}
            style={{ padding: '2px 4px', color: primaryInk }}
          >
            <IconGlyph lucideName="SlidersHorizontal" size={12} />
          </button>
        </InstantTooltip>

        <InstantTooltip label={zone.isMinimized ? 'Expand zone' : 'Minimize zone'}>
          <button
            type="button"
            className="summon-icon-btn"
            aria-label={zone.isMinimized ? `Expand ${zone.title || 'Zone'}` : `Minimize ${zone.title || 'Zone'}`}
            onClick={(e) => {
              e.stopPropagation();
              void toggleZoneMinimized(zone.id);
            }}
            style={{ padding: '2px 4px', color: primaryInk }}
          >
            <IconGlyph lucideName={zone.isMinimized ? 'Plus' : 'Minus'} size={12} />
          </button>
        </InstantTooltip>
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

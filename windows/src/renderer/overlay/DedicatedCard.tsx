// Dedicated floating Canvas Card with atomic per-card Zustand selector, 4px drag threshold,
// live 16-pt Shift snapping (even while stationary), 8-edge resize, label modes (text/icon/image),
// interactive mini-terminal, live running/browser status glow, and Alt+Click copy-without-auto-paste.

import React, { useEffect, useMemo, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { formatWindowsAIProviderName } from '../../shared/aiHelpers';
import { PRESET_THEME_DEFAULT, contrastingInkHex, hexToRgba, subtleBorderCss } from '../../shared/colorPalette';
import {
  buildElementSurfaceCss,
  getEffectiveCardBinding,
  resolveCardAppearance,
} from '../../shared/elementAppearance';
import {
  DRAG_THRESHOLD,
  adaptedCardFrame,
  clampedSnappedOrigin,
} from '../../shared/geometryAdapter';
import { parsePlaceholders } from '../../shared/placeholderEngine';
import {
  CLASSIC_THEMES,
  LUMEN_THEMES,
  STUDIO_CRAFT_THEMES,
  supportsPointerSheen,
} from '../../shared/themes';
import {
  AIChatPayload,
  AITaskPayload,
  CARD_TYPE_META,
  ContentSegment,
  LauncherPayload,
  MIN_CARD_SIZE,
  MacroPayload,
  StoredRect,
  cardDisplayTitle,
  resolveProfileThemeSettings,
  truncateGraphemes,
} from '../../shared/types';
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
  const isOverlayVisible = useCanvasStore((s) => s.isOverlayVisible);
  const highContrast = useCanvasStore((s) => s.highContrast);
  const reduceTransparency = useCanvasStore((s) => s.reduceTransparency);
  const customThemes = useCanvasStore((s) => s.settings.customThemes);
  const ownerProfileTheme = useCanvasStore((s) => {
    const ownerCard = s.cardsById[cardId];
    const ownerProfile =
      (ownerCard ? s.profiles.find((p) => p.id === ownerCard.profileId) : undefined) ??
      s.profiles.find((p) => p.id === s.activeProfileId) ??
      s.profiles[0];
    return ownerProfile?.themeSettings ?? null;
  });
  const portableSettingsFallback = useCanvasStore((s) => (ownerProfileTheme ? null : s.settings));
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
  // Narrow primitive selector: observes ONLY titles of cards referenced by THIS card so
  // unrelated card edits/drags never trigger 150-card re-render fan-out (and stays above early return).
  const referencedTitlesKey = useCanvasStore((s) => {
    const cur = s.cardsById[cardId];
    if (!cur) return '';
    if (cur.cardType === 'snippet') {
      let out = '';
      for (const seg of cur.segments) {
        if (seg.type === 'reference') {
          const target = s.cardsById[seg.reference.targetCardId];
          const title = target ? cardDisplayTitle(target) : '';
          out += `${seg.reference.targetCardId}\x1f${title}\x1e`;
        }
      }
      return out;
    }
    if (cur.cardType === 'ai_task') {
      const segs = (cur.typePayload as AITaskPayload | null)?.promptSegments ?? cur.segments;
      let out = '';
      for (const seg of segs) {
        if (seg.type === 'reference') {
          const target = s.cardsById[seg.reference.targetCardId];
          const title = target ? cardDisplayTitle(target) : '';
          out += `${seg.reference.targetCardId}\x1f${title}\x1e`;
        }
      }
      return out;
    }
    if (cur.cardType === 'macro') {
      const steps = (cur.typePayload as MacroPayload | null)?.steps ?? [];
      let out = '';
      for (const step of steps) {
        if (step.targetCardId) {
          const target = s.cardsById[step.targetCardId];
          const title = target ? cardDisplayTitle(target) : '';
          out += `${step.targetCardId}\x1f${title}\x1e`;
        }
      }
      return out;
    }
    return '';
  });
  const referencedTitleById = useMemo(() => {
    const map: Record<string, string> = {};
    if (!referencedTitlesKey) return map;
    for (const entry of referencedTitlesKey.split('\x1e')) {
      if (!entry) continue;
      const sep = entry.indexOf('\x1f');
      if (sep > 0) {
        const id = entry.slice(0, sep);
        const title = entry.slice(sep + 1);
        if (title) map[id] = title;
      }
    }
    return map;
  }, [referencedTitlesKey]);
  const snippetSummary = useMemo(() => {
    if (!card || card.cardType !== 'snippet') return { excerpt: '', tokens: [] as string[] };
    const textParts: string[] = [];
    const tokens: string[] = [];
    const seen = new Set<string>();
    const disablePh = Boolean((card.typePayload as { disablePlaceholders?: boolean } | null)?.disablePlaceholders);
    for (const seg of card.segments) {
      if (seg.type === 'text') {
        const clean = seg.text.replace(/\s+/g, ' ').trim();
        if (clean) textParts.push(clean);
        if (!disablePh && tokens.length < 5) {
          const parsed = parsePlaceholders(seg.text.slice(0, 400), false);
          for (const f of parsed.fields) {
            const tag = `{${f.displayLabel}}`;
            if (!seen.has(tag)) {
              seen.add(tag);
              tokens.push(tag);
            }
          }
        }
      } else if (seg.type === 'reference') {
        const title = referencedTitleById[seg.reference.targetCardId];
        if (title) {
          const tag = `@${truncateGraphemes(title, 18)}`;
          if (!seen.has(tag)) {
            seen.add(tag);
            tokens.unshift(tag);
          }
          textParts.push(tag);
        }
      }
    }
    return { excerpt: textParts.join(' '), tokens: tokens.slice(0, 4) };
  }, [card?.cardType, card?.segments, card?.typePayload, referencedTitleById]);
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
  const [isWellHovering, setIsWellHovering] = useState(false);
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
    activateMode: 'none' | 'primary' | 'editor';
    latestFrame: StoredRect;
  } | null>(null);

  const stopShiftSubscription = () => {
    if (shiftUnsubRef.current) {
      shiftUnsubRef.current();
      shiftUnsubRef.current = null;
    }
  };

  useEffect(() => stopShiftSubscription, []);

  // Clear ephemeral pointer/hover/menu artifacts whenever the overlay hides so reopening is spotless.
  useEffect(() => {
    if (isOverlayVisible) return;
    setIsCardHovering(false);
    setIsWellHovering(false);
    setTitleHovered(false);
    setContextMenu(null);
    if (dragRef.current) {
      dragRef.current = null;
      stopShiftSubscription();
      setActiveSnapGuide(null);
      setLiveFrame(null);
      cardElRef.current?.classList.remove('is-dragging');
    }
    if (cardElRef.current) {
      cardElRef.current.style.setProperty('--sheen-active', '0');
    }
  }, [isOverlayVisible, setActiveSnapGuide]);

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

  const showMiniTerminal = card.cardType === 'terminal' && card.showMiniTerminalOnCard && activeFrame.height >= 120;
  const showInlineScratchpad = card.cardType === 'scratchpad' && activeFrame.width >= 160 && activeFrame.height >= 100;
  const showInlineChecklist = card.cardType === 'checklist' && activeFrame.width >= 160 && activeFrame.height >= 100;
  const showInlineFileBoard = card.cardType === 'file_board' && activeFrame.width >= 170 && activeFrame.height >= 110;
  const showCompactHeaderTitle = showMiniTerminal || showInlineScratchpad || showInlineChecklist || showInlineFileBoard;
  const useLumenStructuredFace =
    !showCompactHeaderTitle &&
    (card.labelMode === 'text' || card.showTitleOnCard) &&
    activeFrame.width >= 164 &&
    activeFrame.height >= 96;

  const handlePointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    focusSurface({ kind: 'card', cardId: card.id });
    if (e.button !== 0) return;
    const target = e.target as HTMLElement;
    if (target.closest('button, input, textarea, [data-resize-edge], .summon-xterm-host')) {
      return;
    }
    e.stopPropagation();
    e.currentTarget.setPointerCapture(e.pointerId);

    // Structured & inline cards ONLY fire primary action when clicking inside their explicit preview well;
    // clicking card edges, header, or whitespace only focuses/selects or drags!
    const wellEl = target.closest('[data-card-action-well]') as HTMLElement | null;
    let activateMode: 'none' | 'primary' | 'editor' = 'none';
    if (wellEl) {
      activateMode = wellEl.dataset.cardActionWell === 'editor' ? 'editor' : 'primary';
    } else if (!useLumenStructuredFace && !showCompactHeaderTitle) {
      activateMode = 'primary';
    }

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
      activateMode,
      latestFrame: { ...adapted },
    };

    // Subscribe to Shift ONLY while actively dragging so pressing Shift never re-renders 150 idle cards!
    // Moves freely by default; holding Shift snaps to the 16-pt alignment grid.
    stopShiftSubscription();
    shiftUnsubRef.current = useCanvasStore.subscribe((state, prev) => {
      if (state.shiftHeld === prev.shiftHeld) return;
      const drag = dragRef.current;
      if (!drag || !drag.hasCrossedThreshold) return;
      const shouldSnap = state.shiftHeld;
      const rawOrigin = {
        x: drag.originX + (drag.lastX - drag.startX),
        y: drag.originY + (drag.lastY - drag.startY),
      };
      const clamped = clampedSnappedOrigin(rawOrigin, { width: drag.width, height: drag.height }, state.usableSize, shouldSnap);
      const next: StoredRect = { x: clamped.x, y: clamped.y, width: drag.width, height: drag.height };
      drag.latestFrame = next;
      if (cardElRef.current) {
        cardElRef.current.style.transform = `translate3d(${next.x}px, ${next.y}px, 0)`;
      }
      setActiveSnapGuide(shouldSnap ? { x: next.x, y: next.y } : null);
    });
  };

  const handlePointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag) {
      // Zero-React-re-render, zero-DOM-reflow GPU cursor-follow sheen for glass/gradient materials
      const el = cardElRef.current;
      if (el && document.documentElement.dataset.pointerSheen === 'true') {
        el.style.setProperty('--sheen-x', `${Math.round(e.clientX - activeFrame.x)}px`);
        el.style.setProperty('--sheen-y', `${Math.round(e.clientY - activeFrame.y)}px`);
        el.style.setProperty('--sheen-active', '1');
      }
      return;
    }
    drag.lastX = e.clientX;
    drag.lastY = e.clientY;
    const dx = e.clientX - drag.startX;
    const dy = e.clientY - drag.startY;
    if (!drag.hasCrossedThreshold) {
      if (Math.hypot(dx, dy) < DRAG_THRESHOLD) return;
      drag.hasCrossedThreshold = true;
      setIsWellHovering(false);
      setHoveredCardId(null);
      if (cardElRef.current) {
        cardElRef.current.classList.add('is-dragging');
        cardElRef.current.style.setProperty('--sheen-active', '0');
      }
    }

    const shouldSnap = Boolean(useCanvasStore.getState().shiftHeld || e.shiftKey);
    const rawOrigin = { x: drag.originX + dx, y: drag.originY + dy };
    const clamped = clampedSnappedOrigin(rawOrigin, { width: drag.width, height: drag.height }, usableSize, shouldSnap);
    const next: StoredRect = { x: clamped.x, y: clamped.y, width: drag.width, height: drag.height };
    drag.latestFrame = next;
    // GPU-only DOM transform during drag (0 React reconciliations per pixel!)
    if (cardElRef.current) {
      cardElRef.current.style.transform = `translate3d(${next.x}px, ${next.y}px, 0)`;
    }
    setActiveSnapGuide(shouldSnap ? { x: next.x, y: next.y } : null);
  };

  const handlePointerUp = (e: React.PointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag) return;
    dragRef.current = null;
    stopShiftSubscription();
    setActiveSnapGuide(null);
    if (cardElRef.current) {
      cardElRef.current.classList.remove('is-dragging');
    }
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
    } else if (drag.activateMode === 'editor') {
      openCardEditor(card.id);
    } else if (drag.activateMode === 'primary') {
      void activateCard(card.id, { skipAutoPaste: e.altKey });
    }
  };

  const handlePointerCancel = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!dragRef.current) return;
    dragRef.current = null;
    stopShiftSubscription();
    setActiveSnapGuide(null);
    if (cardElRef.current) {
      cardElRef.current.classList.remove('is-dragging');
      cardElRef.current.style.transform = `translate3d(${adapted.x}px, ${adapted.y}px, 0)`;
    }
    setLiveFrame(null);
    try {
      e.currentTarget.releasePointerCapture(e.pointerId);
    } catch {
      // Ignore
    }
  };

  const displayTitle = card.title.trim();
  const profileTheme = ownerProfileTheme ?? resolveProfileThemeSettings(null, portableSettingsFallback!);
  const cardBinding = getEffectiveCardBinding(card);
  const cardAppearance = resolveCardAppearance(
    card,
    resolvedTheme.colorScheme,
    profileTheme,
    customThemes,
    profileTheme.hasUnsavedThemeEdits ? profileTheme : null
  );
  const hasActiveWindowBackdropBlur =
    profileTheme.backdropBlurStyle !== 'none' && profileTheme.backdropBlurIntensity >= 0.01;
  const surfaceCss = buildElementSurfaceCss(cardAppearance, {
    isFocused: isFocusedSurface,
    isHovered: isCardHovering,
    includeShadow: true,
    reduceTransparency,
    hasActiveWindowBackdropBlur,
    highContrast,
  });
  const resolvedColors = {
    backgroundHex: cardAppearance.backgroundColorHex,
    foregroundHex: cardAppearance.foregroundColorHex,
  };
  const isDefaultSurface = cardBinding.source === 'workspace';
  const iconAccentColor = cardAppearance.accentColorHex;
  const iconAccentInkColor = contrastingInkHex(iconAccentColor);
  const borderCss = isDefaultSurface
    ? (highContrast ? resolvedTheme.palette.strongBorderHex : cardAppearance.borderColorHex)
    : subtleBorderCss(cardAppearance.backgroundColorHex, highContrast);
  const wellBg = isDefaultSurface
    ? resolvedTheme.palette.subtleFillHex
    : cardAppearance.isBackgroundDark
      ? 'rgba(255, 255, 255, 0.07)'
      : 'rgba(14, 15, 18, 0.045)';
  const aiProviderId =
    card.cardType === 'ai_task' || card.cardType === 'ai_chat'
      ? ((card.typePayload as { providerId?: string } | null)?.providerId ?? null)
      : null;

  const friendlyAIModelChip = (modelId?: string, providerId?: string): string => {
    const m = (modelId ?? '').trim();
    if (m && m.toLowerCase() !== 'default') return m;
    return providerId ? formatWindowsAIProviderName(providerId) : 'AI';
  };

  const renderSegmentExcerpt = (segs: readonly ContentSegment[]) =>
    segs
      .map((s) =>
        s.type === 'text'
          ? s.text.replace(/\s+/g, ' ').trim()
          : `@${referencedTitleById[s.reference.targetCardId] ?? 'card'}`
      )
      .filter(Boolean)
      .join(' ');

  const shortUrl = (raw: string) => {
    try {
      const u = new URL(raw);
      return u.host + (u.pathname === '/' ? '' : u.pathname);
    } catch {
      return raw || 'https://';
    }
  };

  const commitInlineTitle = () => {
    setEditingTitleInline(false);
    const trimmed = inlineTitleDraft.trim();
    if (trimmed !== card.title) {
      void mutate({ type: 'updateCard', cardId: card.id, patch: { title: trimmed } });
    }
  };

  const hasTitleText = card.title.trim().length > 0;

  const renderInteractiveActionWell = (
    opts: {
      icon: string;
      label: string;
      iconOnly?: boolean;
      mode?: 'primary' | 'editor';
    },
    content: React.ReactNode
  ) => {
    const showBadge = isWellHovering && !dragRef.current && !editingTitleInline;
    return (
      <div
        data-card-action-well={opts.mode ?? 'primary'}
        onMouseEnter={() => setIsWellHovering(true)}
        onMouseLeave={() => setIsWellHovering(false)}
        style={{
          position: 'relative',
          borderRadius: 'var(--radius-well, 8px)',
          cursor: 'pointer',
          outline: showBadge ? '1.2px solid var(--icon-accent, var(--accent))' : '1.2px solid transparent',
          transition: 'outline-color 140ms ease-out',
          flex: 1,
          minHeight: 0,
          display: 'flex',
          flexDirection: 'column',
        }}
      >
        <div
          style={{
            flex: 1,
            minHeight: 0,
            display: 'flex',
            flexDirection: 'column',
            opacity: showBadge ? 0.5 : 1,
            transition: 'opacity 140ms ease-out',
          }}
        >
          {content}
        </div>
        <div
          style={{
            position: 'absolute',
            inset: 0,
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            pointerEvents: 'none',
            zIndex: 4,
            opacity: showBadge ? 1 : 0,
            transform: showBadge ? 'scale(1)' : 'scale(0.94)',
            transition: 'opacity 140ms ease-out, transform 140ms ease-out',
          }}
        >
          <span
            style={
              opts.iconOnly
                ? {
                    display: 'inline-flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    width: 34,
                    height: 34,
                    borderRadius: 'var(--radius-control, 8px)',
                    background: 'var(--accent)',
                    color: 'var(--accent-text, #FFFFFF)',
                    boxShadow: '0 6px 16px rgba(14,15,18,0.28)',
                  }
                : {
                    display: 'inline-flex',
                    alignItems: 'center',
                    gap: 5,
                    padding: '5px 11px',
                    borderRadius: 'var(--radius-control, 8px)',
                    background: 'var(--accent)',
                    color: 'var(--accent-text, #FFFFFF)',
                    fontSize: 11.5,
                    fontWeight: 600,
                    boxShadow: '0 6px 16px rgba(14,15,18,0.28)',
                  }
            }
          >
            <IconGlyph lucideName={opts.icon} size={opts.iconOnly ? 15 : 12} />
            {!opts.iconOnly && opts.label}
          </span>
        </div>
      </div>
    );
  };

  return (
    <div
      ref={cardElRef}
      className={`dedicated-card${isFocusedSurface ? ' focused' : ''}${isHighlighted ? ' highlighted' : ''}${isLiveRunning ? ' running-glow' : ''}`}
      style={{
        ...surfaceCss,
        transform: `translate3d(${activeFrame.x}px, ${activeFrame.y}px, 0)`,
        width: activeFrame.width,
        height: activeFrame.height,
        zIndex: Math.max(0, card.zIndex),
        pointerEvents: 'auto',
        border: isFocusedSurface ? `1.5px solid ${iconAccentColor}` : surfaceCss.border,
        cursor: useLumenStructuredFace || showCompactHeaderTitle ? 'default' : 'pointer',
        ...({
          '--font-title': cardAppearance.titleFontCss,
          '--font-body': cardAppearance.bodyFontCss,
          '--radius-card': `${cardAppearance.cornerRadius}px`,
          '--card-icon-accent': iconAccentColor,
          '--card-icon-accent-soft': hexToRgba(iconAccentColor, 0.14),
          '--card-icon-accent-border': hexToRgba(iconAccentColor, 0.42),
          ...(isDefaultSurface
            ? {}
            : {
                '--accent': iconAccentColor,
                '--accent-text': iconAccentInkColor,
                '--icon-accent': iconAccentColor,
                '--card-tag-bg': wellBg,
                '--card-tag-border': borderCss,
                '--card-tag-fg': cardAppearance.foregroundColorHex,
              }),
        } as React.CSSProperties),
      }}
      data-material-style={cardAppearance.materialStyle}
      data-pointer-sheen={supportsPointerSheen(cardAppearance.materialStyle) && !reduceTransparency ? 'true' : undefined}
      onPointerDownCapture={() => {
        focusSurface({ kind: 'card', cardId: card.id });
        const topZ = useCanvasStore.getState().topZByProfile[card.profileId];
        if (!topZ || card.zIndex < topZ.maxZ || topZ.soleTopCardId !== card.id) {
          void mutate({ type: 'bringCardToFront', cardId: card.id });
        }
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
          x: Math.min(e.clientX, window.innerWidth - 206),
          y: Math.min(e.clientY, window.innerHeight - 196),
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
        setIsWellHovering(false);
        if (cardElRef.current) {
          cardElRef.current.style.setProperty('--sheen-active', '0');
        }
        if (useCanvasStore.getState().hoveredCardId === card.id) {
          setHoveredCardId(null);
        }
      }}
    >
      {/* Top Lumen Header Strip (`[Icon] UPPERCASE TYPE` + hover controls) */}
      <div
        style={{
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'space-between',
          padding: '8px 10px 4px',
          minHeight: 34,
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
          }}
        >
          {aiProviderId ? (
            <PlatformBrandBadge providerId={aiProviderId} size={14} />
          ) : (
            <IconGlyph
              symbolName={CARD_TYPE_META[card.cardType].badgeIconName}
              fallbackCardType={card.cardType}
              size={12.5}
              style={{ color: iconAccentColor, flexShrink: 0 }}
            />
          )}
          {isLiveRunning && (
            <InstantTooltip label={termState?.processName || 'Live session'}>
              <span className="live-status-dot" />
            </InstantTooltip>
          )}
          {!showCompactHeaderTitle && activeFrame.width >= 132 && (
            <span
              style={{
                fontFamily: 'var(--font-mono)',
                fontSize: 9.5,
                fontWeight: 600,
                letterSpacing: '0.06em',
                textTransform: 'uppercase',
                opacity: 0.62,
                whiteSpace: 'nowrap',
                overflow: 'hidden',
                textOverflow: 'ellipsis',
              }}
            >
              {CARD_TYPE_META[card.cardType].displayName}
            </span>
          )}
          {!showCompactHeaderTitle && !hasTitleText && !editingTitleInline && isCardHovering && activeFrame.width >= 180 && (
            <button
              type="button"
              onPointerDown={(e) => e.stopPropagation()}
              onClick={(e) => {
                e.stopPropagation();
                setInlineTitleDraft(card.title);
                setEditingTitleInline(true);
              }}
              style={{
                display: 'inline-flex',
                alignItems: 'center',
                gap: 3,
                padding: '1px 6px',
                borderRadius: 999,
                border: `1px solid ${borderCss}`,
                background: wellBg,
                color: resolvedColors.foregroundHex,
                opacity: 0.78,
                fontSize: 10,
                fontWeight: 500,
                cursor: 'pointer',
                flexShrink: 0,
              }}
            >
              <IconGlyph lucideName="Pencil" size={9} />
              Add title
            </button>
          )}
          {showCompactHeaderTitle &&
            (editingTitleInline ? (
              <input
                type="text"
                autoFocus
                value={inlineTitleDraft}
                onPointerDown={(e) => e.stopPropagation()}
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
                  width: Math.max(76, activeFrame.width - 110),
                  background: 'rgba(128,128,128,0.16)',
                  color: 'inherit',
                  border: '1px solid var(--accent)',
                  borderRadius: 4,
                  padding: '0 4px',
                }}
              />
            ) : hasTitleText ? (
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
                    fontWeight: 'var(--title-weight, 600)' as unknown as number,
                    fontSize: 12.5,
                    fontFamily: 'var(--font-title)',
                    overflow: 'hidden',
                    textOverflow: 'ellipsis',
                    whiteSpace: 'nowrap',
                  }}
                >
                  {displayTitle}
                </span>
                <InstantTooltip label="Rename card">
                  <button
                    type="button"
                    className="summon-icon-btn"
                    onPointerDown={(e) => e.stopPropagation()}
                    onClick={(e) => {
                      e.stopPropagation();
                      setInlineTitleDraft(card.title);
                      setEditingTitleInline(true);
                    }}
                    style={{
                      width: 16,
                      height: 16,
                      padding: 0,
                      color: resolvedColors.foregroundHex,
                      flexShrink: 0,
                      opacity: titleHovered || isCardHovering ? 1 : 0,
                      pointerEvents: titleHovered || isCardHovering ? 'auto' : 'none',
                    }}
                  >
                    <IconGlyph lucideName="Pencil" size={9} />
                  </button>
                </InstantTooltip>
              </div>
            ) : isCardHovering ? (
              <button
                type="button"
                onPointerDown={(e) => e.stopPropagation()}
                onClick={(e) => {
                  e.stopPropagation();
                  setInlineTitleDraft('');
                  setEditingTitleInline(true);
                }}
                style={{
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: 3,
                  padding: '1px 6px',
                  borderRadius: 999,
                  border: `1px solid ${borderCss}`,
                  background: wellBg,
                  color: resolvedColors.foregroundHex,
                  opacity: 0.78,
                  fontSize: 10,
                  fontWeight: 500,
                  cursor: 'pointer',
                  flexShrink: 0,
                }}
              >
                <IconGlyph lucideName="Pencil" size={9} />
                Add title
              </button>
            ) : (
              <span
                style={{
                  fontFamily: 'var(--font-mono)',
                  fontSize: 9.5,
                  fontWeight: 600,
                  letterSpacing: '0.06em',
                  textTransform: 'uppercase',
                  opacity: 0.62,
                  whiteSpace: 'nowrap',
                }}
              >
                {CARD_TYPE_META[card.cardType].displayName}
              </span>
            ))}
        </div>

        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: 2,
            opacity: isCardHovering || isFocusedSurface ? 1 : 0,
            pointerEvents: isCardHovering || isFocusedSurface ? 'auto' : 'none',
          }}
        >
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
              <IconGlyph lucideName="SlidersHorizontal" size={12} />
            </button>
          </InstantTooltip>
        </div>
      </div>

      {/* Main Card Body: Live Mini-Terminal, Inline Workbench Body, OR Lumen Structured / Hero Face */}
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
            padding: useLumenStructuredFace ? '2px 12px 11px' : '2px 12px 10px',
            display: 'flex',
            flexDirection: 'column',
            alignItems: useLumenStructuredFace ? 'stretch' : 'center',
            justifyContent: useLumenStructuredFace ? 'flex-start' : 'center',
            gap: 6,
            textAlign: useLumenStructuredFace ? 'left' : 'center',
            minHeight: 0,
            overflow: 'hidden',
          }}
        >
          {!useLumenStructuredFace && !dragRef.current && !editingTitleInline && (
            <div
              style={{
                position: 'absolute',
                left: 0,
                right: 0,
                bottom: 8,
                display: 'flex',
                justifyContent: 'center',
                pointerEvents: 'none',
                zIndex: 4,
                opacity: isCardHovering ? 1 : 0,
                transform: isCardHovering ? 'scale(1)' : 'scale(0.94)',
                transition: 'opacity 140ms ease-out, transform 140ms ease-out',
              }}
            >
              <span
                style={{
                  display: 'inline-flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  gap: 5,
                  padding: card.cardType === 'snippet' ? '6px 8px' : '4px 10px',
                  borderRadius: 999,
                  background: 'var(--accent)',
                  color: 'var(--accent-text, #FFFFFF)',
                  border: '1px solid rgba(255,255,255,0.16)',
                  fontSize: 11,
                  fontWeight: 600,
                  boxShadow: '0 6px 16px rgba(14,15,18,0.28)',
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
                  size={card.cardType === 'snippet' ? 13 : 12}
                />
                {activeFrame.width >= 112 &&
                  card.cardType !== 'snippet' &&
                  (card.cardType === 'browser'
                    ? 'Open'
                    : card.cardType === 'ai_chat'
                    ? 'Chat'
                    : card.cardType === 'launcher'
                    ? 'Launch'
                    : 'Run')}
              </span>
            </div>
          )}

          {useLumenStructuredFace ? (
            <>
              {(hasTitleText || editingTitleInline || (card.labelMode === 'image' && imageDataUrl) || card.labelMode === 'icon') && (
                <div style={{ display: 'flex', alignItems: 'center', gap: 6, minWidth: 0 }}>
                  {card.labelMode === 'image' && imageDataUrl ? (
                    <img
                      src={imageDataUrl}
                      alt=""
                      draggable={false}
                      style={{ width: 18, height: 18, borderRadius: 4, objectFit: 'cover', flexShrink: 0 }}
                    />
                  ) : card.labelMode === 'icon' ? (
                    <IconGlyph
                      symbolName={card.symbolName}
                      fallbackCardType={card.cardType}
                      size={15}
                      style={{ color: iconAccentColor, flexShrink: 0 }}
                    />
                  ) : null}

                  {editingTitleInline ? (
                    <input
                      type="text"
                      autoFocus
                      value={inlineTitleDraft}
                      placeholder="Add title…"
                      onPointerDown={(e) => e.stopPropagation()}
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
                        flex: 1,
                        minWidth: 64,
                        fontFamily: 'var(--font-title)',
                        fontWeight: 600,
                        fontSize: 13.5,
                        background: 'rgba(128,128,128,0.16)',
                        color: 'inherit',
                        border: '1px solid var(--accent)',
                        borderRadius: 5,
                        padding: '1px 6px',
                      }}
                    />
                  ) : hasTitleText ? (
                    <div
                      onMouseEnter={() => setTitleHovered(true)}
                      onMouseLeave={() => setTitleHovered(false)}
                      onDoubleClick={(e) => {
                        e.stopPropagation();
                        setInlineTitleDraft(card.title);
                        setEditingTitleInline(true);
                      }}
                      style={{ display: 'inline-flex', alignItems: 'center', gap: 4, minWidth: 0, maxWidth: '100%' }}
                    >
                      <div
                        style={{
                          fontFamily: 'var(--font-title)',
                          fontWeight: 'var(--title-weight, 600)' as unknown as number,
                          fontSize: 14,
                          lineHeight: 1.24,
                          letterSpacing: '-0.01em',
                          overflow: 'hidden',
                          textOverflow: 'ellipsis',
                          whiteSpace: 'nowrap',
                        }}
                      >
                        {displayTitle}
                      </div>
                      <InstantTooltip label="Rename title">
                        <button
                          type="button"
                          className="summon-icon-btn"
                          onPointerDown={(e) => e.stopPropagation()}
                          onClick={(e) => {
                            e.stopPropagation();
                            setInlineTitleDraft(card.title);
                            setEditingTitleInline(true);
                          }}
                          style={{
                            width: 17,
                            height: 17,
                            padding: 0,
                            color: resolvedColors.foregroundHex,
                            flexShrink: 0,
                            opacity: titleHovered || isCardHovering ? 1 : 0,
                            pointerEvents: titleHovered || isCardHovering ? 'auto' : 'none',
                          }}
                        >
                          <IconGlyph lucideName="Pencil" size={9.5} />
                        </button>
                      </InstantTooltip>
                    </div>
                  ) : null}
                </div>
              )}

              {/* Type-specific structured Lumen preview well (ONLY this inset box triggers the card's primary action!) */}
              {card.cardType === 'snippet' && (() => {
                const hasFooterPills = snippetSummary.tokens.length > 0 || (card.presets && card.presets.length > 0);
                const snippetLines = Math.max(
                  2,
                  Math.floor((activeFrame.height - (hasTitleText ? 92 : 66) - (hasFooterPills ? 24 : 0)) / 16)
                );
                return (
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 5, flex: 1, minHeight: 0 }}>
                    {renderInteractiveActionWell(
                      {
                        icon: snippetSummary.excerpt ? 'Copy' : 'Pencil',
                        label: snippetSummary.excerpt ? 'Copy' : 'Add Text',
                        iconOnly: Boolean(snippetSummary.excerpt),
                        mode: snippetSummary.excerpt ? 'primary' : 'editor',
                      },
                      <div
                        style={{
                          flex: 1,
                          minHeight: 0,
                          borderRadius: 'var(--radius-well, 8px)',
                          border: `1px solid ${borderCss}`,
                          background: wellBg,
                          padding: '8px 10px',
                          fontSize: 11.5,
                          lineHeight: 1.4,
                          opacity: snippetSummary.excerpt ? 0.86 : 0.5,
                          overflow: 'hidden',
                        }}
                      >
                        <div
                          style={{
                            overflow: 'hidden',
                            display: '-webkit-box',
                            WebkitLineClamp: snippetLines,
                            WebkitBoxOrient: 'vertical',
                          }}
                        >
                          {snippetSummary.excerpt || 'Click to add snippet text…'}
                        </div>
                      </div>
                    )}
                    {hasFooterPills && (
                      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 4, alignItems: 'center' }}>
                        {snippetSummary.tokens.map((tok) => (
                          <span key={tok} className="summon-dashed-token">
                            {tok}
                          </span>
                        ))}
                        {card.presets && card.presets.length > 0 && (
                          <span className="summon-tag-pill">
                            {card.presets.length} {card.presets.length === 1 ? 'preset' : 'presets'}
                          </span>
                        )}
                      </div>
                    )}
                  </div>
                );
              })()}

              {card.cardType === 'terminal' &&
                renderInteractiveActionWell(
                  {
                    icon: isLiveRunning ? 'Terminal' : 'Play',
                    label: isLiveRunning ? 'Open' : 'Run',
                  },
                  <div className="summon-term-well" style={{ display: 'flex', flexDirection: 'column', gap: 4, flex: 1, minHeight: 0 }}>
                    <div style={{ display: 'flex', alignItems: 'center', gap: 6, overflow: 'hidden' }}>
                      <span style={{ color: 'var(--term-prompt)', fontWeight: 700 }}>$</span>
                      <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                        {card.terminalCommand.trim() || 'Open terminal shell'}
                      </span>
                    </div>
                    <div style={{ fontSize: 10, color: 'var(--term-muted)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                      {termState?.running && termState.processName
                        ? `Running: ${termState.processName}`
                        : card.terminalDirectory.trim() || '~'}
                    </div>
                  </div>
                )}

              {card.cardType === 'browser' && (() => {
                const hasUrl = card.browserURL.trim().length > 0;
                const descLines = Math.max(1, Math.floor((activeFrame.height - (hasTitleText ? 116 : 90)) / 16));
                return renderInteractiveActionWell(
                  { icon: hasUrl ? 'Globe' : 'Pencil', label: hasUrl ? 'Open' : 'Add URL', mode: hasUrl ? 'primary' : 'editor' },
                  <div
                    style={{
                      flex: 1,
                      minHeight: 0,
                      display: 'flex',
                      flexDirection: 'column',
                      gap: 5,
                      padding: '8px 10px',
                      borderRadius: 'var(--radius-well, 8px)',
                      border: `1px solid ${borderCss}`,
                      background: wellBg,
                      fontSize: 11.5,
                      overflow: 'hidden',
                    }}
                  >
                    <div style={{ display: 'flex', alignItems: 'center', gap: 6, minWidth: 0 }}>
                      <IconGlyph lucideName="Globe" size={12} style={{ color: iconAccentColor, flexShrink: 0 }} />
                      <span style={{ fontFamily: 'var(--font-mono)', fontSize: 10.5, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', opacity: hasUrl ? 0.88 : 0.5 }}>
                        {hasUrl ? shortUrl(card.browserURL) : 'Click to add URL…'}
                      </span>
                    </div>
                    {card.cardDescription.trim() && (
                      <div
                        style={{
                          fontSize: 11,
                          lineHeight: 1.4,
                          opacity: 0.72,
                          overflow: 'hidden',
                          display: '-webkit-box',
                          WebkitLineClamp: descLines,
                          WebkitBoxOrient: 'vertical',
                        }}
                      >
                        {card.cardDescription.trim()}
                      </div>
                    )}
                  </div>
                );
              })()}

              {card.cardType === 'ai_task' && (() => {
                const payload = (card.typePayload as AITaskPayload | null) ?? null;
                const excerpt = payload ? renderSegmentExcerpt(payload.promptSegments) : '';
                const aiTaskLines = Math.max(1, Math.floor((activeFrame.height - (hasTitleText ? 116 : 90)) / 16));
                return renderInteractiveActionWell(
                  {
                    icon: isLiveRunning ? 'Sparkles' : 'Play',
                    label: isLiveRunning ? 'Open' : 'Run',
                  },
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 5, flex: 1, minHeight: 0 }}>
                    <div style={{ display: 'flex', gap: 4, flexWrap: 'wrap' }}>
                      <span className="summon-tag-pill">{friendlyAIModelChip(payload?.modelId, payload?.providerId)}</span>
                      {payload?.worktreeMode === 'isolated_worktree' && (
                        <span className="summon-dashed-token">Worktree</span>
                      )}
                    </div>
                    <div
                      style={{
                        flex: 1,
                        minHeight: 0,
                        borderRadius: 'var(--radius-well, 8px)',
                        border: `1px solid ${borderCss}`,
                        background: wellBg,
                        padding: '7px 9px',
                        overflow: 'hidden',
                      }}
                    >
                      <span
                        style={{
                          fontSize: 11.5,
                          lineHeight: 1.4,
                          opacity: excerpt ? 0.84 : 0.5,
                          overflow: 'hidden',
                          textOverflow: 'ellipsis',
                          display: '-webkit-box',
                          WebkitLineClamp: aiTaskLines,
                          WebkitBoxOrient: 'vertical',
                        }}
                      >
                        {excerpt || card.cardDescription || 'Run AI task…'}
                      </span>
                    </div>
                  </div>
                );
              })()}

              {card.cardType === 'ai_chat' && (() => {
                const payload = (card.typePayload as AIChatPayload | null) ?? null;
                const chatLines = Math.max(1, Math.floor((activeFrame.height - (hasTitleText ? 120 : 94) - (payload?.initialPrompt?.trim() ? 28 : 0)) / 16));
                return renderInteractiveActionWell(
                  { icon: 'MessageSquare', label: 'Chat' },
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 5, flex: 1, minHeight: 0 }}>
                    <span className="summon-tag-pill" style={{ alignSelf: 'flex-start', flexShrink: 0 }}>
                      {friendlyAIModelChip(payload?.modelId, payload?.providerId)}
                    </span>
                    {payload?.initialPrompt?.trim() && (
                      <div
                        style={{
                          alignSelf: 'flex-end',
                          maxWidth: '88%',
                          padding: '4px 8px',
                          borderRadius: 8,
                          background: 'var(--accent)',
                          color: 'var(--accent-text)',
                          fontSize: 11,
                          overflow: 'hidden',
                          textOverflow: 'ellipsis',
                          whiteSpace: 'nowrap',
                          flexShrink: 0,
                        }}
                      >
                        {payload.initialPrompt.trim()}
                      </div>
                    )}
                    <div
                      style={{
                        flex: 1,
                        minHeight: 0,
                        borderRadius: 'var(--radius-well, 8px)',
                        border: `1px solid ${borderCss}`,
                        background: wellBg,
                        padding: '7px 9px',
                        fontSize: 11.5,
                        lineHeight: 1.4,
                        opacity: 0.78,
                        overflow: 'hidden',
                      }}
                    >
                      <div
                        style={{
                          overflow: 'hidden',
                          display: '-webkit-box',
                          WebkitLineClamp: chatLines,
                          WebkitBoxOrient: 'vertical',
                        }}
                      >
                        {card.cardDescription || 'Start interactive chat…'}
                      </div>
                    </div>
                  </div>
                );
              })()}

              {card.cardType === 'launcher' && (() => {
                const payload = (card.typePayload as LauncherPayload | null) ?? null;
                const hasTarget = Boolean(payload?.target?.trim());
                const launcherLines = Math.max(1, Math.floor((activeFrame.height - (hasTitleText ? 116 : 90)) / 16));
                return renderInteractiveActionWell(
                  {
                    icon: hasTarget ? 'Play' : 'SlidersHorizontal',
                    label: hasTarget ? 'Launch' : 'Configure',
                    mode: hasTarget ? 'primary' : 'editor',
                  },
                  <div
                    style={{
                      flex: 1,
                      minHeight: 0,
                      display: 'flex',
                      flexDirection: 'column',
                      gap: 5,
                      padding: '8px 10px',
                      borderRadius: 'var(--radius-well, 8px)',
                      border: `1px solid ${borderCss}`,
                      background: wellBg,
                      fontSize: 11.5,
                      overflow: 'hidden',
                    }}
                  >
                    <div style={{ display: 'flex', alignItems: 'center', gap: 7, minWidth: 0 }}>
                      <IconGlyph
                        lucideName={payload?.kind === 'url' ? 'Globe' : payload?.kind === 'open_target' ? 'Folder' : 'Zap'}
                        size={13}
                        style={{ color: iconAccentColor, flexShrink: 0 }}
                      />
                      <span style={{ flex: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', fontWeight: 500, opacity: hasTarget ? 0.9 : 0.5 }}>
                        {payload?.target?.trim() || 'Click to configure target…'}
                      </span>
                    </div>
                    {card.cardDescription.trim() && (
                      <div
                        style={{
                          fontSize: 11,
                          lineHeight: 1.4,
                          opacity: 0.72,
                          overflow: 'hidden',
                          display: '-webkit-box',
                          WebkitLineClamp: launcherLines,
                          WebkitBoxOrient: 'vertical',
                        }}
                      >
                        {card.cardDescription.trim()}
                      </div>
                    )}
                  </div>
                );
              })()}

              {card.cardType === 'macro' && (() => {
                const steps = (card.typePayload as MacroPayload | null)?.steps ?? [];
                const maxSlots = Math.max(2, Math.floor((activeFrame.height - (hasTitleText ? 98 : 72)) / 21));
                const visibleCount = steps.length > maxSlots ? Math.max(1, maxSlots - 1) : maxSlots;
                const visible = steps.slice(0, visibleCount);
                return renderInteractiveActionWell(
                  {
                    icon: steps.length > 0 ? 'Play' : 'SlidersHorizontal',
                    label: steps.length > 0 ? 'Run' : 'Add Steps',
                    mode: steps.length > 0 ? 'primary' : 'editor',
                  },
                  <div
                    style={{
                      display: 'flex',
                      flexDirection: 'column',
                      gap: 4,
                      flex: 1,
                      minHeight: 0,
                      padding: '7px 9px',
                      borderRadius: 'var(--radius-well, 8px)',
                      border: `1px solid ${borderCss}`,
                      background: wellBg,
                    }}
                  >
                    {steps.length === 0 ? (
                      <div style={{ fontSize: 11.5, opacity: 0.55 }}>Click to add automation steps…</div>
                    ) : (
                      <>
                        {visible.map((step, i) => (
                          <div key={step.id} style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 11 }}>
                            <span
                              style={{
                                width: 15,
                                height: 15,
                                borderRadius: 999,
                                background: iconAccentColor,
                                color: iconAccentInkColor,
                                fontFamily: 'var(--font-mono)',
                                fontSize: 9,
                                fontWeight: 700,
                                display: 'inline-flex',
                                alignItems: 'center',
                                justifyContent: 'center',
                                flexShrink: 0,
                              }}
                            >
                              {i + 1}
                            </span>
                            <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', opacity: 0.85 }}>
                              {step.targetCardId
                                ? referencedTitleById[step.targetCardId] ?? 'Card step'
                                : step.kind === 'delay'
                                  ? `Wait ${step.delaySeconds}s`
                                  : step.kind}
                            </span>
                          </div>
                        ))}
                        {steps.length > visible.length && (
                          <div style={{ fontSize: 10, opacity: 0.58, paddingLeft: 21 }}>
                            +{steps.length - visible.length} more {steps.length - visible.length === 1 ? 'step' : 'steps'}
                          </div>
                        )}
                      </>
                    )}
                  </div>
                );
              })()}

              {(card.cardType === 'scratchpad' || card.cardType === 'checklist' || card.cardType === 'file_board') &&
                renderInteractiveActionWell(
                  { icon: 'SlidersHorizontal', label: 'Open', mode: 'editor' },
                  <div
                    style={{
                      flex: 1,
                      borderRadius: 'var(--radius-well, 8px)',
                      border: `1px solid ${borderCss}`,
                      background: wellBg,
                      padding: '7px 9px',
                      fontSize: 11.5,
                      opacity: card.cardDescription ? 0.78 : 0.5,
                    }}
                  >
                    {card.cardDescription || `Open ${CARD_TYPE_META[card.cardType].displayName.toLowerCase()}…`}
                  </div>
                )}
            </>
          ) : editingTitleInline ? (
            <input
              type="text"
              autoFocus
              value={inlineTitleDraft}
              placeholder="Card title…"
              onPointerDown={(e) => e.stopPropagation()}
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
                width: '100%',
                maxWidth: Math.max(80, activeFrame.width - 28),
                textAlign: 'center',
                fontFamily: 'var(--font-title)',
                fontWeight: 600,
                fontSize: activeFrame.height < 76 ? 12 : 13.5,
                background: 'rgba(128,128,128,0.16)',
                color: 'inherit',
                border: '1px solid var(--accent)',
                borderRadius: 5,
                padding: '2px 6px',
              }}
            />
          ) : (
            <>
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
                  style={{ color: iconAccentColor }}
                />
              ) : null}

              {(card.labelMode === 'text' || card.showTitleOnCard) && (
                <div
                  style={{
                    fontFamily: 'var(--font-title)',
                    fontWeight: 'var(--title-weight, 600)' as unknown as number,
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
                  {displayTitle || CARD_TYPE_META[card.cardType].displayName}
                </div>
              )}

              {card.cardType === 'terminal' && termState?.running && termState.processName && (
                <div style={{ fontSize: 10.5, opacity: 0.78 }}>Running: {termState.processName}</div>
              )}
            </>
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
              width: 196,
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
                setInlineTitleDraft(card.title);
                setEditingTitleInline(true);
              }}
            >
              <IconGlyph lucideName="Pencil" size={12} />
              {hasTitleText ? 'Rename' : 'Add Title'}
            </button>
            <button
              type="button"
              className="summon-btn"
              style={{ justifyContent: 'flex-start', border: 'none', background: 'transparent', fontSize: 12, padding: '5px 8px' }}
              onClick={() => {
                setContextMenu(null);
                openCardEditor(card.id);
              }}
            >
              <IconGlyph lucideName="SlidersHorizontal" size={12} />
              Edit Card
            </button>
            <div style={{ borderTop: '1px solid var(--border)', margin: '2px 4px', paddingTop: 4, display: 'flex', flexDirection: 'column', gap: 3 }}>
              <span style={{ fontSize: 10, fontWeight: 600, color: 'var(--text-tertiary)', padding: '0 4px' }}>
                CARD THEME
              </span>
              <select
                className="summon-input"
                aria-label="Card appearance theme"
                value={
                  cardBinding.source === 'workspace'
                    ? '__workspace__'
                    : cardBinding.source === 'theme'
                      ? (cardBinding.themeId ?? '__workspace__')
                      : '__custom__'
                }
                onChange={(e) => {
                  const val = e.target.value;
                  setContextMenu(null);
                  if (val === '__workspace__') {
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
                    });
                  } else if (val !== '__custom__') {
                    void mutate({
                      type: 'updateCard',
                      cardId: card.id,
                      patch: {
                        appearance: { source: 'theme', themeId: val },
                        backgroundColorHex: PRESET_THEME_DEFAULT.backgroundHex,
                        foregroundColorHex: PRESET_THEME_DEFAULT.foregroundHex,
                        darkBackgroundColorHex: null,
                        darkForegroundColorHex: null,
                        colorPresetId: PRESET_THEME_DEFAULT.id,
                      },
                    });
                  }
                }}
                style={{ padding: '3px 6px', fontSize: 11.5 }}
              >
                <option value="__workspace__">Workspace Theme</option>
                {cardBinding.source === 'custom' && <option value="__custom__">Custom Appearance</option>}
                {customThemes.length > 0 && (
                  <optgroup label="My Themes">
                    {customThemes.map((ct) => (
                      <option key={ct.id} value={ct.id}>
                        {ct.name}
                      </option>
                    ))}
                  </optgroup>
                )}
                <optgroup label="Lumen">
                  {LUMEN_THEMES.map((t) => (
                    <option key={t.id} value={t.id}>
                      {t.name}
                    </option>
                  ))}
                </optgroup>
                <optgroup label="Studio Craft">
                  {STUDIO_CRAFT_THEMES.map((t) => (
                    <option key={t.id} value={t.id}>
                      {t.name}
                    </option>
                  ))}
                </optgroup>
                <optgroup label="Classic">
                  {CLASSIC_THEMES.map((t) => (
                    <option key={t.id} value={t.id}>
                      {t.name}
                    </option>
                  ))}
                </optgroup>
              </select>
            </div>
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
              Pin to Desktop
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

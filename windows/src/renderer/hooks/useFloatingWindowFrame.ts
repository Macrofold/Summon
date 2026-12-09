// Unified 120 Hz GPU-only drag, Shift-to-grid snapping, anti-flicker commit retention,
// and EdgeResizeOverlay wiring shared by floating overlay windows (Inspector, Master List,
// Expanded Terminal, and AI Task/Chat windows).

import React, { useCallback, useEffect, useRef, useState } from 'react';
import { clampedSnappedOrigin } from '../../shared/geometryAdapter';
import { Size, StoredRect } from '../../shared/types';
import { useCanvasStore } from '../store/useCanvasStore';

export interface UseFloatingWindowFrameOptions {
  /** Authoritative adapted frame from persisted settings or local defaults. */
  adaptedFrame: StoredRect;
  /** Usable overlay canvas bounds for drag/resize clamping. */
  usableSize: Size;
  /** Viewport edge margin during drag clamping (default: 12 px). */
  margin?: number;
  /** CSS selector for interactive header elements that should NOT initiate a window drag. */
  dragIgnoreSelector?: string;
  /** Called once when a drag or resize commits a final frame. Return `false` (or a Promise resolving to `false`) to roll back optimistically retained frame on failure. */
  onCommitFrame: (finalFrame: StoredRect) => void | boolean | Promise<void | boolean>;
  /** Optional hook invoked right before committing (e.g., clearing a contextual anchor). */
  onBeforeCommit?: () => void;
}

export interface UseFloatingWindowFrameResult {
  panelRef: React.RefObject<HTMLDivElement | null>;
  activeFrame: StoredRect;
  headerDragHandlers: {
    onPointerDown: (e: React.PointerEvent<HTMLDivElement>) => void;
    onPointerMove: (e: React.PointerEvent<HTMLDivElement>) => void;
    onPointerUp: (e: React.PointerEvent<HTMLDivElement>) => void;
    onPointerCancel: (e: React.PointerEvent<HTMLDivElement>) => void;
  };
  onResizePreview: (next: StoredRect) => void;
  onResizeCommit: (final: StoredRect) => void;
}

export function useFloatingWindowFrame({
  adaptedFrame,
  usableSize,
  margin = 12,
  dragIgnoreSelector = 'button, input, select, textarea, a',
  onCommitFrame,
  onBeforeCommit,
}: UseFloatingWindowFrameOptions): UseFloatingWindowFrameResult {
  const panelRef = useRef<HTMLDivElement>(null);
  const [liveFrame, setLiveFrame] = useState<StoredRect | null>(null);
  const pendingCommitFrameRef = useRef<StoredRect | null>(null);
  const setActiveSnapGuide = useCanvasStore((s) => s.setActiveSnapGuide);

  const dragRef = useRef<{
    startX: number;
    startY: number;
    originX: number;
    originY: number;
    width: number;
    height: number;
    latest: StoredRect | null;
  } | null>(null);

  // Release optimistic frame once the authoritative store frame catches up (0-frame drop flicker).
  useEffect(() => {
    const pending = pendingCommitFrameRef.current;
    if (!pending) return;
    if (
      Math.abs(adaptedFrame.x - pending.x) < 1 &&
      Math.abs(adaptedFrame.y - pending.y) < 1 &&
      Math.abs(adaptedFrame.width - pending.width) < 1 &&
      Math.abs(adaptedFrame.height - pending.height) < 1
    ) {
      pendingCommitFrameRef.current = null;
      setLiveFrame(null);
    }
  }, [adaptedFrame.x, adaptedFrame.y, adaptedFrame.width, adaptedFrame.height]);

  const activeFrame = liveFrame ?? adaptedFrame;

  const commitFrame = useCallback(
    (finalFrame: StoredRect) => {
      onBeforeCommit?.();
      pendingCommitFrameRef.current = finalFrame;
      setLiveFrame(finalFrame);
      const result = onCommitFrame(finalFrame);
      if (result && typeof (result as Promise<unknown>).then === 'function') {
        void (result as Promise<void | boolean>).then((ok) => {
          if (ok === false && pendingCommitFrameRef.current === finalFrame) {
            pendingCommitFrameRef.current = null;
            setLiveFrame(null);
          }
        });
      } else if (result === false) {
        pendingCommitFrameRef.current = null;
        setLiveFrame(null);
      }
    },
    [onBeforeCommit, onCommitFrame]
  );

  const onPointerDown = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      if (e.button !== 0 || (e.target as HTMLElement).closest(dragIgnoreSelector)) return;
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
    },
    [activeFrame.x, activeFrame.y, activeFrame.width, activeFrame.height, dragIgnoreSelector]
  );

  const onPointerMove = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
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
        margin
      );
      const next: StoredRect = {
        x: clamped.x,
        y: clamped.y,
        width: drag.width,
        height: drag.height,
      };
      drag.latest = next;
      setActiveSnapGuide(shouldSnap ? { x: next.x, y: next.y } : null);
      // GPU-only DOM transform during drag (0 React reconciliations per pixel!)
      if (panelRef.current) {
        panelRef.current.style.transform = `translate3d(${next.x}px, ${next.y}px, 0)`;
      }
    },
    [margin, setActiveSnapGuide, usableSize]
  );

  const onPointerUp = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      const drag = dragRef.current;
      if (!drag) return;
      dragRef.current = null;
      setActiveSnapGuide(null);
      try {
        e.currentTarget.releasePointerCapture(e.pointerId);
      } catch {
        // Ignore
      }
      if (drag.latest && (drag.latest.x !== drag.originX || drag.latest.y !== drag.originY)) {
        commitFrame(drag.latest);
      } else if (panelRef.current) {
        panelRef.current.style.transform = `translate3d(${activeFrame.x}px, ${activeFrame.y}px, 0)`;
      }
    },
    [activeFrame.x, activeFrame.y, commitFrame, setActiveSnapGuide]
  );

  const onPointerCancel = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      if (!dragRef.current) return;
      dragRef.current = null;
      setActiveSnapGuide(null);
      if (panelRef.current) {
        panelRef.current.style.transform = `translate3d(${adaptedFrame.x}px, ${adaptedFrame.y}px, 0)`;
      }
      setLiveFrame(null);
      try {
        e.currentTarget.releasePointerCapture(e.pointerId);
      } catch {
        // Ignore
      }
    },
    [adaptedFrame.x, adaptedFrame.y, setActiveSnapGuide]
  );

  const onResizePreview = useCallback((next: StoredRect) => {
    setLiveFrame(next);
  }, []);

  return {
    panelRef,
    activeFrame,
    headerDragHandlers: {
      onPointerDown,
      onPointerMove,
      onPointerUp,
      onPointerCancel,
    },
    onResizePreview,
    onResizeCommit: commitFrame,
  };
}

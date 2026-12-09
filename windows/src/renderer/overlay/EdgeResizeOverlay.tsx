// 8-edge / 14px-corner resize perimeter with native directional CSS cursors & live Shift-to-grid snapping.

import React, { useEffect, useRef } from 'react';
import {
  ALL_RESIZE_EDGES,
  ResizeEdge,
  activeSnapGuidePoint,
  cursorForResizeEdge,
  resizedRect,
} from '../../shared/geometryAdapter';
import { Size, StoredRect } from '../../shared/types';
import { useCanvasStore } from '../store/useCanvasStore';

export interface EdgeResizeOverlayProps {
  frame: StoredRect;
  minSize: Size;
  usableSize: Size;
  onResizePreview: (nextFrame: StoredRect) => void;
  onResizeCommit: (finalFrame: StoredRect) => void;
}

const EDGE_THICKNESS = 8;
const CORNER_SIZE = 14;

function styleForEdge(edge: ResizeEdge): React.CSSProperties {
  const base: React.CSSProperties = {
    position: 'absolute',
    zIndex: edge.includes('Left') || edge.includes('Right') ? 6 : 5,
    cursor: cursorForResizeEdge(edge),
    touchAction: 'none',
    pointerEvents: 'auto',
  };

  switch (edge) {
    case 'top':
      return { ...base, top: 0, left: CORNER_SIZE, right: CORNER_SIZE, height: EDGE_THICKNESS };
    case 'bottom':
      return { ...base, bottom: 0, left: CORNER_SIZE, right: CORNER_SIZE, height: EDGE_THICKNESS };
    case 'left':
      return { ...base, left: 0, top: CORNER_SIZE, bottom: CORNER_SIZE, width: EDGE_THICKNESS };
    case 'right':
      return { ...base, right: 0, top: CORNER_SIZE, bottom: CORNER_SIZE, width: EDGE_THICKNESS };
    case 'topLeft':
      return { ...base, top: 0, left: 0, width: CORNER_SIZE, height: CORNER_SIZE, zIndex: 7 };
    case 'topRight':
      return { ...base, top: 0, right: 0, width: CORNER_SIZE, height: CORNER_SIZE, zIndex: 7 };
    case 'bottomLeft':
      return { ...base, bottom: 0, left: 0, width: CORNER_SIZE, height: CORNER_SIZE, zIndex: 7 };
    case 'bottomRight':
      return { ...base, bottom: 0, right: 0, width: CORNER_SIZE, height: CORNER_SIZE, zIndex: 7 };
  }
}

export const EdgeResizeOverlay: React.FC<EdgeResizeOverlayProps> = ({
  frame,
  minSize,
  usableSize,
  onResizePreview,
  onResizeCommit,
}) => {
  const setActiveSnapGuide = useCanvasStore((s) => s.setActiveSnapGuide);

  const latestPropsRef = useRef({ minSize, usableSize, onResizePreview, setActiveSnapGuide });
  latestPropsRef.current = { minSize, usableSize, onResizePreview, setActiveSnapGuide };

  const activeSessionRef = useRef<{
    edge: ResizeEdge;
    startPointerX: number;
    startPointerY: number;
    lastPointerX: number;
    lastPointerY: number;
    startFrame: StoredRect;
    latestFrame: StoredRect;
    unsubShift?: () => void;
  } | null>(null);

  useEffect(() => {
    return () => {
      activeSessionRef.current?.unsubShift?.();
      activeSessionRef.current = null;
    };
  }, []);

  const beginResize = (edge: ResizeEdge, e: React.PointerEvent<HTMLDivElement>) => {
    if (e.button !== 0) return;
    e.stopPropagation();
    e.preventDefault();
    e.currentTarget.setPointerCapture(e.pointerId);
    activeSessionRef.current?.unsubShift?.();

    const sess: NonNullable<typeof activeSessionRef.current> = {
      edge,
      startPointerX: e.clientX,
      startPointerY: e.clientY,
      lastPointerX: e.clientX,
      lastPointerY: e.clientY,
      startFrame: { ...frame },
      latestFrame: { ...frame },
    };
    // Subscribe to Shift ONLY while actively resizing so idle Shift presses trigger zero card re-renders.
    // Snaps to the 16-pt grid by default; holding Shift disables snapping for free-form sizing.
    sess.unsubShift = useCanvasStore.subscribe((state, prev) => {
      if (state.shiftHeld === prev.shiftHeld || activeSessionRef.current !== sess) return;
      const dx = sess.lastPointerX - sess.startPointerX;
      const dy = sess.lastPointerY - sess.startPointerY;
      const { minSize: ms, usableSize: us, onResizePreview: preview, setActiveSnapGuide: setGuide } =
        latestPropsRef.current;
      const shouldSnap = state.shiftHeld;
      const next = resizedRect(sess.startFrame, sess.edge, { dx, dy }, ms, us, 8, shouldSnap);
      sess.latestFrame = next;
      preview(next);
      setGuide(shouldSnap ? activeSnapGuidePoint(next, sess.edge) : null);
    });
    activeSessionRef.current = sess;
  };

  const moveResize = (e: React.PointerEvent<HTMLDivElement>) => {
    const sess = activeSessionRef.current;
    if (!sess) return;
    e.stopPropagation();
    sess.lastPointerX = e.clientX;
    sess.lastPointerY = e.clientY;
    const dx = e.clientX - sess.startPointerX;
    const dy = e.clientY - sess.startPointerY;
    const shouldSnap = Boolean(useCanvasStore.getState().shiftHeld || e.shiftKey);
    const next = resizedRect(sess.startFrame, sess.edge, { dx, dy }, minSize, usableSize, 8, shouldSnap);
    sess.latestFrame = next;
    onResizePreview(next);
    setActiveSnapGuide(shouldSnap ? activeSnapGuidePoint(next, sess.edge) : null);
  };

  const endResize = (e: React.PointerEvent<HTMLDivElement>) => {
    const sess = activeSessionRef.current;
    if (!sess) return;
    e.stopPropagation();
    sess.unsubShift?.();
    activeSessionRef.current = null;
    setActiveSnapGuide(null);
    try {
      e.currentTarget.releasePointerCapture(e.pointerId);
    } catch {
      // Ignore if capture already released
    }
    onResizeCommit(sess.latestFrame);
  };

  const cancelResize = (e: React.PointerEvent<HTMLDivElement>) => {
    const sess = activeSessionRef.current;
    if (!sess) return;
    e.stopPropagation();
    sess.unsubShift?.();
    activeSessionRef.current = null;
    setActiveSnapGuide(null);
    try {
      e.currentTarget.releasePointerCapture(e.pointerId);
    } catch {
      // Ignore if capture already released
    }
    onResizePreview(sess.startFrame);
  };

  return (
    <>
      {ALL_RESIZE_EDGES.map((edge) => (
        <div
          key={edge}
          data-resize-edge={edge}
          style={styleForEdge(edge)}
          onPointerDown={(e) => beginResize(edge, e)}
          onPointerMove={moveResize}
          onPointerUp={endResize}
          onPointerCancel={cancelResize}
        />
      ))}
    </>
  );
};

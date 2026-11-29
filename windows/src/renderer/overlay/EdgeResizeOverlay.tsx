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
  const shiftHeld = useCanvasStore((s) => s.shiftHeld);
  const setActiveSnapGuide = useCanvasStore((s) => s.setActiveSnapGuide);

  const activeSessionRef = useRef<{
    edge: ResizeEdge;
    startPointerX: number;
    startPointerY: number;
    lastPointerX: number;
    lastPointerY: number;
    startFrame: StoredRect;
    latestFrame: StoredRect;
  } | null>(null);

  // Re-evaluate live Shift snap immediately even when pointer is stationary
  useEffect(() => {
    const sess = activeSessionRef.current;
    if (!sess) return;
    const dx = sess.lastPointerX - sess.startPointerX;
    const dy = sess.lastPointerY - sess.startPointerY;
    const next = resizedRect(sess.startFrame, sess.edge, { dx, dy }, minSize, usableSize, 8, shiftHeld);
    sess.latestFrame = next;
    onResizePreview(next);
    setActiveSnapGuide(shiftHeld ? activeSnapGuidePoint(next, sess.edge) : null);
  }, [shiftHeld, minSize, usableSize, onResizePreview, setActiveSnapGuide]);

  const beginResize = (edge: ResizeEdge, e: React.PointerEvent<HTMLDivElement>) => {
    if (e.button !== 0) return;
    e.stopPropagation();
    e.preventDefault();
    e.currentTarget.setPointerCapture(e.pointerId);
    activeSessionRef.current = {
      edge,
      startPointerX: e.clientX,
      startPointerY: e.clientY,
      lastPointerX: e.clientX,
      lastPointerY: e.clientY,
      startFrame: { ...frame },
      latestFrame: { ...frame },
    };
  };

  const moveResize = (e: React.PointerEvent<HTMLDivElement>) => {
    const sess = activeSessionRef.current;
    if (!sess) return;
    e.stopPropagation();
    sess.lastPointerX = e.clientX;
    sess.lastPointerY = e.clientY;
    const dx = e.clientX - sess.startPointerX;
    const dy = e.clientY - sess.startPointerY;
    const isShift = useCanvasStore.getState().shiftHeld || e.shiftKey;
    const next = resizedRect(sess.startFrame, sess.edge, { dx, dy }, minSize, usableSize, 8, isShift);
    sess.latestFrame = next;
    onResizePreview(next);
    setActiveSnapGuide(isShift ? activeSnapGuidePoint(next, sess.edge) : null);
  };

  const endResize = (e: React.PointerEvent<HTMLDivElement>) => {
    const sess = activeSessionRef.current;
    if (!sess) return;
    e.stopPropagation();
    activeSessionRef.current = null;
    setActiveSnapGuide(null);
    try {
      e.currentTarget.releasePointerCapture(e.pointerId);
    } catch {
      // Ignore if capture already released
    }
    onResizeCommit(sess.latestFrame);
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
          onPointerCancel={endResize}
        />
      ))}
    </>
  );
};

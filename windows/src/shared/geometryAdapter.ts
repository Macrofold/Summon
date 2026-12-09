// Pure canvas geometry, 16-pt Shift grid snapping, 8-edge resize & non-destructive multi-DPI clamping.
// Mirrors Summon/Engine/GeometryAdapter.swift 1:1.

import {
  DEFAULT_BROWSER_EXPANDED_SIZE,
  DEFAULT_CARD_SIZE,
  DEFAULT_MASTER_LIST_SIZE,
  MIN_BROWSER_EXPANDED_SIZE,
  MIN_CARD_SIZE,
  MIN_MASTER_LIST_SIZE,
  Point,
  Size,
  StoredRect,
} from './types';

export type ResizeEdge =
  | 'top'
  | 'bottom'
  | 'left'
  | 'right'
  | 'topLeft'
  | 'topRight'
  | 'bottomLeft'
  | 'bottomRight';

export const ALL_RESIZE_EDGES: readonly ResizeEdge[] = [
  'top',
  'bottom',
  'left',
  'right',
  'topLeft',
  'topRight',
  'bottomLeft',
  'bottomRight',
];

export const GRID_SPACING = 16;
export const DRAG_THRESHOLD = 4;
export const SCREEN_MARGIN = 8;

export function edgeResizesLeft(edge: ResizeEdge): boolean {
  return edge === 'left' || edge === 'topLeft' || edge === 'bottomLeft';
}

export function edgeResizesRight(edge: ResizeEdge): boolean {
  return edge === 'right' || edge === 'topRight' || edge === 'bottomRight';
}

export function edgeResizesTop(edge: ResizeEdge): boolean {
  return edge === 'top' || edge === 'topLeft' || edge === 'topRight';
}

export function edgeResizesBottom(edge: ResizeEdge): boolean {
  return edge === 'bottom' || edge === 'bottomLeft' || edge === 'bottomRight';
}

export function cursorForResizeEdge(edge: ResizeEdge): string {
  switch (edge) {
    case 'left':
    case 'right':
      return 'ew-resize';
    case 'top':
    case 'bottom':
      return 'ns-resize';
    case 'topLeft':
    case 'bottomRight':
      return 'nwse-resize';
    case 'topRight':
    case 'bottomLeft':
      return 'nesw-resize';
  }
}

/** Snaps a top-left origin to the nearest 16-point grid intersection relative to the usable top-left origin. */
export function snapToGrid(origin: Point, spacing = GRID_SPACING): Point {
  if (spacing <= 0) return { ...origin };
  return {
    x: Math.round(origin.x / spacing) * spacing,
    y: Math.round(origin.y / spacing) * spacing,
  };
}

/**
 * Non-destructively adapts a card's displayed frame to the current usable display bounds
 * without mutating stored geometry.
 */
export function adaptedCardFrame(stored: StoredRect, usableSize: Size): StoredRect {
  if (usableSize.width <= 0 || usableSize.height <= 0) return { ...stored };

  const maxW = Math.max(MIN_CARD_SIZE.width, usableSize.width - SCREEN_MARGIN * 2);
  const maxH = Math.max(MIN_CARD_SIZE.height, usableSize.height - SCREEN_MARGIN * 2);

  const width = Math.min(Math.max(stored.width, MIN_CARD_SIZE.width), maxW);
  const height = Math.min(Math.max(stored.height, MIN_CARD_SIZE.height), maxH);

  const minVisibleEdge = Math.min(56, width);
  const maxX = Math.max(SCREEN_MARGIN, usableSize.width - width - SCREEN_MARGIN);
  const maxY = Math.max(SCREEN_MARGIN, usableSize.height - height - SCREEN_MARGIN);

  let clampedX: number;
  if (stored.x < SCREEN_MARGIN) {
    clampedX = SCREEN_MARGIN;
  } else if (stored.x > usableSize.width - minVisibleEdge) {
    clampedX = maxX;
  } else if (stored.x + width > usableSize.width - SCREEN_MARGIN) {
    clampedX = maxX;
  } else {
    clampedX = stored.x;
  }

  let clampedY: number;
  if (stored.y < SCREEN_MARGIN) {
    clampedY = SCREEN_MARGIN;
  } else if (stored.y > maxY) {
    clampedY = maxY;
  } else {
    clampedY = stored.y;
  }

  return { x: clampedX, y: clampedY, width, height };
}

/** Constrains an intentional card drag origin inside the usable canvas. */
export function clampedDragOrigin(proposedOrigin: Point, size: Size, usableSize: Size): Point {
  if (usableSize.width <= 0 || usableSize.height <= 0) return { ...proposedOrigin };
  const maxX = Math.max(SCREEN_MARGIN, usableSize.width - size.width - SCREEN_MARGIN);
  const maxY = Math.max(SCREEN_MARGIN, usableSize.height - size.height - SCREEN_MARGIN);
  return {
    x: Math.min(Math.max(proposedOrigin.x, SCREEN_MARGIN), maxX),
    y: Math.min(Math.max(proposedOrigin.y, SCREEN_MARGIN), maxY),
  };
}

/**
 * Universal drag clamping & optional global 16-pt grid snapping so every card, zone,
 * and floating window aligns to identical screen coordinates regardless of size.
 */
export function clampedSnappedOrigin(
  proposedOrigin: Point,
  size: Size,
  usableSize: Size,
  snapToGridFlag: boolean,
  margin = SCREEN_MARGIN
): Point {
  if (usableSize.width <= 0 || usableSize.height <= 0) {
    return snapToGridFlag ? snapToGrid(proposedOrigin) : { ...proposedOrigin };
  }
  if (!snapToGridFlag) {
    const maxX = Math.max(margin, usableSize.width - size.width - margin);
    const maxY = Math.max(margin, usableSize.height - size.height - margin);
    return {
      x: Math.min(Math.max(proposedOrigin.x, margin), maxX),
      y: Math.min(Math.max(proposedOrigin.y, margin), maxY),
    };
  }
  const snapped = snapToGrid(proposedOrigin);
  const minGridX = Math.ceil(margin / GRID_SPACING) * GRID_SPACING;
  const minGridY = Math.ceil(margin / GRID_SPACING) * GRID_SPACING;
  const maxGridX = Math.max(minGridX, Math.floor((usableSize.width - size.width - margin) / GRID_SPACING) * GRID_SPACING);
  const maxGridY = Math.max(minGridY, Math.floor((usableSize.height - size.height - margin) / GRID_SPACING) * GRID_SPACING);
  return {
    x: Math.min(Math.max(snapped.x, minGridX), maxGridX),
    y: Math.min(Math.max(snapped.y, minGridY), maxGridY),
  };
}

/** Constrains a resized card frame to minimum size and usable display bounds. */
export function clampedResizedCardFrame(proposed: StoredRect, usableSize: Size): StoredRect {
  const maxW = Math.max(MIN_CARD_SIZE.width, usableSize.width - proposed.x - SCREEN_MARGIN);
  const maxH = Math.max(MIN_CARD_SIZE.height, usableSize.height - proposed.y - SCREEN_MARGIN);
  return {
    x: proposed.x,
    y: proposed.y,
    width: Math.min(Math.max(proposed.width, MIN_CARD_SIZE.width), maxW),
    height: Math.min(Math.max(proposed.height, MIN_CARD_SIZE.height), maxH),
  };
}

/**
 * Computes a clamped window-style 8-edge/corner resize from `start` while anchoring opposite edges.
 * When `snapToGridFlag` is true (Shift held), moving edges snap cleanly to 16-pt grid lines.
 */
export function resizedRect(
  start: StoredRect,
  edge: ResizeEdge,
  delta: { dx: number; dy: number },
  minSize: Size,
  usableSize: Size,
  margin = SCREEN_MARGIN,
  snapToGridFlag = false
): StoredRect {
  let minX = start.x;
  let maxX = start.x + start.width;
  let minY = start.y;
  let maxY = start.y + start.height;

  const minEdgeBound = snapToGridFlag ? Math.ceil(margin / GRID_SPACING) * GRID_SPACING : margin;
  const boundMaxX = snapToGridFlag
    ? Math.max(minEdgeBound + minSize.width, Math.floor((usableSize.width - margin) / GRID_SPACING) * GRID_SPACING)
    : Math.max(margin + minSize.width, usableSize.width - margin);
  const boundMaxY = snapToGridFlag
    ? Math.max(minEdgeBound + minSize.height, Math.floor((usableSize.height - margin) / GRID_SPACING) * GRID_SPACING)
    : Math.max(margin + minSize.height, usableSize.height - margin);

  const snap = (v: number): number =>
    snapToGridFlag ? Math.round(v / GRID_SPACING) * GRID_SPACING : v;

  if (edgeResizesLeft(edge)) {
    const proposed = snap(start.x + delta.dx);
    minX = Math.min(Math.max(proposed, minEdgeBound), maxX - minSize.width);
  }
  if (edgeResizesRight(edge)) {
    const proposed = snap(start.x + start.width + delta.dx);
    maxX = Math.max(Math.min(proposed, boundMaxX), minX + minSize.width);
  }
  if (edgeResizesTop(edge)) {
    const proposed = snap(start.y + delta.dy);
    minY = Math.min(Math.max(proposed, minEdgeBound), maxY - minSize.height);
  }
  if (edgeResizesBottom(edge)) {
    const proposed = snap(start.y + start.height + delta.dy);
    maxY = Math.max(Math.min(proposed, boundMaxY), minY + minSize.height);
  }

  return {
    x: minX,
    y: minY,
    width: Math.max(minSize.width, maxX - minX),
    height: Math.max(minSize.height, maxY - minY),
  };
}

/** Returns the moving point on `rect` corresponding to `edge` for drawing live Shift-snap grid crosshairs. */
export function activeSnapGuidePoint(rect: StoredRect, edge: ResizeEdge): Point {
  const x = edgeResizesLeft(edge) ? rect.x : edgeResizesRight(edge) ? rect.x + rect.width : rect.x;
  const y = edgeResizesTop(edge) ? rect.y : edgeResizesBottom(edge) ? rect.y + rect.height : rect.y;
  return { x, y };
}

/** Adapts an expanded Browser card window to the usable canvas bounds. */
export function adaptedBrowserExpandedFrame(stored: StoredRect | null, usableSize: Size): StoredRect {
  const minW = Math.min(MIN_BROWSER_EXPANDED_SIZE.width, Math.max(320, usableSize.width - 24));
  const minH = Math.min(MIN_BROWSER_EXPANDED_SIZE.height, Math.max(260, usableSize.height - 24));
  const maxW = Math.max(minW, usableSize.width - 24);
  const maxH = Math.max(minH, usableSize.height - 24);

  const base: StoredRect = stored ?? {
    x: (usableSize.width - Math.min(DEFAULT_BROWSER_EXPANDED_SIZE.width, maxW)) / 2,
    y: Math.max(48, (usableSize.height - Math.min(DEFAULT_BROWSER_EXPANDED_SIZE.height, maxH)) / 2),
    width: Math.min(DEFAULT_BROWSER_EXPANDED_SIZE.width, maxW),
    height: Math.min(DEFAULT_BROWSER_EXPANDED_SIZE.height, maxH),
  };

  const width = Math.min(Math.max(base.width, minW), maxW);
  const height = Math.min(Math.max(base.height, minH), maxH);
  const maxX = Math.max(12, usableSize.width - width - 12);
  const maxY = Math.max(12, usableSize.height - height - 12);

  return {
    x: Math.min(Math.max(base.x, 12), maxX),
    y: Math.min(Math.max(base.y, 12), maxY),
    width,
    height,
  };
}

/** Non-destructively adapts the master-list floating panel to the usable display bounds. */
export function adaptedMasterListFrame(stored: StoredRect, usableSize: Size): StoredRect {
  if (usableSize.width <= 0 || usableSize.height <= 0) return { ...stored };
  const minW = Math.min(MIN_MASTER_LIST_SIZE.width, Math.max(180, usableSize.width - 16));
  const minH = Math.min(MIN_MASTER_LIST_SIZE.height, Math.max(160, usableSize.height - 16));
  const maxW = Math.max(minW, usableSize.width - SCREEN_MARGIN * 2);
  const maxH = Math.max(minH, usableSize.height - SCREEN_MARGIN * 2);

  const width = Math.min(Math.max(stored.width, minW), maxW);
  const height = Math.min(Math.max(stored.height, minH), maxH);
  const maxX = Math.max(SCREEN_MARGIN, usableSize.width - width - SCREEN_MARGIN);
  const maxY = Math.max(SCREEN_MARGIN, usableSize.height - height - SCREEN_MARGIN);

  return {
    x: Math.min(Math.max(stored.x, SCREEN_MARGIN), maxX),
    y: Math.min(Math.max(stored.y, SCREEN_MARGIN), maxY),
    width,
    height,
  };
}

/** Non-destructively adapts the shared floating Card Editor panel to usable display bounds. */
export function adaptedEditorFrame(stored: StoredRect | null, usableSize: Size): StoredRect {
  const defaultSize = { width: 540, height: 630 };
  const minW = Math.min(420, Math.max(320, usableSize.width - 24));
  const minH = Math.min(440, Math.max(320, usableSize.height - 24));
  const maxW = Math.max(minW, usableSize.width - 24);
  const maxH = Math.max(minH, usableSize.height - 24);

  const base: StoredRect = stored ?? {
    x: (usableSize.width - defaultSize.width) / 2,
    y: (usableSize.height - defaultSize.height) / 2,
    width: defaultSize.width,
    height: defaultSize.height,
  };

  const width = Math.min(Math.max(base.width, minW), maxW);
  const height = Math.min(Math.max(base.height, minH), maxH);
  const maxX = Math.max(12, usableSize.width - width - 12);
  const maxY = Math.max(12, usableSize.height - height - 12);

  return {
    x: Math.min(Math.max(base.x, 12), maxX),
    y: Math.min(Math.max(base.y, 12), maxY),
    width,
    height,
  };
}

/**
 * Places the Card Editor cleanly beside the edited/newly created card (Right → Left → Below → Above)
 * so the user can see their live card update while editing without covering it.
 */
export function contextualEditorFrame(
  near: StoredRect,
  preferredSize: Size,
  usableSize: Size,
  gap = 14,
  margin = 12
): StoredRect {
  const minW = Math.min(420, Math.max(320, usableSize.width - margin * 2));
  const minH = Math.min(440, Math.max(320, usableSize.height - margin * 2));
  const width = Math.min(Math.max(preferredSize.width, minW), Math.max(minW, usableSize.width - margin * 2));
  const height = Math.min(Math.max(preferredSize.height, minH), Math.max(minH, usableSize.height - margin * 2));

  const clampX = (x: number) => Math.min(Math.max(x, margin), Math.max(margin, usableSize.width - width - margin));
  const clampY = (y: number) => Math.min(Math.max(y, margin), Math.max(margin, usableSize.height - height - margin));

  // 1. Right of card
  const rightX = near.x + near.width + gap;
  if (rightX + width <= usableSize.width - margin) {
    return { x: rightX, y: clampY(near.y), width, height };
  }
  // 2. Left of card
  const leftX = near.x - gap - width;
  if (leftX >= margin) {
    return { x: leftX, y: clampY(near.y), width, height };
  }
  // 3. Below card
  const belowY = near.y + near.height + gap;
  if (belowY + height <= usableSize.height - margin) {
    return { x: clampX(near.x), y: belowY, width, height };
  }
  // 4. Above card
  const aboveY = near.y - gap - height;
  if (aboveY >= margin) {
    return { x: clampX(near.x), y: aboveY, width, height };
  }
  // 5. Fallback: pick whichever side leaves more room, clamped cleanly on screen
  const spaceRight = usableSize.width - (near.x + near.width);
  const spaceLeft = near.x;
  const x = spaceRight >= spaceLeft ? clampX(rightX) : clampX(leftX);
  return { x, y: clampY(near.y), width, height };
}

export function defaultMasterListFrame(usableSize: Size): StoredRect {
  const width = Math.min(
    DEFAULT_MASTER_LIST_SIZE.width,
    Math.max(MIN_MASTER_LIST_SIZE.width, usableSize.width - 32)
  );
  const height = Math.min(
    DEFAULT_MASTER_LIST_SIZE.height,
    Math.max(MIN_MASTER_LIST_SIZE.height, usableSize.height - 96)
  );
  const x = Math.max(24, usableSize.width - width - 32);
  const y = 48;
  return adaptedMasterListFrame({ x, y, width, height }, usableSize);
}

/** Computes a reachable starting position for a newly created dedicated card with small cascade offsets. */
export function nextNewCardFrame(
  creationIndex: number,
  usableSize: Size,
  masterListFrame: StoredRect
): StoredRect {
  const step = 32;
  const slot = creationIndex % 10;
  const columnOffset = (Math.floor(creationIndex / 10) % 3) * 64;

  const baseX = masterListFrame.x > DEFAULT_CARD_SIZE.width + 80 ? 48 : 32;
  const baseY = 64;

  return adaptedCardFrame(
    {
      x: baseX + slot * step + columnOffset,
      y: baseY + slot * step,
      width: DEFAULT_CARD_SIZE.width,
      height: DEFAULT_CARD_SIZE.height,
    },
    usableSize
  );
}

/** Positions a hover description popover immediately below its card, flipping above if near bottom edge. */
export function floatingDescriptionFrame(
  cardFrame: StoredRect,
  preferredSize: Size,
  usableSize: Size,
  gap = 6
): StoredRect {
  const width = Math.min(preferredSize.width, Math.max(160, usableSize.width - 16));
  const height = Math.min(preferredSize.height, Math.max(60, usableSize.height - 16));

  const belowY = cardFrame.y + cardFrame.height + gap;
  const aboveY = cardFrame.y - gap - height;

  let y: number;
  if (belowY + height <= usableSize.height - SCREEN_MARGIN) {
    y = belowY;
  } else if (aboveY >= SCREEN_MARGIN) {
    y = aboveY;
  } else {
    const roomBelow = usableSize.height - (cardFrame.y + cardFrame.height);
    const roomAbove = cardFrame.y;
    y =
      roomBelow >= roomAbove
        ? Math.max(SCREEN_MARGIN, usableSize.height - height - SCREEN_MARGIN)
        : SCREEN_MARGIN;
  }

  const maxX = Math.max(SCREEN_MARGIN, usableSize.width - width - SCREEN_MARGIN);
  const x = Math.min(Math.max(cardFrame.x, SCREEN_MARGIN), maxX);
  return { x, y, width, height };
}

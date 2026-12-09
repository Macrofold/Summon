// Shared movable & 8-edge-resizable floating Inspector shell for every editable canvas element
// (Cards, Spatial Zones, and future composable elements). Powered by `useFloatingWindowFrame`
// for 120 Hz GPU-only drag, Shift-to-grid snap, and zero-flicker frame commits.

import React, { useCallback } from 'react';
import { adaptedEditorFrame } from '../../../shared/geometryAdapter';
import { StoredRect } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { useFloatingWindowFrame } from '../../hooks/useFloatingWindowFrame';
import { OverlayFocusedSurface, useCanvasStore } from '../../store/useCanvasStore';
import { EdgeResizeOverlay } from '../EdgeResizeOverlay';

export interface InspectorShellProps {
  surface: OverlayFocusedSurface;
  headerTitle: string;
  typeBadgeLabel?: string;
  headerIcon?: React.ReactNode;
  leadingHeader?: React.ReactNode;
  trailingHeader?: React.ReactNode;
  deleteLabel: string;
  onDelete: () => void;
  footerCenter?: React.ReactNode;
  onClose: () => void;
  minSize?: { width: number; height: number };
  children: React.ReactNode;
}

export const InspectorShell: React.FC<InspectorShellProps> = ({
  surface,
  headerTitle,
  typeBadgeLabel,
  headerIcon,
  leadingHeader,
  trailingHeader,
  deleteLabel,
  onDelete,
  footerCenter,
  onClose,
  minSize = { width: 420, height: 440 },
  children,
}) => {
  const usableSize = useCanvasStore((s) => s.usableSize);
  const storedEditorFrame = useCanvasStore((s) => s.settings.editorFrame);
  const activeEditorAnchorFrame = useCanvasStore((s) => s.activeEditorAnchorFrame);
  const clearActiveEditorAnchorFrame = useCanvasStore((s) => s.clearActiveEditorAnchorFrame);
  const mutate = useCanvasStore((s) => s.mutate);

  const adapted = adaptedEditorFrame(activeEditorAnchorFrame ?? storedEditorFrame, usableSize);

  const handleCommitFrame = useCallback(
    async (finalFrame: StoredRect) => {
      const res = await mutate({
        type: 'updatePortableSettings',
        patch: { editorFrame: finalFrame },
      });
      return res.ok;
    },
    [mutate]
  );

  const { panelRef, activeFrame, headerDragHandlers, onResizePreview, onResizeCommit } =
    useFloatingWindowFrame({
      adaptedFrame: adapted,
      usableSize,
      margin: 12,
      onBeforeCommit: clearActiveEditorAnchorFrame,
      onCommitFrame: handleCommitFrame,
    });

  return (
    <div
      ref={panelRef}
      className="summon-panel"
      style={{
        position: 'absolute',
        left: 0,
        top: 0,
        transform: `translate3d(${activeFrame.x}px, ${activeFrame.y}px, 0)`,
        width: activeFrame.width,
        height: activeFrame.height,
        zIndex: 620,
        display: 'flex',
        flexDirection: 'column',
        overflow: 'hidden',
        boxShadow: '0 22px 54px rgba(0, 0, 0, 0.56), 0 4px 14px rgba(0, 0, 0, 0.32)',
      }}
      onPointerDown={(e) => {
        e.stopPropagation();
        useCanvasStore.getState().focusSurface(surface);
      }}
    >
      {/* Draggable Header */}
      <div
        style={{
          height: 44,
          padding: '0 12px',
          background: 'var(--bg-header)',
          borderBottom: '1px solid var(--border)',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'space-between',
          gap: 8,
          cursor: 'grab',
          flexShrink: 0,
        }}
        {...headerDragHandlers}
      >
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, minWidth: 0 }}>
          {leadingHeader}
          {headerIcon}
          <strong
            style={{
              fontSize: 13.5,
              fontFamily: 'var(--font-title)',
              whiteSpace: 'nowrap',
              overflow: 'hidden',
              textOverflow: 'ellipsis',
            }}
          >
            {headerTitle}
          </strong>
          {typeBadgeLabel && (
            <span
              style={{
                fontSize: 9.5,
                fontWeight: 600,
                letterSpacing: '0.06em',
                textTransform: 'uppercase',
                fontFamily: 'var(--font-mono, monospace)',
                color: 'var(--icon-accent, var(--accent))',
                background: 'color-mix(in srgb, var(--icon-accent, var(--accent)) 14%, transparent)',
                border: '1px solid color-mix(in srgb, var(--icon-accent, var(--accent)) 32%, transparent)',
                borderRadius: 5,
                padding: '2px 6px',
                flexShrink: 0,
              }}
            >
              {typeBadgeLabel}
            </span>
          )}
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: 6, flexShrink: 0 }}>
          {trailingHeader}
          <button
            type="button"
            className="summon-icon-btn"
            title="Close editor (Esc)"
            onClick={onClose}
          >
            <IconGlyph lucideName="X" size={16} />
          </button>
        </div>
      </div>

      {/* Scrollable Inspector Body */}
      <div
        style={{
          flex: 1,
          overflowY: 'auto',
          padding: 14,
          display: 'flex',
          flexDirection: 'column',
          gap: 14,
        }}
      >
        {children}
      </div>

      {/* Footer Bar */}
      <div
        style={{
          padding: '10px 14px',
          background: 'var(--bg-header)',
          borderTop: '1px solid var(--border)',
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center',
          gap: 8,
          flexShrink: 0,
        }}
      >
        <button type="button" className="summon-btn danger" onClick={onDelete}>
          {deleteLabel}
        </button>

        {footerCenter}

        <button type="button" className="summon-btn primary" onClick={onClose}>
          Done
        </button>
      </div>

      <EdgeResizeOverlay
        frame={activeFrame}
        minSize={minSize}
        usableSize={usableSize}
        onResizePreview={onResizePreview}
        onResizeCommit={onResizeCommit}
      />
    </div>
  );
};

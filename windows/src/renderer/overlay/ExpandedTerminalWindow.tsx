// Movable, 8-edge-resizable floating Pop-Out Terminal Window for Windows.
// Uses shared `useFloatingWindowFrame` for 120 Hz GPU-only drag (zero xterm.js re-renders during drag).

import React, { useState } from 'react';
import { Card, StoredRect } from '../../shared/types';
import { IconGlyph } from '../components/IconGlyph';
import { useFloatingWindowFrame } from '../hooks/useFloatingWindowFrame';
import { useCanvasStore } from '../store/useCanvasStore';
import { EdgeResizeOverlay } from './EdgeResizeOverlay';
import { EmbeddedTerminal } from './EmbeddedTerminal';

export interface ExpandedTerminalWindowProps {
  card: Card;
  onMinimize: () => void;
  onCloseAndStop: () => void;
}

export const ExpandedTerminalWindow: React.FC<ExpandedTerminalWindowProps> = ({
  card,
  onMinimize,
  onCloseAndStop,
}) => {
  const usableSize = useCanvasStore((s) => s.usableSize);
  const mutate = useCanvasStore((s) => s.mutate);
  const openCardEditor = useCanvasStore((s) => s.openCardEditor);
  const focusSurface = useCanvasStore((s) => s.focusSurface);
  const isFocusedSurface = useCanvasStore(
    (s) => s.focusedSurface.kind === 'expandedTerminal' && s.focusedSurface.cardId === card.id
  );
  const termState = useCanvasStore((s) => s.terminalStatesByCardId[card.id]);

  const defaultW = Math.min(720, Math.max(440, usableSize.width - 36));
  const defaultH = Math.min(460, Math.max(300, usableSize.height - 64));
  const [frame, setFrame] = useState<StoredRect>(() => ({
    x: Math.max(12, Math.round((usableSize.width - defaultW) / 2)),
    y: Math.max(56, Math.round((usableSize.height - defaultH) / 2)),
    width: defaultW,
    height: defaultH,
  }));

  const clampedW = Math.min(Math.max(420, frame.width), Math.max(420, usableSize.width - 24));
  const clampedH = Math.min(Math.max(280, frame.height), Math.max(280, usableSize.height - 24));
  const adaptedFrame: StoredRect = {
    x: Math.min(Math.max(12, frame.x), Math.max(12, usableSize.width - clampedW - 12)),
    y: Math.min(Math.max(12, frame.y), Math.max(12, usableSize.height - clampedH - 12)),
    width: clampedW,
    height: clampedH,
  };

  const { panelRef, activeFrame, headerDragHandlers, onResizePreview, onResizeCommit } =
    useFloatingWindowFrame({
      adaptedFrame,
      usableSize,
      margin: 12,
      onCommitFrame: (next) => setFrame(next),
    });

  return (
    <div
      ref={panelRef}
      className="summon-panel"
      style={{
        position: 'fixed',
        left: 0,
        top: 0,
        transform: `translate3d(${activeFrame.x}px, ${activeFrame.y}px, 0)`,
        width: activeFrame.width,
        height: activeFrame.height,
        zIndex: isFocusedSurface ? 642 : 632,
        display: 'flex',
        flexDirection: 'column',
        overflow: 'hidden',
        boxShadow: isFocusedSurface
          ? '0 24px 54px rgba(0,0,0,0.42), 0 6px 18px rgba(0,0,0,0.22)'
          : '0 14px 32px rgba(0,0,0,0.28)',
      }}
      onPointerDownCapture={() => focusSurface({ kind: 'expandedTerminal', cardId: card.id })}
      onPointerDown={(e) => e.stopPropagation()}
    >
      {/* Header Bar */}
      <div
        style={{
          padding: '8px 12px',
          background: 'var(--bg-header)',
          borderBottom: '1px solid var(--border)',
          display: 'flex',
          alignItems: 'center',
          gap: 8,
          cursor: 'grab',
          userSelect: 'none',
        }}
        {...headerDragHandlers}
      >
        <IconGlyph lucideName="Terminal" size={14} style={{ flexShrink: 0 }} />
        <span style={{ fontWeight: 600, fontSize: 13, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
          {card.title.trim() || 'Terminal'}
        </span>
        {termState?.running && (
          <span
            style={{
              fontSize: 10,
              fontWeight: 600,
              padding: '1px 6px',
              borderRadius: 99,
              background: 'rgba(34,197,94,0.16)',
              color: '#22c55e',
            }}
          >
            {termState.processName || 'Running'}
          </span>
        )}
        <div style={{ flex: 1 }} />
        <button
          type="button"
          className="summon-btn"
          style={{ fontSize: 11, padding: '2px 7px' }}
          title="Dock terminal directly onto canvas card"
          onClick={() => {
            void mutate({ type: 'updateCard', cardId: card.id, patch: { showMiniTerminalOnCard: true } });
            onMinimize();
          }}
        >
          Dock to Card
        </button>
        <button
          type="button"
          className="summon-icon-btn"
          title="Pin to desktop"
          onClick={async () => {
            const res = await window.summon.pinToggle(card.id);
            if (res.ok && res.pinned) {
              onMinimize();
            }
          }}
        >
          <IconGlyph lucideName="Pin" size={13} />
        </button>
        <button
          type="button"
          className="summon-icon-btn"
          title="Edit terminal settings"
          onClick={() => openCardEditor(card.id)}
        >
          <IconGlyph lucideName="SlidersHorizontal" size={13} />
        </button>
        <button
          type="button"
          className="summon-icon-btn"
          title="Minimize to card (keeps process running)"
          onClick={onMinimize}
        >
          <IconGlyph lucideName="Minus" size={13} />
        </button>
        <button
          type="button"
          className="summon-icon-btn"
          title="Close & stop terminal"
          onClick={onCloseAndStop}
        >
          <IconGlyph lucideName="X" size={13} />
        </button>
      </div>

      {/* Live xterm.js PTY host */}
      <div style={{ flex: 1, minHeight: 0, padding: 8, display: 'flex' }}>
        <EmbeddedTerminal cardId={card.id} autoStartShellIfStopped />
      </div>

      <EdgeResizeOverlay
        frame={activeFrame}
        minSize={{ width: 420, height: 280 }}
        usableSize={usableSize}
        onResizePreview={onResizePreview}
        onResizeCommit={onResizeCommit}
      />
    </div>
  );
};

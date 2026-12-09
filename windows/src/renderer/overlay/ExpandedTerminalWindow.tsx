// Movable, 8-edge-resizable floating Pop-Out Terminal Window for Windows (fixes non-Mini Terminal cards having no reachable UI).

import React, { useRef, useState } from 'react';
import { clampedSnappedOrigin } from '../../shared/geometryAdapter';
import { Card, StoredRect } from '../../shared/types';
import { IconGlyph } from '../components/IconGlyph';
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
  const setActiveSnapGuide = useCanvasStore((s) => s.setActiveSnapGuide);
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

  const dragRef = useRef<{ startX: number; startY: number; ox: number; oy: number } | null>(null);
  const clampedW = Math.min(Math.max(420, frame.width), Math.max(420, usableSize.width - 24));
  const clampedH = Math.min(Math.max(280, frame.height), Math.max(280, usableSize.height - 24));
  const posX = Math.min(Math.max(12, frame.x), Math.max(12, usableSize.width - clampedW - 12));
  const posY = Math.min(Math.max(12, frame.y), Math.max(12, usableSize.height - clampedH - 12));

  return (
    <div
      className="summon-panel"
      style={{
        position: 'fixed',
        left: 0,
        top: 0,
        transform: `translate3d(${posX}px, ${posY}px, 0)`,
        width: clampedW,
        height: clampedH,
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
        onPointerDown={(e) => {
          if (e.button !== 0 || (e.target as HTMLElement).closest('button')) return;
          e.stopPropagation();
          e.currentTarget.setPointerCapture(e.pointerId);
          dragRef.current = { startX: e.clientX, startY: e.clientY, ox: posX, oy: posY };
        }}
        onPointerMove={(e) => {
          const d = dragRef.current;
          if (!d) return;
          const shouldSnap = !(useCanvasStore.getState().shiftHeld || e.shiftKey);
          const snapped = clampedSnappedOrigin(
            { x: d.ox + (e.clientX - d.startX), y: d.oy + (e.clientY - d.startY) },
            { width: clampedW, height: clampedH },
            usableSize,
            shouldSnap,
            12
          );
          setActiveSnapGuide(shouldSnap ? { x: snapped.x, y: snapped.y } : null);
          setFrame((prev) => ({ ...prev, x: snapped.x, y: snapped.y }));
        }}
        onPointerUp={() => {
          dragRef.current = null;
          setActiveSnapGuide(null);
        }}
        onPointerCancel={() => {
          dragRef.current = null;
          setActiveSnapGuide(null);
        }}
      >
        <button
          type="button"
          title="Close & stop terminal"
          onClick={onCloseAndStop}
          style={{
            width: 14,
            height: 14,
            borderRadius: 99,
            border: 'none',
            background: '#ff5f57',
            color: 'rgba(0,0,0,0.65)',
            fontSize: 9,
            fontWeight: 700,
            display: 'inline-flex',
            alignItems: 'center',
            justifyContent: 'center',
            padding: 0,
          }}
        >
          ×
        </button>
        <button
          type="button"
          title="Minimize to card (keeps process running)"
          onClick={onMinimize}
          style={{
            width: 14,
            height: 14,
            borderRadius: 99,
            border: 'none',
            background: '#febc2e',
            color: 'rgba(0,0,0,0.65)',
            fontSize: 9,
            fontWeight: 700,
            display: 'inline-flex',
            alignItems: 'center',
            justifyContent: 'center',
            padding: 0,
          }}
        >
          −
        </button>

        <IconGlyph lucideName="Terminal" size={14} />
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
          className="summon-btn"
          style={{ fontSize: 11, padding: '2px 7px' }}
          onClick={() => void window.summon.pinToggle(card.id)}
        >
          Pin
        </button>
        <button
          type="button"
          className="summon-btn"
          style={{ fontSize: 11, padding: '2px 7px' }}
          onClick={() => openCardEditor(card.id)}
        >
          Edit
        </button>
      </div>

      {/* Live xterm.js PTY host */}
      <div style={{ flex: 1, minHeight: 0, padding: 8, display: 'flex' }}>
        <EmbeddedTerminal cardId={card.id} autoStartShellIfStopped />
      </div>

      <EdgeResizeOverlay
        frame={{ x: posX, y: posY, width: clampedW, height: clampedH }}
        minSize={{ width: 420, height: 280 }}
        usableSize={usableSize}
        onResizePreview={(next) => setFrame(next)}
        onResizeCommit={(next) => setFrame(next)}
      />
    </div>
  );
};

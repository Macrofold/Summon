// Self-contained floating AI Quick Chat Window (`EXP07`, `OQ-AI-06`).
// Reuses `EmbeddedTerminal` (node-pty + xterm.js) and registers with browserManager occlusion.

import React, { useEffect } from 'react';
import { AIChatPayload, Card } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { EmbeddedTerminal } from '../EmbeddedTerminal';

export interface AIQuickChatWindowProps {
  card: Card;
  onMinimize: () => void;
  onEndAndCleanUp: () => void;
}

export const AIQuickChatWindow: React.FC<AIQuickChatWindowProps> = ({
  card,
  onMinimize,
  onEndAndCleanUp,
}) => {
  const payload = (card.typePayload as AIChatPayload | null) ?? null;

  useEffect(() => {
    // Launch interactive agent command inside the card's persistent terminal session if idle
    const cmd =
      payload?.providerId === 'agent:codex'
        ? payload.modelId && payload.modelId !== 'default'
          ? `codex -m ${payload.modelId}`
          : 'codex'
        : payload?.providerId === 'agent:gemini'
          ? payload.modelId && payload.modelId !== 'default'
            ? `gemini -m ${payload.modelId}`
            : 'gemini'
          : payload?.modelId && payload.modelId !== 'default'
            ? `claude --model ${payload.modelId}`
            : 'claude';

    void window.summon.termResolveConfig(card.id).then((cfg) =>
      window.summon.termRunIfIdle({
        cardId: card.id,
        effectiveDirectory: payload?.workingDirectory || cfg.effectiveDirectory,
        effectiveShell: cfg.effectiveShell,
        command: cmd,
      }),
    );
  }, [card.id, payload?.providerId, payload?.modelId, payload?.workingDirectory]);

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 865,
        background: 'rgba(0,0,0,0.40)',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: 20,
      }}
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) onMinimize();
      }}
    >
      <div
        className="summon-panel"
        style={{
          width: Math.max(460, payload?.expandedFrame?.width ?? 780),
          height: Math.max(340, payload?.expandedFrame?.height ?? 560),
          maxWidth: '94vw',
          maxHeight: '88vh',
          display: 'flex',
          flexDirection: 'column',
          overflow: 'hidden',
        }}
        onPointerDown={(e) => e.stopPropagation()}
      >
        <div
          style={{
            padding: '9px 12px',
            background: 'var(--bg-header)',
            borderBottom: '1px solid var(--border)',
            display: 'flex',
            alignItems: 'center',
            gap: 8,
          }}
        >
          <button
            type="button"
            className="summon-icon-btn"
            title="End & Clean Up session"
            onClick={async () => {
              await window.summon.termTerminate(card.id);
              onEndAndCleanUp();
            }}
          >
            <IconGlyph lucideName="X" size={14} />
          </button>
          <button type="button" className="summon-icon-btn" title="Minimize (keeps session running)" onClick={onMinimize}>
            <IconGlyph lucideName="Minus" size={14} />
          </button>

          <strong style={{ fontSize: 13 }}>{card.title}</strong>
          <span
            style={{
              fontSize: 11,
              color: 'var(--text-secondary)',
              padding: '1px 7px',
              borderRadius: 99,
              background: 'var(--bg-subtle)',
              border: '1px solid var(--border)',
            }}
          >
            {payload ? `${payload.providerId} · ${payload.modelId}` : 'AI Quick Chat'}
          </span>

          <div style={{ flex: 1 }} />

          <button
            type="button"
            className="summon-btn"
            style={{ padding: '3px 8px', fontSize: 11.5 }}
            onClick={() =>
              void window.summon.termResolveConfig(card.id).then((cfg) =>
                window.summon.termRestart({
                  cardId: card.id,
                  effectiveDirectory: payload?.workingDirectory || cfg.effectiveDirectory,
                  effectiveShell: cfg.effectiveShell,
                  cols: 100,
                  rows: 30,
                }),
              )
            }
          >
            New Session
          </button>

          <button
            type="button"
            className="summon-icon-btn"
            title="Pin Quick Chat"
            onClick={() => void window.summon.pinToggle(card.id)}
          >
            <IconGlyph lucideName="Pin" size={13} />
          </button>
        </div>

        <div style={{ flex: 1, minHeight: 0, padding: 8 }}>
          <EmbeddedTerminal cardId={card.id} />
        </div>
      </div>
    </div>
  );
};

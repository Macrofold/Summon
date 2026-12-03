// Self-contained floating AI Quick Chat Window (`EXP07`, `OQ-AI-06`).
// Reuses `EmbeddedTerminal` (node-pty + xterm.js) and registers with browserManager occlusion.

import React, { useCallback, useEffect } from 'react';
import { AIChatPayload, Card, canonicalizeAIProviderId } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { useCanvasStore } from '../../store/useCanvasStore';
import { EmbeddedTerminal } from '../EmbeddedTerminal';

const SAFE_MODEL_ID_RE = /^[A-Za-z0-9._:/-]{1,80}$/;

export function buildSafeQuickChatCommand(
  payload: AIChatPayload | null,
  customAgents: ReadonlyArray<{ id: string; executable: string }>
): string {
  const providerId = canonicalizeAIProviderId(payload?.providerId ?? 'agent:claude-code');
  const rawModel = (payload?.modelId ?? '').trim();
  const safeModel = rawModel && rawModel !== 'default' && SAFE_MODEL_ID_RE.test(rawModel) ? rawModel : '';

  if (providerId === 'agent:codex') {
    return safeModel ? `codex -m ${safeModel}` : 'codex';
  }
  if (providerId === 'agent:gemini') {
    return safeModel ? `gemini -m ${safeModel}` : 'gemini';
  }
  if (providerId.startsWith('agent:custom:')) {
    const customId = providerId.slice('agent:custom:'.length);
    const custom = customAgents.find((c) => c.id === customId);
    const exe = custom?.executable?.trim() ?? '';
    if (exe && /^[A-Za-z0-9._:\\/-]{1,120}$/.test(exe)) {
      return exe.includes(' ') ? `"${exe}"` : exe;
    }
  }
  return safeModel ? `claude --model ${safeModel}` : 'claude';
}

export function expandHomeDirectory(rawDir: string | undefined, homeDir: string, fallbackDir: string): string {
  const trimmed = (rawDir ?? '').trim();
  if (!trimmed) return fallbackDir;
  if (trimmed === '~') return homeDir || fallbackDir;
  if (trimmed.startsWith('~/') || trimmed.startsWith('~\\')) {
    return `${homeDir}${trimmed.slice(1)}`;
  }
  return trimmed;
}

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
  const customAgents = useCanvasStore((s) => s.local.customCLIAgents ?? []);
  const payload = (card.typePayload as AIChatPayload | null) ?? null;

  const launchAgentSession = useCallback(async (restartFirst: boolean) => {
    const existing = restartFirst
      ? null
      : await window.summon.termGetState?.(card.id).catch(() => null);
    // Reopening a minimized live chat session MUST preserve the running conversation without re-sending initialPrompt
    if (!restartFirst && existing?.started) {
      return;
    }

    const cmd = buildSafeQuickChatCommand(payload, customAgents);
    const cfg = await window.summon.termResolveConfig(card.id);
    const effectiveDirectory = expandHomeDirectory(
      payload?.workingDirectory,
      cfg.homeDirectory,
      cfg.effectiveDirectory
    );
    if (restartFirst) {
      await window.summon.termRestart({
        cardId: card.id,
        effectiveDirectory,
        effectiveShell: cfg.effectiveShell,
        cols: 100,
        rows: 30,
      });
    }
    const runRes = await window.summon.termRunIfIdle({
      cardId: card.id,
      effectiveDirectory,
      effectiveShell: cfg.effectiveShell,
      command: cmd,
    });
    const initPrompt = payload?.initialPrompt?.trim();
    if (initPrompt && runRes.ok && !runRes.busy) {
      setTimeout(() => {
        void window.summon.termWrite(card.id, `${initPrompt}\r`);
      }, 900);
    }
  }, [card.id, customAgents, payload]);

  useEffect(() => {
    void launchAgentSession(false);
  }, [launchAgentSession]);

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
        onPointerDown={(e) => {
          e.stopPropagation();
          useCanvasStore.getState().focusSurface({ kind: 'aiChatWindow', cardId: card.id });
        }}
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
            onClick={() => void launchAgentSession(true)}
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
          <EmbeddedTerminal cardId={card.id} autoStartShellIfStopped={false} autoFocus />
        </div>
      </div>
    </div>
  );
};

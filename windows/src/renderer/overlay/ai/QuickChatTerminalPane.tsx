// Reusable live interactive CLI PTY terminal pane for AI Quick Chat cards on Windows.
// Handles WSL distro shell routing, preserves live sessions across minimize/reopen,
// and cleanly cancels any pending initial-prompt write timer on unmount.

import React, { useCallback, useEffect, useRef } from 'react';
import { buildSafeQuickChatCommand, expandHomeDirectory } from '../../../shared/aiHelpers';
import { AIChatPayload, Card, canonicalizeAIProviderId } from '../../../shared/types';
import { useCanvasStore } from '../../store/useCanvasStore';
import { EmbeddedTerminal } from '../EmbeddedTerminal';

export interface QuickChatTerminalPaneProps {
  card: Card;
  restartNonce?: number;
}

export const QuickChatTerminalPane: React.FC<QuickChatTerminalPaneProps> = ({
  card,
  restartNonce = 0,
}) => {
  const customAgents = useCanvasStore((s) => s.local.customCLIAgents ?? []);
  const worktreePath = useCanvasStore((s) => s.aiTaskStatesByCardId[card.id]?.worktree?.worktreePath ?? null);
  const payload = (card.typePayload as AIChatPayload | null) ?? null;
  const initTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const lastRestartNonceRef = useRef(restartNonce);

  const launchAgentSession = useCallback(
    async (restartFirst: boolean, cancelledRef: { current: boolean }) => {
      if (initTimerRef.current) {
        clearTimeout(initTimerRef.current);
        initTimerRef.current = null;
      }

      const existing = restartFirst
        ? null
        : await window.summon.termGetState?.(card.id).catch(() => null);
      if (cancelledRef.current) return;
      if (!restartFirst && existing?.started) {
        return;
      }

      const cmd = buildSafeQuickChatCommand(payload, customAgents);
      const [cfg, reg] = await Promise.all([
        window.summon.termResolveConfig(card.id),
        window.summon.aiGetRegistry?.().catch(() => null) ?? Promise.resolve(null),
      ]);
      if (cancelledRef.current) return;

      const canonicalProvider = canonicalizeAIProviderId(payload?.providerId ?? 'agent:claude-code');
      const detected = reg?.detectedCLIAgents.find((a) => a.id === canonicalProvider);
      const effectiveShell = detected?.wslDistro ? `wsl:${detected.wslDistro}` : cfg.effectiveShell;
      const effectiveDirectory =
        worktreePath ||
        expandHomeDirectory(
          payload?.workingDirectory,
          cfg.homeDirectory,
          cfg.effectiveDirectory
        );
      if (restartFirst) {
        await window.summon.termRestart({
          cardId: card.id,
          effectiveDirectory,
          effectiveShell,
          cols: 100,
          rows: 30,
        });
        if (cancelledRef.current) return;
      }
      const runRes = await window.summon.termRunIfIdle({
        cardId: card.id,
        effectiveDirectory,
        effectiveShell,
        command: cmd,
      });
      if (cancelledRef.current) return;
      const initPrompt = payload?.initialPrompt?.trim();
      if (initPrompt && runRes.ok && !runRes.busy) {
        initTimerRef.current = setTimeout(() => {
          initTimerRef.current = null;
          if (!cancelledRef.current) {
            void window.summon.termWrite(card.id, `${initPrompt}\r`);
          }
        }, 900);
      }
    },
    [card.id, customAgents, payload, worktreePath]
  );

  useEffect(() => {
    const cancelledRef = { current: false };
    const shouldRestart = restartNonce !== lastRestartNonceRef.current;
    lastRestartNonceRef.current = restartNonce;
    void launchAgentSession(shouldRestart, cancelledRef);
    return () => {
      cancelledRef.current = true;
      if (initTimerRef.current) {
        clearTimeout(initTimerRef.current);
        initTimerRef.current = null;
      }
    };
  }, [launchAgentSession, restartNonce]);

  return (
    <div style={{ flex: 1, minHeight: 0, padding: 8, display: 'flex', flexDirection: 'column' }}>
      <EmbeddedTerminal cardId={card.id} autoStartShellIfStopped={false} autoFocus />
    </div>
  );
};

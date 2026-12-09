// Interactive xterm.js terminal host shared by DedicatedCard mini-terminals & CardEditorModal.
// Fits exact (cols, rows) BEFORE starting ConPTY, applies exact Tokyo Night Dark/Light ANSI palettes,
// replays live scrollback on card <-> editor handoff, and implements Windows terminal keybindings.

import React, { useEffect, useRef, useState } from 'react';
import { Terminal } from '@xterm/xterm';
import { FitAddon } from '@xterm/addon-fit';
import { WebLinksAddon } from '@xterm/addon-web-links';
import '@xterm/xterm/css/xterm.css';
import { TERMINAL_ANSI_DARK, TERMINAL_ANSI_LIGHT } from '../../shared/themes';
import { useCanvasStore } from '../store/useCanvasStore';
import { useResolvedTheme } from '../theme/ThemeProvider';

/**
 * Isolated experiment `EXP-W1-XTERM-RENDERER`: default to Chromium's DOM/Canvas renderer so
 * 8+ simultaneous mini-terminals never exhaust WebGL contexts. Toggle isolated here for A/B benchmarks.
 */
export const XTERM_RENDERER_STRATEGY: 'dom' = 'dom';

export interface EmbeddedTerminalProps {
  cardId: string;
  compact?: boolean;
  autoFocus?: boolean;
  /** Defaults to `true`. Pass `false` in `AIQuickChatWindow` which starts the session via `termRunIfIdle`. */
  autoStartShellIfStopped?: boolean;
}

export const EmbeddedTerminal: React.FC<EmbeddedTerminalProps> = ({
  cardId,
  compact = false,
  autoFocus = false,
  autoStartShellIfStopped = true,
}) => {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const termRef = useRef<Terminal | null>(null);
  const fitRef = useRef<FitAddon | null>(null);
  const startedRef = useRef(false);
  const [unavailableMsg, setUnavailableMsg] = useState<string | null>(null);

  const resolvedTheme = useResolvedTheme();
  const isDark = resolvedTheme.isDark;
  const ctrlCCopiesWhenSelected = useCanvasStore((s) => s.local.terminalCtrlCCopiesWhenSelected);
  const ctrlCCopiesRef = useRef(ctrlCCopiesWhenSelected);
  ctrlCCopiesRef.current = ctrlCCopiesWhenSelected;
  const autoFocusRef = useRef(autoFocus);
  autoFocusRef.current = autoFocus;

  useEffect(() => {
    const el = containerRef.current;
    if (!el) return;

    const palette = isDark ? TERMINAL_ANSI_DARK : TERMINAL_ANSI_LIGHT;
    const term = new Terminal({
      fontFamily: "'Cascadia Mono', 'Consolas', 'Courier New', monospace",
      fontSize: 11.5,
      lineHeight: 1.25,
      cursorBlink: true,
      scrollback: 3000,
      convertEol: false,
      theme: palette,
    });
    const fitAddon = new FitAddon();
    const linksAddon = new WebLinksAddon((_event, uri) => {
      void window.summon.browserOpenExternal(uri);
    });
    term.loadAddon(fitAddon);
    term.loadAddon(linksAddon);
    term.open(el);

    termRef.current = term;
    fitRef.current = fitAddon;
    startedRef.current = false;

    // Windows Terminal keybindings + strict isolation from Overlay shortcuts
    term.attachCustomKeyEventHandler((ev: KeyboardEvent) => {
      if (ev.type !== 'keydown') return true;
      const key = ev.key.toLowerCase();

      // Ctrl+Shift+C -> copy selection
      if (ev.ctrlKey && ev.shiftKey && !ev.altKey && key === 'c') {
        const sel = term.getSelection();
        if (sel) void window.summon.writePlainClipboard(sel);
        return false;
      }
      // Ctrl+Shift+V -> paste clipboard
      if (ev.ctrlKey && ev.shiftKey && !ev.altKey && key === 'v') {
        void window.summon.readPlainClipboard().then((txt) => {
          if (txt) term.paste(txt);
        });
        return false;
      }
      // Ctrl+C -> smart copy when text selected & enabled, otherwise SIGINT (\x03)
      if (ev.ctrlKey && !ev.shiftKey && !ev.altKey && key === 'c') {
        if (ctrlCCopiesRef.current && term.hasSelection()) {
          const sel = term.getSelection();
          if (sel) void window.summon.writePlainClipboard(sel);
          term.clearSelection();
          return false;
        }
        return true;
      }
      return true;
    });

    const dataDispose = term.onData((data) => {
      void window.summon.termWrite(cardId, data);
    });

    let cancelled = false;
    let readyForLiveOutput = false;
    let resizeDebounce: ReturnType<typeof setTimeout> | null = null;

    const unsubOutput = window.summon.onTermData((ev) => {
      if (readyForLiveOutput && ev.cardId === cardId) {
        term.write(ev.chunk);
      }
    });

    const startOrResize = async () => {
      if (cancelled || !containerRef.current) return;
      const rect = containerRef.current.getBoundingClientRect();
      if (rect.width < 32 || rect.height < 24) return;
      try {
        fitAddon.fit();
      } catch {
        return;
      }
      const cols = Math.max(10, term.cols);
      const rows = Math.max(3, term.rows);

      if (!startedRef.current) {
        startedRef.current = true;
        if (!autoStartShellIfStopped) {
          const existing = await window.summon.termGetState?.(cardId).catch(() => null);
          if (cancelled) return;
          if (existing?.started && existing.replayBuffer) {
            term.write(existing.replayBuffer);
          }
          readyForLiveOutput = true;
          void window.summon.termResize(cardId, cols, rows);
          if (autoFocusRef.current) term.focus();
          return;
        }
        const resolvedCfg = await window.summon.termResolveConfig(cardId);
        if (cancelled) return;
        const res = await window.summon.termEnsureStarted({
          cardId,
          effectiveDirectory: resolvedCfg.effectiveDirectory,
          effectiveShell: resolvedCfg.effectiveShell,
          cols,
          rows,
        });
        if (cancelled) return;
        if (!res.ok) {
          setUnavailableMsg(res.state.errorMessage ?? 'Terminal backend unavailable.');
          return;
        }
        setUnavailableMsg(null);
        if (res.replayBuffer) {
          term.write(res.replayBuffer);
        }
        // Enable live stream strictly AFTER replayBuffer is applied so in-flight chunks never print twice
        readyForLiveOutput = true;
        if (autoFocusRef.current) {
          term.focus();
        }
      } else {
        void window.summon.termResize(cardId, cols, rows);
      }
    };

    // Frame-1 accurate fit BEFORE starting PTY
    const observer = new ResizeObserver(() => {
      if (!startedRef.current) {
        void startOrResize();
      } else {
        if (resizeDebounce) clearTimeout(resizeDebounce);
        resizeDebounce = setTimeout(() => {
          void startOrResize();
        }, 40);
      }
    });
    observer.observe(el);
    requestAnimationFrame(() => {
      void startOrResize();
    });

    return () => {
      cancelled = true;
      readyForLiveOutput = false;
      if (resizeDebounce) clearTimeout(resizeDebounce);
      observer.disconnect();
      unsubOutput();
      dataDispose.dispose();
      term.dispose();
      termRef.current = null;
      fitRef.current = null;
      startedRef.current = false;
    };
  }, [cardId]);

  // Update ANSI colors live on Light/Dark switch without restarting PTY
  useEffect(() => {
    if (!termRef.current) return;
    termRef.current.options.theme = isDark ? TERMINAL_ANSI_DARK : TERMINAL_ANSI_LIGHT;
  }, [isDark]);

  const bgHex = isDark ? TERMINAL_ANSI_DARK.background : TERMINAL_ANSI_LIGHT.background;

  return (
    <div
      data-renderer-strategy={XTERM_RENDERER_STRATEGY}
      style={{
        width: '100%',
        height: '100%',
        background: bgHex,
        padding: compact ? '6px 8px' : '8px 10px',
        borderRadius: 8,
        position: 'relative',
        overflow: 'hidden',
      }}
      onPointerDown={(e) => {
        e.stopPropagation();
        termRef.current?.focus();
      }}
      onKeyDown={(e) => {
        // Allow Ctrl+W to propagate out of floating Expanded Terminal windows so Ctrl+W closes the window cleanly.
        if (!compact && e.ctrlKey && !e.altKey && !e.metaKey && !e.shiftKey && e.key.toLowerCase() === 'w') {
          return;
        }
        // Keep Escape, Enter, Space, arrows, Tab inside the live terminal
        e.stopPropagation();
      }}
    >
      <div ref={containerRef} className="summon-xterm-host" />
      {unavailableMsg && (
        <div
          style={{
            position: 'absolute',
            inset: 0,
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            padding: 12,
            textAlign: 'center',
            fontSize: 11.5,
            color: 'var(--text-secondary)',
            background: bgHex,
          }}
        >
          {unavailableMsg}
        </div>
      )}
    </div>
  );
};

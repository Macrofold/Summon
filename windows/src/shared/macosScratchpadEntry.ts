// Offline WKWebView entrypoint for macOS Summon Scratchpad cards.
// Shares the exact same TipTap extensions, GFM Markdown codec, keyboard shortcuts, and CSS
// as the Windows Electron Scratchpad editor, communicating with Swift via WKScriptMessageHandler.

import { Editor } from '@tiptap/core';
import {
  applyScratchpadLink,
  createScratchpadExtensions,
  getScratchpadActiveState,
  handleSmartMarkdownPaste,
  resolveLinkClickHref,
  runScratchpadCommand,
  type ScratchpadActiveState,
  type ScratchpadFormatCommand,
} from './scratchpadExtensions';
import {
  markdownToTiptapDoc,
  tiptapJsonToMarkdown,
} from './scratchpadMarkdownCodec';

interface HostThemePayload {
  markdown: string;
  isLocked: boolean;
  bgHex: string;
  fgHex: string;
  accentHex: string;
  isDark: boolean;
  fontSize: number;
  autoFocus?: boolean;
}

interface WebKitMessageHandler {
  postMessage(message: unknown): void;
}

declare global {
  interface Window {
    webkit?: {
      messageHandlers?: {
        summonScratchpad?: WebKitMessageHandler;
      };
    };
    summonScratchpad?: {
      initOrUpdate: (payload: HostThemePayload) => void;
      runCommand: (command: ScratchpadFormatCommand) => void;
      applyLink: (url: string, fallbackLabel?: string) => void;
      getSelectionForLink: () => { text: string; href: string };
      pastePlainText: (text: string) => void;
      focusEnd: () => void;
      blur: () => void;
    };
  }
}

function postToSwift(payload: Record<string, unknown>): void {
  try {
    window.webkit?.messageHandlers?.summonScratchpad?.postMessage(payload);
  } catch {
    // Ignore when running outside WKWebView
  }
}

function hexToRgba(hex: string, alpha: number): string {
  const clean = hex.replace('#', '').trim();
  if (clean.length !== 6) return `rgba(128, 128, 128, ${alpha})`;
  const r = parseInt(clean.slice(0, 2), 16);
  const g = parseInt(clean.slice(2, 4), 16);
  const b = parseInt(clean.slice(4, 6), 16);
  if ([r, g, b].some((v) => Number.isNaN(v))) return `rgba(128, 128, 128, ${alpha})`;
  return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

function applyThemeVars(payload: HostThemePayload): void {
  const root = document.documentElement;
  root.style.setProperty('--sp-bg', payload.bgHex || 'transparent');
  root.style.setProperty('--sp-fg', payload.fgHex || '#18181B');
  root.style.setProperty('--sp-accent', payload.accentHex || '#2563EB');
  root.style.setProperty('--sp-muted', hexToRgba(payload.fgHex, payload.isDark ? 0.44 : 0.42));
  root.style.setProperty('--sp-code-bg', hexToRgba(payload.fgHex, payload.isDark ? 0.11 : 0.065));
  root.style.setProperty('--sp-border', hexToRgba(payload.fgHex, payload.isDark ? 0.2 : 0.14));
  root.style.setProperty('--sp-header-bg', hexToRgba(payload.fgHex, payload.isDark ? 0.1 : 0.06));
  root.style.setProperty('--sp-checkbox-border', hexToRgba(payload.fgHex, payload.isDark ? 0.48 : 0.42));
  root.style.setProperty('--sp-selection-bg', hexToRgba(payload.accentHex, 0.2));
  root.style.setProperty('--sp-font-size', `${Math.max(10, Math.min(24, payload.fontSize || 12.5))}px`);
  root.style.colorScheme = payload.isDark ? 'dark' : 'light';
  document.body.style.background = payload.bgHex || 'transparent';
  document.body.style.color = payload.fgHex || '#18181B';
}

function activeStatesEqual(a: ScratchpadActiveState | null, b: ScratchpadActiveState): boolean {
  if (!a) return false;
  return (
    a.h1 === b.h1 &&
    a.h2 === b.h2 &&
    a.h3 === b.h3 &&
    a.bold === b.bold &&
    a.italic === b.italic &&
    a.underline === b.underline &&
    a.strike === b.strike &&
    a.code === b.code &&
    a.bulletList === b.bulletList &&
    a.orderedList === b.orderedList &&
    a.taskList === b.taskList &&
    a.blockquote === b.blockquote &&
    a.codeBlock === b.codeBlock &&
    a.link === b.link &&
    a.inTable === b.inTable
  );
}

const mountEl = document.getElementById('editor-root');
if (mountEl) {
  let isLocked = false;
  let lastSyncedMarkdown = '';
  let applyingExternalUpdate = false;
  let emitTimer: number | null = null;
  let lastActiveState: ScratchpadActiveState | null = null;

  const flushMarkdown = (ed: Editor) => {
    if (emitTimer !== null) {
      window.clearTimeout(emitTimer);
      emitTimer = null;
    }
    const nextMd = tiptapJsonToMarkdown(ed.getJSON());
    if (nextMd !== lastSyncedMarkdown) {
      lastSyncedMarkdown = nextMd;
      postToSwift({ type: 'change', markdown: nextMd });
    }
  };

  const emitSelectionState = (ed: Editor) => {
    const next = getScratchpadActiveState(ed);
    if (!activeStatesEqual(lastActiveState, next)) {
      lastActiveState = next;
      postToSwift({ type: 'selection', active: next });
    }
  };

  let editorRef: Editor | null = null;
  const editor: Editor = new Editor({
    element: mountEl,
    extensions: createScratchpadExtensions({
      placeholder: 'Start writing…',
      onOpenLinkPopover: () => {
        if (!editorRef) return;
        const { from, to } = editorRef.state.selection;
        const selectedText = editorRef.state.doc.textBetween(from, to, ' ');
        const existingHref = String(editorRef.getAttributes('link')?.href ?? '');
        postToSwift({ type: 'openLinkPopover', selectedText, existingHref });
      },
      onEscape: () => {
        if (!editorRef) return;
        flushMarkdown(editorRef);
        editorRef.commands.blur();
        postToSwift({ type: 'escape' });
      },
      onCopyText: (text) => {
        postToSwift({ type: 'copy', text });
      },
    }),
    content: markdownToTiptapDoc(''),
    editorProps: {
      handlePaste: (_view, event): boolean => (editorRef ? handleSmartMarkdownPaste(editorRef, event) : false),
      handleClick: (_view, _pos, event): boolean => {
        const href = resolveLinkClickHref(event, isLocked);
        if (href) {
          event.preventDefault();
          postToSwift({ type: 'openExternalLink', href });
          return true;
        }
        return false;
      },
    },
    onFocus: () => {
      postToSwift({ type: 'focus', focused: true });
      if (editorRef) emitSelectionState(editorRef);
    },
    onBlur: () => {
      if (editorRef) flushMarkdown(editorRef);
      postToSwift({ type: 'focus', focused: false });
    },
    onSelectionUpdate: ({ editor: ed }) => {
      emitSelectionState(ed);
    },
    onUpdate: ({ editor: ed }) => {
      if (applyingExternalUpdate) return;
      emitSelectionState(ed);
      if (emitTimer !== null) window.clearTimeout(emitTimer);
      emitTimer = window.setTimeout(() => flushMarkdown(ed), 45);
    },
  });
  editorRef = editor;

  // Ensure clicking empty space below the last paragraph places the caret immediately (zero dead zone)
  mountEl.addEventListener('mousedown', (event) => {
    if (isLocked) return;
    const target = event.target as HTMLElement | null;
    if (target === mountEl) {
      event.preventDefault();
      editor.commands.focus('end');
    }
  });

  // Flush any pending keystrokes if the panel hides or view unloads
  window.addEventListener('pagehide', () => flushMarkdown(editor));
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'hidden') flushMarkdown(editor);
  });

  window.summonScratchpad = {
    initOrUpdate(payload: HostThemePayload) {
      applyThemeVars(payload);
      isLocked = Boolean(payload.isLocked);
      mountEl.classList.toggle('is-locked', isLocked);
      if (editor.isEditable === isLocked) {
        editor.setEditable(!isLocked, false);
      }

      const incomingMd = typeof payload.markdown === 'string' ? payload.markdown : '';
      if (incomingMd !== lastSyncedMarkdown) {
        applyingExternalUpdate = true;
        lastSyncedMarkdown = incomingMd;
        editor.commands.setContent(markdownToTiptapDoc(incomingMd), false);
        applyingExternalUpdate = false;
      }

      if (payload.autoFocus && !isLocked) {
        window.requestAnimationFrame(() => editor.commands.focus('end'));
      }
      emitSelectionState(editor);
    },

    runCommand(command: ScratchpadFormatCommand) {
      if (isLocked) return;
      runScratchpadCommand(editor, command);
      flushMarkdown(editor);
      emitSelectionState(editor);
    },

    applyLink(url: string, fallbackLabel?: string) {
      if (isLocked) return;
      applyScratchpadLink(editor, url, fallbackLabel);
      flushMarkdown(editor);
      emitSelectionState(editor);
    },

    getSelectionForLink() {
      const { from, to } = editor.state.selection;
      return {
        text: editor.state.doc.textBetween(from, to, ' '),
        href: String(editor.getAttributes('link')?.href ?? ''),
      };
    },

    pastePlainText(text: string) {
      if (isLocked || !text) return;
      editor.chain().focus().insertContent(text).run();
      flushMarkdown(editor);
    },

    focusEnd() {
      if (isLocked) return;
      editor.commands.focus('end');
    },

    blur() {
      flushMarkdown(editor);
      editor.commands.blur();
    },
  };

  postToSwift({ type: 'ready' });
}

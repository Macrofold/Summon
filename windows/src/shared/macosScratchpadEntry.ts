// Offline WKWebView entrypoint for macOS Summon Scratchpad cards.
// Shares the exact same TipTap extensions, GFM Markdown codec, theme CSS variables, and shortcuts
// as the Windows Electron Scratchpad editor, communicating with Swift via WKScriptMessageHandler.

import { Editor } from '@tiptap/core';
import {
  SCRATCHPAD_SYNC_FLUSH_THRESHOLD,
  applyScratchpadLink,
  areScratchpadActiveStatesEqual,
  buildScratchpadThemeVars,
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
  accentTextHex?: string;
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
    __summonScratchpadInitial?: HostThemePayload;
    summonScratchpad?: {
      initOrUpdate: (payload: HostThemePayload) => void;
      runCommand: (command: ScratchpadFormatCommand) => void;
      applyLink: (url: string, fallbackLabel?: string) => void;
      getSelectionForLink: () => { text: string; href: string };
      pastePlainText: (text: string) => void;
      flushNow: () => string;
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

function applyThemeVars(payload: HostThemePayload): void {
  const root = document.documentElement;
  const vars = buildScratchpadThemeVars({
    bgHex: payload.bgHex,
    fgHex: payload.fgHex,
    accentHex: payload.accentHex,
    accentTextHex: payload.accentTextHex,
    isDark: payload.isDark,
    fontSize: payload.fontSize,
  });
  for (const [key, val] of Object.entries(vars)) {
    root.style.setProperty(key, val);
  }
  root.style.colorScheme = payload.isDark ? 'dark' : 'light';
  document.body.style.background = payload.bgHex || 'transparent';
  document.body.style.color = payload.fgHex || '#18181B';
}

const mountEl = document.getElementById('editor-root');
if (mountEl) {
  let isLocked = false;
  let lastSyncedMarkdown = '';
  let applyingExternalUpdate = false;
  let emitTimer: number | null = null;
  let lastActiveState: ScratchpadActiveState | null = null;

  const flushMarkdown = (ed: Editor): string => {
    if (emitTimer !== null) {
      window.clearTimeout(emitTimer);
      emitTimer = null;
    }
    const nextMd = tiptapJsonToMarkdown(ed.getJSON());
    if (nextMd !== lastSyncedMarkdown) {
      lastSyncedMarkdown = nextMd;
      postToSwift({ type: 'change', markdown: nextMd });
    }
    return nextMd;
  };

  const emitSelectionState = (ed: Editor) => {
    const next = getScratchpadActiveState(ed);
    if (!areScratchpadActiveStatesEqual(lastActiveState, next)) {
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
      // Normal notes serialize synchronously (< 0.3 ms) so rapid toggles/switches never drop a keystroke;
      // huge notes (> 8 KB) coalesce briefly to keep high-speed typing smooth.
      if (ed.state.doc.content.size <= SCRATCHPAD_SYNC_FLUSH_THRESHOLD) {
        flushMarkdown(ed);
      } else {
        if (emitTimer !== null) window.clearTimeout(emitTimer);
        emitTimer = window.setTimeout(() => flushMarkdown(ed), 70);
      }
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

  let hasNotifiedFirstPaint = false;
  const notifyPaintedAfterLayout = () => {
    if (hasNotifiedFirstPaint) return;
    hasNotifiedFirstPaint = true;
    // Double rAF guarantees CSS vars + TipTap DOM have committed to WebKit's compositor
    // before Swift reveals `WKWebView.alphaValue = 1`, eliminating white-flash flicker.
    window.requestAnimationFrame(() => {
      window.requestAnimationFrame(() => {
        postToSwift({ type: 'painted' });
      });
    });
  };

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
      notifyPaintedAfterLayout();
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

    flushNow() {
      return flushMarkdown(editor);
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

  if (window.__summonScratchpadInitial) {
    window.summonScratchpad.initOrUpdate(window.__summonScratchpadInitial);
  }
  postToSwift({ type: 'ready' });
}

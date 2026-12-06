// Shared Notion-like TipTap (ProseMirror) extension pack, commands, active-state snapshot,
// and smart Markdown paste behavior shared identically between macOS WKWebView and Windows Electron.

import { Editor, Extension, InputRule, type AnyExtension } from '@tiptap/core';
import StarterKit from '@tiptap/starter-kit';
import CodeBlock from '@tiptap/extension-code-block';
import Link from '@tiptap/extension-link';
import Underline from '@tiptap/extension-underline';
import TaskList from '@tiptap/extension-task-list';
import TaskItem from '@tiptap/extension-task-item';
import Table from '@tiptap/extension-table';
import TableRow from '@tiptap/extension-table-row';
import TableHeader from '@tiptap/extension-table-header';
import TableCell from '@tiptap/extension-table-cell';
import Placeholder from '@tiptap/extension-placeholder';
import {
  looksLikeMarkdownPaste,
  markdownToTiptapDoc,
  sanitizeLinkHref,
} from './scratchpadMarkdownCodec';

export interface ScratchpadActiveState {
  h1: boolean;
  h2: boolean;
  h3: boolean;
  bold: boolean;
  italic: boolean;
  underline: boolean;
  strike: boolean;
  code: boolean;
  bulletList: boolean;
  orderedList: boolean;
  taskList: boolean;
  blockquote: boolean;
  codeBlock: boolean;
  link: boolean;
  inTable: boolean;
}

export type ScratchpadFormatCommand =
  | 'h1'
  | 'h2'
  | 'h3'
  | 'bold'
  | 'italic'
  | 'underline'
  | 'strike'
  | 'code'
  | 'bulletList'
  | 'orderedList'
  | 'taskList'
  | 'blockquote'
  | 'codeBlock'
  | 'hr'
  | 'table'
  | 'addRowAfter'
  | 'addColumnAfter'
  | 'deleteTable'
  | 'timestamp'
  | 'undo'
  | 'redo';

export interface ScratchpadThemeInput {
  bgHex: string;
  fgHex: string;
  accentHex: string;
  accentTextHex?: string;
  isDark: boolean;
  fontSize: number;
  padX?: string;
  padY?: string;
}

/** Notes up to this character length serialize synchronously (sub-millisecond) for zero-drop persistence; larger docs debounce. */
export const SCRATCHPAD_SYNC_FLUSH_THRESHOLD = 8_000;

export function scratchpadHexToRgba(hex: string, alpha: number): string {
  const clean = hex.replace('#', '').trim();
  if (clean.length !== 6) return `rgba(128, 128, 128, ${alpha})`;
  const r = parseInt(clean.slice(0, 2), 16);
  const g = parseInt(clean.slice(2, 4), 16);
  const b = parseInt(clean.slice(4, 6), 16);
  if ([r, g, b].some((v) => Number.isNaN(v))) return `rgba(128, 128, 128, ${alpha})`;
  return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

/** Computes the shared CSS variable palette for both macOS WKWebView and Windows React Scratchpad editors. */
export function buildScratchpadThemeVars(input: ScratchpadThemeInput): Record<string, string> {
  const fgHex = input.fgHex || '#18181B';
  const accentHex = input.accentHex || '#2563EB';
  const vars: Record<string, string> = {
    '--sp-bg': input.bgHex || 'transparent',
    '--sp-fg': fgHex,
    '--sp-accent': accentHex,
    '--sp-accent-text': input.accentTextHex || '#FFFFFF',
    '--sp-muted': scratchpadHexToRgba(fgHex, input.isDark ? 0.44 : 0.42),
    '--sp-code-bg': scratchpadHexToRgba(fgHex, input.isDark ? 0.11 : 0.065),
    '--sp-border': scratchpadHexToRgba(fgHex, input.isDark ? 0.2 : 0.14),
    '--sp-header-bg': scratchpadHexToRgba(fgHex, input.isDark ? 0.1 : 0.06),
    '--sp-checkbox-border': scratchpadHexToRgba(fgHex, input.isDark ? 0.48 : 0.42),
    '--sp-selection-bg': scratchpadHexToRgba(accentHex, 0.2),
    '--sp-font-size': `${Math.max(10, Math.min(24, input.fontSize || 12.5))}px`,
  };
  if (input.padX) vars['--sp-pad-x'] = input.padX;
  if (input.padY) vars['--sp-pad-y'] = input.padY;
  return vars;
}

export function areScratchpadActiveStatesEqual(
  a: ScratchpadActiveState | null,
  b: ScratchpadActiveState
): boolean {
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

export interface CreateScratchpadExtensionsOptions {
  placeholder?: string;
  onOpenLinkPopover?: () => void;
  onEscape?: () => void;
  onCopyText?: (text: string) => void;
}

export function createScratchpadExtensions(options: CreateScratchpadExtensionsOptions = {}): AnyExtension[] {
  const CodeBlockWithCopy = CodeBlock.extend({
    addNodeView() {
      return ({ node }) => {
        let currentNode = node;
        const wrapper = document.createElement('div');
        wrapper.className = 'sp-code-block-wrap';

        const copyBtn = document.createElement('button');
        copyBtn.type = 'button';
        copyBtn.className = 'sp-code-copy-btn';
        copyBtn.contentEditable = 'false';
        copyBtn.textContent = 'Copy';
        let resetTimer: number | null = null;
        copyBtn.addEventListener('mousedown', (e) => {
          e.preventDefault();
          e.stopPropagation();
        });
        copyBtn.addEventListener('click', (e) => {
          e.preventDefault();
          e.stopPropagation();
          const codeText = currentNode.textContent ?? '';
          if (options.onCopyText) {
            options.onCopyText(codeText);
          } else if (navigator.clipboard?.writeText) {
            void navigator.clipboard.writeText(codeText);
          }
          copyBtn.textContent = 'Copied';
          copyBtn.classList.add('copied');
          if (resetTimer !== null) window.clearTimeout(resetTimer);
          resetTimer = window.setTimeout(() => {
            copyBtn.textContent = 'Copy';
            copyBtn.classList.remove('copied');
            resetTimer = null;
          }, 1400);
        });

        const pre = document.createElement('pre');
        pre.className = 'sp-code-block';
        const code = document.createElement('code');
        if (currentNode.attrs?.language) {
          code.className = `language-${String(currentNode.attrs.language)}`;
        }
        pre.appendChild(code);
        wrapper.appendChild(copyBtn);
        wrapper.appendChild(pre);

        return {
          dom: wrapper,
          contentDOM: code,
          update(updatedNode) {
            if (updatedNode.type !== currentNode.type) return false;
            currentNode = updatedNode;
            code.className = updatedNode.attrs?.language
              ? `language-${String(updatedNode.attrs.language)}`
              : '';
            return true;
          },
          destroy() {
            if (resetTimer !== null) window.clearTimeout(resetTimer);
          },
        };
      };
    },
  });

  const ScratchpadKeymap = Extension.create({
    name: 'summonScratchpadKeymap',
    addInputRules() {
      // Typing `- ` converts to a bulletList; if the user then types `[ ] ` or `[x] ` or `[] `
      // inside that bullet item (classic Markdown `- [ ] ` habit), seamlessly convert it into a taskList item!
      return [
        new InputRule({
          find: /^\[([ xX]?)\]\s$/,
          handler: ({ state, range, match, commands }) => {
            const $from = state.doc.resolve(range.from);
            let insideListItem = false;
            for (let d = $from.depth; d > 0; d--) {
              if ($from.node(d).type.name === 'listItem') {
                insideListItem = true;
                break;
              }
            }
            if (!insideListItem) return null;
            const checked = (match[1] ?? '').toLowerCase() === 'x';
            commands.deleteRange(range);
            commands.toggleTaskList();
            if (checked) {
              commands.updateAttributes('taskItem', { checked: true });
            }
          },
        }),
      ];
    },
    addKeyboardShortcuts() {
      return {
        Tab: () => {
          if (this.editor.isActive('table')) {
            return this.editor.commands.goToNextCell();
          }
          if (this.editor.can().sinkListItem('taskItem')) {
            return this.editor.commands.sinkListItem('taskItem');
          }
          if (this.editor.can().sinkListItem('listItem')) {
            return this.editor.commands.sinkListItem('listItem');
          }
          return false;
        },
        'Shift-Tab': () => {
          if (this.editor.isActive('table')) {
            return this.editor.commands.goToPreviousCell();
          }
          if (this.editor.can().liftListItem('taskItem')) {
            return this.editor.commands.liftListItem('taskItem');
          }
          if (this.editor.can().liftListItem('listItem')) {
            return this.editor.commands.liftListItem('listItem');
          }
          return false;
        },
        'Mod-Shift-x': () => this.editor.chain().focus().toggleStrike().run(),
        'Mod-Shift-X': () => this.editor.chain().focus().toggleStrike().run(),
        'Mod-e': () => this.editor.chain().focus().toggleCode().run(),
        'Mod-Shift-7': () => this.editor.chain().focus().toggleOrderedList().run(),
        'Mod-Shift-8': () => this.editor.chain().focus().toggleBulletList().run(),
        'Mod-Shift-9': () => this.editor.chain().focus().toggleTaskList().run(),
        'Mod-Shift-d': () => insertTimestampHeading(this.editor),
        'Mod-Shift-D': () => insertTimestampHeading(this.editor),
        'Mod-k': () => {
          if (options.onOpenLinkPopover) {
            options.onOpenLinkPopover();
            return true;
          }
          return false;
        },
        Escape: () => {
          if (options.onEscape) {
            options.onEscape();
            return true;
          }
          this.editor.commands.blur();
          return true;
        },
      };
    },
  });

  return [
    StarterKit.configure({
      heading: { levels: [1, 2, 3, 4] },
      codeBlock: false,
    }),
    CodeBlockWithCopy,
    Underline,
    Link.configure({
      openOnClick: false,
      autolink: true,
      linkOnPaste: true,
      HTMLAttributes: {
        rel: 'noopener noreferrer nofollow',
        class: 'sp-link',
      },
      validate: (url) => Boolean(sanitizeLinkHref(url)),
    }),
    TaskList.configure({
      HTMLAttributes: { class: 'sp-task-list' },
    }),
    TaskItem.configure({
      nested: true,
      HTMLAttributes: { class: 'sp-task-item' },
    }),
    Table.configure({
      resizable: false,
      HTMLAttributes: { class: 'sp-table' },
    }),
    TableRow,
    TableHeader,
    TableCell,
    Placeholder.configure({
      placeholder: options.placeholder ?? 'Start writing…',
    }),
    ScratchpadKeymap,
  ];
}

export function insertTimestampHeading(editor: Editor): boolean {
  if (!editor.isEditable) return false;
  const now = new Date();
  const hh = String(now.getHours()).padStart(2, '0');
  const mm = String(now.getMinutes()).padStart(2, '0');
  return editor
    .chain()
    .focus()
    .insertContent({
      type: 'heading',
      attrs: { level: 3 },
      content: [{ type: 'text', text: `${hh}:${mm} — ` }],
    })
    .run();
}

export function getScratchpadActiveState(editor: Editor | null): ScratchpadActiveState {
  if (!editor) {
    return {
      h1: false,
      h2: false,
      h3: false,
      bold: false,
      italic: false,
      underline: false,
      strike: false,
      code: false,
      bulletList: false,
      orderedList: false,
      taskList: false,
      blockquote: false,
      codeBlock: false,
      link: false,
      inTable: false,
    };
  }
  return {
    h1: editor.isActive('heading', { level: 1 }),
    h2: editor.isActive('heading', { level: 2 }),
    h3: editor.isActive('heading', { level: 3 }),
    bold: editor.isActive('bold'),
    italic: editor.isActive('italic'),
    underline: editor.isActive('underline'),
    strike: editor.isActive('strike'),
    code: editor.isActive('code'),
    bulletList: editor.isActive('bulletList'),
    orderedList: editor.isActive('orderedList'),
    taskList: editor.isActive('taskList'),
    blockquote: editor.isActive('blockquote'),
    codeBlock: editor.isActive('codeBlock'),
    link: editor.isActive('link'),
    inTable: editor.isActive('table'),
  };
}

export function runScratchpadCommand(editor: Editor | null, command: ScratchpadFormatCommand): boolean {
  if (!editor || !editor.isEditable) return false;
  switch (command) {
    case 'h1':
      return editor.chain().focus().toggleHeading({ level: 1 }).run();
    case 'h2':
      return editor.chain().focus().toggleHeading({ level: 2 }).run();
    case 'h3':
      return editor.chain().focus().toggleHeading({ level: 3 }).run();
    case 'bold':
      return editor.chain().focus().toggleBold().run();
    case 'italic':
      return editor.chain().focus().toggleItalic().run();
    case 'underline':
      return editor.chain().focus().toggleUnderline().run();
    case 'strike':
      return editor.chain().focus().toggleStrike().run();
    case 'code':
      return editor.chain().focus().toggleCode().run();
    case 'bulletList':
      return editor.chain().focus().toggleBulletList().run();
    case 'orderedList':
      return editor.chain().focus().toggleOrderedList().run();
    case 'taskList':
      return editor.chain().focus().toggleTaskList().run();
    case 'blockquote':
      return editor.chain().focus().toggleBlockquote().run();
    case 'codeBlock':
      return editor.chain().focus().toggleCodeBlock().run();
    case 'hr':
      return editor.chain().focus().setHorizontalRule().run();
    case 'table':
      return editor.chain().focus().insertTable({ rows: 2, cols: 2, withHeaderRow: true }).run();
    case 'addRowAfter':
      return editor.chain().focus().addRowAfter().run();
    case 'addColumnAfter':
      return editor.chain().focus().addColumnAfter().run();
    case 'deleteTable':
      return editor.chain().focus().deleteTable().run();
    case 'timestamp':
      return insertTimestampHeading(editor);
    case 'undo':
      return editor.chain().focus().undo().run();
    case 'redo':
      return editor.chain().focus().redo().run();
    default:
      return false;
  }
}

export function applyScratchpadLink(editor: Editor | null, rawUrl: string, fallbackLabel?: string): boolean {
  if (!editor || !editor.isEditable) return false;
  const trimmed = rawUrl.trim();
  if (!trimmed) {
    return editor.chain().focus().extendMarkRange('link').unsetLink().run();
  }
  const safeHref = sanitizeLinkHref(trimmed);
  if (!safeHref) return false;
  const { from, to } = editor.state.selection;
  if (from === to) {
    const label = (fallbackLabel?.trim() || safeHref).replace(/^https?:\/\//i, '');
    return editor
      .chain()
      .focus()
      .insertContent({
        type: 'text',
        text: label,
        marks: [{ type: 'link', attrs: { href: safeHref } }],
      })
      .run();
  }
  return editor.chain().focus().extendMarkRange('link').setLink({ href: safeHref }).run();
}

/**
 * Shared smart-paste helper: when clipboard carries plain text that looks like Markdown
 * (and has no rich HTML), converts it directly into Notion-style rich TipTap nodes.
 */
export function handleSmartMarkdownPaste(editor: Editor, event: ClipboardEvent): boolean {
  if (!editor.isEditable) return false;
  // Inside a code block, always paste verbatim plain text
  if (editor.isActive('codeBlock')) return false;
  const dt = event.clipboardData;
  if (!dt) return false;
  const html = dt.getData('text/html');
  const plain = dt.getData('text/plain');
  if (html && html.trim().length > 0) {
    // Let TipTap/ProseMirror convert rich HTML from Notion, Docs, Slack, or browsers natively
    return false;
  }
  if (!plain || !looksLikeMarkdownPaste(plain)) {
    return false;
  }
  const parsed = markdownToTiptapDoc(plain);
  const content = parsed.content ?? [];
  if (content.length === 0) return false;
  event.preventDefault();
  // Single paragraph paste inserts inline content cleanly at cursor without breaking the current block
  if (content.length === 1 && content[0].type === 'paragraph' && content[0].content) {
    editor.chain().focus().insertContent(content[0].content).run();
    return true;
  }
  editor.chain().focus().insertContent(content).run();
  return true;
}

/**
 * Resolves a clicked link inside the Scratchpad editor:
 * - While Locked (read-only), a single click opens the link immediately.
 * - While Unlocked (editing), Cmd+Click (macOS) or Ctrl+Click (Windows) opens the link,
 *   while an ordinary click places the caret so the user can edit link text directly.
 */
export function resolveLinkClickHref(event: MouseEvent, isLocked: boolean): string | null {
  const target = event.target as HTMLElement | null;
  const anchor = target?.closest?.('a[href]') as HTMLAnchorElement | null;
  if (!anchor) return null;
  const href = sanitizeLinkHref(anchor.getAttribute('href'));
  if (!href) return null;
  if (isLocked || event.metaKey || event.ctrlKey) {
    return href;
  }
  return null;
}

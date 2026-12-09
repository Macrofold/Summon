// Shared Notion-like TipTap (ProseMirror) extension pack, commands, active-state snapshot,
// and smart Markdown paste behavior shared identically between macOS WKWebView and Windows Electron.

import { Editor, Extension, InputRule, type AnyExtension } from '@tiptap/core';
import { Plugin, PluginKey } from '@tiptap/pm/state';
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
    '--sp-menu-bg': input.isDark ? '#1c1d24' : '#ffffff',
    '--sp-menu-fg': input.isDark ? '#f4f4f6' : '#18181b',
    '--sp-menu-muted': input.isDark ? 'rgba(244, 244, 246, 0.58)' : 'rgba(24, 24, 27, 0.56)',
    '--sp-menu-border': input.isDark ? 'rgba(255, 255, 255, 0.14)' : 'rgba(24, 24, 27, 0.14)',
    '--sp-menu-hover': scratchpadHexToRgba(accentHex, input.isDark ? 0.22 : 0.11),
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

export interface ScratchpadSlashCommandItem {
  id: ScratchpadFormatCommand;
  label: string;
  hint: string;
  badge: string;
  keywords: string;
}

export const SCRATCHPAD_SLASH_COMMANDS: readonly ScratchpadSlashCommandItem[] = [
  { id: 'h1', label: 'Heading 1', hint: 'Large title', badge: 'H1', keywords: 'h1 heading title large' },
  { id: 'h2', label: 'Heading 2', hint: 'Section heading', badge: 'H2', keywords: 'h2 heading section' },
  { id: 'h3', label: 'Heading 3', hint: 'Subheading', badge: 'H3', keywords: 'h3 heading sub' },
  { id: 'taskList', label: 'Checklist', hint: 'Interactive to-do list', badge: '☑', keywords: 'todo task checklist checkbox check' },
  { id: 'bulletList', label: 'Bullet List', hint: 'Bulleted items', badge: '•', keywords: 'bullet ul list' },
  { id: 'orderedList', label: 'Numbered List', hint: '1. 2. 3. steps', badge: '1.', keywords: 'numbered ordered ol list steps' },
  { id: 'codeBlock', label: 'Code Block', hint: 'Monospace fenced code', badge: '</>', keywords: 'code block snippet pre' },
  { id: 'blockquote', label: 'Quote', hint: 'Indented callout', badge: '“', keywords: 'quote blockquote callout' },
  { id: 'table', label: 'Table', hint: '2×2 header table', badge: '⊞', keywords: 'table grid columns rows' },
  { id: 'hr', label: 'Divider', hint: 'Horizontal rule', badge: '—', keywords: 'divider rule hr line separator' },
  { id: 'timestamp', label: 'Timestamp', hint: 'Current HH:MM heading', badge: '⏱', keywords: 'timestamp time now date log' },
];

export function filterScratchpadSlashCommands(rawQuery: string): ScratchpadSlashCommandItem[] {
  const q = rawQuery.trim().toLowerCase();
  if (!q) return [...SCRATCHPAD_SLASH_COMMANDS];
  return SCRATCHPAD_SLASH_COMMANDS.filter(
    (item) =>
      item.label.toLowerCase().includes(q) ||
      item.hint.toLowerCase().includes(q) ||
      item.keywords.includes(q)
  );
}

const SLASH_MENU_PLUGIN_KEY = new PluginKey('summonScratchpadSlashMenu');

interface ActiveSlashTrigger {
  from: number;
  to: number;
  query: string;
}

function findSlashTrigger(editor: Editor): ActiveSlashTrigger | null {
  if (!editor.isEditable || editor.isActive('codeBlock')) return null;
  const { selection } = editor.state;
  if (!selection.empty) return null;
  const { $from } = selection;
  if (!$from.parent.isTextblock) return null;
  const textBefore = $from.parent.textBetween(0, $from.parentOffset, '\n', '\0');
  const match = /(?:^|\s)\/([a-zA-Z0-9_-]{0,20})$/.exec(textBefore);
  if (!match) return null;
  const slashLen = match[1].length + 1;
  const to = selection.from;
  const from = to - slashLen;
  if (from < 0) return null;
  return { from, to, query: match[1] };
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

  // Notion-style `/` slash block-insert menu shared identically across macOS WKWebView and Windows Electron.
  // Registered BEFORE ScratchpadKeymap so Escape closes the menu first without blurring the card or closing the overlay.
  const ScratchpadSlashMenu = Extension.create({
    name: 'summonScratchpadSlashMenu',
    addProseMirrorPlugins() {
      const editor = this.editor;
      let popupEl: HTMLDivElement | null = null;
      let itemButtons: HTMLButtonElement[] = [];
      let renderedItemsKey = '';
      let activeTrigger: ActiveSlashTrigger | null = null;
      let filteredItems: ScratchpadSlashCommandItem[] = [];
      let selectedIndex = 0;
      let dismissedAtFrom: number | null = null;
      let scrollTarget: EventTarget | null = null;

      const onScrollClose = () => {
        closePopup();
      };

      const closePopup = () => {
        if (scrollTarget) {
          scrollTarget.removeEventListener('scroll', onScrollClose, true);
          scrollTarget = null;
        }
        if (popupEl) {
          popupEl.remove();
          popupEl = null;
        }
        itemButtons = [];
        renderedItemsKey = '';
        activeTrigger = null;
        filteredItems = [];
      };

      const syncActiveSelection = (scrollIntoView: boolean) => {
        for (let i = 0; i < itemButtons.length; i++) {
          const isAct = i === selectedIndex;
          itemButtons[i].classList.toggle('is-active', isAct);
          itemButtons[i].setAttribute('aria-selected', isAct ? 'true' : 'false');
        }
        if (scrollIntoView && itemButtons[selectedIndex]) {
          itemButtons[selectedIndex].scrollIntoView?.({ block: 'nearest' });
        }
      };

      const syncPopupThemeVars = (el: HTMLDivElement) => {
        const rootEl = (editor.view.dom.closest('.sp-editor-root') as HTMLElement | null) ?? document.documentElement;
        const cs = window.getComputedStyle(rootEl);
        for (const prop of [
          '--sp-menu-bg',
          '--sp-menu-fg',
          '--sp-menu-muted',
          '--sp-menu-border',
          '--sp-menu-hover',
          '--sp-accent',
        ]) {
          const v = cs.getPropertyValue(prop);
          if (v) el.style.setProperty(prop, v);
        }
      };

      const executeItem = (item: ScratchpadSlashCommandItem) => {
        const trigger = activeTrigger;
        closePopup();
        if (!trigger) return;
        const range = { from: trigger.from, to: trigger.to };
        if (item.id === 'table' && editor.isActive('table')) {
          editor.chain().focus().deleteRange(range).run();
          return;
        }
        editor.chain().focus().deleteRange(range).run();
        runScratchpadCommand(editor, item.id);
      };

      const positionPopup = () => {
        if (!popupEl || !activeTrigger) return;
        try {
          const coords = editor.view.coordsAtPos(activeTrigger.to);
          const vw = window.innerWidth || 800;
          const vh = window.innerHeight || 600;
          const menuWidth = Math.min(196, Math.max(140, vw - 16));
          popupEl.style.width = `${menuWidth}px`;
          const spaceBelow = Math.max(0, vh - coords.bottom - 14);
          const spaceAbove = Math.max(0, coords.top - 14);
          const openBelow = spaceBelow >= 120 || spaceBelow >= spaceAbove;
          const availableHeight = Math.max(84, Math.min(230, openBelow ? spaceBelow : spaceAbove));
          popupEl.style.maxHeight = `${Math.round(availableHeight)}px`;
          const actualHeight = Math.min(availableHeight, popupEl.scrollHeight || availableHeight);
          const left = Math.max(8, Math.min(vw - menuWidth - 8, coords.left));
          const top = openBelow
            ? Math.min(vh - actualHeight - 8, coords.bottom + 6)
            : Math.max(8, coords.top - actualHeight - 6);
          popupEl.style.left = `${Math.round(left)}px`;
          popupEl.style.top = `${Math.round(Math.max(8, top))}px`;
        } catch {
          // Ignore coordinate calculation if editor isn't mounted in DOM (e.g. jsdom unit tests)
        }
      };

      const renderPopup = () => {
        if (typeof document === 'undefined' || !activeTrigger || filteredItems.length === 0) {
          closePopup();
          return;
        }
        if (!popupEl) {
          popupEl = document.createElement('div');
          popupEl.className = 'sp-slash-menu';
          popupEl.setAttribute('role', 'listbox');
          popupEl.addEventListener('mousedown', (e) => {
            // Allow dragging the scrollable menu's own scrollbar thumb while preventing blur on option clicks.
            if (e.target !== popupEl) {
              e.preventDefault();
            }
            e.stopPropagation();
          });
          document.body.appendChild(popupEl);
          scrollTarget = window;
          window.addEventListener('scroll', onScrollClose, true);
        }
        syncPopupThemeVars(popupEl);

        const nextKey = filteredItems.map((it) => it.id).join(',');
        if (nextKey !== renderedItemsKey) {
          renderedItemsKey = nextKey;
          popupEl.innerHTML = '';
          itemButtons = filteredItems.map((item, idx) => {
            const btn = document.createElement('button');
            btn.type = 'button';
            btn.className = idx === selectedIndex ? 'sp-slash-item is-active' : 'sp-slash-item';
            btn.setAttribute('role', 'option');
            btn.setAttribute('aria-selected', idx === selectedIndex ? 'true' : 'false');

            const badge = document.createElement('span');
            badge.className = 'sp-slash-badge';
            badge.textContent = item.badge;

            const body = document.createElement('span');
            body.className = 'sp-slash-text';
            const label = document.createElement('span');
            label.className = 'sp-slash-label';
            label.textContent = item.label;
            const hint = document.createElement('span');
            hint.className = 'sp-slash-hint';
            hint.textContent = item.hint;
            body.appendChild(label);
            body.appendChild(hint);

            btn.appendChild(badge);
            btn.appendChild(body);
            btn.addEventListener('mouseenter', () => {
              if (selectedIndex !== idx) {
                selectedIndex = idx;
                syncActiveSelection(false);
              }
            });
            btn.addEventListener('click', (e) => {
              e.preventDefault();
              e.stopPropagation();
              executeItem(item);
            });
            popupEl!.appendChild(btn);
            return btn;
          });
        } else {
          syncActiveSelection(false);
        }

        positionPopup();
      };

      const syncTrigger = () => {
        const next = findSlashTrigger(editor);
        if (!next) {
          dismissedAtFrom = null;
          closePopup();
          return;
        }
        if (dismissedAtFrom !== null && dismissedAtFrom === next.from) {
          closePopup();
          return;
        }
        dismissedAtFrom = null;
        const inTable = editor.isActive('table');
        const nextItems = filterScratchpadSlashCommands(next.query).filter((it) => !inTable || it.id !== 'table');
        if (nextItems.length === 0) {
          closePopup();
          return;
        }
        const queryChanged = activeTrigger?.query !== next.query || activeTrigger?.from !== next.from;
        activeTrigger = next;
        filteredItems = nextItems;
        if (queryChanged) {
          selectedIndex = 0;
        } else if (selectedIndex >= nextItems.length) {
          selectedIndex = 0;
        }
        renderPopup();
      };

      return [
        new Plugin({
          key: SLASH_MENU_PLUGIN_KEY,
          view() {
            return {
              update() {
                syncTrigger();
              },
              destroy() {
                closePopup();
              },
            };
          },
          props: {
            handleDOMEvents: {
              blur() {
                closePopup();
                return false;
              },
            },
            handleKeyDown(_view, event) {
              if (!activeTrigger || filteredItems.length === 0) return false;
              if (event.key === 'ArrowDown') {
                event.preventDefault();
                selectedIndex = (selectedIndex + 1) % filteredItems.length;
                syncActiveSelection(true);
                return true;
              }
              if (event.key === 'ArrowUp') {
                event.preventDefault();
                selectedIndex = (selectedIndex - 1 + filteredItems.length) % filteredItems.length;
                syncActiveSelection(true);
                return true;
              }
              if (event.key === 'Enter' || event.key === 'Tab') {
                event.preventDefault();
                const chosen = filteredItems[selectedIndex];
                if (chosen) executeItem(chosen);
                return true;
              }
              if (event.key === 'Escape') {
                event.preventDefault();
                event.stopPropagation();
                dismissedAtFrom = activeTrigger.from;
                closePopup();
                return true;
              }
              return false;
            },
          },
        }),
      ];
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
      placeholder: options.placeholder ?? 'Start writing… (type / for blocks)',
    }),
    ScratchpadSlashMenu,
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

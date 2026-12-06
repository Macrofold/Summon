// Notion-like Rich-Markdown Scratchpad Card Body (`EXP03`, `docs/features/cards/scratchpad-and-reference-cards.md` §2):
// Direct single-click rich text editing powered by TipTap (ProseMirror) — zero double-click, zero preview-vs-edit swap,
// live Markdown shortcuts (#, -, 1., [], >, ---, ```, **bold**, *italic*, `code`, ~~strike~~), clickable checkboxes,
// editable GFM tables, hover-copy code blocks, in-place Read-Only Lock, and 1-click Raw Markdown (`M↓`) toggle.

import React, { useEffect, useMemo, useRef, useState } from 'react';
import type { Editor } from '@tiptap/core';
import { EditorContent, useEditor } from '@tiptap/react';
import { resolveCardColors } from '../../../shared/colorPalette';
import {
  applyScratchpadLink,
  createScratchpadExtensions,
  getScratchpadActiveState,
  handleSmartMarkdownPaste,
  resolveLinkClickHref,
  runScratchpadCommand,
  type ScratchpadActiveState,
  type ScratchpadFormatCommand,
} from '../../../shared/scratchpadExtensions';
import {
  markdownToTiptapDoc,
  tiptapJsonToMarkdown,
} from '../../../shared/scratchpadMarkdownCodec';
import '../../../shared/scratchpadEditor.css';
import { Card, ScratchpadPayload } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { InstantTooltip } from '../../components/InstantTooltip';
import { useResolvedTheme } from '../../theme/ThemeProvider';
import { useCanvasStore } from '../../store/useCanvasStore';

interface ScratchpadCardBodyProps {
  card: Card;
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

export const ScratchpadCardBody: React.FC<ScratchpadCardBodyProps> = ({ card }) => {
  const mutate = useCanvasStore((s) => s.mutate);
  const showToast = useCanvasStore((s) => s.showToast);
  const resolvedTheme = useResolvedTheme();

  const payload: ScratchpadPayload =
    card.typePayload && 'markdown' in card.typePayload
      ? (card.typePayload as ScratchpadPayload)
      : { markdown: '', isLocked: false };

  const [draft, setDraft] = useState(payload.markdown);
  const [focused, setFocused] = useState(false);
  const [showRawMarkdown, setShowRawMarkdown] = useState(false);
  const [copiedJustNow, setCopiedJustNow] = useState(false);
  const [linkPopoverOpen, setLinkPopoverOpen] = useState(false);
  const [linkUrl, setLinkUrl] = useState('');
  const [linkLabel, setLinkLabel] = useState('');
  const [activeState, setActiveState] = useState<ScratchpadActiveState>(() => getScratchpadActiveState(null));

  const textareaRef = useRef<HTMLTextAreaElement | null>(null);
  const saveTimerRef = useRef<number | null>(null);
  const copyTimerRef = useRef<number | null>(null);
  const pendingWriteRef = useRef<{ markdown: string; isLocked: boolean } | null>(null);
  const applyingExternalRef = useRef(false);
  const lastCommittedMdRef = useRef(payload.markdown);
  const payloadRef = useRef(payload);
  payloadRef.current = payload;
  const cardIdRef = useRef(card.id);
  cardIdRef.current = card.id;

  const commitMarkdown = (nextMd: string, nextLocked = payloadRef.current.isLocked, immediate = false) => {
    lastCommittedMdRef.current = nextMd;
    setDraft(nextMd);
    if (saveTimerRef.current) {
      window.clearTimeout(saveTimerRef.current);
      saveTimerRef.current = null;
    }
    const write = () => {
      pendingWriteRef.current = null;
      void mutate({
        type: 'updateCard',
        cardId: cardIdRef.current,
        patch: { typePayload: { ...payloadRef.current, markdown: nextMd, isLocked: nextLocked } },
      });
    };
    if (immediate) {
      write();
    } else {
      pendingWriteRef.current = { markdown: nextMd, isLocked: nextLocked };
      saveTimerRef.current = window.setTimeout(write, 160);
    }
  };

  const commitMarkdownRef = useRef(commitMarkdown);
  commitMarkdownRef.current = commitMarkdown;

  const openRichLinkPopoverRef = useRef<() => void>(() => {});

  const extensions = useMemo(
    () =>
      createScratchpadExtensions({
        placeholder: 'Start writing…',
        onOpenLinkPopover: () => openRichLinkPopoverRef.current(),
        onEscape: () => {
          setLinkPopoverOpen(false);
          setFocused(false);
        },
        onCopyText: (text) => {
          void window.summon.writePlainClipboard(text);
          showToast('Copied code block', 'info');
        },
      }),
    [showToast]
  );

  const editorRef = useRef<Editor | null>(null);

  const editor: Editor | null = useEditor({
    extensions,
    content: markdownToTiptapDoc(payload.markdown),
    editable: !payload.isLocked,
    editorProps: {
      handlePaste: (_view, event): boolean =>
        editorRef.current ? handleSmartMarkdownPaste(editorRef.current, event) : false,
      handleClick: (_view, _pos, event) => {
        const href = resolveLinkClickHref(event, payloadRef.current.isLocked);
        if (href) {
          event.preventDefault();
          void window.summon.browserOpenExternal(href);
          return true;
        }
        return false;
      },
    },
    onFocus: ({ editor: ed }) => {
      setFocused(true);
      setActiveState(getScratchpadActiveState(ed));
    },
    onBlur: ({ editor: ed }) => {
      setFocused(false);
      const latestMd = tiptapJsonToMarkdown(ed.getJSON());
      if (latestMd !== lastCommittedMdRef.current) {
        commitMarkdownRef.current(latestMd, payloadRef.current.isLocked, true);
      } else if (pendingWriteRef.current) {
        commitMarkdownRef.current(pendingWriteRef.current.markdown, pendingWriteRef.current.isLocked, true);
      }
    },
    onSelectionUpdate: ({ editor: ed }) => {
      setActiveState(getScratchpadActiveState(ed));
    },
    onUpdate: ({ editor: ed }) => {
      if (applyingExternalRef.current) return;
      setActiveState(getScratchpadActiveState(ed));
      const nextMd = tiptapJsonToMarkdown(ed.getJSON());
      if (nextMd !== lastCommittedMdRef.current) {
        commitMarkdownRef.current(nextMd, payloadRef.current.isLocked, false);
      }
    },
  });
  editorRef.current = editor;

  openRichLinkPopoverRef.current = () => {
    if (!editor || payloadRef.current.isLocked) return;
    const { from, to } = editor.state.selection;
    const selectedText = editor.state.doc.textBetween(from, to, ' ');
    const existingHref = String(editor.getAttributes('link')?.href ?? '');
    setLinkLabel(selectedText);
    setLinkUrl(existingHref || 'https://');
    setLinkPopoverOpen(true);
  };

  // Keep editable flag synced with Read-Only Lock without remounting the editor
  useEffect(() => {
    if (!editor) return;
    const desired = !payload.isLocked;
    if (editor.isEditable !== desired) {
      editor.setEditable(desired, false);
    }
  }, [editor, payload.isLocked]);

  // Sync external updates (Cloud Sync pull, Version History restore, or switching back from Raw Markdown)
  useEffect(() => {
    if (payload.markdown !== lastCommittedMdRef.current) {
      lastCommittedMdRef.current = payload.markdown;
      setDraft(payload.markdown);
      if (editor && !showRawMarkdown) {
        applyingExternalRef.current = true;
        editor.commands.setContent(markdownToTiptapDoc(payload.markdown), false);
        applyingExternalRef.current = false;
      }
    }
  }, [payload.markdown, editor, showRawMarkdown]);

  // Flush any pending debounced write on unmount
  useEffect(() => {
    return () => {
      if (saveTimerRef.current) {
        window.clearTimeout(saveTimerRef.current);
        saveTimerRef.current = null;
      }
      if (pendingWriteRef.current) {
        const pending = pendingWriteRef.current;
        pendingWriteRef.current = null;
        void mutate({
          type: 'updateCard',
          cardId: cardIdRef.current,
          patch: { typePayload: { ...payloadRef.current, markdown: pending.markdown, isLocked: pending.isLocked } },
        });
      }
      if (copyTimerRef.current) window.clearTimeout(copyTimerRef.current);
    };
  }, [mutate]);

  const toggleRawMode = () => {
    setLinkPopoverOpen(false);
    if (showRawMarkdown) {
      // Flush raw textarea edits and hydrate TipTap rich view immediately
      commitMarkdown(draft, payload.isLocked, true);
      if (editor) {
        applyingExternalRef.current = true;
        editor.commands.setContent(markdownToTiptapDoc(draft), false);
        applyingExternalRef.current = false;
      }
      setShowRawMarkdown(false);
    } else {
      // Serialize current TipTap state cleanly before switching to raw Markdown
      const currentMd = editor ? tiptapJsonToMarkdown(editor.getJSON()) : draft;
      commitMarkdown(currentMd, payload.isLocked, true);
      setShowRawMarkdown(true);
    }
  };

  // Raw textarea helper actions
  const wrapRawSelection = (prefix: string, suffix: string = prefix) => {
    const el = textareaRef.current;
    if (!el || payload.isLocked) return;
    const start = el.selectionStart;
    const end = el.selectionEnd;
    const selected = draft.slice(start, end);
    const next = draft.slice(0, start) + prefix + selected + suffix + draft.slice(end);
    commitMarkdown(next);
    window.requestAnimationFrame(() => {
      el.focus();
      el.setSelectionRange(start + prefix.length, end + prefix.length);
    });
  };

  const prefixRawLine = (marker: string) => {
    const el = textareaRef.current;
    if (!el || payload.isLocked) return;
    const start = el.selectionStart;
    const lineStart = draft.lastIndexOf('\n', Math.max(0, start - 1)) + 1;
    const next = draft.slice(0, lineStart) + marker + draft.slice(lineStart);
    commitMarkdown(next);
    window.requestAnimationFrame(() => {
      el.focus();
      el.setSelectionRange(start + marker.length, start + marker.length);
    });
  };

  const insertRawText = (snippet: string) => {
    const el = textareaRef.current;
    if (!el || payload.isLocked) return;
    const start = el.selectionStart;
    const next = draft.slice(0, start) + snippet + draft.slice(el.selectionEnd);
    commitMarkdown(next);
    window.requestAnimationFrame(() => {
      el.focus();
      el.setSelectionRange(start + snippet.length, start + snippet.length);
    });
  };

  const runToolbar = (
    richCmd: ScratchpadFormatCommand,
    rawFallback?: { prefix?: string; wrap?: [string, string]; insert?: string }
  ) => {
    if (payload.isLocked) return;
    if (showRawMarkdown) {
      if (rawFallback?.prefix) prefixRawLine(rawFallback.prefix);
      else if (rawFallback?.wrap) wrapRawSelection(rawFallback.wrap[0], rawFallback.wrap[1]);
      else if (rawFallback?.insert) insertRawText(rawFallback.insert);
      return;
    }
    if (editor) {
      runScratchpadCommand(editor, richCmd);
      setActiveState(getScratchpadActiveState(editor));
    }
  };

  const handleRawKeyDown = (e: React.KeyboardEvent<HTMLTextAreaElement>) => {
    if (e.key === 'Escape') {
      e.preventDefault();
      e.stopPropagation();
      if (linkPopoverOpen) {
        setLinkPopoverOpen(false);
      } else {
        e.currentTarget.blur();
      }
      return;
    }
    if (payload.isLocked) return;
    const mod = e.ctrlKey || e.metaKey;
    if (!mod) return;
    const key = e.key.toLowerCase();
    if (key === 'k' && !e.shiftKey) {
      e.preventDefault();
      e.stopPropagation();
      setLinkUrl('https://');
      setLinkLabel('');
      setLinkPopoverOpen(true);
    } else if (key === 'b' && !e.shiftKey) {
      e.preventDefault();
      wrapRawSelection('**');
    } else if (key === 'i' && !e.shiftKey) {
      e.preventDefault();
      wrapRawSelection('*');
    } else if (key === 'u' && !e.shiftKey) {
      e.preventDefault();
      wrapRawSelection('<u>', '</u>');
    } else if (key === 'x' && e.shiftKey) {
      e.preventDefault();
      wrapRawSelection('~~');
    } else if (key === 'd' && e.shiftKey) {
      e.preventDefault();
      const now = new Date();
      const hh = String(now.getHours()).padStart(2, '0');
      const mm = String(now.getMinutes()).padStart(2, '0');
      insertRawText(`\n### ${hh}:${mm} — `);
    }
  };

  const cardColors = resolveCardColors(card, resolvedTheme.isDark);
  const fgHex = cardColors.foregroundHex;
  const accentHex = resolvedTheme.palette.accentHex || '#2563EB';
  const editorVars = {
    '--sp-bg': cardColors.backgroundHex,
    '--sp-fg': fgHex,
    '--sp-accent': accentHex,
    '--sp-muted': hexToRgba(fgHex, resolvedTheme.isDark ? 0.44 : 0.42),
    '--sp-code-bg': hexToRgba(fgHex, resolvedTheme.isDark ? 0.11 : 0.065),
    '--sp-border': hexToRgba(fgHex, resolvedTheme.isDark ? 0.2 : 0.14),
    '--sp-header-bg': hexToRgba(fgHex, resolvedTheme.isDark ? 0.1 : 0.06),
    '--sp-checkbox-border': hexToRgba(fgHex, resolvedTheme.isDark ? 0.48 : 0.42),
    '--sp-selection-bg': hexToRgba(accentHex, 0.2),
    '--sp-font-size': '12.5px',
    '--sp-pad-x': '4px',
    '--sp-pad-y': '4px',
  } as React.CSSProperties;

  const toolbarBtn = (
    label: string,
    tooltip: string,
    isActive: boolean,
    onAction: () => void
  ) => (
    <InstantTooltip key={label} label={tooltip}>
      <button
        type="button"
        className="summon-icon-btn"
        onMouseDown={(e) => {
          e.preventDefault();
          onAction();
        }}
        style={{
          fontSize: 10.5,
          fontWeight: 650,
          fontFamily: 'monospace',
          padding: '1px 5px',
          borderRadius: 4,
          background: isActive ? accentHex : hexToRgba(fgHex, 0.08),
          color: isActive ? '#ffffff' : 'inherit',
        }}
      >
        {label}
      </button>
    </InstantTooltip>
  );

  return (
    <div
      style={{
        flex: 1,
        minHeight: 0,
        display: 'flex',
        flexDirection: 'column',
        gap: 3,
        padding: '2px 8px 6px',
      }}
      onPointerDown={(e) => e.stopPropagation()}
    >
      {/* Compact Scratchpad Action Row (Lock, Copy, Raw Markdown M↓ toggle) */}
      <div style={{ display: 'flex', alignItems: 'center', gap: 5 }}>
        <InstantTooltip label={payload.isLocked ? 'Unlock note for editing' : 'Lock note (Read-Only)'}>
          <button
            type="button"
            className="summon-icon-btn"
            onClick={() => {
              const nextLocked = !payload.isLocked;
              if (nextLocked) {
                setFocused(false);
                setLinkPopoverOpen(false);
                editor?.commands.blur();
              }
              commitMarkdown(draft, nextLocked, true);
              showToast(nextLocked ? 'Locked as Read-Only' : 'Note unlocked', 'info');
            }}
            style={{ padding: '2px 5px', fontSize: 10.5, opacity: payload.isLocked ? 1 : 0.72 }}
          >
            <IconGlyph lucideName={payload.isLocked ? 'Lock' : 'LockOpen'} size={12} />
          </button>
        </InstantTooltip>

        <InstantTooltip label={copiedJustNow ? 'Copied!' : 'Copy Markdown'}>
          <button
            type="button"
            className="summon-icon-btn"
            onClick={() => {
              const mdToCopy = !showRawMarkdown && editor ? tiptapJsonToMarkdown(editor.getJSON()) : draft;
              void window.summon.writePlainClipboard(mdToCopy);
              setCopiedJustNow(true);
              if (copyTimerRef.current) window.clearTimeout(copyTimerRef.current);
              copyTimerRef.current = window.setTimeout(() => setCopiedJustNow(false), 1400);
            }}
            style={{
              padding: '2px 5px',
              fontSize: 10.5,
              opacity: copiedJustNow ? 1 : 0.74,
              color: copiedJustNow ? '#16a34a' : 'inherit',
            }}
          >
            <IconGlyph lucideName={copiedJustNow ? 'Check' : 'Copy'} size={12} />
          </button>
        </InstantTooltip>

        <InstantTooltip
          label={
            showRawMarkdown
              ? 'Switch to Rich Text (edit headings, checkboxes & tables directly)'
              : 'Switch to Raw Markdown (view and edit raw Markdown syntax)'
          }
        >
          <button
            type="button"
            className="summon-icon-btn"
            onClick={toggleRawMode}
            style={{
              padding: '1px 5px',
              fontSize: 10,
              fontWeight: 700,
              fontFamily: 'monospace',
              borderRadius: 4,
              background: showRawMarkdown ? accentHex : hexToRgba(fgHex, 0.1),
              color: showRawMarkdown ? '#ffffff' : 'inherit',
              opacity: showRawMarkdown ? 1 : 0.78,
            }}
          >
            M↓
          </button>
        </InstantTooltip>

        <div style={{ flex: 1 }} />

        {payload.isLocked ? (
          <span style={{ fontSize: 9.5, fontWeight: 600, opacity: 0.6 }}>Read-Only</span>
        ) : showRawMarkdown ? (
          <span style={{ fontSize: 9.5, fontFamily: 'monospace', opacity: 0.55 }}>Raw Markdown</span>
        ) : null}
      </div>

      {/* Calm Contextual Formatting Toolbar (shown only while focused & unlocked) */}
      {focused && !payload.isLocked && (
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: 3,
            overflowX: 'auto',
            padding: '2px 4px',
            borderRadius: 6,
            background: hexToRgba(fgHex, 0.06),
          }}
        >
          {toolbarBtn('H1', 'Heading 1 (# )', !showRawMarkdown && activeState.h1, () =>
            runToolbar('h1', { prefix: '# ' })
          )}
          {toolbarBtn('H2', 'Heading 2 (## )', !showRawMarkdown && activeState.h2, () =>
            runToolbar('h2', { prefix: '## ' })
          )}
          {toolbarBtn('H3', 'Heading 3 (### )', !showRawMarkdown && activeState.h3, () =>
            runToolbar('h3', { prefix: '### ' })
          )}
          {toolbarBtn('B', 'Bold (Ctrl+B)', !showRawMarkdown && activeState.bold, () =>
            runToolbar('bold', { wrap: ['**', '**'] })
          )}
          {toolbarBtn('I', 'Italic (Ctrl+I)', !showRawMarkdown && activeState.italic, () =>
            runToolbar('italic', { wrap: ['*', '*'] })
          )}
          {toolbarBtn('U', 'Underline (Ctrl+U)', !showRawMarkdown && activeState.underline, () =>
            runToolbar('underline', { wrap: ['<u>', '</u>'] })
          )}
          {toolbarBtn('S', 'Strikethrough (Ctrl+Shift+X)', !showRawMarkdown && activeState.strike, () =>
            runToolbar('strike', { wrap: ['~~', '~~'] })
          )}
          {toolbarBtn('•', 'Bullet List (Ctrl+Shift+8)', !showRawMarkdown && activeState.bulletList, () =>
            runToolbar('bulletList', { prefix: '- ' })
          )}
          {toolbarBtn('1.', 'Numbered List (Ctrl+Shift+7)', !showRawMarkdown && activeState.orderedList, () =>
            runToolbar('orderedList', { prefix: '1. ' })
          )}
          {toolbarBtn('☑', 'Checkbox List (Ctrl+Shift+9)', !showRawMarkdown && activeState.taskList, () =>
            runToolbar('taskList', { prefix: '- [ ] ' })
          )}
          {toolbarBtn('<>', 'Inline Code (Ctrl+E)', !showRawMarkdown && activeState.code, () =>
            runToolbar('code', { wrap: ['`', '`'] })
          )}
          {toolbarBtn('Code', 'Code Block (```)', !showRawMarkdown && activeState.codeBlock, () =>
            runToolbar('codeBlock', { insert: '\n```\n\n```\n' })
          )}
          {toolbarBtn('Quote', 'Blockquote (> )', !showRawMarkdown && activeState.blockquote, () =>
            runToolbar('blockquote', { prefix: '> ' })
          )}
          {toolbarBtn('Link', 'Insert / Edit Link (Ctrl+K)', !showRawMarkdown && activeState.link, () => {
            if (showRawMarkdown) {
              setLinkUrl('https://');
              setLinkLabel('');
              setLinkPopoverOpen(true);
            } else {
              openRichLinkPopoverRef.current();
            }
          })}
          {toolbarBtn('Table', 'Insert 2×2 Table', !showRawMarkdown && activeState.inTable, () =>
            runToolbar('table', { insert: '\n| Column 1 | Column 2 |\n| --- | --- |\n|  |  |\n' })
          )}
          {!showRawMarkdown && activeState.inTable && (
            <>
              {toolbarBtn('+Row', 'Add row below', false, () => runToolbar('addRowAfter'))}
              {toolbarBtn('+Col', 'Add column right', false, () => runToolbar('addColumnAfter'))}
              {toolbarBtn('✕Tbl', 'Delete table', false, () => runToolbar('deleteTable'))}
            </>
          )}
        </div>
      )}

      {/* Inline Ctrl+K Link Bar */}
      {linkPopoverOpen && (
        <div style={{ display: 'flex', gap: 4, alignItems: 'center' }}>
          <input
            type="url"
            value={linkUrl}
            onChange={(e) => setLinkUrl(e.target.value)}
            placeholder="https://…"
            autoFocus
            style={{
              flex: 1,
              fontSize: 11.5,
              padding: '3px 6px',
              borderRadius: 6,
              border: '1px solid var(--border-subtle)',
              background: 'var(--surface-input)',
              color: 'var(--text-primary)',
            }}
            onKeyDown={(e) => {
              if (e.key === 'Enter') {
                e.preventDefault();
                if (showRawMarkdown) {
                  if (linkUrl.trim()) wrapRawSelection('[', `](${linkUrl.trim()})`);
                } else {
                  applyScratchpadLink(editor, linkUrl, linkLabel || undefined);
                }
                setLinkPopoverOpen(false);
              } else if (e.key === 'Escape') {
                e.stopPropagation();
                setLinkPopoverOpen(false);
              }
            }}
          />
          <button
            type="button"
            className="summon-btn"
            style={{ fontSize: 11, padding: '2px 7px' }}
            onClick={() => {
              if (showRawMarkdown) {
                if (linkUrl.trim()) wrapRawSelection('[', `](${linkUrl.trim()})`);
              } else {
                applyScratchpadLink(editor, linkUrl, linkLabel || undefined);
              }
              setLinkPopoverOpen(false);
            }}
          >
            Apply
          </button>
          {!showRawMarkdown && activeState.link && (
            <button
              type="button"
              className="summon-btn"
              style={{ fontSize: 11, padding: '2px 6px' }}
              onClick={() => {
                applyScratchpadLink(editor, '');
                setLinkPopoverOpen(false);
              }}
            >
              Remove
            </button>
          )}
        </div>
      )}

      {/* Body: Direct Notion-like TipTap Rich Editor by default, or Raw Markdown monospace textarea */}
      {showRawMarkdown ? (
        <textarea
          ref={textareaRef}
          value={draft}
          readOnly={payload.isLocked}
          onFocus={() => setFocused(true)}
          onBlur={() => {
            setFocused(false);
            commitMarkdown(draft, payload.isLocked, true);
          }}
          onChange={(e) => {
            if (!payload.isLocked) commitMarkdown(e.target.value);
          }}
          onKeyDown={handleRawKeyDown}
          placeholder="Type raw Markdown…"
          style={{
            flex: 1,
            minHeight: 0,
            width: '100%',
            resize: 'none',
            border: 'none',
            outline: 'none',
            background: 'transparent',
            color: 'inherit',
            fontFamily: 'ui-monospace, Consolas, monospace',
            fontSize: 11.5,
            lineHeight: 1.48,
          }}
        />
      ) : (
        <div
          className={`sp-editor-root${payload.isLocked ? ' is-locked' : ''}`}
          style={{
            ...editorVars,
            flex: 1,
            minHeight: 0,
            overflowY: 'auto',
            cursor: payload.isLocked ? 'default' : 'text',
          }}
          onMouseDown={(e) => {
            if (payload.isLocked) return;
            if (e.target === e.currentTarget && editor) {
              e.preventDefault();
              editor.commands.focus('end');
            }
          }}
        >
          <EditorContent editor={editor} style={{ minHeight: '100%' }} />
        </div>
      )}
    </div>
  );
};

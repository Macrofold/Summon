// Scratchpad Card Body (`EXP02`, `docs/features/cards/scratchpad-and-reference-cards.md` §2):
// Pure rich Markdown note with 1-click Read-Only Cheat Sheet Lock, contextual formatting toolbar on focus,
// Ctrl+B/I/U/Shift+X/Shift+D/K shortcuts (Ctrl+K takes priority over Overlay Quick-Jump when focused!),
// and 5-second undoable Clear. Does NOT embed nested @Card chips inside Scratchpad editors.

import React, { useEffect, useRef, useState } from 'react';
import { Card, ScratchpadPayload } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { useCanvasStore } from '../../store/useCanvasStore';

interface ScratchpadCardBodyProps {
  card: Card;
}

export const ScratchpadCardBody: React.FC<ScratchpadCardBodyProps> = ({ card }) => {
  const mutate = useCanvasStore((s) => s.mutate);
  const showToast = useCanvasStore((s) => s.showToast);

  const payload: ScratchpadPayload =
    card.typePayload && 'markdown' in card.typePayload
      ? (card.typePayload as ScratchpadPayload)
      : { markdown: '', isLocked: false };

  const [draft, setDraft] = useState(payload.markdown);
  const [focused, setFocused] = useState(false);
  const [linkPopoverOpen, setLinkPopoverOpen] = useState(false);
  const [linkUrl, setLinkUrl] = useState('');
  const [undoPreviousMd, setUndoPreviousMd] = useState<string | null>(null);
  const textareaRef = useRef<HTMLTextAreaElement | null>(null);
  const saveTimerRef = useRef<number | null>(null);
  const undoTimerRef = useRef<number | null>(null);

  useEffect(() => {
    if (!focused && payload.markdown !== draft) {
      setDraft(payload.markdown);
    }
  }, [payload.markdown, focused]);

  useEffect(() => {
    return () => {
      if (saveTimerRef.current) window.clearTimeout(saveTimerRef.current);
      if (undoTimerRef.current) window.clearTimeout(undoTimerRef.current);
    };
  }, []);

  const commitMarkdown = (nextMd: string, nextLocked = payload.isLocked, immediate = false) => {
    setDraft(nextMd);
    if (saveTimerRef.current) window.clearTimeout(saveTimerRef.current);
    const write = () => {
      void mutate({
        type: 'updateCard',
        cardId: card.id,
        patch: { typePayload: { markdown: nextMd, isLocked: nextLocked } },
      });
    };
    if (immediate) write();
    else saveTimerRef.current = window.setTimeout(write, 220);
  };

  const wrapSelection = (prefix: string, suffix: string = prefix) => {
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

  const insertTimestamp = () => {
    const el = textareaRef.current;
    if (!el || payload.isLocked) return;
    const stamp = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
    const start = el.selectionStart;
    const next = draft.slice(0, start) + `[${stamp}] ` + draft.slice(el.selectionEnd);
    commitMarkdown(next);
  };

  const handleClear = () => {
    if (!draft.trim()) return;
    const prev = draft;
    void window.summon.syncSaveNamedRevision(card.id, 'Before Clear').catch(() => {});
    commitMarkdown('', payload.isLocked, true);
    setUndoPreviousMd(prev);
    if (undoTimerRef.current) window.clearTimeout(undoTimerRef.current);
    undoTimerRef.current = window.setTimeout(() => setUndoPreviousMd(null), 5000);
  };

  const handleKeyDown = (e: React.KeyboardEvent<HTMLTextAreaElement>) => {
    if (payload.isLocked) return;
    const mod = e.ctrlKey || e.metaKey;
    if (!mod) return;
    const key = e.key.toLowerCase();
    if (key === 'k' && !e.shiftKey) {
      e.preventDefault();
      e.stopPropagation(); // Priority over Overlay Ctrl+K Quick-Jump!
      setLinkUrl('');
      setLinkPopoverOpen(true);
    } else if (key === 'b' && !e.shiftKey) {
      e.preventDefault();
      wrapSelection('**');
    } else if (key === 'i' && !e.shiftKey) {
      e.preventDefault();
      wrapSelection('*');
    } else if (key === 'u' && !e.shiftKey) {
      e.preventDefault();
      wrapSelection('<u>', '</u>');
    } else if (key === 'x' && e.shiftKey) {
      e.preventDefault();
      wrapSelection('~~');
    } else if (key === 'd' && e.shiftKey) {
      e.preventDefault();
      insertTimestamp();
    }
  };

  return (
    <div
      style={{
        flex: 1,
        minHeight: 0,
        display: 'flex',
        flexDirection: 'column',
        gap: 4,
        padding: '2px 8px 6px',
      }}
      onPointerDown={(e) => e.stopPropagation()}
    >
      {/* Contextual Header / Lock / Clear Row */}
      <div style={{ display: 'flex', alignItems: 'center', gap: 4, flexWrap: 'wrap' }}>
        {focused && !payload.isLocked && (
          <>
            <button type="button" className="summon-icon-btn" title="Bold (Ctrl+B)" onMouseDown={(e) => { e.preventDefault(); wrapSelection('**'); }} style={{ fontSize: 11, fontWeight: 700, padding: '1px 5px' }}>B</button>
            <button type="button" className="summon-icon-btn" title="Italic (Ctrl+I)" onMouseDown={(e) => { e.preventDefault(); wrapSelection('*'); }} style={{ fontSize: 11, fontStyle: 'italic', padding: '1px 5px' }}>I</button>
            <button type="button" className="summon-icon-btn" title="Code" onMouseDown={(e) => { e.preventDefault(); wrapSelection('`'); }} style={{ fontSize: 10.5, fontFamily: 'monospace', padding: '1px 5px' }}>{'<>'}</button>
            <button type="button" className="summon-icon-btn" title="Insert Link (Ctrl+K)" onMouseDown={(e) => { e.preventDefault(); setLinkUrl(''); setLinkPopoverOpen(true); }} style={{ fontSize: 10.5, padding: '1px 5px' }}>Link</button>
            <button type="button" className="summon-icon-btn" title="Timestamp (Ctrl+Shift+D)" onMouseDown={(e) => { e.preventDefault(); insertTimestamp(); }} style={{ fontSize: 10.5, padding: '1px 5px' }}>Time</button>
          </>
        )}
        <div style={{ flex: 1 }} />
        <button
          type="button"
          className="summon-icon-btn"
          title={payload.isLocked ? 'Unlock Scratchpad for editing' : 'Lock as Read-Only Cheat Sheet'}
          onClick={() => {
            commitMarkdown(draft, !payload.isLocked, true);
            showToast(payload.isLocked ? 'Scratchpad unlocked' : 'Locked as Read-Only Cheat Sheet', 'info');
          }}
          style={{ padding: '2px 5px', fontSize: 10.5, opacity: payload.isLocked ? 1 : 0.72 }}
        >
          <IconGlyph lucideName={payload.isLocked ? 'Lock' : 'LockOpen'} size={12} />
        </button>
        {!payload.isLocked && draft.trim().length > 0 && (
          <button
            type="button"
            className="summon-icon-btn"
            title="Clear Scratchpad (5s undo)"
            onClick={handleClear}
            style={{ padding: '2px 5px', fontSize: 10.5, opacity: 0.72 }}
          >
            <IconGlyph lucideName="Eraser" size={12} />
          </button>
        )}
      </div>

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
              if (e.key === 'Enter' && linkUrl.trim()) {
                e.preventDefault();
                wrapSelection('[', `](${linkUrl.trim()})`);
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
              if (linkUrl.trim()) wrapSelection('[', `](${linkUrl.trim()})`);
              setLinkPopoverOpen(false);
            }}
          >
            Insert
          </button>
        </div>
      )}

      {undoPreviousMd !== null && (
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'space-between',
            fontSize: 11,
            padding: '3px 7px',
            borderRadius: 6,
            background: 'rgba(245, 158, 11, 0.16)',
          }}
        >
          <span>Cleared scratchpad</span>
          <button
            type="button"
            className="summon-btn"
            style={{ fontSize: 10.5, padding: '1px 6px' }}
            onClick={() => {
              commitMarkdown(undoPreviousMd, payload.isLocked, true);
              setUndoPreviousMd(null);
            }}
          >
            Undo
          </button>
        </div>
      )}

      {payload.isLocked ? (
        <div
          style={{
            flex: 1,
            minHeight: 0,
            overflowY: 'auto',
            fontSize: 12,
            lineHeight: 1.45,
            whiteSpace: 'pre-wrap',
            wordBreak: 'break-word',
            userSelect: 'text',
            cursor: 'text',
            opacity: 0.94,
          }}
        >
          {draft || <span style={{ opacity: 0.55 }}>Empty cheat sheet — click lock to edit.</span>}
        </div>
      ) : (
        <textarea
          ref={textareaRef}
          value={draft}
          onFocus={() => setFocused(true)}
          onBlur={() => {
            setFocused(false);
            commitMarkdown(draft, payload.isLocked, true);
          }}
          onChange={(e) => commitMarkdown(e.target.value)}
          onKeyDown={handleKeyDown}
          placeholder="Write Markdown notes, commands, or cheat sheets…"
          style={{
            flex: 1,
            minHeight: 0,
            width: '100%',
            resize: 'none',
            border: 'none',
            outline: 'none',
            background: 'transparent',
            color: 'inherit',
            fontFamily: 'inherit',
            fontSize: 12,
            lineHeight: 1.45,
          }}
        />
      )}
    </div>
  );
};

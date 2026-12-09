// TipTap (ProseMirror) Snippet Editor with custom atomic inline `cardReference` NodeView pills,
// lossless ContentSegment[] serialization, `@` mention picker + `@@` escape, and process-private clipboard.

import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { Editor, JSONContent, Node, mergeAttributes } from '@tiptap/core';
import { EditorContent, NodeViewProps, NodeViewWrapper, ReactNodeViewRenderer, useEditor } from '@tiptap/react';
import StarterKit from '@tiptap/starter-kit';
import { formatRejectionShort } from '../../shared/referenceGraph';
import { resolveSelection } from '../../shared/referenceResolver';
import { CardSearchResult, SEARCH_TIER_LABEL, Utf16Range, searchIndexedCards } from '../../shared/searchEngine';
import {
  ContentSegment,
  cardDisplayTitle,
  getEmbeddedReferenceSubtitle,
  newUpperUUID,
  normalizeSegments,
} from '../../shared/types';
import {
  segmentsToTiptapDoc,
  segmentsToTiptapInlineNodes,
  tiptapDocToSegments,
} from '../../shared/tiptapCodec';
import { IconGlyph } from '../components/IconGlyph';
import { useCanvasStore } from '../store/useCanvasStore';

function extractSelectionSegments(editor: Editor): ContentSegment[] {
  const { from, to } = editor.state.selection;
  if (from === to) return [];
  const slice = editor.state.doc.slice(from, to);
  const out: ContentSegment[] = [];
  let paragraphIdx = 0;

  slice.content.forEach((node) => {
    if (node.type.name === 'paragraph') {
      if (paragraphIdx > 0) out.push({ type: 'text', text: '\n' });
      paragraphIdx += 1;
      node.content.forEach((child) => {
        if (child.isText && child.text) {
          out.push({ type: 'text', text: child.text });
        } else if (child.type.name === 'hardBreak') {
          out.push({ type: 'text', text: '\n' });
        } else if (child.type.name === 'cardReference') {
          out.push({
            type: 'reference',
            reference: {
              occurrenceId: String(child.attrs.occurrenceId ?? newUpperUUID()),
              targetCardId: String(child.attrs.targetCardId ?? ''),
              ...(child.attrs.options ? { options: child.attrs.options } : {}),
            },
          });
        }
      });
    } else if (node.isText && node.text) {
      out.push({ type: 'text', text: node.text });
    } else if (node.type.name === 'cardReference') {
      out.push({
        type: 'reference',
        reference: {
          occurrenceId: String(node.attrs.occurrenceId ?? newUpperUUID()),
          targetCardId: String(node.attrs.targetCardId ?? ''),
          ...(node.attrs.options ? { options: node.attrs.options } : {}),
        },
      });
    }
  });
  return normalizeSegments(out);
}

// MARK: - Atomic Inline `cardReference` Pill NodeView

const CardReferencePillView: React.FC<NodeViewProps> = ({ node, editor, getPos }) => {
  const targetCardId = String(node.attrs.targetCardId ?? '');
  const targetCard = useCanvasStore((s) => s.cardsById[targetCardId]);
  const setHighlightedCardId = useCanvasStore((s) => s.setHighlightedCardId);
  const openCardEditor = useCanvasStore((s) => s.openCardEditor);

  const handleJump = (e: React.MouseEvent) => {
    e.preventDefault();
    e.stopPropagation();
    if (!targetCard) return;
    const caretPos = typeof getPos === 'function' ? (getPos() ?? editor.state.selection.from) : editor.state.selection.from;
    openCardEditor(targetCard.id, { caretPos });
  };

  if (!targetCard) {
    return (
      <NodeViewWrapper as="span" className="snippet-ref-pill missing" contentEditable={false}>
        <span>@{targetCardId.slice(0, 8)} (Missing)</span>
      </NodeViewWrapper>
    );
  }

  const targetLabel = cardDisplayTitle(targetCard);
  const subtitle = getEmbeddedReferenceSubtitle(targetCard);
  const showSubtitle = subtitle.trim().toLowerCase() !== targetLabel.trim().toLowerCase();

  return (
    <NodeViewWrapper
      as="span"
      className="snippet-ref-pill"
      contentEditable={false}
      onMouseEnter={() => setHighlightedCardId(targetCard.id)}
      onMouseLeave={() => setHighlightedCardId(null)}
      title={subtitle}
    >
      <span style={{ fontWeight: 600 }}>@{targetLabel}</span>
      {showSubtitle && (
        <span
          style={{
            color: 'var(--text-secondary)',
            fontSize: '0.88em',
            maxWidth: 160,
            overflow: 'hidden',
            textOverflow: 'ellipsis',
            whiteSpace: 'nowrap',
          }}
        >
          · {subtitle}
        </span>
      )}
      <button
        type="button"
        className="snippet-ref-pill-edit"
        title={`Edit “${targetLabel}”`}
        onMouseDown={(e) => e.preventDefault()}
        onClick={handleJump}
      >
        <IconGlyph lucideName="Pencil" size={11} />
      </button>
    </NodeViewWrapper>
  );
};

const CardReferenceExtension = Node.create({
  name: 'cardReference',
  group: 'inline',
  inline: true,
  atom: true,
  selectable: true,

  addAttributes() {
    return {
      occurrenceId: { default: '' },
      targetCardId: { default: '' },
      options: { default: null },
    };
  },

  parseHTML() {
    return [{ tag: 'span[data-card-ref]' }];
  },

  renderHTML({ HTMLAttributes }) {
    return ['span', mergeAttributes(HTMLAttributes, { 'data-card-ref': 'true' })];
  },

  addNodeView() {
    return ReactNodeViewRenderer(CardReferencePillView);
  },
});

// MARK: - Highlighted Text Helper

const HighlightedText: React.FC<{ text: string; range: Utf16Range | null }> = ({ text, range }) => {
  if (!range || range.length <= 0) return <>{text}</>;
  const start = Math.max(0, Math.min(text.length, range.location));
  const end = Math.max(start, Math.min(text.length, start + range.length));
  return (
    <>
      {text.slice(0, start)}
      <mark
        style={{
          background: 'rgba(32, 184, 144, 0.28)',
          color: 'inherit',
          borderRadius: 3,
          padding: '0 1px',
        }}
      >
        {text.slice(start, end)}
      </mark>
      {text.slice(end)}
    </>
  );
};

// MARK: - SnippetEditor Component

interface MentionTriggerState {
  from: number;
  to: number;
  query: string;
  anchorX: number;
  anchorY: number;
}

export interface SnippetEditorProps {
  cardId: string;
  profileId: string;
  cardTitle: string;
  segments: ContentSegment[];
  restoreCaretPos?: number | null;
  insertTextRef?: React.MutableRefObject<((text: string) => void) | null>;
  onChangeSegments: (next: ContentSegment[]) => void;
}

export const SnippetEditor: React.FC<SnippetEditorProps> = ({
  cardId,
  profileId,
  cardTitle,
  segments,
  restoreCaretPos,
  insertTextRef,
  onChangeSegments,
}) => {
  const searchIndex = useCanvasStore((s) => s.searchIndex);
  const backlinksByTarget = useCanvasStore((s) => s.backlinksByTarget);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const showToast = useCanvasStore((s) => s.showToast);
  const clearEditorRestoreCaretPos = useCanvasStore((s) => s.clearEditorRestoreCaretPos);

  const [mention, setMention] = useState<MentionTriggerState | null>(null);
  const [selectedIdx, setSelectedIdx] = useState(0);
  const lastCardIdRef = useRef<string>(cardId);
  const lastEmittedJsonRef = useRef<string>('');
  const suppressUpdateRef = useRef(false);
  const escapedAtPosRef = useRef<number | null>(null);
  const forcePlainPasteRef = useRef(false);

  const mentionResults = useMemo<CardSearchResult[]>(() => {
    if (!mention) return [];
    return searchIndexedCards(mention.query, profileId, searchIndex, cardId, backlinksByTarget).slice(0, 40);
  }, [mention, profileId, searchIndex, cardId, backlinksByTarget]);

  useEffect(() => {
    setSelectedIdx(0);
  }, [mention?.query]);

  const detectMentionTrigger = useCallback((ed: Editor) => {
    const { from, empty } = ed.state.selection;
    if (!empty) {
      escapedAtPosRef.current = null;
      setMention(null);
      return;
    }

    // Suppress reopening the picker immediately after collapsing `@@` -> literal `@`
    if (escapedAtPosRef.current !== null && from === escapedAtPosRef.current) {
      escapedAtPosRef.current = null;
      setMention(null);
      return;
    }
    escapedAtPosRef.current = null;

    const $from = ed.state.doc.resolve(from);
    const parentStart = $from.start();
    const textBefore = ed.state.doc.textBetween(parentStart, from, '\n', '\0');

    // `@@` literal escape immediately collapses to `@` without re-triggering the mention picker
    if (textBefore.endsWith('@@')) {
      escapedAtPosRef.current = from - 1;
      ed.chain().deleteRange({ from: from - 2, to: from }).insertContent('@').run();
      setMention(null);
      return;
    }

    const atIdx = textBefore.lastIndexOf('@');
    if (atIdx < 0) {
      setMention(null);
      return;
    }
    // Require start-of-block or whitespace before `@` so email addresses don't trigger picker
    if (atIdx > 0 && !/\s/.test(textBefore[atIdx - 1])) {
      setMention(null);
      return;
    }
    const query = textBefore.slice(atIdx + 1);
    if (query.includes('\n') || query.includes('\0') || query.length > 64) {
      setMention(null);
      return;
    }

    const triggerFrom = parentStart + atIdx;
    try {
      const coords = ed.view.coordsAtPos(from);
      setMention({
        from: triggerFrom,
        to: from,
        query,
        anchorX: coords.left,
        anchorY: coords.bottom + 4,
      });
    } catch {
      setMention(null);
    }
  }, []);

  const editor = useEditor({
    extensions: [
      StarterKit.configure({
        heading: false,
        bulletList: false,
        orderedList: false,
        blockquote: false,
        codeBlock: false,
        horizontalRule: false,
        bold: false,
        italic: false,
        strike: false,
        code: false,
      }),
      CardReferenceExtension,
    ],
    content: segmentsToTiptapDoc(segments),
    onUpdate: ({ editor: ed }) => {
      if (suppressUpdateRef.current) return;
      const next = tiptapDocToSegments(ed.getJSON());
      lastEmittedJsonRef.current = JSON.stringify(next);
      onChangeSegments(next);
      detectMentionTrigger(ed);
    },
    onSelectionUpdate: ({ editor: ed }) => {
      detectMentionTrigger(ed);
    },
  });

  // Sync editor content cleanly when navigating to a different card (even between empty cards) or receiving external updates
  useEffect(() => {
    if (!editor) return;
    const cardChanged = lastCardIdRef.current !== cardId;
    const serialized = JSON.stringify(normalizeSegments(segments));

    if (cardChanged) {
      lastCardIdRef.current = cardId;
      escapedAtPosRef.current = null;
      setMention(null);
    }

    if (cardChanged || serialized !== lastEmittedJsonRef.current) {
      suppressUpdateRef.current = true;
      editor.commands.setContent(segmentsToTiptapDoc(segments), false);
      lastEmittedJsonRef.current = serialized;
      suppressUpdateRef.current = false;
    }

    if (typeof restoreCaretPos === 'number') {
      const safePos = Math.max(1, Math.min(editor.state.doc.content.size, restoreCaretPos));
      editor.commands.focus(safePos);
      // Consume one-shot caret restoration so subsequent keystrokes never jump the cursor back
      clearEditorRestoreCaretPos();
    }
  }, [editor, cardId, segments, restoreCaretPos, clearEditorRestoreCaretPos]);

  // Expose caret-aware text insertion for placeholder quick-insert chips
  useEffect(() => {
    if (!insertTextRef) return;
    if (!editor) {
      insertTextRef.current = null;
      return;
    }
    insertTextRef.current = (text: string) => {
      editor.chain().focus().insertContent(text).run();
    };
    return () => {
      insertTextRef.current = null;
    };
  }, [editor, insertTextRef]);

  const insertReference = useCallback(
    (result: CardSearchResult) => {
      if (!editor || !mention) return;
      if (!result.isSelectable) {
        if (result.disabledReason) {
          showToast(formatRejectionShort(result.disabledReason), 'error');
        }
        return;
      }
      editor
        .chain()
        .focus()
        .deleteRange({ from: mention.from, to: mention.to })
        .insertContent({
          type: 'cardReference',
          attrs: {
            occurrenceId: newUpperUUID(),
            targetCardId: result.card.id,
          },
        })
        .run();
      setMention(null);
    },
    [editor, mention, showToast]
  );

  // Keyboard navigation inside `@` mention picker + `Ctrl+Shift+V` plain-text paste detection
  const handleKeyDown = (e: React.KeyboardEvent) => {
    if ((e.ctrlKey || e.metaKey) && e.shiftKey && !e.altKey && e.key.toLowerCase() === 'v') {
      forcePlainPasteRef.current = true;
      setTimeout(() => {
        forcePlainPasteRef.current = false;
      }, 250);
    }

    if (!mention) return;
    if (e.key === 'ArrowDown') {
      e.preventDefault();
      e.stopPropagation();
      setSelectedIdx((idx) => (mentionResults.length === 0 ? 0 : (idx + 1) % mentionResults.length));
    } else if (e.key === 'ArrowUp') {
      e.preventDefault();
      e.stopPropagation();
      setSelectedIdx((idx) =>
        mentionResults.length === 0 ? 0 : (idx - 1 + mentionResults.length) % mentionResults.length
      );
    } else if (e.key === 'Enter' || e.key === 'Tab') {
      if (mentionResults[selectedIdx]) {
        e.preventDefault();
        e.stopPropagation();
        insertReference(mentionResults[selectedIdx]);
      }
    } else if (e.key === 'Escape') {
      e.preventDefault();
      e.stopPropagation();
      setMention(null);
    }
  };

  // Process-private internal clipboard copy/cut/paste preserving live reference pills safely
  const handleCopyOrCut = (e: React.ClipboardEvent, isCut: boolean) => {
    if (!editor || editor.state.selection.empty) return;
    e.preventDefault();
    const selSegments = extractSelectionSegments(editor);
    const resolved = resolveSelection(selSegments, cardId, cardTitle, profileId, cardsById);
    const plainText = resolved.ok ? resolved.text : '';
    void window.summon.writeEditorSelection({
      plainText,
      profileId,
      segments: selSegments,
    });
    if (isCut) {
      editor.chain().focus().deleteSelection().run();
    }
  };

  const handlePaste = (e: React.ClipboardEvent) => {
    if (!editor) return;
    e.preventDefault();
    const forcePlain = forcePlainPasteRef.current;
    forcePlainPasteRef.current = false;

    const insertLiteralPlainText = (rawText: string) => {
      const normalized = rawText.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
      if (!normalized) return;
      const nodes = segmentsToTiptapInlineNodes([{ type: 'text', text: normalized }]) as JSONContent[];
      if (nodes.length > 0) {
        editor.chain().focus().insertContent(nodes).run();
      }
    };

    if (forcePlain) {
      void window.summon.readPlainClipboard().then(insertLiteralPlainText);
      return;
    }

    void window.summon.readPastePayload(profileId, cardId).then((res) => {
      if (res.rejectedReason) {
        showToast(res.rejectedReason, 'info');
      }
      if (res.mode === 'segments' && res.segments) {
        const nodes = segmentsToTiptapInlineNodes(res.segments) as JSONContent[];
        if (nodes.length > 0) {
          editor.chain().focus().insertContent(nodes).run();
        }
      } else if (res.mode === 'plainText' && res.plainText) {
        insertLiteralPlainText(res.plainText);
      }
    });
  };

  return (
    <div
      className="snippet-tiptap-editor"
      style={{ position: 'relative' }}
      onKeyDown={handleKeyDown}
      onCopy={(e) => handleCopyOrCut(e, false)}
      onCut={(e) => handleCopyOrCut(e, true)}
      onPaste={handlePaste}
    >
      <EditorContent editor={editor} />
      <div style={{ fontSize: 11, color: 'var(--text-tertiary)', marginTop: 4 }}>
        Type <code>@</code> to link another card · Type <code>@@</code> for a literal @ symbol
      </div>

      {mention &&
        createPortal(
          <div
            className="summon-panel"
            style={{
              position: 'fixed',
              left: Math.max(8, Math.min(mention.anchorX, window.innerWidth - 350)),
              top: Math.max(8, Math.min(mention.anchorY, window.innerHeight - 270)),
              width: 336,
              maxHeight: 256,
              overflowY: 'auto',
              zIndex: 990,
              padding: 6,
              display: 'flex',
              flexDirection: 'column',
              gap: 2,
            }}
          >
            {mentionResults.length === 0 ? (
              <div style={{ padding: '10px 8px', fontSize: 12, color: 'var(--text-secondary)' }}>
                No matching cards in this profile.
              </div>
            ) : (
              mentionResults.map((res, idx) => {
                const active = idx === selectedIdx;
                return (
                  <button
                    key={res.card.id}
                    type="button"
                    disabled={!res.isSelectable}
                    onMouseDown={(e) => {
                      e.preventDefault();
                      insertReference(res);
                    }}
                    onMouseEnter={() => setSelectedIdx(idx)}
                    style={{
                      width: '100%',
                      textAlign: 'left',
                      padding: '6px 8px',
                      borderRadius: 7,
                      border: 'none',
                      background: active ? 'var(--bg-subtle)' : 'transparent',
                      opacity: res.isSelectable ? 1 : 0.48,
                      display: 'flex',
                      flexDirection: 'column',
                      gap: 2,
                    }}
                  >
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 6 }}>
                      <span style={{ fontWeight: 600, fontSize: 12.5 }}>
                        <HighlightedText text={cardDisplayTitle(res.card)} range={res.titleHighlightRange} />
                      </span>
                      {res.tier && (
                        <span
                          style={{
                            fontSize: 10,
                            padding: '1px 5px',
                            borderRadius: 4,
                            background: 'var(--bg-header)',
                            color: 'var(--text-secondary)',
                          }}
                        >
                          {SEARCH_TIER_LABEL[res.tier]}
                        </span>
                      )}
                    </div>
                    {res.matchedExcerpt && (
                      <div
                        style={{
                          fontSize: 11,
                          color: 'var(--text-secondary)',
                          overflow: 'hidden',
                          textOverflow: 'ellipsis',
                          whiteSpace: 'nowrap',
                        }}
                      >
                        <HighlightedText
                          text={res.matchedExcerpt.text}
                          range={res.matchedExcerpt.highlightRange}
                        />
                      </div>
                    )}
                    {res.disabledReason && (
                      <div style={{ fontSize: 10.5, color: '#f87171' }}>
                        {formatRejectionShort(res.disabledReason)}
                      </div>
                    )}
                  </button>
                );
              })
            )}
          </div>,
          document.body
        )}
    </div>
  );
};

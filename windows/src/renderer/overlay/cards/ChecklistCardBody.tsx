// Interactive Checklist Card Body (`EXP02`, `docs/features/cards/checklist-cards.md`):
// Inline checkbox toggle, hover-revealed blank checkbox row below the last item, hover `×` delete,
// optional `@Card` linked pill with hover highlight, and 4-second undoable Reset (`↺`).

import React, { useEffect, useMemo, useRef, useState } from 'react';
import { Card, ChecklistItem, ChecklistPayload, cardDisplayTitle, newUpperUUID } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { InstantTooltip } from '../../components/InstantTooltip';
import { useCanvasStore } from '../../store/useCanvasStore';

interface ChecklistCardBodyProps {
  card: Card;
}

export const ChecklistCardBody: React.FC<ChecklistCardBodyProps> = ({ card }) => {
  const mutate = useCanvasStore((s) => s.mutate);
  const setHighlightedCardId = useCanvasStore((s) => s.setHighlightedCardId);
  const activateCard = useCanvasStore((s) => s.activateCard);

  const payload: ChecklistPayload =
    card.typePayload && 'items' in card.typePayload && 'outputSeparator' in card.typePayload
      ? (card.typePayload as ChecklistPayload)
      : { items: [], outputSeparator: 'double_newline' };

  // Narrow primitive selector: only observe linked card titles referenced by THIS checklist
  // so unrelated card edits/drags never re-render Checklist cards.
  const linkedTitlesKey = useCanvasStore((s) => {
    let out = '';
    for (const item of payload.items) {
      if (item.linkedCardId) {
        const target = s.cardsById[item.linkedCardId];
        const title = target ? cardDisplayTitle(target) : '';
        out += `${item.linkedCardId}\x1f${title}\x1e`;
      }
    }
    return out;
  });
  const linkedTitleById = useMemo(() => {
    const map: Record<string, string> = {};
    if (!linkedTitlesKey) return map;
    for (const entry of linkedTitlesKey.split('\x1e')) {
      if (!entry) continue;
      const sep = entry.indexOf('\x1f');
      if (sep > 0) {
        const id = entry.slice(0, sep);
        const title = entry.slice(sep + 1);
        if (title) map[id] = title;
      }
    }
    return map;
  }, [linkedTitlesKey]);

  const [newItemText, setNewItemText] = useState('');
  const [hoveredItemId, setHoveredItemId] = useState<string | null>(null);
  const [hoveringAddZone, setHoveringAddZone] = useState(false);
  const [addInputFocused, setAddInputFocused] = useState(false);
  const [undoBeforeReset, setUndoBeforeReset] = useState<ChecklistItem[] | null>(null);
  const undoTimerRef = useRef<number | null>(null);
  const addInputRef = useRef<HTMLInputElement | null>(null);

  useEffect(() => {
    return () => {
      if (undoTimerRef.current) window.clearTimeout(undoTimerRef.current);
    };
  }, []);

  const saveItems = (items: ChecklistItem[]) => {
    void mutate({
      type: 'updateCard',
      cardId: card.id,
      patch: {
        typePayload: {
          ...payload,
          items,
        },
      },
    });
  };

  const toggleItem = (itemId: string) => {
    const now = Date.now();
    saveItems(
      payload.items.map((item) =>
        item.id === itemId ? { ...item, isChecked: !item.isChecked, updatedAtMs: now } : item
      )
    );
  };

  const deleteItem = (itemId: string) => {
    if (hoveredItemId === itemId) setHoveredItemId(null);
    saveItems(payload.items.filter((item) => item.id !== itemId));
  };

  const addItem = () => {
    const text = newItemText.trim();
    if (!text) return;
    if (payload.items.length >= 200) return;
    const nextItem: ChecklistItem = {
      id: newUpperUUID(),
      text,
      isChecked: false,
      defaultChecked: false,
      linkedCardId: null,
      updatedAtMs: Date.now(),
    };
    setNewItemText('');
    saveItems([...payload.items, nextItem]);
  };

  const resetChecklist = () => {
    const prev = payload.items;
    const now = Date.now();
    saveItems(
      payload.items.map((item) => ({
        ...item,
        isChecked: Boolean(item.defaultChecked),
        updatedAtMs: now,
      }))
    );
    setUndoBeforeReset(prev);
    if (undoTimerRef.current) window.clearTimeout(undoTimerRef.current);
    undoTimerRef.current = window.setTimeout(() => setUndoBeforeReset(null), 4000);
  };

  const checkedCount = payload.items.filter((i) => i.isChecked).length;
  const showBlankAddRow =
    payload.items.length < 200 &&
    (payload.items.length === 0 || hoveringAddZone || addInputFocused || newItemText.length > 0);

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
      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', fontSize: 10.5, opacity: 0.78 }}>
        <span>
          {checkedCount}/{payload.items.length} checked
        </span>
        {payload.items.length > 0 && (
          <InstantTooltip label="Reset checkboxes to defaults">
            <button
              type="button"
              className="summon-icon-btn"
              onClick={resetChecklist}
              style={{ padding: '1px 4px', fontSize: 10.5 }}
            >
              <IconGlyph lucideName="RotateCcw" size={11} />
            </button>
          </InstantTooltip>
        )}
      </div>

      {undoBeforeReset && (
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
          <span>Checklist reset</span>
          <button
            type="button"
            className="summon-btn"
            style={{ fontSize: 10.5, padding: '1px 6px' }}
            onClick={() => {
              saveItems(undoBeforeReset);
              setUndoBeforeReset(null);
            }}
          >
            Undo
          </button>
        </div>
      )}

      <div style={{ flex: 1, minHeight: 0, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: 3 }}>
        {payload.items.map((item) => {
          const linkedTitle = item.linkedCardId ? linkedTitleById[item.linkedCardId] : undefined;
          const isHovered = hoveredItemId === item.id;
          return (
            <div
              key={item.id}
              onMouseEnter={() => setHoveredItemId(item.id)}
              onMouseLeave={() => setHoveredItemId((cur) => (cur === item.id ? null : cur))}
              onClick={() => toggleItem(item.id)}
              style={{
                display: 'flex',
                alignItems: 'flex-start',
                gap: 6,
                fontSize: 12,
                lineHeight: 1.35,
                padding: '2px 4px',
                borderRadius: 5,
                background: isHovered ? 'rgba(128,128,128,0.08)' : 'transparent',
                cursor: 'pointer',
              }}
            >
              <input
                type="checkbox"
                checked={item.isChecked}
                onClick={(e) => e.stopPropagation()}
                onChange={() => toggleItem(item.id)}
                style={{
                  marginTop: 2,
                  cursor: 'pointer',
                  flexShrink: 0,
                  accentColor: 'var(--card-icon-accent, var(--icon-accent, var(--accent)))',
                }}
              />
              <div style={{ flex: 1, minWidth: 0 }}>
                <span
                  style={{
                    textDecoration: item.isChecked ? 'line-through' : 'none',
                    opacity: item.isChecked ? 0.6 : 1,
                    wordBreak: 'break-word',
                  }}
                >
                  {item.text}
                </span>
                {item.linkedCardId && linkedTitle && (
                  <button
                    type="button"
                    className="summon-dashed-token"
                    onMouseEnter={() => setHighlightedCardId(item.linkedCardId!)}
                    onMouseLeave={() => setHighlightedCardId(null)}
                    onClick={(e) => {
                      e.stopPropagation();
                      void activateCard(item.linkedCardId!);
                    }}
                    title={`Run / activate @${linkedTitle}`}
                    style={{
                      marginLeft: 5,
                      cursor: 'pointer',
                    }}
                  >
                    @{linkedTitle}
                  </button>
                )}
              </div>
              <button
                type="button"
                title="Delete item"
                aria-label={`Delete ${item.text}`}
                onClick={(e) => {
                  e.stopPropagation();
                  deleteItem(item.id);
                }}
                style={{
                  border: 'none',
                  background: 'rgba(128,128,128,0.16)',
                  color: 'inherit',
                  width: 16,
                  height: 16,
                  borderRadius: 999,
                  display: 'inline-flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  cursor: 'pointer',
                  fontSize: 10,
                  flexShrink: 0,
                  padding: 0,
                  opacity: isHovered ? 0.72 : 0,
                  pointerEvents: isHovered ? 'auto' : 'none',
                }}
              >
                ×
              </button>
            </div>
          );
        })}

        {payload.items.length < 200 && (
          <div
            onMouseEnter={() => setHoveringAddZone(true)}
            onMouseLeave={() => setHoveringAddZone(false)}
            onClick={() => {
              setAddInputFocused(true);
              requestAnimationFrame(() => addInputRef.current?.focus());
            }}
            style={{
              minHeight: 30,
              display: 'flex',
              alignItems: 'center',
              gap: 6,
              padding: '2px 4px',
              borderRadius: 5,
              background: showBlankAddRow ? 'rgba(128,128,128,0.06)' : 'transparent',
              cursor: 'text',
            }}
          >
            {showBlankAddRow && (
              <>
                <input
                  type="checkbox"
                  checked={false}
                  readOnly
                  tabIndex={-1}
                  style={{ opacity: 0.45, pointerEvents: 'none', flexShrink: 0 }}
                />
                <input
                  ref={addInputRef}
                  type="text"
                  value={newItemText}
                  onFocus={() => setAddInputFocused(true)}
                  onBlur={() => {
                    if (newItemText.trim()) addItem();
                    setAddInputFocused(false);
                  }}
                  onChange={(e) => setNewItemText(e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter') {
                      e.preventDefault();
                      addItem();
                    } else if (e.key === 'Escape') {
                      e.preventDefault();
                      e.stopPropagation();
                      setNewItemText('');
                      e.currentTarget.blur();
                    }
                  }}
                  placeholder="New item…"
                  style={{
                    flex: 1,
                    fontSize: 12,
                    border: 'none',
                    background: 'transparent',
                    color: 'inherit',
                    outline: 'none',
                  }}
                />
              </>
            )}
          </div>
        )}
      </div>
    </div>
  );
};

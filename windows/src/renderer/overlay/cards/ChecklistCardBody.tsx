// Interactive Checklist Card Body (`EXP02`, `docs/features/cards/checklist-cards.md`):
// Inline checkbox toggle, quick-add row, optional `@Card` linked pill with hover highlight,
// and 4-second undoable Reset (`↺`) back to each item's `defaultChecked` state.

import React, { useEffect, useRef, useState } from 'react';
import { Card, ChecklistItem, ChecklistPayload, newUpperUUID } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { useCanvasStore } from '../../store/useCanvasStore';

interface ChecklistCardBodyProps {
  card: Card;
}

export const ChecklistCardBody: React.FC<ChecklistCardBodyProps> = ({ card }) => {
  const mutate = useCanvasStore((s) => s.mutate);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const setHighlightedCardId = useCanvasStore((s) => s.setHighlightedCardId);
  const activateCard = useCanvasStore((s) => s.activateCard);

  const payload: ChecklistPayload =
    card.typePayload && 'items' in card.typePayload && 'outputSeparator' in card.typePayload
      ? (card.typePayload as ChecklistPayload)
      : { items: [], outputSeparator: 'double_newline' };

  const [newItemText, setNewItemText] = useState('');
  const [undoBeforeReset, setUndoBeforeReset] = useState<ChecklistItem[] | null>(null);
  const undoTimerRef = useRef<number | null>(null);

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
          <button
            type="button"
            className="summon-icon-btn"
            title="Reset checkboxes to defaults (4s undo)"
            onClick={resetChecklist}
            style={{ padding: '1px 4px', fontSize: 10.5 }}
          >
            <IconGlyph lucideName="RotateCcw" size={11} />
          </button>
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
          const linked = item.linkedCardId ? cardsById[item.linkedCardId] : undefined;
          return (
            <div
              key={item.id}
              style={{
                display: 'flex',
                alignItems: 'flex-start',
                gap: 6,
                fontSize: 12,
                lineHeight: 1.35,
                padding: '2px 2px',
              }}
            >
              <input
                type="checkbox"
                checked={item.isChecked}
                onChange={() => toggleItem(item.id)}
                style={{ marginTop: 2, cursor: 'pointer', flexShrink: 0 }}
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
                {linked && (
                  <button
                    type="button"
                    onMouseEnter={() => setHighlightedCardId(linked.id)}
                    onMouseLeave={() => setHighlightedCardId(null)}
                    onClick={() => void activateCard(linked.id)}
                    title={`Run / activate @${linked.title}`}
                    style={{
                      marginLeft: 5,
                      fontSize: 10.5,
                      padding: '0 5px',
                      borderRadius: 999,
                      border: '1px solid var(--border-subtle)',
                      background: 'rgba(59, 130, 246, 0.14)',
                      color: 'inherit',
                      cursor: 'pointer',
                    }}
                  >
                    @{linked.title}
                  </button>
                )}
              </div>
            </div>
          );
        })}
      </div>

      <div style={{ display: 'flex', gap: 4, paddingTop: 2 }}>
        <input
          type="text"
          value={newItemText}
          onChange={(e) => setNewItemText(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Enter') {
              e.preventDefault();
              addItem();
            } else if (e.key === 'Escape') {
              e.preventDefault();
              e.stopPropagation();
              if (newItemText) setNewItemText('');
              else e.currentTarget.blur();
            }
          }}
          placeholder="+ Add item…"
          style={{
            flex: 1,
            fontSize: 11.5,
            padding: '3px 6px',
            borderRadius: 6,
            border: '1px solid var(--border-subtle)',
            background: 'rgba(128,128,128,0.10)',
            color: 'inherit',
            outline: 'none',
          }}
        />
      </div>
    </div>
  );
};

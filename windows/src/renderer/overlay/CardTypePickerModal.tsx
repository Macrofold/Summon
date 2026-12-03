// Card Type Picker modal supporting all 10 active MVP card types with 3-section grouping & live typeahead.

import React, { useMemo, useState } from 'react';
import { getCardTypeDescriptor } from '../../shared/cardBehaviorRegistry';
import { foldForPrefilter } from '../../shared/searchEngine';
import { ALL_CARD_TYPES, CARD_TYPE_META, CardPickerCategory, CardType } from '../../shared/types';
import { IconGlyph } from '../components/IconGlyph';
import { useCanvasStore } from '../store/useCanvasStore';

const CATEGORY_ORDER: readonly { id: CardPickerCategory; label: string }[] = [
  { id: 'composeAndVisuals', label: 'Compose & Notes' },
  { id: 'runAndStage', label: 'Run & Stage' },
  { id: 'aiAndAgents', label: 'AI & Agents' },
];

export const CardTypePickerModal: React.FC = () => {
  const recentCardTypes = useCanvasStore((s) => s.settings.recentCardTypes);
  const setCardTypePickerOpen = useCanvasStore((s) => s.setCardTypePickerOpen);
  const createCardAndEdit = useCanvasStore((s) => s.createCardAndEdit);

  const [query, setQuery] = useState('');
  const [selectedIdx, setSelectedIdx] = useState(0);

  const orderedAllTypes = useMemo<CardType[]>(() => {
    const seen = new Set<CardType>();
    const out: CardType[] = [];
    for (const t of [...recentCardTypes, ...ALL_CARD_TYPES]) {
      if (CARD_TYPE_META[t] && !seen.has(t)) {
        seen.add(t);
        out.push(t);
      }
    }
    return out;
  }, [recentCardTypes]);

  const trimmedQuery = query.trim();

  const { flatList, sections } = useMemo(() => {
    const q = foldForPrefilter(trimmedQuery);
    if (q) {
      const matched = orderedAllTypes.filter((t) => {
        const meta = CARD_TYPE_META[t];
        return (
          foldForPrefilter(meta.displayName).includes(q) ||
          foldForPrefilter(meta.subtitle).includes(q) ||
          foldForPrefilter(meta.searchKeywords).includes(q)
        );
      });
      return {
        flatList: matched,
        sections: [{ id: 'search', label: 'Matches', types: matched }],
      };
    }

    const grouped = CATEGORY_ORDER.map((cat) => ({
      id: cat.id,
      label: cat.label,
      types: orderedAllTypes.filter((t) => getCardTypeDescriptor(t).pickerCategory === cat.id),
    })).filter((g) => g.types.length > 0);

    return {
      flatList: grouped.flatMap((g) => g.types),
      sections: grouped,
    };
  }, [orderedAllTypes, trimmedQuery]);

  const handleKeyDown = (e: React.KeyboardEvent) => {
    if (e.key === 'ArrowDown') {
      e.preventDefault();
      setSelectedIdx((i) => (flatList.length === 0 ? 0 : (i + 1) % flatList.length));
    } else if (e.key === 'ArrowUp') {
      e.preventDefault();
      setSelectedIdx((i) => (flatList.length === 0 ? 0 : (i - 1 + flatList.length) % flatList.length));
    } else if (e.key === 'Enter' && flatList[selectedIdx]) {
      e.preventDefault();
      void createCardAndEdit(flatList[selectedIdx]);
    }
  };

  let runningIndex = 0;

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 820,
        background: 'rgba(0,0,0,0.36)',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: 20,
      }}
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) setCardTypePickerOpen(false);
      }}
    >
      <div
        className="summon-panel"
        style={{
          width: 460,
          maxWidth: '100%',
          maxHeight: '80vh',
          padding: 16,
          display: 'flex',
          flexDirection: 'column',
          gap: 10,
        }}
        onKeyDown={handleKeyDown}
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <div style={{ fontWeight: 700, fontSize: 15, fontFamily: 'var(--font-title)' }}>
            New Card
          </div>
          <button
            type="button"
            className="summon-icon-btn"
            onClick={() => setCardTypePickerOpen(false)}
          >
            <IconGlyph lucideName="X" size={16} />
          </button>
        </div>

        <input
          className="summon-input"
          autoFocus
          value={query}
          onChange={(e) => {
            setQuery(e.target.value);
            setSelectedIdx(0);
          }}
          placeholder="Search card types (Snippet, AI Task, Scratchpad, Checklist, Terminal…)"
        />

        <div style={{ display: 'flex', flexDirection: 'column', gap: 10, overflowY: 'auto', paddingRight: 2 }}>
          {sections.map((section) => (
            <div key={section.id} style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
              {!trimmedQuery && (
                <div
                  style={{
                    fontSize: 11,
                    fontWeight: 650,
                    letterSpacing: '0.04em',
                    textTransform: 'uppercase',
                    color: 'var(--text-secondary)',
                    padding: '2px 4px',
                  }}
                >
                  {section.label}
                </div>
              )}
              {section.types.map((cardType) => {
                const idx = runningIndex++;
                const meta = CARD_TYPE_META[cardType];
                const active = idx === selectedIdx;
                return (
                  <button
                    key={cardType}
                    type="button"
                    onMouseEnter={() => setSelectedIdx(idx)}
                    onClick={() => void createCardAndEdit(cardType)}
                    style={{
                      textAlign: 'left',
                      padding: '9px 12px',
                      borderRadius: 10,
                      border: active ? '1.5px solid var(--accent)' : '1px solid var(--border)',
                      background: active ? 'var(--bg-subtle)' : 'var(--bg-input)',
                      display: 'flex',
                      alignItems: 'center',
                      gap: 12,
                    }}
                  >
                    <div
                      style={{
                        width: 32,
                        height: 32,
                        borderRadius: 8,
                        background: 'var(--bg-header)',
                        color: 'var(--accent)',
                        display: 'flex',
                        alignItems: 'center',
                        justifyContent: 'center',
                        flexShrink: 0,
                      }}
                    >
                      <IconGlyph symbolName={meta.badgeIconName} fallbackCardType={cardType} size={17} />
                    </div>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontWeight: 650, fontSize: 13 }}>{meta.displayName}</div>
                      <div style={{ fontSize: 11.5, color: 'var(--text-secondary)', marginTop: 1 }}>
                        {meta.subtitle}
                      </div>
                    </div>
                  </button>
                );
              })}
            </div>
          ))}
        </div>
      </div>
    </div>
  );
};

// Card Type Picker modal ordered by recentCardTypes with live typeahead & full keyboard navigation.

import React, { useMemo, useState } from 'react';
import { foldForPrefilter } from '../../shared/searchEngine';
import { CARD_TYPE_META, CardType } from '../../shared/types';
import { IconGlyph } from '../components/IconGlyph';
import { useCanvasStore } from '../store/useCanvasStore';

export const CardTypePickerModal: React.FC = () => {
  const recentCardTypes = useCanvasStore((s) => s.settings.recentCardTypes);
  const setCardTypePickerOpen = useCanvasStore((s) => s.setCardTypePickerOpen);
  const createCardAndEdit = useCanvasStore((s) => s.createCardAndEdit);

  const [query, setQuery] = useState('');
  const [selectedIdx, setSelectedIdx] = useState(0);

  const filteredTypes = useMemo<CardType[]>(() => {
    const q = foldForPrefilter(query.trim());
    if (!q) return [...recentCardTypes];
    return recentCardTypes.filter((t) => {
      const meta = CARD_TYPE_META[t];
      return (
        foldForPrefilter(meta.displayName).includes(q) ||
        foldForPrefilter(meta.subtitle).includes(q) ||
        foldForPrefilter(meta.searchKeywords).includes(q)
      );
    });
  }, [recentCardTypes, query]);

  const handleKeyDown = (e: React.KeyboardEvent) => {
    if (e.key === 'ArrowDown') {
      e.preventDefault();
      setSelectedIdx((i) => (filteredTypes.length === 0 ? 0 : (i + 1) % filteredTypes.length));
    } else if (e.key === 'ArrowUp') {
      e.preventDefault();
      setSelectedIdx((i) =>
        filteredTypes.length === 0 ? 0 : (i - 1 + filteredTypes.length) % filteredTypes.length
      );
    } else if (e.key === 'Enter' && filteredTypes[selectedIdx]) {
      e.preventDefault();
      void createCardAndEdit(filteredTypes[selectedIdx]);
    }
  };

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
        style={{ width: 420, maxWidth: '100%', padding: 16, display: 'flex', flexDirection: 'column', gap: 10 }}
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
          placeholder="Filter card types (Snippet, Terminal, Browser)…"
        />

        <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
          {filteredTypes.map((cardType, idx) => {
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
                  padding: '10px 12px',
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
                    width: 34,
                    height: 34,
                    borderRadius: 9,
                    background: 'var(--bg-header)',
                    color: 'var(--accent)',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    flexShrink: 0,
                  }}
                >
                  <IconGlyph symbolName={meta.badgeIconName} fallbackCardType={cardType} size={18} />
                </div>
                <div style={{ flex: 1 }}>
                  <div style={{ fontWeight: 650, fontSize: 13.5 }}>{meta.displayName}</div>
                  <div style={{ fontSize: 11.5, color: 'var(--text-secondary)', marginTop: 2 }}>
                    {meta.subtitle}
                  </div>
                </div>
              </button>
            );
          })}
        </div>
      </div>
    </div>
  );
};

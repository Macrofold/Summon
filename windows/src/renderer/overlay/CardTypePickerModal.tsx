// Card Type Picker modal supporting all 10 active MVP card types in a compact 3-column grid
// with live typeahead, 2D keyboard navigation, and an instant custom-designed hover description card.

import React, { useMemo, useRef, useState } from 'react';
import { getCardTypeDescriptor } from '../../shared/cardBehaviorRegistry';
import { foldForPrefilter } from '../../shared/searchEngine';
import { ALL_CARD_TYPES, CARD_TYPE_META, CardPickerCategory, CardType } from '../../shared/types';
import { IconGlyph } from '../components/IconGlyph';
import { useCanvasStore } from '../store/useCanvasStore';

const COLUMNS_PER_ROW = 3;

const CATEGORY_ORDER: readonly { id: CardPickerCategory; label: string }[] = [
  { id: 'composeAndVisuals', label: 'Compose & Notes' },
  { id: 'runAndStage', label: 'Run & Stage' },
  { id: 'aiAndAgents', label: 'AI & Agents' },
];

const CATEGORY_LABEL_BY_ID: Record<CardPickerCategory, string> = {
  composeAndVisuals: 'Compose & Notes',
  runAndStage: 'Run & Stage',
  aiAndAgents: 'AI & Agents',
};

interface HoveredTileState {
  cardType: CardType;
  left: number;
  top: number;
  width: number;
  height: number;
}

export const CardTypePickerModal: React.FC = () => {
  const recentCardTypes = useCanvasStore((s) => s.settings.recentCardTypes);
  const profiles = useCanvasStore((s) => s.profiles);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const setCardTypePickerOpen = useCanvasStore((s) => s.setCardTypePickerOpen);
  const createCardAndEdit = useCanvasStore((s) => s.createCardAndEdit);

  const [query, setQuery] = useState('');
  const [selectedIdx, setSelectedIdx] = useState(0);
  const [hoveredTile, setHoveredTile] = useState<HoveredTileState | null>(null);
  const modalRef = useRef<HTMLDivElement | null>(null);

  const activeProfileName = profiles.find((p) => p.id === activeProfileId)?.name ?? 'Personal';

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

  const mostRecent = orderedAllTypes[0];
  const trimmedQuery = query.trim();

  const { flatList, sections, visualRows } = useMemo(() => {
    const q = foldForPrefilter(trimmedQuery);
    const buildRows = (secList: { id: string; label: string | null; types: CardType[] }[]) => {
      const rows: CardType[][] = [];
      for (const sec of secList) {
        for (let i = 0; i < sec.types.length; i += COLUMNS_PER_ROW) {
          rows.push(sec.types.slice(i, i + COLUMNS_PER_ROW));
        }
      }
      return rows;
    };

    if (q) {
      const matched = orderedAllTypes.filter((t) => {
        const meta = CARD_TYPE_META[t];
        return (
          foldForPrefilter(meta.displayName).includes(q) ||
          foldForPrefilter(meta.subtitle).includes(q) ||
          foldForPrefilter(meta.searchKeywords).includes(q)
        );
      });
      const sec = matched.length > 0 ? [{ id: 'search', label: null, types: matched }] : [];
      return { flatList: matched, sections: sec, visualRows: buildRows(sec) };
    }

    const grouped = CATEGORY_ORDER.map((cat) => ({
      id: cat.id,
      label: cat.label as string | null,
      types: orderedAllTypes.filter((t) => getCardTypeDescriptor(t).pickerCategory === cat.id),
    })).filter((g) => g.types.length > 0);

    return {
      flatList: grouped.flatMap((g) => g.types),
      sections: grouped,
      visualRows: buildRows(grouped),
    };
  }, [orderedAllTypes, trimmedQuery]);

  const moveVertical = (deltaRow: number) => {
    if (flatList.length === 0 || visualRows.length === 0) return;
    const currentType = flatList[selectedIdx];
    let curRow = 0;
    let curCol = 0;
    for (let r = 0; r < visualRows.length; r++) {
      const c = visualRows[r].indexOf(currentType);
      if (c >= 0) {
        curRow = r;
        curCol = c;
        break;
      }
    }
    const targetRow = visualRows[(curRow + deltaRow + visualRows.length) % visualRows.length];
    const targetType = targetRow[Math.min(curCol, targetRow.length - 1)];
    const nextIdx = flatList.indexOf(targetType);
    if (nextIdx >= 0) setSelectedIdx(nextIdx);
  };

  const handleKeyDown = (e: React.KeyboardEvent) => {
    if (e.key === 'ArrowRight') {
      e.preventDefault();
      setSelectedIdx((i) => (flatList.length === 0 ? 0 : (i + 1) % flatList.length));
    } else if (e.key === 'ArrowLeft') {
      e.preventDefault();
      setSelectedIdx((i) => (flatList.length === 0 ? 0 : (i - 1 + flatList.length) % flatList.length));
    } else if (e.key === 'ArrowDown') {
      e.preventDefault();
      moveVertical(1);
    } else if (e.key === 'ArrowUp') {
      e.preventDefault();
      moveVertical(-1);
    } else if (e.key === 'Enter' && flatList[selectedIdx]) {
      e.preventDefault();
      void createCardAndEdit(flatList[selectedIdx]);
    }
  };

  const handleTileHover = (cardType: CardType, idx: number, el: HTMLButtonElement) => {
    setSelectedIdx(idx);
    const modalRect = modalRef.current?.getBoundingClientRect();
    const tileRect = el.getBoundingClientRect();
    if (!modalRect) return;
    setHoveredTile({
      cardType,
      left: tileRect.left - modalRect.left,
      top: tileRect.top - modalRect.top,
      width: tileRect.width,
      height: tileRect.height,
    });
  };

  let runningIndex = 0;
  const modalWidth = modalRef.current?.clientWidth ?? 536;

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
        ref={modalRef}
        className="summon-panel"
        style={{
          position: 'relative',
          width: 536,
          maxWidth: '100%',
          maxHeight: '84vh',
          padding: 18,
          display: 'flex',
          flexDirection: 'column',
          gap: 12,
          overflow: 'visible',
        }}
        onPointerDown={(e) => e.stopPropagation()}
        onKeyDown={handleKeyDown}
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10 }}>
          <div>
            <div style={{ fontWeight: 700, fontSize: 15, fontFamily: 'var(--font-title)' }}>
              New Card
            </div>
            <div style={{ fontSize: 11.5, color: 'var(--text-secondary)', marginTop: 1 }}>
              Choose a card type for {activeProfileName}
            </div>
          </div>

          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <input
              className="summon-input"
              autoFocus
              value={query}
              onChange={(e) => {
                setQuery(e.target.value);
                setSelectedIdx(0);
                setHoveredTile(null);
              }}
              placeholder="Filter…"
              style={{ width: 148, padding: '5px 9px', fontSize: 12.5 }}
            />
            <button
              type="button"
              className="summon-icon-btn"
              onClick={() => setCardTypePickerOpen(false)}
              aria-label="Cancel new card"
            >
              <IconGlyph lucideName="X" size={15} />
            </button>
          </div>
        </div>

        <div
          style={{
            display: 'flex',
            flexDirection: 'column',
            gap: 12,
            overflowY: 'auto',
            padding: 4,
            margin: -4,
          }}
        >
          {sections.length === 0 ? (
            <div
              style={{
                height: 110,
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                borderRadius: 10,
                background: 'var(--bg-subtle)',
                color: 'var(--text-secondary)',
                fontSize: 12.5,
              }}
            >
              No card types match “{query}”
            </div>
          ) : (
            sections.map((section) => (
              <div key={section.id} style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
                {section.label && (
                  <div
                    style={{
                      fontSize: 10,
                      fontWeight: 650,
                      letterSpacing: '0.05em',
                      textTransform: 'uppercase',
                      color: 'var(--text-secondary)',
                      padding: '0 2px',
                    }}
                  >
                    {section.label}
                  </div>
                )}
                <div
                  style={{
                    display: 'grid',
                    gridTemplateColumns: 'repeat(3, minmax(0, 1fr))',
                    gap: 8,
                  }}
                >
                  {section.types.map((cardType) => {
                    const idx = runningIndex++;
                    const meta = CARD_TYPE_META[cardType];
                    const active = idx === selectedIdx || hoveredTile?.cardType === cardType;
                    const isRecent = cardType === mostRecent;
                    return (
                      <button
                        key={cardType}
                        type="button"
                        onMouseEnter={(e) => handleTileHover(cardType, idx, e.currentTarget)}
                        onMouseLeave={() =>
                          setHoveredTile((cur) => (cur?.cardType === cardType ? null : cur))
                        }
                        onClick={() => void createCardAndEdit(cardType)}
                        style={{
                          textAlign: 'left',
                          padding: '10px 11px',
                          minHeight: 74,
                          borderRadius: 10,
                          border: active ? '1.5px solid var(--accent)' : '1px solid var(--border)',
                          background: active ? 'var(--bg-subtle)' : 'var(--bg-input)',
                          display: 'flex',
                          flexDirection: 'column',
                          justifyContent: 'space-between',
                          gap: 8,
                          cursor: 'pointer',
                        }}
                      >
                        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 4 }}>
                          <div
                            style={{
                              width: 28,
                              height: 28,
                              borderRadius: 8,
                              background: active ? 'var(--accent)' : 'var(--bg-header)',
                              color: active ? 'var(--accent-text, #fff)' : 'var(--accent)',
                              display: 'flex',
                              alignItems: 'center',
                              justifyContent: 'center',
                              flexShrink: 0,
                            }}
                          >
                            <IconGlyph symbolName={meta.badgeIconName} fallbackCardType={cardType} size={15} />
                          </div>
                          {isRecent && (
                            <span
                              style={{
                                fontSize: 9.5,
                                fontWeight: 600,
                                color: 'var(--accent)',
                                background: 'var(--bg-header)',
                                padding: '2px 6px',
                                borderRadius: 999,
                              }}
                            >
                              Recent
                            </span>
                          )}
                        </div>
                        <div
                          style={{
                            fontWeight: 650,
                            fontSize: 12.5,
                            whiteSpace: 'nowrap',
                            overflow: 'hidden',
                            textOverflow: 'ellipsis',
                          }}
                        >
                          {meta.displayName}
                        </div>
                      </button>
                    );
                  })}
                </div>
              </div>
            ))
          )}
        </div>

        <div
          style={{
            display: 'flex',
            justifyContent: 'space-between',
            alignItems: 'center',
            fontSize: 10.5,
            color: 'var(--text-secondary)',
          }}
        >
          <span>Arrows to navigate · Enter to create · Esc to close</span>
          <span>Hover a card for details</span>
        </div>

        {/* Instant custom UI hover-over card (0 ms delay, non-blocking, never clipped) */}
        {hoveredTile && (() => {
          const meta = CARD_TYPE_META[hoveredTile.cardType];
          const categoryLabel =
            CATEGORY_LABEL_BY_ID[getCardTypeDescriptor(hoveredTile.cardType).pickerCategory];
          const bubbleWidth = Math.min(272, Math.max(220, modalWidth - 24));
          const tileMidX = hoveredTile.left + hoveredTile.width / 2;
          const clampedLeft = Math.max(12, Math.min(modalWidth - bubbleWidth - 12, tileMidX - bubbleWidth / 2));
          const placeBelow = hoveredTile.top < 78;
          return (
            <div
              className="summon-panel"
              style={{
                position: 'absolute',
                left: clampedLeft,
                top: placeBelow ? hoveredTile.top + hoveredTile.height + 8 : hoveredTile.top - 8,
                transform: placeBelow ? 'none' : 'translateY(-100%)',
                width: bubbleWidth,
                padding: '10px 12px',
                borderRadius: 11,
                border: '1.2px solid var(--accent)',
                boxShadow: '0 10px 26px rgba(0,0,0,0.28)',
                pointerEvents: 'none',
                zIndex: 90,
                display: 'flex',
                flexDirection: 'column',
                gap: 6,
              }}
            >
              <div style={{ display: 'flex', alignItems: 'center', gap: 7 }}>
                <div
                  style={{
                    width: 22,
                    height: 22,
                    borderRadius: 6,
                    background: 'var(--bg-header)',
                    color: 'var(--accent)',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    flexShrink: 0,
                  }}
                >
                  <IconGlyph symbolName={meta.badgeIconName} fallbackCardType={hoveredTile.cardType} size={13} />
                </div>
                <span style={{ fontWeight: 650, fontSize: 12.5 }}>{meta.displayName}</span>
                <span
                  style={{
                    marginLeft: 'auto',
                    fontSize: 9.5,
                    fontWeight: 600,
                    color: 'var(--accent)',
                    background: 'var(--bg-subtle)',
                    padding: '2px 6px',
                    borderRadius: 999,
                  }}
                >
                  {categoryLabel}
                </span>
              </div>
              <div style={{ fontSize: 11.5, lineHeight: 1.45, color: 'var(--text-secondary)' }}>
                {meta.subtitle}
              </div>
            </div>
          );
        })()}
      </div>
    </div>
  );
};

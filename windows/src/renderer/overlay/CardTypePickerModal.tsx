// Instant 1-click New Card modal ("Create First, Edit Next To It") supporting all 10 card types
// plus Spatial Zone in a deterministic 3-column grid with live typeahead and 0 ms hover details.

import React, { useMemo, useRef, useState } from 'react';
import { getCardTypeDescriptor } from '../../shared/cardBehaviorRegistry';
import { foldForPrefilter } from '../../shared/searchEngine';
import { ALL_CARD_TYPES, CARD_TYPE_META, CardPickerCategory, CardType } from '../../shared/types';
import { IconGlyph } from '../components/IconGlyph';
import { useCanvasStore } from '../store/useCanvasStore';

const COLUMNS_PER_ROW = 3;

type PickerOption =
  | { kind: 'card'; id: string; cardType: CardType }
  | { kind: 'spatial_zone'; id: 'spatial_zone' };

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

const ZONE_META = {
  displayName: 'Spatial Zone',
  subtitle: 'Tinted collapsible frame that groups and moves cards together on your canvas',
  categoryLabel: 'Organize',
  searchKeywords: 'zone spatial group section frame container box folder organize layout',
} as const;

interface HoveredTileState {
  option: PickerOption;
  left: number;
  top: number;
  width: number;
  height: number;
}

function optionDisplayInfo(option: PickerOption): {
  displayName: string;
  subtitle: string;
  categoryLabel: string;
  searchKeywords: string;
} {
  if (option.kind === 'spatial_zone') return ZONE_META;
  const meta = CARD_TYPE_META[option.cardType];
  return {
    displayName: meta.displayName,
    subtitle: meta.subtitle,
    categoryLabel: CATEGORY_LABEL_BY_ID[getCardTypeDescriptor(option.cardType).pickerCategory],
    searchKeywords: meta.searchKeywords,
  };
}

export const CardTypePickerModal: React.FC = () => {
  const recentCardTypes = useCanvasStore((s) => s.settings.recentCardTypes);
  const profiles = useCanvasStore((s) => s.profiles);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const setCardTypePickerOpen = useCanvasStore((s) => s.setCardTypePickerOpen);
  const createCardAndEdit = useCanvasStore((s) => s.createCardAndEdit);
  const createZone = useCanvasStore((s) => s.createZone);

  const [query, setQuery] = useState('');
  const [selectedIdx, setSelectedIdx] = useState(0);
  const [hoveredTile, setHoveredTile] = useState<HoveredTileState | null>(null);
  const modalRef = useRef<HTMLDivElement | null>(null);
  const filterInputRef = useRef<HTMLInputElement | null>(null);

  const activeProfileName = profiles.find((p) => p.id === activeProfileId)?.name ?? 'Personal';

  const orderedAllTypes = useMemo<CardType[]>(
    () => ALL_CARD_TYPES.filter((t) => Boolean(CARD_TYPE_META[t])),
    []
  );

  const recentBadgeSet = useMemo(() => new Set<CardType>(recentCardTypes.slice(0, 3)), [recentCardTypes]);
  const trimmedQuery = query.trim();

  const { flatList, sections, visualRows } = useMemo(() => {
    const q = foldForPrefilter(trimmedQuery);
    const buildRows = (secList: { id: string; label: string | null; options: PickerOption[] }[]) => {
      const rows: PickerOption[][] = [];
      for (const sec of secList) {
        for (let i = 0; i < sec.options.length; i += COLUMNS_PER_ROW) {
          rows.push(sec.options.slice(i, i + COLUMNS_PER_ROW));
        }
      }
      return rows;
    };

    if (q) {
      const allOptions: PickerOption[] = [
        ...orderedAllTypes.map((cardType): PickerOption => ({ kind: 'card', id: `card:${cardType}`, cardType })),
        { kind: 'spatial_zone', id: 'spatial_zone' },
      ];
      const matched = allOptions.filter((opt) => {
        const info = optionDisplayInfo(opt);
        return (
          foldForPrefilter(info.displayName).includes(q) ||
          foldForPrefilter(info.subtitle).includes(q) ||
          foldForPrefilter(info.searchKeywords).includes(q)
        );
      });
      const sec = matched.length > 0 ? [{ id: 'search', label: null, options: matched }] : [];
      return { flatList: matched, sections: sec, visualRows: buildRows(sec) };
    }

    const grouped: { id: string; label: string | null; options: PickerOption[] }[] = CATEGORY_ORDER.map((cat) => ({
      id: cat.id,
      label: cat.label as string | null,
      options: orderedAllTypes
        .filter((t) => getCardTypeDescriptor(t).pickerCategory === cat.id)
        .map((cardType): PickerOption => ({ kind: 'card', id: `card:${cardType}`, cardType })),
    })).filter((g) => g.options.length > 0);

    grouped.push({
      id: 'organize',
      label: 'Organize',
      options: [{ kind: 'spatial_zone', id: 'spatial_zone' }],
    });

    return {
      flatList: grouped.flatMap((g) => g.options),
      sections: grouped,
      visualRows: buildRows(grouped),
    };
  }, [orderedAllTypes, trimmedQuery]);

  const moveVertical = (deltaRow: number) => {
    if (flatList.length === 0 || visualRows.length === 0) return;
    const currentOpt = flatList[selectedIdx];
    let curRow = 0;
    let curCol = 0;
    for (let r = 0; r < visualRows.length; r++) {
      const c = visualRows[r].findIndex((o) => o.id === currentOpt.id);
      if (c >= 0) {
        curRow = r;
        curCol = c;
        break;
      }
    }
    const targetRow = visualRows[(curRow + deltaRow + visualRows.length) % visualRows.length];
    const targetOpt = targetRow[Math.min(curCol, targetRow.length - 1)];
    const nextIdx = flatList.findIndex((o) => o.id === targetOpt.id);
    if (nextIdx >= 0) setSelectedIdx(nextIdx);
  };

  const createOptionImmediately = (option: PickerOption) => {
    setHoveredTile(null);
    if (option.kind === 'spatial_zone') {
      setCardTypePickerOpen(false);
      void createZone();
      return;
    }
    void createCardAndEdit(option.cardType);
  };

  const handleKeyDown = (e: React.KeyboardEvent) => {
    const targetEl = e.target as HTMLElement | null;
    const isFilterInput = targetEl === filterInputRef.current;

    if (e.key === 'ArrowRight') {
      if (isFilterInput && query.length > 0) return;
      e.preventDefault();
      setSelectedIdx((i) => (flatList.length === 0 ? 0 : (i + 1) % flatList.length));
    } else if (e.key === 'ArrowLeft') {
      if (isFilterInput && query.length > 0) return;
      e.preventDefault();
      setSelectedIdx((i) => (flatList.length === 0 ? 0 : (i - 1 + flatList.length) % flatList.length));
    } else if (e.key === 'ArrowDown') {
      e.preventDefault();
      moveVertical(1);
    } else if (e.key === 'ArrowUp') {
      e.preventDefault();
      moveVertical(-1);
    } else if (e.key === 'Enter' && flatList[selectedIdx]) {
      if (targetEl?.tagName === 'BUTTON' && !targetEl.dataset.cardTypeTile) {
        return;
      }
      e.preventDefault();
      createOptionImmediately(flatList[selectedIdx]);
    }
  };

  const handleTileHover = (option: PickerOption, idx: number, el: HTMLButtonElement) => {
    setSelectedIdx(idx);
    const modalRect = modalRef.current?.getBoundingClientRect();
    const tileRect = el.getBoundingClientRect();
    if (!modalRect) return;
    setHoveredTile({
      option,
      left: tileRect.left - modalRect.left,
      top: tileRect.top - modalRect.top,
      width: tileRect.width,
      height: tileRect.height,
    });
  };

  let runningIndex = 0;
  const modalWidth = modalRef.current?.clientWidth ?? 548;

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
          width: 548,
          maxWidth: '100%',
          maxHeight: '86vh',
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
              Click any card or zone to add it to {activeProfileName}
            </div>
          </div>

          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <input
              ref={filterInputRef}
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
          onScroll={() => setHoveredTile(null)}
          style={{
            display: 'flex',
            flexDirection: 'column',
            gap: 11,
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
              No cards or zones match “{query}”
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
                  {section.options.map((option) => {
                    const idx = runningIndex++;
                    const info = optionDisplayInfo(option);
                    const active = idx === selectedIdx || hoveredTile?.option.id === option.id;
                    const isRecent = option.kind === 'card' && recentBadgeSet.has(option.cardType);
                    return (
                      <button
                        key={option.id}
                        type="button"
                        data-card-type-tile="true"
                        onMouseEnter={(e) => handleTileHover(option, idx, e.currentTarget)}
                        onMouseLeave={() =>
                          setHoveredTile((cur) => (cur?.option.id === option.id ? null : cur))
                        }
                        onClick={() => createOptionImmediately(option)}
                        style={{
                          textAlign: 'left',
                          padding: '9px 11px',
                          minHeight: 70,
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
                            {option.kind === 'spatial_zone' ? (
                              <IconGlyph lucideName="LayoutGrid" size={15} />
                            ) : (
                              <IconGlyph
                                symbolName={CARD_TYPE_META[option.cardType].badgeIconName}
                                fallbackCardType={option.cardType}
                                size={15}
                              />
                            )}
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
                          {info.displayName}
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
          <span>Hover any option for details</span>
        </div>

        {hoveredTile && (() => {
          const info = optionDisplayInfo(hoveredTile.option);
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
                  {hoveredTile.option.kind === 'spatial_zone' ? (
                    <IconGlyph lucideName="LayoutGrid" size={12} />
                  ) : (
                    <IconGlyph
                      symbolName={CARD_TYPE_META[hoveredTile.option.cardType].badgeIconName}
                      fallbackCardType={hoveredTile.option.cardType}
                      size={12}
                    />
                  )}
                </div>
                <strong style={{ fontSize: 12.5, flex: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                  {info.displayName}
                </strong>
                <span
                  style={{
                    fontSize: 9.5,
                    fontWeight: 600,
                    color: 'var(--accent)',
                    background: 'var(--bg-header)',
                    padding: '2px 6px',
                    borderRadius: 999,
                    flexShrink: 0,
                  }}
                >
                  {info.categoryLabel}
                </span>
              </div>
              <div style={{ fontSize: 11.5, color: 'var(--text-secondary)', lineHeight: 1.4 }}>
                {info.subtitle}
              </div>
            </div>
          );
        })()}
      </div>
    </div>
  );
};

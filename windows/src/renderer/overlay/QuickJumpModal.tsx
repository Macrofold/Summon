// Overlay Quick-Jump Command Palette (`Ctrl+K`, `EXP08a`) on Windows.
// Searches `Current Profile` or `All Profiles` in `< 15 ms` at 3,000 cards with recency boost,
// full keyboard shortcuts (`Enter`/`Alt+Enter`/`Ctrl+E`/`Ctrl+P`/`Ctrl+L`/`Esc`), and Browser occlusion safety.

import React, { useEffect, useMemo, useState } from 'react';
import { buildSearchIndex, searchIndexedCards } from '../../shared/searchEngine';
import { CARD_TYPE_META, Card, compareCardsByTitleAndId } from '../../shared/types';
import { IconGlyph } from '../components/IconGlyph';
import { useCanvasStore } from '../store/useCanvasStore';

interface QuickJumpItem {
  card: Card;
  profileName: string;
  isOtherProfile: boolean;
}

export const QuickJumpModal: React.FC = () => {
  const isOpen = useCanvasStore((s) => s.quickJumpOpen);
  const setOpen = useCanvasStore((s) => s.setQuickJumpOpen);
  const profiles = useCanvasStore((s) => s.profiles);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const searchIndex = useCanvasStore((s) => s.searchIndex);
  const recentIds = useCanvasStore((s) => s.recentActivatedCardIds);
  const isProfileLocked = useCanvasStore((s) => s.isProfileLocked);
  const setProfileLocked = useCanvasStore((s) => s.setProfileLocked);
  const mutate = useCanvasStore((s) => s.mutate);
  const activateCard = useCanvasStore((s) => s.activateCard);
  const openCardEditor = useCanvasStore((s) => s.openCardEditor);

  const [query, setQuery] = useState('');
  const [allProfiles, setAllProfiles] = useState(false);
  const [selectedIdx, setSelectedIdx] = useState(0);

  useEffect(() => {
    if (isOpen) {
      setQuery('');
      setSelectedIdx(0);
    }
  }, [isOpen]);

  const profileNames = useMemo(() => {
    const map = new Map<string, string>();
    for (const p of profiles) map.set(p.id, p.name);
    return map;
  }, [profiles]);

  // Build non-active profile search indexes ONCE when All Profiles mode opens, never per keystroke.
  const indexesByProfileId = useMemo(() => {
    const map = new Map<string, ReturnType<typeof buildSearchIndex>>();
    map.set(activeProfileId, searchIndex);
    if (!isOpen || !allProfiles) return map;
    const allCards = Object.values(cardsById);
    for (const profile of profiles) {
      if (profile.id !== activeProfileId) {
        map.set(profile.id, buildSearchIndex(profile.id, allCards));
      }
    }
    return map;
  }, [isOpen, allProfiles, cardsById, profiles, activeProfileId, searchIndex]);

  const results = useMemo<QuickJumpItem[]>(() => {
    if (!isOpen) return [];
    const trimmed = query.trim();
    if (!trimmed) {
      const scoped = allProfiles
        ? Object.values(cardsById)
        : Object.values(cardsById).filter((c) => c.profileId === activeProfileId);
      const recentRank = new Map<string, number>();
      recentIds.slice(0, 6).forEach((id, idx) => recentRank.set(id, idx));
      const sorted = [...scoped].sort((a, b) => {
        const ra = recentRank.get(a.id) ?? Number.MAX_SAFE_INTEGER;
        const rb = recentRank.get(b.id) ?? Number.MAX_SAFE_INTEGER;
        if (ra !== rb) return ra - rb;
        return compareCardsByTitleAndId(a, b);
      });
      return sorted.slice(0, 40).map((card) => ({
        card,
        profileName: profileNames.get(card.profileId) ?? 'Profile',
        isOtherProfile: card.profileId !== activeProfileId,
      }));
    }

    if (!allProfiles) {
      return searchIndexedCards(trimmed, activeProfileId, searchIndex)
        .slice(0, 40)
        .map((m) => ({
          card: m.card,
          profileName: profileNames.get(activeProfileId) ?? 'Profile',
          isOtherProfile: false,
        }));
    }

    const combined: Array<{ tier: number; item: QuickJumpItem }> = [];
    for (const profile of profiles) {
      const idx = indexesByProfileId.get(profile.id) ?? [];
      for (const m of searchIndexedCards(trimmed, profile.id, idx)) {
        combined.push({
          tier: m.tier ?? 99,
          item: {
            card: m.card,
            profileName: profile.name,
            isOtherProfile: profile.id !== activeProfileId,
          },
        });
      }
    }
    combined.sort((a, b) => {
      if (a.tier !== b.tier) return a.tier - b.tier;
      if (a.item.isOtherProfile !== b.item.isOtherProfile) return a.item.isOtherProfile ? 1 : -1;
      return compareCardsByTitleAndId(a.item.card, b.item.card);
    });
    return combined.slice(0, 40).map((x) => x.item);
  }, [isOpen, query, allProfiles, cardsById, activeProfileId, searchIndex, profiles, profileNames, recentIds, indexesByProfileId]);

  if (!isOpen) return null;

  const executeItem = async (item: QuickJumpItem, skipAutoPaste: boolean) => {
    if (item.isOtherProfile) {
      await mutate({ type: 'switchProfile', profileId: item.card.profileId });
    }
    setOpen(false);
    await activateCard(item.card.id, { skipAutoPaste });
  };

  const handleKeyDown = (e: React.KeyboardEvent) => {
    if (e.key === 'ArrowDown') {
      e.preventDefault();
      setSelectedIdx((i) => (results.length === 0 ? 0 : (i + 1) % results.length));
    } else if (e.key === 'ArrowUp') {
      e.preventDefault();
      setSelectedIdx((i) => (results.length === 0 ? 0 : (i - 1 + results.length) % results.length));
    } else if (e.key === 'Enter' && results[selectedIdx]) {
      e.preventDefault();
      void executeItem(results[selectedIdx], e.altKey);
    } else if (e.ctrlKey && e.key.toLowerCase() === 'e' && results[selectedIdx]) {
      e.preventDefault();
      const target = results[selectedIdx];
      void (async () => {
        if (target.isOtherProfile) {
          await mutate({ type: 'switchProfile', profileId: target.card.profileId });
        }
        setOpen(false);
        openCardEditor(target.card.id);
      })();
    } else if (e.ctrlKey && e.key.toLowerCase() === 'p' && results[selectedIdx]) {
      e.preventDefault();
      const target = results[selectedIdx];
      setOpen(false);
      void window.summon.pinToggle(target.card.id);
    } else if (e.ctrlKey && e.key.toLowerCase() === 'l') {
      e.preventDefault();
      setProfileLocked(!isProfileLocked);
    } else if (e.key === 'Escape') {
      e.stopPropagation();
      setOpen(false);
    }
  };

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 860,
        background: 'rgba(0,0,0,0.34)',
        display: 'flex',
        alignItems: 'flex-start',
        justifyContent: 'center',
        paddingTop: '12vh',
      }}
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) setOpen(false);
      }}
    >
      <div
        className="summon-panel"
        style={{ width: 540, maxWidth: '94vw', overflow: 'hidden', display: 'flex', flexDirection: 'column' }}
        onKeyDown={handleKeyDown}
      >
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: 10,
            padding: '10px 14px',
            borderBottom: '1px solid var(--border)',
          }}
        >
          <IconGlyph lucideName="Search" size={16} />
          <input
            autoFocus
            value={query}
            onChange={(e) => {
              setQuery(e.target.value);
              setSelectedIdx(0);
            }}
            placeholder="Jump to any card… (Enter runs, Ctrl+E edits)"
            style={{
              flex: 1,
              border: 'none',
              outline: 'none',
              background: 'transparent',
              color: 'var(--text-primary)',
              fontSize: 14,
            }}
          />
          <div style={{ display: 'flex', gap: 4 }}>
            <button
              type="button"
              className={!allProfiles ? 'summon-btn-primary' : 'summon-btn'}
              style={{ fontSize: 11, padding: '3px 8px' }}
              onClick={() => {
                setAllProfiles(false);
                setSelectedIdx(0);
              }}
            >
              Current
            </button>
            <button
              type="button"
              className={allProfiles ? 'summon-btn-primary' : 'summon-btn'}
              style={{ fontSize: 11, padding: '3px 8px' }}
              onClick={() => {
                setAllProfiles(true);
                setSelectedIdx(0);
              }}
            >
              All Profiles
            </button>
          </div>
        </div>

        <div style={{ maxHeight: 310, overflowY: 'auto', padding: 8, display: 'flex', flexDirection: 'column', gap: 3 }}>
          {results.length === 0 ? (
            <div style={{ padding: 28, textAlign: 'center', color: 'var(--text-secondary)', fontSize: 13 }}>
              No matching cards
            </div>
          ) : (
            results.map((item, idx) => {
              const active = idx === selectedIdx;
              const meta = CARD_TYPE_META[item.card.cardType];
              return (
                <button
                  key={item.card.id}
                  type="button"
                  onMouseEnter={() => setSelectedIdx(idx)}
                  onClick={(e) => void executeItem(item, e.altKey)}
                  style={{
                    textAlign: 'left',
                    padding: '8px 10px',
                    borderRadius: 8,
                    border: 'none',
                    background: active ? 'var(--bg-subtle)' : 'transparent',
                    color: 'var(--text-primary)',
                    display: 'flex',
                    alignItems: 'center',
                    gap: 10,
                    cursor: 'pointer',
                  }}
                >
                  <IconGlyph symbolName={meta.badgeIconName} fallbackCardType={item.card.cardType} size={15} />
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontSize: 13, fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                      {item.card.title.trim() || `Untitled ${meta.displayName}`}
                    </div>
                    {item.card.cardDescription && (
                      <div style={{ fontSize: 11, color: 'var(--text-secondary)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                        {item.card.cardDescription}
                      </div>
                    )}
                  </div>
                  {item.isOtherProfile && (
                    <span
                      style={{
                        fontSize: 10.5,
                        padding: '2px 6px',
                        borderRadius: 99,
                        background: 'var(--bg-header)',
                        color: 'var(--text-secondary)',
                      }}
                    >
                      {item.profileName}
                    </span>
                  )}
                  <span style={{ fontSize: 10.5, color: 'var(--text-secondary)' }}>{meta.displayName}</span>
                </button>
              );
            })
          )}
        </div>

        <div
          style={{
            display: 'flex',
            justifyContent: 'space-between',
            padding: '7px 14px',
            borderTop: '1px solid var(--border)',
            fontSize: 11,
            color: 'var(--text-secondary)',
          }}
        >
          <span>↵ Activate · Alt+↵ Copy · Ctrl+E Edit · Ctrl+P Pin · Ctrl+L Lock Profile</span>
          <span>Esc</span>
        </div>
      </div>
    </div>
  );
};

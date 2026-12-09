// Pure derived index builders for the Windows renderer store:
// search index maintenance, visible canvas cards, spatial zone membership, backlinks, and profile max-Z cache.

import { getOutgoingReferencedCardIds } from '../../shared/cardBehaviorRegistry';
import { getSpatialZoneMemberCardIds } from '../../shared/launcherAndMacro';
import { BacklinkEntry } from '../../shared/referenceGraph';
import {
  IndexedCardSearchEntry,
  buildSearchIndex,
  buildSearchIndexEntry,
} from '../../shared/searchEngine';
import { Card, SpatialZone, compareCardsByTitleAndId } from '../../shared/types';

export function indexFromCards(
  profileId: string,
  cardsById: Readonly<Record<string, Card>>
): IndexedCardSearchEntry[] {
  return buildSearchIndex(profileId, Object.values(cardsById));
}

export function buildVisibleCardIds(
  profileId: string,
  cardsById: Readonly<Record<string, Card>>,
  zonesById: Readonly<Record<string, SpatialZone>> = {}
): string[] {
  const hiddenByMinimizedZones = new Set<string>();
  for (const z of Object.values(zonesById)) {
    if (z.profileId === profileId && z.isMinimized) {
      for (const cid of z.minimizedCardIds) hiddenByMinimizedZones.add(cid);
    }
  }
  const ids: string[] = [];
  for (const card of Object.values(cardsById)) {
    if (card.profileId === profileId && card.isDedicatedVisible && !hiddenByMinimizedZones.has(card.id)) {
      ids.push(card.id);
    }
  }
  return ids;
}

function sameStringArray(a: readonly string[] | undefined, b: readonly string[]): boolean {
  if (!a || a.length !== b.length) return false;
  for (let i = 0; i < a.length; i += 1) {
    if (a[i] !== b[i]) return false;
  }
  return true;
}

/**
 * Precomputes Spatial Zone member card IDs once per structural/frame/zone change (mirroring macOS
 * `activeZoneMemberCardIdsByZoneId`) and preserves per-zone array identity when unchanged so
 * typing, checkbox toggles, or dragging a card in Zone A never re-renders sibling zones.
 */
export function buildZoneMemberCardIdsMap(
  profileId: string,
  cardsById: Readonly<Record<string, Card>>,
  zonesById: Readonly<Record<string, SpatialZone>>,
  previous?: Readonly<Record<string, string[]>>
): Record<string, string[]> {
  const profileZones: SpatialZone[] = [];
  for (const z of Object.values(zonesById)) {
    if (z.profileId === profileId) profileZones.push(z);
  }
  if (profileZones.length === 0) return {};

  const profileCards: Card[] = [];
  for (const c of Object.values(cardsById)) {
    if (c.profileId === profileId) profileCards.push(c);
  }

  const out: Record<string, string[]> = {};
  for (const zone of profileZones) {
    const computed = getSpatialZoneMemberCardIds(zone, profileZones, profileCards);
    const prev = previous?.[zone.id];
    out[zone.id] = prev && sameStringArray(prev, computed) ? prev : computed;
  }
  return out;
}

function extractRefCounts(card: Card | undefined, activeProfileId: string): Map<string, number> {
  const counts = new Map<string, number>();
  if (!card || card.profileId !== activeProfileId) return counts;
  for (const targetId of getOutgoingReferencedCardIds(card)) {
    if (targetId !== card.id) {
      counts.set(targetId, (counts.get(targetId) ?? 0) + 1);
    }
  }
  return counts;
}

function mapsEqual(a: Map<string, number>, b: Map<string, number>): boolean {
  if (a.size !== b.size) return false;
  for (const [k, v] of a) {
    if (b.get(k) !== v) return false;
  }
  return true;
}

export function buildBacklinksForProfile(
  profileId: string,
  cardsById: Readonly<Record<string, Card>>
): Record<string, Record<string, number>> {
  const map: Record<string, Record<string, number>> = {};
  for (const card of Object.values(cardsById)) {
    if (card.profileId !== profileId) continue;
    for (const targetId of getOutgoingReferencedCardIds(card)) {
      if (targetId === card.id) continue;
      let parents = map[targetId];
      if (!parents) {
        parents = {};
        map[targetId] = parents;
      }
      parents[card.id] = (parents[card.id] ?? 0) + 1;
    }
  }
  return map;
}

export function updateBacklinksOnCardChange(
  prevMap: Record<string, Record<string, number>>,
  prevCard: Card | undefined,
  nextCard: Card | undefined,
  activeProfileId: string
): Record<string, Record<string, number>> {
  const oldRefs = extractRefCounts(prevCard, activeProfileId);
  const newRefs = extractRefCounts(nextCard, activeProfileId);
  const deletedId = !nextCard && prevCard ? prevCard.id : null;
  const hasDeletedTarget = Boolean(deletedId && prevMap[deletedId]);

  if (mapsEqual(oldRefs, newRefs) && !hasDeletedTarget) {
    return prevMap;
  }

  const nextMap: Record<string, Record<string, number>> = { ...prevMap };
  const ownerId = nextCard?.id ?? prevCard?.id ?? '';

  for (const targetId of oldRefs.keys()) {
    if (newRefs.has(targetId)) continue;
    const existing = nextMap[targetId];
    if (!existing) continue;
    const cloned = { ...existing };
    delete cloned[ownerId];
    if (Object.keys(cloned).length === 0) {
      delete nextMap[targetId];
    } else {
      nextMap[targetId] = cloned;
    }
  }

  for (const [targetId, count] of newRefs.entries()) {
    const existing = nextMap[targetId];
    nextMap[targetId] = existing ? { ...existing, [ownerId]: count } : { [ownerId]: count };
  }

  if (deletedId) {
    delete nextMap[deletedId];
  }
  return nextMap;
}

export function getSortedBacklinksForCard(
  targetCardId: string,
  backlinksByTarget: Readonly<Record<string, Readonly<Record<string, number>>>>,
  cardsById: Readonly<Record<string, Card>>
): BacklinkEntry[] {
  const parents = backlinksByTarget[targetCardId];
  if (!parents) return [];
  const entries: BacklinkEntry[] = [];
  for (const [parentId, occurrenceCount] of Object.entries(parents)) {
    const parentCard = cardsById[parentId];
    if (parentCard) {
      entries.push({ parentCard, occurrenceCount });
    }
  }
  entries.sort((a, b) => compareCardsByTitleAndId(a.parentCard, b.parentCard));
  return entries;
}

function didSearchOrMasterListFieldsChange(prev: Card, next: Card): boolean {
  return (
    prev.title !== next.title ||
    prev.cardDescription !== next.cardDescription ||
    prev.segments !== next.segments ||
    prev.cardType !== next.cardType ||
    prev.terminalDirectory !== next.terminalDirectory ||
    prev.terminalCommand !== next.terminalCommand ||
    prev.browserURL !== next.browserURL ||
    prev.typePayload !== next.typePayload ||
    prev.presets !== next.presets ||
    prev.isDedicatedVisible !== next.isDedicatedVisible ||
    prev.backgroundColorHex !== next.backgroundColorHex ||
    prev.foregroundColorHex !== next.foregroundColorHex ||
    prev.labelMode !== next.labelMode ||
    prev.symbolName !== next.symbolName
  );
}

/**
 * Incrementally maintains the `(title, id)`-sorted search index without O(N log N) re-sorts:
 * - Geometry/zIndex/editor-flag updates return the exact same array reference (zero Master List re-render).
 * - In-place updates (same title) replace 1 element with zero sorting.
 * - Inserts/renames use O(log N) binary search placement.
 */
export function upsertInSearchIndex(
  index: IndexedCardSearchEntry[],
  prevCard: Card | undefined,
  card: Card,
  activeProfileId: string
): IndexedCardSearchEntry[] {
  if (card.profileId !== activeProfileId) {
    if (!prevCard || prevCard.profileId !== activeProfileId) {
      return index;
    }
    return index.filter((e) => e.card.id !== card.id);
  }

  if (prevCard && prevCard.profileId === activeProfileId) {
    if (!didSearchOrMasterListFieldsChange(prevCard, card)) {
      return index;
    }
    if (prevCard.title === card.title) {
      const existingIdx = index.findIndex((e) => e.card.id === card.id);
      if (existingIdx >= 0) {
        const next = index.slice();
        next[existingIdx] = buildSearchIndexEntry(card);
        return next;
      }
    }
  }

  const entry = buildSearchIndexEntry(card);
  const withoutOld =
    prevCard && prevCard.profileId === activeProfileId
      ? index.filter((e) => e.card.id !== card.id)
      : index.slice();

  let lo = 0;
  let hi = withoutOld.length;
  while (lo < hi) {
    const mid = (lo + hi) >>> 1;
    if (compareCardsByTitleAndId(withoutOld[mid].card, card) < 0) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  withoutOld.splice(lo, 0, entry);
  return withoutOld;
}

export function buildTopZByProfile(
  cardsById: Readonly<Record<string, Card>>
): Record<string, { maxZ: number; soleTopCardId: string | null }> {
  const out: Record<string, { maxZ: number; soleTopCardId: string | null }> = {};
  for (const card of Object.values(cardsById)) {
    const cur = out[card.profileId];
    if (!cur || card.zIndex > cur.maxZ) {
      out[card.profileId] = { maxZ: card.zIndex, soleTopCardId: card.id };
    } else if (card.zIndex === cur.maxZ) {
      cur.soleTopCardId = null;
    }
  }
  return out;
}

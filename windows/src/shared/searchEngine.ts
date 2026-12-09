// 3-tier field-priority search engine (Title -> Description -> Own Literal Content) with hard reference
// boundaries, NFD diacritic folding with exact UTF-16 highlight ranges, and O(1) cycle-ancestor disabling.
// Mirrors Summon/Engine/SearchEngine.swift 1:1.

import { ReferenceRejectionReason } from './referenceGraph';
import { Card, cardDisplayTitle, compareCardsByTitleAndId } from './types';
import { getOutgoingReferencedCardIds, getSearchableLiteralRuns, isProseReferenceTarget } from './cardBehaviorRegistry';

export type SearchMatchTier = 1 | 2 | 3; // 1 = title, 2 = description, 3 = content

export const SEARCH_TIER_LABEL: Record<SearchMatchTier, string> = {
  1: 'Title',
  2: 'Description',
  3: 'Content',
};

export interface Utf16Range {
  location: number;
  length: number;
}

export interface HighlightedExcerpt {
  text: string;
  highlightRange: Utf16Range;
}

export interface CardSearchResult {
  card: Card;
  tier: SearchMatchTier | null;
  isPrefixMatch: boolean;
  titleHighlightRange: Utf16Range | null;
  matchedExcerpt: HighlightedExcerpt | null;
  disabledReason: ReferenceRejectionReason | null;
  isSelectable: boolean;
}

export interface IndexedCardSearchEntry {
  card: Card;
  foldedTitle: string;
  foldedDescription: string;
  literalRuns: string[];
  foldedLiteralRuns: string[];
}

const NON_ASCII_RE = /[^\x00-\x7f]/;
const COMBINING_MARKS_RE = /[\u0300-\u036f]/g;

/**
 * Fast Unicode case+diacritic folding used for O(N) candidate pre-filtering.
 * Pure-ASCII fast path avoids NFD allocation (~20x faster for English/code cards).
 */
export function foldForPrefilter(text: string): string {
  if (!text) return '';
  if (!NON_ASCII_RE.test(text)) {
    return text.toLowerCase();
  }
  return text.normalize('NFD').replace(COMBINING_MARKS_RE, '').toLowerCase();
}

export function buildSearchIndexEntry(card: Card): IndexedCardSearchEntry {
  const literalRuns = getSearchableLiteralRuns(card);
  return {
    card,
    foldedTitle: foldForPrefilter(cardDisplayTitle(card)),
    foldedDescription: card.cardDescription ? foldForPrefilter(card.cardDescription) : '',
    literalRuns,
    foldedLiteralRuns: literalRuns.map(foldForPrefilter),
  };
}

export function buildSearchIndex(profileId: string, cards: Iterable<Card>): IndexedCardSearchEntry[] {
  const filtered: Card[] = [];
  for (const card of cards) {
    if (card.profileId === profileId) filtered.push(card);
  }
  filtered.sort(compareCardsByTitleAndId);
  return filtered.map(buildSearchIndexEntry);
}

/**
 * Finds the first case-insensitive, diacritic-insensitive substring match in `original`
 * and returns its exact UTF-16 `{ location, length }` span in `original` (never corrupted by NFD expansion).
 */
export function findDiacriticInsensitiveRange(original: string, rawQuery: string): Utf16Range | null {
  const foldedNeedle = foldForPrefilter(rawQuery);
  if (!foldedNeedle) return null;

  // Pure ASCII fast path: 1:1 UTF-16 index correspondence
  if (!NON_ASCII_RE.test(original) && !NON_ASCII_RE.test(rawQuery)) {
    const idx = original.toLowerCase().indexOf(foldedNeedle);
    if (idx < 0) return null;
    return { location: idx, length: foldedNeedle.length };
  }

  // Full Unicode path: map each folded character back to its original UTF-16 start/end offset
  let folded = '';
  const origStarts: number[] = [];
  const origEnds: number[] = [];

  for (let i = 0; i < original.length; ) {
    const cp = original.codePointAt(i)!;
    const step = cp > 0xffff ? 2 : 1;
    const end = i + step;
    const ch = original.slice(i, end);
    const norm = ch.normalize('NFD').replace(COMBINING_MARKS_RE, '').toLowerCase();
    if (norm.length === 0) {
      // Combining mark attached to previous base character: extend previous end span
      if (origEnds.length > 0) {
        origEnds[origEnds.length - 1] = end;
      }
    } else {
      for (let j = 0; j < norm.length; j++) {
        folded += norm[j];
        origStarts.push(i);
        origEnds.push(end);
      }
    }
    i = end;
  }

  const matchIdx = folded.indexOf(foldedNeedle);
  if (matchIdx < 0) return null;

  const startOrig = origStarts[matchIdx];
  let endOrig = origEnds[matchIdx + foldedNeedle.length - 1];
  // Consume any trailing combining marks immediately following the matched base character
  while (endOrig < original.length) {
    const nextCp = original.codePointAt(endOrig)!;
    const nextStep = nextCp > 0xffff ? 2 : 1;
    const nextCh = original.slice(endOrig, endOrig + nextStep);
    if (nextCh.replace(COMBINING_MARKS_RE, '').length === 0) {
      endOrig += nextStep;
    } else {
      break;
    }
  }
  return { location: startOrig, length: endOrig - startOrig };
}

interface LineMatch {
  line: string;
  range: Utf16Range;
  isFieldStart: boolean;
  isLineStart: boolean;
}

function isNewlineCode(code: number): boolean {
  return code === 0x0a || code === 0x0d || code === 0x2028 || code === 0x2029;
}

function findBestLineMatch(text: string, query: string): LineMatch | null {
  const firstMatch = findDiacriticInsensitiveRange(text, query);
  if (!firstMatch) return null;

  let lineStart = firstMatch.location;
  while (lineStart > 0 && !isNewlineCode(text.charCodeAt(lineStart - 1))) {
    lineStart -= 1;
  }
  let lineEnd = firstMatch.location + firstMatch.length;
  while (lineEnd < text.length && !isNewlineCode(text.charCodeAt(lineEnd))) {
    lineEnd += 1;
  }

  const line = text.slice(lineStart, lineEnd);
  return {
    line,
    range: {
      location: firstMatch.location - lineStart,
      length: firstMatch.length,
    },
    isFieldStart: firstMatch.location === 0,
    isLineStart: firstMatch.location === lineStart,
  };
}

/**
 * Centers a long matching line around the matched substring with `…` ellipses while guaranteeing
 * the entire matched substring remains visible and its UTF-16 `highlightRange` maps cleanly.
 */
export function makeCenteredExcerpt(
  line: string,
  matchRange: Utf16Range,
  maxLength = 92
): HighlightedExcerpt {
  if (line.length <= maxLength) {
    return { text: line, highlightRange: { ...matchRange } };
  }

  const matchStart = matchRange.location;
  const matchLen = matchRange.length;
  const targetBudget = Math.max(maxLength, matchLen + 12);
  const remaining = Math.max(0, targetBudget - matchLen);
  const leadingBudget = Math.floor(remaining / 2);
  const trailingBudget = remaining - leadingBudget;

  let windowStart = Math.max(0, matchStart - leadingBudget);
  let windowEnd = Math.min(line.length, matchStart + matchLen + trailingBudget);

  if (windowStart === 0) {
    windowEnd = Math.min(line.length, targetBudget);
  } else if (windowEnd === line.length) {
    windowStart = Math.max(0, line.length - targetBudget);
  }

  windowStart = Math.min(windowStart, matchStart);
  windowEnd = Math.max(windowEnd, matchStart + matchLen);

  // Avoid splitting UTF-16 surrogate pairs at window boundaries
  if (windowStart > 0 && line.charCodeAt(windowStart) >= 0xdc00 && line.charCodeAt(windowStart) <= 0xdfff) {
    windowStart -= 1;
  }
  if (
    windowEnd < line.length &&
    line.charCodeAt(windowEnd - 1) >= 0xd800 &&
    line.charCodeAt(windowEnd - 1) <= 0xdbff
  ) {
    windowEnd += 1;
  }

  const needsLeading = windowStart > 0;
  const needsTrailing = windowEnd < line.length;
  const prefix = needsLeading ? '…' : '';
  const suffix = needsTrailing ? '…' : '';
  const excerpt = `${prefix}${line.slice(windowStart, windowEnd)}${suffix}`;

  return {
    text: excerpt,
    highlightRange: {
      location: prefix.length + (matchStart - windowStart),
      length: matchLen,
    },
  };
}

function computeAncestors(
  targetCardId: string,
  entries: readonly IndexedCardSearchEntry[],
  reverseAdjacency?: Readonly<Record<string, Readonly<Record<string, number>>>>
): Set<string> {
  if (reverseAdjacency) {
    const ancestors = new Set<string>();
    const initialParents = reverseAdjacency[targetCardId];
    if (!initialParents) return ancestors;
    const queue: string[] = Object.keys(initialParents);
    let head = 0;
    while (head < queue.length) {
      const current = queue[head++];
      if (ancestors.has(current)) continue;
      ancestors.add(current);
      const parents = reverseAdjacency[current];
      if (parents) {
        for (const p of Object.keys(parents)) {
          if (!ancestors.has(p)) queue.push(p);
        }
      }
    }
    return ancestors;
  }

  const reverseAdj = new Map<string, string[]>();
  for (const entry of entries) {
    for (const targetId of getOutgoingReferencedCardIds(entry.card)) {
      let parents = reverseAdj.get(targetId);
      if (!parents) {
        parents = [];
        reverseAdj.set(targetId, parents);
      }
      parents.push(entry.card.id);
    }
  }

  const ancestors = new Set<string>();
  const queue: string[] = [...(reverseAdj.get(targetCardId) ?? [])];
  let head = 0;
  while (head < queue.length) {
    const current = queue[head++];
    if (ancestors.has(current)) continue;
    ancestors.add(current);
    const parents = reverseAdj.get(current);
    if (parents) {
      for (const p of parents) queue.push(p);
    }
  }
  return ancestors;
}

/**
 * High-throughput 3-tier search over a cached per-profile `IndexedCardSearchEntry[]`.
 * Tier 1: Canonical title -> Tier 2: Description -> Tier 3: Own literal runs (references are hard boundaries).
 * Callers maintaining incremental reverse backlinks can pass `reverseAdjacency` to avoid O(N) graph builds per keystroke.
 */
export function searchIndexedCards(
  rawQuery: string,
  profileId: string,
  indexedEntries: readonly IndexedCardSearchEntry[],
  sourceCardId?: string | null,
  reverseAdjacency?: Readonly<Record<string, Readonly<Record<string, number>>>>
): CardSearchResult[] {
  const query = rawQuery.trim();
  const disallowedCycleTargets = sourceCardId
    ? computeAncestors(sourceCardId, indexedEntries, reverseAdjacency)
    : new Set<string>();

  const disabledReasonFor = (candidate: Card): ReferenceRejectionReason | null => {
    if (!sourceCardId) return null;
    if (candidate.id === sourceCardId) return { kind: 'selfReference' };
    if (!isProseReferenceTarget(candidate.cardType)) {
      return { kind: 'unsupportedTargetType', targetTitle: cardDisplayTitle(candidate), cardType: candidate.cardType };
    }
    if (disallowedCycleTargets.has(candidate.id)) {
      return { kind: 'circularReference', targetTitle: cardDisplayTitle(candidate) };
    }
    if (candidate.profileId !== profileId) {
      return { kind: 'crossProfile', targetTitle: cardDisplayTitle(candidate) };
    }
    return null;
  };

  if (query.length === 0) {
    return indexedEntries.map((entry) => {
      const reason = disabledReasonFor(entry.card);
      return {
        card: entry.card,
        tier: null,
        isPrefixMatch: false,
        titleHighlightRange: null,
        matchedExcerpt: null,
        disabledReason: reason,
        isSelectable: reason === null,
      };
    });
  }

  const foldedQuery = foldForPrefilter(query);
  const results: CardSearchResult[] = [];

  for (let i = 0; i < indexedEntries.length; i++) {
    const entry = indexedEntries[i];
    const card = entry.card;

    // Tier 1: Full canonical display title
    if (entry.foldedTitle.includes(foldedQuery)) {
      const range = findDiacriticInsensitiveRange(cardDisplayTitle(card), query);
      if (range) {
        const reason = disabledReasonFor(card);
        results.push({
          card,
          tier: 1,
          isPrefixMatch: range.location === 0,
          titleHighlightRange: range,
          matchedExcerpt: null,
          disabledReason: reason,
          isSelectable: reason === null,
        });
        continue;
      }
    }

    // Tier 2: Optional description
    if (entry.foldedDescription.length > 0 && entry.foldedDescription.includes(foldedQuery)) {
      const match = findBestLineMatch(card.cardDescription, query);
      if (match) {
        const reason = disabledReasonFor(card);
        results.push({
          card,
          tier: 2,
          isPrefixMatch: match.isFieldStart,
          titleHighlightRange: null,
          matchedExcerpt: makeCenteredExcerpt(match.line, match.range),
          disabledReason: reason,
          isSelectable: reason === null,
        });
        continue;
      }
    }

    // Tier 3: Own literal text runs (references are strict hard boundaries; never bridge across them)
    let bestContent: LineMatch | null = null;
    for (let r = 0; r < entry.foldedLiteralRuns.length; r++) {
      const foldedRun = entry.foldedLiteralRuns[r];
      if (!foldedRun || !foldedRun.includes(foldedQuery)) continue;
      const match = findBestLineMatch(entry.literalRuns[r], query);
      if (match) {
        if (!bestContent) {
          bestContent = match;
          if (match.isLineStart) break;
        } else if (match.isLineStart && !bestContent.isLineStart) {
          bestContent = match;
          break;
        }
      }
    }

    if (bestContent) {
      const reason = disabledReasonFor(card);
      results.push({
        card,
        tier: 3,
        isPrefixMatch: bestContent.isLineStart,
        titleHighlightRange: null,
        matchedExcerpt: makeCenteredExcerpt(bestContent.line, bestContent.range),
        disabledReason: reason,
        isSelectable: reason === null,
      });
    }
  }

  results.sort((a, b) => {
    const aTier = a.tier ?? 99;
    const bTier = b.tier ?? 99;
    if (aTier !== bTier) return aTier - bTier;
    if (a.isPrefixMatch !== b.isPrefixMatch) return a.isPrefixMatch ? -1 : 1;
    return compareCardsByTitleAndId(a.card, b.card);
  });

  return results;
}

export function searchCards(
  rawQuery: string,
  profileId: string,
  cards: Iterable<Card>,
  sourceCardId?: string | null
): CardSearchResult[] {
  const index = buildSearchIndex(profileId, cards);
  return searchIndexedCards(rawQuery, profileId, index, sourceCardId);
}

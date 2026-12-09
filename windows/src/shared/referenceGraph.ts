// Reference DAG backlinks, validation & O(V+E) linear cycle counter mirroring Summon/Engine/ReferenceGraph.swift 1:1.

import { CARD_TYPE_META, Card, CardType, ContentSegment, cardDisplayTitle, compareCardsByTitleAndId } from './types';
import { getOutgoingReferencedCardIds, isProseReferenceTarget } from './cardBehaviorRegistry';

export interface BacklinkEntry {
  parentCard: Card;
  occurrenceCount: number;
}

export type ReferenceRejectionReason =
  | { kind: 'selfReference' }
  | { kind: 'circularReference'; targetTitle: string }
  | { kind: 'missingTarget'; targetId: string }
  | { kind: 'crossProfile'; targetTitle: string | null }
  | { kind: 'sourceCardMissing' }
  | { kind: 'unsupportedTargetType'; targetTitle: string; cardType: CardType };

export function formatRejectionShort(reason: ReferenceRejectionReason): string {
  switch (reason.kind) {
    case 'selfReference':
      return 'Cannot reference itself';
    case 'circularReference':
      return 'Would create a circular reference';
    case 'missingTarget':
      return 'Referenced card no longer exists';
    case 'crossProfile':
      return reason.targetTitle
        ? `“${reason.targetTitle}” belongs to another profile and cannot be referenced here`
        : 'Cannot reference a card from another profile';
    case 'sourceCardMissing':
      return 'Current card is unavailable';
    case 'unsupportedTargetType':
      return `${CARD_TYPE_META[reason.cardType].displayName} cards cannot be embedded as @ text references`;
  }
}

export function formatRejectionDetailed(reason: ReferenceRejectionReason): string {
  switch (reason.kind) {
    case 'selfReference':
      return 'A card cannot reference itself.';
    case 'circularReference':
      return `Adding “${reason.targetTitle}” would create a circular reference.`;
    case 'missingTarget':
      return `Referenced card (${reason.targetId.slice(0, 8)}) no longer exists.`;
    case 'crossProfile':
      return reason.targetTitle
        ? `“${reason.targetTitle}” belongs to a different profile. Cross-profile live references are not allowed.`
        : 'Cross-profile live references are not allowed.';
    case 'sourceCardMissing':
      return 'The target card cannot be modified because it no longer exists.';
    case 'unsupportedTargetType':
      return `“${reason.targetTitle}” is a ${CARD_TYPE_META[reason.cardType].displayName} card and does not produce embeddable @ text output.`;
  }
}

/**
 * Derives all distinct direct parent cards in the same profile referencing `targetCardId`,
 * along with exact occurrence counts, sorted by case-insensitive title then stable ID.
 */
export function directParentsOf(
  targetCardId: string,
  profileId: string,
  cards: Iterable<Card>
): BacklinkEntry[] {
  const entries: BacklinkEntry[] = [];
  for (const card of cards) {
    if (card.profileId !== profileId) continue;
    let count = 0;
    for (const refId of getOutgoingReferencedCardIds(card)) {
      if (refId === targetCardId) {
        count += 1;
      }
    }
    if (count > 0) {
      entries.push({ parentCard: card, occurrenceCount: count });
    }
  }
  entries.sort((a, b) => compareCardsByTitleAndId(a.parentCard, b.parentCard));
  return entries;
}

/**
 * Iterative BFS checking reachability from `startCardId` to `destination` within `profileId`.
 */
export function canReach(
  startCardId: string,
  destination: string,
  profileId: string,
  cardsById: Readonly<Record<string, Card>>
): boolean {
  const visited = new Set<string>();
  const queue: string[] = [startCardId];
  let head = 0;

  while (head < queue.length) {
    const current = queue[head++];
    if (visited.has(current)) continue;
    visited.add(current);
    const card = cardsById[current];
    if (!card || card.profileId !== profileId) continue;

    for (const nextId of getOutgoingReferencedCardIds(card)) {
      if (nextId === destination) return true;
      if (!visited.has(nextId)) {
        queue.push(nextId);
      }
    }
  }
  return false;
}

/**
 * Validates whether `sourceCardId` (owned by `profileId`) may add or restore a reference to `targetCardId`.
 */
export function validateReference(
  sourceCardId: string,
  targetCardId: string,
  profileId: string,
  cardsById: Readonly<Record<string, Card>>,
  requireProseReferenceTarget = false
): ReferenceRejectionReason | null {
  const source = cardsById[sourceCardId];
  if (!source || source.profileId !== profileId) {
    return { kind: 'sourceCardMissing' };
  }
  const target = cardsById[targetCardId];
  if (!target) {
    return { kind: 'missingTarget', targetId: targetCardId };
  }
  if (target.profileId !== profileId) {
    return { kind: 'crossProfile', targetTitle: cardDisplayTitle(target) };
  }
  if (sourceCardId === targetCardId) {
    return { kind: 'selfReference' };
  }
  if (requireProseReferenceTarget && !isProseReferenceTarget(target.cardType)) {
    return { kind: 'unsupportedTargetType', targetTitle: cardDisplayTitle(target), cardType: target.cardType };
  }
  if (canReach(targetCardId, sourceCardId, profileId, cardsById)) {
    return { kind: 'circularReference', targetTitle: cardDisplayTitle(target) };
  }
  return null;
}

/**
 * Validates all unique reference targets within a segment array before insertion into `sourceCardId`.
 */
export function validateSegments(
  segments: readonly ContentSegment[],
  sourceCardId: string,
  profileId: string,
  cardsById: Readonly<Record<string, Card>>,
  requireProseReferenceTarget = true
): ReferenceRejectionReason | null {
  const checked = new Set<string>();
  for (const seg of segments) {
    if (seg.type !== 'reference') continue;
    const targetId = seg.reference.targetCardId;
    if (checked.has(targetId)) continue;
    checked.add(targetId);
    const rejection = validateReference(sourceCardId, targetId, profileId, cardsById, requireProseReferenceTarget);
    if (rejection) return rejection;
  }
  return null;
}

/**
 * Validates all outgoing references from any card (segments, checklist links, macro steps, AI Task prompts, Launcher inputs).
 */
export function validateOutgoingCardReferences(
  targetCardIds: readonly string[],
  sourceCardId: string,
  profileId: string,
  cardsById: Readonly<Record<string, Card>>,
  requireProseReferenceTarget = false
): ReferenceRejectionReason | null {
  const checked = new Set<string>();
  for (const targetId of targetCardIds) {
    if (checked.has(targetId)) continue;
    checked.add(targetId);
    const rejection = validateReference(sourceCardId, targetId, profileId, cardsById, requireProseReferenceTarget);
    if (rejection) return rejection;
  }
  return null;
}

/**
 * Iterative O(V + E) 3-color DFS counting back-edges (self-references and cycles) per profile.
 * Shared by `.summon.json` import inspection so 3,000-card deep chains never stall.
 */
export function countCyclicReferencesLinear(
  snippetIdsByProfile: ReadonlyMap<string, readonly string[]>,
  cardsById: Readonly<Record<string, Card>>
): number {
  // 0 = unvisited, 1 = on active recursion stack, 2 = completely explored
  const color = new Map<string, number>();
  let cycleEdgeCount = 0;

  for (const [profileId, cardIds] of snippetIdsByProfile.entries()) {
    for (const startId of cardIds) {
      if (color.has(startId)) continue;
      const startCard = cardsById[startId];
      const stack: Array<{ id: string; refs: string[]; nextIndex: number }> = [
        { id: startId, refs: startCard ? getOutgoingReferencedCardIds(startCard) : [], nextIndex: 0 },
      ];
      color.set(startId, 1);

      while (stack.length > 0) {
        const top = stack[stack.length - 1];
        if (top.nextIndex >= top.refs.length) {
          stack.pop();
          color.set(top.id, 2);
          continue;
        }
        const targetId = top.refs[top.nextIndex++];
        const target = cardsById[targetId];
        if (!target || target.profileId !== profileId) continue;

        const state = color.get(targetId) ?? 0;
        if (state === 1) {
          cycleEdgeCount += 1;
        } else if (state === 0) {
          color.set(targetId, 1);
          stack.push({ id: targetId, refs: getOutgoingReferencedCardIds(target), nextIndex: 0 });
        }
      }
    }
  }
  return cycleEdgeCount;
}

// Fast, zero-dependency resolved text metrics (`EXP09`, `OQ-COMP-03`) — 1:1 mirror of Summon/Engine/AI/TokenEstimator.swift.

import { parsePlaceholders } from './placeholderEngine';
import { RuntimeOutputSnapshot, resolveSelection } from './referenceResolver';
import { AITaskPayload, Card, CardType, ScratchpadPayload } from './types';

export interface TokenMetrics {
  estimatedTokens: number;
  words: number;
  chars: number;
  hasApproximatePlaceholders: boolean;
}

export interface TokenBreakdownEntry {
  id: string;
  label: string;
  cardType?: CardType;
  metrics: TokenMetrics;
}

export interface ComposedTokenReport {
  total: TokenMetrics;
  breakdown: TokenBreakdownEntry[];
  budgetLimit: number | null;
  isOverBudget: boolean;
}

export function formatTokenBadge(metrics: TokenMetrics): string {
  return `~${metrics.estimatedTokens.toLocaleString()} tok`;
}

export function formatDetailedTokenFooter(metrics: TokenMetrics): string {
  return `~${metrics.estimatedTokens.toLocaleString()} tokens · ${metrics.words.toLocaleString()} words · ${metrics.chars.toLocaleString()} chars`;
}

/**
 * Single-pass O(N) BPE-calibrated heuristic token/word/char estimator (`< 2 ms` on 250 KB prompts).
 */
export function estimateTokens(text: string, hasApproximatePlaceholders = false): TokenMetrics {
  if (!text) {
    return { estimatedTokens: 0, words: 0, chars: 0, hasApproximatePlaceholders };
  }

  let tokenScore = 0;
  let words = 0;
  let chars = 0;
  let asciiWordRun = 0;
  let digitRun = 0;
  let inWord = false;
  const len = text.length;

  // Avoid inner closures so V8 unboxes all counters into registers (< 2 ms on 250 KB prompts).
  for (let i = 0; i < len; i++) {
    const code = text.charCodeAt(i);
    if (code < 0x80) {
      chars += 1;
      if ((code >= 0x41 && code <= 0x5a) || (code >= 0x61 && code <= 0x7a) || code === 0x5f) {
        if (digitRun > 0) {
          tokenScore += ((digitRun + 2) / 3) | 0;
          digitRun = 0;
        }
        asciiWordRun += 1;
        if (!inWord) {
          words += 1;
          inWord = true;
        }
      } else if (code >= 0x30 && code <= 0x39) {
        if (asciiWordRun > 0) {
          tokenScore += asciiWordRun <= 7 ? 1.0 : 1.0 + (asciiWordRun - 7) / 4.5;
          asciiWordRun = 0;
        }
        digitRun += 1;
        if (!inWord) {
          words += 1;
          inWord = true;
        }
      } else {
        if (asciiWordRun > 0) {
          tokenScore += asciiWordRun <= 7 ? 1.0 : 1.0 + (asciiWordRun - 7) / 4.5;
          asciiWordRun = 0;
        }
        if (digitRun > 0) {
          tokenScore += ((digitRun + 2) / 3) | 0;
          digitRun = 0;
        }
        inWord = false;
        if (code === 0x0a) {
          tokenScore += 0.5;
        } else if (code !== 0x20 && code !== 0x09 && code !== 0x0d) {
          tokenScore += 0.65;
        }
      }
    } else {
      if (asciiWordRun > 0) {
        tokenScore += asciiWordRun <= 7 ? 1.0 : 1.0 + (asciiWordRun - 7) / 4.5;
        asciiWordRun = 0;
      }
      if (digitRun > 0) {
        tokenScore += ((digitRun + 2) / 3) | 0;
        digitRun = 0;
      }
      chars += 1;
      if (!inWord) {
        words += 1;
        inWord = true;
      }
      if (code >= 0xd800 && code <= 0xdbff) {
        tokenScore += 2.0;
        i += 1;
      } else if (code >= 0x0800) {
        tokenScore += 1.4;
      } else {
        tokenScore += 0.85;
      }
    }
  }
  if (asciiWordRun > 0) {
    tokenScore += asciiWordRun <= 7 ? 1.0 : 1.0 + (asciiWordRun - 7) / 4.5;
  }
  if (digitRun > 0) {
    tokenScore += ((digitRun + 2) / 3) | 0;
  }

  return {
    estimatedTokens: Math.max(1, Math.round(tokenScore)),
    words,
    chars,
    hasApproximatePlaceholders,
  };
}

export function analyzeCardTokens(
  card: Card,
  snapshot: Readonly<Record<string, Card>>,
  runtimeOutputs?: RuntimeOutputSnapshot,
): ComposedTokenReport {
  const budgetRaw = (card.typePayload as { tokenBudgetWarning?: number | null } | null)?.tokenBudgetWarning;
  const budgetLimit = typeof budgetRaw === 'number' && budgetRaw > 0 ? budgetRaw : null;

  if (card.cardType === 'scratchpad') {
    const md = (card.typePayload as ScratchpadPayload | null)?.markdown ?? '';
    const total = estimateTokens(md);
    return {
      total,
      breakdown: md ? [{ id: 'own', label: 'Scratchpad Markdown', cardType: 'scratchpad', metrics: total }] : [],
      budgetLimit,
      isOverBudget: budgetLimit !== null && total.estimatedTokens > budgetLimit,
    };
  }

  if (card.cardType === 'snippet' || card.cardType === 'ai_task') {
    const segments =
      card.cardType === 'ai_task'
        ? ((card.typePayload as AITaskPayload | null)?.promptSegments ?? card.segments)
        : card.segments;

    const ownParts: string[] = [];
    const fullParts: string[] = [];
    const childTotals = new Map<string, { title: string; type: CardType; text: string }>();
    const childOrder: string[] = [];

    for (const seg of segments) {
      if (seg.type === 'text') {
        ownParts.push(seg.text);
        fullParts.push(seg.text);
      } else {
        const target = snapshot[seg.reference.targetCardId];
        if (!target) continue;
        const resolved = resolveSelection([seg], card.id, card.title, card.profileId, snapshot, {
          runtimeOutputs,
        });
        const text = resolved.ok ? resolved.text : '';
        fullParts.push(text);
        const existing = childTotals.get(target.id);
        if (existing) {
          existing.text += text;
        } else {
          childOrder.push(target.id);
          childTotals.set(target.id, { title: target.title, type: target.cardType, text });
        }
      }
    }

    const combined = fullParts.join('');
    const total = estimateTokens(combined, parsePlaceholders(combined).hasInteractiveFields);
    const breakdown: TokenBreakdownEntry[] = [];
    const ownText = ownParts.join('');
    if (ownText) {
      breakdown.push({
        id: 'own',
        label: 'Own text',
        cardType: card.cardType,
        metrics: estimateTokens(ownText, parsePlaceholders(ownText).hasInteractiveFields),
      });
    }
    for (const childId of childOrder) {
      const entry = childTotals.get(childId);
      if (entry) {
        breakdown.push({
          id: childId,
          label: `@${entry.title}`,
          cardType: entry.type,
          metrics: estimateTokens(entry.text, parsePlaceholders(entry.text).hasInteractiveFields),
        });
      }
    }

    return {
      total,
      breakdown,
      budgetLimit,
      isOverBudget: budgetLimit !== null && total.estimatedTokens > budgetLimit,
    };
  }

  const total = estimateTokens(card.cardDescription ?? '');
  return {
    total,
    breakdown: [],
    budgetLimit,
    isOverBudget: budgetLimit !== null && total.estimatedTokens > budgetLimit,
  };
}

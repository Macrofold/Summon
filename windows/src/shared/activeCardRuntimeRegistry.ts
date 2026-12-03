// Unified runtime badge state registry (EXP00) driving Canvas cards, Master List rows,
// Pinned windows, and Minimized Spatial Zone indicator dots from one source of truth.
// Mirrors Summon/Engine/ActiveCardRuntimeRegistry.swift 1:1.

export type CardRuntimeBadgeState =
  | { kind: 'idle' }
  | { kind: 'running'; detail: string | null }
  | { kind: 'needsInput'; prompt: string }
  | { kind: 'completed'; unread: boolean }
  | { kind: 'failed'; message: string };

export const IDLE_BADGE_STATE: CardRuntimeBadgeState = { kind: 'idle' };

export function isRuntimeBadgeActive(state: CardRuntimeBadgeState): boolean {
  return state.kind === 'running' || state.kind === 'needsInput';
}

export function runtimeBadgePriority(state: CardRuntimeBadgeState): number {
  switch (state.kind) {
    case 'needsInput':
      return 4;
    case 'running':
      return 3;
    case 'failed':
      return 2;
    case 'completed':
      return state.unread ? 1 : 0;
    case 'idle':
      return 0;
  }
}

export class ActiveCardRuntimeRegistry {
  private readonly statesByCardId = new Map<string, CardRuntimeBadgeState>();

  public setState(cardId: string, state: CardRuntimeBadgeState): void {
    if (state.kind === 'idle') {
      this.statesByCardId.delete(cardId);
    } else {
      this.statesByCardId.set(cardId, state);
    }
  }

  public clearState(cardId: string): void {
    this.statesByCardId.delete(cardId);
  }

  public getState(cardId: string): CardRuntimeBadgeState {
    return this.statesByCardId.get(cardId) ?? IDLE_BADGE_STATE;
  }

  public markCompletedRead(cardId: string): void {
    const current = this.statesByCardId.get(cardId);
    if (current?.kind === 'completed' && current.unread) {
      this.statesByCardId.set(cardId, { kind: 'completed', unread: false });
    }
  }

  public snapshotRecord(): Record<string, CardRuntimeBadgeState> {
    const out: Record<string, CardRuntimeBadgeState> = {};
    for (const [id, state] of this.statesByCardId.entries()) {
      out[id] = state;
    }
    return out;
  }

  public aggregateState(cardIds: Iterable<string>): CardRuntimeBadgeState {
    let best: CardRuntimeBadgeState = IDLE_BADGE_STATE;
    for (const id of cardIds) {
      const candidate = this.getState(id);
      if (runtimeBadgePriority(candidate) > runtimeBadgePriority(best)) {
        best = candidate;
      }
    }
    return best;
  }
}

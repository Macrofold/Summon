// Pure World capacity policy verified identically across macOS and Windows against
// `shared/sync-contract/plan-capacity-vectors.json`. Zero feature, card-type, or theme gates.

export const FREE_MAX_WORKSPACES = 1;
export const FREE_MAX_CARDS = 15;

export type PlanLimitViolation = 'workspaces' | 'cards';

export function evaluatePlanCapacity(params: {
  hasLocalPro: boolean;
  enforcePlanLimits: boolean;
  activeWorkspaces: number;
  activeCards: number;
  addWorkspaces?: number;
  addCards?: number;
}): PlanLimitViolation | null {
  if (!params.enforcePlanLimits || params.hasLocalPro) {
    return null;
  }
  const addWorkspaces = params.addWorkspaces ?? 0;
  const addCards = params.addCards ?? 0;
  if (addWorkspaces > 0 && params.activeWorkspaces + addWorkspaces > FREE_MAX_WORKSPACES) {
    return 'workspaces';
  }
  if (addCards > 0 && params.activeCards + addCards > FREE_MAX_CARDS) {
    return 'cards';
  }
  return null;
}

/**
 * Returns true when the local workspace holds only a single empty default board so importing
 * a 1-workspace Starter Board or `.summon.json` replaces it cleanly in place under the 1-workspace Free cap.
 */
export function shouldReplaceEmptySingleWorkspace(params: {
  profileCount: number;
  activeCardCount: number;
  zoneCount?: number;
}): boolean {
  return params.profileCount === 1 && params.activeCardCount === 0 && (params.zoneCount ?? 0) === 0;
}

export function formatPlanLimitError(violation: PlanLimitViolation): string {
  if (violation === 'workspaces') {
    return `Summon Free includes up to ${FREE_MAX_WORKSPACES} workspace. Unlock Summon Pro ($29 one-time) for unlimited local workspaces, or add Personal Cloud Sync.`;
  }
  return `Summon Free includes up to ${FREE_MAX_CARDS} cards. Unlock Summon Pro ($29 one-time) for unlimited local cards, or add Personal Cloud Sync.`;
}

/**
 * Extracts a `summon://` protocol URL from Electron `process.argv` or `second-instance` argv.
 */
export function extractSummonDeepLinkFromArgv(argv: readonly string[]): string | null {
  for (const arg of argv) {
    const trimmed = arg.trim();
    if (trimmed.toLowerCase().startsWith('summon://')) {
      return trimmed;
    }
  }
  return null;
}

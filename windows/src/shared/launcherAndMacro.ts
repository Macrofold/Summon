// Pure cross-process Wave 3 Workbench engines for Windows:
// - Launcher URL scheme safety (`EXP04`, `OQ-CARD-06`)
// - Macro static preflight flattening, cycle detection, 25-step safety cap & unified placeholder collection (`OQ-CARD-05`)
// - Spatial Zone highest-zIndex containment (`EXP08b`, `OQ-FLOW-04`)
// - Outward File Board OS Drag state machine (`EXP06`, `OQ-CARD-08`, `EXP-W3-FILE-DRAG`)

import { resolveCard, resolveSelection, RuntimeOutputSnapshot } from './referenceResolver';
import {
  Card,
  LauncherPayload,
  MacroPayload,
  MacroStep,
  SpatialZone,
  StoredRect,
  cardDisplayTitle,
} from './types';

export const BLOCKED_URL_SCHEMES = new Set(['javascript', 'vbscript', 'data', 'file']);
export const MAX_MACRO_FLATTENED_STEPS = 25;
export const MANAGED_VAULT_MAX_FILE_BYTES = 25 * 1024 * 1024;
export const MANAGED_VAULT_MAX_BOARD_BYTES = 100 * 1024 * 1024;

export type LauncherValidationResult =
  | { ok: true; url: string; scheme: string }
  | { ok: false; code: 'blocked_scheme' | 'invalid_target'; error: string };

/**
 * Validates URL / deep link targets for Launcher cards (`OQ-CARD-06`).
 * Blocks `javascript:`, `vbscript:`, `data:`, and `file:` in URL mode while allowing `https:`, `vscode:`, `linear:`, etc.
 */
export function validateLauncherUrlTarget(raw: string): LauncherValidationResult {
  const trimmed = raw.trim();
  if (!trimmed) {
    return { ok: false, code: 'invalid_target', error: 'Launcher URL target is empty.' };
  }
  const match = /^([a-zA-Z][a-zA-Z0-9+.-]*):/.exec(trimmed);
  if (!match) {
    return { ok: false, code: 'invalid_target', error: `Invalid URL or deep link: ${trimmed}` };
  }
  const scheme = match[1].toLowerCase();
  if (BLOCKED_URL_SCHEMES.has(scheme)) {
    return { ok: false, code: 'blocked_scheme', error: `Blocked unsafe URL scheme '${scheme}:'.` };
  }
  return { ok: true, url: trimmed, scheme };
}

export type MacroFlattenResult =
  | { ok: true; steps: MacroStep[] }
  | { ok: false; code: 'empty_macro' | 'cycle_detected' | 'step_limit_exceeded'; error: string; chain?: string[] };

/**
 * Iteratively flattens nested Macros, detects circular references with full chain,
 * and enforces the hard 25-step safety limit (`OQ-CARD-05`).
 */
export function flattenMacroSteps(
  rootCardId: string,
  cardsById: Record<string, Card>
): MacroFlattenResult {
  const root = cardsById[rootCardId];
  const rootPayload = root?.cardType === 'macro' ? (root.typePayload as MacroPayload | null) : null;
  if (!root || !rootPayload || !Array.isArray(rootPayload.steps) || rootPayload.steps.length === 0) {
    return { ok: false, code: 'empty_macro', error: 'This Macro has no steps configured.' };
  }

  const flattened: MacroStep[] = [];
  const stack: Array<{ cardId: string; title: string; steps: MacroStep[]; idx: number }> = [
    { cardId: root.id, title: cardDisplayTitle(root), steps: rootPayload.steps, idx: 0 },
  ];
  const activeIds = new Set<string>([root.id]);

  while (stack.length > 0) {
    const top = stack[stack.length - 1];
    if (top.idx >= top.steps.length) {
      stack.pop();
      activeIds.delete(top.cardId);
      continue;
    }

    const step = top.steps[top.idx++];
    if (step.kind === 'card' && step.targetCardId) {
      const target = cardsById[step.targetCardId];
      if (target && target.cardType === 'macro') {
        if (activeIds.has(target.id)) {
          const chain = [...stack.map((f) => f.title), cardDisplayTitle(target)];
          return {
            ok: false,
            code: 'cycle_detected',
            chain,
            error: `Circular Macro detected: ${chain.join(' → ')}.`,
          };
        }
        const nested = target.typePayload as MacroPayload | null;
        if (nested && Array.isArray(nested.steps) && nested.steps.length > 0) {
          activeIds.add(target.id);
          stack.push({ cardId: target.id, title: cardDisplayTitle(target), steps: nested.steps, idx: 0 });
        }
        continue;
      }
    }

    flattened.push(step);
    if (flattened.length > MAX_MACRO_FLATTENED_STEPS) {
      return {
        ok: false,
        code: 'step_limit_exceeded',
        error: `Macro exceeds the ${MAX_MACRO_FLATTENED_STEPS}-step safety limit.`,
      };
    }
  }

  if (flattened.length === 0) {
    return { ok: false, code: 'empty_macro', error: 'This Macro has no runnable steps.' };
  }
  return { ok: true, steps: flattened };
}

/**
 * Collects one unified template across every flattened step so the user completes ONE up-front
 * `InlineMergeTagFillerModal` before Step 1 runs (`OQ-CARD-05`).
 */
export function combinedMacroPlaceholderTemplate(
  steps: MacroStep[],
  cardsById: Record<string, Card>,
  ownerProfileId: string,
  runtimeOutputs?: RuntimeOutputSnapshot
): string {
  const parts: string[] = [];
  for (const step of steps) {
    if (step.kind !== 'card' || !step.targetCardId) continue;
    const card = cardsById[step.targetCardId];
    if (!card) continue;
    if ((card.typePayload as { disablePlaceholders?: boolean } | null | undefined)?.disablePlaceholders) {
      continue;
    }
    switch (card.cardType) {
      case 'snippet':
      case 'ai_task': {
        const res = resolveCard(card.id, ownerProfileId, cardsById, {
          runtimeOutputs,
          escapeUntrustedPlaceholders: true,
          allowMissingRuntimeOutputs: true,
        });
        if (res.ok) parts.push(res.text);
        break;
      }
      case 'terminal':
        if (card.terminalCommand) parts.push(card.terminalCommand);
        break;
      case 'browser':
        if (card.browserURL) parts.push(card.browserURL);
        break;
      case 'launcher': {
        const lp = card.typePayload as LauncherPayload | null;
        if (lp) {
          if (lp.target) parts.push(lp.target);
          if (lp.shortcutInputSegments?.length) {
            const res = resolveSelection(
              lp.shortcutInputSegments,
              card.id,
              card.title,
              ownerProfileId,
              cardsById,
              {
                runtimeOutputs,
                escapeUntrustedPlaceholders: true,
                allowMissingRuntimeOutputs: true,
              }
            );
            if (res.ok) parts.push(res.text);
          }
        }
        break;
      }
      default:
        break;
    }
  }
  return parts.join('\n');
}

// MARK: - Spatial Zone Containment (`EXP08b`, `OQ-FLOW-04`)

/**
 * Deterministic center-point ownership: when expanded Spatial Zones overlap, the zone with the
 * highest `zIndex` owns cards whose geometric centers lie inside its `expandedFrame`.
 */
export function getSpatialZoneMemberCardIds(
  zone: SpatialZone,
  allZones: SpatialZone[],
  cards: Card[]
): string[] {
  if (zone.isMinimized) {
    return zone.minimizedCardIds;
  }
  const expandedDesc = allZones
    .filter((z) => !z.isMinimized && z.profileId === zone.profileId)
    .sort((a, b) => (b.zIndex !== a.zIndex ? b.zIndex - a.zIndex : b.id.localeCompare(a.id)));

  const owned: string[] = [];
  for (const card of cards) {
    if (card.profileId !== zone.profileId || !card.isDedicatedVisible) continue;
    const cx = card.frame.x + card.frame.width / 2;
    const cy = card.frame.y + card.frame.height / 2;
    const winner = expandedDesc.find(
      (z) =>
        cx >= z.expandedFrame.x &&
        cx <= z.expandedFrame.x + z.expandedFrame.width &&
        cy >= z.expandedFrame.y &&
        cy <= z.expandedFrame.y + z.expandedFrame.height
    );
    if (winner && winner.id === zone.id) {
      owned.push(card.id);
    }
  }
  return owned;
}

// MARK: - Outward OS File-Drag State Machine (`EXP06`, `OQ-CARD-08`, `EXP-W3-FILE-DRAG`)

export type OutwardFileDragPhase = 'idle' | 'dragging_inside_card' | 'dragging_faded_overlay';
export type OutwardFileDragAction =
  | 'none'
  | 'fade_overlay_click_through_keep_shown'
  | 'complete_drag_and_hide_overlay';

/**
 * Mirrors macOS `OutwardFileDragStateMachine`:
 * Never calls `win.hide()` mid-drag (which aborts Win32 OLE drag-and-drop); instead fades overlay
 * to `opacity = 0` + `setIgnoreMouseEvents(true)` once pointer leaves card bounds by `> 24px`,
 * deferring `hideOverlay` strictly until drag session completion!
 */
export class OutwardFileDragStateMachine {
  private _phase: OutwardFileDragPhase = 'idle';
  private cardBounds: StoredRect = { x: 0, y: 0, width: 0, height: 0 };

  get phase(): OutwardFileDragPhase {
    return this._phase;
  }

  beginDrag(cardBounds: StoredRect): void {
    this.cardBounds = { ...cardBounds };
    this._phase = 'dragging_inside_card';
  }

  pointerMoved(point: { x: number; y: number }, exitMargin = 24): OutwardFileDragAction {
    if (this._phase !== 'dragging_inside_card') return 'none';
    const inside =
      point.x >= this.cardBounds.x - exitMargin &&
      point.x <= this.cardBounds.x + this.cardBounds.width + exitMargin &&
      point.y >= this.cardBounds.y - exitMargin &&
      point.y <= this.cardBounds.y + this.cardBounds.height + exitMargin;
    if (!inside) {
      this._phase = 'dragging_faded_overlay';
      return 'fade_overlay_click_through_keep_shown';
    }
    return 'none';
  }

  dragSessionEnded(): OutwardFileDragAction {
    const wasFaded = this._phase === 'dragging_faded_overlay';
    this._phase = 'idle';
    return wasFaded ? 'complete_drag_and_hide_overlay' : 'none';
  }
}

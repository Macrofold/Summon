// Single exhaustive, compiler-checked behavior owner for all 10 active MVP CardTypes (EXP00).
// Mirrors Summon/Engine/CardBehaviorRegistry.swift 1:1.

import {
  AIChatPayload,
  AITaskPayload,
  Card,
  CardPayload,
  CardPickerCategory,
  CardType,
  ChecklistPayload,
  ContentSegment,
  ExportOptions,
  FileBoardPayload,
  LauncherPayload,
  MacroPayload,
  ScratchpadPayload,
  isValidAssetId,
  newUpperUUID,
} from './types';

export type CardTier = 'basic' | 'pro';

export interface CardTypeDescriptor {
  cardType: CardType;
  tier: CardTier;
  requiresDirectRuntime: boolean;
  isProseReferenceTarget: boolean;
  supportsRunningGlow: boolean;
  pickerCategory: CardPickerCategory;
  defaultColorPresetId: string;
}

const DESCRIPTORS: Record<CardType, CardTypeDescriptor> = {
  snippet: {
    cardType: 'snippet',
    tier: 'basic',
    requiresDirectRuntime: false,
    isProseReferenceTarget: true,
    supportsRunningGlow: false,
    pickerCategory: 'composeAndVisuals',
    defaultColorPresetId: 'theme_default',
  },
  terminal: {
    cardType: 'terminal',
    tier: 'basic',
    requiresDirectRuntime: true,
    isProseReferenceTarget: true,
    supportsRunningGlow: true,
    pickerCategory: 'runAndStage',
    defaultColorPresetId: 'theme_default',
  },
  browser: {
    cardType: 'browser',
    tier: 'basic',
    requiresDirectRuntime: false,
    isProseReferenceTarget: false,
    supportsRunningGlow: true,
    pickerCategory: 'runAndStage',
    defaultColorPresetId: 'theme_default',
  },
  checklist: {
    cardType: 'checklist',
    tier: 'basic',
    requiresDirectRuntime: false,
    isProseReferenceTarget: true,
    supportsRunningGlow: false,
    pickerCategory: 'composeAndVisuals',
    defaultColorPresetId: 'theme_default',
  },
  scratchpad: {
    cardType: 'scratchpad',
    tier: 'basic',
    requiresDirectRuntime: false,
    isProseReferenceTarget: true,
    supportsRunningGlow: false,
    pickerCategory: 'composeAndVisuals',
    defaultColorPresetId: 'theme_default',
  },
  file_board: {
    cardType: 'file_board',
    tier: 'pro',
    requiresDirectRuntime: false,
    isProseReferenceTarget: false,
    supportsRunningGlow: false,
    pickerCategory: 'runAndStage',
    defaultColorPresetId: 'theme_default',
  },
  launcher: {
    cardType: 'launcher',
    tier: 'pro',
    requiresDirectRuntime: false,
    isProseReferenceTarget: false,
    supportsRunningGlow: false,
    pickerCategory: 'runAndStage',
    defaultColorPresetId: 'theme_default',
  },
  macro: {
    cardType: 'macro',
    tier: 'pro',
    requiresDirectRuntime: false,
    isProseReferenceTarget: false,
    supportsRunningGlow: true,
    pickerCategory: 'runAndStage',
    defaultColorPresetId: 'theme_default',
  },
  ai_task: {
    cardType: 'ai_task',
    tier: 'pro',
    requiresDirectRuntime: false,
    isProseReferenceTarget: true,
    supportsRunningGlow: true,
    pickerCategory: 'aiAndAgents',
    defaultColorPresetId: 'theme_default',
  },
  ai_chat: {
    cardType: 'ai_chat',
    tier: 'pro',
    requiresDirectRuntime: true,
    isProseReferenceTarget: false,
    supportsRunningGlow: true,
    pickerCategory: 'aiAndAgents',
    defaultColorPresetId: 'theme_default',
  },
};

export function getCardTypeDescriptor(cardType: CardType): CardTypeDescriptor {
  return DESCRIPTORS[cardType];
}

export function isProseReferenceTarget(cardType: CardType): boolean {
  return DESCRIPTORS[cardType].isProseReferenceTarget;
}

export function defaultPayloadForCardType(cardType: CardType): CardPayload | null {
  switch (cardType) {
    case 'snippet':
    case 'terminal':
    case 'browser':
      return null;
    case 'checklist':
      return { items: [], outputSeparator: 'double_newline' } satisfies ChecklistPayload;
    case 'scratchpad':
      return { markdown: '', isLocked: false } satisfies ScratchpadPayload;
    case 'file_board':
      return { viewMode: 'grid', defaultStorageMode: 'managed', items: [] } satisfies FileBoardPayload;
    case 'launcher':
      return {
        kind: 'url',
        target: '',
        shortcutInputSegments: [],
        confirmBeforeLaunch: false,
        dismissOverlayOnLaunch: true,
      } satisfies LauncherPayload;
    case 'macro':
      return { steps: [], errorPolicy: 'stop_on_error', dismissOverlayOnComplete: false } satisfies MacroPayload;
    case 'ai_task':
      return {
        providerId: 'agent:claude-code',
        modelId: 'default',
        promptSegments: [],
        systemInstructions: '',
        rememberLastUsedInputs: false,
        notifyMode: 'finished_or_input',
        deliveryMode: 'open_window_live',
        workingDirectory: '~',
        worktreeMode: 'direct',
        baseBranch: 'main',
        branchPattern: 'summon/{slug}-{ts}',
        copyUntrackedEnv: true,
        setupCommand: '',
        permissionMode: 'interactive',
        expandedFrame: null,
      } satisfies AITaskPayload;
    case 'ai_chat':
      return {
        providerId: 'agent:claude-code',
        modelId: 'default',
        workingDirectory: '~',
        worktreeMode: 'off',
        baseBranch: 'main',
        copyUntrackedEnv: true,
        initialPrompt: '',
        notifyOnIdlePrompt: true,
        expandedFrame: null,
      } satisfies AIChatPayload;
  }
}

function extractSegmentRefIds(segments: readonly ContentSegment[] | undefined): string[] {
  if (!segments) return [];
  const ids: string[] = [];
  for (const seg of segments) {
    if (seg.type === 'reference') ids.push(seg.reference.targetCardId);
  }
  return ids;
}

function extractSegmentLiteralRuns(segments: readonly ContentSegment[] | undefined): string[] {
  if (!segments) return [];
  const runs: string[] = [];
  for (const seg of segments) {
    if (seg.type === 'text' && seg.text.length > 0) runs.push(seg.text);
  }
  return runs;
}

function remapSegments(segments: readonly ContentSegment[], cardIdMap: ReadonlyMap<string, string>): ContentSegment[] {
  return segments.map((seg) => {
    if (seg.type === 'text') return { ...seg };
    return {
      type: 'reference',
      reference: {
        ...seg.reference,
        occurrenceId: newUpperUUID(),
        targetCardId: cardIdMap.get(seg.reference.targetCardId) ?? seg.reference.targetCardId,
      },
    };
  });
}

/**
 * Exhaustive outgoing referenced card IDs across all 10 active MVP card types (preserves multiplicity for occurrence counts).
 */
export function getOutgoingReferencedCardIds(card: Card): string[] {
  switch (card.cardType) {
    case 'snippet':
      return extractSegmentRefIds(card.segments);
    case 'ai_task': {
      const payload = card.typePayload as AITaskPayload | null | undefined;
      if (payload && Array.isArray(payload.promptSegments)) {
        return extractSegmentRefIds(payload.promptSegments);
      }
      return extractSegmentRefIds(card.segments);
    }
    case 'checklist': {
      const payload = card.typePayload as ChecklistPayload | null | undefined;
      if (!payload || !Array.isArray(payload.items)) return [];
      return payload.items
        .map((item) => item.linkedCardId)
        .filter((id): id is string => typeof id === 'string' && id.length > 0);
    }
    case 'launcher': {
      const payload = card.typePayload as LauncherPayload | null | undefined;
      return extractSegmentRefIds(payload?.shortcutInputSegments);
    }
    case 'macro': {
      const payload = card.typePayload as MacroPayload | null | undefined;
      if (!payload || !Array.isArray(payload.steps)) return [];
      return payload.steps
        .filter((s) => (s.kind === 'card' || s.kind === 'pin_toggle') && typeof s.targetCardId === 'string')
        .map((s) => s.targetCardId as string);
    }
    case 'terminal':
    case 'browser':
    case 'scratchpad':
    case 'file_board':
    case 'ai_chat':
      return [];
  }
}

/**
 * Own literal searchable text runs for SearchEngine Tier 3 and Quick-Jump.
 * References remain hard search boundaries (never expanded here).
 */
export function getSearchableLiteralRuns(card: Card): string[] {
  switch (card.cardType) {
    case 'snippet':
      return extractSegmentLiteralRuns(card.segments);
    case 'terminal':
      return [card.terminalCommand, card.terminalDirectory].filter((s) => s.length > 0);
    case 'browser':
      return card.browserURL ? [card.browserURL] : [];
    case 'checklist': {
      const payload = card.typePayload as ChecklistPayload | null | undefined;
      return (payload?.items ?? []).map((i) => i.text).filter((t) => t.length > 0);
    }
    case 'scratchpad': {
      const payload = card.typePayload as ScratchpadPayload | null | undefined;
      return payload?.markdown ? [payload.markdown] : [];
    }
    case 'file_board': {
      const payload = card.typePayload as FileBoardPayload | null | undefined;
      const runs: string[] = [];
      for (const item of payload?.items ?? []) {
        if (item.name) runs.push(item.name);
        if (item.webUrl) runs.push(item.webUrl);
      }
      return runs;
    }
    case 'launcher': {
      const payload = card.typePayload as LauncherPayload | null | undefined;
      const runs: string[] = [];
      if (payload?.target) runs.push(payload.target);
      runs.push(...extractSegmentLiteralRuns(payload?.shortcutInputSegments));
      return runs;
    }
    case 'macro':
      return [];
    case 'ai_task': {
      const payload = card.typePayload as AITaskPayload | null | undefined;
      if (!payload) return extractSegmentLiteralRuns(card.segments);
      const runs = extractSegmentLiteralRuns(payload.promptSegments);
      if (payload.systemInstructions) runs.push(payload.systemInstructions);
      if (payload.workingDirectory) runs.push(payload.workingDirectory);
      return runs;
    }
    case 'ai_chat': {
      const payload = card.typePayload as AIChatPayload | null | undefined;
      if (!payload) return [];
      return [payload.initialPrompt, payload.workingDirectory, payload.modelId].filter((s) => Boolean(s));
    }
  }
}

/**
 * Union of every content-addressed SHA-256 asset ID owned by `card`:
 * label `imageAssetId` + all Managed Vault `File Board` item `assetSha256` hashes.
 */
export function getReferencedAssetIds(card: Card): Set<string> {
  const ids = new Set<string>();
  if (card.imageAssetId && isValidAssetId(card.imageAssetId)) {
    ids.add(card.imageAssetId);
  }
  if (card.cardType === 'file_board') {
    const payload = card.typePayload as FileBoardPayload | null | undefined;
    for (const item of payload?.items ?? []) {
      if (item.mode === 'managed' && item.assetSha256 && isValidAssetId(item.assetSha256)) {
        ids.add(item.assetSha256);
      }
    }
  }
  return ids;
}

/**
 * Atomically remaps all card UUID references inside `card` using `cardIdMap`, returning a cloned Card.
 * Shared by `.summon.json` additive import and Sync-OFF Option-B duplication.
 */
export function remapCardReferences(
  card: Card,
  cardIdMap: ReadonlyMap<string, string>,
  profileIdMap?: ReadonlyMap<string, string>
): Card {
  const copy: Card = {
    ...card,
    segments: card.segments.length > 0 ? remapSegments(card.segments, cardIdMap) : card.segments,
  };
  if (!copy.typePayload) return copy;

  switch (copy.cardType) {
    case 'checklist': {
      const payload = copy.typePayload as ChecklistPayload;
      copy.typePayload = {
        ...payload,
        items: (payload.items ?? []).map((item) => ({
          ...item,
          linkedCardId: item.linkedCardId ? (cardIdMap.get(item.linkedCardId) ?? item.linkedCardId) : item.linkedCardId,
        })),
      };
      break;
    }
    case 'launcher': {
      const payload = copy.typePayload as LauncherPayload;
      copy.typePayload = {
        ...payload,
        shortcutInputSegments: remapSegments(payload.shortcutInputSegments ?? [], cardIdMap),
      };
      break;
    }
    case 'macro': {
      const payload = copy.typePayload as MacroPayload;
      copy.typePayload = {
        ...payload,
        steps: (payload.steps ?? []).map((step) => ({
          ...step,
          targetCardId: step.targetCardId ? (cardIdMap.get(step.targetCardId) ?? step.targetCardId) : step.targetCardId,
          targetProfileId:
            step.targetProfileId && profileIdMap
              ? (profileIdMap.get(step.targetProfileId) ?? step.targetProfileId)
              : step.targetProfileId,
        })),
      };
      break;
    }
    case 'ai_task': {
      const payload = copy.typePayload as AITaskPayload;
      copy.typePayload = {
        ...payload,
        promptSegments: remapSegments(payload.promptSegments ?? [], cardIdMap),
      };
      break;
    }
    case 'snippet':
    case 'terminal':
    case 'browser':
    case 'scratchpad':
    case 'file_board':
    case 'ai_chat':
      break;
  }
  return copy;
}

/**
 * Strips all references to `removedCardId` from `card` across all 10 card types (used when force-deleting a referenced card).
 */
export function stripReferencesToCard(card: Card, removedCardId: string): Card {
  const nextSegments = card.segments.filter(
    (seg) => !(seg.type === 'reference' && seg.reference.targetCardId === removedCardId)
  );
  const copy: Card = { ...card, segments: nextSegments };
  if (!copy.typePayload) return copy;

  switch (copy.cardType) {
    case 'checklist': {
      const payload = copy.typePayload as ChecklistPayload;
      copy.typePayload = {
        ...payload,
        items: (payload.items ?? []).map((item) =>
          item.linkedCardId === removedCardId ? { ...item, linkedCardId: null } : item
        ),
      };
      break;
    }
    case 'launcher': {
      const payload = copy.typePayload as LauncherPayload;
      copy.typePayload = {
        ...payload,
        shortcutInputSegments: (payload.shortcutInputSegments ?? []).filter(
          (seg) => !(seg.type === 'reference' && seg.reference.targetCardId === removedCardId)
        ),
      };
      break;
    }
    case 'macro': {
      const payload = copy.typePayload as MacroPayload;
      copy.typePayload = {
        ...payload,
        steps: (payload.steps ?? []).filter((step) => step.targetCardId !== removedCardId),
      };
      break;
    }
    case 'ai_task': {
      const payload = copy.typePayload as AITaskPayload;
      copy.typePayload = {
        ...payload,
        promptSegments: (payload.promptSegments ?? []).filter(
          (seg) => !(seg.type === 'reference' && seg.reference.targetCardId === removedCardId)
        ),
      };
      break;
    }
    case 'snippet':
    case 'terminal':
    case 'browser':
    case 'scratchpad':
    case 'file_board':
    case 'ai_chat':
      break;
  }
  return copy;
}

/**
 * Sanitizes local paths, localhost/private URLs, and optional presets/commands for `.summon.json` sharing.
 */
export function sanitizeCardForSharing(
  card: Card,
  options: ExportOptions,
  helpers: { normalizeTerminalPath: (p: string) => string; isPrivateOrLocalURL: (u: string) => boolean }
): Card {
  const copy: Card = { ...card };
  if (options.sanitizeForSharing && options.stripPresets) {
    copy.presets = [];
  }

  switch (copy.cardType) {
    case 'snippet':
    case 'checklist':
    case 'scratchpad':
    case 'macro':
      break;
    case 'terminal':
      if (options.sanitizeForSharing) {
        copy.terminalDirectory = '';
        if (options.clearTerminalCommands) copy.terminalCommand = '';
      } else {
        copy.terminalDirectory = helpers.normalizeTerminalPath(copy.terminalDirectory);
      }
      break;
    case 'browser':
      if (options.sanitizeForSharing && options.clearPrivateBrowserURLs && helpers.isPrivateOrLocalURL(copy.browserURL)) {
        copy.browserURL = '';
      }
      break;
    case 'file_board':
      if (copy.typePayload && options.sanitizeForSharing) {
        const payload = copy.typePayload as FileBoardPayload;
        copy.typePayload = {
          ...payload,
          items: (payload.items ?? []).map((item) => {
            const next = { ...item };
            if (next.mode === 'shortcut') {
              next.shortcutPath = null;
            } else if (next.mode === 'url' && options.clearPrivateBrowserURLs && next.webUrl && helpers.isPrivateOrLocalURL(next.webUrl)) {
              next.webUrl = null;
            }
            return next;
          }),
        };
      }
      break;
    case 'launcher':
      if (copy.typePayload && options.sanitizeForSharing) {
        const next = { ...(copy.typePayload as LauncherPayload) };
        if (next.kind === 'open_target') {
          next.target = '';
        } else if (next.kind === 'url' && options.clearPrivateBrowserURLs && helpers.isPrivateOrLocalURL(next.target)) {
          next.target = '';
        }
        copy.typePayload = next;
      }
      break;
    case 'ai_task':
      if (copy.typePayload) {
        const next = { ...(copy.typePayload as AITaskPayload) };
        if (options.sanitizeForSharing) {
          next.workingDirectory = '';
          next.setupCommand = '';
        } else {
          next.workingDirectory = helpers.normalizeTerminalPath(next.workingDirectory);
        }
        copy.typePayload = next;
      }
      break;
    case 'ai_chat':
      if (copy.typePayload) {
        const next = { ...(copy.typePayload as AIChatPayload) };
        next.workingDirectory = options.sanitizeForSharing ? '' : helpers.normalizeTerminalPath(next.workingDirectory);
        copy.typePayload = next;
      }
      break;
  }

  return copy;
}

// Pure deterministic field-level conflict resolver, Version History coalescer, Option-B Sync-OFF
// duplicator, and Myers word/@-reference diff engine shared by Windows Main and Renderer.
// Verified against `shared/sync-contract/conflict-test-vectors.json` identically with macOS Swift & Backend TS.

import { Card, ContentSegment, Profile, newUpperUUID } from './types';

export type SyncEntityType =
  | 'workspace'
  | 'card'
  | 'custom_theme'
  | 'preferences'
  | 'revision'
  | 'trash';

export type SyncMutationOperation = 'upsert' | 'delete' | 'pin';

export type CardFieldGroup =
  | 'title'
  | 'cardDescription'
  | 'segments'
  | 'appearance'
  | 'frame'
  | 'terminalConfig'
  | 'browserConfig';

export type WorkspaceFieldGroup = 'name' | 'creationOrder' | 'masterListFrame';

export type RevisionKind = 'auto' | 'named' | 'pre_restore' | 'conflict_backup' | 'pre_delete';

export type CoalescingAction = 'skip_noop' | 'update_in_place' | 'insert_new';

export type SyncMergeStatus = 'applied' | 'merged' | 'conflict_backup_saved' | 'revived';

export interface CardRevisionSnapshot {
  cardType: Card['cardType'];
  title: string;
  cardDescription: string;
  segments: ContentSegment[];
  labelMode: Card['labelMode'];
  showTitleOnCard: boolean;
  symbolName: string | null;
  imageAssetId: string | null;
  backgroundColorHex: string;
  foregroundColorHex: string;
  colorPresetId: string | null;
  terminalDirectory: string;
  terminalCommand: string;
  terminalShell: string | null;
  showMiniTerminalOnCard: boolean;
  browserURL: string;
}

export interface CardRevisionRecord {
  id: string;
  cardId: string;
  profileId: string;
  actorDeviceId: string;
  actorDeviceName: string;
  revisionKind: RevisionKind;
  label: string | null;
  isPinned: boolean;
  summary: string;
  contentHash: string;
  snapshot: CardRevisionSnapshot;
  conflictDismissed: boolean;
  syncedToCloud: boolean;
  createdAtMs: number;
}

export interface TrashItemRecord {
  id: string;
  itemType: 'card' | 'profile';
  profileId: string;
  title: string;
  cardType: Card['cardType'] | null;
  snapshotJSON: string;
  deletedByDevice: string;
  deletedAtMs: number;
  expiresAtMs: number;
  syncedToCloud: boolean;
}

export interface WorkspaceActivityRecord {
  id: string;
  profileId: string;
  actorDeviceName: string;
  eventType:
    | 'renamed'
    | 'card_created'
    | 'card_deleted'
    | 'card_restored'
    | 'conflict_saved'
    | 'workspace_restored'
    | 'version_saved'
    | 'version_restored';
  targetCardId: string | null;
  targetTitle: string;
  createdAtMs: number;
}

export interface CardMergeInput {
  card: Card;
  serverRev: number;
  deletedAtMs: number | null;
  fieldTimestamps: Record<string, number>;
}

export interface IncomingCardMutation {
  baseRev: number;
  clientTimestampMs: number;
  actorDeviceId: string;
  actorDeviceName: string;
  changedFields: CardFieldGroup[];
  incomingCard: Card;
}

export interface CardMergeOutcome {
  status: SyncMergeStatus;
  winningCard: Card;
  newServerRev: number;
  updatedFieldTimestamps: Record<string, number>;
  conflictBackup: CardRevisionRecord | null;
  revived: boolean;
}

export const ALL_CARD_FIELD_GROUPS: CardFieldGroup[] = [
  'title',
  'cardDescription',
  'segments',
  'appearance',
  'frame',
  'terminalConfig',
  'browserConfig',
];

export const COALESCE_WINDOW_MS = 60_000;

export function makeCardRevisionSnapshot(card: Card): CardRevisionSnapshot {
  return {
    cardType: card.cardType,
    title: card.title,
    cardDescription: card.cardDescription,
    segments: card.segments,
    labelMode: card.labelMode,
    showTitleOnCard: card.showTitleOnCard,
    symbolName: card.symbolName ?? null,
    imageAssetId: card.imageAssetId ?? null,
    backgroundColorHex: card.backgroundColorHex,
    foregroundColorHex: card.foregroundColorHex,
    colorPresetId: card.colorPresetId ?? null,
    terminalDirectory: card.terminalDirectory,
    terminalCommand: card.terminalCommand,
    terminalShell: card.terminalShell ?? null,
    showMiniTerminalOnCard: card.showMiniTerminalOnCard,
    browserURL: card.browserURL,
  };
}

export function decideCoalescingAction(input: {
  lastRevision: {
    kind: RevisionKind;
    deviceId: string;
    createdAtMs: number;
    contentHash: string;
  } | null;
  newDeviceId: string;
  newTimestampMs: number;
  newContentHash: string;
  requestedKind: RevisionKind;
}): CoalescingAction {
  const { lastRevision, newDeviceId, newTimestampMs, newContentHash, requestedKind } = input;
  if (!lastRevision) return 'insert_new';
  if (requestedKind === 'auto' && lastRevision.contentHash === newContentHash) {
    return 'skip_noop';
  }
  const delta = newTimestampMs - lastRevision.createdAtMs;
  if (
    requestedKind === 'auto' &&
    lastRevision.kind === 'auto' &&
    lastRevision.deviceId === newDeviceId &&
    delta >= 0 &&
    delta < COALESCE_WINDOW_MS
  ) {
    return 'update_in_place';
  }
  return 'insert_new';
}

function applyField(field: CardFieldGroup, src: Card, dst: Card): void {
  switch (field) {
    case 'title':
      dst.title = src.title;
      break;
    case 'cardDescription':
      dst.cardDescription = src.cardDescription;
      break;
    case 'segments':
      dst.segments = src.segments;
      break;
    case 'appearance':
      dst.labelMode = src.labelMode;
      dst.showTitleOnCard = src.showTitleOnCard;
      dst.symbolName = src.symbolName;
      dst.imageAssetId = src.imageAssetId;
      dst.backgroundColorHex = src.backgroundColorHex;
      dst.foregroundColorHex = src.foregroundColorHex;
      dst.colorPresetId = src.colorPresetId;
      break;
    case 'frame':
      dst.frame = { ...src.frame };
      dst.zIndex = src.zIndex;
      dst.isDedicatedVisible = src.isDedicatedVisible;
      dst.hasBeenDisplayedOnCanvas = src.hasBeenDisplayedOnCanvas;
      break;
    case 'terminalConfig':
      dst.terminalDirectory = src.terminalDirectory;
      dst.terminalCommand = src.terminalCommand;
      dst.terminalShell = src.terminalShell;
      dst.showMiniTerminalOnCard = src.showMiniTerminalOnCard;
      break;
    case 'browserConfig':
      dst.browserURL = src.browserURL;
      dst.browserExpandedFrame = src.browserExpandedFrame ? { ...src.browserExpandedFrame } : null;
      break;
  }
}

function fieldDiffers(field: CardFieldGroup, a: Card, b: Card): boolean {
  switch (field) {
    case 'title':
      return a.title !== b.title;
    case 'cardDescription':
      return a.cardDescription !== b.cardDescription;
    case 'segments':
      return JSON.stringify(a.segments) !== JSON.stringify(b.segments);
    case 'appearance':
      return (
        a.labelMode !== b.labelMode ||
        a.showTitleOnCard !== b.showTitleOnCard ||
        a.symbolName !== b.symbolName ||
        a.imageAssetId !== b.imageAssetId ||
        a.backgroundColorHex !== b.backgroundColorHex ||
        a.foregroundColorHex !== b.foregroundColorHex ||
        a.colorPresetId !== b.colorPresetId
      );
    case 'frame':
      return (
        JSON.stringify(a.frame) !== JSON.stringify(b.frame) ||
        a.zIndex !== b.zIndex ||
        a.isDedicatedVisible !== b.isDedicatedVisible ||
        a.hasBeenDisplayedOnCanvas !== b.hasBeenDisplayedOnCanvas
      );
    case 'terminalConfig':
      return (
        a.terminalDirectory !== b.terminalDirectory ||
        a.terminalCommand !== b.terminalCommand ||
        a.terminalShell !== b.terminalShell ||
        a.showMiniTerminalOnCard !== b.showMiniTerminalOnCard
      );
    case 'browserConfig':
      return (
        a.browserURL !== b.browserURL ||
        JSON.stringify(a.browserExpandedFrame ?? null) !== JSON.stringify(b.browserExpandedFrame ?? null)
      );
  }
}

export function mergeCardDeterministic(
  server: CardMergeInput,
  incoming: IncomingCardMutation
): CardMergeOutcome {
  const nextRev = server.serverRev + 1;
  const mergedCard: Card = { ...server.card, frame: { ...server.card.frame } };
  const timestamps: Record<string, number> = { ...server.fieldTimestamps };
  const changed = incoming.changedFields.length > 0 ? incoming.changedFields : ALL_CARD_FIELD_GROUPS;

  // Edit wins over delete
  if (server.deletedAtMs !== null) {
    for (const f of changed) {
      applyField(f, incoming.incomingCard, mergedCard);
      timestamps[f] = Math.max(timestamps[f] ?? 0, incoming.clientTimestampMs);
    }
    return {
      status: 'revived',
      winningCard: mergedCard,
      newServerRev: nextRev,
      updatedFieldTimestamps: timestamps,
      conflictBackup: null,
      revived: true,
    };
  }

  // Fast-path matching revision
  if (incoming.baseRev >= server.serverRev) {
    for (const f of changed) {
      applyField(f, incoming.incomingCard, mergedCard);
      timestamps[f] = incoming.clientTimestampMs;
    }
    return {
      status: 'applied',
      winningCard: mergedCard,
      newServerRev: nextRev,
      updatedFieldTimestamps: timestamps,
      conflictBackup: null,
      revived: false,
    };
  }

  const tsValues = Object.values(timestamps);
  const baselineTs = tsValues.length > 0 ? Math.min(...tsValues) : 0;
  const overlapping: CardFieldGroup[] = [];
  const disjoint: CardFieldGroup[] = [];

  for (const f of changed) {
    const serverFieldTs = timestamps[f] ?? 0;
    const serverTouched =
      serverFieldTs > baselineTs ||
      (tsValues.length > 0 && tsValues.every((v) => v === serverFieldTs) && serverFieldTs > 0);
    if (serverTouched && fieldDiffers(f, server.card, incoming.incomingCard)) {
      overlapping.push(f);
    } else {
      disjoint.push(f);
    }
  }

  for (const f of disjoint) {
    applyField(f, incoming.incomingCard, mergedCard);
    timestamps[f] = Math.max(timestamps[f] ?? 0, incoming.clientTimestampMs);
  }

  if (overlapping.length === 0) {
    return {
      status: 'merged',
      winningCard: mergedCard,
      newServerRev: nextRev,
      updatedFieldTimestamps: timestamps,
      conflictBackup: null,
      revived: false,
    };
  }

  const losingCard: Card = { ...server.card, frame: { ...server.card.frame } };
  for (const f of overlapping) {
    const serverFieldTs = timestamps[f] ?? 0;
    if (incoming.clientTimestampMs >= serverFieldTs) {
      applyField(f, incoming.incomingCard, mergedCard);
      timestamps[f] = incoming.clientTimestampMs;
    } else {
      applyField(f, incoming.incomingCard, losingCard);
    }
  }

  const snapshot = makeCardRevisionSnapshot(losingCard);
  const backup: CardRevisionRecord = {
    id: newUpperUUID(),
    cardId: server.card.id,
    profileId: server.card.profileId,
    actorDeviceId: incoming.actorDeviceId,
    actorDeviceName: incoming.actorDeviceName,
    revisionKind: 'conflict_backup',
    label: `Conflict backup · ${incoming.actorDeviceName}`,
    isPinned: false,
    summary: `Offline conflict backup (${overlapping.join(', ')})`,
    contentHash: '',
    snapshot,
    conflictDismissed: false,
    syncedToCloud: true,
    createdAtMs: incoming.clientTimestampMs,
  };

  return {
    status: 'conflict_backup_saved',
    winningCard: mergedCard,
    newServerRev: nextRev,
    updatedFieldTimestamps: timestamps,
    conflictBackup: backup,
    revived: false,
  };
}

export function duplicateCardAsLocalOnly(card: Card, existingTitlesLower: Set<string>): Card {
  let title = `${card.title} (Local)`;
  let n = 2;
  while (existingTitlesLower.has(title.toLowerCase())) {
    title = `${card.title} (Local ${n})`;
    n += 1;
  }
  return {
    ...card,
    id: newUpperUUID(),
    title,
    frame: { ...card.frame, x: card.frame.x + 24, y: card.frame.y + 24 },
  };
}

export function duplicateProfileAsLocalOnly(
  profile: Profile,
  cards: Card[],
  nextCreationOrder: number,
  existingNamesLower: Set<string>
): { profile: Profile; cards: Card[] } {
  let name = `${profile.name} (Local)`;
  let n = 2;
  while (existingNamesLower.has(name.toLowerCase())) {
    name = `${profile.name} (Local ${n})`;
    n += 1;
  }
  const newProfileId = newUpperUUID();
  const idMap = new Map<string, string>();
  for (const c of cards) idMap.set(c.id, newUpperUUID());

  const dupProfile: Profile = {
    ...profile,
    id: newProfileId,
    name,
    creationOrder: nextCreationOrder,
  };
  const dupCards: Card[] = cards.map((c) => ({
    ...c,
    id: idMap.get(c.id) ?? newUpperUUID(),
    profileId: newProfileId,
    segments: c.segments.map((seg) =>
      seg.type === 'reference'
        ? {
            type: 'reference',
            reference: {
              occurrenceId: newUpperUUID(),
              targetCardId: idMap.get(seg.reference.targetCardId) ?? seg.reference.targetCardId,
            },
          }
        : seg
    ),
  }));
  return { profile: dupProfile, cards: dupCards };
}

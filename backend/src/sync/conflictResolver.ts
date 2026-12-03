import type { CardFieldGroup, PushResultStatus, RevisionKind } from '../types';

export interface VectorServerCard {
  id: string;
  title: string;
  cardDescription: string;
  bodyText: string;
  frameX: number;
  frameY: number;
  serverRev: number;
  deletedAtMs: number | null;
  fieldTimestamps: Record<string, number>;
  fieldRevs?: Record<string, number>;
}

export interface VectorIncomingCardPatch {
  baseRev: number;
  clientTimestampMs: number;
  actorDeviceName: string;
  changedFields: string[];
  patch: {
    title?: string;
    cardDescription?: string;
    bodyText?: string;
    frameX?: number;
    frameY?: number;
  };
}

export interface VectorMergeOutcome {
  status: PushResultStatus;
  serverRev: number;
  winningTitle: string;
  winningCardDescription: string;
  winningBodyText: string;
  winningFrameX: number;
  winningFrameY: number;
  fieldTimestamps: Record<string, number>;
  conflictBackupCreated: boolean;
  conflictBackupBodyText: string | null;
  conflictBackupTitle: string | null;
  conflictBackupDeviceName: string | null;
  revived: boolean;
}

export interface GenericFieldMergeInput<T extends object> {
  serverRecord: T;
  serverRev: number;
  serverDeletedAtMs: number | null;
  serverFieldTimestamps: Record<string, number>;
  serverFieldRevs?: Record<string, number>;
  incomingBaseRev: number;
  incomingTimestampMs: number;
  incomingChangedFields: string[];
  incomingPatch: Partial<T>;
  fieldExtractors: Record<string, (record: T) => unknown>;
  fieldAppliers: Record<string, (target: T, source: Partial<T>) => void>;
}

export interface GenericFieldMergeOutcome<T extends object> {
  status: PushResultStatus;
  nextServerRev: number;
  mergedRecord: T;
  nextFieldTimestamps: Record<string, number>;
  nextFieldRevs: Record<string, number>;
  revived: boolean;
  conflictBackupRecord: T | null;
  overlappingFields: string[];
}

export interface CoalescingInput {
  lastKind: RevisionKind | null;
  lastDeviceId: string | null;
  lastCreatedAtMs: number | null;
  lastContentHash: string | null;
  newDeviceId: string;
  newTimestampMs: number;
  newContentHash: string;
  requestedKind: RevisionKind;
}

export type CoalescingAction = 'skip_noop' | 'update_in_place' | 'insert_new';

export const COALESCING_WINDOW_MS = 60_000;

export function extractFieldMetadata(raw: Record<string, unknown> | null | undefined): {
  timestamps: Record<string, number>;
  revs: Record<string, number>;
} {
  const timestamps: Record<string, number> = {};
  const revs: Record<string, number> = {};
  if (!raw || typeof raw !== 'object') {
    return { timestamps, revs };
  }
  for (const [key, value] of Object.entries(raw)) {
    if (key === '_revs' && value && typeof value === 'object') {
      for (const [revKey, revVal] of Object.entries(value as Record<string, unknown>)) {
        if (typeof revVal === 'number' && Number.isFinite(revVal)) {
          revs[revKey] = revVal;
        }
      }
    } else if (typeof value === 'number' && Number.isFinite(value)) {
      timestamps[key] = value;
    }
  }
  return { timestamps, revs };
}

export function packFieldMetadata(
  timestamps: Record<string, number>,
  revs: Record<string, number>
): Record<string, unknown> {
  return {
    ...timestamps,
    _revs: revs
  };
}

function deepEqualJson(a: unknown, b: unknown): boolean {
  return JSON.stringify(a) === JSON.stringify(b);
}

/**
 * Determines which incoming `changedFields` concurrently modified a field that already changed
 * on the server after `incomingBaseRev`.
 *
 * When `serverFieldRevs` is present (production Postgres rows), overlap is exact (`rev > baseRev`).
 * When only `serverFieldTimestamps` is available (shared contract golden vectors), a field overlaps
 * if its server timestamp moved past the untouched baseline timestamp (or exceeds the incoming timestamp).
 */
export function findOverlappingFields(
  changedFields: string[],
  serverFieldTimestamps: Record<string, number>,
  serverFieldRevs: Record<string, number> | undefined,
  incomingBaseRev: number,
  serverRev: number,
  incomingTimestampMs: number
): string[] {
  if (incomingBaseRev >= serverRev) {
    return [];
  }

  const hasExplicitRevs = serverFieldRevs !== undefined && Object.keys(serverFieldRevs).length > 0;
  const tsValues = Object.values(serverFieldTimestamps);
  const minTs = tsValues.length > 0 ? Math.min(...tsValues) : 0;
  const maxTs = tsValues.length > 0 ? Math.max(...tsValues) : 0;

  const overlapping: string[] = [];
  for (const field of changedFields) {
    if (hasExplicitRevs) {
      if ((serverFieldRevs[field] ?? 0) > incomingBaseRev) {
        overlapping.push(field);
      }
      continue;
    }

    const fieldTs = serverFieldTimestamps[field] ?? 0;
    if (maxTs > minTs) {
      if (fieldTs > minTs) {
        overlapping.push(field);
      }
    } else if (fieldTs > 0 && fieldTs >= incomingTimestampMs) {
      overlapping.push(field);
    }
  }
  return overlapping;
}

/**
 * Pure, deterministic field-level merge engine shared by Card, Workspace, and Custom Theme mutations.
 * Never silently discards overlapping offline edits: the newer timestamp wins live and the losing
 * state is returned in `conflictBackupRecord` so the caller persists a `conflict_backup` revision.
 */
export function mergeEntityFields<T extends object>(
  input: GenericFieldMergeInput<T>
): GenericFieldMergeOutcome<T> {
  const nextServerRev = input.serverRev + 1;
  const nextFieldTimestamps: Record<string, number> = { ...input.serverFieldTimestamps };
  const nextFieldRevs: Record<string, number> = { ...(input.serverFieldRevs ?? {}) };
  const mergedRecord: T = structuredClone(input.serverRecord);

  // Rule 1: Edit wins over delete (preserve user work, revive card/workspace cleanly).
  if (input.serverDeletedAtMs !== null) {
    for (const field of input.incomingChangedFields) {
      const apply = input.fieldAppliers[field];
      if (apply) {
        apply(mergedRecord, input.incomingPatch);
      }
      nextFieldTimestamps[field] = Math.max(
        nextFieldTimestamps[field] ?? 0,
        input.incomingTimestampMs
      );
      nextFieldRevs[field] = nextServerRev;
    }
    return {
      status: 'revived',
      nextServerRev,
      mergedRecord,
      nextFieldTimestamps,
      nextFieldRevs,
      revived: true,
      conflictBackupRecord: null,
      overlappingFields: []
    };
  }

  // Rule 2: Fast-path when client's baseRev matches current serverRev.
  if (input.incomingBaseRev >= input.serverRev) {
    for (const field of input.incomingChangedFields) {
      const apply = input.fieldAppliers[field];
      if (apply) {
        apply(mergedRecord, input.incomingPatch);
      }
      nextFieldTimestamps[field] = input.incomingTimestampMs;
      nextFieldRevs[field] = nextServerRev;
    }
    return {
      status: 'applied',
      nextServerRev,
      mergedRecord,
      nextFieldTimestamps,
      nextFieldRevs,
      revived: false,
      conflictBackupRecord: null,
      overlappingFields: []
    };
  }

  // Rule 3: Outdated baseRev -> inspect field-level overlap.
  const overlappingSet = new Set(
    findOverlappingFields(
      input.incomingChangedFields,
      input.serverFieldTimestamps,
      input.serverFieldRevs,
      input.incomingBaseRev,
      input.serverRev,
      input.incomingTimestampMs
    )
  );

  // Filter out no-op overlaps where both devices independently wrote the identical value.
  const trueOverlaps: string[] = [];
  for (const field of overlappingSet) {
    const extract = input.fieldExtractors[field];
    const apply = input.fieldAppliers[field];
    if (!extract || !apply) {
      trueOverlaps.push(field);
      continue;
    }
    const probe = structuredClone(input.serverRecord);
    apply(probe, input.incomingPatch);
    if (!deepEqualJson(extract(input.serverRecord), extract(probe))) {
      trueOverlaps.push(field);
    }
  }

  // Apply all non-overlapping fields cleanly.
  for (const field of input.incomingChangedFields) {
    if (!trueOverlaps.includes(field)) {
      const apply = input.fieldAppliers[field];
      if (apply) {
        apply(mergedRecord, input.incomingPatch);
      }
      nextFieldTimestamps[field] = input.incomingTimestampMs;
      nextFieldRevs[field] = nextServerRev;
    }
  }

  if (trueOverlaps.length === 0) {
    return {
      status: 'merged',
      nextServerRev,
      mergedRecord,
      nextFieldTimestamps,
      nextFieldRevs,
      revived: false,
      conflictBackupRecord: null,
      overlappingFields: []
    };
  }

  // Overlapping fields exist: construct the losing state as conflict_backup while winning fields stay live.
  const conflictBackupRecord: T = structuredClone(mergedRecord);

  for (const field of trueOverlaps) {
    const serverTs = input.serverFieldTimestamps[field] ?? 0;
    const apply = input.fieldAppliers[field];
    if (input.incomingTimestampMs >= serverTs) {
      // Incoming wins live; backup keeps server's previous value for this field.
      if (apply) {
        apply(mergedRecord, input.incomingPatch);
      }
      nextFieldTimestamps[field] = input.incomingTimestampMs;
      nextFieldRevs[field] = nextServerRev;
    } else {
      // Server stays live; backup captures incoming's losing value for this field.
      if (apply) {
        apply(conflictBackupRecord, input.incomingPatch);
      }
    }
  }

  return {
    status: 'conflict_backup_saved',
    nextServerRev,
    mergedRecord,
    nextFieldTimestamps,
    nextFieldRevs,
    revived: false,
    conflictBackupRecord,
    overlappingFields: trueOverlaps
  };
}

/**
 * Direct pure adapter matching `shared/sync-contract/conflict-test-vectors.json` `mergeVectors`.
 */
export function resolveCardVectorMerge(
  serverCard: VectorServerCard,
  incoming: VectorIncomingCardPatch
): VectorMergeOutcome {
  const outcome = mergeEntityFields<VectorServerCard>({
    serverRecord: serverCard,
    serverRev: serverCard.serverRev,
    serverDeletedAtMs: serverCard.deletedAtMs,
    serverFieldTimestamps: serverCard.fieldTimestamps,
    serverFieldRevs: serverCard.fieldRevs,
    incomingBaseRev: incoming.baseRev,
    incomingTimestampMs: incoming.clientTimestampMs,
    incomingChangedFields: incoming.changedFields,
    incomingPatch: incoming.patch,
    fieldExtractors: {
      title: (c) => c.title,
      cardDescription: (c) => c.cardDescription,
      segments: (c) => c.bodyText,
      frame: (c) => ({ x: c.frameX, y: c.frameY })
    },
    fieldAppliers: {
      title: (target, patch) => {
        if (patch.title !== undefined) target.title = patch.title;
      },
      cardDescription: (target, patch) => {
        if (patch.cardDescription !== undefined) target.cardDescription = patch.cardDescription;
      },
      segments: (target, patch) => {
        if (patch.bodyText !== undefined) target.bodyText = patch.bodyText;
      },
      frame: (target, patch) => {
        if (patch.frameX !== undefined) target.frameX = patch.frameX;
        if (patch.frameY !== undefined) target.frameY = patch.frameY;
      }
    }
  });

  return {
    status: outcome.status,
    serverRev: outcome.nextServerRev,
    winningTitle: outcome.mergedRecord.title,
    winningCardDescription: outcome.mergedRecord.cardDescription,
    winningBodyText: outcome.mergedRecord.bodyText,
    winningFrameX: outcome.mergedRecord.frameX,
    winningFrameY: outcome.mergedRecord.frameY,
    fieldTimestamps: outcome.nextFieldTimestamps,
    conflictBackupCreated: outcome.conflictBackupRecord !== null,
    conflictBackupBodyText: outcome.conflictBackupRecord ? outcome.conflictBackupRecord.bodyText : null,
    conflictBackupTitle: outcome.conflictBackupRecord ? outcome.conflictBackupRecord.title : null,
    conflictBackupDeviceName: outcome.conflictBackupRecord ? incoming.actorDeviceName : null,
    revived: outcome.revived
  };
}

/**
 * Pure revision coalescer verified against `shared/sync-contract/conflict-test-vectors.json` `coalescingVectors`.
 * Safety & manual revisions (`named`, `pre_restore`, `conflict_backup`, `pre_delete`) are never skipped or overwritten.
 */
export function evaluateRevisionCoalescing(input: CoalescingInput): CoalescingAction {
  if (input.requestedKind !== 'auto') {
    return 'insert_new';
  }

  if (input.lastContentHash !== null && input.lastContentHash === input.newContentHash) {
    return 'skip_noop';
  }

  if (
    input.lastKind === 'auto' &&
    input.lastDeviceId !== null &&
    input.lastDeviceId.trim().toUpperCase() === input.newDeviceId.trim().toUpperCase() &&
    input.lastCreatedAtMs !== null &&
    input.newTimestampMs - input.lastCreatedAtMs < COALESCING_WINDOW_MS
  ) {
    return 'update_in_place';
  }

  return 'insert_new';
}

export interface CustomThemeConflictResult {
  status: PushResultStatus;
  nextServerRev: number;
  winningName: string;
  winningPayload: Record<string, unknown>;
  nextFieldTimestamps: Record<string, number>;
  nextFieldRevs: Record<string, number>;
  conflictDuplicate: { name: string; payload: Record<string, unknown> } | null;
}

/**
 * Resolves concurrent custom theme edits: disjoint top-level theme fields merge cleanly;
 * same-field collisions keep the newer edit on `<Name>` and duplicate the losing edit as
 * `<Name> (Conflict — <DeviceName>)`.
 */
export function resolveCustomThemeMerge(params: {
  serverName: string;
  serverPayload: Record<string, unknown>;
  serverRev: number;
  serverDeletedAtMs: number | null;
  serverFieldTimestamps: Record<string, number>;
  serverFieldRevs?: Record<string, number>;
  incomingBaseRev: number;
  incomingTimestampMs: number;
  incomingChangedFields: string[];
  incomingName: string;
  incomingPayload: Record<string, unknown>;
  actorDeviceName: string;
}): CustomThemeConflictResult {
  const keys = Array.from(
    new Set([
      ...params.incomingChangedFields,
      ...Object.keys(params.incomingPayload),
      'name'
    ])
  );

  const serverCombined: Record<string, unknown> = {
    ...params.serverPayload,
    name: params.serverName
  };
  const incomingCombined: Record<string, unknown> = {
    ...params.incomingPayload,
    name: params.incomingName
  };

  const fieldExtractors: Record<string, (r: Record<string, unknown>) => unknown> = {};
  const fieldAppliers: Record<
    string,
    (target: Record<string, unknown>, source: Partial<Record<string, unknown>>) => void
  > = {};

  for (const key of keys) {
    fieldExtractors[key] = (r) => r[key];
    fieldAppliers[key] = (target, source) => {
      if (source[key] !== undefined) {
        target[key] = source[key];
      }
    };
  }

  // Both macOS and Windows clients send `changedFields: ["payload"]` for whole-theme saves;
  // expand `"payload"` (or an empty list) to all theme payload keys + `"name"` so edits never silently drop.
  const effectiveChangedFields =
    params.incomingChangedFields.length === 0 || params.incomingChangedFields.includes('payload')
      ? keys
      : params.incomingChangedFields;

  const outcome = mergeEntityFields<Record<string, unknown>>({
    serverRecord: serverCombined,
    serverRev: params.serverRev,
    serverDeletedAtMs: params.serverDeletedAtMs,
    serverFieldTimestamps: params.serverFieldTimestamps,
    serverFieldRevs: params.serverFieldRevs,
    incomingBaseRev: params.incomingBaseRev,
    incomingTimestampMs: params.incomingTimestampMs,
    incomingChangedFields: effectiveChangedFields,
    incomingPatch: incomingCombined,
    fieldExtractors,
    fieldAppliers
  });

  const { name: winningNameRaw, ...winningPayload } = outcome.mergedRecord;
  const winningName = typeof winningNameRaw === 'string' ? winningNameRaw : params.serverName;

  let conflictDuplicate: { name: string; payload: Record<string, unknown> } | null = null;
  if (outcome.conflictBackupRecord) {
    const { name: backupNameRaw, ...backupPayload } = outcome.conflictBackupRecord;
    const baseName = typeof backupNameRaw === 'string' ? backupNameRaw : winningName;
    conflictDuplicate = {
      name: `${baseName} (Conflict — ${params.actorDeviceName})`,
      payload: backupPayload
    };
  }

  return {
    status: outcome.status,
    nextServerRev: outcome.nextServerRev,
    winningName,
    winningPayload,
    nextFieldTimestamps: outcome.nextFieldTimestamps,
    nextFieldRevs: outcome.nextFieldRevs,
    conflictDuplicate
  };
}

export const ALL_CARD_FIELD_GROUPS: readonly CardFieldGroup[] = [
  'title',
  'cardDescription',
  'segments',
  'appearance',
  'frame',
  'terminalConfig',
  'browserConfig',
  'presets',
  'typePayload'
] as const;

export interface ChecklistItemShape {
  id: string;
  text: string;
  isChecked: boolean;
  defaultChecked?: boolean;
  linkedCardId?: string | null;
  updatedAtMs?: number;
}

/**
 * Item-level Last-Write-Wins merge for concurrent Checklist `typePayload` edits across devices
 * (`EXP02` / Wave 3 Design §3.1): preserves checking Item A on Mac + Item B on Windows without
 * clobbering either check state, using ordering from the newer overall list edit.
 */
export function mergeChecklistTypePayloads(
  serverPayload: Record<string, unknown>,
  incomingPayload: Record<string, unknown>,
  serverTsMs: number,
  incomingTsMs: number
): Record<string, unknown> {
  const serverItems = Array.isArray(serverPayload.items)
    ? (serverPayload.items as ChecklistItemShape[])
    : [];
  const incomingItems = Array.isArray(incomingPayload.items)
    ? (incomingPayload.items as ChecklistItemShape[])
    : [];

  const serverById = new Map<string, ChecklistItemShape>();
  for (const item of serverItems) {
    if (item && typeof item.id === 'string') serverById.set(item.id.toUpperCase(), item);
  }
  const incomingById = new Map<string, ChecklistItemShape>();
  for (const item of incomingItems) {
    if (item && typeof item.id === 'string') incomingById.set(item.id.toUpperCase(), item);
  }

  const incomingWinsOrder = incomingTsMs >= serverTsMs;
  const primaryList = incomingWinsOrder ? incomingItems : serverItems;
  const secondaryList = incomingWinsOrder ? serverItems : incomingItems;
  const orderedIds: string[] = [];
  const seen = new Set<string>();
  for (const item of [...primaryList, ...secondaryList]) {
    if (!item || typeof item.id !== 'string') continue;
    const key = item.id.toUpperCase();
    if (!seen.has(key)) {
      seen.add(key);
      orderedIds.push(key);
    }
  }

  const mergedItems: ChecklistItemShape[] = [];
  for (const key of orderedIds) {
    const s = serverById.get(key);
    const inc = incomingById.get(key);
    if (s && inc) {
      const sUpdated = typeof s.updatedAtMs === 'number' ? s.updatedAtMs : serverTsMs;
      const iUpdated = typeof inc.updatedAtMs === 'number' ? inc.updatedAtMs : incomingTsMs;
      mergedItems.push(iUpdated >= sUpdated ? inc : s);
    } else if (inc) {
      // Keep incoming-only item only when incoming list edit is newer or item was added after server's edit
      const iUpdated = typeof inc.updatedAtMs === 'number' ? inc.updatedAtMs : incomingTsMs;
      if (incomingWinsOrder || iUpdated > serverTsMs) {
        mergedItems.push(inc);
      }
    } else if (s) {
      // Keep server-only item only when server list edit is newer or item was added after incoming baseline
      const sUpdated = typeof s.updatedAtMs === 'number' ? s.updatedAtMs : serverTsMs;
      if (!incomingWinsOrder || sUpdated > incomingTsMs) {
        mergedItems.push(s);
      }
    }
  }

  const base = incomingWinsOrder
    ? { ...serverPayload, ...incomingPayload }
    : { ...incomingPayload, ...serverPayload };
  return {
    ...base,
    items: mergedItems
  };
}

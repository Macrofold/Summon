// Iterative DFS verbatim snippet expansion mirroring Summon/Engine/ReferenceResolver.swift 1:1.

import { Card, ContentSegment } from './types';

export const DEFAULT_MAX_RESOLVED_OUTPUT_BYTES = 50 * 1024 * 1024; // 50 MB UTF-8 cap

export type ResolutionError =
  | { kind: 'cardNotFound'; cardId: string }
  | { kind: 'missingReferencedCard'; parentTitle: string; targetCardId: string }
  | { kind: 'crossProfileReference'; parentTitle: string; targetTitle: string; targetCardId: string }
  | { kind: 'circularReference'; chainTitles: string[] }
  | { kind: 'emptyResolvedOutput'; cardTitle: string }
  | { kind: 'outputSizeLimitExceeded'; maxBytes: number }
  | { kind: 'cancelled' };

export type ResolutionResult =
  | { ok: true; text: string; utf8Bytes: number }
  | { ok: false; error: ResolutionError; message: string };

export function formatResolutionError(error: ResolutionError): string {
  switch (error.kind) {
    case 'cardNotFound':
      return 'The selected card could not be found.';
    case 'missingReferencedCard':
      return `Cannot copy “${error.parentTitle}”: referenced card (${error.targetCardId.slice(0, 8)}) is missing.`;
    case 'crossProfileReference':
      return `Cannot copy “${error.parentTitle}”: “${error.targetTitle}” belongs to a different profile.`;
    case 'circularReference':
      return `Cannot copy due to a circular reference: ${error.chainTitles.join(' → ')}.`;
    case 'emptyResolvedOutput':
      return `“${error.cardTitle}” has no text to copy.`;
    case 'outputSizeLimitExceeded': {
      const mb = Math.max(1, Math.round(error.maxBytes / (1024 * 1024)));
      return `Resolved text exceeds the ${mb} MB safety limit. Reduce nested repetitions and try again.`;
    }
    case 'cancelled':
      return 'Copy was cancelled.';
  }
}

/** Fast zero-allocation UTF-8 byte length calculation in JS. */
function utf8ByteLength(str: string): number {
  let bytes = 0;
  for (let i = 0; i < str.length; i++) {
    const code = str.charCodeAt(i);
    if (code < 0x80) {
      bytes += 1;
    } else if (code < 0x800) {
      bytes += 2;
    } else if (code >= 0xd800 && code <= 0xdbff) {
      // Surrogate pair (4 UTF-8 bytes)
      bytes += 4;
      i += 1;
    } else {
      bytes += 3;
    }
  }
  return bytes;
}

export interface ResolveOptions {
  maxOutputBytes?: number;
  signal?: AbortSignal;
  isCancelled?: () => boolean;
}

export function resolveCard(
  cardId: string,
  ownerProfileId: string,
  snapshot: Readonly<Record<string, Card>>,
  options: ResolveOptions = {}
): ResolutionResult {
  const root = snapshot[cardId];
  if (!root) {
    const error: ResolutionError = { kind: 'cardNotFound', cardId };
    return { ok: false, error, message: formatResolutionError(error) };
  }
  if (root.profileId !== ownerProfileId) {
    const error: ResolutionError = {
      kind: 'crossProfileReference',
      parentTitle: root.title,
      targetTitle: root.title,
      targetCardId: root.id,
    };
    return { ok: false, error, message: formatResolutionError(error) };
  }

  return resolveSegmentsInternal(
    root.segments,
    root.id,
    root.title,
    ownerProfileId,
    snapshot,
    options.maxOutputBytes ?? DEFAULT_MAX_RESOLVED_OUTPUT_BYTES,
    false,
    options.signal,
    options.isCancelled
  );
}

export function resolveSelection(
  segments: readonly ContentSegment[],
  sourceCardId: string,
  sourceCardTitle: string,
  ownerProfileId: string,
  snapshot: Readonly<Record<string, Card>>,
  options: ResolveOptions = {}
): ResolutionResult {
  return resolveSegmentsInternal(
    segments,
    sourceCardId,
    sourceCardTitle,
    ownerProfileId,
    snapshot,
    options.maxOutputBytes ?? DEFAULT_MAX_RESOLVED_OUTPUT_BYTES,
    true,
    options.signal,
    options.isCancelled
  );
}

interface StackFrame {
  cardId: string;
  cardTitle: string;
  segments: readonly ContentSegment[];
  nextIndex: number;
}

function resolveSegmentsInternal(
  initialSegments: readonly ContentSegment[],
  rootCardId: string,
  rootTitle: string,
  ownerProfileId: string,
  snapshot: Readonly<Record<string, Card>>,
  maxOutputBytes: number,
  allowEmptyResult: boolean,
  signal?: AbortSignal,
  isCancelled?: () => boolean
): ResolutionResult {
  const chunks: string[] = [];
  let currentUtf8Bytes = 0;

  const stack: StackFrame[] = [
    {
      cardId: rootCardId,
      cardTitle: rootTitle,
      segments: initialSegments,
      nextIndex: 0,
    },
  ];
  const activePath: string[] = [rootCardId];
  const activePathSet = new Set<string>([rootCardId]);
  let stepCounter = 0;

  const checkCancelled = (): boolean => Boolean(signal?.aborted || isCancelled?.());

  while (stack.length > 0) {
    stepCounter += 1;
    if ((stepCounter & 0x3ff) === 0 && checkCancelled()) {
      const error: ResolutionError = { kind: 'cancelled' };
      return { ok: false, error, message: formatResolutionError(error) };
    }

    const top = stack[stack.length - 1];
    if (top.nextIndex >= top.segments.length) {
      stack.pop();
      activePath.pop();
      activePathSet.delete(top.cardId);
      continue;
    }

    const seg = top.segments[top.nextIndex++];
    const parentTitle = top.cardTitle;

    if (seg.type === 'text') {
      const chunkBytes = utf8ByteLength(seg.text);
      if (currentUtf8Bytes + chunkBytes > maxOutputBytes) {
        const error: ResolutionError = { kind: 'outputSizeLimitExceeded', maxBytes: maxOutputBytes };
        return { ok: false, error, message: formatResolutionError(error) };
      }
      chunks.push(seg.text);
      currentUtf8Bytes += chunkBytes;
    } else {
      const child = snapshot[seg.reference.targetCardId];
      if (!child) {
        const error: ResolutionError = {
          kind: 'missingReferencedCard',
          parentTitle,
          targetCardId: seg.reference.targetCardId,
        };
        return { ok: false, error, message: formatResolutionError(error) };
      }
      if (child.profileId !== ownerProfileId) {
        const error: ResolutionError = {
          kind: 'crossProfileReference',
          parentTitle,
          targetTitle: child.title,
          targetCardId: child.id,
        };
        return { ok: false, error, message: formatResolutionError(error) };
      }
      if (activePathSet.has(child.id)) {
        const cycleStartIdx = activePath.indexOf(child.id);
        const chainTitles: string[] = [];
        if (cycleStartIdx >= 0) {
          for (let i = cycleStartIdx; i < activePath.length; i++) {
            const id = activePath[i];
            chainTitles.push(snapshot[id]?.title ?? id);
          }
        } else {
          chainTitles.push(parentTitle);
        }
        chainTitles.push(child.title);
        const error: ResolutionError = { kind: 'circularReference', chainTitles };
        return { ok: false, error, message: formatResolutionError(error) };
      }
      if (child.segments.length === 0) {
        continue;
      }
      activePath.push(child.id);
      activePathSet.add(child.id);
      stack.push({
        cardId: child.id,
        cardTitle: child.title,
        segments: child.segments,
        nextIndex: 0,
      });
    }
  }

  if (checkCancelled()) {
    const error: ResolutionError = { kind: 'cancelled' };
    return { ok: false, error, message: formatResolutionError(error) };
  }

  const output = chunks.join('');
  if (!allowEmptyResult && output.length === 0) {
    const error: ResolutionError = { kind: 'emptyResolvedOutput', cardTitle: rootTitle };
    return { ok: false, error, message: formatResolutionError(error) };
  }

  return { ok: true, text: output, utf8Bytes: currentUtf8Bytes };
}

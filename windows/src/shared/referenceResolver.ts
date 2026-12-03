// Iterative DFS verbatim snippet & composable card expansion mirroring Summon/Engine/ReferenceResolver.swift 1:1.

import {
  AITaskPayload,
  Card,
  CardReferenceOptions,
  ChecklistPayload,
  ContentSegment,
  ScratchpadPayload,
} from './types';

export const DEFAULT_MAX_RESOLVED_OUTPUT_BYTES = 50 * 1024 * 1024; // 50 MB UTF-8 cap

export type ResolutionError =
  | { kind: 'cardNotFound'; cardId: string }
  | { kind: 'missingReferencedCard'; parentTitle: string; targetCardId: string }
  | { kind: 'crossProfileReference'; parentTitle: string; targetTitle: string; targetCardId: string }
  | { kind: 'circularReference'; chainTitles: string[] }
  | { kind: 'emptyResolvedOutput'; cardTitle: string }
  | { kind: 'runtimeOutputUnavailable'; cardTitle: string; reason: string }
  | { kind: 'outputSizeLimitExceeded'; maxBytes: number }
  | { kind: 'cancelled' };

export type ResolutionResult =
  | { ok: true; text: string; utf8Bytes: number }
  | { ok: false; error: ResolutionError; message: string };

export interface RuntimeOutputSnapshot {
  terminalLinesByCardId?: Readonly<Record<string, readonly string[]>>;
  aiTaskOutputByCardId?: Readonly<Record<string, string>>;
}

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
    case 'runtimeOutputUnavailable':
      return `“${error.cardTitle}”: ${error.reason}`;
    case 'outputSizeLimitExceeded': {
      const mb = Math.max(1, Math.round(error.maxBytes / (1024 * 1024)));
      return `Resolved text exceeds the ${mb} MB safety limit. Reduce nested repetitions and try again.`;
    }
    case 'cancelled':
      return 'Copy was cancelled.';
  }
}

/** Strips ANSI CSI/OSC/escape sequences and normalizes carriage returns in O(N) time. */
export function stripANSI(raw: string): string {
  if (!raw.includes('\x1b') && !raw.includes('\r')) return raw;
  let out = '';
  let i = 0;
  while (i < raw.length) {
    const code = raw.charCodeAt(i);
    if (code === 0x1b) {
      i += 1;
      if (i >= raw.length) break;
      const next = raw.charCodeAt(i);
      if (next === 0x5b) {
        // CSI: ESC [ ... final byte 0x40..0x7E
        i += 1;
        while (i < raw.length) {
          const c = raw.charCodeAt(i++);
          if (c >= 0x40 && c <= 0x7e) break;
        }
      } else if (next === 0x5d) {
        // OSC: ESC ] ... BEL or ESC \
        i += 1;
        while (i < raw.length) {
          const c = raw.charCodeAt(i);
          if (c === 0x07) {
            i += 1;
            break;
          }
          if (c === 0x1b && i + 1 < raw.length && raw.charCodeAt(i + 1) === 0x5c) {
            i += 2;
            break;
          }
          i += 1;
        }
      } else {
        i += 1;
      }
      continue;
    }
    if (code === 0x0d) {
      i += 1;
      continue;
    }
    out += raw[i++];
  }
  return out;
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
  runtimeOutputs?: RuntimeOutputSnapshot;
  signal?: AbortSignal;
  isCancelled?: () => boolean;
}

function buildChecklistExpansion(
  card: Card,
  options?: CardReferenceOptions | null
): { segments: ContentSegment[]; joinSeparator: string; itemPrefix: string | null } {
  const payload = card.typePayload as ChecklistPayload | null | undefined;
  if (!payload || !Array.isArray(payload.items)) {
    return { segments: [], joinSeparator: '\n\n', itemPrefix: null };
  }
  const sepChoice = options?.checklistSeparator ?? payload.outputSeparator ?? 'double_newline';
  let joinSeparator = '\n\n';
  let itemPrefix: string | null = null;
  if (sepChoice === 'single_newline') {
    joinSeparator = '\n';
  } else if (sepChoice === 'markdown_bullets') {
    joinSeparator = '\n';
    itemPrefix = '- ';
  }

  const segments: ContentSegment[] = [];
  for (const item of payload.items) {
    if (!item.isChecked) continue;
    if (item.linkedCardId) {
      segments.push({
        type: 'reference',
        reference: { occurrenceId: item.id, targetCardId: item.linkedCardId },
      });
    } else if (item.text.length > 0) {
      segments.push({ type: 'text', text: item.text });
    }
  }
  return { segments, joinSeparator, itemPrefix };
}

function resolveTerminalOutput(
  card: Card,
  options: CardReferenceOptions | null | undefined,
  runtimeOutputs?: RuntimeOutputSnapshot
): { ok: true; text: string } | { ok: false; error: ResolutionError } {
  const allowEmpty = Boolean(options?.allowEmpty);
  const rawLines = runtimeOutputs?.terminalLinesByCardId?.[card.id];
  if (!rawLines) {
    if (allowEmpty) return { ok: true, text: '' };
    return {
      ok: false,
      error: {
        kind: 'runtimeOutputUnavailable',
        cardTitle: card.title,
        reason: 'Terminal is not running. Start it first or enable “Allow empty output”.',
      },
    };
  }
  const cleaned = rawLines.map(stripANSI);
  while (cleaned.length > 0 && cleaned[cleaned.length - 1].trim().length === 0) {
    cleaned.pop();
  }
  const limit = Math.max(1, Math.min(500, options?.terminalLineCount ?? 50));
  const joined = cleaned.slice(-limit).join('\n');
  if (joined.length === 0) {
    if (allowEmpty) return { ok: true, text: '' };
    return {
      ok: false,
      error: {
        kind: 'runtimeOutputUnavailable',
        cardTitle: card.title,
        reason: 'Terminal has no output yet.',
      },
    };
  }
  const wrapFence = options?.wrapInCodeFence ?? true;
  return { ok: true, text: wrapFence ? `\`\`\`\n${joined}\n\`\`\`` : joined };
}

function resolveAITaskOutput(
  card: Card,
  options: CardReferenceOptions | null | undefined,
  runtimeOutputs?: RuntimeOutputSnapshot
): { ok: true; text: string } | { ok: false; error: ResolutionError } {
  const allowEmpty = Boolean(options?.allowEmpty);
  const text = runtimeOutputs?.aiTaskOutputByCardId?.[card.id] ?? '';
  if (!text) {
    if (allowEmpty) return { ok: true, text: '' };
    return {
      ok: false,
      error: {
        kind: 'runtimeOutputUnavailable',
        cardTitle: card.title,
        reason: 'Run this AI Task first or enable “Allow empty output”.',
      },
    };
  }
  return { ok: true, text };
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

  let initialSegments: readonly ContentSegment[] = root.segments;
  let initialJoinSep: string | null = null;
  let initialItemPrefix: string | null = null;

  if (root.cardType === 'scratchpad') {
    const md = (root.typePayload as ScratchpadPayload | null | undefined)?.markdown ?? '';
    initialSegments = md ? [{ type: 'text', text: md }] : [];
  } else if (root.cardType === 'ai_task') {
    const payload = root.typePayload as AITaskPayload | null | undefined;
    initialSegments = payload?.promptSegments ?? root.segments;
  } else if (root.cardType === 'checklist') {
    const exp = buildChecklistExpansion(root, null);
    initialSegments = exp.segments;
    initialJoinSep = exp.joinSeparator;
    initialItemPrefix = exp.itemPrefix;
  } else if (root.cardType === 'terminal') {
    const res = resolveTerminalOutput(root, null, options.runtimeOutputs);
    if (!res.ok) return { ok: false, error: res.error, message: formatResolutionError(res.error) };
    initialSegments = res.text ? [{ type: 'text', text: res.text }] : [];
  }

  return resolveSegmentsInternal(
    initialSegments,
    root.id,
    root.title,
    ownerProfileId,
    snapshot,
    options.maxOutputBytes ?? DEFAULT_MAX_RESOLVED_OUTPUT_BYTES,
    false,
    initialJoinSep,
    initialItemPrefix,
    options.runtimeOutputs,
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
    null,
    null,
    options.runtimeOutputs,
    options.signal,
    options.isCancelled
  );
}

interface StackFrame {
  cardId: string;
  cardTitle: string;
  segments: readonly ContentSegment[];
  nextIndex: number;
  joinSeparator: string | null;
  itemPrefix: string | null;
  emittedItemCount: number;
}

function resolveSegmentsInternal(
  initialSegments: readonly ContentSegment[],
  rootCardId: string,
  rootTitle: string,
  ownerProfileId: string,
  snapshot: Readonly<Record<string, Card>>,
  maxOutputBytes: number,
  allowEmptyResult: boolean,
  initialJoinSeparator: string | null,
  initialItemPrefix: string | null,
  runtimeOutputs?: RuntimeOutputSnapshot,
  signal?: AbortSignal,
  isCancelled?: () => boolean
): ResolutionResult {
  const chunks: string[] = [];
  let currentUtf8Bytes = 0;

  const appendChunk = (text: string): ResolutionError | null => {
    if (!text) return null;
    const chunkBytes = utf8ByteLength(text);
    if (currentUtf8Bytes + chunkBytes > maxOutputBytes) {
      return { kind: 'outputSizeLimitExceeded', maxBytes: maxOutputBytes };
    }
    chunks.push(text);
    currentUtf8Bytes += chunkBytes;
    return null;
  };

  const stack: StackFrame[] = [
    {
      cardId: rootCardId,
      cardTitle: rootTitle,
      segments: initialSegments,
      nextIndex: 0,
      joinSeparator: initialJoinSeparator,
      itemPrefix: initialItemPrefix,
      emittedItemCount: 0,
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
      if (top.joinSeparator !== null && seg.text.length > 0) {
        if (top.emittedItemCount > 0) {
          const sepErr = appendChunk(top.joinSeparator);
          if (sepErr) return { ok: false, error: sepErr, message: formatResolutionError(sepErr) };
        }
        if (top.itemPrefix) {
          const prefErr = appendChunk(top.itemPrefix);
          if (prefErr) return { ok: false, error: prefErr, message: formatResolutionError(prefErr) };
        }
        top.emittedItemCount += 1;
      }
      const err = appendChunk(seg.text);
      if (err) return { ok: false, error: err, message: formatResolutionError(err) };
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

      const emitFrameDelimiter = (): ResolutionError | null => {
        if (top.joinSeparator !== null) {
          if (top.emittedItemCount > 0) {
            const e = appendChunk(top.joinSeparator);
            if (e) return e;
          }
          if (top.itemPrefix) {
            const e = appendChunk(top.itemPrefix);
            if (e) return e;
          }
          top.emittedItemCount += 1;
        }
        return null;
      };

      if (child.cardType === 'snippet') {
        if (child.segments.length === 0) continue;
        const delimErr = emitFrameDelimiter();
        if (delimErr) return { ok: false, error: delimErr, message: formatResolutionError(delimErr) };
        activePath.push(child.id);
        activePathSet.add(child.id);
        stack.push({
          cardId: child.id,
          cardTitle: child.title,
          segments: child.segments,
          nextIndex: 0,
          joinSeparator: null,
          itemPrefix: null,
          emittedItemCount: 0,
        });
      } else if (child.cardType === 'scratchpad') {
        const md = (child.typePayload as ScratchpadPayload | null | undefined)?.markdown ?? '';
        if (!md) continue;
        const delimErr = emitFrameDelimiter();
        if (delimErr) return { ok: false, error: delimErr, message: formatResolutionError(delimErr) };
        const err = appendChunk(md);
        if (err) return { ok: false, error: err, message: formatResolutionError(err) };
      } else if (child.cardType === 'checklist') {
        const exp = buildChecklistExpansion(child, seg.reference.options);
        if (exp.segments.length === 0) continue;
        const delimErr = emitFrameDelimiter();
        if (delimErr) return { ok: false, error: delimErr, message: formatResolutionError(delimErr) };
        activePath.push(child.id);
        activePathSet.add(child.id);
        stack.push({
          cardId: child.id,
          cardTitle: child.title,
          segments: exp.segments,
          nextIndex: 0,
          joinSeparator: exp.joinSeparator,
          itemPrefix: exp.itemPrefix,
          emittedItemCount: 0,
        });
      } else if (child.cardType === 'terminal') {
        const res = resolveTerminalOutput(child, seg.reference.options, runtimeOutputs);
        if (!res.ok) return { ok: false, error: res.error, message: formatResolutionError(res.error) };
        if (!res.text) continue;
        const delimErr = emitFrameDelimiter();
        if (delimErr) return { ok: false, error: delimErr, message: formatResolutionError(delimErr) };
        const err = appendChunk(res.text);
        if (err) return { ok: false, error: err, message: formatResolutionError(err) };
      } else if (child.cardType === 'ai_task') {
        const res = resolveAITaskOutput(child, seg.reference.options, runtimeOutputs);
        if (!res.ok) return { ok: false, error: res.error, message: formatResolutionError(res.error) };
        if (!res.text) continue;
        const delimErr = emitFrameDelimiter();
        if (delimErr) return { ok: false, error: delimErr, message: formatResolutionError(delimErr) };
        const err = appendChunk(res.text);
        if (err) return { ok: false, error: err, message: formatResolutionError(err) };
      }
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

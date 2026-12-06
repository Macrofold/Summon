// Single-pass O(N) deterministic Placeholder Engine (`EXP01`) — 1:1 mirror of Summon/Engine/PlaceholderEngine.swift.
// Validated against `shared/test-fixtures/placeholder-vectors.json` alongside macOS Swift.

export type PlaceholderSafetyTransform = 'none' | 'shellquote' | 'urlencode';
export type PlaceholderShellDialect = 'posix' | 'powershell' | 'cmd';

export interface PlaceholderDateOffset {
  amount: number;
  unit: 'days' | 'businessDays' | 'weeks';
}

export type SystemTokenKind =
  | { kind: 'clipboard' }
  | { kind: 'date'; offset: PlaceholderDateOffset | null; format: string | null }
  | { kind: 'time'; format: string | null }
  | { kind: 'datetime' }
  | { kind: 'activeApp' };

export type PlaceholderControlKind =
  | { kind: 'text'; isOptional: boolean; defaultValueRaw: string }
  | { kind: 'multiline'; defaultValueRaw: string }
  | { kind: 'select'; options: string[]; defaultOption: string }
  | { kind: 'toggle'; clauseText: string; defaultOn: boolean };

export interface PlaceholderTagSpec {
  id: string;
  canonicalKey: string;
  displayLabel: string;
  control: PlaceholderControlKind;
  transform: PlaceholderSafetyTransform;
  rawSyntax: string;
}

export interface SystemTokenSpec {
  id: string;
  token: SystemTokenKind;
  transform: PlaceholderSafetyTransform;
  rawSyntax: string;
}

export type ResolvedPiece =
  | { kind: 'literal'; text: string }
  | { kind: 'interactive'; spec: PlaceholderTagSpec }
  | { kind: 'system'; spec: SystemTokenSpec };

export interface PlaceholderContext {
  now: Date;
  clipboardText: string;
  activeAppName: string;
  shellDialect?: PlaceholderShellDialect;
}

export interface PlaceholderDocument {
  pieces: ResolvedPiece[];
  fields: PlaceholderTagSpec[];
  fieldsByKey: Record<string, PlaceholderTagSpec>;
  hasInteractiveFields: boolean;
}

export const MAX_INTERACTIVE_PLACEHOLDER_KEYS = 50;
export const MAX_TAG_SPAN_CHARS = 512;

function controlRichness(control: PlaceholderControlKind): number {
  switch (control.kind) {
    case 'text':
      return 1;
    case 'multiline':
      return 3;
    case 'select':
    case 'toggle':
      return 4;
  }
}

function controlHasNonEmptyDefault(control: PlaceholderControlKind): boolean {
  switch (control.kind) {
    case 'text':
    case 'multiline':
      return control.defaultValueRaw.length > 0;
    case 'select':
      return control.defaultOption.length > 0;
    case 'toggle':
      return true;
  }
}

export function isControlOptional(control: PlaceholderControlKind): boolean {
  switch (control.kind) {
    case 'text':
      return control.isOptional;
    case 'multiline':
      return false;
    case 'select':
    case 'toggle':
      return true;
  }
}

export function parseToggleBool(raw: string): boolean {
  const lower = raw.trim().toLowerCase();
  return lower === 'true' || lower === '1' || lower === 'yes' || lower === 'on';
}

export function containsShellControlCharacters(value: string): boolean {
  return value.includes('&&') || value.includes('||') || value.includes('$(') || /[;|`\n\r]/.test(value);
}

export function shellQuote(value: string, dialect: PlaceholderShellDialect = 'posix'): string {
  switch (dialect) {
    case 'posix':
      return `'${value.replace(/'/g, `'\\''`)}'`;
    case 'powershell':
      return `'${value.replace(/'/g, `''`)}'`;
    case 'cmd':
      return `"${value.replace(/"/g, `""`)}"`;
  }
}

export function urlEncodeRFC3986(value: string): string {
  return encodeURIComponent(value).replace(/[!'()*]/g, (c) => `%${c.charCodeAt(0).toString(16).toUpperCase()}`);
}

export function applyTransform(
  value: string,
  transform: PlaceholderSafetyTransform,
  dialect: PlaceholderShellDialect = 'posix'
): string {
  if (transform === 'shellquote') return shellQuote(value, dialect);
  if (transform === 'urlencode') return urlEncodeRFC3986(value);
  return value;
}

interface ScannedSpan {
  inner: string;
  raw: string;
  endIndex: number;
}

function scanTagSpan(src: string, startIndex: number): ScannedSpan | null {
  const limit = Math.min(src.length, startIndex + 2 + MAX_TAG_SPAN_CHARS);
  let j = startIndex + 2;
  let depth = 1;

  while (j < limit) {
    const ch = src[j];
    if (ch === '\n' || ch === '\r') return null;
    if (ch === '{' && j + 1 < limit && src[j + 1] === '{') {
      if (depth >= 2) return null;
      depth += 1;
      j += 2;
      continue;
    }
    if (ch === '}' && j + 1 < limit && src[j + 1] === '}') {
      depth -= 1;
      if (depth === 0) {
        return {
          inner: src.slice(startIndex + 2, j),
          raw: src.slice(startIndex, j + 2),
          endIndex: j + 2,
        };
      }
      j += 2;
      continue;
    }
    j += 1;
  }
  return null;
}

function isValidLabel(name: string): boolean {
  return /^[A-Za-z0-9_][A-Za-z0-9_ \-/?#]{0,63}$/.test(name);
}

function splitNameAndDefault(input: string): { name: string; defaultRaw: string } {
  const eq = input.indexOf('=');
  if (eq >= 0) {
    return {
      name: input.slice(0, eq).trim(),
      defaultRaw: input.slice(eq + 1).trim(),
    };
  }
  return { name: input.trim(), defaultRaw: '' };
}

const MAX_DATE_OFFSET_DAYS = 3650;
const MAX_DATE_OFFSET_WEEKS = 520;

/**
 * Escapes every `{{` opener as `\{{` so untrusted text (`@Terminal`, `@AITask`, or cards with
 * `disablePlaceholders == true`) round-trips verbatim through `parsePlaceholders` with zero live evaluation.
 */
export function escapeLiteralPlaceholderText(text: string): string {
  if (!text.includes('{{')) return text;
  return text.replaceAll('{{', '\\{{');
}

function parseDateOffset(raw: string): PlaceholderDateOffset | null {
  const parts = raw.trim().toLowerCase().split(/\s+/);
  if (parts.length !== 2 && parts.length !== 3) return null;
  if (!/^[+-]\d+$/.test(parts[0])) return null;
  const rawAmount = Number.parseInt(parts[0], 10);
  if (!Number.isFinite(rawAmount)) return null;

  if (parts.length === 2) {
    if (parts[1] === 'day' || parts[1] === 'days') {
      const amount = Math.max(-MAX_DATE_OFFSET_DAYS, Math.min(MAX_DATE_OFFSET_DAYS, rawAmount));
      return { amount, unit: 'days' };
    }
    if (parts[1] === 'week' || parts[1] === 'weeks') {
      const amount = Math.max(-MAX_DATE_OFFSET_WEEKS, Math.min(MAX_DATE_OFFSET_WEEKS, rawAmount));
      return { amount, unit: 'weeks' };
    }
  } else if (parts.length === 3 && parts[1] === 'business' && (parts[2] === 'day' || parts[2] === 'days')) {
    const amount = Math.max(-MAX_DATE_OFFSET_DAYS, Math.min(MAX_DATE_OFFSET_DAYS, rawAmount));
    return { amount, unit: 'businessDays' };
  }
  return null;
}

function parseSystemTokenKind(trimmed: string): SystemTokenKind | null {
  const lower = trimmed.toLowerCase();
  if (lower === 'clipboard') return { kind: 'clipboard' };
  if (lower === 'active_app') return { kind: 'activeApp' };
  if (lower === 'datetime') return { kind: 'datetime' };
  if (lower === 'date') return { kind: 'date', offset: null, format: null };
  if (lower === 'time') return { kind: 'time', format: null };

  if (lower.startsWith('date:')) {
    const spec = trimmed.slice(5).trim();
    if (!spec) return { kind: 'date', offset: null, format: null };
    const pipe = spec.indexOf('|');
    if (pipe >= 0) {
      const left = spec.slice(0, pipe).trim();
      const fmt = spec.slice(pipe + 1).trim();
      const offset = parseDateOffset(left);
      if (offset) return { kind: 'date', offset, format: fmt || null };
      return { kind: 'date', offset: null, format: spec };
    }
    const offset = parseDateOffset(spec);
    if (offset) return { kind: 'date', offset, format: null };
    return { kind: 'date', offset: null, format: spec };
  }

  if (lower.startsWith('time:')) {
    const fmt = trimmed.slice(5).trim();
    return { kind: 'time', format: fmt || null };
  }

  return null;
}

function parseTagInner(innerRaw: string, rawSyntax: string, occurrenceId: string): ResolvedPiece | null {
  const trimmed = innerRaw.trim();
  if (!trimmed) return null;

  const sys = parseSystemTokenKind(trimmed);
  if (sys) {
    return { kind: 'system', spec: { id: occurrenceId, token: sys, transform: 'none', rawSyntax } };
  }

  const colonIdx = trimmed.indexOf(':');
  const eqIdx = trimmed.indexOf('=');
  if (colonIdx >= 0 && (eqIdx < 0 || colonIdx < eqIdx)) {
    const prefix = trimmed.slice(0, colonIdx).trim().toLowerCase();
    const rest = trimmed.slice(colonIdx + 1).trim();

    switch (prefix) {
      case 'multiline': {
        const { name, defaultRaw } = splitNameAndDefault(rest);
        if (!isValidLabel(name)) return null;
        return {
          kind: 'interactive',
          spec: {
            id: occurrenceId,
            canonicalKey: name.toLowerCase(),
            displayLabel: name,
            control: { kind: 'multiline', defaultValueRaw: defaultRaw },
            transform: 'none',
            rawSyntax,
          },
        };
      }
      case 'optional': {
        const { name, defaultRaw } = splitNameAndDefault(rest);
        if (!isValidLabel(name)) return null;
        return {
          kind: 'interactive',
          spec: {
            id: occurrenceId,
            canonicalKey: name.toLowerCase(),
            displayLabel: name,
            control: { kind: 'text', isOptional: true, defaultValueRaw: defaultRaw },
            transform: 'none',
            rawSyntax,
          },
        };
      }
      case 'shellquote': {
        const restSys = parseSystemTokenKind(rest);
        if (restSys) {
          return { kind: 'system', spec: { id: occurrenceId, token: restSys, transform: 'shellquote', rawSyntax } };
        }
        const { name, defaultRaw } = splitNameAndDefault(rest);
        if (!isValidLabel(name)) return null;
        return {
          kind: 'interactive',
          spec: {
            id: occurrenceId,
            canonicalKey: name.toLowerCase(),
            displayLabel: name,
            control: { kind: 'text', isOptional: false, defaultValueRaw: defaultRaw },
            transform: 'shellquote',
            rawSyntax,
          },
        };
      }
      case 'urlencode': {
        const restSys = parseSystemTokenKind(rest);
        if (restSys) {
          return { kind: 'system', spec: { id: occurrenceId, token: restSys, transform: 'urlencode', rawSyntax } };
        }
        const { name, defaultRaw } = splitNameAndDefault(rest);
        if (!isValidLabel(name)) return null;
        return {
          kind: 'interactive',
          spec: {
            id: occurrenceId,
            canonicalKey: name.toLowerCase(),
            displayLabel: name,
            control: { kind: 'text', isOptional: false, defaultValueRaw: defaultRaw },
            transform: 'urlencode',
            rawSyntax,
          },
        };
      }
      case 'select': {
        const pipe = rest.indexOf('|');
        if (pipe < 0) return null;
        const label = rest.slice(0, pipe).trim();
        if (!isValidLabel(label)) return null;
        const optionsRaw = rest.slice(pipe + 1);
        const options: string[] = [];
        let defaultOpt: string | null = null;
        for (const piece of optionsRaw.split(',')) {
          let item = piece.trim();
          if (!item) continue;
          if (item.startsWith('*')) {
            item = item.slice(1).trim();
            if (item && defaultOpt === null) defaultOpt = item;
          }
          if (item) options.push(item);
        }
        if (options.length === 0) return null;
        return {
          kind: 'interactive',
          spec: {
            id: occurrenceId,
            canonicalKey: label.toLowerCase(),
            displayLabel: label,
            control: { kind: 'select', options, defaultOption: defaultOpt ?? options[0] },
            transform: 'none',
            rawSyntax,
          },
        };
      }
      case 'toggle':
      case 'toggle+': {
        const pipe = rest.indexOf('|');
        if (pipe < 0) return null;
        const label = rest.slice(0, pipe).trim();
        if (!isValidLabel(label)) return null;
        const clauseText = rest.slice(pipe + 1).trim();
        return {
          kind: 'interactive',
          spec: {
            id: occurrenceId,
            canonicalKey: label.toLowerCase(),
            displayLabel: label,
            control: { kind: 'toggle', clauseText, defaultOn: prefix === 'toggle+' },
            transform: 'none',
            rawSyntax,
          },
        };
      }
      default:
        return null;
    }
  }

  const { name, defaultRaw } = splitNameAndDefault(trimmed);
  if (!isValidLabel(name)) return null;
  return {
    kind: 'interactive',
    spec: {
      id: occurrenceId,
      canonicalKey: name.toLowerCase(),
      displayLabel: name,
      control: { kind: 'text', isOptional: false, defaultValueRaw: defaultRaw },
      transform: 'none',
      rawSyntax,
    },
  };
}

function mergeSpecs(existing: PlaceholderTagSpec, incoming: PlaceholderTagSpec): PlaceholderTagSpec {
  let control = existing.control;
  const exRank = controlRichness(existing.control);
  const inRank = controlRichness(incoming.control);
  if (inRank > exRank) {
    control = incoming.control;
  } else if (inRank === exRank) {
    if (!controlHasNonEmptyDefault(existing.control) && controlHasNonEmptyDefault(incoming.control)) {
      control = incoming.control;
    } else if (existing.control.kind === 'text' && incoming.control.kind === 'text') {
      control = {
        kind: 'text',
        isOptional: existing.control.isOptional && incoming.control.isOptional,
        defaultValueRaw: existing.control.defaultValueRaw,
      };
    }
  }
  return {
    ...existing,
    control,
    transform: existing.transform !== 'none' ? existing.transform : incoming.transform,
  };
}

export function parsePlaceholders(template: string, disabled = false): PlaceholderDocument {
  if (disabled || !template) {
    return {
      pieces: template ? [{ kind: 'literal', text: template }] : [],
      fields: [],
      fieldsByKey: {},
      hasInteractiveFields: false,
    };
  }

  const pieces: ResolvedPiece[] = [];
  let literalBuf = '';
  let occ = 0;

  const flushLiteral = () => {
    if (!literalBuf) return;
    const prev = pieces[pieces.length - 1];
    if (prev && prev.kind === 'literal') {
      prev.text += literalBuf;
    } else {
      pieces.push({ kind: 'literal', text: literalBuf });
    }
    literalBuf = '';
  };

  let i = 0;
  while (i < template.length) {
    if (template[i] === '\\' && template[i + 1] === '{' && template[i + 2] === '{') {
      literalBuf += '{{';
      i += 3;
      continue;
    }
    if (template[i] === '{' && template[i + 1] === '{') {
      const span = scanTagSpan(template, i);
      if (span) {
        const piece = parseTagInner(span.inner, span.raw, `occ-${occ}`);
        if (piece) {
          occ += 1;
          flushLiteral();
          pieces.push(piece);
          i = span.endIndex;
          continue;
        }
      }
      literalBuf += '{{';
      i += 2;
      continue;
    }
    literalBuf += template[i];
    i += 1;
  }
  flushLiteral();

  const order: string[] = [];
  const mergedByKey: Record<string, PlaceholderTagSpec> = {};
  for (const p of pieces) {
    if (p.kind !== 'interactive') continue;
    const key = p.spec.canonicalKey;
    if (mergedByKey[key]) {
      mergedByKey[key] = mergeSpecs(mergedByKey[key], p.spec);
    } else if (order.length < MAX_INTERACTIVE_PLACEHOLDER_KEYS) {
      order.push(key);
      mergedByKey[key] = p.spec;
    }
  }

  const normalizedPieces: ResolvedPiece[] = pieces.map((p) => {
    if (p.kind !== 'interactive') return p;
    const merged = mergedByKey[p.spec.canonicalKey];
    if (!merged) return { kind: 'literal', text: p.spec.rawSyntax };
    return {
      kind: 'interactive',
      spec: {
        id: p.spec.id,
        canonicalKey: merged.canonicalKey,
        displayLabel: merged.displayLabel,
        control: merged.control,
        transform: p.spec.transform,
        rawSyntax: p.spec.rawSyntax,
      },
    };
  });

  const fields = order.map((k) => mergedByKey[k]);
  return {
    pieces: normalizedPieces,
    fields,
    fieldsByKey: mergedByKey,
    hasInteractiveFields: fields.length > 0,
  };
}

const MONTH_FULL = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];
const MONTH_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const DAY_FULL = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const DAY_SHORT = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

function applyDateOffset(offset: PlaceholderDateOffset | null, date: Date): Date {
  if (!offset || offset.amount === 0) return date;
  const cursor = new Date(date.getTime());
  if (offset.unit === 'days') {
    cursor.setDate(cursor.getDate() + offset.amount);
    return cursor;
  }
  if (offset.unit === 'weeks') {
    cursor.setDate(cursor.getDate() + offset.amount * 7);
    return cursor;
  }
  let remaining = Math.abs(offset.amount);
  const step = offset.amount > 0 ? 1 : -1;
  while (remaining > 0) {
    cursor.setDate(cursor.getDate() + step);
    const dow = cursor.getDay();
    if (dow !== 0 && dow !== 6) remaining -= 1;
  }
  return cursor;
}

function pad2(n: number): string {
  return String(n).padStart(2, '0');
}

function formatDate(date: Date, pattern: string): string {
  const year = date.getFullYear();
  const month = date.getMonth(); // 0-11
  const day = date.getDate();
  const dow = date.getDay(); // 0-6
  const hour24 = date.getHours();
  const hour12 = hour24 % 12 === 0 ? 12 : hour24 % 12;
  const minute = date.getMinutes();
  const second = date.getSeconds();

  const tokens: Array<[string, string]> = [
    ['YYYY', String(year).padStart(4, '0')],
    ['YY', pad2(year % 100)],
    ['MMMM', MONTH_FULL[month]],
    ['MMM', MONTH_SHORT[month]],
    ['MM', pad2(month + 1)],
    ['M', String(month + 1)],
    ['dddd', DAY_FULL[dow]],
    ['ddd', DAY_SHORT[dow]],
    ['DD', pad2(day)],
    ['D', String(day)],
    ['HH', pad2(hour24)],
    ['H', String(hour24)],
    ['hh', pad2(hour12)],
    ['h', String(hour12)],
    ['mm', pad2(minute)],
    ['ss', pad2(second)],
    ['A', hour24 >= 12 ? 'PM' : 'AM'],
    ['a', hour24 >= 12 ? 'pm' : 'am'],
  ];

  let out = '';
  let i = 0;
  while (i < pattern.length) {
    let matched = false;
    for (const [tok, rep] of tokens) {
      if (pattern.startsWith(tok, i)) {
        out += rep;
        i += tok.length;
        matched = true;
        break;
      }
    }
    if (!matched) {
      out += pattern[i];
      i += 1;
    }
  }
  return out;
}

export function resolveSystemToken(token: SystemTokenKind, context: PlaceholderContext): string {
  switch (token.kind) {
    case 'clipboard':
      return context.clipboardText;
    case 'activeApp':
      return context.activeAppName;
    case 'date': {
      const adjusted = applyDateOffset(token.offset, context.now);
      return formatDate(adjusted, token.format ?? 'YYYY-MM-DD');
    }
    case 'time':
      return formatDate(context.now, token.format ?? 'HH:mm');
    case 'datetime':
      return formatDate(context.now, 'YYYY-MM-DD HH:mm');
  }
}

function evaluateNestedSystemTokensOnly(raw: string, context: PlaceholderContext): string {
  if (!raw.includes('{{')) return raw;
  let out = '';
  let i = 0;
  while (i < raw.length) {
    if (raw[i] === '{' && raw[i + 1] === '{') {
      const span = scanTagSpan(raw, i);
      if (span) {
        const sys = parseSystemTokenKind(span.inner.trim());
        if (sys) {
          out += resolveSystemToken(sys, context);
          i = span.endIndex;
          continue;
        }
      }
    }
    out += raw[i];
    i += 1;
  }
  return out;
}

function evaluateControlDefault(control: PlaceholderControlKind, context: PlaceholderContext): string {
  switch (control.kind) {
    case 'text':
    case 'multiline':
      return evaluateNestedSystemTokensOnly(control.defaultValueRaw, context);
    case 'select':
      return control.defaultOption;
    case 'toggle':
      return control.defaultOn ? 'true' : 'false';
  }
}

export function computeInitialPlaceholderValues(
  doc: PlaceholderDocument,
  context: PlaceholderContext,
  opts?: {
    activePresetValues?: Record<string, string> | null;
    lastUsedValues?: Record<string, string> | null;
    useLastUsed?: boolean;
  }
): Record<string, string> {
  const presetLower: Record<string, string> = {};
  if (opts?.activePresetValues) {
    for (const [k, v] of Object.entries(opts.activePresetValues)) {
      presetLower[k.trim().toLowerCase()] = v;
    }
  }
  const lastLower: Record<string, string> = {};
  if (opts?.useLastUsed && opts?.lastUsedValues) {
    for (const [k, v] of Object.entries(opts.lastUsedValues)) {
      lastLower[k.trim().toLowerCase()] = v;
    }
  }

  const out: Record<string, string> = {};
  for (const field of doc.fields) {
    if (field.canonicalKey in presetLower) {
      out[field.canonicalKey] = presetLower[field.canonicalKey];
    } else if (field.canonicalKey in lastLower) {
      out[field.canonicalKey] = lastLower[field.canonicalKey];
    } else {
      out[field.canonicalKey] = evaluateControlDefault(field.control, context);
    }
  }
  return out;
}

export function renderPlaceholders(
  doc: PlaceholderDocument,
  values: Readonly<Record<string, string>>,
  context: PlaceholderContext
): string {
  const dialect = context.shellDialect ?? 'posix';
  const normalized: Record<string, string> = {};
  for (const [k, v] of Object.entries(values)) {
    normalized[k.trim().toLowerCase()] = v;
  }

  let out = '';
  for (const piece of doc.pieces) {
    if (piece.kind === 'literal') {
      out += piece.text;
    } else if (piece.kind === 'system') {
      out += applyTransform(resolveSystemToken(piece.spec.token, context), piece.spec.transform, dialect);
    } else {
      const spec = piece.spec;
      const rawVal =
        spec.canonicalKey in normalized
          ? normalized[spec.canonicalKey]
          : evaluateControlDefault(spec.control, context);
      const finalVal =
        spec.control.kind === 'toggle'
          ? parseToggleBool(rawVal)
            ? spec.control.clauseText
            : ''
          : rawVal;
      out += applyTransform(finalVal, spec.transform, dialect);
    }
  }
  return out;
}

// Pure, DOM-free AI helper utilities shared across Windows Main, Renderer, and Vitest suites.

import { AIChatPayload, canonicalizeAIProviderId } from './types';

const SAFE_MODEL_ID_RE = /^[A-Za-z0-9._:/-]{1,80}$/;
const SAFE_CLI_ARG_RE = /^[A-Za-z0-9._:=+/@\\-]{1,120}$/;

export function buildSafeQuickChatCommand(
  payload: AIChatPayload | null,
  customAgents: ReadonlyArray<{ id: string; executable: string; interactiveArgs?: string[] }>
): string {
  const providerId = canonicalizeAIProviderId(payload?.providerId ?? 'agent:claude-code');
  const rawModel = (payload?.modelId ?? '').trim();
  const safeModel = rawModel && rawModel !== 'default' && SAFE_MODEL_ID_RE.test(rawModel) ? rawModel : '';

  if (providerId === 'agent:codex') {
    return safeModel ? `codex -m ${safeModel}` : 'codex';
  }
  if (providerId === 'agent:gemini') {
    return safeModel ? `gemini -m ${safeModel}` : 'gemini';
  }
  if (providerId === 'agent:grok') {
    return safeModel ? `grok --model ${safeModel}` : 'grok';
  }
  if (providerId.startsWith('agent:custom:')) {
    const customId = providerId.slice('agent:custom:'.length);
    const custom = customAgents.find((c) => c.id === customId);
    const exe = custom?.executable?.trim() ?? '';
    if (exe && /^[A-Za-z0-9._:\\/-]{1,120}$/.test(exe)) {
      const base = exe.includes(' ') ? `"${exe}"` : exe;
      const safeArgs = (custom?.interactiveArgs ?? [])
        .map((a) => a.trim())
        .filter((a) => a.length > 0 && SAFE_CLI_ARG_RE.test(a));
      return safeArgs.length > 0 ? `${base} ${safeArgs.join(' ')}` : base;
    }
  }
  return safeModel ? `claude --model ${safeModel}` : 'claude';
}

export function expandHomeDirectory(rawDir: string | undefined, homeDir: string, fallbackDir: string): string {
  const trimmed = (rawDir ?? '').trim();
  if (!trimmed) return fallbackDir;
  if (trimmed === '~') return homeDir || fallbackDir;
  if (trimmed.startsWith('~/') || trimmed.startsWith('~\\')) {
    return `${homeDir}${trimmed.slice(1)}`;
  }
  return trimmed;
}

/** Pure helper mirroring macOS `AIOutputCanvasActions.extractChecklistItems` for 1-click AI -> Checklist cards. */
export function extractChecklistItemsFromMarkdown(markdown: string): Array<{ text: string; isChecked: boolean }> {
  const lines = markdown.replace(/\r\n/g, '\n').split('\n');
  const items: Array<{ text: string; isChecked: boolean }> = [];
  let inFence = false;
  for (const raw of lines) {
    const trimmed = raw.trim();
    if (trimmed.startsWith('```')) {
      inFence = !inFence;
      continue;
    }
    if (inFence || !trimmed) continue;
    const checkboxMatch = trimmed.match(/^[-*•]\s+\[([ xX])\]\s+(.+)$/);
    if (checkboxMatch) {
      items.push({
        text: checkboxMatch[2].replace(/\*\*/g, '').trim(),
        isChecked: checkboxMatch[1].toLowerCase() === 'x',
      });
      continue;
    }
    const bulletMatch = trimmed.match(/^(?:[-*•]|\d+[.)])\s+(.+)$/);
    if (bulletMatch) {
      const cleaned = bulletMatch[1].replace(/\*\*/g, '').trim();
      if (cleaned) items.push({ text: cleaned, isChecked: false });
    }
  }
  if (items.length > 0) return items.slice(0, 30);
  return lines
    .map((l) => l.trim())
    .filter((l) => l.length > 0 && !l.startsWith('#') && !l.startsWith('```'))
    .slice(0, 12)
    .map((text) => ({ text: text.replace(/\*\*/g, ''), isChecked: false }));
}

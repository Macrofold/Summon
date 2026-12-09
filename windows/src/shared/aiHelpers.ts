// Pure, DOM-free AI helper utilities, Git diff parsers, slash/at-mention matchers, and starter prompts
// shared across Windows Main, Renderer, and Vitest suites.

import {
  AIChatPayload,
  AIReasoningEffort,
  AITaskPayload,
  AITaskPermissionMode,
  Card,
  canonicalizeAIProviderId,
} from './types';
import { defaultPayloadForCardType } from './cardBehaviorRegistry';

const SAFE_MODEL_ID_RE = /^[A-Za-z0-9._:/-]{1,80}$/;
const SAFE_CLI_ARG_RE = /^[A-Za-z0-9._:=+/@\\-]{1,120}$/;

export const AI_PERMISSION_MODE_LABELS: Readonly<Record<AITaskPermissionMode, string>> = {
  interactive: 'Ask Before Actions',
  auto_edit: 'Auto-Approve Edits',
  auto: 'Auto (Safe Actions)',
  plan: 'Plan Only (Read-Only)',
  autonomous_in_worktree: 'Full Auto / Bypass',
};

export interface AIProviderCapability {
  isCLIAgent: boolean;
  supportsTerminalChat: boolean;
  supportsPermissionMode: boolean;
  supportedPermissionModes: readonly AITaskPermissionMode[];
  supportsReasoningEffort: boolean;
  supportedEffortLevels: readonly AIReasoningEffort[];
  supportsWorkingDirectory: boolean;
}

export function supportsAnthropicThinking(modelId: string): boolean {
  const low = modelId.toLowerCase();
  return !(
    low.includes('haiku-3') ||
    low.includes('3-haiku') ||
    low.includes('3-5-haiku') ||
    low.includes('3.5-haiku')
  );
}

export function supportsGeminiThinking(modelId: string): boolean {
  const low = modelId.toLowerCase();
  return low.includes('2.5') || low.includes('gemini-3') || low.includes('thinking');
}

export function supportsOpenAIReasoningEffort(providerId: string, modelId: string): boolean {
  const canonical = canonicalizeAIProviderId(providerId);
  const low = modelId.toLowerCase();
  if (canonical === 'byok:openai') {
    return low.includes('o1') || low.includes('o3') || low.includes('o4') || low.includes('gpt-5');
  }
  if (canonical === 'byok:grok') {
    return low.includes('mini');
  }
  if (canonical === 'byok:openrouter') {
    return (
      low.includes('o3') ||
      low.includes('o4') ||
      low.includes('gpt-5') ||
      low.includes('r1') ||
      low.includes('thinking')
    );
  }
  return false;
}

export function resolveOpenAIReasoningEffort(
  providerId: string,
  modelId: string,
  effort: AIReasoningEffort | undefined
): 'low' | 'medium' | 'high' | undefined {
  if (!effort || effort === 'default') return undefined;
  if (!supportsOpenAIReasoningEffort(providerId, modelId)) return undefined;
  if (modelId.toLowerCase().includes('grok-3-mini')) {
    return effort === 'low' ? 'low' : 'high';
  }
  return effort === 'max' ? 'high' : effort;
}

export function getAIProviderCapability(providerId: string, modelId = ''): AIProviderCapability {
  const canonical = canonicalizeAIProviderId(providerId);
  const isCLIAgent = canonical.startsWith('agent:');
  const lowerModel = modelId.toLowerCase();

  let supportedPermissionModes: readonly AITaskPermissionMode[] = [];
  if (canonical === 'agent:claude-code') {
    supportedPermissionModes = ['interactive', 'auto_edit', 'auto', 'plan', 'autonomous_in_worktree'];
  } else if (canonical === 'agent:codex') {
    supportedPermissionModes = ['interactive', 'auto_edit', 'auto', 'autonomous_in_worktree'];
  } else if (canonical === 'agent:gemini') {
    supportedPermissionModes = ['interactive', 'auto_edit', 'plan', 'autonomous_in_worktree'];
  } else if (canonical === 'agent:grok') {
    supportedPermissionModes = ['interactive', 'auto_edit', 'auto', 'plan', 'autonomous_in_worktree'];
  } else if (canonical.startsWith('agent:custom:')) {
    supportedPermissionModes = [];
  }

  let supportedEffortLevels: readonly AIReasoningEffort[] = [];
  if (canonical === 'agent:claude-code') {
    supportedEffortLevels = ['default', 'low', 'medium', 'high', 'max'];
  } else if (canonical === 'agent:codex' || canonical === 'agent:grok') {
    supportedEffortLevels = ['default', 'low', 'medium', 'high'];
  } else if (canonical === 'byok:anthropic') {
    supportedEffortLevels = supportsAnthropicThinking(lowerModel) ? ['default', 'low', 'medium', 'high', 'max'] : [];
  } else if (canonical === 'byok:gemini') {
    supportedEffortLevels = supportsGeminiThinking(lowerModel) ? ['default', 'low', 'medium', 'high', 'max'] : [];
  } else if (canonical === 'byok:grok') {
    supportedEffortLevels = supportsOpenAIReasoningEffort(canonical, lowerModel) ? ['default', 'low', 'high'] : [];
  } else if (canonical === 'byok:openai' || canonical === 'byok:openrouter') {
    supportedEffortLevels = supportsOpenAIReasoningEffort(canonical, lowerModel)
      ? ['default', 'low', 'medium', 'high']
      : [];
  }

  return {
    isCLIAgent,
    supportsTerminalChat: isCLIAgent,
    supportsPermissionMode: supportedPermissionModes.length > 0,
    supportedPermissionModes,
    supportsReasoningEffort: supportedEffortLevels.length > 0,
    supportedEffortLevels,
    supportsWorkingDirectory: isCLIAgent,
  };
}

/**
 * Clamps permission mode and reasoning effort to values supported by the target provider+model
 * (failing safe on provider switches — e.g. Gemini never escalates `auto` to `yolo`).
 */
export function clampAIOptionsForProvider(
  providerId: string,
  modelId: string,
  permissionMode: AITaskPermissionMode,
  reasoningEffort: AIReasoningEffort = 'default'
): { permissionMode: AITaskPermissionMode; reasoningEffort: AIReasoningEffort } {
  const cap = getAIProviderCapability(providerId, modelId);

  let nextPermission: AITaskPermissionMode = 'interactive';
  if (cap.supportedPermissionModes.length > 0) {
    if (cap.supportedPermissionModes.includes(permissionMode)) {
      nextPermission = permissionMode;
    } else if (permissionMode === 'auto' && cap.supportedPermissionModes.includes('auto_edit')) {
      nextPermission = 'auto_edit';
    } else {
      nextPermission = cap.supportedPermissionModes[0];
    }
  }

  let nextEffort: AIReasoningEffort = 'default';
  if (cap.supportedEffortLevels.length > 0) {
    if (cap.supportedEffortLevels.includes(reasoningEffort)) {
      nextEffort = reasoningEffort;
    } else if (reasoningEffort === 'max' && cap.supportedEffortLevels.includes('high')) {
      nextEffort = 'high';
    } else if (reasoningEffort === 'medium' && cap.supportedEffortLevels.includes('high')) {
      nextEffort = 'high';
    } else {
      nextEffort = 'default';
    }
  }

  return { permissionMode: nextPermission, reasoningEffort: nextEffort };
}

/** Canonical human-readable provider label reused across cards, pinned windows, and pickers. */
export function formatWindowsAIProviderName(
  providerId: string,
  customAgents?: ReadonlyArray<{ id: string; name: string }>
): string {
  const canonical = canonicalizeAIProviderId(providerId);
  switch (canonical) {
    case 'agent:claude-code':
      return 'Claude Code';
    case 'agent:codex':
      return 'OpenAI Codex';
    case 'agent:gemini':
      return 'Gemini CLI';
    case 'agent:grok':
      return 'Grok CLI';
    case 'byok:anthropic':
      return 'Claude';
    case 'byok:openai':
      return 'OpenAI';
    case 'byok:gemini':
      return 'Gemini';
    case 'byok:grok':
      return 'Grok';
    case 'byok:openrouter':
      return 'OpenRouter';
    case 'ollama:local':
      return 'Ollama';
    case 'apple:foundation':
      return 'Apple AI';
    default:
      if (canonical.startsWith('agent:custom:')) {
        const customId = canonical.slice('agent:custom:'.length);
        return customAgents?.find((a) => a.id === customId)?.name || 'Custom CLI';
      }
      return canonical || 'AI';
  }
}

/**
 * Unifies `ai_task` and `ai_chat` card payloads into one consistent `AITaskPayload` execution shape
 * mirroring macOS `AIChatPayload.asUnifiedTaskPayload()`.
 */
export function unifiedAITaskPayload(card: Card): AITaskPayload {
  const defaults = defaultPayloadForCardType('ai_task') as AITaskPayload;
  if (card.cardType === 'ai_chat') {
    const chat = (card.typePayload as AIChatPayload | null) ?? null;
    return {
      ...defaults,
      providerId: canonicalizeAIProviderId(chat?.providerId ?? defaults.providerId),
      modelId: chat?.modelId ?? defaults.modelId,
      promptSegments: chat?.initialPrompt ? [{ type: 'text', text: chat.initialPrompt }] : [],
      systemInstructions: chat?.systemInstructions ?? '',
      workingDirectory: chat?.workingDirectory ?? '',
      worktreeMode: chat?.worktreeMode === 'isolated_worktree' ? 'isolated_worktree' : 'direct',
      baseBranch: chat?.baseBranch ?? '',
      copyUntrackedEnv: Boolean(chat?.copyUntrackedEnv),
      permissionMode: chat?.permissionMode ?? 'interactive',
      reasoningEffort: chat?.reasoningEffort ?? 'default',
      deliveryMode: 'open_window_live',
      notifyMode: chat?.notifyOnIdlePrompt === false ? 'off' : 'finished_or_input',
      expandedFrame: chat?.expandedFrame ?? null,
    };
  }
  const raw = (card.typePayload as AITaskPayload | null) ?? defaults;
  return {
    ...defaults,
    ...raw,
    providerId: canonicalizeAIProviderId(raw.providerId),
    reasoningEffort: raw.reasoningEffort ?? 'default',
  };
}

export function validateAIBaseURL(
  raw: string,
  allowInsecureRemote = false
): { ok: true; url: string } | { ok: false; error: string } {
  const trimmed = raw.trim();
  if (!trimmed) {
    return { ok: false, error: 'Enter a base URL (e.g. https://openrouter.ai/api/v1).' };
  }
  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') {
      return { ok: false, error: 'URL must start with http:// or https://.' };
    }
    const host = parsed.hostname.toLowerCase();
    const isLoopback = host === 'localhost' || host === '127.0.0.1' || host === '::1' || host === '[::1]';
    if (parsed.protocol === 'http:' && !isLoopback && !allowInsecureRemote) {
      return {
        ok: false,
        error: 'Remote API endpoints must use https:// (http:// is allowed only for localhost/127.0.0.1).',
      };
    }
    return { ok: true, url: trimmed.replace(/\/+$/, '') };
  } catch {
    return { ok: false, error: 'Enter a valid http:// or https:// URL with a hostname.' };
  }
}

export function buildSafeQuickChatCommand(
  payload: AIChatPayload | null,
  customAgents: ReadonlyArray<{ id: string; executable: string; interactiveArgs?: string[] }>
): string {
  const providerId = canonicalizeAIProviderId(payload?.providerId ?? 'agent:claude-code');
  const rawModel = (payload?.modelId ?? '').trim();
  const safeModel = rawModel && rawModel !== 'default' && SAFE_MODEL_ID_RE.test(rawModel) ? rawModel : '';
  const perm = payload?.permissionMode ?? 'interactive';

  if (providerId === 'agent:codex') {
    const parts = ['codex'];
    if (safeModel) parts.push('-m', safeModel);
    if (perm === 'auto_edit') parts.push('--sandbox', 'workspace-write');
    else if (perm === 'auto') parts.push('--approve-for-me');
    else if (perm === 'autonomous_in_worktree') parts.push('--dangerously-bypass-approvals-and-sandbox');
    return parts.join(' ');
  }
  if (providerId === 'agent:gemini') {
    const parts = ['gemini'];
    if (safeModel) parts.push('-m', safeModel);
    if (perm === 'auto_edit' || perm === 'auto') parts.push('--approval-mode', 'auto_edit');
    else if (perm === 'plan') parts.push('--approval-mode', 'plan');
    else if (perm === 'autonomous_in_worktree') parts.push('--approval-mode', 'yolo');
    return parts.join(' ');
  }
  if (providerId === 'agent:grok') {
    const parts = ['grok'];
    if (safeModel) parts.push('-m', safeModel);
    if (perm === 'auto_edit') parts.push('--permission-mode', 'acceptEdits');
    else if (perm === 'auto') parts.push('--permission-mode', 'auto');
    else if (perm === 'plan') parts.push('--permission-mode', 'plan');
    else if (perm === 'autonomous_in_worktree') parts.push('--permission-mode', 'bypassPermissions');
    return parts.join(' ');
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
  const claudeParts = ['claude'];
  if (safeModel) claudeParts.push('--model', safeModel);
  if (perm === 'auto_edit') claudeParts.push('--permission-mode', 'acceptEdits');
  else if (perm === 'plan') claudeParts.push('--permission-mode', 'plan');
  else if (perm === 'auto') claudeParts.push('--permission-mode', 'auto');
  else if (perm === 'autonomous_in_worktree') claudeParts.push('--permission-mode', 'bypassPermissions');
  return claudeParts.join(' ');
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

/** Fast O(N) token estimate matching Summon's ~4 chars/token heuristic for live composer pill display. */
export function estimateTokens(text: string): number {
  const trimmed = text.trim();
  if (!trimmed) return 0;
  return Math.max(1, Math.ceil(trimmed.length / 4));
}

export function suggestedCardTitleFromMarkdown(markdown: string, fallback: string): string {
  for (const raw of markdown.replace(/\r\n/g, '\n').split('\n')) {
    const trimmed = raw.trim();
    if (!trimmed || trimmed.startsWith('```')) continue;
    const cleaned = trimmed
      .replace(/^#{1,6}\s+/, '')
      .replace(/^[-*•]\s+(?:\[[ xX]\]\s+)?/, '')
      .replace(/^\d+[.)]\s+/, '')
      .replace(/\*\*/g, '')
      .replace(/`/g, '')
      .trim();
    if (cleaned) return cleaned.slice(0, 48);
  }
  return fallback;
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

// MARK: - Built-In Slash Commands & Autocomplete Matchers (Summon AI Parity)

export interface BuiltInSlashCommand {
  name: string;
  description: string;
  source: 'built_in' | 'project' | 'global' | 'session';
  promptBody?: string | null;
}

export const BUILT_IN_AI_SLASH_COMMANDS: readonly BuiltInSlashCommand[] = [
  { name: 'diff', description: 'Open the Changes diff sheet for the working Git repo', source: 'built_in' },
  { name: 'clipboard', description: 'Attach current clipboard text or screenshot to this prompt', source: 'built_in' },
  {
    name: 'checklist',
    description: 'Turn your request or attached context into a clean action checklist',
    source: 'built_in',
    promptBody:
      'Turn the following request or context into a concise, ordered Markdown checklist (`- [ ] ...`) of concrete next steps:',
  },
  {
    name: 'summarize',
    description: 'Distill notes, diffs, or clipboard text into crisp executive bullets',
    source: 'built_in',
    promptBody: 'Summarize the key points, decisions, and open risks below in 5 concise bullet points:',
  },
  {
    name: 'snippet',
    description: 'Draft a reusable Summon Snippet template with {{placeholders}}',
    source: 'built_in',
    promptBody:
      'Draft a clean, reusable text template using `{{variable_name}}` merge tags where the user should fill in specifics:',
  },
  {
    name: 'review',
    description: 'Review current changes for bugs, security risks, and edge cases',
    source: 'built_in',
    promptBody:
      'Review the current changes carefully for correctness bugs, edge cases, performance issues, and missing tests:',
  },
  {
    name: 'plan',
    description: 'Propose a step-by-step plan before making any edits',
    source: 'built_in',
    promptBody: 'Outline a clear, minimal implementation plan and list any open tradeoffs before writing code:',
  },
  { name: 'clear', description: 'Clear the current conversation thread and start fresh', source: 'built_in' },
] as const;

export function extractActiveSlashQuery(draft: string): string | null {
  const trimmedStart = draft.trimStart();
  if (!trimmedStart.startsWith('/')) return null;
  if (/\s/.test(trimmedStart)) return null;
  return trimmedStart.slice(1).toLowerCase();
}

export function extractActiveAtQuery(draft: string): string | null {
  const match = draft.match(/(?:^|\s)@([^\s@]{0,64})$/);
  return match ? match[1] : null;
}

export function filterWorkspaceFiles(files: readonly string[], query: string, limit = 16): string[] {
  const q = query.trim().toLowerCase();
  if (!q) return files.slice(0, limit);
  const scored: Array<{ file: string; score: number }> = [];
  for (const file of files) {
    const lower = file.toLowerCase();
    const base = lower.split(/[\\/]/).pop() ?? lower;
    if (base.startsWith(q)) {
      scored.push({ file, score: 0 });
    } else if (base.includes(q)) {
      scored.push({ file, score: 1 });
    } else if (lower.includes(q)) {
      scored.push({ file, score: 2 });
    }
  }
  scored.sort((a, b) => (a.score !== b.score ? a.score - b.score : a.file.length - b.file.length));
  return scored.slice(0, limit).map((s) => s.file);
}

// MARK: - Role-Aware Starter Prompts (Builders + All Website Roles)

export interface AIStarterPrompt {
  title: string;
  prompt: string;
}

export function starterPromptsForProfile(profileName: string, isGitRepo: boolean): AIStarterPrompt[] {
  const lower = profileName.toLowerCase();

  if (lower.includes('tabletop') || lower.includes('gm') || lower.includes('game')) {
    return [
      { title: 'Improvise NPC', prompt: 'Create a memorable NPC with a secret motive, distinct voice cue, and two hooks the party can pull right now.' },
      { title: 'Scene sensory beat', prompt: 'Write a 3-sentence atmospheric read-aloud opening for the next room with sight, sound, and one interactive detail.' },
      { title: 'Balance encounter', prompt: 'Suggest two dynamic twists to escalate this encounter without turning it into a slog.' },
    ];
  }
  if (lower.includes('market') || lower.includes('growth') || lower.includes('launch')) {
    return [
      { title: 'Sharpen headline', prompt: 'Rewrite this launch copy into 5 crisp value-first headlines and a 2-sentence subhead with zero hype.' },
      { title: 'Channel angles', prompt: 'Turn this announcement into tailored hooks for X, LinkedIn, and a short founder changelog note.' },
      { title: 'Objection audit', prompt: 'List the top 4 buyer objections to this offer and draft a direct, honest one-line answer for each.' },
    ];
  }
  if (lower.includes('design') || lower.includes('ux') || lower.includes('ui')) {
    return [
      { title: 'Critique hierarchy', prompt: 'Critique this screen flow for visual hierarchy, confusing defaults, and keyboard/accessibility gaps.' },
      { title: 'Microcopy pass', prompt: 'Tighten these UI labels, empty states, and error messages so every line is clear and actionable.' },
      { title: 'Edge-state matrix', prompt: 'Generate a concise checklist of loading, empty, error, dark-mode, and narrow-width states to verify.' },
    ];
  }
  if (lower.includes('sales') || lower.includes('seller') || lower.includes('deal')) {
    return [
      { title: 'Follow-up email', prompt: 'Draft a crisp 4-sentence follow-up summarizing next steps, owners, and one clear question.' },
      { title: 'Discovery prep', prompt: 'Give me 5 sharp discovery questions tailored to uncover urgency, workflow pain, and decision criteria.' },
      { title: 'Handle pushback', prompt: 'Help me respond calmly and concretely to this prospect objection without sounding scripted.' },
    ];
  }
  if (lower.includes('writ') || lower.includes('content') || lower.includes('note')) {
    return [
      { title: 'Tighten draft', prompt: 'Cut 25% of the word count while preserving my exact voice, examples, and pacing.' },
      { title: 'Outline structure', prompt: 'Propose 3 alternative narrative structures for this draft and explain why each works.' },
      { title: 'Steelman critique', prompt: 'Point out the weakest argument or unclear transition in this piece and suggest a sharper fix.' },
    ];
  }
  if (lower.includes('lead') || lower.includes('exec') || lower.includes('manage')) {
    return [
      { title: 'Decision memo', prompt: 'Turn these notes into a 1-page decision brief: context, options, tradeoffs, and clear recommendation.' },
      { title: '1:1 prep', prompt: 'Suggest 4 high-signal coaching questions and follow-up actions from these recent project notes.' },
      { title: 'Status distillation', prompt: 'Summarize wins, blockers, and decisions needed in a 5-bullet weekly update.' },
    ];
  }
  if (lower.includes('life') || lower.includes('personal') || lower.includes('home')) {
    return [
      { title: 'Plan my day', prompt: 'Turn my brain dump into a realistic top-3 priority list with time blocks and quick wins.' },
      { title: 'Turn into checklist', prompt: 'Break this upcoming task or trip into a practical, grouped checklist I can tick off.' },
      { title: 'Draft reply', prompt: 'Draft a warm, concise reply to the message I just copied.' },
    ];
  }
  if (isGitRepo || lower.includes('code') || lower.includes('dev') || lower.includes('build') || lower.includes('cockpit')) {
    return [
      { title: 'Review current diff', prompt: 'Inspect my current working-tree diff for bugs, edge cases, regressions, and missing tests.' },
      { title: 'Draft commit & PR', prompt: 'Read the current changes and draft a crisp commit message plus a concise PR summary and test plan.' },
      { title: 'Trace & fix bug', prompt: 'Help me isolate the root cause, verify assumptions against the codebase, and propose the smallest clean fix.' },
    ];
  }
  return [
    { title: 'Summarize clipboard', prompt: 'Summarize the key takeaways and action items from the text I attach.' },
    { title: 'Turn into checklist', prompt: 'Convert these notes into a clear, prioritized action checklist.' },
    { title: 'Draft reusable snippet', prompt: 'Turn this workflow into a reusable Summon template with {{placeholders}}.' },
  ];
}

// MARK: - Pure Git Diff Parsers & Line Annotator (Line-Annotated Diff Review Sheet)

export interface ParsedPorcelainEntry {
  path: string;
  statusCode: string;
  isUntracked: boolean;
}

export function parsePorcelainStatus(output: string): ParsedPorcelainEntry[] {
  const entries: ParsedPorcelainEntry[] = [];
  for (const rawLine of output.replace(/\r\n/g, '\n').split('\n')) {
    if (rawLine.length < 4) continue;
    const x = rawLine[0];
    const y = rawLine[1];
    let filePath = rawLine.slice(3).trim();
    if (!filePath) continue;
    if (filePath.includes(' -> ')) {
      filePath = filePath.split(' -> ').pop()?.trim() ?? filePath;
    }
    if (filePath.startsWith('"') && filePath.endsWith('"')) {
      filePath = filePath.slice(1, -1);
    }
    const isUntracked = x === '?' && y === '?';
    let statusCode = 'M';
    if (isUntracked) statusCode = '?';
    else if (x === 'R' || y === 'R') statusCode = 'R';
    else if (x === 'A' || y === 'A') statusCode = 'A';
    else if (x === 'D' || y === 'D') statusCode = 'D';
    entries.push({ path: filePath, statusCode, isUntracked });
  }
  return entries;
}

export function parseNumstat(output: string): Record<string, { additions: number; deletions: number }> {
  const map: Record<string, { additions: number; deletions: number }> = {};
  for (const rawLine of output.replace(/\r\n/g, '\n').split('\n')) {
    if (!rawLine.trim()) continue;
    const parts = rawLine.split('\t');
    if (parts.length < 3) continue;
    const adds = Number.parseInt(parts[0], 10);
    const dels = Number.parseInt(parts[1], 10);
    const rawPath = parts.slice(2).join('\t').trim();
    const cleanedPath = rawPath.includes(' => ')
      ? rawPath.replace(/\{[^}]*=>\s*([^}]*)\}/g, '$1').replace(/^.*=>\s*/, '').trim()
      : rawPath;
    if (!cleanedPath) continue;
    map[cleanedPath] = {
      additions: Number.isFinite(adds) ? adds : 0,
      deletions: Number.isFinite(dels) ? dels : 0,
    };
  }
  return map;
}

export function splitUnifiedDiffByFile(rawDiff: string): Record<string, string> {
  const map: Record<string, string> = {};
  const lines = rawDiff.replace(/\r\n/g, '\n').split('\n');
  let currentPath: string | null = null;
  let buf: string[] = [];

  const flush = () => {
    if (currentPath && buf.length > 0) {
      map[currentPath] = buf.join('\n');
    }
    buf = [];
  };

  for (const line of lines) {
    if (line.startsWith('diff --git ')) {
      flush();
      const match = line.match(/^diff --git a\/.+ b\/(.+)$/);
      currentPath = match ? match[1].trim() : null;
      buf = [line];
    } else if (currentPath) {
      buf.push(line);
    }
  }
  flush();
  return map;
}

export interface AIGitAnnotatedDiffLine {
  id: number;
  text: string;
  oldLineNumber: number | null;
  newLineNumber: number | null;
  isAddition: boolean;
  isDeletion: boolean;
  isHunkHeader: boolean;
  isMetaHeader: boolean;
}

const HUNK_HEADER_RE = /^@@\s+-(\d+)(?:,\d+)?\s+\+(\d+)(?:,\d+)?\s+@@/;

export function annotateDiffLines(diffText: string, maxLines = 600): AIGitAnnotatedDiffLine[] {
  const rawLines = diffText.replace(/\r\n/g, '\n').split('\n').slice(0, maxLines);
  const out: AIGitAnnotatedDiffLine[] = [];
  let oldLine: number | null = null;
  let newLine: number | null = null;

  for (let i = 0; i < rawLines.length; i++) {
    const line = rawLines[i];
    if (line.startsWith('@@')) {
      const m = line.match(HUNK_HEADER_RE);
      if (m) {
        oldLine = Number.parseInt(m[1], 10);
        newLine = Number.parseInt(m[2], 10);
      }
      out.push({
        id: i,
        text: line,
        oldLineNumber: null,
        newLineNumber: null,
        isAddition: false,
        isDeletion: false,
        isHunkHeader: true,
        isMetaHeader: false,
      });
      continue;
    }
    if (
      line.startsWith('diff --git') ||
      line.startsWith('index ') ||
      line.startsWith('--- ') ||
      line.startsWith('+++ ')
    ) {
      oldLine = null;
      newLine = null;
      out.push({
        id: i,
        text: line,
        oldLineNumber: null,
        newLineNumber: null,
        isAddition: false,
        isDeletion: false,
        isHunkHeader: false,
        isMetaHeader: true,
      });
      continue;
    }
    if (line.startsWith('+')) {
      out.push({
        id: i,
        text: line,
        oldLineNumber: null,
        newLineNumber: newLine,
        isAddition: true,
        isDeletion: false,
        isHunkHeader: false,
        isMetaHeader: false,
      });
      if (newLine !== null) newLine += 1;
      continue;
    }
    if (line.startsWith('-')) {
      out.push({
        id: i,
        text: line,
        oldLineNumber: oldLine,
        newLineNumber: null,
        isAddition: false,
        isDeletion: true,
        isHunkHeader: false,
        isMetaHeader: false,
      });
      if (oldLine !== null) oldLine += 1;
      continue;
    }
    out.push({
      id: i,
      text: line,
      oldLineNumber: oldLine,
      newLineNumber: newLine,
      isAddition: false,
      isDeletion: false,
      isHunkHeader: false,
      isMetaHeader: false,
    });
    if (oldLine !== null) oldLine += 1;
    if (newLine !== null) newLine += 1;
  }
  return out;
}

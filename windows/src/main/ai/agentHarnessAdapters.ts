// Structured CLI Harness Stream Adapters (`EXP07`, `OQ-AI-03`) for Windows & WSL:
// Supports Claude Code bidirectional NDJSON (`control_request` / `control_response`),
// OpenAI Codex JSONL (`codex exec --json` + `resume`), and Custom CLI fallback with full process-tree cleanup.

import { ChildProcess, execFile, spawn } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { AITaskPermissionMode, CustomCLIAgentProfile } from '../../shared/types';
import { translateToWSLPath } from '../../shared/terminalPathNormalizer';
import { DetectedCLIAgent } from './aiAgentRegistry';

export interface PendingApprovalRequest {
  id: string;
  toolName: string;
  details: string;
  /** Original `request.input` echoed back as `updatedInput` when allowing Claude Code control requests. */
  rawInput?: unknown;
}

export type AIStreamEvent =
  | { type: 'session_started'; sessionId: string }
  | { type: 'thinking_delta'; text: string }
  | { type: 'tool_started'; id: string; name: string; summary: string }
  | { type: 'tool_finished'; id: string; outputPreview: string; isError: boolean }
  | { type: 'assistant_delta'; text: string }
  | { type: 'permission_requested'; request: PendingApprovalRequest }
  | { type: 'raw_line'; line: string }
  | { type: 'turn_completed'; finalMarkdown: string }
  | { type: 'turn_failed'; errorMessage: string };

export interface ActiveAITaskHandle {
  sendApprovalResponse(requestId: string, allow: boolean, rawInput?: unknown): void;
  cancel(): void;
  cancelAndWait?(): Promise<void>;
}

export function buildClaudeUserMessageFrame(text: string): string {
  return (
    JSON.stringify({
      type: 'user',
      message: { role: 'user', content: [{ type: 'text', text }] },
    }) + '\n'
  );
}

export function buildClaudeControlResponseFrame(
  requestId: string,
  allow: boolean,
  updatedInput?: unknown,
  message?: string,
): string {
  const innerResponse: Record<string, unknown> = allow
    ? {
        behavior: 'allow',
        updatedInput: updatedInput !== undefined && updatedInput !== null ? updatedInput : {},
      }
    : {
        behavior: 'deny',
        message: message || 'Denied by user in Summon',
      };
  return (
    JSON.stringify({
      type: 'control_response',
      response: { subtype: 'success', request_id: requestId, response: innerResponse },
    }) + '\n'
  );
}

/**
 * Resolves an npm-generated Windows `.cmd` shim (e.g. `claude.cmd`, `codex.cmd`, `gemini.cmd`)
 * directly to `[node.exe, <cli-entry.js>]` so we can spawn with `shell: false` (full 32 KB `CreateProcessW`
 * arguments, preserved multiline prompts, and zero `cmd.exe` metacharacter mangling).
 */
export function resolveNpmCmdShimToNode(
  cmdFilePath: string,
  readFileSyncImpl: (filePath: string, enc: BufferEncoding) => string = (p, e) => fs.readFileSync(p, e),
  existsSyncImpl: (filePath: string) => boolean = (p) => fs.existsSync(p),
): { executable: string; prefixArgs: string[] } | null {
  if (!/\.cmd$/i.test(cmdFilePath)) return null;
  let content: string;
  try {
    content = readFileSyncImpl(cmdFilePath, 'utf8');
  } catch {
    return null;
  }
  const shimDir = path.dirname(cmdFilePath);
  // Standard npm/pnpm/yarn `.cmd` shims invoke `"%_prog%" ... "%dp0%\node_modules\...\cli.js" %*`
  // or `node "%~dp0\node_modules\...\index.js" %*`.
  const jsMatch = content.match(/"(?:%~?dp0%?)\\([^"]+\.(?:[cm]?js))"/i);
  if (!jsMatch) return null;
  const relScript = jsMatch[1].replace(/\\/g, path.sep);
  const resolvedScript = path.resolve(shimDir, relScript);
  if (!existsSyncImpl(resolvedScript)) return null;

  const siblingNode = path.join(shimDir, 'node.exe');
  const nodeExecutable = existsSyncImpl(siblingNode) ? siblingNode : 'node.exe';
  return { executable: nodeExecutable, prefixArgs: [resolvedScript] };
}

function extractClaudeToolResultPreview(content: unknown, isError: boolean): string {
  if (typeof content === 'string') {
    const trimmed = content.trim();
    return trimmed ? trimmed.slice(0, 400) : isError ? 'Tool error' : 'Completed';
  }
  if (Array.isArray(content)) {
    const parts: string[] = [];
    for (const rawItem of content) {
      if (typeof rawItem === 'string') {
        parts.push(rawItem);
      } else if (rawItem && typeof rawItem === 'object') {
        const obj = rawItem as Record<string, unknown>;
        if (typeof obj.text === 'string') parts.push(obj.text);
        else if (typeof obj.content === 'string') parts.push(obj.content);
      }
    }
    const joined = parts.join('\n').trim();
    if (joined) return joined.slice(0, 400);
  }
  return isError ? 'Tool error' : 'Completed';
}

export function parseClaudeCodeNDJSONLine(line: string): AIStreamEvent[] {
  const trimmed = line.trim();
  if (!trimmed) return [];
  let json: Record<string, unknown>;
  try {
    json = JSON.parse(trimmed) as Record<string, unknown>;
  } catch {
    return [];
  }

  const events: AIStreamEvent[] = [];
  if (typeof json.session_id === 'string' && json.session_id) {
    events.push({ type: 'session_started', sessionId: json.session_id });
  }

  const msgType = typeof json.type === 'string' ? json.type : '';
  if (msgType === 'control_request') {
    const reqId = typeof json.request_id === 'string' ? json.request_id : crypto.randomUUID();
    const request = (json.request && typeof json.request === 'object' ? json.request : {}) as Record<string, unknown>;
    const toolName =
      (typeof request.tool_name === 'string' && request.tool_name) ||
      (typeof request.subtype === 'string' && request.subtype) ||
      'Tool';
    const details =
      request.input !== undefined
        ? JSON.stringify(request.input)
        : typeof request.description === 'string'
          ? request.description
          : 'Permission requested';
    events.push({
      type: 'permission_requested',
      request: { id: reqId, toolName, details, rawInput: request.input },
    });
  } else if (msgType === 'assistant') {
    const msg = (json.message && typeof json.message === 'object' ? json.message : {}) as Record<string, unknown>;
    const content = Array.isArray(msg.content) ? msg.content : [];
    for (const rawBlock of content) {
      if (!rawBlock || typeof rawBlock !== 'object') continue;
      const block = rawBlock as Record<string, unknown>;
      if (block.type === 'thinking' && typeof block.thinking === 'string') {
        events.push({ type: 'thinking_delta', text: block.thinking });
      } else if (block.type === 'text' && typeof block.text === 'string') {
        events.push({ type: 'assistant_delta', text: block.text });
      } else if (block.type === 'tool_use') {
        const id = typeof block.id === 'string' ? block.id : crypto.randomUUID();
        const name = typeof block.name === 'string' ? block.name : 'Tool';
        const input = block.input && typeof block.input === 'object' ? (block.input as Record<string, unknown>) : {};
        const summary =
          (typeof input.command === 'string' && input.command.slice(0, 120)) ||
          (typeof input.file_path === 'string' && input.file_path) ||
          (typeof input.path === 'string' && input.path) ||
          JSON.stringify(input).slice(0, 120);
        events.push({ type: 'tool_started', id, name, summary });
      }
    }
  } else if (msgType === 'user') {
    const msg = (json.message && typeof json.message === 'object' ? json.message : {}) as Record<string, unknown>;
    const content = Array.isArray(msg.content) ? msg.content : [];
    for (const rawBlock of content) {
      if (!rawBlock || typeof rawBlock !== 'object') continue;
      const block = rawBlock as Record<string, unknown>;
      if (block.type === 'tool_result') {
        const id = typeof block.tool_use_id === 'string' ? block.tool_use_id : '';
        const isError = Boolean(block.is_error);
        const preview = extractClaudeToolResultPreview(block.content, isError);
        events.push({ type: 'tool_finished', id, outputPreview: preview, isError });
      }
    }
  } else if (msgType === 'result') {
    const isError = Boolean(json.is_error);
    const resultText = typeof json.result === 'string' ? json.result : '';
    if (isError) {
      events.push({ type: 'turn_failed', errorMessage: resultText || 'Claude Code reported an error.' });
    } else {
      events.push({ type: 'turn_completed', finalMarkdown: resultText });
    }
  } else if (msgType === 'stream_event') {
    const ev = (json.event && typeof json.event === 'object' ? json.event : {}) as Record<string, unknown>;
    const delta = (ev.delta && typeof ev.delta === 'object' ? ev.delta : {}) as Record<string, unknown>;
    if (typeof delta.text === 'string') events.push({ type: 'assistant_delta', text: delta.text });
    if (typeof delta.thinking === 'string') events.push({ type: 'thinking_delta', text: delta.thinking });
  }

  return events;
}

/**
 * Stateful per-run Claude Code NDJSON parser that pairs `--include-partial-messages`
 * live `stream_event` deltas with finalized `assistant` frames without duplicating text,
 * thinking traces, or tool calls.
 */
export function createClaudeCodeSessionParser(): (line: string) => AIStreamEvent[] {
  let sawStreamText = false;
  let sawStreamThinking = false;
  const emittedToolIds = new Set<string>();

  return (line: string): AIStreamEvent[] => {
    const trimmed = line.trim();
    if (!trimmed) return [];
    let msgType = '';
    try {
      const obj = JSON.parse(trimmed) as Record<string, unknown>;
      msgType = typeof obj.type === 'string' ? obj.type : '';
    } catch {
      return [];
    }

    const raw = parseClaudeCodeNDJSONLine(trimmed);
    if (raw.length === 0) return [];

    if (msgType === 'stream_event') {
      for (const ev of raw) {
        if (ev.type === 'assistant_delta' && ev.text) sawStreamText = true;
        if (ev.type === 'thinking_delta' && ev.text) sawStreamThinking = true;
      }
      return raw;
    }

    if (msgType === 'assistant') {
      const filtered: AIStreamEvent[] = [];
      for (const ev of raw) {
        if (ev.type === 'assistant_delta') {
          if (!sawStreamText) filtered.push(ev);
        } else if (ev.type === 'thinking_delta') {
          if (!sawStreamThinking) filtered.push(ev);
        } else if (ev.type === 'tool_started') {
          if (!emittedToolIds.has(ev.id)) {
            emittedToolIds.add(ev.id);
            filtered.push(ev);
          }
        } else {
          filtered.push(ev);
        }
      }
      // Reset partial-stream flags for the next assistant message turn (e.g., after tool calls).
      sawStreamText = false;
      sawStreamThinking = false;
      return filtered;
    }

    if (msgType === 'result') {
      sawStreamText = false;
      sawStreamThinking = false;
      emittedToolIds.clear();
    }

    return raw;
  };
}

export function parseCodexJSONLLine(line: string): AIStreamEvent[] {
  const trimmed = line.trim();
  if (!trimmed) return [];
  let json: Record<string, unknown>;
  try {
    json = JSON.parse(trimmed) as Record<string, unknown>;
  } catch {
    return [];
  }

  const type = typeof json.type === 'string' ? json.type : '';
  if (type === 'thread.started' && typeof json.thread_id === 'string') {
    return [{ type: 'session_started', sessionId: json.thread_id }];
  }
  if (type === 'item.started' && json.item && typeof json.item === 'object') {
    const item = json.item as Record<string, unknown>;
    const id = typeof item.id === 'string' ? item.id : crypto.randomUUID();
    if (item.type === 'command_execution') {
      return [{ type: 'tool_started', id, name: 'Shell', summary: String(item.command ?? '').slice(0, 120) }];
    }
    if (item.type === 'file_change') {
      return [{ type: 'tool_started', id, name: 'File Edit', summary: String(item.path ?? 'File edit') }];
    }
  }
  if (type === 'item.completed' && json.item && typeof json.item === 'object') {
    const item = json.item as Record<string, unknown>;
    const id = typeof item.id === 'string' ? item.id : crypto.randomUUID();
    if (item.type === 'reasoning' && typeof item.text === 'string') {
      return [{ type: 'thinking_delta', text: `${item.text}\n` }];
    }
    if (item.type === 'agent_message' && typeof item.text === 'string') {
      return [{ type: 'assistant_delta', text: item.text }];
    }
    if (item.type === 'command_execution') {
      return [
        {
          type: 'tool_finished',
          id,
          outputPreview: String(item.aggregated_output ?? '').slice(0, 400),
          isError: Number(item.exit_code ?? 0) !== 0,
        },
      ];
    }
    if (item.type === 'file_change') {
      return [{ type: 'tool_finished', id, outputPreview: String(item.status ?? 'Updated'), isError: false }];
    }
  }
  if (type === 'turn.completed') {
    return [{ type: 'turn_completed', finalMarkdown: '' }];
  }
  if (type === 'turn.failed' || type === 'error') {
    const nested = (json.error && typeof json.error === 'object' ? (json.error as Record<string, unknown>).message : '') as string;
    const msg = (typeof json.message === 'string' && json.message) || nested || 'Codex turn failed.';
    return [{ type: 'turn_failed', errorMessage: msg }];
  }
  return [];
}

/** Parses Gemini CLI `-o stream-json` NDJSON frames with plain-text fallback for older CLI builds. */
export function parseGeminiStreamLine(line: string): AIStreamEvent[] {
  const trimmed = line.trim();
  if (!trimmed) return [];
  if (!trimmed.startsWith('{')) {
    return [{ type: 'assistant_delta', text: `${line}\n` }];
  }
  let json: Record<string, unknown>;
  try {
    json = JSON.parse(trimmed) as Record<string, unknown>;
  } catch {
    return [{ type: 'assistant_delta', text: `${line}\n` }];
  }

  const events: AIStreamEvent[] = [];
  if (typeof json.session_id === 'string' && json.session_id) {
    events.push({ type: 'session_started', sessionId: json.session_id });
  }
  const type = typeof json.type === 'string' ? json.type : '';
  if (type === 'init') {
    return events;
  }
  if (type === 'message') {
    const role = typeof json.role === 'string' ? json.role : '';
    const content = typeof json.content === 'string' ? json.content : '';
    if ((role === 'assistant' || role === 'model') && content) {
      events.push({ type: 'assistant_delta', text: content });
    }
    return events;
  }
  if (type === 'tool_use') {
    const id = (typeof json.tool_id === 'string' && json.tool_id) || (typeof json.id === 'string' && json.id) || crypto.randomUUID();
    const name = (typeof json.tool_name === 'string' && json.tool_name) || (typeof json.name === 'string' && json.name) || 'Tool';
    const params = json.parameters && typeof json.parameters === 'object' ? (json.parameters as Record<string, unknown>) : {};
    const summary =
      (typeof params.command === 'string' && params.command.slice(0, 120)) ||
      (typeof params.file_path === 'string' && params.file_path) ||
      (typeof params.path === 'string' && params.path) ||
      JSON.stringify(params).slice(0, 120);
    events.push({ type: 'tool_started', id, name, summary });
    return events;
  }
  if (type === 'tool_result') {
    const id = (typeof json.tool_id === 'string' && json.tool_id) || (typeof json.id === 'string' && json.id) || '';
    const status = typeof json.status === 'string' ? json.status : '';
    const isError = status === 'error' || Boolean(json.is_error);
    const preview =
      typeof json.output === 'string'
        ? json.output.trim().slice(0, 400)
        : isError
          ? 'Tool error'
          : 'Completed';
    events.push({ type: 'tool_finished', id, outputPreview: preview || (isError ? 'Tool error' : 'Completed'), isError });
    return events;
  }
  if (type === 'result') {
    const status = typeof json.status === 'string' ? json.status : '';
    if (status === 'error' || json.is_error === true) {
      const errMsg =
        (typeof json.error === 'string' && json.error) ||
        (json.error && typeof json.error === 'object' && typeof (json.error as Record<string, unknown>).message === 'string'
          ? String((json.error as Record<string, unknown>).message)
          : '') ||
        'Gemini CLI reported an error.';
      events.push({ type: 'turn_failed', errorMessage: errMsg });
    } else {
      const finalText = typeof json.response === 'string' ? json.response : typeof json.result === 'string' ? json.result : '';
      events.push({ type: 'turn_completed', finalMarkdown: finalText });
    }
    return events;
  }
  if (type === 'error') {
    const msg =
      (typeof json.message === 'string' && json.message) ||
      (typeof json.error === 'string' && json.error) ||
      'Gemini CLI error.';
    events.push({ type: 'turn_failed', errorMessage: msg });
    return events;
  }
  return events;
}

export interface WindowsCLITaskInvocation {
  cliArgs: string[];
  initialStdin: string | null;
  keepStdinOpen: boolean;
  parserKind: 'claude' | 'codex' | 'gemini' | 'raw';
}

/** Pure CLI argument builder shared between runtime spawning and unit tests for every supported harness. */
export function buildWindowsCLITaskInvocation(opts: {
  agentId: string;
  wslDistro?: string | null;
  modelId: string;
  workingDirectory: string;
  prompt: string;
  systemInstructions: string;
  permissionMode: AITaskPermissionMode;
  reasoningEffort?: 'default' | 'low' | 'medium' | 'high' | 'max';
  resumeSessionId: string | null;
  imagePaths?: readonly string[];
  customProfile: CustomCLIAgentProfile | null;
}): WindowsCLITaskInvocation {
  const expandedDir = opts.workingDirectory.startsWith('~')
    ? path.join(os.homedir(), opts.workingDirectory.slice(1))
    : opts.workingDirectory;
  const trimmedSystem = !opts.resumeSessionId ? opts.systemInstructions.trim() : '';
  const combinedPrompt = trimmedSystem ? `${trimmedSystem}\n\n${opts.prompt}` : opts.prompt;

  if (opts.agentId === 'agent:claude-code') {
    const cliArgs = [
      '-p',
      '--input-format',
      'stream-json',
      '--output-format',
      'stream-json',
      '--include-partial-messages',
      '--verbose',
    ];
    if (opts.modelId && opts.modelId !== 'default') cliArgs.push('--model', opts.modelId);
    if (opts.reasoningEffort && opts.reasoningEffort !== 'default') {
      cliArgs.push('--effort', opts.reasoningEffort);
    }
    if (trimmedSystem) {
      cliArgs.push('--append-system-prompt', trimmedSystem);
    }
    if (opts.permissionMode === 'auto_edit') {
      cliArgs.push('--permission-mode', 'acceptEdits');
    } else if (opts.permissionMode === 'plan') {
      cliArgs.push('--permission-mode', 'plan');
    } else if (opts.permissionMode === 'auto') {
      cliArgs.push('--permission-mode', 'auto');
    } else if (opts.permissionMode === 'autonomous_in_worktree') {
      cliArgs.push('--permission-mode', 'bypassPermissions');
    }
    if (opts.permissionMode !== 'autonomous_in_worktree') {
      cliArgs.push('--permission-prompt-tool', 'stdio');
    }
    if (opts.resumeSessionId) cliArgs.push('--resume', opts.resumeSessionId);
    return {
      cliArgs,
      initialStdin: buildClaudeUserMessageFrame(opts.prompt),
      keepStdinOpen: true,
      parserKind: 'claude',
    };
  }

  if (opts.agentId === 'agent:codex') {
    const cwdForCodex = opts.wslDistro ? translateToWSLPath(expandedDir) : expandedDir;
    const cliArgs = opts.resumeSessionId
      ? ['exec', 'resume', opts.resumeSessionId, '--json']
      : ['exec', '--json', '-C', cwdForCodex];

    if (opts.resumeSessionId) {
      // `codex exec resume` rejects `--sandbox` and `--full-auto`; configure sandbox via `-c sandbox_mode=...`.
      if (opts.permissionMode === 'interactive' || opts.permissionMode === 'plan') {
        cliArgs.push('-c', 'sandbox_mode="read-only"');
      } else if (opts.permissionMode === 'auto_edit' || opts.permissionMode === 'auto') {
        cliArgs.push('-c', 'sandbox_mode="workspace-write"');
      } else {
        cliArgs.push('--dangerously-bypass-approvals-and-sandbox');
      }
    } else {
      if (opts.permissionMode === 'interactive' || opts.permissionMode === 'plan') {
        cliArgs.push('--sandbox', 'read-only');
      } else if (opts.permissionMode === 'auto_edit') {
        cliArgs.push('--sandbox', 'workspace-write');
      } else if (opts.permissionMode === 'auto') {
        cliArgs.push('--approve-for-me');
      } else {
        cliArgs.push('--dangerously-bypass-approvals-and-sandbox');
      }
    }
    if (opts.modelId && opts.modelId !== 'default') cliArgs.push('-m', opts.modelId);
    if (opts.reasoningEffort && opts.reasoningEffort !== 'default') {
      cliArgs.push('-c', `model_reasoning_effort="${opts.reasoningEffort === 'max' ? 'high' : opts.reasoningEffort}"`);
    }
    for (const imgPath of (opts.imagePaths ?? []).slice(0, 4)) {
      const normalizedImg = opts.wslDistro ? translateToWSLPath(imgPath) : imgPath;
      cliArgs.push('-i', normalizedImg);
    }
    cliArgs.push('--', combinedPrompt);
    return { cliArgs, initialStdin: null, keepStdinOpen: false, parserKind: 'codex' };
  }

  if (opts.agentId === 'agent:gemini') {
    const cliArgs = ['-o', 'stream-json'];
    if (opts.modelId && opts.modelId !== 'default') cliArgs.push('-m', opts.modelId);
    const approvalMode =
      opts.permissionMode === 'auto_edit' || opts.permissionMode === 'auto'
        ? 'auto_edit'
        : opts.permissionMode === 'plan'
          ? 'plan'
          : opts.permissionMode === 'autonomous_in_worktree'
            ? 'yolo'
            : 'default';
    cliArgs.push('--approval-mode', approvalMode);
    if (opts.resumeSessionId) cliArgs.push('-r', opts.resumeSessionId);
    cliArgs.push('-p', combinedPrompt);
    return { cliArgs, initialStdin: null, keepStdinOpen: false, parserKind: 'gemini' };
  }

  if (opts.agentId === 'agent:grok') {
    const cwdForGrok = opts.wslDistro ? translateToWSLPath(expandedDir) : expandedDir;
    const cliArgs = [
      '-p',
      '--output-format',
      'stream-json',
      '--include-partial-messages',
      '--cwd',
      cwdForGrok,
    ];
    if (opts.modelId && opts.modelId !== 'default') cliArgs.push('-m', opts.modelId);
    if (trimmedSystem) cliArgs.push('--rules', trimmedSystem);
    if (opts.reasoningEffort && opts.reasoningEffort !== 'default') {
      cliArgs.push('--reasoning-effort', opts.reasoningEffort === 'max' ? 'high' : opts.reasoningEffort);
    }
    const permFlag =
      opts.permissionMode === 'auto_edit'
        ? 'acceptEdits'
        : opts.permissionMode === 'auto'
          ? 'auto'
          : opts.permissionMode === 'plan'
            ? 'plan'
            : opts.permissionMode === 'autonomous_in_worktree'
              ? 'bypassPermissions'
              : 'default';
    cliArgs.push('--permission-mode', permFlag);
    if (opts.resumeSessionId) cliArgs.push('-r', opts.resumeSessionId);
    cliArgs.push('--', opts.prompt);
    return { cliArgs, initialStdin: null, keepStdinOpen: false, parserKind: 'claude' };
  }

  const template = opts.customProfile?.headlessTemplateArgs ?? ['-p', '{prompt}'];
  const cliArgs = template.map((arg) => arg.replace(/\{prompt\}/g, combinedPrompt).replace(/\{cwd\}/g, expandedDir));
  return { cliArgs, initialStdin: null, keepStdinOpen: false, parserKind: 'raw' };
}

function killProcessTree(child: ChildProcess): Promise<void> {
  const pid = child.pid;
  if (!pid || pid <= 0) return Promise.resolve();
  if (process.platform === 'win32') {
    return new Promise((resolve) => {
      execFile('taskkill.exe', ['/PID', String(pid), '/T', '/F'], { timeout: 2500 }, () => {
        resolve();
      });
    });
  }
  try {
    process.kill(-pid, 'SIGTERM');
  } catch {
    try {
      child.kill('SIGTERM');
    } catch {
      // Ignore
    }
  }
  return new Promise((resolve) => {
    if (child.exitCode !== null || child.signalCode !== null) {
      resolve();
      return;
    }
    const timer = setTimeout(() => {
      try {
        process.kill(-pid, 'SIGKILL');
      } catch {
        try {
          child.kill('SIGKILL');
        } catch {
          // Ignore
        }
      }
      resolve();
    }, 300);
    timer.unref?.();
    child.once('close', () => {
      clearTimeout(timer);
      resolve();
    });
  });
}

export function launchWindowsCLITask(opts: {
  agent: DetectedCLIAgent;
  modelId: string;
  workingDirectory: string;
  prompt: string;
  systemInstructions: string;
  permissionMode: AITaskPermissionMode;
  reasoningEffort?: 'default' | 'low' | 'medium' | 'high' | 'max';
  resumeSessionId: string | null;
  imagePaths?: readonly string[];
  customProfile: CustomCLIAgentProfile | null;
  onEvent: (event: AIStreamEvent) => void;
  onExit: (exitCode: number, stderr: string) => void;
}): ActiveAITaskHandle {
  const expandedDir = opts.workingDirectory.startsWith('~')
    ? path.join(os.homedir(), opts.workingDirectory.slice(1))
    : opts.workingDirectory;

  const invocation = buildWindowsCLITaskInvocation({
    agentId: opts.agent.id,
    wslDistro: opts.agent.wslDistro,
    modelId: opts.modelId,
    workingDirectory: expandedDir,
    prompt: opts.prompt,
    systemInstructions: opts.systemInstructions,
    permissionMode: opts.permissionMode,
    reasoningEffort: opts.reasoningEffort,
    resumeSessionId: opts.resumeSessionId,
    imagePaths: opts.imagePaths,
    customProfile: opts.customProfile,
  });

  const cliArgs = invocation.cliArgs;
  const initialStdin = invocation.initialStdin;
  const keepStdinOpen = invocation.keepStdinOpen;
  const parser: (line: string) => AIStreamEvent[] =
    invocation.parserKind === 'claude'
      ? createClaudeCodeSessionParser()
      : invocation.parserKind === 'codex'
        ? parseCodexJSONLLine
        : invocation.parserKind === 'gemini'
          ? parseGeminiStreamLine
          : (line) => [{ type: 'assistant_delta', text: `${line}\n` }];

  let spawnCmd: string;
  let spawnArgs: string[];
  let useWindowsCmdWrapper = false;
  if (opts.agent.wslDistro) {
    const wslCwd = translateToWSLPath(expandedDir);
    spawnCmd = 'wsl.exe';
    spawnArgs = ['-d', opts.agent.wslDistro, '--cd', wslCwd, '--', opts.agent.executableName, ...cliArgs];
  } else {
    spawnCmd = opts.agent.resolvedExecutablePath || opts.agent.executableName;
    spawnArgs = cliArgs;
    if (process.platform === 'win32' && /\.(cmd|bat)$/i.test(spawnCmd)) {
      const directNode = resolveNpmCmdShimToNode(spawnCmd);
      if (directNode) {
        spawnCmd = directNode.executable;
        spawnArgs = [...directNode.prefixArgs, ...cliArgs];
      } else {
        // Fallback for non-Node `.cmd`/`.bat` wrappers when Node >= 20 rejects direct batch spawn.
        useWindowsCmdWrapper = true;
        const quoteCmdToken = (token: string): string => {
          const sanitized = token.replace(/[\r\n]/g, ' ').replace(/"/g, '""');
          return `"${sanitized.replace(/%/g, '%%')}"`;
        };
        const commandLine = [quoteCmdToken(spawnCmd), ...spawnArgs.map(quoteCmdToken)].join(' ');
        spawnCmd = process.env.COMSPEC || 'cmd.exe';
        spawnArgs = ['/d', '/s', '/c', `"${commandLine}"`];
      }
    }
  }

  const child = spawn(spawnCmd, spawnArgs, {
    cwd: opts.agent.wslDistro ? undefined : expandedDir,
    env: { ...process.env, NO_COLOR: '1' },
    detached: process.platform !== 'win32',
    windowsHide: true,
    windowsVerbatimArguments: useWindowsCmdWrapper,
    stdio: [keepStdinOpen ? 'pipe' : 'ignore', 'pipe', 'pipe'],
  });

  let cancelled = false;
  let exited = false;
  let stdoutBuf = '';
  let stderrBuf = '';

  child.stdout?.on('data', (chunk: Buffer) => {
    stdoutBuf += chunk.toString('utf8');
    let nl = stdoutBuf.indexOf('\n');
    while (nl >= 0) {
      const line = stdoutBuf.slice(0, nl);
      stdoutBuf = stdoutBuf.slice(nl + 1);
      opts.onEvent({ type: 'raw_line', line });
      for (const ev of parser(line)) opts.onEvent(ev);
      nl = stdoutBuf.indexOf('\n');
    }
  });

  child.stderr?.on('data', (chunk: Buffer) => {
    const str = chunk.toString('utf8');
    stderrBuf = (stderrBuf + str).slice(-32_000);
    for (const line of str.split(/\r?\n/)) {
      if (line) opts.onEvent({ type: 'raw_line', line: `[stderr] ${line}` });
    }
  });

  // Listen on `'close'` (after stdout/stderr streams reach EOF) rather than `'exit'` so trailing JSON frames never drop.
  child.on('close', (code) => {
    exited = true;
    if (stdoutBuf.trim()) {
      opts.onEvent({ type: 'raw_line', line: stdoutBuf });
      for (const ev of parser(stdoutBuf)) opts.onEvent(ev);
      stdoutBuf = '';
    }
    if (!cancelled) {
      opts.onExit(code ?? 1, stderrBuf);
    }
  });

  child.on('error', (err) => {
    exited = true;
    if (!cancelled) {
      opts.onEvent({ type: 'turn_failed', errorMessage: err.message });
    }
  });

  if (keepStdinOpen && initialStdin && child.stdin) {
    child.stdin.write(initialStdin);
  }

  const terminateTree = (): Promise<void> => {
    cancelled = true;
    try {
      child.stdin?.end();
    } catch {
      // Ignore
    }
    if (exited) return Promise.resolve();
    return killProcessTree(child);
  };

  return {
    sendApprovalResponse(requestId: string, allow: boolean, rawInput?: unknown): void {
      if (child.stdin && !child.stdin.destroyed) {
        child.stdin.write(buildClaudeControlResponseFrame(requestId, allow, rawInput));
      }
    },
    cancel(): void {
      void terminateTree();
    },
    cancelAndWait(): Promise<void> {
      return terminateTree();
    },
  };
}

// Structured CLI Harness Stream Adapters (`EXP07`, `OQ-AI-03`) for Windows & WSL:
// Supports Claude Code bidirectional NDJSON (`control_request` / `control_response`),
// OpenAI Codex JSONL (`codex exec --json` + `resume`), and Custom CLI fallback with full process-tree cleanup.

import { ChildProcess, execFile, spawn } from 'node:child_process';
import crypto from 'node:crypto';
import os from 'node:os';
import path from 'node:path';
import { AITaskPermissionMode, CustomCLIAgentProfile } from '../../shared/types';
import { translateToWSLPath } from '../../shared/terminalPathNormalizer';
import { DetectedCLIAgent } from './aiAgentRegistry';

export interface PendingApprovalRequest {
  id: string;
  toolName: string;
  details: string;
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
  sendApprovalResponse(requestId: string, allow: boolean): void;
  cancel(): void;
}

export function buildClaudeUserMessageFrame(text: string): string {
  return (
    JSON.stringify({
      type: 'user',
      message: { role: 'user', content: [{ type: 'text', text }] },
    }) + '\n'
  );
}

export function buildClaudeControlResponseFrame(requestId: string, allow: boolean, message?: string): string {
  const decision: Record<string, unknown> = { behavior: allow ? 'allow' : 'deny' };
  if (!allow && message) decision.message = message;
  return (
    JSON.stringify({
      type: 'control_response',
      response: { subtype: 'success', request_id: requestId, decision },
    }) + '\n'
  );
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
    events.push({ type: 'permission_requested', request: { id: reqId, toolName, details } });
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
        const preview =
          typeof block.content === 'string' ? block.content.slice(0, 400) : isError ? 'Tool error' : 'Completed';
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

function killProcessTree(child: ChildProcess): void {
  const pid = child.pid;
  if (!pid || pid <= 0) return;
  if (process.platform === 'win32') {
    execFile('taskkill.exe', ['/PID', String(pid), '/T', '/F'], { timeout: 2000 }, () => {
      // Best-effort full Windows process-tree teardown
    });
  } else {
    try {
      process.kill(-pid, 'SIGTERM');
    } catch {
      try {
        child.kill('SIGTERM');
      } catch {
        // Ignore
      }
    }
  }
}

export function launchWindowsCLITask(opts: {
  agent: DetectedCLIAgent;
  modelId: string;
  workingDirectory: string;
  prompt: string;
  systemInstructions: string;
  permissionMode: AITaskPermissionMode;
  resumeSessionId: string | null;
  customProfile: CustomCLIAgentProfile | null;
  onEvent: (event: AIStreamEvent) => void;
  onExit: (exitCode: number, stderr: string) => void;
}): ActiveAITaskHandle {
  const expandedDir = opts.workingDirectory.startsWith('~')
    ? path.join(os.homedir(), opts.workingDirectory.slice(1))
    : opts.workingDirectory;

  const fullPrompt = opts.systemInstructions.trim()
    ? `${opts.systemInstructions.trim()}\n\n${opts.prompt}`
    : opts.prompt;

  let cliArgs: string[] = [];
  let initialStdin: string | null = null;
  let parser: (line: string) => AIStreamEvent[];

  if (opts.agent.id === 'agent:claude-code') {
    cliArgs = [
      '-p',
      '--input-format',
      'stream-json',
      '--output-format',
      'stream-json',
      '--verbose',
      '--permission-prompt-tool',
      'stdio',
    ];
    if (opts.modelId && opts.modelId !== 'default') cliArgs.push('--model', opts.modelId);
    const perm =
      opts.permissionMode === 'interactive'
        ? 'default'
        : opts.permissionMode === 'auto_edit'
          ? 'acceptEdits'
          : 'bypassPermissions';
    cliArgs.push('--permission-mode', perm);
    if (opts.resumeSessionId) cliArgs.push('--resume', opts.resumeSessionId);
    initialStdin = buildClaudeUserMessageFrame(fullPrompt);
    parser = parseClaudeCodeNDJSONLine;
  } else if (opts.agent.id === 'agent:codex') {
    const cwdForCodex = opts.agent.wslDistro ? translateToWSLPath(expandedDir) : expandedDir;
    if (opts.resumeSessionId) {
      cliArgs = ['exec', 'resume', opts.resumeSessionId, '--json', '--', fullPrompt];
    } else {
      cliArgs = ['exec', '--json', '-C', cwdForCodex];
      if (opts.permissionMode === 'interactive') cliArgs.push('--sandbox', 'read-only');
      else if (opts.permissionMode === 'auto_edit') cliArgs.push('--sandbox', 'workspace-write');
      else cliArgs.push('--full-auto');
      if (opts.modelId && opts.modelId !== 'default') cliArgs.push('-m', opts.modelId);
      cliArgs.push('--', fullPrompt);
    }
    parser = parseCodexJSONLLine;
  } else if (opts.agent.id === 'agent:gemini') {
    cliArgs = [];
    if (opts.modelId && opts.modelId !== 'default') cliArgs.push('--model', opts.modelId);
    cliArgs.push('-p', fullPrompt);
    parser = (line) => [{ type: 'assistant_delta', text: `${line}\n` }];
  } else {
    const template = opts.customProfile?.headlessTemplateArgs ?? ['-p', '{prompt}'];
    cliArgs = template.map((arg) => arg.replace(/\{prompt\}/g, fullPrompt).replace(/\{cwd\}/g, expandedDir));
    parser = (line) => [{ type: 'assistant_delta', text: `${line}\n` }];
  }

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
      // Node >= 20 rejects direct `spawn` of `.cmd`/`.bat` shims with EINVAL unless routed via `cmd.exe`.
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

  const child = spawn(spawnCmd, spawnArgs, {
    cwd: opts.agent.wslDistro ? undefined : expandedDir,
    env: { ...process.env, NO_COLOR: '1' },
    detached: process.platform !== 'win32',
    windowsHide: true,
    windowsVerbatimArguments: useWindowsCmdWrapper,
    stdio: ['pipe', 'pipe', 'pipe'],
  });

  let cancelled = false;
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

  child.on('exit', (code) => {
    if (stdoutBuf.trim()) {
      opts.onEvent({ type: 'raw_line', line: stdoutBuf });
      for (const ev of parser(stdoutBuf)) opts.onEvent(ev);
    }
    if (!cancelled) {
      opts.onExit(code ?? 1, stderrBuf);
    }
  });

  child.on('error', (err) => {
    if (!cancelled) {
      opts.onEvent({ type: 'turn_failed', errorMessage: err.message });
    }
  });

  if (initialStdin && child.stdin) {
    child.stdin.write(initialStdin);
  }

  return {
    sendApprovalResponse(requestId: string, allow: boolean): void {
      if (child.stdin && !child.stdin.destroyed) {
        child.stdin.write(buildClaudeControlResponseFrame(requestId, allow));
      }
    },
    cancel(): void {
      cancelled = true;
      try {
        child.stdin?.end();
      } catch {
        // Ignore
      }
      killProcessTree(child);
    },
  };
}

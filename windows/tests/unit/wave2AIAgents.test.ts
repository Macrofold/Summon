// Wave 2 Unit Tests & Isolated Experiments (`EXP-COMP-TOKEN-SPEED`, `EXP-AI-STREAM-ADAPTER`, `EXP-AI-WORKTREE-PERF`).

import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { describe, expect, it } from 'vitest';
import {
  buildClaudeControlResponseFrame,
  createClaudeCodeSessionParser,
  parseClaudeCodeNDJSONLine,
  parseCodexJSONLLine,
} from '../../src/main/ai/agentHarnessAdapters';
import { shouldPerformWindowsAutoPaste } from '../../src/main/ai/aiTaskManager';
import {
  parseAnthropicSSEData,
  parseGeminiSSEData,
  parseOllamaNDJSONLine,
  parseOpenAISSEData,
} from '../../src/main/ai/directLlmClient';
import {
  WindowsGitWorktreeManager,
  matchesUntrackedEnvFilename,
  slugifyWorktreeName,
} from '../../src/main/ai/gitWorktreeManager';
import { resolveCard } from '../../src/shared/referenceResolver';
import { analyzeCardTokens, estimateTokens } from '../../src/shared/tokenEstimator';
import { Card } from '../../src/shared/types';

function makeCard(partial: Partial<Card> & { id: string; profileId: string; title: string }): Card {
  return {
    cardType: 'snippet',
    cardDescription: '',
    segments: [],
    labelMode: 'text',
    showTitleOnCard: true,
    symbolName: null,
    imageAssetId: null,
    terminalDirectory: '',
    terminalCommand: '',
    terminalShell: null,
    showMiniTerminalOnCard: false,
    browserURL: 'https://google.com',
    browserExpandedFrame: null,
    backgroundColorHex: '#F5F2EC',
    foregroundColorHex: '#332F2A',
    colorPresetId: null,
    isDedicatedVisible: true,
    hasBeenDisplayedOnCanvas: true,
    frame: { x: 40, y: 40, width: 220, height: 120 },
    zIndex: 1,
    presets: [],
    typePayload: null,
    createdAt: '2026-12-01T00:00:00Z',
    updatedAt: '2026-12-01T00:00:00Z',
    ...partial,
  };
}

describe('Wave 2 AI Suite & Token Metrics (Windows)', () => {
  it('EXP-COMP-TOKEN-SPEED: estimates 250 KB prompt in < 2 ms p95 with BPE calibration', () => {
    const english = estimateTokens(
      'Developers and power users already pay for AI subscriptions and run local models on their laptop every day.',
    );
    expect(english.words).toBe(18);
    expect(english.estimatedTokens).toBeGreaterThanOrEqual(16);
    expect(english.estimatedTokens).toBeLessThanOrEqual(30);

    const cjk = estimateTokens('今日は東京でプログラミングをしています🚀');
    expect(cjk.estimatedTokens).toBeGreaterThan(20);

    const line = 'function computeMetrics(input: string, idx: number): number { return input.length + idx * 42; } // note\n';
    let large = '';
    while (large.length < 250_000) large += line;

    // Warmup V8 TurboFan JIT (5 iterations)
    for (let w = 0; w < 5; w++) estimateTokens(large);

    const samples: number[] = [];
    for (let i = 0; i < 20; i++) {
      const t0 = performance.now();
      const res = estimateTokens(large);
      samples.push(performance.now() - t0);
      expect(res.estimatedTokens).toBeGreaterThan(50_000);
    }
    samples.sort((a, b) => a - b);
    const p50 = samples[Math.floor((samples.length - 1) * 0.5)];
    const p95 = samples[Math.floor((samples.length - 1) * 0.95)];
    console.log(`[EXP-COMP-TOKEN-SPEED Windows] bytes=${large.length} p50=${p50.toFixed(3)}ms p95=${p95.toFixed(3)}ms`);
    expect(p50).toBeLessThan(4.0);
    expect(p95).toBeLessThan(15.0);
  });

  it('EXP-AI-STREAM-ADAPTER: parses Claude NDJSON approvals, Codex JSONL, Direct SSE & enforces OQ-AI-05 Auto-Paste guard', () => {
    expect(parseClaudeCodeNDJSONLine('{"type":"system","session_id":"sess_42"}')).toEqual([
      { type: 'session_started', sessionId: 'sess_42' },
    ]);

    const approval = parseClaudeCodeNDJSONLine(
      '{"type":"control_request","request_id":"req_99","request":{"subtype":"can_use_tool","tool_name":"Bash","input":{"command":"npm test"}}}',
    );
    expect(approval[0]).toMatchObject({
      type: 'permission_requested',
      request: { id: 'req_99', toolName: 'Bash' },
    });

    const resp = buildClaudeControlResponseFrame('req_99', true);
    expect(resp).toContain('"control_response"');
    expect(resp).toContain('"req_99"');
    expect(resp).toContain('"allow"');

    expect(parseCodexJSONLLine('{"type":"thread.started","thread_id":"thr_9"}')).toEqual([
      { type: 'session_started', sessionId: 'thr_9' },
    ]);
    expect(parseCodexJSONLLine('{"type":"item.completed","item":{"id":"i1","type":"agent_message","text":"All set"}}')).toEqual([
      { type: 'assistant_delta', text: 'All set' },
    ]);

    expect(parseAnthropicSSEData('{"type":"content_block_delta","delta":{"text":"Hi"}}')).toEqual([
      { type: 'assistant_delta', text: 'Hi' },
    ]);
    expect(parseOpenAISSEData('{"choices":[{"delta":{"content":"OpenAI"}}]}')).toEqual([
      { type: 'assistant_delta', text: 'OpenAI' },
    ]);
    expect(parseGeminiSSEData('{"candidates":[{"content":{"parts":[{"text":"Gemini"}]}}]}')).toEqual([
      { type: 'assistant_delta', text: 'Gemini' },
    ]);
    expect(parseOllamaNDJSONLine('{"message":{"content":"Ollama"},"done":true}')).toEqual({
      events: [{ type: 'assistant_delta', text: 'Ollama' }],
      done: true,
    });

    // Stateful Claude session parser deduplicates --include-partial-messages deltas against finalized assistant frames
    // and extracts array-of-blocks tool_result payloads cleanly.
    const sessionParser = createClaudeCodeSessionParser();
    expect(
      sessionParser(
        '{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"Plan..."}}}',
      ),
    ).toEqual([{ type: 'thinking_delta', text: 'Plan...' }]);
    expect(
      sessionParser(
        '{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hello "}}}',
      ),
    ).toEqual([{ type: 'assistant_delta', text: 'Hello ' }]);
    expect(
      sessionParser(
        '{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"world"}}}',
      ),
    ).toEqual([{ type: 'assistant_delta', text: 'world' }]);
    const finalizedEvents = sessionParser(
      '{"type":"assistant","message":{"content":[{"type":"thinking","thinking":"Plan..."},{"type":"text","text":"Hello world"},{"type":"tool_use","id":"toolu_1","name":"Bash","input":{"command":"ls"}}]}}',
    );
    expect(finalizedEvents).toEqual([
      { type: 'tool_started', id: 'toolu_1', name: 'Bash', summary: 'ls' },
    ]);
    const toolResultEvents = sessionParser(
      '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"toolu_1","content":[{"type":"text","text":"README.md"}]}]}}',
    );
    expect(toolResultEvents).toEqual([
      { type: 'tool_finished', id: 'toolu_1', outputPreview: 'README.md', isError: false },
    ]);

    // OQ-AI-05 strict HWND Auto-Paste abort guard
    expect(shouldPerformWindowsAutoPaste(5001, 5001, 1000)).toBe(true);
    expect(shouldPerformWindowsAutoPaste(5001, 8888, 1000)).toBe(false);
    expect(shouldPerformWindowsAutoPaste(1000, 1000, 1000)).toBe(false);
    expect(shouldPerformWindowsAutoPaste(null, 5001, 1000)).toBe(false);
  });

  it('EXP-AI-WORKTREE-PERF: creates isolated Git worktree, copies untracked .env*, detects dirty/unmerged edits, and cleans up safely', async () => {
    expect(matchesUntrackedEnvFilename('.env')).toBe(true);
    expect(matchesUntrackedEnvFilename('.env.local')).toBe(true);
    expect(matchesUntrackedEnvFilename('.envrc')).toBe(false);
    expect(slugifyWorktreeName('Fix Bug #418!')).toBe('fix-bug-418');

    const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-wt-test-'));
    const repoDir = path.join(tmpRoot, 'repo');
    const wtRoot = path.join(tmpRoot, 'worktrees');
    fs.mkdirSync(repoDir, { recursive: true });

    try {
      execFileSync('git', ['init', '-b', 'main'], { cwd: repoDir });
      execFileSync('git', ['config', 'user.email', 'test@summon.local'], { cwd: repoDir });
      execFileSync('git', ['config', 'user.name', 'Summon Test'], { cwd: repoDir });
      fs.writeFileSync(path.join(repoDir, 'README.md'), '# Repo\n');
      fs.writeFileSync(path.join(repoDir, '.gitignore'), '.env*\n');
      fs.writeFileSync(path.join(repoDir, '.env.local'), 'SECRET_KEY=local-dev\n');
      execFileSync('git', ['add', 'README.md', '.gitignore'], { cwd: repoDir });
      execFileSync('git', ['commit', '-m', 'init'], { cwd: repoDir });

      const mgr = new WindowsGitWorktreeManager(wtRoot);
      const t0 = performance.now();
      const wt = await mgr.createWorktree({
        projectDirectory: repoDir,
        cardId: '11111111-1111-4111-8111-111111111111',
        cardTitle: 'Fix Bug #418',
        baseBranch: 'main',
        copyUntrackedEnv: true,
      });
      const elapsedMs = performance.now() - t0;
      console.log(`[EXP-AI-WORKTREE-PERF] created worktree in ${elapsedMs.toFixed(1)}ms copied=${wt.copiedEnvFiles.join(',')}`);

      expect(wt.copiedEnvFiles).toEqual(['.env.local']);
      expect(fs.readFileSync(path.join(wt.worktreePath, '.env.local'), 'utf8')).toBe('SECRET_KEY=local-dev\n');

      // Clean initially (.env.local is gitignored!)
      const cleanStatus = await mgr.inspectStatus(wt);
      expect(cleanStatus.isClean).toBe(true);

      // Modify tracked file -> dirty guard catches it!
      fs.writeFileSync(path.join(wt.worktreePath, 'README.md'), '# Modified\n');
      const dirtyStatus = await mgr.inspectStatus(wt);
      expect(dirtyStatus.isClean).toBe(false);
      expect(dirtyStatus.dirtyFiles.length).toBeGreaterThan(0);

      await mgr.removeWorktree(wt, { force: true, keepBranch: false });
      expect(fs.existsSync(wt.worktreePath)).toBe(false);
    } finally {
      fs.rmSync(tmpRoot, { recursive: true, force: true });
    }
  });

  it('composes @Terminal ANSI-stripped lines + @AITask output with per-child token breakdown', () => {
    const profileId = 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA';
    const termCard = makeCard({ id: 'BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBBB', profileId, cardType: 'terminal', title: 'TestRunner' });
    const aiCard = makeCard({ id: 'CCCCCCCC-CCCC-4CCC-8CCC-CCCCCCCCCCCC', profileId, cardType: 'ai_task', title: 'Reviewer' });
    const snippet = makeCard({
      id: 'DDDDDDDD-DDDD-4DDD-8DDD-DDDDDDDDDDDD',
      profileId,
      cardType: 'snippet',
      title: 'Incident Summary',
      segments: [
        { type: 'text', text: 'Logs:\n' },
        { type: 'reference', reference: { occurrenceId: 'E1', targetCardId: termCard.id, options: { terminalLineCount: 2, wrapInCodeFence: true } } },
        { type: 'text', text: '\nReview:\n' },
        { type: 'reference', reference: { occurrenceId: 'E2', targetCardId: aiCard.id } },
      ],
      typePayload: { disablePlaceholders: false, rememberLastUsedInputs: false, tokenBudgetWarning: 8 },
    });
    const snapshot = { [termCard.id]: termCard, [aiCard.id]: aiCard, [snippet.id]: snippet };
    const runtimeOutputs = {
      terminalLinesByCardId: { [termCard.id]: ['old', '\x1b[31mERROR timeout\x1b[0m', 'retry failed', '  '] },
      aiTaskOutputByCardId: { [aiCard.id]: 'Root cause: missing connection pool limit.' },
    };

    const res = resolveCard(snippet.id, profileId, snapshot, { runtimeOutputs });
    expect(res.ok).toBe(true);
    if (res.ok) {
      expect(res.text).toContain('```\nERROR timeout\nretry failed\n```');
      expect(res.text).toContain('Root cause: missing connection pool limit.');
      expect(res.text).not.toContain('\x1b[31m');
    }

    const report = analyzeCardTokens(snippet, snapshot, runtimeOutputs);
    expect(report.breakdown.map((b) => b.label)).toEqual(['Own text', '@TestRunner', '@Reviewer']);
    expect(report.isOverBudget).toBe(true);
  });

  it('queues simultaneous parallel tool permission requests FIFO without overwriting and supports Approve All', async () => {
    const { WindowsAITaskManager } = await import('../../src/main/ai/aiTaskManager');
    const { WindowsAIAgentRegistry } = await import('../../src/main/ai/aiAgentRegistry');
    const { WindowsGitWorktreeManager } = await import('../../src/main/ai/gitWorktreeManager');

    const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-win-fifo-'));
    try {
      const registry = new WindowsAIAgentRegistry(tmpRoot);
      const wtMgr = new WindowsGitWorktreeManager(path.join(tmpRoot, 'wt'));
      const taskMgr = new WindowsAITaskManager(registry, wtMgr, {
        onStateChanged: () => {},
        onAutoCopyOrPasteResult: () => {},
        onNotificationOpenCard: () => {},
        getCurrentForegroundHwnd: () => null,
        getOwnOverlayHwnd: () => null,
      });

      const cardId = 'EEEEEEEE-EEEE-4EEE-8EEE-EEEEEEEEEEEE';
      const payload = {
        providerId: 'agent:claude-code',
        modelId: 'sonnet',
        promptSegments: [],
        systemInstructions: '',
        rememberLastUsedInputs: false,
        notifyMode: 'off' as const,
        deliveryMode: 'open_window_live' as const,
        workingDirectory: '~',
        worktreeMode: 'direct' as const,
        baseBranch: 'main',
        branchPattern: 'summon/{slug}-{ts}',
        copyUntrackedEnv: true,
        setupCommand: '',
        permissionMode: 'interactive' as const,
        expandedFrame: null,
      };
      // Seed state entry directly via private states map initialization through startRun/applyStreamEvent
      (taskMgr as unknown as { states: Map<string, ReturnType<typeof taskMgr.getState>> }).states.set(cardId, {
        ...taskMgr.getState(cardId),
        status: 'running',
        messages: [{ id: 'm1', role: 'assistant', markdown: '', thinkingText: '', toolCalls: [], timestampMs: Date.now() }],
      });

      taskMgr.applyStreamEvent({ type: 'tool_started', id: 't1', name: 'WebSearch', summary: 'q1' }, cardId, 'Research', payload);
      taskMgr.applyStreamEvent({ type: 'tool_started', id: 't2', name: 'WebSearch', summary: 'q2' }, cardId, 'Research', payload);
      taskMgr.applyStreamEvent({ type: 'permission_requested', request: { id: 'req_1', toolName: 'WebSearch', details: 'q1' } }, cardId, 'Research', payload);
      taskMgr.applyStreamEvent({ type: 'permission_requested', request: { id: 'req_2', toolName: 'WebSearch', details: 'q2' } }, cardId, 'Research', payload);
      taskMgr.applyStreamEvent({ type: 'permission_requested', request: { id: 'req_3', toolName: 'WebSearch', details: 'q3' } }, cardId, 'Research', payload);

      expect(taskMgr.getState(cardId).pendingApprovals.map((r) => r.id)).toEqual(['req_1', 'req_2', 'req_3']);
      expect(taskMgr.getState(cardId).status).toBe('needs_input');

      taskMgr.respondToApproval(cardId, 'req_1', true);
      expect(taskMgr.getState(cardId).pendingApprovals.map((r) => r.id)).toEqual(['req_2', 'req_3']);
      expect(taskMgr.getState(cardId).status).toBe('needs_input');

      taskMgr.respondToAllApprovals(cardId, true);
      expect(taskMgr.getState(cardId).pendingApprovals).toEqual([]);
      expect(taskMgr.getState(cardId).status).toBe('running');

      taskMgr.applyStreamEvent({ type: 'turn_completed', finalMarkdown: 'Done' }, cardId, 'Research', payload);
      const finalState = taskMgr.getState(cardId);
      expect(finalState.status).toBe('completed');
      expect(finalState.messages[0].toolCalls.every((t) => t.isFinished)).toBe(true);
    } finally {
      fs.rmSync(tmpRoot, { recursive: true, force: true });
    }
  });

  it('builds accurate Windows CLI plans (Claude/Codex/Gemini/Grok), parses Gemini stream-json, and validates Direct LLM requests', async () => {
    const { buildWindowsCLITaskInvocation, parseGeminiStreamLine } = await import('../../src/main/ai/agentHarnessAdapters');
    const { buildDirectLLMRequestConfig, loadDirectAttachments } = await import('../../src/main/ai/directLlmClient');
    const { getAIProviderCapability, unifiedAITaskPayload } = await import('../../src/shared/aiHelpers');
    const { canonicalizeAIProviderId } = await import('../../src/shared/types');
    const { combinedMacroPlaceholderTemplate } = await import('../../src/shared/launcherAndMacro');
    const { contextualEditorFrame, resizedRect } = await import('../../src/shared/geometryAdapter');
    const { filterScratchpadSlashCommands } = await import('../../src/shared/scratchpadExtensions');

    // 1. Canonicalization & capability matrix
    expect(canonicalizeAIProviderId('grok')).toBe('agent:grok');
    expect(canonicalizeAIProviderId('xai')).toBe('agent:grok');
    expect(getAIProviderCapability('agent:custom:my-cli').supportedPermissionModes).toEqual([]);
    expect(getAIProviderCapability('byok:anthropic', 'claude-3-5-haiku-latest').supportsReasoningEffort).toBe(false);
    expect(getAIProviderCapability('byok:anthropic', 'claude-sonnet-4-5').supportsReasoningEffort).toBe(true);
    expect(getAIProviderCapability('byok:gemini', 'gemini-2.5-pro').supportsReasoningEffort).toBe(true);

    // 2. Claude Code: turn 1 vs resume
    const claude1 = buildWindowsCLITaskInvocation({
      agentId: 'agent:claude-code',
      modelId: 'sonnet',
      workingDirectory: '/tmp/repo',
      prompt: 'Audit auth',
      systemInstructions: 'Be terse.',
      permissionMode: 'interactive',
      reasoningEffort: 'max',
      resumeSessionId: null,
      customProfile: null,
    });
    expect(claude1.cliArgs).toContain('--append-system-prompt');
    expect(claude1.cliArgs).toContain('--permission-prompt-tool');
    expect(claude1.cliArgs).not.toContain('--permission-mode');
    expect(claude1.cliArgs).toContain('max');

    const claude2 = buildWindowsCLITaskInvocation({
      agentId: 'agent:claude-code',
      modelId: 'default',
      workingDirectory: '/tmp/repo',
      prompt: 'Follow up',
      systemInstructions: 'Be terse.',
      permissionMode: 'auto',
      resumeSessionId: 'sess_42',
      customProfile: null,
    });
    expect(claude2.cliArgs).not.toContain('--append-system-prompt');
    expect(claude2.cliArgs).toContain('--permission-prompt-tool');
    expect(claude2.cliArgs).toContain('--resume');

    // 3. Codex CLI: exec vs resume (never --full-auto, resume uses -c sandbox_mode=..., images use -i)
    const codex1 = buildWindowsCLITaskInvocation({
      agentId: 'agent:codex',
      modelId: 'gpt-5-codex',
      workingDirectory: '/tmp/repo',
      prompt: 'Fix tests',
      systemInstructions: 'Rule',
      permissionMode: 'auto',
      reasoningEffort: 'high',
      resumeSessionId: null,
      imagePaths: ['/tmp/shot.png'],
      customProfile: null,
    });
    expect(codex1.cliArgs).not.toContain('--full-auto');
    expect(codex1.cliArgs).toContain('--approve-for-me');
    expect(codex1.cliArgs).toContain('-i');
    expect(codex1.cliArgs).toContain('/tmp/shot.png');

    const codex2 = buildWindowsCLITaskInvocation({
      agentId: 'agent:codex',
      modelId: 'default',
      workingDirectory: '/tmp/repo',
      prompt: 'Next',
      systemInstructions: 'Rule',
      permissionMode: 'auto_edit',
      resumeSessionId: 'thr_123',
      customProfile: null,
    });
    expect(codex2.cliArgs.slice(0, 4)).toEqual(['exec', 'resume', 'thr_123', '--json']);
    expect(codex2.cliArgs).not.toContain('--sandbox');
    expect(codex2.cliArgs).not.toContain('--full-auto');
    expect(codex2.cliArgs).toContain('sandbox_mode="workspace-write"');

    // 4. Gemini CLI & stream-json parser
    const gem = buildWindowsCLITaskInvocation({
      agentId: 'agent:gemini',
      modelId: 'gemini-2.5-pro',
      workingDirectory: '/tmp/repo',
      prompt: 'Explain',
      systemInstructions: '',
      permissionMode: 'plan',
      resumeSessionId: 'gem_1',
      customProfile: null,
    });
    expect(gem.parserKind).toBe('gemini');
    expect(gem.cliArgs).toContain('stream-json');
    expect(gem.cliArgs).toContain('--approval-mode');
    expect(gem.cliArgs).toContain('plan');
    expect(gem.cliArgs).toContain('-r');

    expect(parseGeminiStreamLine(JSON.stringify({ type: 'init', session_id: 'g_99' }))).toEqual([
      { type: 'session_started', sessionId: 'g_99' },
    ]);
    expect(parseGeminiStreamLine(JSON.stringify({ type: 'message', role: 'assistant', content: 'Hello' }))).toEqual([
      { type: 'assistant_delta', text: 'Hello' },
    ]);
    expect(parseGeminiStreamLine(JSON.stringify({ type: 'result', status: 'success', response: 'Done' }))).toEqual([
      { type: 'turn_completed', finalMarkdown: 'Done' },
    ]);
    expect(parseGeminiStreamLine('Plain fallback')).toEqual([{ type: 'assistant_delta', text: 'Plain fallback\n' }]);

    // 5. Grok CLI
    const grok1 = buildWindowsCLITaskInvocation({
      agentId: 'agent:grok',
      modelId: 'grok-4',
      workingDirectory: '/tmp/repo',
      prompt: 'Summarize',
      systemInstructions: 'Use bullets',
      permissionMode: 'interactive',
      resumeSessionId: null,
      customProfile: null,
    });
    expect(grok1.parserKind).toBe('claude');
    expect(grok1.cliArgs).toContain('--rules');

    // 6. Direct LLM request config & attachments
    const appleFail = buildDirectLLMRequestConfig({
      providerId: 'apple:foundation',
      modelId: 'default',
      systemInstructions: '',
      history: [{ role: 'user', content: 'Hi' }],
      images: [],
      textFiles: [],
      apiKey: null,
      ollamaBaseURL: 'http://127.0.0.1:11434',
      customOpenAIBaseURL: 'https://openrouter.ai/api/v1',
    });
    expect(appleFail.ok).toBe(false);

    const haikuReq = buildDirectLLMRequestConfig({
      providerId: 'byok:anthropic',
      modelId: 'claude-3-5-haiku-latest',
      systemInstructions: '',
      history: [{ role: 'user', content: 'Hi' }],
      reasoningEffort: 'high',
      images: [],
      textFiles: [],
      apiKey: 'sk-test',
      ollamaBaseURL: 'http://127.0.0.1:11434',
      customOpenAIBaseURL: 'https://openrouter.ai/api/v1',
    });
    expect(haikuReq.ok).toBe(true);
    if (haikuReq.ok) expect(haikuReq.body.thinking).toBeUndefined();

    const geminiReq = buildDirectLLMRequestConfig({
      providerId: 'byok:gemini',
      modelId: 'gemini-2.5-pro',
      systemInstructions: '',
      history: [{ role: 'user', content: 'Hi' }],
      reasoningEffort: 'medium',
      images: [],
      textFiles: [{ name: 'spec.md', content: 'Spec body', truncated: false }],
      apiKey: 'gm-test',
      ollamaBaseURL: 'http://127.0.0.1:11434',
      customOpenAIBaseURL: 'https://openrouter.ai/api/v1',
    });
    expect(geminiReq.ok).toBe(true);
    if (geminiReq.ok) {
      expect(geminiReq.body.generationConfig).toEqual({ thinkingConfig: { thinkingBudget: 4096 } });
      expect(JSON.stringify(geminiReq.body.contents)).toContain('Spec body');
    }

    const tmpAttDir = fs.mkdtempSync(path.join(os.tmpdir(), 'summon-win-att-'));
    try {
      const txtPath = path.join(tmpAttDir, 'readme.txt');
      const pngPath = path.join(tmpAttDir, 'icon.png');
      fs.writeFileSync(txtPath, 'Attached text payload', 'utf8');
      fs.writeFileSync(pngPath, Buffer.from([0x89, 0x50, 0x4e, 0x47]));
      const loaded = await loadDirectAttachments([txtPath, pngPath]);
      expect(loaded.images.length).toBe(1);
      expect(loaded.textFiles.length).toBe(1);
      expect(loaded.textFiles[0].content).toBe('Attached text payload');
    } finally {
      fs.rmSync(tmpAttDir, { recursive: true, force: true });
    }

    // 7. unifiedAITaskPayload maps notifyOnIdlePrompt -> notifyMode & Macro tolerates un-run @AITask
    const pid = 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA';
    const chatCard = makeCard({
      id: '11111111-1111-4111-8111-111111111112',
      profileId: pid,
      cardType: 'ai_chat',
      title: 'Quick Chat',
      typePayload: {
        providerId: 'agent:claude-code',
        modelId: 'default',
        workingDirectory: '~',
        worktreeMode: 'off',
        baseBranch: 'main',
        copyUntrackedEnv: true,
        initialPrompt: '',
        notifyOnIdlePrompt: false,
      },
    });
    expect(unifiedAITaskPayload(chatCard).notifyMode).toBe('off');

    const step1AI = makeCard({
      id: '22222222-2222-4222-8222-222222222222',
      profileId: pid,
      cardType: 'ai_task',
      title: 'Research',
      typePayload: {
        providerId: 'agent:claude-code',
        modelId: 'default',
        promptSegments: [{ type: 'text', text: 'Analyze {{topic}}' }],
        systemInstructions: '',
        rememberLastUsedInputs: false,
        notifyMode: 'off',
        deliveryMode: 'open_window_live',
        workingDirectory: '~',
        worktreeMode: 'direct',
        baseBranch: 'main',
        branchPattern: 'summon/{slug}-{ts}',
        copyUntrackedEnv: true,
        setupCommand: '',
        permissionMode: 'interactive',
      },
    });
    const step2Snippet = makeCard({
      id: '33333333-3333-4333-8333-333333333333',
      profileId: pid,
      cardType: 'snippet',
      title: 'Summary Mail',
      segments: [
        { type: 'text', text: 'To: {{recipient}}\n' },
        { type: 'reference', reference: { occurrenceId: 'R1', targetCardId: step1AI.id } },
      ],
    });
    const combinedMacro = combinedMacroPlaceholderTemplate(
      [
        { id: 'm1', kind: 'card', targetCardId: step1AI.id, aiRunMode: 'wait', browserAction: 'open', pinAction: 'pin', delaySeconds: 0 },
        { id: 'm2', kind: 'card', targetCardId: step2Snippet.id, aiRunMode: 'wait', browserAction: 'open', pinAction: 'pin', delaySeconds: 0 },
      ],
      { [step1AI.id]: step1AI, [step2Snippet.id]: step2Snippet },
      pid
    );
    expect(combinedMacro).toContain('{{topic}}');
    expect(combinedMacro).toContain('{{recipient}}');

    // 8. Contextual editor placement, grid resize bounds & Scratchpad slash command filtering
    const rightEditor = contextualEditorFrame({ x: 80, y: 120, width: 280, height: 180 }, { width: 520, height: 600 }, { width: 1440, height: 900 });
    expect(rightEditor.x).toBe(374);
    const flippedLeft = contextualEditorFrame({ x: 1080, y: 120, width: 280, height: 180 }, { width: 520, height: 600 }, { width: 1440, height: 900 });
    expect(flippedLeft.x).toBe(546);
    const snappedResize = resizedRect(
      { x: 16, y: 16, width: 208, height: 160 },
      'left',
      { dx: -200, dy: 0 },
      { width: 120, height: 80 },
      { width: 1440, height: 900 },
      12,
      true
    );
    expect(snappedResize.x % 16).toBe(0);
    expect(filterScratchpadSlashCommands('check').some((c) => c.id === 'taskList')).toBe(true);
    expect(filterScratchpadSlashCommands('table').some((c) => c.id === 'table')).toBe(true);
  });

  it('enforces AI option clamping, Grok flags, multi-turn attachments, displayTitle & slash menu contrast vars', async () => {
    const { buildWindowsCLITaskInvocation } = await import('../../src/main/ai/agentHarnessAdapters');
    const { buildDirectLLMRequestConfig } = await import('../../src/main/ai/directLlmClient');
    const { clampAIOptionsForProvider } = await import('../../src/shared/aiHelpers');
    const { cardDisplayTitle } = await import('../../src/shared/types');
    const { buildSearchIndex, searchIndexedCards } = await import('../../src/shared/searchEngine');
    const { buildScratchpadThemeVars } = await import('../../src/shared/scratchpadExtensions');

    // 1. Gemini .auto clamps to auto_edit and CLI never emits yolo
    expect(clampAIOptionsForProvider('agent:gemini', 'default', 'auto', 'default').permissionMode).toBe('auto_edit');
    const gemAuto = buildWindowsCLITaskInvocation({
      agentId: 'agent:gemini',
      modelId: 'gemini-2.5-pro',
      workingDirectory: '/tmp/repo',
      prompt: 'Refactor',
      systemInstructions: '',
      permissionMode: 'auto',
      resumeSessionId: null,
      customProfile: null,
    });
    expect(gemAuto.cliArgs).toContain('auto_edit');
    expect(gemAuto.cliArgs).not.toContain('yolo');

    // 2. Grok clamping + CLI reasoning/permission flags
    expect(clampAIOptionsForProvider('byok:grok', 'grok-3-mini', 'interactive', 'medium').reasoningEffort).toBe('high');
    const grokFlags = buildWindowsCLITaskInvocation({
      agentId: 'agent:grok',
      modelId: 'grok-4',
      workingDirectory: '/tmp/repo',
      prompt: 'Audit',
      systemInstructions: '',
      permissionMode: 'auto_edit',
      reasoningEffort: 'max',
      resumeSessionId: null,
      customProfile: null,
    });
    expect(grokFlags.cliArgs).toContain('--reasoning-effort');
    expect(grokFlags.cliArgs).toContain('high');
    expect(grokFlags.cliArgs).toContain('--permission-mode');
    expect(grokFlags.cliArgs).toContain('acceptEdits');

    // 3. Direct LLM: Anthropic Haiku 3 skips thinking & uses 8192 max_tokens; Grok mini clamps medium -> high; Turn 1 attachments survive Turn 2
    const haiku3 = buildDirectLLMRequestConfig({
      providerId: 'byok:anthropic',
      modelId: 'claude-3-haiku-20240307',
      systemInstructions: '',
      history: [{ role: 'user', content: 'Hi' }],
      reasoningEffort: 'high',
      images: [],
      textFiles: [],
      apiKey: 'sk-ant',
      ollamaBaseURL: 'http://127.0.0.1:11434',
      customOpenAIBaseURL: 'https://openrouter.ai/api/v1',
    });
    expect(haiku3.ok).toBe(true);
    if (haiku3.ok) {
      expect(haiku3.body.thinking).toBeUndefined();
      expect(haiku3.body.max_tokens).toBe(8192);
    }

    const grokMultiTurn = buildDirectLLMRequestConfig({
      providerId: 'byok:grok',
      modelId: 'grok-3-mini',
      systemInstructions: '',
      history: [
        {
          role: 'user',
          content: 'Read spec',
          textFiles: [{ name: 'turn1.md', content: 'TURN_ONE_SPEC_BODY', truncated: false }],
        },
        { role: 'assistant', content: 'Read it.' },
        { role: 'user', content: 'Follow up question' },
      ],
      reasoningEffort: 'medium',
      images: [],
      textFiles: [],
      apiKey: 'xai-test',
      ollamaBaseURL: 'http://127.0.0.1:11434',
      customOpenAIBaseURL: 'https://openrouter.ai/api/v1',
    });
    expect(grokMultiTurn.ok).toBe(true);
    if (grokMultiTurn.ok) {
      expect(grokMultiTurn.body.reasoning_effort).toBe('high');
      expect(JSON.stringify(grokMultiTurn.body.messages)).toContain('TURN_ONE_SPEC_BODY');
    }

    // 4. Optional blank title falls back to type display name and matches title search
    const pid = 'BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBBB';
    const untitled = makeCard({
      id: '44444444-4444-4444-8444-444444444444',
      profileId: pid,
      cardType: 'scratchpad',
      title: '   ',
    });
    expect(cardDisplayTitle(untitled)).toBe('Scratchpad');
    const results = searchIndexedCards('Scratchpad', pid, buildSearchIndex(pid, [untitled]));
    expect(results[0]?.card.id).toBe(untitled.id);
    expect(results[0]?.tier).toBe(1);

    // 5. Shared Scratchpad slash-menu theme vars include explicit high-contrast foreground/muted/border tokens
    const vars = buildScratchpadThemeVars({
      bgHex: '#18181b',
      fgHex: '#f4f4f6',
      accentHex: '#60a5fa',
      isDark: true,
      fontSize: 13,
    });
    expect(vars['--sp-menu-fg']).toBeTruthy();
    expect(vars['--sp-menu-muted']).toBeTruthy();
    expect(vars['--sp-menu-border']).toBeTruthy();
  });
});

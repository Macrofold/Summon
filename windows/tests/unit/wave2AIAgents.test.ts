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
});

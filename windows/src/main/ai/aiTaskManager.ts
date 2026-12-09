// Windows Main-process AI Task Session Manager (`EXP07`, `OQ-AI-03`, `OQ-AI-05`):
// Owns live streaming runs, Electron Desktop Notifications, strict HWND Auto-Paste abort guard,
// isolated Git worktrees, follow-up turns, and `@AITask` completed-output snapshots.

import crypto from 'node:crypto';
import fs from 'node:fs';
import { Notification } from 'electron';
import { CardRuntimeBadgeState } from '../../shared/activeCardRuntimeRegistry';
import { AITaskPayload, Card, canonicalizeAIProviderId } from '../../shared/types';
import { WindowsAIAgentRegistry } from './aiAgentRegistry';
import {
  AIStreamEvent,
  ActiveAITaskHandle,
  PendingApprovalRequest,
  launchWindowsCLITask,
} from './agentHarnessAdapters';
import { DirectChatTurn, startDirectLLMStream } from './directLlmClient';
import { ManagedWorktreeInfo, WindowsGitWorktreeManager, WorktreeDirtyStatus } from './gitWorktreeManager';

export type AITaskExecutionStatus = 'idle' | 'running' | 'needs_input' | 'completed' | 'failed';

export interface AIToolTraceItem {
  id: string;
  name: string;
  summary: string;
  outputPreview: string;
  isFinished: boolean;
  isError: boolean;
}

export interface AITaskMessage {
  id: string;
  role: 'user' | 'assistant';
  markdown: string;
  thinkingText: string;
  toolCalls: AIToolTraceItem[];
  timestampMs: number;
}

export interface AITaskRunState {
  cardId: string;
  status: AITaskExecutionStatus;
  sessionId: string | null;
  messages: AITaskMessage[];
  pendingApproval: PendingApprovalRequest | null;
  pendingApprovals: PendingApprovalRequest[];
  rawLines: string[];
  worktree: ManagedWorktreeInfo | null;
  errorMessage: string | null;
  hasUnreadResult: boolean;
  statusSubtitle: string;
  lastCompletedMarkdown: string;
}

export function shouldPerformWindowsAutoPaste(
  originatingHwnd: number | null,
  currentForegroundHwnd: number | null,
  ownHwnds: number | ReadonlySet<number> | null,
): boolean {
  if (!originatingHwnd || originatingHwnd <= 0) return false;
  if (typeof ownHwnds === 'number') {
    if (ownHwnds && originatingHwnd === ownHwnds) return false;
  } else if (ownHwnds && ownHwnds.has(originatingHwnd)) {
    return false;
  }
  if (!currentForegroundHwnd || currentForegroundHwnd <= 0) return false;
  return originatingHwnd === currentForegroundHwnd;
}

export interface WindowsAITaskManagerCallbacks {
  onStateChanged: (state: AITaskRunState, badge: CardRuntimeBadgeState) => void;
  onAutoCopyOrPasteResult: (cardTitle: string, finalMarkdown: string, safeToAutoPaste: boolean) => void;
  onNotificationOpenCard: (cardId: string) => void;
  getCurrentForegroundHwnd: () => number | null;
  getOwnOverlayHwnd: () => number | null;
  getOwnHwnds?: () => ReadonlySet<number>;
}

export class WindowsAITaskManager {
  private readonly states = new Map<string, AITaskRunState>();
  private readonly handles = new Map<string, ActiveAITaskHandle>();
  private readonly originatingHwnds = new Map<string, number | null>();
  private readonly runGeneration = new Map<string, number>();
  private readonly needsParagraphBreak = new Set<string>();
  private readonly emitTimers = new Map<string, ReturnType<typeof setTimeout>>();
  private openResultCardId: string | null = null;

  constructor(
    public readonly registry: WindowsAIAgentRegistry,
    public readonly worktreeManager: WindowsGitWorktreeManager,
    private readonly callbacks: WindowsAITaskManagerCallbacks,
  ) {}

  public getState(cardId: string): AITaskRunState {
    return (
      this.states.get(cardId) ?? {
        cardId,
        status: 'idle',
        sessionId: null,
        messages: [],
        pendingApproval: null,
        pendingApprovals: [],
        rawLines: [],
        worktree: null,
        errorMessage: null,
        hasUnreadResult: false,
        statusSubtitle: '',
        lastCompletedMarkdown: '',
      }
    );
  }

  public getAllStates(): Record<string, AITaskRunState> {
    const out: Record<string, AITaskRunState> = {};
    for (const [id, st] of this.states.entries()) {
      out[id] = st;
    }
    return out;
  }

  public snapshotCompletedOutputs(): Record<string, string> {
    const out: Record<string, string> = {};
    for (const [id, st] of this.states.entries()) {
      if (st.lastCompletedMarkdown) out[id] = st.lastCompletedMarkdown;
    }
    return out;
  }

  public markResultWindowOpen(cardId: string | null): void {
    this.openResultCardId = cardId;
    if (cardId) {
      const st = this.states.get(cardId);
      if (st && st.hasUnreadResult) {
        st.hasUnreadResult = false;
        this.emitState(st);
      }
    }
  }

  public async startRun(
    card: Card,
    resolvedPrompt: string,
    workingDirectoryOverride?: string | null,
    originatingHwnd?: number | null,
  ): Promise<AITaskRunState> {
    const rawPayload = (card.typePayload as AITaskPayload | null) ?? defaultAITaskPayload();
    const payload: AITaskPayload = {
      ...rawPayload,
      providerId: canonicalizeAIProviderId(rawPayload.providerId),
    };
    const existing = this.states.get(card.id);
    if (existing && (existing.status === 'running' || existing.status === 'needs_input')) {
      return existing;
    }

    const gen = (this.runGeneration.get(card.id) ?? 0) + 1;
    this.runGeneration.set(card.id, gen);
    this.needsParagraphBreak.delete(card.id);

    const st: AITaskRunState = existing ?? this.getState(card.id);
    if (payload.worktreeMode === 'direct') {
      st.worktree = null;
    } else if (st.worktree && !fs.existsSync(st.worktree.worktreePath)) {
      st.worktree = null;
    }
    st.status = 'running';
    st.sessionId = null;
    st.pendingApproval = null;
    st.pendingApprovals = [];
    st.errorMessage = null;
    st.hasUnreadResult = false;
    st.rawLines = [];
    st.statusSubtitle = payload.worktreeMode === 'isolated_worktree' ? 'Preparing worktree…' : 'Running…';
    st.messages = [
      { id: crypto.randomUUID(), role: 'user', markdown: resolvedPrompt, thinkingText: '', toolCalls: [], timestampMs: Date.now() },
      { id: crypto.randomUUID(), role: 'assistant', markdown: '', thinkingText: '', toolCalls: [], timestampMs: Date.now() },
    ];
    this.states.set(card.id, st);
    this.originatingHwnds.set(card.id, originatingHwnd ?? this.callbacks.getCurrentForegroundHwnd());
    this.emitState(st);

    void this.launchExecution(card, payload, resolvedPrompt, workingDirectoryOverride ?? null, false, gen);
    return st;
  }

  public async sendFollowUp(
    card: Card,
    text: string,
    workingDirectoryOverride?: string | null,
  ): Promise<AITaskRunState> {
    const trimmed = text.trim();
    const st = this.getState(card.id);
    if (!trimmed || st.status === 'running' || st.status === 'needs_input') return st;

    const rawPayload = (card.typePayload as AITaskPayload | null) ?? defaultAITaskPayload();
    const payload: AITaskPayload = {
      ...rawPayload,
      providerId: canonicalizeAIProviderId(rawPayload.providerId),
    };
    const gen = (this.runGeneration.get(card.id) ?? 0) + 1;
    this.runGeneration.set(card.id, gen);
    this.needsParagraphBreak.delete(card.id);
    if (payload.worktreeMode === 'direct') {
      st.worktree = null;
    } else if (st.worktree && !fs.existsSync(st.worktree.worktreePath)) {
      st.worktree = null;
    }

    st.status = 'running';
    st.pendingApproval = null;
    st.pendingApprovals = [];
    st.errorMessage = null;
    st.hasUnreadResult = false;
    st.statusSubtitle = 'Continuing…';
    st.messages = [
      ...st.messages,
      { id: crypto.randomUUID(), role: 'user', markdown: trimmed, thinkingText: '', toolCalls: [], timestampMs: Date.now() },
      { id: crypto.randomUUID(), role: 'assistant', markdown: '', thinkingText: '', toolCalls: [], timestampMs: Date.now() },
    ];
    this.states.set(card.id, st);
    this.emitState(st);

    void this.launchExecution(card, payload, trimmed, workingDirectoryOverride ?? null, true, gen);
    return st;
  }

  public respondToApproval(cardId: string, requestId: string, allow: boolean): void {
    const st = this.states.get(cardId);
    if (!st) return;
    const idx = st.pendingApprovals.findIndex((r) => r.id === requestId);
    const removed = idx >= 0 ? st.pendingApprovals.splice(idx, 1)[0] : st.pendingApproval;
    if (!removed) return;
    st.pendingApproval = st.pendingApprovals[0] ?? null;
    if (st.pendingApprovals.length === 0) {
      st.status = 'running';
      st.statusSubtitle = allow ? 'Approved — running…' : 'Denied — continuing…';
    } else {
      st.status = 'needs_input';
      st.statusSubtitle = `Needs approval (${st.pendingApprovals.length} queued): ${st.pendingApprovals[0].toolName}`;
    }
    this.emitState(st);
    this.handles.get(cardId)?.sendApprovalResponse(removed.id, allow, removed.rawInput);
  }

  public respondToAllApprovals(cardId: string, allow: boolean): void {
    const st = this.states.get(cardId);
    if (!st || st.pendingApprovals.length === 0) return;
    const queued = [...st.pendingApprovals];
    st.pendingApprovals = [];
    st.pendingApproval = null;
    st.status = 'running';
    st.statusSubtitle = allow
      ? `Approved ${queued.length} ${queued.length === 1 ? 'request' : 'requests'} — running…`
      : `Denied ${queued.length} ${queued.length === 1 ? 'request' : 'requests'} — continuing…`;
    this.emitState(st);
    const handle = this.handles.get(cardId);
    if (handle) {
      for (const req of queued) {
        handle.sendApprovalResponse(req.id, allow, req.rawInput);
      }
    }
  }

  public stopRun(cardId: string): void {
    this.runGeneration.set(cardId, (this.runGeneration.get(cardId) ?? 0) + 1);
    this.needsParagraphBreak.delete(cardId);
    this.clearPendingEmitTimer(cardId);
    const handle = this.handles.get(cardId);
    if (handle) {
      this.handles.delete(cardId);
      handle.cancel();
    }
    const st = this.states.get(cardId);
    if (st) {
      this.reconcileOpenToolCalls(st, false, 'Stopped');
      st.status = 'idle';
      st.pendingApproval = null;
      st.pendingApprovals = [];
      st.statusSubtitle = 'Stopped';
      this.emitState(st);
    }
  }

  private reconcileOpenToolCalls(st: AITaskRunState, isError: boolean, note: string): void {
    for (const msg of st.messages) {
      if (msg.role !== 'assistant') continue;
      for (const tc of msg.toolCalls) {
        if (!tc.isFinished) {
          tc.isFinished = true;
          if (isError) tc.isError = true;
          if (!tc.outputPreview) tc.outputPreview = note;
        }
      }
    }
  }

  public async inspectWorktree(cardId: string): Promise<{ info: ManagedWorktreeInfo; status: WorktreeDirtyStatus } | null> {
    const info = this.states.get(cardId)?.worktree;
    if (!info) return null;
    const status = await this.worktreeManager.inspectStatus(info);
    return { info, status };
  }

  public async cleanUp(cardId: string, opts: { force?: boolean; keepBranch?: boolean } = {}): Promise<void> {
    this.runGeneration.set(cardId, (this.runGeneration.get(cardId) ?? 0) + 1);
    this.needsParagraphBreak.delete(cardId);
    this.clearPendingEmitTimer(cardId);
    const handle = this.handles.get(cardId);
    if (handle) {
      this.handles.delete(cardId);
      if (handle.cancelAndWait) {
        await handle.cancelAndWait();
      } else {
        handle.cancel();
      }
    }
    const info = this.states.get(cardId)?.worktree;
    if (info) {
      // Surface real cleanup errors (e.g. locked file handle) instead of silently swallowing them.
      await this.worktreeManager.removeWorktree(info, opts);
    }
    this.states.delete(cardId);
    this.originatingHwnds.delete(cardId);
    this.callbacks.onStateChanged(this.getState(cardId), { kind: 'idle' });
  }

  public terminateAll(): void {
    for (const timer of this.emitTimers.values()) {
      clearTimeout(timer);
    }
    this.emitTimers.clear();
    for (const handle of this.handles.values()) {
      handle.cancel();
    }
    this.handles.clear();
  }

  public applyStreamEvent(
    event: AIStreamEvent,
    cardId: string,
    cardTitle: string,
    payload: AITaskPayload,
  ): void {
    const st = this.states.get(cardId);
    if (!st) return;

    const ensureAssistant = () => {
      if (st.messages.length === 0 || st.messages[st.messages.length - 1].role !== 'assistant') {
        st.messages.push({
          id: crypto.randomUUID(),
          role: 'assistant',
          markdown: '',
          thinkingText: '',
          toolCalls: [],
          timestampMs: Date.now(),
        });
      }
      return st.messages[st.messages.length - 1];
    };

    switch (event.type) {
      case 'session_started':
        st.sessionId = event.sessionId;
        break;
      case 'raw_line':
        st.rawLines.push(event.line);
        if (st.rawLines.length > 4000) st.rawLines.splice(0, st.rawLines.length - 4000);
        break;
      case 'thinking_delta': {
        const msg = ensureAssistant();
        msg.thinkingText += event.text;
        st.statusSubtitle = 'Thinking…';
        break;
      }
      case 'tool_started': {
        const msg = ensureAssistant();
        if (msg.markdown.length > 0) this.needsParagraphBreak.add(cardId);
        msg.toolCalls.push({
          id: event.id,
          name: event.name,
          summary: event.summary,
          outputPreview: '',
          isFinished: false,
          isError: false,
        });
        st.statusSubtitle = `Using ${event.name}…`;
        break;
      }
      case 'tool_finished': {
        const msg = ensureAssistant();
        if (msg.markdown.length > 0) this.needsParagraphBreak.add(cardId);
        const found = msg.toolCalls.find((t) => t.id === event.id);
        if (found) {
          found.outputPreview = event.outputPreview;
          found.isFinished = true;
          found.isError = event.isError;
        }
        break;
      }
      case 'assistant_delta': {
        const msg = ensureAssistant();
        if (
          this.needsParagraphBreak.delete(cardId) &&
          msg.markdown.length > 0 &&
          !msg.markdown.endsWith('\n') &&
          !event.text.startsWith('\n')
        ) {
          msg.markdown += '\n\n';
        }
        msg.markdown += event.text;
        st.statusSubtitle = 'Writing answer…';
        break;
      }
      case 'permission_requested': {
        const wasAlreadyNeedsInput = st.status === 'needs_input';
        if (!st.pendingApprovals.some((r) => r.id === event.request.id)) {
          st.pendingApprovals.push(event.request);
        }
        st.pendingApproval = st.pendingApprovals[0] ?? null;
        st.status = 'needs_input';
        st.statusSubtitle =
          st.pendingApprovals.length > 1
            ? `Needs approval (${st.pendingApprovals.length} queued): ${st.pendingApprovals[0].toolName}`
            : `Needs approval: ${event.request.toolName}`;
        if (!wasAlreadyNeedsInput && (payload.notifyMode === 'finished_or_input' || payload.notifyMode === 'input_only')) {
          this.postNotification(
            cardId,
            `“${cardTitle}” needs your approval`,
            `Tool: ${event.request.toolName} — ${event.request.details.slice(0, 120)}`,
          );
        }
        break;
      }
      case 'turn_completed': {
        const completedHandle = this.handles.get(cardId);
        if (completedHandle) {
          this.handles.delete(cardId);
          completedHandle.cancel();
        }
        this.needsParagraphBreak.delete(cardId);
        this.reconcileOpenToolCalls(st, false, 'Completed');
        const msg = ensureAssistant();
        if (event.finalMarkdown && !msg.markdown) {
          msg.markdown = event.finalMarkdown;
        }
        st.lastCompletedMarkdown = msg.markdown;
        st.status = 'completed';
        st.pendingApproval = null;
        st.pendingApprovals = [];
        st.statusSubtitle = 'Ready';
        st.hasUnreadResult = this.openResultCardId !== cardId;
        if (payload.notifyMode === 'finished_or_input') {
          const firstLine = msg.markdown.split(/\r?\n/)[0] || 'Task completed.';
          this.postNotification(cardId, `“${cardTitle}” finished`, firstLine.slice(0, 140));
        }
        if (payload.deliveryMode === 'auto_copy_paste' && msg.markdown) {
          const ownHwnds = this.callbacks.getOwnHwnds?.() ?? this.callbacks.getOwnOverlayHwnd();
          const safe = shouldPerformWindowsAutoPaste(
            this.originatingHwnds.get(cardId) ?? null,
            this.callbacks.getCurrentForegroundHwnd(),
            ownHwnds,
          );
          this.callbacks.onAutoCopyOrPasteResult(cardTitle, msg.markdown, safe);
        }
        break;
      }
      case 'turn_failed': {
        const failedHandle = this.handles.get(cardId);
        if (failedHandle) {
          this.handles.delete(cardId);
          failedHandle.cancel();
        }
        this.needsParagraphBreak.delete(cardId);
        this.reconcileOpenToolCalls(st, true, 'Interrupted');
        st.status = 'failed';
        st.pendingApproval = null;
        st.pendingApprovals = [];
        st.errorMessage = event.errorMessage;
        st.statusSubtitle = 'Failed';
        st.hasUnreadResult = this.openResultCardId !== cardId;
        // Drop empty trailing assistant placeholder so follow-ups never send empty assistant turns to Anthropic
        const lastMsg = st.messages[st.messages.length - 1];
        if (lastMsg && lastMsg.role === 'assistant' && !lastMsg.markdown.trim() && !lastMsg.thinkingText.trim() && lastMsg.toolCalls.length === 0) {
          st.messages.pop();
        }
        if (payload.notifyMode === 'finished_or_input') {
          this.postNotification(cardId, `“${cardTitle}” failed`, event.errorMessage.slice(0, 140));
        }
        break;
      }
    }

    const isHighFrequencyDelta =
      event.type === 'assistant_delta' ||
      event.type === 'thinking_delta' ||
      event.type === 'raw_line';
    if (isHighFrequencyDelta) {
      this.scheduleCoalescedEmit(cardId);
    } else {
      this.emitState(st);
    }
  }

  private async launchExecution(
    card: Card,
    payload: AITaskPayload,
    promptText: string,
    workingDirectoryOverride: string | null,
    isFollowUp: boolean,
    expectedGeneration: number,
  ): Promise<void> {
    const isStale = () => this.runGeneration.get(card.id) !== expectedGeneration;

    if (payload.providerId.startsWith('agent:')) {
      const st = this.states.get(card.id);
      if (!st || isStale()) return;

      // Verify CLI readiness BEFORE creating a Git worktree so missing CLIs never leave orphan worktrees on disk.
      let agent = this.registry.findDetectedAgent(payload.providerId);
      if (!agent) {
        await this.registry.refreshAll();
        if (isStale()) return;
        agent = this.registry.findDetectedAgent(payload.providerId);
      }
      if (!agent || agent.availability !== 'ready') {
        this.applyStreamEvent(
          { type: 'turn_failed', errorMessage: `CLI agent (${payload.providerId}) is not ready. Check Settings → AI & Agents.` },
          card.id,
          card.title,
          payload,
        );
        return;
      }

      let effectiveDir = (workingDirectoryOverride || payload.workingDirectory || '~').trim() || '~';
      if (payload.worktreeMode === 'isolated_worktree' && !st.worktree) {
        try {
          const wt = await this.worktreeManager.createWorktree({
            projectDirectory: effectiveDir,
            cardId: card.id,
            cardTitle: card.title,
            baseBranch: payload.baseBranch,
            branchPattern: payload.branchPattern,
            copyUntrackedEnv: payload.copyUntrackedEnv,
            setupCommand: payload.setupCommand,
          });
          st.worktree = wt;
          if (isStale()) {
            // Stop/Clean Up happened while worktree was being created; do not spawn an orphan agent process!
            return;
          }
          st.statusSubtitle = `Running in ${wt.branchName}…`;
          this.emitState(st);
          effectiveDir = wt.worktreePath;
        } catch (err) {
          if (isStale()) return;
          this.applyStreamEvent(
            { type: 'turn_failed', errorMessage: err instanceof Error ? err.message : String(err) },
            card.id,
            card.title,
            payload,
          );
          return;
        }
      } else if (st.worktree) {
        effectiveDir = st.worktree.worktreePath;
      }

      if (isStale()) return;

      const handle = launchWindowsCLITask({
        agent,
        modelId: payload.modelId,
        workingDirectory: effectiveDir,
        prompt: promptText,
        systemInstructions: isFollowUp ? '' : payload.systemInstructions,
        permissionMode: payload.permissionMode,
        resumeSessionId: isFollowUp ? st.sessionId : null,
        customProfile: this.registry.findCustomProfile(payload.providerId),
        onEvent: (ev) => {
          if (!isStale()) this.applyStreamEvent(ev, card.id, card.title, payload);
        },
        onExit: (code, stderr) => {
          if (isStale()) return;
          const current = this.states.get(card.id);
          if (!current || (current.status !== 'running' && current.status !== 'needs_input')) return;
          if (code === 0) {
            this.applyStreamEvent({ type: 'turn_completed', finalMarkdown: '' }, card.id, card.title, payload);
          } else {
            this.applyStreamEvent(
              { type: 'turn_failed', errorMessage: stderr.trim().slice(0, 300) || `Agent exited with code ${code}.` },
              card.id,
              card.title,
              payload,
            );
          }
        },
      });
      this.handles.set(card.id, handle);
      return;
    }

    if (isStale()) return;

    // Direct API / Ollama — filter empty turns and coalesce adjacent same-role turns so Anthropic never returns HTTP 400
    const st = this.states.get(card.id);
    const rawHistory: DirectChatTurn[] = (st?.messages ?? [])
      .slice(0, -1)
      .map((m) => ({ role: m.role, content: m.markdown }));
    const history: DirectChatTurn[] = [];
    for (const turn of rawHistory) {
      if (!turn.content.trim()) continue;
      const prev = history[history.length - 1];
      if (prev && prev.role === turn.role) {
        prev.content = `${prev.content}\n\n${turn.content}`;
      } else {
        history.push({ ...turn });
      }
    }

    const handle = startDirectLLMStream({
      providerId: payload.providerId,
      modelId: payload.modelId,
      systemInstructions: payload.systemInstructions,
      history,
      apiKey: this.registry.readApiKey(payload.providerId),
      ollamaBaseURL: this.registry.getOllamaBaseURL(),
      customOpenAIBaseURL: this.registry.getCustomOpenAIBaseURL(),
      onEvent: (ev) => {
        if (!isStale()) this.applyStreamEvent(ev, card.id, card.title, payload);
      },
    });
    this.handles.set(card.id, handle);
  }

  private clearPendingEmitTimer(cardId: string): void {
    const existing = this.emitTimers.get(cardId);
    if (existing) {
      clearTimeout(existing);
      this.emitTimers.delete(cardId);
    }
  }

  private scheduleCoalescedEmit(cardId: string): void {
    if (this.emitTimers.has(cardId)) return;
    const timer = setTimeout(() => {
      this.emitTimers.delete(cardId);
      const st = this.states.get(cardId);
      if (st) this.emitState(st);
    }, 50);
    timer.unref?.();
    this.emitTimers.set(cardId, timer);
  }

  private emitState(st: AITaskRunState): void {
    this.clearPendingEmitTimer(st.cardId);
    const badge: CardRuntimeBadgeState =
      st.status === 'needs_input'
        ? { kind: 'needsInput', prompt: st.pendingApproval?.toolName ?? 'Approval required' }
        : st.status === 'running'
          ? { kind: 'running', detail: st.statusSubtitle || null }
          : st.status === 'failed'
            ? { kind: 'failed', message: st.errorMessage ?? 'Task failed' }
            : st.status === 'completed'
              ? { kind: 'completed', unread: st.hasUnreadResult }
              : { kind: 'idle' };
    this.callbacks.onStateChanged(
      { ...st, messages: [...st.messages], pendingApprovals: [...st.pendingApprovals], rawLines: [...st.rawLines] },
      badge,
    );
  }

  private postNotification(cardId: string, title: string, body: string): void {
    try {
      if (!Notification?.isSupported?.()) return;
      const n = new Notification({ title, body });
      n.on('click', () => this.callbacks.onNotificationOpenCard(cardId));
      n.show();
    } catch {
      // Ignore in headless/test environments
    }
  }
}

function defaultAITaskPayload(): AITaskPayload {
  return {
    providerId: 'agent:claude-code',
    modelId: 'default',
    promptSegments: [],
    systemInstructions: '',
    rememberLastUsedInputs: false,
    notifyMode: 'finished_or_input',
    deliveryMode: 'open_window_live',
    workingDirectory: '~',
    worktreeMode: 'direct',
    baseBranch: 'main',
    branchPattern: 'summon/{slug}-{ts}',
    copyUntrackedEnv: true,
    setupCommand: '',
    permissionMode: 'interactive',
    expandedFrame: null,
  };
}

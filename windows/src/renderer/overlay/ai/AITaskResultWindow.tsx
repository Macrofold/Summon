// Movable/resizable AI Task Result & Follow-Up Chat Window (`EXP07`, `ai-task-cards.md` §4).
// Registered with `browserManager` WebContentsView occlusion so native webviews never bleed above it.

import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  clampAIOptionsForProvider,
  extractChecklistItemsFromMarkdown,
  getAIProviderCapability,
  starterPromptsForProfile,
  suggestedCardTitleFromMarkdown,
  unifiedAITaskPayload,
} from '../../../shared/aiHelpers';
import {
  AIAgentRegistrySnapshotPayload,
  AIGitDiffSnapshot,
  AIWorkspaceDiscoveryResult,
} from '../../../shared/ipcContract';
import { clampedSnappedOrigin } from '../../../shared/geometryAdapter';
import { resolveCard } from '../../../shared/referenceResolver';
import { normalizeForStorage } from '../../../shared/terminalPathNormalizer';
import {
  AIChatPayload,
  AIReasoningEffort,
  AITaskPayload,
  AITaskPermissionMode,
  Card,
  StoredRect,
  cardDisplayTitle,
  newUpperUUID,
} from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { InstantTooltip, PlatformBrandBadge } from '../../components/InstantTooltip';
import { useCanvasStore } from '../../store/useCanvasStore';
import { EdgeResizeOverlay } from '../EdgeResizeOverlay';
import { AIComposerBar } from './AIComposerBar';
import { AIGitDiffSheet } from './AIGitDiffSheet';
import { QuickChatTerminalPane } from './QuickChatTerminalPane';
import { RichAssistantMarkdown } from './RichAssistantMarkdown';

export { extractChecklistItemsFromMarkdown };

export interface AITaskResultWindowProps {
  card: Card;
  onClose: () => void;
}

export const AITaskResultWindow: React.FC<AITaskResultWindowProps> = ({ card, onClose }) => {
  const runState = useCanvasStore((s) => s.aiTaskStatesByCardId[card.id]);
  const developerMode = useCanvasStore((s) => Boolean(s.local?.developerMode));
  const cardsById = useCanvasStore((s) => s.cardsById);
  const profiles = useCanvasStore((s) => s.profiles);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const usableSize = useCanvasStore((s) => s.usableSize);
  const mutate = useCanvasStore((s) => s.mutate);
  const activateCard = useCanvasStore((s) => s.activateCard);
  const showToast = useCanvasStore((s) => s.showToast);
  const isFocusedSurface = useCanvasStore(
    (s) => s.focusedSurface.kind === 'aiTaskWindow' && s.focusedSurface.cardId === card.id
  );

  const [showRawLog, setShowRawLog] = useState(false);
  const [chatViewMode, setChatViewMode] = useState<'structured' | 'terminal'>('structured');
  const [terminalRestartNonce, setTerminalRestartNonce] = useState(0);
  const [registry, setRegistry] = useState<AIAgentRegistrySnapshotPayload | null>(null);
  const [discovery, setDiscovery] = useState<AIWorkspaceDiscoveryResult | null>(null);
  const [gitDiff, setGitDiff] = useState<AIGitDiffSnapshot | null>(null);
  const [diffLoading, setDiffLoading] = useState(false);
  const [diffSheetOpen, setDiffSheetOpen] = useState(false);
  const [expandedThinkingIds, setExpandedThinkingIds] = useState<Record<string, boolean>>({});
  const [expandedToolGroupIds, setExpandedToolGroupIds] = useState<Record<string, boolean>>({});
  const [replyDraft, setReplyDraft] = useState('');
  const [dirtyConfirm, setDirtyConfirm] = useState<{
    branchName: string;
    dirtyCount: number;
    unmergedCount: number;
  } | null>(null);
  const scrollContainerRef = useRef<HTMLDivElement | null>(null);
  const windowElRef = useRef<HTMLDivElement | null>(null);
  const isNearBottomRef = useRef(true);

  const unified = useMemo(() => unifiedAITaskPayload(card), [card]);
  const isQuickChat = card.cardType === 'ai_chat';
  const capability = useMemo(
    () => getAIProviderCapability(unified.providerId, unified.modelId),
    [unified.providerId, unified.modelId]
  );
  const effectiveDir = runState?.worktree?.worktreePath || unified.workingDirectory || '~';
  const activeProfile = useMemo(
    () => profiles.find((p) => p.id === card.profileId) ?? profiles.find((p) => p.id === activeProfileId),
    [profiles, card.profileId, activeProfileId]
  );
  const profileCards = useMemo(
    () => Object.values(cardsById).filter((c) => c.profileId === card.profileId && c.id !== card.id),
    [cardsById, card.profileId, card.id]
  );
  const starterPrompts = useMemo(
    () => starterPromptsForProfile(activeProfile?.name ?? '', Boolean(discovery?.isGitRepo)),
    [activeProfile?.name, discovery?.isGitRepo]
  );

  // If user switches provider to a non-CLI model while viewing Terminal tab, switch back to Structured cleanly.
  useEffect(() => {
    if (!capability.supportsTerminalChat && chatViewMode === 'terminal') {
      setChatViewMode('structured');
    }
  }, [capability.supportsTerminalChat, chatViewMode]);

  useEffect(() => {
    let cancelled = false;
    void window.summon.aiGetRegistry?.().then((r) => {
      if (!cancelled && r) setRegistry(r);
    });
    return () => {
      cancelled = true;
    };
  }, []);

  const refreshGitDiff = useCallback(async () => {
    if (!effectiveDir) return;
    setDiffLoading(true);
    try {
      const snap = await window.summon.aiGitInspectDiff?.(effectiveDir);
      setGitDiff(snap ?? null);
    } catch {
      setGitDiff(null);
    } finally {
      setDiffLoading(false);
    }
  }, [effectiveDir]);

  useEffect(() => {
    let cancelled = false;
    void window.summon.aiDiscoverWorkspace?.(effectiveDir).then((res) => {
      if (!cancelled && res) setDiscovery(res);
    }).catch(() => null);
    void refreshGitDiff();
    return () => {
      cancelled = true;
    };
  }, [effectiveDir, refreshGitDiff]);

  const status = runState?.status ?? 'idle';
  const prevStatusRef = useRef(status);
  useEffect(() => {
    if (prevStatusRef.current === 'running' && status !== 'running') {
      void refreshGitDiff();
    }
    prevStatusRef.current = status;
  }, [status, refreshGitDiff]);

  // Escape layering: close Git Diff Sheet first before OverlayRoot closes AITaskResultWindow.
  useEffect(() => {
    if (!diffSheetOpen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        setDiffSheetOpen(false);
      }
    };
    window.addEventListener('keydown', onKeyDown, true);
    return () => window.removeEventListener('keydown', onKeyDown, true);
  }, [diffSheetOpen]);

  const refreshRegistry = async () => {
    const refreshed = await window.summon.aiRefreshRegistry?.();
    if (refreshed) setRegistry(refreshed);
  };

  const patchCardAIOptions = useCallback(
    async (patch: {
      providerId?: string;
      modelId?: string;
      permissionMode?: AITaskPermissionMode;
      reasoningEffort?: AIReasoningEffort;
      workingDirectory?: string;
      expandedFrame?: StoredRect;
    }) => {
      if (card.cardType === 'ai_chat') {
        const prev = (card.typePayload as AIChatPayload | null) ?? {
          providerId: unified.providerId,
          modelId: unified.modelId,
          workingDirectory: unified.workingDirectory,
          worktreeMode: unified.worktreeMode === 'isolated_worktree' ? 'isolated_worktree' : 'off',
          baseBranch: unified.baseBranch,
          copyUntrackedEnv: unified.copyUntrackedEnv,
          initialPrompt: '',
          notifyOnIdlePrompt: unified.notifyMode !== 'off',
          expandedFrame: unified.expandedFrame,
        };
        const next: AIChatPayload = { ...prev, ...patch };
        if (patch.providerId !== undefined || patch.modelId !== undefined) {
          const clamped = clampAIOptionsForProvider(
            next.providerId,
            next.modelId,
            next.permissionMode ?? 'interactive',
            next.reasoningEffort ?? 'default'
          );
          next.permissionMode = clamped.permissionMode;
          next.reasoningEffort = clamped.reasoningEffort;
        }
        await mutate({
          type: 'updateCard',
          cardId: card.id,
          patch: { typePayload: next },
        });
      } else {
        const prev = (card.typePayload as AITaskPayload | null) ?? unified;
        const next: AITaskPayload = { ...prev, ...patch };
        if (patch.providerId !== undefined || patch.modelId !== undefined) {
          const clamped = clampAIOptionsForProvider(
            next.providerId,
            next.modelId,
            next.permissionMode,
            next.reasoningEffort ?? 'default'
          );
          next.permissionMode = clamped.permissionMode;
          next.reasoningEffort = clamped.reasoningEffort;
        }
        await mutate({
          type: 'updateCard',
          cardId: card.id,
          patch: { typePayload: next },
        });
      }
    },
    [card.cardType, card.id, card.typePayload, mutate, unified]
  );

  const handleTranscriptScroll = (e: React.UIEvent<HTMLDivElement>) => {
    const el = e.currentTarget;
    isNearBottomRef.current = el.scrollHeight - el.scrollTop - el.clientHeight < 48;
  };

  const isBusy = status === 'running' || status === 'needs_input';
  const messages = runState?.messages ?? [];
  const rawLines = runState?.rawLines ?? [];
  const pendingApprovals =
    runState?.pendingApprovals && runState.pendingApprovals.length > 0
      ? runState.pendingApprovals
      : runState?.pendingApproval
        ? [runState.pendingApproval]
        : [];
  const pendingApproval = pendingApprovals[0] ?? null;
  const effectiveShowRawLog = developerMode && showRawLog && chatViewMode === 'structured';

  const diffSummary = useMemo(() => {
    if (!gitDiff || gitDiff.files.length === 0) return null;
    let adds = 0;
    let dels = 0;
    for (const f of gitDiff.files) {
      adds += f.additions;
      dels += f.deletions;
    }
    return { count: gitDiff.files.length, adds, dels };
  }, [gitDiff]);

  useEffect(() => {
    const el = scrollContainerRef.current;
    if (el && isNearBottomRef.current) {
      el.scrollTop = el.scrollHeight;
    }
  }, [messages.length, messages[messages.length - 1]?.markdown.length, rawLines.length, showRawLog, chatViewMode]);

  const handleSubmitComposer = async (req: {
    displayText: string;
    expandedPrompt: string;
    attachedFilePaths: string[];
  }) => {
    if (isBusy) return;
    await window.summon.aiTaskFollowUp(card.id, req.displayText, {
      expandedPrompt: req.expandedPrompt,
      attachedFilePaths: req.attachedFilePaths,
    });
  };

  const handlePickWorkingDirectory = async () => {
    const picked = await window.summon.pickDirectory(effectiveDir);
    if (!picked) return;
    const cfg = await window.summon.termResolveConfig(card.id).catch(() => null);
    const normalized = cfg?.homeDirectory ? normalizeForStorage(picked, cfg.homeDirectory) : picked;
    // Clear any stale per-device terminal directory override so the picked folder takes effect immediately
    const existingOverride = useCanvasStore.getState().local.cardLocalOverrides[card.id];
    if (existingOverride?.terminalDirectoryOverride) {
      const nextOverride = { ...existingOverride, terminalDirectoryOverride: null };
      await mutate({ type: 'setCardLocalOverride', cardId: card.id, override: nextOverride });
    }
    await patchCardAIOptions({ workingDirectory: normalized });
    showToast(`Working folder set to ${normalized}`, 'info');
  };

  const handleResolveCardText = async (targetCardId: string): Promise<string | null> => {
    try {
      const rt = await window.summon.aiGetRuntimeOutputs?.().catch(() => undefined);
      const res = resolveCard(targetCardId, card.profileId, cardsById, {
        runtimeOutputs: rt,
        escapeUntrustedPlaceholders: false,
      });
      return res.ok ? res.text : null;
    } catch {
      return null;
    }
  };

  const handleCleanUp = async () => {
    try {
      const inspection = await window.summon.aiTaskInspectWorktree(card.id);
      if (inspection && !inspection.status.isClean) {
        setDirtyConfirm({
          branchName: inspection.info.branchName,
          dirtyCount: inspection.status.dirtyFiles.length,
          unmergedCount: inspection.status.unmergedCommits.length,
        });
        return;
      }
      await window.summon.aiTaskCleanUp(card.id, { force: false, keepBranch: false });
      if (isQuickChat) {
        await window.summon.termTerminate(card.id).catch(() => null);
      }
      onClose();
    } catch (err) {
      showToast(err instanceof Error ? err.message : 'Could not clean up AI session.', 'error');
    }
  };

  const [liveFrame, setLiveFrame] = useState<StoredRect | null>(null);
  const dragRef = useRef<{
    startX: number;
    startY: number;
    ox: number;
    oy: number;
    latest: { x: number; y: number };
  } | null>(null);

  const baseWidth = Math.min(Math.max(540, unified.expandedFrame?.width ?? 740), Math.max(540, usableSize.width - 24));
  const baseHeight = Math.min(Math.max(420, unified.expandedFrame?.height ?? 580), Math.max(420, usableSize.height - 24));
  const defaultX = Math.max(12, Math.round((usableSize.width - baseWidth) / 2));
  const defaultY = Math.max(56, Math.round((usableSize.height - baseHeight) / 2));
  const baseX = Math.min(Math.max(12, unified.expandedFrame?.x ?? defaultX), Math.max(12, usableSize.width - baseWidth - 12));
  const baseY = Math.min(Math.max(12, unified.expandedFrame?.y ?? defaultY), Math.max(12, usableSize.height - baseHeight - 12));

  const activeFrame: StoredRect = liveFrame ?? { x: baseX, y: baseY, width: baseWidth, height: baseHeight };

  const saveOutputAsScratchpad = async (markdown: string) => {
    const trimmed = markdown.trim();
    if (!trimmed) return;
    const suggested = suggestedCardTitleFromMarkdown(trimmed, `${card.title.trim() || 'AI Note'} — Note`);
    const created = await mutate({
      type: 'createCard',
      cardType: 'scratchpad',
      usableSize,
      initialTitle: suggested,
      initialPatch: {
        typePayload: { markdown: trimmed, isLocked: false },
      },
    });
    if (created.ok) {
      showToast('Saved response to Scratchpad card', 'info');
    } else if (created.error) {
      showToast(created.error, 'error');
    }
  };

  const saveOutputAsSnippet = async (markdown: string) => {
    const trimmed = markdown.trim();
    if (!trimmed) return;
    const suggested = suggestedCardTitleFromMarkdown(trimmed, `${card.title.trim() || 'AI'} Snippet`);
    const created = await mutate({
      type: 'createCard',
      cardType: 'snippet',
      usableSize,
      initialTitle: suggested,
      initialPatch: {
        segments: [{ type: 'text', text: trimmed }],
      },
    });
    if (created.ok) {
      showToast(`Saved Snippet “${suggested}”`, 'info');
    } else if (created.error) {
      showToast(created.error, 'error');
    }
  };

  const turnOutputIntoChecklist = async (markdown: string) => {
    const extracted = extractChecklistItemsFromMarkdown(markdown);
    if (extracted.length === 0) {
      showToast('No bullet or numbered steps found in that response.', 'info');
      return;
    }
    const baseTitle = card.title.trim() || 'AI Checklist';
    const nowMs = Date.now();
    const created = await mutate({
      type: 'createCard',
      cardType: 'checklist',
      usableSize,
      initialTitle: `${baseTitle} — Tasks`,
      initialPatch: {
        typePayload: {
          items: extracted.map((item) => ({
            id: newUpperUUID(),
            text: item.text,
            isChecked: item.isChecked,
            updatedAtMs: nowMs,
          })),
          outputSeparator: 'single_newline',
        },
      },
    });
    if (created.ok) {
      showToast(`Created Checklist (${extracted.length} items)`, 'info');
    } else if (created.error) {
      showToast(created.error, 'error');
    }
  };

  return (
      <div
        ref={windowElRef}
        className="summon-panel"
        style={{
          position: 'fixed',
          left: 0,
          top: 0,
          transform: `translate3d(${activeFrame.x}px, ${activeFrame.y}px, 0)`,
          width: activeFrame.width,
          height: activeFrame.height,
          zIndex: 640,
          display: 'flex',
          flexDirection: 'column',
          overflow: 'hidden',
          boxShadow: isFocusedSurface
            ? '0 22px 54px rgba(0, 0, 0, 0.56), 0 4px 14px rgba(0, 0, 0, 0.32)'
            : '0 8px 22px rgba(0, 0, 0, 0.24)',
        }}
        onPointerDown={(e) => {
          e.stopPropagation();
          useCanvasStore.getState().focusSurface({ kind: 'aiTaskWindow', cardId: card.id });
        }}
      >
        {/* Draggable Header Chrome */}
        <div
          style={{
            padding: '10px 14px',
            background: 'var(--bg-header)',
            borderBottom: '1px solid var(--border)',
            display: 'flex',
            alignItems: 'center',
            gap: 8,
            cursor: 'grab',
            userSelect: 'none',
            opacity: isFocusedSurface ? 1 : 0.72,
          }}
          onPointerDown={(e) => {
            if (e.button !== 0 || (e.target as HTMLElement).closest('button, input, select')) return;
            e.stopPropagation();
            e.currentTarget.setPointerCapture(e.pointerId);
            dragRef.current = {
              startX: e.clientX,
              startY: e.clientY,
              ox: activeFrame.x,
              oy: activeFrame.y,
              latest: { x: activeFrame.x, y: activeFrame.y },
            };
          }}
          onPointerMove={(e) => {
            const d = dragRef.current;
            if (!d) return;
            const shouldSnap = !(useCanvasStore.getState().shiftHeld || e.shiftKey);
            const snapped = clampedSnappedOrigin(
              { x: d.ox + (e.clientX - d.startX), y: d.oy + (e.clientY - d.startY) },
              { width: activeFrame.width, height: activeFrame.height },
              usableSize,
              shouldSnap,
              12
            );
            d.latest = { x: snapped.x, y: snapped.y };
            useCanvasStore.getState().setActiveSnapGuide(shouldSnap ? { x: snapped.x, y: snapped.y } : null);
            if (windowElRef.current) {
              windowElRef.current.style.transform = `translate3d(${snapped.x}px, ${snapped.y}px, 0)`;
            }
          }}
          onPointerUp={(e) => {
            const d = dragRef.current;
            if (!d) return;
            dragRef.current = null;
            useCanvasStore.getState().setActiveSnapGuide(null);
            try { e.currentTarget.releasePointerCapture(e.pointerId); } catch {}
            const nextRect: StoredRect = {
              x: d.latest.x,
              y: d.latest.y,
              width: activeFrame.width,
              height: activeFrame.height,
            };
            setLiveFrame(nextRect);
            void patchCardAIOptions({ expandedFrame: nextRect }).finally(() => setLiveFrame(null));
          }}
          onPointerCancel={(e) => {
            if (!dragRef.current) return;
            dragRef.current = null;
            useCanvasStore.getState().setActiveSnapGuide(null);
            if (windowElRef.current) {
              windowElRef.current.style.transform = `translate3d(${activeFrame.x}px, ${activeFrame.y}px, 0)`;
            }
            try { e.currentTarget.releasePointerCapture(e.pointerId); } catch {}
          }}
        >
          <InstantTooltip label="Close window (Esc)">
            <button type="button" className="summon-icon-btn" onClick={onClose}>
              <IconGlyph lucideName="X" size={14} />
            </button>
          </InstantTooltip>

          <PlatformBrandBadge providerId={unified.providerId} size={20} />

          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontWeight: 700, fontSize: 13.5, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
              {cardDisplayTitle(card)}
            </div>
            <div style={{ fontSize: 11, color: 'var(--text-secondary)', display: 'flex', gap: 6, alignItems: 'center', flexWrap: 'wrap' }}>
              {(runState?.worktree?.branchName || discovery?.branchName) && (
                <span style={{ padding: '1px 6px', borderRadius: 99, background: 'var(--bg-subtle)', border: '1px solid var(--border)', fontFamily: 'var(--font-mono)' }}>
                  ⎇ {runState?.worktree?.branchName || discovery?.branchName}
                </span>
              )}
              <span>{runState?.statusSubtitle || (isQuickChat && status === 'idle' ? 'Ready to chat' : status)}</span>
            </div>
          </div>

          {diffSummary && (
            <button
              type="button"
              className="summon-btn"
              style={{ padding: '3px 8px', fontSize: 11, fontFamily: 'var(--font-mono)', display: 'inline-flex', gap: 5, alignItems: 'center' }}
              title="Inspect line-annotated Git diff & review changes"
              onClick={() => setDiffSheetOpen(true)}
            >
              <span>Changes ({diffSummary.count})</span>
              <span style={{ color: '#22c55e' }}>+{diffSummary.adds}</span>
              <span style={{ color: '#f87171' }}>-{diffSummary.dels}</span>
            </button>
          )}

          {isQuickChat && capability.supportsTerminalChat && (
            <div style={{ display: 'flex', gap: 3 }}>
              <button
                type="button"
                className={`summon-btn${chatViewMode === 'structured' ? ' primary' : ''}`}
                style={{ padding: '3px 8px', fontSize: 11 }}
                onClick={() => setChatViewMode('structured')}
              >
                Chat
              </button>
              <button
                type="button"
                className={`summon-btn${chatViewMode === 'terminal' ? ' primary' : ''}`}
                style={{ padding: '3px 8px', fontSize: 11 }}
                onClick={() => setChatViewMode('terminal')}
              >
                Terminal
              </button>
            </div>
          )}

          {developerMode && chatViewMode === 'structured' && (
            <div style={{ display: 'flex', gap: 3 }}>
              <button
                type="button"
                className={`summon-btn${!effectiveShowRawLog ? ' primary' : ''}`}
                style={{ padding: '3px 7px', fontSize: 11 }}
                onClick={() => setShowRawLog(false)}
              >
                Clean
              </button>
              <button
                type="button"
                className={`summon-btn${effectiveShowRawLog ? ' primary' : ''}`}
                style={{ padding: '3px 7px', fontSize: 11 }}
                onClick={() => setShowRawLog(true)}
              >
                Raw
              </button>
            </div>
          )}

          {chatViewMode === 'terminal' ? (
            <button
              type="button"
              className="summon-btn"
              style={{ padding: '3px 8px', fontSize: 11 }}
              onClick={() => setTerminalRestartNonce((n) => n + 1)}
            >
              New Session
            </button>
          ) : isBusy ? (
            <button type="button" className="summon-btn danger" style={{ padding: '3px 8px', fontSize: 11 }} onClick={() => void window.summon.aiTaskStop(card.id)}>
              Stop
            </button>
          ) : isQuickChat ? (
            messages.length > 0 && (
              <button
                type="button"
                className="summon-btn"
                style={{ padding: '3px 8px', fontSize: 11 }}
                onClick={() => void window.summon.aiTaskClearConversation(card.id)}
              >
                New Chat
              </button>
            )
          ) : (
            <div style={{ display: 'flex', gap: 4 }}>
              {messages.length > 0 && (
                <button
                  type="button"
                  className="summon-btn"
                  style={{ padding: '3px 8px', fontSize: 11 }}
                  onClick={() => void window.summon.aiTaskClearConversation(card.id)}
                >
                  New Chat
                </button>
              )}
              {unified.promptSegments.some((s) => s.type === 'reference' || s.text.trim().length > 0) && (
                <button
                  type="button"
                  className="summon-btn"
                  style={{ padding: '3px 8px', fontSize: 11 }}
                  onClick={() => void activateCard(card.id, { forceNewAITaskRun: true })}
                >
                  Run Again
                </button>
              )}
            </div>
          )}

          <button type="button" className="summon-icon-btn" title="Pin card" onClick={() => void window.summon.pinToggle(card.id)}>
            <IconGlyph lucideName="Pin" size={13} />
          </button>

          <button type="button" className="summon-icon-btn" title="Clean Up session & worktree" onClick={() => void handleCleanUp()}>
            <IconGlyph lucideName="Trash2" size={13} />
          </button>
        </div>

        {/* Dirty Worktree Confirmation Bar */}
        {dirtyConfirm && (
          <div
            style={{
              padding: '10px 14px',
              background: 'rgba(239, 68, 68, 0.12)',
              borderBottom: '1px solid rgba(239, 68, 68, 0.4)',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'space-between',
              gap: 10,
              flexWrap: 'wrap',
            }}
          >
            <span style={{ fontSize: 12 }}>
              Worktree <strong>{dirtyConfirm.branchName}</strong> has {dirtyConfirm.dirtyCount} modified file(s) and{' '}
              {dirtyConfirm.unmergedCount} unmerged commit(s).
            </span>
            <div style={{ display: 'flex', gap: 6 }}>
              {dirtyConfirm.dirtyCount === 0 && (
                <button
                  type="button"
                  className="summon-btn"
                  onClick={async () => {
                    try {
                      await window.summon.aiTaskCleanUp(card.id, { force: true, keepBranch: true });
                      setDirtyConfirm(null);
                      onClose();
                    } catch (err) {
                      showToast(err instanceof Error ? err.message : 'Clean up failed.', 'error');
                    }
                  }}
                >
                  Keep Branch
                </button>
              )}
              <button
                type="button"
                className="summon-btn"
                style={{ color: '#ef4444' }}
                onClick={async () => {
                  try {
                    await window.summon.aiTaskCleanUp(card.id, { force: true, keepBranch: false });
                    setDirtyConfirm(null);
                    onClose();
                  } catch (err) {
                    showToast(err instanceof Error ? err.message : 'Clean up failed.', 'error');
                  }
                }}
              >
                Discard &amp; Delete
              </button>
              <button type="button" className="summon-btn" onClick={() => setDirtyConfirm(null)}>
                Cancel
              </button>
            </div>
          </div>
        )}

        {/* Body */}
        {chatViewMode === 'terminal' ? (
          <QuickChatTerminalPane card={card} restartNonce={terminalRestartNonce} />
        ) : effectiveShowRawLog ? (
          <div
            ref={scrollContainerRef}
            onScroll={handleTranscriptScroll}
            style={{
              flex: 1,
              overflowY: 'auto',
              padding: 12,
              background: '#0f111a',
              color: '#c0caf5',
              fontFamily: 'monospace',
              fontSize: 11.5,
              whiteSpace: 'pre-wrap',
            }}
          >
            {rawLines.length === 0 ? 'No raw output lines yet.' : rawLines.join('\n')}
          </div>
        ) : (
          <div
            ref={scrollContainerRef}
            onScroll={handleTranscriptScroll}
            style={{ flex: 1, overflowY: 'auto', padding: 14, display: 'flex', flexDirection: 'column', gap: 12 }}
          >
            {runState?.errorMessage && (
              <div
                style={{
                  padding: 10,
                  borderRadius: 8,
                  background: 'rgba(239, 68, 68, 0.12)',
                  border: '1px solid rgba(239, 68, 68, 0.45)',
                  color: '#ef4444',
                  fontSize: 12.5,
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'space-between',
                  gap: 10,
                }}
              >
                <span style={{ flex: 1, minWidth: 0 }}>{runState.errorMessage}</span>
                {messages.some((m) => m.role === 'user') && !isBusy && (
                  <button
                    type="button"
                    className="summon-btn"
                    style={{ fontSize: 11, padding: '3px 8px', flexShrink: 0 }}
                    onClick={() => void window.summon.aiTaskRetryLastTurn?.(card.id)}
                  >
                    Retry
                  </button>
                )}
              </div>
            )}

            {messages.length === 0 && !runState?.errorMessage && (
              <div
                style={{
                  margin: 'auto 0',
                  padding: 16,
                  borderRadius: 12,
                  background: 'var(--bg-subtle)',
                  border: '1px solid var(--border)',
                  display: 'flex',
                  flexDirection: 'column',
                  gap: 10,
                }}
              >
                <div style={{ fontWeight: 700, fontSize: 13.5, fontFamily: 'var(--font-title)' }}>
                  {isQuickChat ? 'Floating AI Command Center' : 'Ready to run'}
                </div>
                <div style={{ fontSize: 12, color: 'var(--text-secondary)', lineHeight: 1.45 }}>
                  Type <code>/</code> for slash commands (<code>/diff</code>, <code>/clipboard</code>, <code>/review</code>, <code>/plan</code>) or{' '}
                  <code>@</code> to reference any card or workspace file — or pick a starter below:
                </div>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                  {starterPrompts.map((starter) => (
                    <button
                      key={starter.title}
                      type="button"
                      className="summon-btn"
                      style={{ fontSize: 11.5, padding: '5px 10px' }}
                      onClick={() => setReplyDraft(starter.prompt)}
                    >
                      ✦ {starter.title}
                    </button>
                  ))}
                </div>
              </div>
            )}

            {messages.map((msg) => {
              const isUser = msg.role === 'user';
              const hasThinking = Boolean(msg.thinkingText.trim());
              const thinkingOpen = Boolean(expandedThinkingIds[msg.id]);
              const tools = msg.toolCalls;
              const toolsCollapsedByDefault = tools.length > 3;
              const toolsExpanded = expandedToolGroupIds[msg.id] ?? !toolsCollapsedByDefault;
              return (
                <div
                  key={msg.id}
                  style={{
                    padding: 11,
                    borderRadius: 10,
                    background: isUser ? 'color-mix(in srgb, var(--accent) 12%, transparent)' : 'var(--bg-subtle)',
                    border: '1px solid var(--border)',
                    display: 'flex',
                    flexDirection: 'column',
                    gap: 8,
                  }}
                >
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
                    <span style={{ fontSize: 11, fontWeight: 700, color: isUser ? 'var(--accent)' : 'var(--text-secondary)' }}>
                      {isUser ? 'You' : 'Assistant'}
                    </span>
                    {!isUser && msg.markdown && (
                      <div style={{ display: 'flex', alignItems: 'center', gap: 5, flexWrap: 'wrap' }}>
                        <button
                          type="button"
                          className="summon-btn"
                          style={{ padding: '2px 7px', fontSize: 11 }}
                          title="Save this answer as a Scratchpad card on the active workspace"
                          onClick={() => void saveOutputAsScratchpad(msg.markdown)}
                        >
                          Save Note
                        </button>
                        <button
                          type="button"
                          className="summon-btn"
                          style={{ padding: '2px 7px', fontSize: 11 }}
                          title="Save this answer as a reusable Snippet card"
                          onClick={() => void saveOutputAsSnippet(msg.markdown)}
                        >
                          Save Snippet
                        </button>
                        <button
                          type="button"
                          className="summon-btn"
                          style={{ padding: '2px 7px', fontSize: 11 }}
                          title="Turn bullet points or steps into a Checklist card on the active workspace"
                          onClick={() => void turnOutputIntoChecklist(msg.markdown)}
                        >
                          → Checklist
                        </button>
                        <button
                          type="button"
                          className="summon-btn"
                          style={{ padding: '2px 7px', fontSize: 11 }}
                          onClick={() => {
                            void window.summon.writePlainClipboard(msg.markdown);
                            showToast('Copied answer');
                          }}
                        >
                          Copy
                        </button>
                      </div>
                    )}
                  </div>

                  {!isUser && hasThinking && (
                    <div
                      style={{
                        borderRadius: 7,
                        border: '1px solid var(--border)',
                        background: 'var(--bg-panel)',
                        padding: '6px 9px',
                      }}
                    >
                      <button
                        type="button"
                        style={{
                          background: 'transparent',
                          border: 'none',
                          padding: 0,
                          fontSize: 11.5,
                          fontWeight: 600,
                          color: 'var(--text-secondary)',
                          display: 'flex',
                          alignItems: 'center',
                          gap: 6,
                        }}
                        onClick={() => setExpandedThinkingIds((prev) => ({ ...prev, [msg.id]: !prev[msg.id] }))}
                      >
                        <span>{thinkingOpen ? '▾' : '▸'}</span>
                        <span>Thinking</span>
                      </button>
                      {thinkingOpen && (
                        <div
                          style={{
                            marginTop: 6,
                            fontSize: 11.5,
                            lineHeight: 1.45,
                            whiteSpace: 'pre-wrap',
                            color: 'var(--text-secondary)',
                            userSelect: 'text',
                          }}
                        >
                          {msg.thinkingText}
                        </div>
                      )}
                    </div>
                  )}

                  {!isUser && tools.length > 0 && (
                    <div
                      style={{
                        borderRadius: 7,
                        border: '1px solid var(--border)',
                        background: 'var(--bg-panel)',
                        padding: '6px 9px',
                        display: 'flex',
                        flexDirection: 'column',
                        gap: 5,
                      }}
                    >
                      <button
                        type="button"
                        style={{
                          background: 'transparent',
                          border: 'none',
                          padding: 0,
                          fontSize: 11.5,
                          fontWeight: 600,
                          color: 'var(--text-secondary)',
                          display: 'flex',
                          alignItems: 'center',
                          gap: 6,
                        }}
                        onClick={() =>
                          setExpandedToolGroupIds((prev) => ({ ...prev, [msg.id]: !toolsExpanded }))
                        }
                      >
                        <span>{toolsExpanded ? '▾' : '▸'}</span>
                        <span>
                          {tools.length === 1 ? '1 tool call' : `${tools.length} tool calls`}
                        </span>
                      </button>
                      {toolsExpanded && (
                        <div style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
                          {tools.map((t) => (
                            <div
                              key={t.id}
                              style={{
                                fontSize: 11.5,
                                fontFamily: 'monospace',
                                color: t.isError ? '#ef4444' : 'var(--text-secondary)',
                                paddingLeft: 8,
                                borderLeft: `2px solid ${t.isError ? '#ef4444' : 'var(--border)'}`,
                              }}
                            >
                              <div>
                                <strong>{t.name}</strong> {t.summary}
                              </div>
                              {t.outputPreview && (
                                <div style={{ opacity: 0.78, whiteSpace: 'pre-wrap', marginTop: 2 }}>
                                  {t.outputPreview}
                                </div>
                              )}
                            </div>
                          ))}
                        </div>
                      )}
                    </div>
                  )}

                  {isUser ? (
                    <div style={{ fontSize: 13, lineHeight: 1.5, whiteSpace: 'pre-wrap', userSelect: 'text' }}>
                      {msg.markdown}
                    </div>
                  ) : msg.markdown ? (
                    <RichAssistantMarkdown
                      markdown={msg.markdown}
                      onCopy={(text, toast) => {
                        void window.summon.writePlainClipboard(text);
                        showToast(toast);
                      }}
                    />
                  ) : (
                    <div style={{ fontSize: 13, lineHeight: 1.5, color: 'var(--text-secondary)' }}>
                      {status === 'running' ? runState?.statusSubtitle || 'Working…' : ''}
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        )}

        {/* Bottom FIFO Pending Approval Dock */}
        {chatViewMode === 'structured' && pendingApproval && (
          <div
            style={{
              padding: '10px 14px',
              background: 'rgba(245, 158, 11, 0.14)',
              borderTop: '1px solid rgba(245, 158, 11, 0.45)',
              display: 'flex',
              flexDirection: 'column',
              gap: 6,
            }}
          >
            <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                <strong style={{ fontSize: 12.5, color: '#f59e0b' }}>
                  Approval Required: {pendingApproval.toolName}
                </strong>
                {pendingApprovals.length > 1 && (
                  <span
                    style={{
                      fontSize: 10.5,
                      fontWeight: 600,
                      color: '#f59e0b',
                      padding: '1px 7px',
                      borderRadius: 99,
                      background: 'rgba(245, 158, 11, 0.2)',
                    }}
                  >
                    1 of {pendingApprovals.length} queued
                  </span>
                )}
              </div>
              <div style={{ display: 'flex', gap: 6 }}>
                <button
                  type="button"
                  className="summon-btn"
                  onClick={() => void window.summon.aiTaskRespondApproval(card.id, pendingApproval.id, false)}
                >
                  Deny
                </button>
                <button
                  type="button"
                  className="summon-btn primary"
                  onClick={() => void window.summon.aiTaskRespondApproval(card.id, pendingApproval.id, true)}
                >
                  Approve
                </button>
                {pendingApprovals.length > 1 && (
                  <button
                    type="button"
                    className="summon-btn primary"
                    onClick={() => void window.summon.aiTaskRespondAllApprovals(card.id, true)}
                  >
                    Approve All ({pendingApprovals.length})
                  </button>
                )}
              </div>
            </div>
            <pre style={{ margin: 0, fontSize: 11, whiteSpace: 'pre-wrap', color: 'var(--text-secondary)' }}>
              {pendingApproval.details}
            </pre>
          </div>
        )}

        {/* Unified Floating Composer Bar */}
        {chatViewMode === 'structured' && (
          <AIComposerBar
            mode={isQuickChat ? 'ai_chat' : 'ai_task'}
            providerId={unified.providerId}
            modelId={unified.modelId}
            permissionMode={unified.permissionMode}
            reasoningEffort={unified.reasoningEffort ?? 'default'}
            workingDirectory={effectiveDir}
            worktreeBranchName={runState?.worktree?.branchName ?? null}
            registry={registry}
            discovery={discovery}
            profileCards={profileCards}
            disabled={isBusy}
            isBusy={isBusy}
            placeholder={
              status === 'needs_input'
                ? 'Approve or deny the pending tool request above first…'
                : 'Message AI… Type / for commands, @ for cards/files (Shift+Enter for newline)'
            }
            draft={replyDraft}
            onDraftChange={setReplyDraft}
            onSubmit={handleSubmitComposer}
            onStop={() => void window.summon.aiTaskStop(card.id)}
            onRefreshRegistry={refreshRegistry}
            onSelectProviderModel={(providerId, modelId) => void patchCardAIOptions({ providerId, modelId })}
            onChangePermissionMode={(permissionMode) => void patchCardAIOptions({ permissionMode })}
            onChangeReasoningEffort={(reasoningEffort) => void patchCardAIOptions({ reasoningEffort })}
            onPickWorkingDirectory={() => void handlePickWorkingDirectory()}
            onOpenDiffSheet={async () => {
              if (gitDiff) {
                setDiffSheetOpen(true);
                return;
              }
              const snap = await window.summon.aiGitInspectDiff?.(effectiveDir).catch(() => null);
              if (snap) {
                setGitDiff(snap);
                setDiffSheetOpen(true);
              } else {
                showToast('Current working folder is not a Git repository.', 'info');
              }
            }}
            onClearConversation={() => void window.summon.aiTaskClearConversation(card.id)}
            onResolveCardText={handleResolveCardText}
            onToast={showToast}
          />
        )}

        {/* Floating Line-Annotated Git Diff Review Sheet */}
        {diffSheetOpen && gitDiff && (
          <AIGitDiffSheet
            snapshot={gitDiff}
            loading={diffLoading}
            isBusy={isBusy}
            onRefresh={() => void refreshGitDiff()}
            onClose={() => setDiffSheetOpen(false)}
            onSendReviewNote={(note) => {
              void handleSubmitComposer({
                displayText: note,
                expandedPrompt: note,
                attachedFilePaths: [],
              });
            }}
            onCopyToast={showToast}
          />
        )}

        <EdgeResizeOverlay
          frame={activeFrame}
          minSize={{ width: 540, height: 420 }}
          usableSize={usableSize}
          onResizePreview={(next) => setLiveFrame(next)}
          onResizeCommit={(final) => {
            setLiveFrame(final);
            void patchCardAIOptions({ expandedFrame: final }).finally(() => setLiveFrame(null));
          }}
        />
      </div>
  );
};

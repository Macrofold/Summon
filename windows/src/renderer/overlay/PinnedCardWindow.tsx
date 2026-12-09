// Floating Tear-Off Pinned Card Window (`EXP08a`) on Windows.
// Rendered when `overlay.html?pinnedCardId=<id>` is opened by `PinnedWindowManager`.
// Supports live embedded Browser (`WebContentsView` attached directly to this pinned BrowserWindow),
// unified AI Quick Chat & AI Task live chat + optional CLI Terminal pane, Ghost Click-Through indicator,
// and Escape handling for inline modals.

import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { formatWindowsAIProviderName, getAIProviderCapability, unifiedAITaskPayload } from '../../shared/aiHelpers';
import { contrastingInkHex, hexToRgba } from '../../shared/colorPalette';
import {
  buildElementSurfaceCss,
  resolveCardAppearance,
} from '../../shared/elementAppearance';
import { BrowserStateEvent } from '../../shared/ipcContract';
import {
  CARD_TYPE_META,
  Card,
  LauncherPayload,
  MacroPayload,
  cardDisplayTitle,
  resolveProfileThemeSettings,
} from '../../shared/types';
import { IconGlyph } from '../components/IconGlyph';
import { InstantTooltip, PlatformBrandBadge } from '../components/InstantTooltip';
import { useCanvasStore } from '../store/useCanvasStore';
import { useResolvedTheme } from '../theme/ThemeProvider';
import { EmbeddedTerminal } from './EmbeddedTerminal';
import { InlineMergeTagFillerModal } from './InlineMergeTagFillerModal';
import { QuickChatTerminalPane } from './ai/QuickChatTerminalPane';
import { RichAssistantMarkdown } from './ai/RichAssistantMarkdown';
import { ChecklistCardBody } from './cards/ChecklistCardBody';
import { FileBoardCardBody } from './cards/FileBoardCardBody';
import { ScratchpadCardBody } from './cards/ScratchpadCardBody';

/** Live embedded Chromium `WebContentsView` hosted inside a pinned BrowserWindow (Gap #4). */
const PinnedBrowserBody: React.FC<{ card: Card; layoutNonce: number }> = ({ card, layoutNonce }) => {
  const browserState = useCanvasStore((s) => s.browserStatesByCardId[card.id]) as BrowserStateEvent | undefined;
  const [addressInput, setAddressInput] = useState(browserState?.url || card.browserURL);
  const [addressFocused, setAddressFocused] = useState(false);
  const viewportHostRef = useRef<HTMLDivElement | null>(null);
  const expandedOnceRef = useRef(false);

  useEffect(() => {
    if (!addressFocused) {
      setAddressInput(browserState?.url || card.browserURL);
    }
  }, [browserState?.url, card.browserURL, addressFocused]);

  const measureAndSync = useCallback(
    (initialExpand: boolean) => {
      const el = viewportHostRef.current;
      if (!el) return;
      const rect = el.getBoundingClientRect();
      if (rect.width < 40 || rect.height < 40) return;
      const stored = {
        x: Math.round(rect.left),
        y: Math.round(rect.top),
        width: Math.round(rect.width),
        height: Math.round(rect.height),
      };
      if (initialExpand || !expandedOnceRef.current) {
        expandedOnceRef.current = true;
        void window.summon.browserExpand(card.id, browserState?.url || card.browserURL, stored);
      } else {
        void window.summon.browserUpdateBounds(card.id, stored);
      }
    },
    [browserState?.url, card.browserURL, card.id]
  );

  useEffect(() => {
    const raf = requestAnimationFrame(() => measureAndSync(true));
    const el = viewportHostRef.current;
    let observer: ResizeObserver | null = null;
    if (el && typeof ResizeObserver !== 'undefined') {
      observer = new ResizeObserver(() => {
        measureAndSync(false);
      });
      observer.observe(el);
    }
    const onResize = () => measureAndSync(false);
    window.addEventListener('resize', onResize);
    return () => {
      cancelAnimationFrame(raf);
      observer?.disconnect();
      window.removeEventListener('resize', onResize);
    };
  }, [measureAndSync]);

  // Re-sync native WebContentsView bounds when header controls (like the Opacity drawer) toggle
  useEffect(() => {
    const raf = requestAnimationFrame(() => measureAndSync(false));
    return () => cancelAnimationFrame(raf);
  }, [layoutNonce, measureAndSync]);

  return (
    <div style={{ flex: 1, minHeight: 0, display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      {/* Compact Browser Nav Bar */}
      <div
        style={{
          padding: '4px 6px',
          borderBottom: '1px solid var(--border)',
          background: 'var(--bg-header)',
          display: 'flex',
          alignItems: 'center',
          gap: 4,
          flexShrink: 0,
        }}
      >
        <button
          type="button"
          className="summon-icon-btn"
          title="Back"
          disabled={!browserState?.canGoBack}
          onClick={() => void window.summon.browserNavAction(card.id, 'back')}
        >
          <IconGlyph lucideName="ChevronLeft" size={14} />
        </button>
        <button
          type="button"
          className="summon-icon-btn"
          title="Forward"
          disabled={!browserState?.canGoForward}
          onClick={() => void window.summon.browserNavAction(card.id, 'forward')}
        >
          <IconGlyph lucideName="ChevronRight" size={14} />
        </button>
        <button
          type="button"
          className="summon-icon-btn"
          title={browserState?.isLoading ? 'Stop' : 'Reload'}
          onClick={() =>
            void window.summon.browserNavAction(card.id, browserState?.isLoading ? 'stop' : 'reload')
          }
        >
          <IconGlyph lucideName={browserState?.isLoading ? 'X' : 'RefreshCw'} size={12} />
        </button>

        <form
          style={{ flex: 1, minWidth: 80 }}
          onSubmit={(e) => {
            e.preventDefault();
            void window.summon.browserNavigate(card.id, addressInput);
            (document.activeElement as HTMLElement | null)?.blur();
          }}
        >
          <input
            className="summon-input"
            value={addressInput}
            onFocus={(e) => {
              setAddressFocused(true);
              e.currentTarget.select();
            }}
            onBlur={() => setAddressFocused(false)}
            onChange={(e) => setAddressInput(e.target.value)}
            placeholder="Search or enter URL…"
            style={{ width: '100%', padding: '3px 7px', fontSize: 11.5 }}
          />
        </form>

        <button
          type="button"
          className="summon-icon-btn"
          title="Browser options"
          onClick={(e) => {
            const rect = e.currentTarget.getBoundingClientRect();
            void window.summon.browserPopupMenu(card.id, {
              x: Math.round(rect.left),
              y: Math.round(rect.bottom + 4),
            });
          }}
        >
          <IconGlyph lucideName="MoreHorizontal" size={13} />
        </button>
        <button
          type="button"
          className="summon-icon-btn"
          title="Open in default browser"
          onClick={() => void window.summon.browserOpenExternal(browserState?.url || card.browserURL)}
        >
          <IconGlyph lucideName="ExternalLink" size={12} />
        </button>
      </div>

      {/* 2px Loading Progress Bar */}
      {browserState?.isLoading && (
        <div style={{ height: 2, background: 'var(--bg-subtle)', overflow: 'hidden', flexShrink: 0 }}>
          <div
            style={{
              height: '100%',
              width: `${Math.max(12, Math.round((browserState.progress || 0.35) * 100))}%`,
              background: 'var(--accent)',
              transition: 'width 150ms ease',
            }}
          />
        </div>
      )}

      {/* Native WebContentsView Mount Well (6px inset keeps rounded frame crisp) */}
      <div style={{ flex: 1, minHeight: 0, padding: 6, display: 'flex' }}>
        <div
          ref={viewportHostRef}
          style={{
            flex: 1,
            minHeight: 0,
            borderRadius: 6,
            background: 'var(--bg-panel)',
            border: '1px solid var(--border)',
          }}
        />
      </div>
    </div>
  );
};

/** Unified Pinned AI Body supporting both `ai_task` and `ai_chat` (with optional CLI Terminal toggle). */
const PinnedAICardBody: React.FC<{ card: Card }> = ({ card }) => {
  const aiState = useCanvasStore((s) => s.aiTaskStatesByCardId[card.id]);
  const activateCard = useCanvasStore((s) => s.activateCard);
  const showToast = useCanvasStore((s) => s.showToast);

  const unified = useMemo(() => unifiedAITaskPayload(card), [card]);
  const capability = useMemo(
    () => getAIProviderCapability(unified.providerId, unified.modelId),
    [unified.providerId, unified.modelId]
  );
  const isQuickChat = card.cardType === 'ai_chat';
  const [viewMode, setViewMode] = useState<'structured' | 'terminal'>('structured');
  const [restartNonce, setRestartNonce] = useState(0);
  const [draft, setDraft] = useState('');

  useEffect(() => {
    if (!capability.supportsTerminalChat && viewMode === 'terminal') {
      setViewMode('structured');
    }
  }, [capability.supportsTerminalChat, viewMode]);

  const messages = aiState?.messages ?? [];
  const lastAssistant = messages.filter((m) => m.role === 'assistant').slice(-1)[0];
  const outputText = lastAssistant?.markdown || aiState?.lastCompletedMarkdown || '';
  const isRunning = aiState?.status === 'running' || aiState?.status === 'needs_input';
  const pendingApproval = aiState?.pendingApproval ?? null;

  const handleSend = async (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = draft.trim();
    if (!trimmed || isRunning) return;
    setDraft('');
    await window.summon.aiTaskFollowUp(card.id, trimmed);
  };

  return (
    <div style={{ flex: 1, minHeight: 0, display: 'flex', flexDirection: 'column', gap: 6, padding: 8 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 5, fontSize: 11, color: 'var(--text-secondary)' }}>
        <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', flex: 1 }}>
          {aiState?.statusSubtitle || `${formatWindowsAIProviderName(unified.providerId)} · Ready`}
        </span>
        {isQuickChat && capability.supportsTerminalChat && (
          <>
            <button
              type="button"
              className={`summon-btn${viewMode === 'structured' ? ' primary' : ''}`}
              style={{ fontSize: 10, padding: '2px 6px' }}
              onClick={() => setViewMode('structured')}
            >
              Chat
            </button>
            <button
              type="button"
              className={`summon-btn${viewMode === 'terminal' ? ' primary' : ''}`}
              style={{ fontSize: 10, padding: '2px 6px' }}
              onClick={() => setViewMode('terminal')}
            >
              Term
            </button>
          </>
        )}
        {viewMode === 'terminal' ? (
          <button
            type="button"
            className="summon-btn"
            style={{ fontSize: 10.5, padding: '2px 7px' }}
            onClick={() => setRestartNonce((n) => n + 1)}
          >
            New
          </button>
        ) : (
          <>
            {outputText && (
              <button
                type="button"
                className="summon-btn"
                style={{ fontSize: 10.5, padding: '2px 7px' }}
                onClick={() => {
                  void window.summon.writePlainClipboard(outputText);
                  showToast('Copied AI output', 'info');
                }}
              >
                Copy
              </button>
            )}
            {isRunning ? (
              <button
                type="button"
                className="summon-btn danger"
                style={{ fontSize: 10.5, padding: '2px 8px' }}
                onClick={() => void window.summon.aiTaskStop(card.id)}
              >
                Stop
              </button>
            ) : !isQuickChat ? (
              <button
                type="button"
                className="summon-btn primary"
                style={{ fontSize: 10.5, padding: '2px 8px' }}
                onClick={() => void activateCard(card.id, { forceNewAITaskRun: true })}
              >
                Run
              </button>
            ) : null}
          </>
        )}
      </div>

      {viewMode === 'terminal' ? (
        <QuickChatTerminalPane card={card} restartNonce={restartNonce} />
      ) : (
        <>
          {pendingApproval && (
            <div
              style={{
                padding: '6px 8px',
                borderRadius: 8,
                border: '1px solid rgba(245, 158, 11, 0.5)',
                background: 'rgba(245, 158, 11, 0.14)',
                fontSize: 11,
                display: 'flex',
                flexDirection: 'column',
                gap: 5,
              }}
            >
              <div>
                <strong>Approval needed:</strong> {pendingApproval.toolName} — {pendingApproval.details}
              </div>
              <div style={{ display: 'flex', gap: 6, justifyContent: 'flex-end' }}>
                <button
                  type="button"
                  className="summon-btn"
                  style={{ fontSize: 10.5, padding: '2px 7px' }}
                  onClick={() => void window.summon.aiTaskRespondApproval(card.id, pendingApproval.id, false)}
                >
                  Deny
                </button>
                <button
                  type="button"
                  className="summon-btn primary"
                  style={{ fontSize: 10.5, padding: '2px 7px' }}
                  onClick={() => void window.summon.aiTaskRespondApproval(card.id, pendingApproval.id, true)}
                >
                  Allow
                </button>
              </div>
            </div>
          )}

          {aiState?.errorMessage && (
            <div
              style={{
                padding: '5px 8px',
                borderRadius: 7,
                background: 'rgba(239, 68, 68, 0.14)',
                border: '1px solid rgba(239, 68, 68, 0.4)',
                color: '#f87171',
                fontSize: 11,
                display: 'flex',
                alignItems: 'center',
                gap: 8,
              }}
            >
              <span style={{ flex: 1 }}>{aiState.errorMessage}</span>
              {!isRunning && (
                <button
                  type="button"
                  className="summon-btn"
                  style={{ fontSize: 10.5, padding: '2px 7px', flexShrink: 0 }}
                  onClick={() => void window.summon.aiTaskRetryLastTurn(card.id)}
                >
                  Retry
                </button>
              )}
            </div>
          )}

          <div
            style={{
              flex: 1,
              minHeight: 0,
              overflowY: 'auto',
              display: 'flex',
              flexDirection: 'column',
              gap: 6,
              padding: 8,
              borderRadius: 8,
              background: 'var(--bg-subtle)',
              border: '1px solid var(--border)',
              fontSize: 12,
              lineHeight: 1.45,
            }}
          >
            {messages.length === 0 ? (
              <div style={{ color: 'var(--text-secondary)', whiteSpace: 'pre-wrap' }}>
                {outputText || card.cardDescription || (isQuickChat ? 'Ask anything below…' : 'Click Run or message below.')}
              </div>
            ) : (
              messages.map((m) => (
                <div
                  key={m.id}
                  style={{
                    padding: '6px 8px',
                    borderRadius: 7,
                    background:
                      m.role === 'user'
                        ? 'color-mix(in srgb, var(--accent) 12%, transparent)'
                        : 'var(--bg-panel)',
                    border: '1px solid var(--border)',
                    whiteSpace: 'pre-wrap',
                    userSelect: 'text',
                  }}
                >
                  <div style={{ fontSize: 10, fontWeight: 700, opacity: 0.72, marginBottom: 3 }}>
                    {m.role === 'user' ? 'You' : 'Assistant'}
                  </div>
                  {m.role === 'assistant' && m.markdown ? (
                    <RichAssistantMarkdown
                      markdown={m.markdown}
                      compact
                      onCopy={(text, toastMsg) => {
                        void window.summon.writePlainClipboard(text);
                        showToast(toastMsg, 'info');
                      }}
                    />
                  ) : (
                    m.markdown || (isRunning ? 'Working…' : '')
                  )}
                </div>
              ))
            )}
          </div>

          <form onSubmit={(e) => void handleSend(e)} style={{ display: 'flex', gap: 5 }}>
            <input
              className="summon-input"
              value={draft}
              onChange={(e) => setDraft(e.target.value)}
              disabled={isRunning}
              placeholder={isRunning ? 'Working…' : 'Message AI…'}
              style={{ flex: 1, fontSize: 11.5, padding: '4px 8px' }}
            />
            <button
              type="submit"
              className="summon-btn primary"
              style={{ fontSize: 11, padding: '4px 9px' }}
              disabled={isRunning || !draft.trim()}
            >
              Send
            </button>
          </form>
        </>
      )}
    </div>
  );
};

interface PinnedCardWindowProps {
  cardId: string;
}

export const PinnedCardWindow: React.FC<PinnedCardWindowProps> = ({ cardId }) => {
  const card = useCanvasStore((s) => s.cardsById[cardId]);
  const referencedTitlesKey = useCanvasStore((s) => {
    const c = s.cardsById[cardId];
    if (!c || c.cardType !== 'snippet') return '';
    let key = '';
    for (const seg of c.segments) {
      if (seg.type === 'reference') {
        const target = s.cardsById[seg.reference.targetCardId];
        key += `${seg.reference.targetCardId}:${target ? cardDisplayTitle(target) : ''}|`;
      }
    }
    return key;
  });
  const pinOverride = useCanvasStore((s) => s.local.cardLocalOverrides[cardId]?.pinnedState);
  const activeFillerSession = useCanvasStore((s) => s.activeFillerSession);
  const setActiveFillerSession = useCanvasStore((s) => s.setActiveFillerSession);
  const pendingLauncherConfirmCardId = useCanvasStore((s) => s.pendingLauncherConfirmCardId);
  const setPendingLauncherConfirmCardId = useCanvasStore((s) => s.setPendingLauncherConfirmCardId);
  const executeLauncherCard = useCanvasStore((s) => s.executeLauncherCard);
  const activateCard = useCanvasStore((s) => s.activateCard);
  const mutate = useCanvasStore((s) => s.mutate);
  const showToast = useCanvasStore((s) => s.showToast);
  const toast = useCanvasStore((s) => s.bannerToast);
  const customThemes = useCanvasStore((s) => s.settings.customThemes);
  const reduceTransparency = useCanvasStore((s) => s.reduceTransparency);
  const highContrast = useCanvasStore((s) => s.highContrast);
  const ownerProfileTheme = useCanvasStore((s) => {
    const ownerCard = s.cardsById[cardId];
    const ownerProfile =
      (ownerCard ? s.profiles.find((p) => p.id === ownerCard.profileId) : undefined) ??
      s.profiles.find((p) => p.id === s.activeProfileId) ??
      s.profiles[0];
    return ownerProfile?.themeSettings ?? null;
  });
  const portableSettingsFallback = useCanvasStore((s) => (ownerProfileTheme ? null : s.settings));
  const [showControls, setShowControls] = useState(false);
  const [isRenaming, setIsRenaming] = useState(false);
  const [renameDraft, setRenameDraft] = useState('');
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [isWindowHovered, setIsWindowHovered] = useState(false);
  const [isSnippetWellHovered, setIsSnippetWellHovered] = useState(false);
  const resolvedTheme = useResolvedTheme();

  const opacity = pinOverride?.opacity ?? 0.96;
  const hideFromCapture = Boolean(pinOverride?.hideFromCapture);
  const clickThrough = Boolean(pinOverride?.clickThrough);

  const commitRename = useCallback(() => {
    if (!isRenaming || !card) return;
    const trimmed = renameDraft.trim();
    setIsRenaming(false);
    if (trimmed !== card.title) {
      void mutate({ type: 'updateCard', cardId: card.id, patch: { title: trimmed } });
    }
  }, [card, isRenaming, mutate, renameDraft]);

  // Escape dismisses pinned modals (inline rename, merge-tag filler, launcher confirm, controls drawer) cleanly
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key !== 'Escape') return;
      if (isRenaming) {
        e.preventDefault();
        setIsRenaming(false);
      } else if (activeFillerSession) {
        e.preventDefault();
        setActiveFillerSession(null);
      } else if (pendingLauncherConfirmCardId === cardId) {
        e.preventDefault();
        setPendingLauncherConfirmCardId(null);
      } else if (confirmDelete) {
        e.preventDefault();
        setConfirmDelete(false);
      } else if (showControls) {
        e.preventDefault();
        setShowControls(false);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [
    activeFillerSession,
    cardId,
    confirmDelete,
    isRenaming,
    pendingLauncherConfirmCardId,
    setActiveFillerSession,
    setPendingLauncherConfirmCardId,
    showControls,
  ]);

  const body = useMemo(() => {
    if (!card) return null;
    if (card.cardType === 'scratchpad') {
      return <ScratchpadCardBody card={card} />;
    }
    if (card.cardType === 'checklist') {
      return <ChecklistCardBody card={card} />;
    }
    if (card.cardType === 'file_board') {
      return <FileBoardCardBody card={card} />;
    }
    if (card.cardType === 'terminal') {
      return (
        <div style={{ flex: 1, minHeight: 0, padding: 6 }}>
          <EmbeddedTerminal cardId={card.id} autoStartShellIfStopped />
        </div>
      );
    }
    if (card.cardType === 'ai_chat' || card.cardType === 'ai_task') {
      return <PinnedAICardBody card={card} />;
    }
    if (card.cardType === 'browser') {
      return <PinnedBrowserBody card={card} layoutNonce={showControls ? 1 : 0} />;
    }
    if (card.cardType === 'launcher') {
      const lp = card.typePayload as LauncherPayload | null;
      return (
        <div style={{ flex: 1, display: 'flex', flexDirection: 'column', justifyContent: 'space-between', padding: 10, gap: 8 }}>
          <div style={{ fontSize: 11.5, color: 'var(--text-secondary)', wordBreak: 'break-all' }}>
            {lp?.target || card.cardDescription || 'Quick Launcher'}
          </div>
          <button
            type="button"
            className="summon-btn primary"
            onClick={() => void activateCard(card.id)}
          >
            Launch
          </button>
        </div>
      );
    }
    if (card.cardType === 'macro') {
      const mp = card.typePayload as MacroPayload | null;
      return (
        <div style={{ flex: 1, display: 'flex', flexDirection: 'column', justifyContent: 'space-between', padding: 10, gap: 8 }}>
          <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
            {mp?.steps.length ?? 0} step{(mp?.steps.length ?? 0) === 1 ? '' : 's'}
            {card.cardDescription ? ` — ${card.cardDescription}` : ''}
          </div>
          <button
            type="button"
            className="summon-btn primary"
            onClick={() => void activateCard(card.id)}
          >
            Run Macro
          </button>
        </div>
      );
    }

    // Default: Snippet — matches canvas card 1:1 with clickable preview well + centered 140 ms fade-in Copy icon
    const currentCards = useCanvasStore.getState().cardsById;
    const preview = card.segments
      .map((seg) => {
        if (seg.type === 'text') return seg.text;
        const target = currentCards[seg.reference.targetCardId];
        return `@${target ? cardDisplayTitle(target) : 'card'}`;
      })
      .join('');
    const hasSnippetContent = preview.trim().length > 0;
    return (
      <div style={{ flex: 1, minHeight: 0, display: 'flex', flexDirection: 'column', padding: '4px 8px 8px' }}>
        <div
          role="button"
          tabIndex={0}
          onMouseEnter={() => setIsSnippetWellHovered(true)}
          onMouseLeave={() => setIsSnippetWellHovered(false)}
          onClick={async () => {
            if (!hasSnippetContent) {
              void window.summon.pinOpenInEditor(card.id);
              return;
            }
            const ok = await activateCard(card.id, { skipAutoPaste: true });
            if (ok) showToast(`Copied “${cardDisplayTitle(card)}”`, 'info');
          }}
          onKeyDown={async (e) => {
            if (e.key === 'Enter' || e.key === ' ') {
              e.preventDefault();
              if (!hasSnippetContent) {
                void window.summon.pinOpenInEditor(card.id);
                return;
              }
              const ok = await activateCard(card.id, { skipAutoPaste: true });
              if (ok) showToast(`Copied “${cardDisplayTitle(card)}”`, 'info');
            }
          }}
          style={{
            position: 'relative',
            flex: 1,
            minHeight: 0,
            borderRadius: 'var(--radius-well, 8px)',
            cursor: 'pointer',
            outline: isSnippetWellHovered ? '1.2px solid var(--icon-accent, var(--accent))' : '1.2px solid transparent',
            transition: 'outline-color 140ms ease-out',
            display: 'flex',
            flexDirection: 'column',
          }}
        >
          <div
            style={{
              flex: 1,
              minHeight: 0,
              overflowY: 'auto',
              whiteSpace: 'pre-wrap',
              fontSize: 12,
              lineHeight: 1.45,
              padding: 8,
              borderRadius: 'var(--radius-well, 8px)',
              background: 'var(--bg-subtle)',
              border: '1px solid var(--border)',
              opacity: isSnippetWellHovered ? 0.5 : hasSnippetContent ? 0.9 : 0.55,
              transition: 'opacity 140ms ease-out',
            }}
          >
            {preview || card.cardDescription || 'Click to add snippet text…'}
          </div>
          <div
            style={{
              position: 'absolute',
              inset: 0,
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              pointerEvents: 'none',
              zIndex: 4,
              opacity: isSnippetWellHovered ? 1 : 0,
              transform: isSnippetWellHovered ? 'scale(1)' : 'scale(0.94)',
              transition: 'opacity 140ms ease-out, transform 140ms ease-out',
            }}
          >
            <span
              style={
                hasSnippetContent
                  ? {
                      display: 'inline-flex',
                      alignItems: 'center',
                      justifyContent: 'center',
                      width: 34,
                      height: 34,
                      borderRadius: 'var(--radius-control, 8px)',
                      background: 'var(--accent)',
                      color: 'var(--accent-text, #FFFFFF)',
                      boxShadow: '0 6px 16px rgba(14,15,18,0.28)',
                    }
                  : {
                      display: 'inline-flex',
                      alignItems: 'center',
                      gap: 5,
                      padding: '5px 11px',
                      borderRadius: 'var(--radius-control, 8px)',
                      background: 'var(--accent)',
                      color: 'var(--accent-text, #FFFFFF)',
                      fontSize: 11.5,
                      fontWeight: 600,
                      boxShadow: '0 6px 16px rgba(14,15,18,0.28)',
                    }
              }
            >
              <IconGlyph lucideName={hasSnippetContent ? 'Copy' : 'Pencil'} size={hasSnippetContent ? 15 : 12} />
              {!hasSnippetContent && 'Add Text'}
            </span>
          </div>
        </div>
      </div>
    );
  }, [activateCard, card, isSnippetWellHovered, referencedTitlesKey, showControls, showToast]);

  if (!card) {
    return (
      <div
        className="summon-panel"
        style={{
          width: '100vw',
          height: '100vh',
          display: 'flex',
          flexDirection: 'column',
          alignItems: 'center',
          justifyContent: 'center',
          gap: 8,
          padding: 16,
          boxSizing: 'border-box',
        }}
      >
        <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>Card is no longer available.</div>
        <button type="button" className="summon-btn" onClick={() => void window.summon.pinToggle(cardId)}>
          Close Pin
        </button>
      </div>
    );
  }

  const aiProviderId =
    card.cardType === 'ai_chat' || card.cardType === 'ai_task'
      ? ((card.typePayload as { providerId?: string } | null)?.providerId ?? null)
      : null;
  const profileTheme = ownerProfileTheme ?? resolveProfileThemeSettings(null, portableSettingsFallback!);
  const cardAppearance = resolveCardAppearance(
    card,
    resolvedTheme.colorScheme,
    profileTheme,
    customThemes,
    profileTheme.hasUnsavedThemeEdits ? profileTheme : null
  );
  const surfaceCss = buildElementSurfaceCss(cardAppearance, {
    includeShadow: false,
    reduceTransparency,
    hasActiveWindowBackdropBlur: false,
    highContrast,
  });
  const resolvedColors = {
    backgroundHex: cardAppearance.backgroundColorHex,
    foregroundHex: cardAppearance.foregroundColorHex,
  };
  const accentHex = cardAppearance.accentColorHex;
  const accentInkHex = contrastingInkHex(accentHex);

  return (
    <div
      className="dedicated-card"
      style={{
        ...surfaceCss,
        position: 'relative',
        width: '100vw',
        height: '100vh',
        display: 'flex',
        flexDirection: 'column',
        overflow: 'hidden',
        boxSizing: 'border-box',
        ...({
          '--font-title': cardAppearance.titleFontCss,
          '--font-body': cardAppearance.bodyFontCss,
          '--radius-card': `${cardAppearance.cornerRadius}px`,
          '--accent': accentHex,
          '--accent-text': accentInkHex,
          '--icon-accent': accentHex,
          '--card-icon-accent': accentHex,
          '--card-icon-accent-soft': hexToRgba(accentHex, 0.14),
          '--card-icon-accent-border': hexToRgba(accentHex, 0.42),
        } as React.CSSProperties),
      }}
      onPointerEnter={() => setIsWindowHovered(true)}
      onPointerMove={(e) => {
        if (document.documentElement.dataset.pointerSheen === 'true') {
          e.currentTarget.style.setProperty('--sheen-x', `${Math.round(e.clientX)}px`);
          e.currentTarget.style.setProperty('--sheen-y', `${Math.round(e.clientY)}px`);
          e.currentTarget.style.setProperty('--sheen-active', '1');
        }
      }}
      onPointerLeave={(e) => {
        setIsWindowHovered(false);
        setIsSnippetWellHovered(false);
        e.currentTarget.style.setProperty('--sheen-active', '0');
      }}
    >
      {/* Draggable Floating Pin Header matching DedicatedCard visual parity */}
      <div
        style={{
          padding: '6px 8px 4px',
          background: 'transparent',
          display: 'flex',
          alignItems: 'center',
          gap: 6,
          // @ts-expect-error Electron WebKit drag region
          WebkitAppRegion: 'drag',
          userSelect: 'none',
        }}
      >
        {aiProviderId ? (
          <PlatformBrandBadge providerId={aiProviderId} size={15} />
        ) : (
          <IconGlyph
            symbolName={CARD_TYPE_META[card.cardType].badgeIconName}
            fallbackCardType={card.cardType}
            size={13}
            style={{ flexShrink: 0, opacity: 0.78 }}
          />
        )}
        <div style={{ flex: 1, minWidth: 0, display: 'flex', alignItems: 'center' }}>
          {isRenaming ? (
            <input
              autoFocus
              className="summon-input"
              value={renameDraft}
              onChange={(e) => setRenameDraft(e.target.value)}
              onBlur={commitRename}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault();
                  commitRename();
                } else if (e.key === 'Escape') {
                  e.preventDefault();
                  setIsRenaming(false);
                }
              }}
              style={{
                width: '100%',
                fontSize: 12,
                fontWeight: 600,
                padding: '1px 6px',
                // @ts-expect-error Electron WebKit no-drag region for inline rename
                WebkitAppRegion: 'no-drag',
              }}
            />
          ) : (
            <div
              style={{
                display: 'inline-flex',
                alignItems: 'center',
                gap: 4,
                minWidth: 0,
                maxWidth: '100%',
                // @ts-expect-error Electron WebKit no-drag region so inline rename clicks work reliably
                WebkitAppRegion: 'no-drag',
              }}
            >
              <strong
                onDoubleClick={() => {
                  setRenameDraft(card.title);
                  setIsRenaming(true);
                }}
                style={{
                  fontSize: 12,
                  overflow: 'hidden',
                  textOverflow: 'ellipsis',
                  whiteSpace: 'nowrap',
                  cursor: 'text',
                  opacity: card.title.trim() ? 1 : 0.62,
                }}
              >
                {card.title.trim() || CARD_TYPE_META[card.cardType].displayName}
              </strong>
              <button
                type="button"
                className="summon-icon-btn"
                aria-label="Rename card"
                onClick={() => {
                  setRenameDraft(card.title);
                  setIsRenaming(true);
                }}
                style={{
                  width: 17,
                  height: 17,
                  padding: 0,
                  opacity: isWindowHovered ? 0.78 : 0,
                  pointerEvents: isWindowHovered ? 'auto' : 'none',
                  color: resolvedColors.foregroundHex,
                  flexShrink: 0,
                }}
              >
                <IconGlyph lucideName="Pencil" size={10} />
              </button>
            </div>
          )}
        </div>
        {clickThrough && (
          <span
            style={{
              fontSize: 10,
              fontWeight: 600,
              padding: '1px 6px',
              borderRadius: 99,
              background: 'rgba(245, 158, 11, 0.2)',
              color: '#f59e0b',
              flexShrink: 0,
            }}
            title="Click-Through enabled — hold Alt over this window to interact"
          >
            Ghost · Hold Alt
          </span>
        )}
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: 2,
            // @ts-expect-error Electron WebKit no-drag region for interactive buttons
            WebkitAppRegion: 'no-drag',
          }}
        >
          {(isWindowHovered || showControls) && (
            <>
              <InstantTooltip label="Edit card">
                <button
                  type="button"
                  className="summon-icon-btn"
                  onClick={() => void window.summon.pinOpenInEditor(card.id)}
                  style={{ padding: '2px 4px', color: resolvedColors.foregroundHex }}
                >
                  <IconGlyph lucideName="SlidersHorizontal" size={12} />
                </button>
              </InstantTooltip>
              <InstantTooltip label={hideFromCapture ? 'Hidden from Screen Share — click to show' : 'Hide from Screen Share'}>
                <button
                  type="button"
                  className="summon-icon-btn"
                  onClick={() => void window.summon.pinSetHideCapture(card.id, !hideFromCapture)}
                  style={{ padding: '2px 4px', color: hideFromCapture ? 'var(--accent)' : resolvedColors.foregroundHex }}
                >
                  <IconGlyph lucideName={hideFromCapture ? 'EyeOff' : 'Eye'} size={12} />
                </button>
              </InstantTooltip>
              <InstantTooltip label="Opacity, click-through & delete">
                <button
                  type="button"
                  className="summon-icon-btn"
                  onClick={() => {
                    setShowControls((v) => !v);
                    setConfirmDelete(false);
                  }}
                  style={{ padding: '2px 4px', color: showControls ? 'var(--accent)' : resolvedColors.foregroundHex }}
                >
                  <IconGlyph lucideName="MoreHorizontal" size={12} />
                </button>
              </InstantTooltip>
            </>
          )}
          <InstantTooltip label="Pinned — click to unpin">
            <button
              type="button"
              className="summon-icon-btn"
              onClick={() => void window.summon.pinToggle(card.id)}
              style={{
                padding: '3px 5px',
                color: 'var(--icon-accent, var(--accent))',
                background: 'var(--card-icon-accent-soft, rgba(75, 85, 200, 0.14))',
                border: '1px solid var(--card-icon-accent-border, rgba(75, 85, 200, 0.42))',
              }}
            >
              <IconGlyph lucideName="Pin" size={12} />
            </button>
          </InstantTooltip>
        </div>
      </div>

      {showControls && (
        <div
          style={{
            padding: '5px 10px',
            borderBottom: '1px solid var(--border)',
            background: 'var(--bg-subtle)',
            display: 'flex',
            alignItems: 'center',
            gap: 8,
            fontSize: 11,
            flexWrap: 'wrap',
          }}
        >
          <span style={{ color: 'var(--text-secondary)' }}>Opacity</span>
          <input
            type="range"
            min={0.3}
            max={1}
            step={0.02}
            value={opacity}
            onChange={(e) => void window.summon.pinSetOpacity(card.id, Number(e.target.value))}
            style={{ flex: 1, minWidth: 80 }}
          />
          <span style={{ width: 32, textAlign: 'right', fontVariantNumeric: 'tabular-nums' }}>
            {Math.round(opacity * 100)}%
          </span>
          <button
            type="button"
            className={`summon-btn${clickThrough ? ' primary' : ''}`}
            style={{ fontSize: 10.5, padding: '2px 7px' }}
            title="Let mouse clicks pass straight through this window (hold Alt to temporarily unlock)"
            onClick={() => void window.summon.pinSetClickThrough(card.id, !clickThrough)}
          >
            {clickThrough ? 'Unlock Click-Through' : 'Click-Through'}
          </button>
          {confirmDelete ? (
            <div style={{ display: 'inline-flex', alignItems: 'center', gap: 4 }}>
              <button
                type="button"
                className="summon-btn danger"
                style={{ fontSize: 10.5, padding: '2px 7px' }}
                onClick={async () => {
                  const res = await mutate({
                    type: 'deleteCard',
                    cardId: card.id,
                    forceRemoveReferences: false,
                  });
                  if (!res.ok) {
                    setConfirmDelete(false);
                    showToast(res.error ?? 'Referenced by another card — open Editor to delete.', 'error');
                  }
                }}
              >
                Confirm Delete
              </button>
              <button
                type="button"
                className="summon-btn"
                style={{ fontSize: 10.5, padding: '2px 6px' }}
                onClick={() => setConfirmDelete(false)}
              >
                Cancel
              </button>
            </div>
          ) : (
            <button
              type="button"
              className="summon-btn danger"
              style={{ fontSize: 10.5, padding: '2px 7px', display: 'inline-flex', alignItems: 'center', gap: 4 }}
              title="Delete this card (moves to Workspace Trash)"
              onClick={() => setConfirmDelete(true)}
            >
              <IconGlyph lucideName="Trash2" size={11} />
              Delete
            </button>
          )}
        </div>
      )}

      <div style={{ flex: 1, minHeight: 0, display: 'flex', flexDirection: 'column' }}>
        {body}
      </div>

      {activeFillerSession && <InlineMergeTagFillerModal />}

      {pendingLauncherConfirmCardId === card.id && (
        <div
          style={{
            position: 'fixed',
            inset: 0,
            zIndex: 960,
            background: 'rgba(0,0,0,0.48)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            padding: 12,
          }}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setPendingLauncherConfirmCardId(null);
          }}
        >
          <div className="summon-panel" style={{ width: '100%', maxWidth: 320, padding: 14, display: 'flex', flexDirection: 'column', gap: 10 }}>
            <div style={{ fontWeight: 700, fontSize: 13 }}>Launch “{cardDisplayTitle(card)}”?</div>
            <div style={{ fontSize: 11.5, color: 'var(--text-secondary)', wordBreak: 'break-all' }}>
              {(card.typePayload as { target?: string } | null)?.target ?? ''}
            </div>
            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 6 }}>
              <button type="button" className="summon-btn" onClick={() => setPendingLauncherConfirmCardId(null)}>
                Cancel
              </button>
              <button
                type="button"
                className="summon-btn primary"
                onClick={() => {
                  setPendingLauncherConfirmCardId(null);
                  void executeLauncherCard(card.id);
                }}
              >
                Launch
              </button>
            </div>
          </div>
        </div>
      )}

      {toast && (
        <div
          style={{
            position: 'fixed',
            bottom: 8,
            left: '50%',
            transform: 'translateX(-50%)',
            padding: '4px 10px',
            borderRadius: 99,
            background: 'var(--bg-panel)',
            border: '1px solid var(--border)',
            fontSize: 11,
            pointerEvents: 'none',
          }}
        >
          {toast.message}
        </div>
      )}
    </div>
  );
};

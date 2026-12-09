// Floating Tear-Off Pinned Card Window (`EXP08a`) on Windows.
// Rendered when `overlay.html?pinnedCardId=<id>` is opened by `PinnedWindowManager`.

import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { subtleBorderCss } from '../../shared/colorPalette';
import { resolveCardColorsForTheme } from '../../shared/themes';
import { AIChatPayload, AITaskPayload, CARD_TYPE_META, LauncherPayload, MacroPayload } from '../../shared/types';
import { IconGlyph } from '../components/IconGlyph';
import { InstantTooltip, PlatformBrandBadge } from '../components/InstantTooltip';
import { useCanvasStore } from '../store/useCanvasStore';
import { useResolvedTheme } from '../theme/ThemeProvider';
import { EmbeddedTerminal } from './EmbeddedTerminal';
import { InlineMergeTagFillerModal } from './InlineMergeTagFillerModal';
import { buildSafeQuickChatCommand, expandHomeDirectory } from './ai/AIQuickChatWindow';
import { ChecklistCardBody } from './cards/ChecklistCardBody';
import { FileBoardCardBody } from './cards/FileBoardCardBody';
import { ScratchpadCardBody } from './cards/ScratchpadCardBody';

interface PinnedCardWindowProps {
  cardId: string;
}

export const PinnedCardWindow: React.FC<PinnedCardWindowProps> = ({ cardId }) => {
  const card = useCanvasStore((s) => s.cardsById[cardId]);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const pinOverride = useCanvasStore((s) => s.local.cardLocalOverrides[cardId]?.pinnedState);
  const customAgents = useCanvasStore((s) => s.local.customCLIAgents ?? []);
  const aiState = useCanvasStore((s) => s.aiTaskStatesByCardId[cardId]);
  const activeFillerSession = useCanvasStore((s) => s.activeFillerSession);
  const pendingLauncherConfirmCardId = useCanvasStore((s) => s.pendingLauncherConfirmCardId);
  const setPendingLauncherConfirmCardId = useCanvasStore((s) => s.setPendingLauncherConfirmCardId);
  const executeLauncherCard = useCanvasStore((s) => s.executeLauncherCard);
  const activateCard = useCanvasStore((s) => s.activateCard);
  const showToast = useCanvasStore((s) => s.showToast);
  const toast = useCanvasStore((s) => s.bannerToast);
  const [showControls, setShowControls] = useState(false);
  const resolvedTheme = useResolvedTheme();

  const opacity = pinOverride?.opacity ?? 0.96;
  const hideFromCapture = Boolean(pinOverride?.hideFromCapture);

  const launchPinnedQuickChat = useCallback(
    async (restartFirst: boolean) => {
      if (!card || card.cardType !== 'ai_chat') return;
      const chatPayload = (card.typePayload as AIChatPayload | null) ?? null;
      const existing = restartFirst
        ? null
        : await window.summon.termGetState?.(card.id).catch(() => null);
      if (!restartFirst && existing?.started) return;

      const cmd = buildSafeQuickChatCommand(chatPayload, customAgents);
      const cfg = await window.summon.termResolveConfig(card.id);
      const effectiveDirectory = expandHomeDirectory(
        chatPayload?.workingDirectory,
        cfg.homeDirectory,
        cfg.effectiveDirectory
      );
      if (restartFirst) {
        await window.summon.termRestart({
          cardId: card.id,
          effectiveDirectory,
          effectiveShell: cfg.effectiveShell,
          cols: 80,
          rows: 22,
        });
      }
      const runRes = await window.summon.termRunIfIdle({
        cardId: card.id,
        effectiveDirectory,
        effectiveShell: cfg.effectiveShell,
        command: cmd,
      });
      const initPrompt = chatPayload?.initialPrompt?.trim();
      if (initPrompt && runRes.ok && !runRes.busy) {
        setTimeout(() => {
          void window.summon.termWrite(card.id, `${initPrompt}\r`);
        }, 900);
      }
    },
    [card, customAgents]
  );

  useEffect(() => {
    if (card?.cardType === 'ai_chat') {
      void launchPinnedQuickChat(false);
    }
  }, [card?.id, card?.cardType, launchPinnedQuickChat]);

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
    if (card.cardType === 'ai_chat') {
      return (
        <div style={{ flex: 1, minHeight: 0, display: 'flex', flexDirection: 'column', gap: 4, padding: 6 }}>
          <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 6 }}>
            <button
              type="button"
              className="summon-btn"
              style={{ fontSize: 10.5, padding: '2px 7px' }}
              onClick={() => void launchPinnedQuickChat(true)}
            >
              New Session
            </button>
          </div>
          <div style={{ flex: 1, minHeight: 0 }}>
            <EmbeddedTerminal cardId={card.id} autoStartShellIfStopped={false} />
          </div>
        </div>
      );
    }
    if (card.cardType === 'ai_task') {
      const payload = card.typePayload as AITaskPayload | null;
      const lastAssistant = aiState?.messages.filter((m) => m.role === 'assistant').slice(-1)[0];
      const outputText = lastAssistant?.markdown || aiState?.lastCompletedMarkdown || '';
      const isRunning = aiState?.status === 'running' || aiState?.status === 'needs_input';
      const pendingApproval = aiState?.pendingApproval ?? null;
      return (
        <div style={{ flex: 1, minHeight: 0, display: 'flex', flexDirection: 'column', gap: 6, padding: 8 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 11, color: 'var(--text-secondary)' }}>
            <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
              {aiState?.statusSubtitle || `${payload?.providerId ?? 'AI Task'} · Ready`}
            </span>
            <div style={{ flex: 1 }} />
            {outputText && (
              <button
                type="button"
                className="summon-btn"
                style={{ fontSize: 11, padding: '2px 7px' }}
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
                style={{ fontSize: 11, padding: '2px 8px' }}
                onClick={() => void window.summon.aiTaskStop(card.id)}
              >
                Stop
              </button>
            ) : (
              <button
                type="button"
                className="summon-btn primary"
                style={{ fontSize: 11, padding: '2px 8px' }}
                onClick={() => void activateCard(card.id, { forceNewAITaskRun: true })}
              >
                Run
              </button>
            )}
          </div>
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
              }}
            >
              {aiState.errorMessage}
            </div>
          )}
          <div
            style={{
              flex: 1,
              minHeight: 0,
              overflowY: 'auto',
              whiteSpace: 'pre-wrap',
              fontSize: 12,
              lineHeight: 1.45,
              padding: 8,
              borderRadius: 8,
              background: 'var(--bg-subtle)',
              border: '1px solid var(--border)',
            }}
          >
            {outputText || card.cardDescription || 'Click Run to execute this AI Task.'}
          </div>
        </div>
      );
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
    if (card.cardType === 'browser') {
      return (
        <div style={{ flex: 1, display: 'flex', flexDirection: 'column', justifyContent: 'space-between', padding: 10, gap: 8 }}>
          <div style={{ fontSize: 11.5, color: 'var(--text-secondary)', wordBreak: 'break-all' }}>
            {card.browserURL}
          </div>
          <button
            type="button"
            className="summon-btn primary"
            onClick={() => void window.summon.browserOpenExternal(card.browserURL)}
          >
            Open in Default Browser
          </button>
        </div>
      );
    }

    // Default: Snippet
    const preview = card.segments
      .map((seg) => {
        if (seg.type === 'text') return seg.text;
        const targetTitle = cardsById[seg.reference.targetCardId]?.title?.trim();
        return `@${targetTitle || 'card'}`;
      })
      .join('');
    return (
      <div style={{ flex: 1, minHeight: 0, display: 'flex', flexDirection: 'column', gap: 6, padding: 8 }}>
        <div
          style={{
            flex: 1,
            minHeight: 0,
            overflowY: 'auto',
            whiteSpace: 'pre-wrap',
            fontSize: 12,
            lineHeight: 1.45,
            padding: 8,
            borderRadius: 8,
            background: 'var(--bg-subtle)',
            border: '1px solid var(--border)',
          }}
        >
          {preview || card.cardDescription || '(Empty snippet)'}
        </div>
        <div style={{ display: 'flex', gap: 6 }}>
          <button
            type="button"
            className="summon-btn primary"
            style={{ flex: 1, fontSize: 11.5 }}
            onClick={async () => {
              const ok = await activateCard(card.id, { skipAutoPaste: true });
              if (ok) showToast(`Copied “${card.title.trim() || CARD_TYPE_META[card.cardType].defaultTitle}”`, 'info');
            }}
          >
            Copy Snippet
          </button>
        </div>
      </div>
    );
  }, [activateCard, aiState, card, cardsById, launchPinnedQuickChat, showToast]);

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

  const chatPayload = card.cardType === 'ai_chat' ? (card.typePayload as AIChatPayload | null) : null;
  const aiProviderId =
    card.cardType === 'ai_chat' || card.cardType === 'ai_task'
      ? ((card.typePayload as { providerId?: string } | null)?.providerId ?? null)
      : null;
  const resolvedColors = resolveCardColorsForTheme(card, resolvedTheme);
  const borderCss = subtleBorderCss(resolvedColors.backgroundHex, false);

  return (
    <div
      className="dedicated-card"
      style={{
        position: 'relative',
        width: '100vw',
        height: '100vh',
        display: 'flex',
        flexDirection: 'column',
        overflow: 'hidden',
        boxSizing: 'border-box',
        borderRadius: 'var(--radius-card, 10px)',
        background: resolvedColors.backgroundHex,
        color: resolvedColors.foregroundHex,
        border: `1px solid ${borderCss}`,
      }}
      onPointerMove={(e) => {
        if (document.documentElement.dataset.pointerSheen === 'true') {
          // Pinned card fills 100vw x 100vh: client coordinates equal local coordinates (0 layout reflows)
          e.currentTarget.style.setProperty('--sheen-x', `${Math.round(e.clientX)}px`);
          e.currentTarget.style.setProperty('--sheen-y', `${Math.round(e.clientY)}px`);
          e.currentTarget.style.setProperty('--sheen-active', '1');
        }
      }}
      onPointerLeave={(e) => {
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
        <strong
          style={{
            fontSize: 12,
            overflow: 'hidden',
            textOverflow: 'ellipsis',
            whiteSpace: 'nowrap',
            flex: 1,
          }}
        >
          {card.title.trim() || CARD_TYPE_META[card.cardType].defaultTitle}
        </strong>
        {chatPayload && (
          <span style={{ fontSize: 10, opacity: 0.7 }}>{chatPayload.modelId}</span>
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
          <InstantTooltip label="Opacity controls">
            <button
              type="button"
              className="summon-icon-btn"
              onClick={() => setShowControls((v) => !v)}
              style={{ padding: '2px 4px', color: resolvedColors.foregroundHex }}
            >
              <IconGlyph lucideName="SlidersHorizontal" size={12} />
            </button>
          </InstantTooltip>
          <InstantTooltip label="Unpin card">
            <button
              type="button"
              className="summon-icon-btn"
              onClick={() => void window.summon.pinToggle(card.id)}
              style={{ padding: '2px 4px', color: resolvedColors.foregroundHex }}
            >
              <IconGlyph lucideName="PinOff" size={12} />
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
            style={{ flex: 1 }}
          />
          <span style={{ width: 32, textAlign: 'right', fontVariantNumeric: 'tabular-nums' }}>
            {Math.round(opacity * 100)}%
          </span>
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
            <div style={{ fontWeight: 700, fontSize: 13 }}>Launch “{card.title}”?</div>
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

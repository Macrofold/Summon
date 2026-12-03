// Movable/resizable AI Task Result & Follow-Up Chat Window (`EXP07`, `ai-task-cards.md` §4).
// Registered with `browserManager` WebContentsView occlusion so native webviews never bleed above it.

import React, { useEffect, useRef, useState } from 'react';
import { AITaskPayload, Card } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { useCanvasStore } from '../../store/useCanvasStore';

export interface AITaskResultWindowProps {
  card: Card;
  onClose: () => void;
}

export const AITaskResultWindow: React.FC<AITaskResultWindowProps> = ({ card, onClose }) => {
  const runState = useCanvasStore((s) => s.aiTaskStatesByCardId[card.id]);
  const activateCard = useCanvasStore((s) => s.activateCard);
  const showToast = useCanvasStore((s) => s.showToast);

  const [showRawLog, setShowRawLog] = useState(false);
  const [expandedTraceIds, setExpandedTraceIds] = useState<Record<string, boolean>>({});
  const [replyDraft, setReplyDraft] = useState('');
  const [dirtyConfirm, setDirtyConfirm] = useState<{
    branchName: string;
    dirtyCount: number;
    unmergedCount: number;
  } | null>(null);
  const scrollContainerRef = useRef<HTMLDivElement | null>(null);

  const payload = (card.typePayload as AITaskPayload | null) ?? null;
  const status = runState?.status ?? 'idle';
  const isBusy = status === 'running' || status === 'needs_input';
  const messages = runState?.messages ?? [];
  const rawLines = runState?.rawLines ?? [];
  const pendingApproval = runState?.pendingApproval ?? null;

  useEffect(() => {
    const el = scrollContainerRef.current;
    if (el) {
      el.scrollTop = el.scrollHeight;
    }
  }, [messages.length, messages[messages.length - 1]?.markdown.length, rawLines.length, showRawLog]);

  const submitFollowUp = async () => {
    const trimmed = replyDraft.trim();
    if (!trimmed || isBusy) return;
    setReplyDraft('');
    await window.summon.aiTaskFollowUp(card.id, trimmed);
  };

  const handleCleanUp = async () => {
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
    onClose();
  };

  const usableSize = useCanvasStore((s) => s.usableSize);
  const mutate = useCanvasStore((s) => s.mutate);
  const isFocusedSurface = useCanvasStore(
    (s) => s.focusedSurface.kind === 'aiTaskWindow' && s.focusedSurface.cardId === card.id
  );
  const [livePos, setLivePos] = useState<{ x: number; y: number } | null>(null);
  const dragRef = useRef<{ startX: number; startY: number; ox: number; oy: number; latest: { x: number; y: number } } | null>(null);

  const width = Math.min(Math.max(540, payload?.expandedFrame?.width ?? 680), Math.max(540, usableSize.width - 24));
  const height = Math.min(Math.max(400, payload?.expandedFrame?.height ?? 540), Math.max(400, usableSize.height - 24));
  const defaultX = Math.max(12, Math.round((usableSize.width - width) / 2));
  const defaultY = Math.max(56, Math.round((usableSize.height - height) / 2));
  const posX = livePos?.x ?? Math.min(Math.max(12, payload?.expandedFrame?.x ?? defaultX), Math.max(12, usableSize.width - width - 12));
  const posY = livePos?.y ?? Math.min(Math.max(12, payload?.expandedFrame?.y ?? defaultY), Math.max(12, usableSize.height - height - 12));

  return (
      <div
        className="summon-panel"
        style={{
          position: 'fixed',
          left: 0,
          top: 0,
          transform: `translate3d(${posX}px, ${posY}px, 0)`,
          width,
          height,
          zIndex: 640,
          display: 'flex',
          flexDirection: 'column',
          overflow: 'hidden',
          outline: isFocusedSurface ? '1.5px solid var(--accent)' : undefined,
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
            gap: 10,
            cursor: 'grab',
            userSelect: 'none',
          }}
          onPointerDown={(e) => {
            if (e.button !== 0 || (e.target as HTMLElement).closest('button, input')) return;
            e.stopPropagation();
            e.currentTarget.setPointerCapture(e.pointerId);
            dragRef.current = { startX: e.clientX, startY: e.clientY, ox: posX, oy: posY, latest: { x: posX, y: posY } };
          }}
          onPointerMove={(e) => {
            const d = dragRef.current;
            if (!d) return;
            const nx = Math.min(Math.max(12, d.ox + (e.clientX - d.startX)), Math.max(12, usableSize.width - width - 12));
            const ny = Math.min(Math.max(12, d.oy + (e.clientY - d.startY)), Math.max(12, usableSize.height - height - 12));
            d.latest = { x: nx, y: ny };
            setLivePos(d.latest);
          }}
          onPointerUp={(e) => {
            const d = dragRef.current;
            if (!d) return;
            dragRef.current = null;
            try { e.currentTarget.releasePointerCapture(e.pointerId); } catch {}
            setLivePos(null);
            if (payload) {
              void mutate({
                type: 'updateCard',
                cardId: card.id,
                patch: { typePayload: { ...payload, expandedFrame: { x: d.latest.x, y: d.latest.y, width, height } } },
              });
            }
          }}
        >
          <button type="button" className="summon-icon-btn" title="Close window" onClick={onClose}>
            <IconGlyph lucideName="X" size={14} />
          </button>

          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontWeight: 700, fontSize: 13.5, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
              {card.title}
            </div>
            <div style={{ fontSize: 11, color: 'var(--text-secondary)', display: 'flex', gap: 8, alignItems: 'center' }}>
              <span>{payload ? `${payload.providerId} · ${payload.modelId}` : 'AI Task'}</span>
              {runState?.worktree && (
                <span style={{ padding: '1px 6px', borderRadius: 99, background: 'var(--bg-subtle)', border: '1px solid var(--border)' }}>
                  ⎇ {runState.worktree.branchName}
                </span>
              )}
              <span>· {runState?.statusSubtitle || status}</span>
            </div>
          </div>

          <div style={{ display: 'flex', gap: 4 }}>
            <button
              type="button"
              className={`summon-btn${!showRawLog ? ' primary' : ''}`}
              style={{ padding: '3px 8px', fontSize: 11.5 }}
              onClick={() => setShowRawLog(false)}
            >
              Clean UI
            </button>
            <button
              type="button"
              className={`summon-btn${showRawLog ? ' primary' : ''}`}
              style={{ padding: '3px 8px', fontSize: 11.5 }}
              onClick={() => setShowRawLog(true)}
            >
              Raw Log
            </button>
          </div>

          {status === 'running' || status === 'needs_input' ? (
            <button type="button" className="summon-btn" onClick={() => void window.summon.aiTaskStop(card.id)}>
              Stop
            </button>
          ) : (
            <button type="button" className="summon-btn" onClick={() => void activateCard(card.id, { forceNewAITaskRun: true })}>
              Run Again
            </button>
          )}

          <button type="button" className="summon-icon-btn" title="Pin card" onClick={() => void window.summon.pinToggle(card.id)}>
            <IconGlyph lucideName="Pin" size={13} />
          </button>

          <button type="button" className="summon-icon-btn" title="Clean Up session & worktree" onClick={() => void handleCleanUp()}>
            <IconGlyph lucideName="Trash2" size={13} />
          </button>
        </div>

        {/* Pending Approval Banner */}
        {pendingApproval && (
          <div
            style={{
              padding: '10px 14px',
              background: 'rgba(245, 158, 11, 0.14)',
              borderBottom: '1px solid rgba(245, 158, 11, 0.45)',
              display: 'flex',
              flexDirection: 'column',
              gap: 6,
            }}
          >
            <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
              <strong style={{ fontSize: 12.5, color: '#f59e0b' }}>
                Approval Required: {pendingApproval.toolName}
              </strong>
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
              </div>
            </div>
            <pre style={{ margin: 0, fontSize: 11, whiteSpace: 'pre-wrap', color: 'var(--text-secondary)' }}>
              {pendingApproval.details}
            </pre>
          </div>
        )}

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
                    await window.summon.aiTaskCleanUp(card.id, { force: true, keepBranch: true });
                    setDirtyConfirm(null);
                    onClose();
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
                  await window.summon.aiTaskCleanUp(card.id, { force: true, keepBranch: false });
                  setDirtyConfirm(null);
                  onClose();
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
        {showRawLog ? (
          <div
            ref={scrollContainerRef}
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
          <div ref={scrollContainerRef} style={{ flex: 1, overflowY: 'auto', padding: 14, display: 'flex', flexDirection: 'column', gap: 12 }}>
            {runState?.errorMessage && (
              <div
                style={{
                  padding: 10,
                  borderRadius: 8,
                  background: 'rgba(239, 68, 68, 0.12)',
                  border: '1px solid rgba(239, 68, 68, 0.45)',
                  color: '#ef4444',
                  fontSize: 12.5,
                }}
              >
                {runState.errorMessage}
              </div>
            )}

            {messages.map((msg) => {
              const isUser = msg.role === 'user';
              const hasTrace = Boolean(msg.thinkingText) || msg.toolCalls.length > 0;
              const traceOpen = Boolean(expandedTraceIds[msg.id]);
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
                    gap: 6,
                  }}
                >
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                    <span style={{ fontSize: 11, fontWeight: 700, color: isUser ? 'var(--accent)' : 'var(--text-secondary)' }}>
                      {isUser ? 'You' : 'Assistant'}
                    </span>
                    {!isUser && msg.markdown && (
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
                    )}
                  </div>

                  {hasTrace && (
                    <div>
                      <button
                        type="button"
                        className="summon-btn"
                        style={{ padding: '2px 8px', fontSize: 11 }}
                        onClick={() => setExpandedTraceIds((prev) => ({ ...prev, [msg.id]: !prev[msg.id] }))}
                      >
                        {traceOpen ? '▾' : '▸'}{' '}
                        {[msg.thinkingText ? 'Thinking' : null, msg.toolCalls.length ? `${msg.toolCalls.length} tool steps` : null]
                          .filter(Boolean)
                          .join(' · ')}
                      </button>
                      {traceOpen && (
                        <div
                          style={{
                            marginTop: 6,
                            padding: 8,
                            borderRadius: 7,
                            background: 'var(--bg-panel)',
                            fontSize: 11.5,
                            fontFamily: 'monospace',
                            whiteSpace: 'pre-wrap',
                            color: 'var(--text-secondary)',
                          }}
                        >
                          {msg.thinkingText}
                          {msg.toolCalls.map((t) => (
                            <div key={t.id} style={{ marginTop: 4 }}>
                              <strong>{t.name}:</strong> {t.summary}
                              {t.outputPreview && <div style={{ opacity: 0.75 }}>{t.outputPreview}</div>}
                            </div>
                          ))}
                        </div>
                      )}
                    </div>
                  )}

                  <div style={{ fontSize: 13, lineHeight: 1.5, whiteSpace: 'pre-wrap', userSelect: 'text' }}>
                    {msg.markdown || (!isUser && status === 'running' ? runState?.statusSubtitle || 'Working…' : '')}
                  </div>
                </div>
              );
            })}
          </div>
        )}

        {/* Follow-Up Bar */}
        <form
          onSubmit={(e) => {
            e.preventDefault();
            void submitFollowUp();
          }}
          style={{
            padding: '10px 14px',
            borderTop: '1px solid var(--border)',
            display: 'flex',
            gap: 8,
          }}
        >
          <input
            className="summon-input"
            value={replyDraft}
            onChange={(e) => setReplyDraft(e.target.value)}
            placeholder={
              status === 'needs_input'
                ? 'Approve or deny the pending tool request above first…'
                : 'Send a follow-up message in this session…'
            }
            disabled={isBusy}
          />
          <button type="submit" className="summon-btn primary" disabled={!replyDraft.trim() || isBusy}>
            Send
          </button>
        </form>
      </div>
  );
};

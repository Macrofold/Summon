// Movable/resizable AI Task Result & Follow-Up Chat Window (`EXP07`, `ai-task-cards.md` §4).
// Registered with `browserManager` WebContentsView occlusion so native webviews never bleed above it.

import React, { useEffect, useMemo, useRef, useState } from 'react';
import { extractChecklistItemsFromMarkdown } from '../../../shared/aiHelpers';
import { AIAgentRegistrySnapshotPayload } from '../../../shared/ipcContract';
import { AITaskPayload, Card, newUpperUUID } from '../../../shared/types';
import { AIAgentModelPicker } from '../../components/AIAgentModelPicker';
import { IconGlyph } from '../../components/IconGlyph';
import { InstantTooltip, PlatformBrandBadge } from '../../components/InstantTooltip';
import { useCanvasStore } from '../../store/useCanvasStore';

export { extractChecklistItemsFromMarkdown };

const INLINE_MD_RE = /(\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)|`([^`]+)`|\*\*([^*]+)\*\*|~~([^~]+)~~|\*([^*]+)\*)/g;

function renderInlineAssistantText(text: string, prefix: string): React.ReactNode[] {
  const nodes: React.ReactNode[] = [];
  INLINE_MD_RE.lastIndex = 0;
  let lastIdx = 0;
  let match: RegExpExecArray | null;
  let part = 0;
  while ((match = INLINE_MD_RE.exec(text)) !== null) {
    if (match.index > lastIdx) nodes.push(text.slice(lastIdx, match.index));
    const key = `${prefix}-${part++}`;
    if (match[2] && match[3]) {
      const href = match[3];
      nodes.push(
        <a
          key={key}
          href={href}
          onClick={(e) => {
            e.preventDefault();
            void window.summon.browserOpenExternal(href);
          }}
          style={{ color: 'var(--accent)', textDecoration: 'underline' }}
        >
          {match[2]}
        </a>
      );
    } else if (match[4] !== undefined) {
      nodes.push(
        <code
          key={key}
          style={{
            fontFamily: 'monospace',
            fontSize: '0.92em',
            padding: '0 4px',
            borderRadius: 4,
            background: 'rgba(128,128,128,0.18)',
          }}
        >
          {match[4]}
        </code>
      );
    } else if (match[5] !== undefined) {
      nodes.push(<strong key={key}>{match[5]}</strong>);
    } else if (match[6] !== undefined) {
      nodes.push(<del key={key}>{match[6]}</del>);
    } else if (match[7] !== undefined) {
      nodes.push(<em key={key}>{match[7]}</em>);
    }
    lastIdx = INLINE_MD_RE.lastIndex;
  }
  if (lastIdx < text.length) nodes.push(text.slice(lastIdx));
  return nodes;
}

type MarkdownBlock =
  | { kind: 'code'; language: string; code: string }
  | { kind: 'heading'; level: number; text: string }
  | { kind: 'quote'; text: string }
  | { kind: 'list'; items: string[] }
  | { kind: 'paragraph'; text: string };

function parseLightweightMarkdown(raw: string): MarkdownBlock[] {
  const lines = raw.replace(/\r\n/g, '\n').split('\n');
  const blocks: MarkdownBlock[] = [];
  let i = 0;
  let para: string[] = [];

  const flushPara = () => {
    const joined = para.join('\n').trim();
    if (joined) blocks.push({ kind: 'paragraph', text: joined });
    para = [];
  };

  while (i < lines.length) {
    const line = lines[i];
    const fence = line.match(/^```([\w.+-]*)\s*$/);
    if (fence) {
      flushPara();
      const lang = fence[1] || '';
      const codeLines: string[] = [];
      i++;
      while (i < lines.length && !/^```\s*$/.test(lines[i])) {
        codeLines.push(lines[i]);
        i++;
      }
      if (i < lines.length) i++;
      blocks.push({ kind: 'code', language: lang, code: codeLines.join('\n') });
      continue;
    }

    const heading = line.match(/^(#{1,4})\s+(.+)$/);
    if (heading) {
      flushPara();
      blocks.push({ kind: 'heading', level: heading[1].length, text: heading[2].trim() });
      i++;
      continue;
    }

    if (/^>\s?/.test(line)) {
      flushPara();
      const quoteLines: string[] = [];
      while (i < lines.length && /^>\s?/.test(lines[i])) {
        quoteLines.push(lines[i].replace(/^>\s?/, ''));
        i++;
      }
      blocks.push({ kind: 'quote', text: quoteLines.join('\n') });
      continue;
    }

    if (/^\s*[-*•]\s+/.test(line)) {
      flushPara();
      const items: string[] = [];
      while (i < lines.length && /^\s*[-*•]\s+/.test(lines[i])) {
        items.push(lines[i].replace(/^\s*[-*•]\s+/, ''));
        i++;
      }
      blocks.push({ kind: 'list', items });
      continue;
    }

    if (!line.trim()) {
      flushPara();
      i++;
      continue;
    }

    para.push(line);
    i++;
  }
  flushPara();
  return blocks;
}

function extractLinksAndFiles(markdown: string): { links: string[]; files: string[] } {
  const linkSet = new Set<string>();
  const fileSet = new Set<string>();
  const urlRe = /https?:\/\/[^\s<>()\]"']+/g;
  for (const m of markdown.matchAll(urlRe)) {
    linkSet.add(m[0].replace(/[.,;:!?]+$/, ''));
  }
  const fileRe = /(?:^|[\s(`"'])((?:[A-Za-z]:\\|\/|~\/|\.\.?\/)[\w./\\-]+\.[A-Za-z0-9]{1,10}(?::\d+)?)/g;
  for (const m of markdown.matchAll(fileRe)) {
    const candidate = m[1];
    if (!candidate.startsWith('//')) fileSet.add(candidate);
  }
  return { links: Array.from(linkSet).slice(0, 8), files: Array.from(fileSet).slice(0, 8) };
}

const RichAssistantMarkdown: React.FC<{
  markdown: string;
  onCopy: (text: string, toast: string) => void;
}> = ({ markdown, onCopy }) => {
  const blocks = useMemo(() => parseLightweightMarkdown(markdown), [markdown]);
  const { links, files } = useMemo(() => extractLinksAndFiles(markdown), [markdown]);

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 8, fontSize: 13, lineHeight: 1.5, userSelect: 'text' }}>
      {blocks.map((block, idx) => {
        if (block.kind === 'code') {
          return (
            <div
              key={idx}
              style={{
                borderRadius: 8,
                border: '1px solid var(--border)',
                background: 'var(--bg-panel)',
                overflow: 'hidden',
              }}
            >
              <div
                style={{
                  display: 'flex',
                  justifyContent: 'space-between',
                  alignItems: 'center',
                  padding: '4px 10px',
                  borderBottom: '1px solid var(--border)',
                  background: 'var(--bg-header)',
                  fontSize: 11,
                  color: 'var(--text-secondary)',
                }}
              >
                <span style={{ fontFamily: 'monospace' }}>{block.language || 'code'}</span>
                <button
                  type="button"
                  className="summon-btn"
                  style={{ padding: '1px 7px', fontSize: 10.5 }}
                  onClick={() => onCopy(block.code, 'Copied code block')}
                >
                  Copy
                </button>
              </div>
              <pre
                style={{
                  margin: 0,
                  padding: '9px 11px',
                  overflowX: 'auto',
                  fontFamily: 'monospace',
                  fontSize: 12,
                  lineHeight: 1.45,
                }}
              >
                {block.code}
              </pre>
            </div>
          );
        }
        if (block.kind === 'heading') {
          const sizes = [15.5, 14.5, 13.5, 13];
          return (
            <div key={idx} style={{ fontWeight: 700, fontSize: sizes[block.level - 1] ?? 13, marginTop: 2 }}>
              {renderInlineAssistantText(block.text, `h-${idx}`)}
            </div>
          );
        }
        if (block.kind === 'quote') {
          return (
            <div
              key={idx}
              style={{
                borderLeft: '2.5px solid var(--accent)',
                paddingLeft: 10,
                color: 'var(--text-secondary)',
                whiteSpace: 'pre-wrap',
              }}
            >
              {renderInlineAssistantText(block.text, `q-${idx}`)}
            </div>
          );
        }
        if (block.kind === 'list') {
          return (
            <ul key={idx} style={{ margin: 0, paddingLeft: 18, display: 'flex', flexDirection: 'column', gap: 3 }}>
              {block.items.map((item, j) => (
                <li key={j}>{renderInlineAssistantText(item, `li-${idx}-${j}`)}</li>
              ))}
            </ul>
          );
        }
        return (
          <div key={idx} style={{ whiteSpace: 'pre-wrap' }}>
            {renderInlineAssistantText(block.text, `p-${idx}`)}
          </div>
        );
      })}

      {(files.length > 0 || links.length > 0) && (
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 2 }}>
          {files.map((filePath) => (
            <button
              key={`f:${filePath}`}
              type="button"
              className="summon-btn"
              title={`Click or right-click to copy path: ${filePath}`}
              style={{ padding: '2px 8px', fontSize: 11, fontFamily: 'monospace' }}
              onClick={() => onCopy(filePath, 'Copied file path')}
              onContextMenu={(e) => {
                e.preventDefault();
                onCopy(filePath, 'Copied file path');
              }}
            >
              📄 {filePath}
            </button>
          ))}
          {links.map((url) => (
            <button
              key={`u:${url}`}
              type="button"
              className="summon-btn"
              title={`Click to open · Right-click to copy: ${url}`}
              style={{ padding: '2px 8px', fontSize: 11, color: 'var(--accent)' }}
              onClick={() => void window.summon.browserOpenExternal(url)}
              onContextMenu={(e) => {
                e.preventDefault();
                onCopy(url, 'Copied link');
              }}
            >
              ↗ {url.replace(/^https?:\/\//, '').slice(0, 44)}
            </button>
          ))}
        </div>
      )}
    </div>
  );
};

export interface AITaskResultWindowProps {
  card: Card;
  onClose: () => void;
}

export const AITaskResultWindow: React.FC<AITaskResultWindowProps> = ({ card, onClose }) => {
  const runState = useCanvasStore((s) => s.aiTaskStatesByCardId[card.id]);
  const developerMode = useCanvasStore((s) => Boolean(s.local?.developerMode));
  const activateCard = useCanvasStore((s) => s.activateCard);
  const showToast = useCanvasStore((s) => s.showToast);

  const [showRawLog, setShowRawLog] = useState(false);
  const [registry, setRegistry] = useState<AIAgentRegistrySnapshotPayload | null>(null);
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

  useEffect(() => {
    void window.summon.aiGetRegistry?.().then((r) => {
      if (r) setRegistry(r);
    });
  }, []);

  const refreshRegistry = async () => {
    const refreshed = await window.summon.aiRefreshRegistry?.();
    if (refreshed) setRegistry(refreshed);
  };

  const handleTranscriptScroll = (e: React.UIEvent<HTMLDivElement>) => {
    const el = e.currentTarget;
    isNearBottomRef.current = el.scrollHeight - el.scrollTop - el.clientHeight < 48;
  };

  const payload = (card.typePayload as AITaskPayload | null) ?? null;
  const status = runState?.status ?? 'idle';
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
  const effectiveShowRawLog = developerMode && showRawLog;

  useEffect(() => {
    const el = scrollContainerRef.current;
    if (el && isNearBottomRef.current) {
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

  const saveOutputAsScratchpad = async (markdown: string) => {
    const trimmed = markdown.trim();
    if (!trimmed) return;
    const baseTitle = card.title.trim() || 'AI Note';
    const created = await mutate({
      type: 'createCard',
      cardType: 'scratchpad',
      usableSize,
      initialTitle: `${baseTitle} — Note`,
    });
    if (created.ok && created.createdCardId) {
      await mutate({
        type: 'updateCard',
        cardId: created.createdCardId,
        patch: {
          typePayload: {
            markdown: trimmed,
            isLocked: false,
          },
        },
      });
      showToast('Saved response to Scratchpad card', 'info');
    } else if (created.error) {
      showToast(created.error, 'error');
    }
  };

  const turnOutputIntoChecklist = async (markdown: string) => {
    const extracted = extractChecklistItemsFromMarkdown(markdown);
    if (extracted.length === 0) return;
    const baseTitle = card.title.trim() || 'AI Checklist';
    const created = await mutate({
      type: 'createCard',
      cardType: 'checklist',
      usableSize,
      initialTitle: `${baseTitle} — Tasks`,
    });
    if (created.ok && created.createdCardId) {
      const nowMs = Date.now();
      await mutate({
        type: 'updateCard',
        cardId: created.createdCardId,
        patch: {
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
          transform: `translate3d(${posX}px, ${posY}px, 0)`,
          width,
          height,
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
            gap: 10,
            cursor: 'grab',
            userSelect: 'none',
            opacity: isFocusedSurface ? 1 : 0.62,
            filter: isFocusedSurface ? 'none' : 'saturate(0.35)',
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
            if (windowElRef.current) {
              windowElRef.current.style.transform = `translate3d(${nx}px, ${ny}px, 0)`;
            }
          }}
          onPointerUp={(e) => {
            const d = dragRef.current;
            if (!d) return;
            dragRef.current = null;
            try { e.currentTarget.releasePointerCapture(e.pointerId); } catch {}
            setLivePos(d.latest);
            if (payload) {
              void mutate({
                type: 'updateCard',
                cardId: card.id,
                patch: { typePayload: { ...payload, expandedFrame: { x: d.latest.x, y: d.latest.y, width, height } } },
              });
            }
          }}
        >
          <InstantTooltip label="Close window">
            <button type="button" className="summon-icon-btn" onClick={onClose}>
              <IconGlyph lucideName="X" size={14} />
            </button>
          </InstantTooltip>

          <PlatformBrandBadge providerId={payload?.providerId} size={20} />

          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontWeight: 700, fontSize: 13.5, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
              {card.title}
            </div>
            <div style={{ fontSize: 11, color: 'var(--text-secondary)', display: 'flex', gap: 8, alignItems: 'center', flexWrap: 'wrap' }}>
              {payload ? (
                <div onPointerDown={(e) => e.stopPropagation()}>
                  <AIAgentModelPicker
                    mode="ai_task"
                    variant="compactPill"
                    providerId={payload.providerId}
                    modelId={payload.modelId}
                    registry={registry}
                    disabled={isBusy}
                    onRefreshRegistry={refreshRegistry}
                    onSelect={(providerId, modelId) => {
                      void mutate({
                        type: 'updateCard',
                        cardId: card.id,
                        patch: { typePayload: { ...payload, providerId, modelId } },
                      });
                    }}
                  />
                </div>
              ) : (
                <span>AI Task</span>
              )}
              {runState?.worktree && (
                <span style={{ padding: '1px 6px', borderRadius: 99, background: 'var(--bg-subtle)', border: '1px solid var(--border)' }}>
                  ⎇ {runState.worktree.branchName}
                </span>
              )}
              <span>· {runState?.statusSubtitle || status}</span>
            </div>
          </div>

          {developerMode && (
            <div style={{ display: 'flex', gap: 4 }}>
              <button
                type="button"
                className={`summon-btn${!effectiveShowRawLog ? ' primary' : ''}`}
                style={{ padding: '3px 8px', fontSize: 11.5 }}
                onClick={() => setShowRawLog(false)}
              >
                Clean UI
              </button>
              <button
                type="button"
                className={`summon-btn${effectiveShowRawLog ? ' primary' : ''}`}
                style={{ padding: '3px 8px', fontSize: 11.5 }}
                onClick={() => setShowRawLog(true)}
              >
                Raw Log
              </button>
            </div>
          )}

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
        {effectiveShowRawLog ? (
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
                }}
              >
                {runState.errorMessage}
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
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                    <span style={{ fontSize: 11, fontWeight: 700, color: isUser ? 'var(--accent)' : 'var(--text-secondary)' }}>
                      {isUser ? 'You' : 'Assistant'}
                    </span>
                    {!isUser && msg.markdown && (
                      <div style={{ display: 'flex', alignItems: 'center', gap: 5 }}>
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

        {/* Bottom FIFO Pending Approval Dock (Directly Above Follow-Up Input) */}
        {pendingApproval && (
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

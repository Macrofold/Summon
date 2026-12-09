// Unified Floating AI Composer Bar for Windows (1:1 parity with macOS `AIComposerBar`).
// Supports `/` slash commands (project + global + session + built-ins), unified `@Card` + `@file` autocomplete,
// file/image + clipboard attachments, live token estimate pill, and inline model/permission/reasoning/folder controls.

import React, { useMemo, useRef, useState } from 'react';
import {
  AI_PERMISSION_MODE_LABELS,
  BUILT_IN_AI_SLASH_COMMANDS,
  estimateTokens,
  extractActiveAtQuery,
  extractActiveSlashQuery,
  filterWorkspaceFiles,
  getAIProviderCapability,
} from '../../../shared/aiHelpers';
import {
  AIAgentRegistrySnapshotPayload,
  AIWorkspaceDiscoveryResult,
  AIWorkspaceSlashCommand,
} from '../../../shared/ipcContract';
import {
  AIReasoningEffort,
  AITaskPermissionMode,
  Card,
  cardDisplayTitle,
  newUpperUUID,
} from '../../../shared/types';
import { AIAgentModelPicker } from '../../components/AIAgentModelPicker';
import { IconGlyph } from '../../components/IconGlyph';

export interface ComposerAttachment {
  id: string;
  kind: 'file' | 'image' | 'clipboard_text' | 'card';
  label: string;
  filePath?: string;
  textContent?: string;
}

export interface AIComposerBarProps {
  mode: 'ai_task' | 'ai_chat';
  providerId: string;
  modelId: string;
  permissionMode: AITaskPermissionMode;
  reasoningEffort: AIReasoningEffort;
  workingDirectory: string;
  worktreeBranchName?: string | null;
  registry: AIAgentRegistrySnapshotPayload | null;
  discovery: AIWorkspaceDiscoveryResult | null;
  profileCards: Card[];
  disabled: boolean;
  isBusy: boolean;
  placeholder: string;
  draft: string;
  onDraftChange: (next: string) => void;
  onSubmit: (payload: {
    displayText: string;
    expandedPrompt: string;
    attachedFilePaths: string[];
  }) => Promise<void> | void;
  onStop: () => void;
  onRefreshRegistry: () => Promise<void>;
  onSelectProviderModel: (providerId: string, modelId: string) => void;
  onChangePermissionMode: (mode: AITaskPermissionMode) => void;
  onChangeReasoningEffort: (effort: AIReasoningEffort) => void;
  onPickWorkingDirectory: () => void;
  onOpenDiffSheet: () => void;
  onClearConversation: () => void;
  onResolveCardText: (cardId: string) => Promise<string | null>;
  onToast: (msg: string, tone?: 'info' | 'error') => void;
}

type AtCandidate =
  | { kind: 'card'; id: string; label: string; detail: string; cardId: string }
  | { kind: 'file'; id: string; label: string; detail: string; relativePath: string };

function folderDisplayName(dir: string): string {
  const trimmed = dir.trim();
  if (!trimmed || trimmed === '~') return '~';
  const parts = trimmed.replace(/[\\/]+$/, '').split(/[\\/]/);
  return parts[parts.length - 1] || trimmed;
}

export const AIComposerBar: React.FC<AIComposerBarProps> = ({
  mode,
  providerId,
  modelId,
  permissionMode,
  reasoningEffort,
  workingDirectory,
  worktreeBranchName,
  registry,
  discovery,
  profileCards,
  disabled,
  isBusy,
  placeholder,
  draft,
  onDraftChange,
  onSubmit,
  onStop,
  onRefreshRegistry,
  onSelectProviderModel,
  onChangePermissionMode,
  onChangeReasoningEffort,
  onPickWorkingDirectory,
  onOpenDiffSheet,
  onClearConversation,
  onResolveCardText,
  onToast,
}) => {
  const [attachments, setAttachments] = useState<ComposerAttachment[]>([]);
  const [activePopoverIdx, setActivePopoverIdx] = useState(0);
  const [popoverDismissedToken, setPopoverDismissedToken] = useState<string | null>(null);
  const textareaRef = useRef<HTMLTextAreaElement | null>(null);

  const capability = useMemo(() => getAIProviderCapability(providerId, modelId), [providerId, modelId]);

  const slashQuery = useMemo(() => extractActiveSlashQuery(draft), [draft]);
  const atQuery = useMemo(() => (slashQuery === null ? extractActiveAtQuery(draft) : null), [draft, slashQuery]);

  const activeTokenKey = slashQuery !== null ? `/${slashQuery}` : atQuery !== null ? `@${atQuery}` : null;
  const isDismissed = activeTokenKey !== null && activeTokenKey === popoverDismissedToken;

  const slashCandidates: AIWorkspaceSlashCommand[] = useMemo(() => {
    if (slashQuery === null) return [];
    const all = discovery?.commands ?? BUILT_IN_AI_SLASH_COMMANDS;
    const q = slashQuery.toLowerCase();
    return all
      .filter((c) => !q || c.name.toLowerCase().includes(q) || c.description.toLowerCase().includes(q))
      .slice(0, 10);
  }, [slashQuery, discovery]);

  const atCandidates: AtCandidate[] = useMemo(() => {
    if (atQuery === null) return [];
    const q = atQuery.toLowerCase();
    const referenceableTypes = new Set(['snippet', 'scratchpad', 'checklist', 'terminal', 'ai_task']);
    const cardMatches: AtCandidate[] = profileCards
      .filter((c) => referenceableTypes.has(c.cardType))
      .filter((c) => {
        const display = cardDisplayTitle(c).toLowerCase();
        return !q || display.includes(q) || c.cardDescription.toLowerCase().includes(q);
      })
      .slice(0, 6)
      .map((c) => ({
        kind: 'card',
        id: `card:${c.id}`,
        label: cardDisplayTitle(c),
        detail: c.cardType.replace('_', ' '),
        cardId: c.id,
      }));
    const fileMatches: AtCandidate[] = filterWorkspaceFiles(discovery?.files ?? [], atQuery, 8).map((rel) => ({
      kind: 'file',
      id: `file:${rel}`,
      label: rel,
      detail: 'Workspace file',
      relativePath: rel,
    }));
    return [...cardMatches, ...fileMatches].slice(0, 12);
  }, [atQuery, profileCards, discovery]);

  const showSlashPopover = !isDismissed && slashQuery !== null && slashCandidates.length > 0;
  const showAtPopover = !isDismissed && atQuery !== null && atCandidates.length > 0;
  const popoverCount = showSlashPopover ? slashCandidates.length : showAtPopover ? atCandidates.length : 0;
  const clampedIdx = popoverCount > 0 ? Math.min(activePopoverIdx, popoverCount - 1) : 0;

  const estimatedTotalTokens = useMemo(() => {
    let total = estimateTokens(draft);
    for (const att of attachments) {
      if (att.textContent) total += estimateTokens(att.textContent);
      else total += 24;
    }
    return total;
  }, [draft, attachments]);

  const handleAttachClipboard = async () => {
    try {
      const res = await window.summon.aiAttachClipboard();
      if (res.kind === 'empty') {
        onToast('Clipboard is empty.', 'info');
        return;
      }
      if (res.kind === 'image') {
        setAttachments((prev) => [
          ...prev,
          { id: newUpperUUID(), kind: 'image', label: 'Clipboard Image', filePath: res.filePath },
        ]);
        onToast('Attached clipboard image', 'info');
        return;
      }
      const preview = res.text.replace(/\s+/g, ' ').slice(0, 28);
      setAttachments((prev) => [
        ...prev,
        {
          id: newUpperUUID(),
          kind: 'clipboard_text',
          label: `Clipboard: ${preview}${res.text.length > 28 ? '…' : ''}`,
          textContent: res.text,
        },
      ]);
      onToast('Attached clipboard text', 'info');
    } catch {
      onToast('Could not read clipboard.', 'error');
    }
  };

  const handlePickFiles = async () => {
    try {
      const paths = await window.summon.fileBoardPickFiles();
      if (!paths || paths.length === 0) return;
      setAttachments((prev) => [
        ...prev,
        ...paths.map((fp) => {
          const base = fp.split(/[\\/]/).pop() ?? fp;
          const isImg = /\.(png|jpe?g|webp|gif)$/i.test(base);
          return {
            id: newUpperUUID(),
            kind: (isImg ? 'image' : 'file') as 'image' | 'file',
            label: base,
            filePath: fp,
          };
        }),
      ]);
    } catch {
      onToast('Could not pick files.', 'error');
    }
  };

  const applySlashCommand = (cmd: AIWorkspaceSlashCommand) => {
    setPopoverDismissedToken(null);
    if (cmd.name === 'diff') {
      onDraftChange('');
      onOpenDiffSheet();
      return;
    }
    if (cmd.name === 'clipboard') {
      onDraftChange('');
      void handleAttachClipboard();
      return;
    }
    if (cmd.name === 'clear') {
      onDraftChange('');
      onClearConversation();
      return;
    }
    const promptBody =
      cmd.promptBody ?? BUILT_IN_AI_SLASH_COMMANDS.find((b) => b.name === cmd.name)?.promptBody ?? null;
    if (promptBody) {
      onDraftChange(promptBody);
      textareaRef.current?.focus();
      return;
    }
    onDraftChange(`/${cmd.name} `);
    textareaRef.current?.focus();
  };

  const applyAtCandidate = async (item: AtCandidate) => {
    // Strip the trailing `@query` token cleanly
    const stripped = draft.replace(/(^|\s)@[^\s@]*$/, '$1');
    if (item.kind === 'card') {
      const resolved = await onResolveCardText(item.cardId);
      if (resolved) {
        setAttachments((prev) => [
          ...prev,
          { id: newUpperUUID(), kind: 'card', label: `@${item.label}`, textContent: resolved },
        ]);
        onDraftChange(stripped);
      } else {
        onToast(`Could not attach “${item.label}” (empty or not yet run).`, 'info');
        onDraftChange(`${stripped}@${item.label} `);
      }
    } else {
      onDraftChange(`${stripped}@${item.relativePath} `);
    }
    setPopoverDismissedToken(null);
    textareaRef.current?.focus();
  };

  const submitCurrent = async () => {
    const trimmed = draft.trim();
    if ((!trimmed && attachments.length === 0) || isBusy || disabled) return;

    // Intercept manually typed slash commands (e.g. `/clear`, `/diff`, `/clipboard`, or discovered skills)
    if (trimmed.startsWith('/')) {
      const firstSpace = trimmed.search(/\s/);
      const cmdName = (firstSpace >= 0 ? trimmed.slice(1, firstSpace) : trimmed.slice(1)).toLowerCase();
      const remainder = firstSpace >= 0 ? trimmed.slice(firstSpace + 1).trim() : '';
      if (cmdName === 'clear' && !remainder) {
        onDraftChange('');
        onClearConversation();
        return;
      }
      if (cmdName === 'diff' && !remainder) {
        onDraftChange('');
        onOpenDiffSheet();
        return;
      }
      if (cmdName === 'clipboard' && !remainder) {
        onDraftChange('');
        void handleAttachClipboard();
        return;
      }
      const allCmds = discovery?.commands ?? BUILT_IN_AI_SLASH_COMMANDS;
      const matched = allCmds.find((c) => c.name.toLowerCase() === cmdName && c.promptBody);
      if (matched?.promptBody) {
        const expandedCmd = remainder ? `${matched.promptBody}\n\n${remainder}` : matched.promptBody;
        const contextBlocks: string[] = [];
        const attachedFilePaths: string[] = [];
        for (const att of attachments) {
          if (att.filePath) {
            attachedFilePaths.push(att.filePath);
          } else if (att.textContent) {
            contextBlocks.push(`### Context (${att.label})\n${att.textContent}`);
          }
        }
        const finalExpanded =
          contextBlocks.length > 0 ? `${contextBlocks.join('\n\n')}\n\n${expandedCmd}` : expandedCmd;
        onDraftChange('');
        setAttachments([]);
        await onSubmit({ displayText: trimmed, expandedPrompt: finalExpanded, attachedFilePaths });
        return;
      }
    }

    const contextBlocks: string[] = [];
    const attachedFilePaths: string[] = [];
    for (const att of attachments) {
      if (att.filePath) {
        attachedFilePaths.push(att.filePath);
      } else if (att.textContent) {
        contextBlocks.push(`### Context (${att.label})\n${att.textContent}`);
      }
    }

    const displayText = trimmed || `Sent ${attachments.map((a) => a.label).join(', ')}`;
    const expandedPrompt =
      contextBlocks.length > 0
        ? `${contextBlocks.join('\n\n')}\n\n${trimmed || 'Analyze the attached context.'}`
        : trimmed || 'Analyze the attached files.';

    onDraftChange('');
    setAttachments([]);
    await onSubmit({ displayText, expandedPrompt, attachedFilePaths });
  };

  const handleKeyDown = (e: React.KeyboardEvent<HTMLTextAreaElement>) => {
    if (popoverCount > 0) {
      if (e.key === 'ArrowDown') {
        e.preventDefault();
        setActivePopoverIdx((i) => (i + 1) % popoverCount);
        return;
      }
      if (e.key === 'ArrowUp') {
        e.preventDefault();
        setActivePopoverIdx((i) => (i - 1 + popoverCount) % popoverCount);
        return;
      }
      if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        setPopoverDismissedToken(activeTokenKey);
        return;
      }
      if (e.key === 'Tab' || (e.key === 'Enter' && !e.shiftKey)) {
        e.preventDefault();
        if (showSlashPopover) {
          applySlashCommand(slashCandidates[clampedIdx]);
        } else if (showAtPopover) {
          void applyAtCandidate(atCandidates[clampedIdx]);
        }
        return;
      }
    }
    if (e.key === 'Enter' && !e.shiftKey) {
      e.preventDefault();
      void submitCurrent();
    }
  };

  const handleDropFiles = (e: React.DragEvent<HTMLDivElement>) => {
    e.preventDefault();
    const files = Array.from(e.dataTransfer.files ?? []);
    if (files.length === 0) return;
    const next: ComposerAttachment[] = [];
    for (const file of files) {
      const fp = window.summon.getPathForFile?.(file);
      if (!fp) continue;
      const isImg = /\.(png|jpe?g|webp|gif)$/i.test(file.name);
      next.push({
        id: newUpperUUID(),
        kind: isImg ? 'image' : 'file',
        label: file.name,
        filePath: fp,
      });
    }
    if (next.length > 0) {
      setAttachments((prev) => [...prev, ...next]);
    }
  };

  return (
    <div
      style={{
        position: 'relative',
        borderTop: '1px solid var(--border)',
        background: 'var(--bg-header)',
        padding: '8px 12px 10px',
        display: 'flex',
        flexDirection: 'column',
        gap: 7,
      }}
      onDragOver={(e) => e.preventDefault()}
      onDrop={handleDropFiles}
    >
      {/* Docked Slash / @-Mention Popover */}
      {(showSlashPopover || showAtPopover) && (
        <div
          className="summon-panel"
          style={{
            position: 'absolute',
            left: 12,
            right: 12,
            bottom: 'calc(100% + 4px)',
            maxHeight: 220,
            overflowY: 'auto',
            padding: 6,
            zIndex: 50,
            display: 'flex',
            flexDirection: 'column',
            gap: 2,
          }}
        >
          <div style={{ fontSize: 10.5, fontWeight: 700, color: 'var(--text-secondary)', padding: '2px 6px 4px' }}>
            {showSlashPopover ? 'Slash Commands (↑↓ · Tab/Enter)' : 'Reference Card or Workspace File (@)'}
          </div>
          {showSlashPopover
            ? slashCandidates.map((cmd, idx) => (
                <button
                  key={`${cmd.source}:${cmd.name}`}
                  type="button"
                  onMouseDown={(e) => {
                    e.preventDefault();
                    applySlashCommand(cmd);
                  }}
                  style={{
                    textAlign: 'left',
                    padding: '5px 8px',
                    borderRadius: 6,
                    border: 'none',
                    background: idx === clampedIdx ? 'color-mix(in srgb, var(--accent) 18%, transparent)' : 'transparent',
                    color: 'var(--text-primary)',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    gap: 8,
                    fontSize: 12,
                    cursor: 'pointer',
                  }}
                >
                  <span style={{ fontFamily: 'var(--font-mono)', fontWeight: 600 }}>/{cmd.name}</span>
                  <span style={{ fontSize: 11, color: 'var(--text-secondary)', flex: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                    {cmd.description}
                  </span>
                  <span style={{ fontSize: 10, color: 'var(--text-secondary)', opacity: 0.75 }}>{cmd.source}</span>
                </button>
              ))
            : atCandidates.map((item, idx) => (
                <button
                  key={item.id}
                  type="button"
                  onMouseDown={(e) => {
                    e.preventDefault();
                    void applyAtCandidate(item);
                  }}
                  style={{
                    textAlign: 'left',
                    padding: '5px 8px',
                    borderRadius: 6,
                    border: 'none',
                    background: idx === clampedIdx ? 'color-mix(in srgb, var(--accent) 18%, transparent)' : 'transparent',
                    color: 'var(--text-primary)',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    gap: 8,
                    fontSize: 12,
                    cursor: 'pointer',
                  }}
                >
                  <span style={{ fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                    {item.kind === 'card' ? '◈ ' : '📄 '}
                    {item.label}
                  </span>
                  <span style={{ fontSize: 10.5, color: 'var(--text-secondary)', flexShrink: 0 }}>{item.detail}</span>
                </button>
              ))}
        </div>
      )}

      {/* Attachment Chips */}
      {attachments.length > 0 && (
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5 }}>
          {attachments.map((att) => (
            <span
              key={att.id}
              style={{
                display: 'inline-flex',
                alignItems: 'center',
                gap: 5,
                fontSize: 11,
                padding: '2px 7px',
                borderRadius: 99,
                background: 'var(--bg-subtle)',
                border: '1px solid var(--border)',
                color: 'var(--text-primary)',
              }}
            >
              <span>
                {att.kind === 'image' ? '🖼' : att.kind === 'clipboard_text' ? '📋' : att.kind === 'card' ? '◈' : '📎'}{' '}
                {att.label}
              </span>
              <button
                type="button"
                onClick={() => setAttachments((prev) => prev.filter((a) => a.id !== att.id))}
                style={{
                  background: 'transparent',
                  border: 'none',
                  color: 'var(--text-secondary)',
                  cursor: 'pointer',
                  padding: 0,
                  lineHeight: 1,
                }}
                aria-label={`Remove ${att.label}`}
              >
                ×
              </button>
            </span>
          ))}
        </div>
      )}

      {/* Multiline Prompt Textarea */}
      <textarea
        ref={textareaRef}
        className="summon-input"
        rows={2}
        value={draft}
        disabled={disabled}
        onChange={(e) => {
          setPopoverDismissedToken(null);
          setActivePopoverIdx(0);
          onDraftChange(e.target.value);
        }}
        onKeyDown={handleKeyDown}
        placeholder={placeholder}
        style={{
          width: '100%',
          resize: 'none',
          minHeight: 48,
          maxHeight: 140,
          lineHeight: 1.45,
          fontSize: 12.5,
          padding: '7px 10px',
          fontFamily: 'inherit',
        }}
      />

      {/* Bottom Live Controls Strip */}
      <div style={{ display: 'flex', alignItems: 'center', gap: 6, flexWrap: 'wrap' }}>
        <AIAgentModelPicker
          mode={mode}
          variant="compactPill"
          providerId={providerId}
          modelId={modelId}
          registry={registry}
          disabled={isBusy}
          onRefreshRegistry={onRefreshRegistry}
          onSelect={onSelectProviderModel}
        />

        {capability.supportsPermissionMode && (
          <select
            className="summon-input"
            title="Agent Permission Mode"
            value={
              capability.supportedPermissionModes.includes(permissionMode)
                ? permissionMode
                : capability.supportedPermissionModes[0]
            }
            disabled={isBusy}
            onChange={(e) => onChangePermissionMode(e.target.value as AITaskPermissionMode)}
            style={{ width: 'auto', fontSize: 11, padding: '3px 6px', height: 26 }}
          >
            {capability.supportedPermissionModes.map((modeOpt) => (
              <option key={modeOpt} value={modeOpt}>
                {AI_PERMISSION_MODE_LABELS[modeOpt]}
              </option>
            ))}
          </select>
        )}

        {capability.supportsReasoningEffort && (
          <select
            className="summon-input"
            title="Reasoning Effort"
            value={
              capability.supportedEffortLevels.includes(reasoningEffort)
                ? reasoningEffort
                : capability.supportedEffortLevels[0] ?? 'default'
            }
            disabled={isBusy}
            onChange={(e) => onChangeReasoningEffort(e.target.value as AIReasoningEffort)}
            style={{ width: 'auto', fontSize: 11, padding: '3px 6px', height: 26 }}
          >
            {capability.supportedEffortLevels.map((lvl) => (
              <option key={lvl} value={lvl}>
                Effort: {lvl[0].toUpperCase() + lvl.slice(1)}
              </option>
            ))}
          </select>
        )}

        {capability.supportsWorkingDirectory && (
          <button
            type="button"
            className="summon-btn"
            style={{ fontSize: 11, padding: '3px 7px', height: 26 }}
            title={
              worktreeBranchName
                ? `Isolated worktree (${worktreeBranchName}) — clean up the worktree to switch folders`
                : `Working folder: ${workingDirectory || '~'}`
            }
            disabled={isBusy || Boolean(worktreeBranchName)}
            onClick={onPickWorkingDirectory}
          >
            {worktreeBranchName ? '⎇' : '📁'} {folderDisplayName(workingDirectory)}
          </button>
        )}

        <div style={{ flex: 1 }} />

        <button
          type="button"
          className="summon-icon-btn"
          title="Attach file or image (or drag & drop)"
          disabled={isBusy}
          onClick={() => void handlePickFiles()}
        >
          <IconGlyph lucideName="Paperclip" size={13} />
        </button>

        <button
          type="button"
          className="summon-icon-btn"
          title="Attach current clipboard text or screenshot (/clipboard)"
          disabled={isBusy}
          onClick={() => void handleAttachClipboard()}
        >
          <IconGlyph lucideName="Clipboard" size={13} />
        </button>

        {estimatedTotalTokens > 0 && (
          <span
            style={{
              fontSize: 10.5,
              fontFamily: 'var(--font-mono)',
              color: 'var(--text-secondary)',
              padding: '2px 6px',
              borderRadius: 99,
              background: 'var(--bg-subtle)',
              border: '1px solid var(--border)',
            }}
            title="Approximate composer input tokens"
          >
            ~{estimatedTotalTokens} tok
          </span>
        )}

        {isBusy ? (
          <button type="button" className="summon-btn danger" style={{ fontSize: 11.5, padding: '4px 10px' }} onClick={onStop}>
            Stop
          </button>
        ) : (
          <button
            type="button"
            className="summon-btn primary"
            style={{ fontSize: 11.5, padding: '4px 12px' }}
            disabled={disabled || (!draft.trim() && attachments.length === 0)}
            onClick={() => void submitCurrent()}
          >
            Send ↵
          </button>
        )}
      </div>
    </div>
  );
};

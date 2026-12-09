// Line-Annotated Floating Git Diff Review Sheet for Windows AI Cards (1:1 parity with macOS `AIGitDiffSheetView.swift`).
// Lets users inspect per-file diffs, click any line to pin `@file:line`, revert a file with 2-step confirmation,
// draft commit/PR summaries, and send inline review notes directly back to the active AI session.

import React, { useEffect, useMemo, useState } from 'react';
import { annotateDiffLines } from '../../../shared/aiHelpers';
import { AIGitDiffSnapshot } from '../../../shared/ipcContract';
import { IconGlyph } from '../../components/IconGlyph';

export interface AIGitDiffSheetProps {
  snapshot: AIGitDiffSnapshot;
  loading: boolean;
  isBusy?: boolean;
  onRefresh: () => void;
  onClose: () => void;
  onSendReviewNote: (note: string) => void;
  onCopyToast: (message: string, tone?: 'info' | 'error') => void;
}

function statusBadgeStyle(code: string): { bg: string; color: string; label: string } {
  const c = code.trim().toUpperCase();
  if (c === '?' || c === '??' || c === 'A') {
    return { bg: 'rgba(34, 197, 94, 0.16)', color: '#22c55e', label: c === '?' || c === '??' ? 'NEW' : 'ADD' };
  }
  if (c === 'D') {
    return { bg: 'rgba(239, 68, 68, 0.16)', color: '#f87171', label: 'DEL' };
  }
  if (c === 'R') {
    return { bg: 'rgba(59, 130, 246, 0.16)', color: '#60a5fa', label: 'REN' };
  }
  return { bg: 'rgba(245, 158, 11, 0.16)', color: '#f59e0b', label: 'MOD' };
}

export const AIGitDiffSheet: React.FC<AIGitDiffSheetProps> = ({
  snapshot,
  loading,
  isBusy = false,
  onRefresh,
  onClose,
  onSendReviewNote,
  onCopyToast,
}) => {
  const [selectedPath, setSelectedPath] = useState<string>(snapshot.files[0]?.path ?? '');
  const [reviewNote, setReviewNote] = useState('');
  const [confirmRevert, setConfirmRevert] = useState(false);
  const [reverting, setReverting] = useState(false);

  useEffect(() => {
    if (!snapshot.files.some((f) => f.path === selectedPath)) {
      setSelectedPath(snapshot.files[0]?.path ?? '');
      setConfirmRevert(false);
    }
  }, [snapshot.files, selectedPath]);

  const selectedFile = useMemo(
    () => snapshot.files.find((f) => f.path === selectedPath) ?? snapshot.files[0] ?? null,
    [snapshot.files, selectedPath]
  );

  const selectedDiffText = selectedFile ? snapshot.diffByPath[selectedFile.path] ?? '' : '';
  const annotatedLines = useMemo(() => annotateDiffLines(selectedDiffText), [selectedDiffText]);

  const totals = useMemo(() => {
    let adds = 0;
    let dels = 0;
    for (const f of snapshot.files) {
      adds += f.additions;
      dels += f.deletions;
    }
    return { adds, dels };
  }, [snapshot.files]);

  const handlePinLine = (lineNum: number | null) => {
    if (!selectedFile || lineNum === null) return;
    const token = `@${selectedFile.path}:${lineNum}`;
    setReviewNote((prev) => {
      if (prev.includes(token)) return prev;
      return prev.trim() ? `${prev.trimEnd()} ${token} ` : `${token} `;
    });
  };

  const handleRevertSelected = async () => {
    if (!selectedFile || reverting) return;
    setReverting(true);
    try {
      const res = await window.summon.aiGitDiscardFile(
        snapshot.directory,
        selectedFile.path,
        selectedFile.isUntracked
      );
      setConfirmRevert(false);
      if (!res.ok) {
        onCopyToast(res.error ?? 'Could not revert file.', 'error');
      } else {
        onCopyToast(`Reverted ${selectedFile.path}`, 'info');
        onRefresh();
      }
    } catch (err) {
      onCopyToast(err instanceof Error ? err.message : 'Could not revert file.', 'error');
    } finally {
      setReverting(false);
    }
  };

  const handleDraftCommitPR = () => {
    if (isBusy) return;
    const fileList = snapshot.files
      .slice(0, 20)
      .map((f) => `- ${f.path} (+${f.additions}/-${f.deletions})`)
      .join('\n');
    const boundedDiff = snapshot.rawDiff ? snapshot.rawDiff.slice(0, 16_000) : '';
    const diffSection = boundedDiff
      ? `\n\n\`\`\`diff\n${boundedDiff}${snapshot.rawDiff.length > 16_000 ? '\n... (truncated)' : ''}\n\`\`\``
      : '';
    const prompt = `Review the current Git changes on branch \`${snapshot.branchName || 'HEAD'}\` (${snapshot.files.length} files, +${totals.adds}/-${totals.dels}):\n${fileList}${diffSection}\n\nDraft a concise conventional commit message and a clear PR summary with bullet points and testing notes.`;
    onSendReviewNote(prompt);
    onClose();
  };

  const handleSubmitNote = (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = reviewNote.trim();
    if (!trimmed || isBusy) return;
    const contextHeader = selectedFile ? `Regarding \`${selectedFile.path}\`:\n` : '';
    onSendReviewNote(`${contextHeader}${trimmed}`);
    setReviewNote('');
    onClose();
  };

  return (
    <div
      style={{
        position: 'absolute',
        inset: 0,
        zIndex: 40,
        background: 'var(--bg-panel)',
        display: 'flex',
        flexDirection: 'column',
        overflow: 'hidden',
      }}
      onPointerDown={(e) => e.stopPropagation()}
    >
      {/* Sheet Header */}
      <div
        style={{
          padding: '9px 12px',
          background: 'var(--bg-header)',
          borderBottom: '1px solid var(--border)',
          display: 'flex',
          alignItems: 'center',
          gap: 8,
          flexWrap: 'wrap',
        }}
      >
        <button type="button" className="summon-icon-btn" title="Back to conversation (Esc)" onClick={onClose}>
          <IconGlyph lucideName="ChevronLeft" size={15} />
        </button>
        <strong style={{ fontSize: 13, fontFamily: 'var(--font-title)' }}>
          Git Changes ({snapshot.files.length})
        </strong>
        {snapshot.branchName && (
          <span
            style={{
              fontSize: 11,
              fontFamily: 'var(--font-mono)',
              padding: '1px 7px',
              borderRadius: 99,
              background: 'var(--bg-subtle)',
              border: '1px solid var(--border)',
            }}
          >
            ⎇ {snapshot.branchName}
          </span>
        )}
        <span style={{ fontSize: 11.5, fontFamily: 'var(--font-mono)', color: '#22c55e' }}>+{totals.adds}</span>
        <span style={{ fontSize: 11.5, fontFamily: 'var(--font-mono)', color: '#f87171' }}>-{totals.dels}</span>

        <div style={{ flex: 1 }} />

        <button
          type="button"
          className="summon-btn"
          style={{ fontSize: 11, padding: '3px 8px' }}
          disabled={loading}
          onClick={onRefresh}
        >
          {loading ? 'Refreshing…' : 'Refresh'}
        </button>
        <button
          type="button"
          className="summon-btn primary"
          style={{ fontSize: 11, padding: '3px 8px' }}
          disabled={snapshot.files.length === 0 || isBusy}
          title={isBusy ? 'Wait for the current turn to finish first' : undefined}
          onClick={handleDraftCommitPR}
        >
          Draft Commit / PR
        </button>
        <button
          type="button"
          className="summon-btn"
          style={{ fontSize: 11, padding: '3px 8px' }}
          disabled={selectedFile ? !selectedDiffText : !snapshot.rawDiff}
          onClick={() => {
            const textToCopy = selectedFile ? selectedDiffText : snapshot.rawDiff;
            if (!textToCopy) {
              onCopyToast('No textual diff available for this file.', 'info');
              return;
            }
            void window.summon.writePlainClipboard(textToCopy);
            onCopyToast(selectedFile ? `Copied diff for ${selectedFile.path}` : 'Copied full diff', 'info');
          }}
        >
          Copy Diff
        </button>
        <button
          type="button"
          className="summon-btn"
          style={{ fontSize: 11, padding: '3px 8px' }}
          onClick={() => void window.summon.aiRevealPath(snapshot.directory)}
        >
          Open Folder
        </button>
      </div>

      {snapshot.isTruncated && (
        <div
          style={{
            padding: '5px 12px',
            fontSize: 11.5,
            background: 'rgba(245, 158, 11, 0.12)',
            borderBottom: '1px solid rgba(245, 158, 11, 0.35)',
            color: '#f59e0b',
          }}
        >
          Diff output was truncated at 250 KB for responsiveness. Use Open Folder for full repository history.
        </div>
      )}

      {/* 2-Pane Body */}
      <div style={{ flex: 1, minHeight: 0, display: 'flex', overflow: 'hidden' }}>
        {/* Left File List */}
        <div
          style={{
            width: 225,
            flexShrink: 0,
            borderRight: '1px solid var(--border)',
            background: 'var(--bg-subtle)',
            overflowY: 'auto',
            padding: 6,
            display: 'flex',
            flexDirection: 'column',
            gap: 3,
          }}
        >
          {snapshot.files.length === 0 ? (
            <div style={{ padding: 12, fontSize: 12, color: 'var(--text-secondary)' }}>
              Working tree is clean.
            </div>
          ) : (
            snapshot.files.map((file) => {
              const active = selectedFile?.path === file.path;
              const badge = statusBadgeStyle(file.statusCode);
              const parts = file.path.split('/');
              const fileName = parts[parts.length - 1] ?? file.path;
              const dirPart = parts.slice(0, -1).join('/');
              return (
                <button
                  key={file.path}
                  type="button"
                  onClick={() => {
                    setSelectedPath(file.path);
                    setConfirmRevert(false);
                  }}
                  style={{
                    textAlign: 'left',
                    padding: '6px 8px',
                    borderRadius: 7,
                    border: active ? '1px solid var(--accent)' : '1px solid transparent',
                    background: active ? 'color-mix(in srgb, var(--accent) 14%, transparent)' : 'transparent',
                    color: 'var(--text-primary)',
                    display: 'flex',
                    flexDirection: 'column',
                    gap: 2,
                    cursor: 'pointer',
                  }}
                >
                  <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                    <span
                      style={{
                        fontSize: 9.5,
                        fontWeight: 700,
                        fontFamily: 'var(--font-mono)',
                        padding: '0 4px',
                        borderRadius: 4,
                        background: badge.bg,
                        color: badge.color,
                        flexShrink: 0,
                      }}
                    >
                      {badge.label}
                    </span>
                    <span
                      style={{
                        fontSize: 12,
                        fontWeight: active ? 650 : 500,
                        overflow: 'hidden',
                        textOverflow: 'ellipsis',
                        whiteSpace: 'nowrap',
                        flex: 1,
                      }}
                      title={file.path}
                    >
                      {fileName}
                    </span>
                  </div>
                  <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 6 }}>
                    <span
                      style={{
                        fontSize: 10.5,
                        color: 'var(--text-secondary)',
                        overflow: 'hidden',
                        textOverflow: 'ellipsis',
                        whiteSpace: 'nowrap',
                      }}
                    >
                      {dirPart || '.'}
                    </span>
                    <span style={{ fontSize: 10.5, fontFamily: 'var(--font-mono)', flexShrink: 0 }}>
                      <span style={{ color: '#22c55e' }}>+{file.additions}</span>{' '}
                      <span style={{ color: '#f87171' }}>-{file.deletions}</span>
                    </span>
                  </div>
                </button>
              );
            })
          )}
        </div>

        {/* Right Annotated Diff Pane */}
        <div style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
          {selectedFile && (
            <div
              style={{
                padding: '6px 10px',
                borderBottom: '1px solid var(--border)',
                background: 'var(--bg-header)',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'space-between',
                gap: 8,
              }}
            >
              <span
                style={{
                  fontSize: 11.5,
                  fontFamily: 'var(--font-mono)',
                  overflow: 'hidden',
                  textOverflow: 'ellipsis',
                  whiteSpace: 'nowrap',
                }}
                title={selectedFile.path}
              >
                {selectedFile.path}
              </span>
              <div style={{ display: 'flex', alignItems: 'center', gap: 6, flexShrink: 0 }}>
                <span style={{ fontSize: 10.5, color: 'var(--text-secondary)' }}>Click any line to cite @file:line</span>
                {confirmRevert ? (
                  <>
                    <button
                      type="button"
                      className="summon-btn danger"
                      style={{ fontSize: 11, padding: '2px 7px' }}
                      disabled={reverting}
                      onClick={() => void handleRevertSelected()}
                    >
                      {reverting ? 'Reverting…' : 'Confirm Revert'}
                    </button>
                    <button
                      type="button"
                      className="summon-btn"
                      style={{ fontSize: 11, padding: '2px 7px' }}
                      onClick={() => setConfirmRevert(false)}
                    >
                      Cancel
                    </button>
                  </>
                ) : (
                  <button
                    type="button"
                    className="summon-btn danger"
                    style={{ fontSize: 11, padding: '2px 7px' }}
                    onClick={() => setConfirmRevert(true)}
                  >
                    Revert File
                  </button>
                )}
              </div>
            </div>
          )}

          <div
            style={{
              flex: 1,
              overflow: 'auto',
              fontFamily: 'var(--font-mono)',
              fontSize: 11.5,
              lineHeight: 1.48,
              background: 'var(--bg-panel)',
              userSelect: 'text',
            }}
          >
            {annotatedLines.length === 0 ? (
              <div style={{ padding: 14, color: 'var(--text-secondary)', fontFamily: 'inherit' }}>
                {selectedFile ? 'Binary file or no textual diff available.' : 'Select a modified file to inspect its diff.'}
              </div>
            ) : (
              annotatedLines.map((line) => {
                const bg = line.isAddition
                  ? 'rgba(34, 197, 94, 0.12)'
                  : line.isDeletion
                    ? 'rgba(239, 68, 68, 0.12)'
                    : line.isHunkHeader
                      ? 'color-mix(in srgb, var(--accent) 12%, transparent)'
                      : 'transparent';
                const fg = line.isAddition
                  ? '#22c55e'
                  : line.isDeletion
                    ? '#f87171'
                    : line.isHunkHeader || line.isMetaHeader
                      ? 'var(--text-secondary)'
                      : 'var(--text-primary)';
                const clickableLine = line.newLineNumber ?? line.oldLineNumber;
                return (
                  <div
                    key={line.id}
                    onClick={() => handlePinLine(clickableLine)}
                    title={clickableLine !== null ? `Click to reference @${selectedFile?.path}:${clickableLine}` : undefined}
                    style={{
                      display: 'flex',
                      background: bg,
                      color: fg,
                      cursor: clickableLine !== null ? 'pointer' : 'default',
                      padding: '0 8px',
                      minWidth: 'max-content',
                    }}
                  >
                    <span
                      style={{
                        width: 36,
                        flexShrink: 0,
                        textAlign: 'right',
                        paddingRight: 8,
                        opacity: 0.48,
                        userSelect: 'none',
                      }}
                    >
                      {line.oldLineNumber ?? ''}
                    </span>
                    <span
                      style={{
                        width: 36,
                        flexShrink: 0,
                        textAlign: 'right',
                        paddingRight: 10,
                        opacity: 0.55,
                        userSelect: 'none',
                        borderRight: '1px solid var(--border)',
                        marginRight: 10,
                      }}
                    >
                      {line.newLineNumber ?? ''}
                    </span>
                    <span style={{ whiteSpace: 'pre' }}>{line.text}</span>
                  </div>
                );
              })
            )}
          </div>
        </div>
      </div>

      {/* Inline Review-to-Agent Footer */}
      <form
        onSubmit={handleSubmitNote}
        style={{
          padding: '8px 12px',
          borderTop: '1px solid var(--border)',
          background: 'var(--bg-header)',
          display: 'flex',
          gap: 8,
          alignItems: 'center',
        }}
      >
        <input
          className="summon-input"
          value={reviewNote}
          onChange={(e) => setReviewNote(e.target.value)}
          placeholder="Click any diff line to cite @file:line, or type a review note to send back to the agent…"
          style={{ flex: 1, fontSize: 12 }}
        />
        <button type="submit" className="summon-btn primary" disabled={!reviewNote.trim() || isBusy}>
          Send to Agent
        </button>
      </form>
    </div>
  );
};

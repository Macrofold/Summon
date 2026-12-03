// Modular Card Editor sections for `ai_task`, `ai_chat`, and `TokenMetricsFooter` (`EXP07`, `EXP09`).

import React, { useEffect, useState } from 'react';
import { AIAgentRegistrySnapshotPayload } from '../../../shared/ipcContract';
import { analyzeCardTokens, formatDetailedTokenFooter } from '../../../shared/tokenEstimator';
import {
  AIChatPayload,
  AITaskDeliveryMode,
  AITaskNotifyMode,
  AITaskPayload,
  AITaskPermissionMode,
  AITaskWorktreeMode,
  Card,
} from '../../../shared/types';
import { useCanvasStore } from '../../store/useCanvasStore';
import { SnippetEditor } from '../SnippetEditor';

const TOKEN_BUDGET_PRESETS: ReadonlyArray<{ label: string; value: number | null }> = [
  { label: 'No budget warning', value: null },
  { label: '4,000 tokens', value: 4_000 },
  { label: '8,000 tokens', value: 8_000 },
  { label: '16,000 tokens', value: 16_000 },
  { label: '32,000 tokens', value: 32_000 },
  { label: '128,000 tokens', value: 128_000 },
];

export const TokenMetricsFooter: React.FC<{ card: Card }> = ({ card }) => {
  const cardsById = useCanvasStore((s) => s.cardsById);
  const mutate = useCanvasStore((s) => s.mutate);
  const [open, setOpen] = useState(false);
  const [report, setReport] = useState(() => analyzeCardTokens(card, cardsById));

  // Debounce token analysis (180 ms) so typing in large composed prompts stays silky smooth
  useEffect(() => {
    const timer = window.setTimeout(() => {
      setReport(analyzeCardTokens(card, cardsById));
    }, 180);
    return () => window.clearTimeout(timer);
  }, [card, cardsById]);

  if (card.cardType !== 'snippet' && card.cardType !== 'scratchpad' && card.cardType !== 'ai_task') {
    return null;
  }

  const updateBudgetWarning = (limit: number | null) => {
    const prev = (card.typePayload ?? {}) as Record<string, unknown>;
    void mutate({
      type: 'updateCard',
      cardId: card.id,
      patch: { typePayload: { ...prev, tokenBudgetWarning: limit } as Card['typePayload'] },
    });
  };

  return (
    <div style={{ position: 'relative' }}>
      <button
        type="button"
        className="summon-btn"
        style={{
          padding: '3px 9px',
          fontSize: 11,
          color: report.isOverBudget ? '#f59e0b' : 'var(--text-secondary)',
          borderColor: report.isOverBudget ? 'rgba(245, 158, 11, 0.5)' : undefined,
        }}
        onClick={() => setOpen((o) => !o)}
      >
        {report.isOverBudget && report.budgetLimit
          ? `~${report.total.estimatedTokens.toLocaleString()} / ${report.budgetLimit.toLocaleString()} tok`
          : formatDetailedTokenFooter(report.total)}
      </button>

      {open && (
        <div
          className="summon-panel"
          style={{
            position: 'absolute',
            bottom: '100%',
            right: 0,
            marginBottom: 8,
            width: 280,
            padding: 12,
            zIndex: 900,
            display: 'flex',
            flexDirection: 'column',
            gap: 8,
          }}
        >
          <div style={{ fontWeight: 700, fontSize: 12 }}>Resolved Output Breakdown</div>
          {report.breakdown.length === 0 ? (
            <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>Empty output</div>
          ) : (
            report.breakdown.map((b) => (
              <div key={b.id} style={{ display: 'flex', justifyContent: 'space-between', fontSize: 11.5, gap: 8 }}>
                <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{b.label}</span>
                <span style={{ fontFamily: 'monospace', color: 'var(--text-secondary)', flexShrink: 0 }}>
                  ~{b.metrics.estimatedTokens} tok · {b.metrics.words}w
                </span>
              </div>
            ))
          )}
          <label style={{ display: 'flex', flexDirection: 'column', gap: 4, paddingTop: 6, borderTop: '1px solid var(--border)' }}>
            <span style={{ fontSize: 11, color: 'var(--text-secondary)' }}>Token Budget Warning</span>
            <select
              className="summon-input"
              style={{ fontSize: 11.5, padding: '3px 6px' }}
              value={report.budgetLimit ?? ''}
              onChange={(e) => updateBudgetWarning(e.target.value ? Number(e.target.value) : null)}
            >
              {TOKEN_BUDGET_PRESETS.map((opt) => (
                <option key={opt.label} value={opt.value ?? ''}>
                  {opt.label}
                </option>
              ))}
            </select>
          </label>
        </div>
      )}
    </div>
  );
};

export const AICardEditorPanel: React.FC<{ card: Card }> = ({ card }) => {
  const mutate = useCanvasStore((s) => s.mutate);
  const activateCard = useCanvasStore((s) => s.activateCard);
  const [registry, setRegistry] = useState<AIAgentRegistrySnapshotPayload | null>(null);

  useEffect(() => {
    void window.summon.aiGetRegistry?.().then((r) => {
      if (r) setRegistry(r);
    });
  }, []);

  if (card.cardType === 'ai_task') {
    const p: AITaskPayload = (card.typePayload as AITaskPayload | null) ?? {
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
    const groups = registry?.groupedOptionsForTask ?? [];
    const currentKey = `${p.providerId}|${p.modelId}`;
    const isCLI = p.providerId.startsWith('agent:');

    const patchPayload = (partial: Partial<AITaskPayload>) => {
      void mutate({
        type: 'updateCard',
        cardId: card.id,
        patch: { typePayload: { ...p, ...partial } },
      });
    };

    return (
      <div style={{ padding: 12, borderRadius: 10, border: '1px solid var(--border)', background: 'var(--bg-subtle)', display: 'flex', flexDirection: 'column', gap: 10 }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <strong style={{ fontSize: 12.5 }}>AI Task Configuration</strong>
          <button
            type="button"
            className="summon-btn primary"
            style={{ padding: '4px 10px', fontSize: 12 }}
            onClick={() => void activateCard(card.id, { forceNewAITaskRun: true })}
          >
            ▶ Run Task
          </button>
        </div>

        <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
          <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>Agent / Model</span>
          <select
            className="summon-input"
            value={currentKey}
            onChange={(e) => {
              const [providerId, ...rest] = e.target.value.split('|');
              patchPayload({ providerId, modelId: rest.join('|') || 'default' });
            }}
          >
            {!groups.some((g) => g.options.some((o) => o.id === currentKey)) && (
              <option value={currentKey}>
                {p.providerId} · {p.modelId}
              </option>
            )}
            {groups.map((g) => (
              <optgroup key={g.category} label={g.title}>
                {g.options.map((opt) => (
                  <option key={opt.id} value={opt.id}>
                    {opt.isReady ? opt.displayName : `${opt.displayName} (Setup needed)`}
                  </option>
                ))}
              </optgroup>
            ))}
          </select>
        </label>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
          <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
            Task Prompt (supports @Card references &amp; &#123;&#123;placeholders&#125;&#125;)
          </span>
          <SnippetEditor
            cardId={card.id}
            profileId={card.profileId}
            cardTitle={card.title}
            segments={p.promptSegments}
            onChangeSegments={(nextSegments) => patchPayload({ promptSegments: nextSegments })}
          />
        </div>

        <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
          <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>System Instructions (Optional)</span>
          <textarea
            className="summon-input"
            rows={2}
            value={p.systemInstructions}
            onChange={(e) => patchPayload({ systemInstructions: e.target.value })}
          />
        </label>

        <div style={{ display: 'flex', gap: 8 }}>
          <label style={{ flex: 1, display: 'flex', flexDirection: 'column', gap: 4 }}>
            <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>Delivery</span>
            <select
              className="summon-input"
              value={p.deliveryMode}
              onChange={(e) => patchPayload({ deliveryMode: e.target.value as AITaskDeliveryMode })}
            >
              <option value="open_window_live">Open Result Window Live</option>
              <option value="save_in_card">Save in Card (Background)</option>
              <option value="auto_copy_paste">Auto-Copy / Auto-Paste</option>
            </select>
          </label>
          <label style={{ flex: 1, display: 'flex', flexDirection: 'column', gap: 4 }}>
            <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>Notifications</span>
            <select
              className="summon-input"
              value={p.notifyMode}
              onChange={(e) => patchPayload({ notifyMode: e.target.value as AITaskNotifyMode })}
            >
              <option value="finished_or_input">Finished or Needs Input</option>
              <option value="input_only">Needs Input Only</option>
              <option value="off">Off</option>
            </select>
          </label>
        </div>

        {isCLI && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8, paddingTop: 6, borderTop: '1px solid var(--border)' }}>
            <div style={{ display: 'flex', gap: 6 }}>
              <input
                className="summon-input"
                value={p.workingDirectory}
                onChange={(e) => patchPayload({ workingDirectory: e.target.value })}
                placeholder="Working directory (~)"
                style={{ flex: 1 }}
              />
              <button
                type="button"
                className="summon-btn"
                onClick={async () => {
                  const picked = await window.summon.pickDirectory(p.workingDirectory);
                  if (picked) patchPayload({ workingDirectory: picked });
                }}
              >
                Choose…
              </button>
            </div>
            <div style={{ display: 'flex', gap: 8 }}>
              <select
                className="summon-input"
                value={p.worktreeMode}
                onChange={(e) => patchPayload({ worktreeMode: e.target.value as AITaskWorktreeMode })}
                style={{ flex: 1 }}
              >
                <option value="direct">Run in Folder Directly</option>
                <option value="isolated_worktree">Isolated Git Worktree</option>
              </select>
              <select
                className="summon-input"
                value={p.permissionMode}
                onChange={(e) => patchPayload({ permissionMode: e.target.value as AITaskPermissionMode })}
                style={{ flex: 1 }}
              >
                <option value="interactive">Interactive (Ask)</option>
                <option value="auto_edit">Auto-Approve Edits</option>
                <option value="autonomous_in_worktree">Autonomous Worktree</option>
              </select>
            </div>
            {p.worktreeMode === 'isolated_worktree' && (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
                <input
                  className="summon-input"
                  value={p.baseBranch}
                  onChange={(e) => patchPayload({ baseBranch: e.target.value })}
                  placeholder="Base branch (main)"
                />
                <label style={{ display: 'flex', gap: 6, alignItems: 'center', fontSize: 12 }}>
                  <input
                    type="checkbox"
                    checked={p.copyUntrackedEnv}
                    onChange={(e) => patchPayload({ copyUntrackedEnv: e.target.checked })}
                  />
                  Copy untracked .env* files locally (never staged)
                </label>
              </div>
            )}
          </div>
        )}
      </div>
    );
  }

  if (card.cardType === 'ai_chat') {
    const p: AIChatPayload = (card.typePayload as AIChatPayload | null) ?? {
      providerId: 'agent:claude-code',
      modelId: 'default',
      workingDirectory: '~',
      worktreeMode: 'off',
      baseBranch: 'main',
      copyUntrackedEnv: true,
      initialPrompt: '',
      notifyOnIdlePrompt: true,
      expandedFrame: null,
    };
    const groups = registry?.groupedOptionsForChat ?? [];
    const currentKey = `${p.providerId}|${p.modelId}`;
    const patchPayload = (partial: Partial<AIChatPayload>) => {
      void mutate({
        type: 'updateCard',
        cardId: card.id,
        patch: { typePayload: { ...p, ...partial } },
      });
    };

    return (
      <div style={{ padding: 12, borderRadius: 10, border: '1px solid var(--border)', background: 'var(--bg-subtle)', display: 'flex', flexDirection: 'column', gap: 10 }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <strong style={{ fontSize: 12.5 }}>AI Quick Chat Configuration</strong>
          <button
            type="button"
            className="summon-btn primary"
            style={{ padding: '4px 10px', fontSize: 12 }}
            onClick={() => void activateCard(card.id)}
          >
            Open Chat
          </button>
        </div>

        <select
          className="summon-input"
          value={currentKey}
          onChange={(e) => {
            const [providerId, ...rest] = e.target.value.split('|');
            patchPayload({ providerId, modelId: rest.join('|') || 'default' });
          }}
        >
          {!groups.some((g) => g.options.some((o) => o.id === currentKey)) && (
            <option value={currentKey}>
              {p.providerId} · {p.modelId}
            </option>
          )}
          {groups.map((g) => (
            <optgroup key={g.category} label={g.title}>
              {g.options.map((opt) => (
                <option key={opt.id} value={opt.id}>
                  {opt.displayName}
                </option>
              ))}
            </optgroup>
          ))}
        </select>

        <div style={{ display: 'flex', gap: 6 }}>
          <input
            className="summon-input"
            value={p.workingDirectory}
            onChange={(e) => patchPayload({ workingDirectory: e.target.value })}
            placeholder="Working directory (~)"
            style={{ flex: 1 }}
          />
          <button
            type="button"
            className="summon-btn"
            onClick={async () => {
              const picked = await window.summon.pickDirectory(p.workingDirectory);
              if (picked) patchPayload({ workingDirectory: picked });
            }}
          >
            Choose…
          </button>
        </div>

        <input
          className="summon-input"
          value={p.initialPrompt}
          onChange={(e) => patchPayload({ initialPrompt: e.target.value })}
          placeholder="Optional kickoff prompt or /command"
        />
      </div>
    );
  }

  return null;
};

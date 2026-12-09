// Windows Settings -> AI & Agents tab (`EXP07`, `ai-models-and-agent-settings.md`).

import React, { useEffect, useRef, useState } from 'react';
import { AIAgentRegistrySnapshotPayload } from '../../shared/ipcContract';
import { CustomCLIAgentProfile, newUpperUUID } from '../../shared/types';
import { useCanvasStore } from '../store/useCanvasStore';

/** Splits a CLI argument string while preserving single- or double-quoted phrases cleanly. */
export function parseQuotedCliArgs(input: string): string[] {
  const out: string[] = [];
  let cur = '';
  let quote: '"' | "'" | null = null;
  for (let i = 0; i < input.length; i++) {
    const ch = input[i];
    if (quote) {
      if (ch === quote) {
        quote = null;
      } else if (ch === '\\' && quote === '"' && i + 1 < input.length) {
        cur += input[++i];
      } else {
        cur += ch;
      }
    } else if (ch === '"' || ch === "'") {
      quote = ch;
    } else if (/\s/.test(ch)) {
      if (cur.length > 0) {
        out.push(cur);
        cur = '';
      }
    } else {
      cur += ch;
    }
  }
  if (cur.length > 0) out.push(cur);
  return out;
}

const BYOK_LIST = [
  { id: 'byok:anthropic', label: 'Anthropic (Claude)' },
  { id: 'byok:openai', label: 'OpenAI' },
  { id: 'byok:gemini', label: 'Google Gemini' },
  { id: 'byok:grok', label: 'xAI Grok' },
  { id: 'byok:openrouter', label: 'OpenRouter / Custom OpenAI-Compatible' },
];

export const AISettingsTab: React.FC = () => {
  const customAgents = useCanvasStore((s) => s.local.customCLIAgents ?? []);
  const mutate = useCanvasStore((s) => s.mutate);
  const mountedRef = useRef(true);
  const [snapshot, setSnapshot] = useState<AIAgentRegistrySnapshotPayload | null>(null);
  const [refreshing, setRefreshing] = useState(false);
  const [keyDrafts, setKeyDrafts] = useState<Record<string, string>>({});
  const [testingByokId, setTestingByokId] = useState<string | null>(null);
  const [byokTestStatus, setByokTestStatus] = useState<Record<string, { ok: boolean; message: string }>>({});
  const [ollamaUrl, setOllamaUrl] = useState('http://127.0.0.1:11434');
  const [customOpenAiUrl, setCustomOpenAiUrl] = useState('https://openrouter.ai/api/v1');
  const [worktrees, setWorktrees] = useState<string[]>([]);
  const [removingWorktree, setRemovingWorktree] = useState<string | null>(null);
  const [newAgentName, setNewAgentName] = useState('');
  const [newAgentExe, setNewAgentExe] = useState('');
  const [newAgentArgs, setNewAgentArgs] = useState('-p {prompt}');
  const [newAgentInteractiveArgs, setNewAgentInteractiveArgs] = useState('');
  const [banner, setBanner] = useState<{ text: string; tone: 'info' | 'error' } | null>(null);

  useEffect(() => {
    mountedRef.current = true;
    return () => {
      mountedRef.current = false;
    };
  }, []);

  const load = async (refresh = false) => {
    setRefreshing(true);
    try {
      const [snap, wts] = await Promise.all([
        refresh ? window.summon.aiRefreshRegistry() : window.summon.aiGetRegistry(),
        window.summon.aiListWorktrees(),
      ]);
      if (!mountedRef.current) return;
      setSnapshot(snap);
      if (snap) {
        setOllamaUrl(snap.ollamaBaseURL);
        setCustomOpenAiUrl(snap.customOpenAIBaseURL);
      }
      setWorktrees(wts);
    } catch (err) {
      if (mountedRef.current) {
        setBanner({
          text: err instanceof Error ? err.message : 'Could not refresh AI providers.',
          tone: 'error',
        });
      }
    } finally {
      if (mountedRef.current) setRefreshing(false);
    }
  };

  const saveCustomAgents = async (next: CustomCLIAgentProfile[], msg: string) => {
    try {
      await mutate({
        type: 'updateLocalSettings',
        patch: { customCLIAgents: next },
      });
      if (mountedRef.current) setBanner({ text: msg, tone: 'info' });
      await load(true);
    } catch (err) {
      if (mountedRef.current) {
        setBanner({
          text: err instanceof Error ? err.message : 'Could not save custom CLI agents.',
          tone: 'error',
        });
      }
    }
  };

  const handleSaveApiKey = async (prov: { id: string; label: string }) => {
    const draft = (keyDrafts[prov.id] ?? '').trim();
    if (!draft) return;
    try {
      const ok = await window.summon.aiSaveApiKey(prov.id, draft);
      if (!mountedRef.current) return;
      if (!ok) {
        setBanner({ text: `Could not encrypt and save ${prov.label} API key.`, tone: 'error' });
        return;
      }
      setKeyDrafts((prev) => ({ ...prev, [prov.id]: '' }));
      setByokTestStatus((prev) => {
        const next = { ...prev };
        delete next[prov.id];
        return next;
      });
      setBanner({ text: `Saved ${prov.label} API key locally.`, tone: 'info' });
      await load(false);
    } catch (err) {
      if (mountedRef.current) {
        setBanner({
          text: err instanceof Error ? err.message : `Could not save ${prov.label} API key.`,
          tone: 'error',
        });
      }
    }
  };

  const handleTestByok = async (prov: { id: string; label: string }) => {
    setTestingByokId(prov.id);
    try {
      const res = await window.summon.aiTestByokConnection(prov.id);
      if (!mountedRef.current) return;
      setByokTestStatus((prev) => ({ ...prev, [prov.id]: res }));
    } catch (err) {
      if (mountedRef.current) {
        setByokTestStatus((prev) => ({
          ...prev,
          [prov.id]: {
            ok: false,
            message: err instanceof Error ? err.message : 'Connection test failed.',
          },
        }));
      }
    } finally {
      if (mountedRef.current) setTestingByokId(null);
    }
  };

  const handleApplyCustomOpenAiUrl = async () => {
    try {
      const res = await window.summon.aiSetEndpoints({ customOpenAIBaseURL: customOpenAiUrl });
      if (!mountedRef.current) return;
      if (!res.ok) {
        setBanner({ text: res.error ?? 'Invalid OpenRouter / Custom Base URL.', tone: 'error' });
        return;
      }
      setBanner({ text: 'Updated custom OpenAI-compatible base URL.', tone: 'info' });
    } catch (err) {
      if (mountedRef.current) {
        setBanner({
          text: err instanceof Error ? err.message : 'Failed to update endpoint URL.',
          tone: 'error',
        });
      }
    }
  };

  const handleDetectOllama = async () => {
    try {
      const res = await window.summon.aiSetEndpoints({ ollamaBaseURL: ollamaUrl });
      if (!mountedRef.current) return;
      if (!res.ok) {
        setBanner({ text: res.error ?? 'Invalid Ollama URL.', tone: 'error' });
        return;
      }
      await load(true);
    } catch (err) {
      if (mountedRef.current) {
        setBanner({
          text: err instanceof Error ? err.message : 'Failed to probe Ollama.',
          tone: 'error',
        });
      }
    }
  };

  useEffect(() => {
    void load(true);
  }, []);

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10 }}>
        <div>
          <h2 style={{ margin: 0, fontSize: 16 }}>AI Models &amp; Subscription Agents</h2>
          <div style={{ fontSize: 12, color: 'var(--text-secondary)', marginTop: 2 }}>
            API keys are encrypted strictly on this PC via Windows DPAPI (never synced or exported).
          </div>
        </div>
        <button type="button" className="summon-btn" disabled={refreshing} onClick={() => void load(true)}>
          {refreshing ? 'Scanning…' : 'Refresh'}
        </button>
      </div>

      {banner && (
        <div
          style={{
            padding: '8px 10px',
            borderRadius: 8,
            background: banner.tone === 'error' ? 'rgba(239,68,68,0.12)' : 'var(--bg-subtle)',
            border: `1px solid ${banner.tone === 'error' ? '#ef4444' : 'var(--accent)'}`,
            color: banner.tone === 'error' ? '#f87171' : 'var(--text-primary)',
            fontSize: 12,
          }}
        >
          {banner.text}
        </div>
      )}

      {/* 1. Subscription CLI Agents */}
      <div className="summon-section-card">
        <span className="summon-eyebrow">CLI Agents</span>
        <div style={{ fontWeight: 700, fontSize: 13.5, fontFamily: 'var(--font-title)' }}>Subscription CLI Agents (Native Windows + WSL)</div>
        {(snapshot?.detectedCLIAgents ?? []).map((agent) => (
          <div key={agent.id} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8, paddingTop: 4, borderTop: '1px solid var(--border)' }}>
            <div>
              <div style={{ fontWeight: 600, fontSize: 12.5 }}>
                {agent.name}{' '}
                <span
                  style={{
                    fontSize: 10.5,
                    padding: '1px 6px',
                    borderRadius: 99,
                    background:
                      agent.availability === 'ready'
                        ? 'rgba(34,197,94,0.16)'
                        : agent.availability === 'sign_in_needed'
                          ? 'rgba(245,158,11,0.18)'
                          : 'rgba(148,163,184,0.16)',
                    color:
                      agent.availability === 'ready'
                        ? '#22c55e'
                        : agent.availability === 'sign_in_needed'
                          ? '#f59e0b'
                          : 'var(--text-secondary)',
                  }}
                >
                  {agent.availability === 'ready' ? 'Ready' : agent.availability === 'sign_in_needed' ? 'Sign-In Needed' : 'Not Installed'}
                </span>
              </div>
              <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>{agent.statusDetail}</div>
            </div>
            {agent.isCustom ? (
              <button
                type="button"
                className="summon-btn danger"
                onClick={() => {
                  const customId = agent.id.replace(/^agent:custom:/, '');
                  const next = customAgents.filter((c) => c.id !== customId);
                  void saveCustomAgents(next, `Removed custom CLI agent “${agent.name}”.`);
                }}
              >
                Delete
              </button>
            ) : agent.availability === 'not_installed' ? (
              <button
                type="button"
                className="summon-btn"
                onClick={() => {
                  void window.summon.writePlainClipboard(agent.installCommand);
                  setBanner({ text: `Copied install command: ${agent.installCommand}`, tone: 'info' });
                }}
              >
                Copy Install
              </button>
            ) : agent.availability === 'sign_in_needed' ? (
              <button
                type="button"
                className="summon-btn primary"
                onClick={() => {
                  void window.summon.writePlainClipboard(agent.loginCommand);
                  setBanner({ text: `Copied sign-in command: ${agent.loginCommand}`, tone: 'info' });
                }}
              >
                Copy Sign-In
              </button>
            ) : null}
          </div>
        ))}

        {/* Add Custom CLI Agent */}
        <div style={{ paddingTop: 8, borderTop: '1px solid var(--border)', display: 'flex', flexDirection: 'column', gap: 6 }}>
          <div style={{ fontSize: 12, fontWeight: 600 }}>Add Custom CLI Agent</div>
          <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
            <input
              className="summon-input"
              placeholder="Display name (e.g. Aider)"
              value={newAgentName}
              onChange={(e) => setNewAgentName(e.target.value)}
              style={{ flex: 1, minWidth: 140 }}
            />
            <input
              className="summon-input"
              placeholder="Executable (e.g. aider)"
              value={newAgentExe}
              onChange={(e) => setNewAgentExe(e.target.value)}
              style={{ flex: 1, minWidth: 140 }}
            />
            <input
              className="summon-input"
              placeholder="Headless args (e.g. --message {prompt})"
              value={newAgentArgs}
              onChange={(e) => setNewAgentArgs(e.target.value)}
              style={{ flex: 1.3, minWidth: 160 }}
            />
            <input
              className="summon-input"
              placeholder="Interactive args (optional)"
              value={newAgentInteractiveArgs}
              onChange={(e) => setNewAgentInteractiveArgs(e.target.value)}
              style={{ flex: 1, minWidth: 140 }}
            />
            <button
              type="button"
              className="summon-btn primary"
              disabled={!newAgentName.trim() || !newAgentExe.trim()}
              onClick={() => {
                const args = parseQuotedCliArgs(newAgentArgs.trim());
                const interactive = parseQuotedCliArgs(newAgentInteractiveArgs.trim());
                const profile: CustomCLIAgentProfile = {
                  id: newUpperUUID(),
                  name: newAgentName.trim(),
                  executable: newAgentExe.trim(),
                  interactiveArgs: interactive,
                  headlessTemplateArgs: args.length > 0 ? args : ['-p', '{prompt}'],
                };
                setNewAgentName('');
                setNewAgentExe('');
                setNewAgentArgs('-p {prompt}');
                setNewAgentInteractiveArgs('');
                void saveCustomAgents([...customAgents, profile], `Added custom CLI agent “${profile.name}”.`);
              }}
            >
              Add Agent
            </button>
          </div>
        </div>
      </div>

      {/* 2. API Key Providers (BYOK) */}
      <div style={{ padding: 12, borderRadius: 10, border: '1px solid var(--border)', background: 'var(--bg-subtle)', display: 'flex', flexDirection: 'column', gap: 10 }}>
        <div style={{ fontWeight: 700, fontSize: 13 }}>2. API Key Providers (BYOK — Windows DPAPI Encrypted)</div>
        {BYOK_LIST.map((prov) => {
          const saved = snapshot?.configuredBYOKProviders.includes(prov.id) ?? false;
          const testRes = byokTestStatus[prov.id];
          return (
            <div key={prov.id} style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
                <div style={{ minWidth: 160, width: 185, fontSize: 12.5, fontWeight: 600 }}>
                  {prov.label} {saved && <span style={{ color: '#22c55e', fontSize: 11 }}>✓ Saved</span>}
                </div>
                <input
                  type="password"
                  className="summon-input"
                  value={keyDrafts[prov.id] ?? ''}
                  onChange={(e) => setKeyDrafts((prev) => ({ ...prev, [prov.id]: e.target.value }))}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter') {
                      e.preventDefault();
                      void handleSaveApiKey(prov);
                    }
                  }}
                  placeholder={saved ? '•••••••• (replace key)' : 'Paste API key…'}
                  style={{ flex: 1, minWidth: 160 }}
                />
                <button
                  type="button"
                  className="summon-btn primary"
                  disabled={!(keyDrafts[prov.id] ?? '').trim()}
                  onClick={() => void handleSaveApiKey(prov)}
                >
                  Save
                </button>
                {saved && (
                  <>
                    <button
                      type="button"
                      className="summon-btn"
                      disabled={testingByokId === prov.id}
                      onClick={() => void handleTestByok(prov)}
                    >
                      {testingByokId === prov.id ? 'Testing…' : 'Test'}
                    </button>
                    <button
                      type="button"
                      className="summon-btn"
                      onClick={async () => {
                        try {
                          const ok = await window.summon.aiSaveApiKey(prov.id, '');
                          if (!mountedRef.current) return;
                          if (!ok) {
                            setBanner({ text: `Could not remove ${prov.label} API key.`, tone: 'error' });
                            return;
                          }
                          setByokTestStatus((prev) => {
                            const next = { ...prev };
                            delete next[prov.id];
                            return next;
                          });
                          setBanner({ text: `Removed ${prov.label} API key.`, tone: 'info' });
                          await load(false);
                        } catch (err) {
                          if (mountedRef.current) {
                            setBanner({
                              text: err instanceof Error ? err.message : `Could not remove ${prov.label} API key.`,
                              tone: 'error',
                            });
                          }
                        }
                      }}
                    >
                      Remove
                    </button>
                  </>
                )}
              </div>
              {testRes && (
                <div
                  style={{
                    marginLeft: 208,
                    fontSize: 11.5,
                    color: testRes.ok ? '#22c55e' : '#f87171',
                  }}
                >
                  {testRes.ok ? '✓ ' : '✕ '}
                  {testRes.message}
                </div>
              )}
            </div>
          );
        })}

        <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
          <span style={{ fontSize: 12, color: 'var(--text-secondary)', width: 200 }}>OpenRouter / Custom Base URL</span>
          <input
            className="summon-input"
            value={customOpenAiUrl}
            onChange={(e) => setCustomOpenAiUrl(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') {
                e.preventDefault();
                void handleApplyCustomOpenAiUrl();
              }
            }}
            style={{ flex: 1 }}
          />
          <button
            type="button"
            className="summon-btn"
            onClick={() => void handleApplyCustomOpenAiUrl()}
          >
            Apply
          </button>
        </div>
      </div>

      {/* 3. Local Ollama */}
      <div style={{ padding: 12, borderRadius: 10, border: '1px solid var(--border)', background: 'var(--bg-subtle)', display: 'flex', flexDirection: 'column', gap: 8 }}>
        <div style={{ fontWeight: 700, fontSize: 13 }}>3. Local Model Servers (Ollama)</div>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
          <input
            className="summon-input"
            value={ollamaUrl}
            onChange={(e) => setOllamaUrl(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') {
                e.preventDefault();
                void handleDetectOllama();
              }
            }}
            style={{ flex: 1 }}
          />
          <button
            type="button"
            className="summon-btn"
            disabled={refreshing}
            onClick={() => void handleDetectOllama()}
          >
            {refreshing ? 'Detecting…' : 'Detect Models'}
          </button>
        </div>
        <div
          style={{
            fontSize: 12,
            color:
              snapshot?.ollamaProbeStatus === 'unreachable'
                ? '#f59e0b'
                : snapshot?.ollamaProbeStatus === 'connected'
                  ? '#22c55e'
                  : 'var(--text-secondary)',
          }}
        >
          {snapshot?.ollamaStatusMessage
            ? snapshot.ollamaStatusMessage
            : (snapshot?.ollamaModels.length ?? 0) > 0
              ? `Detected models: ${snapshot!.ollamaModels.join(', ')}`
              : `No local Ollama models detected at ${ollamaUrl}.`}
        </div>
      </div>

      {/* 4. Active Git Worktrees */}
      <div style={{ padding: 12, borderRadius: 10, border: '1px solid var(--border)', background: 'var(--bg-subtle)', display: 'flex', flexDirection: 'column', gap: 6 }}>
        <div style={{ fontWeight: 700, fontSize: 13 }}>4. Active Summon Git Worktrees ({worktrees.length})</div>
        {worktrees.length === 0 ? (
          <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>No active managed worktrees on disk.</div>
        ) : (
          worktrees.map((dir) => (
            <div
              key={dir}
              style={{
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'space-between',
                gap: 8,
                paddingTop: 4,
                borderTop: '1px solid var(--border)',
              }}
            >
              <span
                style={{
                  fontSize: 11.5,
                  fontFamily: 'monospace',
                  color: 'var(--text-secondary)',
                  overflow: 'hidden',
                  textOverflow: 'ellipsis',
                  whiteSpace: 'nowrap',
                }}
                title={dir}
              >
                {dir}
              </span>
              <button
                type="button"
                className="summon-btn danger"
                style={{ fontSize: 11, padding: '2px 8px', flexShrink: 0 }}
                disabled={removingWorktree === dir}
                onClick={async () => {
                  setRemovingWorktree(dir);
                  try {
                    const res = await window.summon.aiRemoveWorktree(dir);
                    if (!mountedRef.current) return;
                    if (res.ok) {
                      setWorktrees((prev) => prev.filter((d) => d !== dir));
                      setBanner({ text: `Removed worktree ${dir}`, tone: 'info' });
                    } else {
                      setBanner({ text: res.error ?? 'Could not remove worktree.', tone: 'error' });
                    }
                  } catch (err) {
                    if (mountedRef.current) {
                      setBanner({
                        text: err instanceof Error ? err.message : 'Could not remove worktree.',
                        tone: 'error',
                      });
                    }
                  } finally {
                    if (mountedRef.current) setRemovingWorktree(null);
                  }
                }}
              >
                {removingWorktree === dir ? 'Removing…' : 'Remove'}
              </button>
            </div>
          ))
        )}
      </div>
    </div>
  );
};

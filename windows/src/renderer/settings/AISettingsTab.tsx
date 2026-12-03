// Windows Settings -> AI & Agents tab (`EXP07`, `ai-models-and-agent-settings.md`).

import React, { useEffect, useState } from 'react';
import { AIAgentRegistrySnapshotPayload } from '../../shared/ipcContract';

const BYOK_LIST = [
  { id: 'byok:anthropic', label: 'Anthropic (Claude)' },
  { id: 'byok:openai', label: 'OpenAI' },
  { id: 'byok:gemini', label: 'Google Gemini' },
  { id: 'byok:openrouter', label: 'OpenRouter / Custom OpenAI-Compatible' },
];

export const AISettingsTab: React.FC = () => {
  const [snapshot, setSnapshot] = useState<AIAgentRegistrySnapshotPayload | null>(null);
  const [refreshing, setRefreshing] = useState(false);
  const [keyDrafts, setKeyDrafts] = useState<Record<string, string>>({});
  const [ollamaUrl, setOllamaUrl] = useState('http://127.0.0.1:11434');
  const [customOpenAiUrl, setCustomOpenAiUrl] = useState('https://openrouter.ai/api/v1');
  const [worktrees, setWorktrees] = useState<string[]>([]);
  const [banner, setBanner] = useState<string | null>(null);

  const load = async (refresh = false) => {
    setRefreshing(true);
    try {
      const snap = refresh ? await window.summon.aiRefreshRegistry() : await window.summon.aiGetRegistry();
      setSnapshot(snap);
      setOllamaUrl(snap.ollamaBaseURL);
      setCustomOpenAiUrl(snap.customOpenAIBaseURL);
      const wts = await window.summon.aiListWorktrees();
      setWorktrees(wts);
    } finally {
      setRefreshing(false);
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
            background: 'var(--bg-subtle)',
            border: '1px solid var(--accent)',
            fontSize: 12,
          }}
        >
          {banner}
        </div>
      )}

      {/* 1. Subscription CLI Agents */}
      <div style={{ padding: 12, borderRadius: 10, border: '1px solid var(--border)', background: 'var(--bg-subtle)', display: 'flex', flexDirection: 'column', gap: 8 }}>
        <div style={{ fontWeight: 700, fontSize: 13 }}>1. Subscription CLI Agents (Native Windows + WSL)</div>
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
                    background: agent.availability === 'ready' ? 'rgba(34,197,94,0.16)' : 'rgba(148,163,184,0.16)',
                    color: agent.availability === 'ready' ? '#22c55e' : 'var(--text-secondary)',
                  }}
                >
                  {agent.availability === 'ready' ? 'Ready' : agent.availability === 'sign_in_needed' ? 'Sign-In Needed' : 'Not Installed'}
                </span>
              </div>
              <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>{agent.statusDetail}</div>
            </div>
            {agent.availability === 'not_installed' && (
              <button
                type="button"
                className="summon-btn"
                onClick={() => {
                  void window.summon.writePlainClipboard(agent.installCommand);
                  setBanner(`Copied install command: ${agent.installCommand}`);
                }}
              >
                Copy Install
              </button>
            )}
          </div>
        ))}
      </div>

      {/* 2. API Key Providers (BYOK) */}
      <div style={{ padding: 12, borderRadius: 10, border: '1px solid var(--border)', background: 'var(--bg-subtle)', display: 'flex', flexDirection: 'column', gap: 10 }}>
        <div style={{ fontWeight: 700, fontSize: 13 }}>2. API Key Providers (BYOK — Windows DPAPI Encrypted)</div>
        {BYOK_LIST.map((prov) => {
          const saved = snapshot?.configuredBYOKProviders.includes(prov.id) ?? false;
          return (
            <div key={prov.id} style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
              <div style={{ width: 200, fontSize: 12.5, fontWeight: 600 }}>
                {prov.label} {saved && <span style={{ color: '#22c55e', fontSize: 11 }}>✓ Saved</span>}
              </div>
              <input
                type="password"
                className="summon-input"
                value={keyDrafts[prov.id] ?? ''}
                onChange={(e) => setKeyDrafts((prev) => ({ ...prev, [prov.id]: e.target.value }))}
                placeholder={saved ? '•••••••• (replace key)' : 'Paste API key…'}
                style={{ flex: 1 }}
              />
              <button
                type="button"
                className="summon-btn primary"
                disabled={!(keyDrafts[prov.id] ?? '').trim()}
                onClick={async () => {
                  await window.summon.aiSaveApiKey(prov.id, keyDrafts[prov.id] ?? '');
                  setKeyDrafts((prev) => ({ ...prev, [prov.id]: '' }));
                  setBanner(`Saved ${prov.label} API key locally.`);
                  await load(false);
                }}
              >
                Save
              </button>
              {saved && (
                <button
                  type="button"
                  className="summon-btn"
                  onClick={async () => {
                    await window.summon.aiSaveApiKey(prov.id, '');
                    setBanner(`Removed ${prov.label} API key.`);
                    await load(false);
                  }}
                >
                  Remove
                </button>
              )}
            </div>
          );
        })}

        <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
          <span style={{ fontSize: 12, color: 'var(--text-secondary)', width: 200 }}>OpenRouter / Custom Base URL</span>
          <input className="summon-input" value={customOpenAiUrl} onChange={(e) => setCustomOpenAiUrl(e.target.value)} style={{ flex: 1 }} />
          <button
            type="button"
            className="summon-btn"
            onClick={async () => {
              await window.summon.aiSetEndpoints({ customOpenAIBaseURL: customOpenAiUrl });
              setBanner('Updated custom OpenAI-compatible base URL.');
            }}
          >
            Apply
          </button>
        </div>
      </div>

      {/* 3. Local Ollama */}
      <div style={{ padding: 12, borderRadius: 10, border: '1px solid var(--border)', background: 'var(--bg-subtle)', display: 'flex', flexDirection: 'column', gap: 8 }}>
        <div style={{ fontWeight: 700, fontSize: 13 }}>3. Local Model Servers (Ollama)</div>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
          <input className="summon-input" value={ollamaUrl} onChange={(e) => setOllamaUrl(e.target.value)} style={{ flex: 1 }} />
          <button
            type="button"
            className="summon-btn"
            onClick={async () => {
              await window.summon.aiSetEndpoints({ ollamaBaseURL: ollamaUrl });
              await load(true);
            }}
          >
            Detect Models
          </button>
        </div>
        <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
          {(snapshot?.ollamaModels.length ?? 0) > 0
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
            <div key={dir} style={{ fontSize: 11.5, fontFamily: 'monospace', color: 'var(--text-secondary)' }}>
              {dir}
            </div>
          ))
        )}
      </div>
    </div>
  );
};

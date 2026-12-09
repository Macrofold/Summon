// Searchable, brand-logo, grouped Lumen Agent & Model Picker Popover for Windows (1:1 parity with macOS `AIAgentModelPickerView`).
// Replaces raw 30-row native `<select>` menus across AI Card Editor & live AI Task Window switcher.

import React, { useEffect, useMemo, useRef, useState } from 'react';
import { formatWindowsAIProviderName } from '../../shared/aiHelpers';
import { AIAgentRegistrySnapshotPayload, AIProviderOptionPayload } from '../../shared/ipcContract';
import { canonicalizeAIProviderId } from '../../shared/types';
import { PlatformBrandBadge } from './InstantTooltip';

type PickerFilter = 'all' | 'ready' | 'cli_agent' | 'local' | 'byok';

interface ProviderGroupCard {
  providerId: string;
  providerName: string;
  category: 'cli_agent' | 'local' | 'byok';
  isReady: boolean;
  statusBadge: string;
  statusDetail: string | null;
  options: AIProviderOptionPayload[];
}

export interface AIAgentModelPickerProps {
  mode: 'ai_task' | 'ai_chat';
  providerId: string;
  modelId: string;
  registry: AIAgentRegistrySnapshotPayload | null;
  variant?: 'formField' | 'compactPill';
  disabled?: boolean;
  onRefreshRegistry?: () => Promise<void> | void;
  onSelect: (providerId: string, modelId: string) => void;
}

function friendlyProviderName(providerId: string, registry: AIAgentRegistrySnapshotPayload | null): string {
  const canonical = canonicalizeAIProviderId(providerId);
  const detected = registry?.detectedCLIAgents.find((a) => a.id === canonical);
  if (detected) return detected.name;
  return formatWindowsAIProviderName(canonical);
}

export function formatWindowsAIProviderDisplayName(
  providerId: string,
  modelId: string,
  registry: AIAgentRegistrySnapshotPayload | null
): string {
  const name = friendlyProviderName(providerId, registry);
  if (!modelId || modelId === 'default') return name;
  return `${name} · ${modelId}`;
}

export const AIAgentModelPicker: React.FC<AIAgentModelPickerProps> = ({
  mode,
  providerId,
  modelId,
  registry,
  variant = 'formField',
  disabled = false,
  onRefreshRegistry,
  onSelect,
}) => {
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState('');
  const [customModelInput, setCustomModelInput] = useState('');
  const [filter, setFilter] = useState<PickerFilter>('all');
  const [refreshing, setRefreshing] = useState(false);
  const containerRef = useRef<HTMLDivElement | null>(null);
  const searchInputRef = useRef<HTMLInputElement | null>(null);

  const canonicalSelected = canonicalizeAIProviderId(providerId);
  const rawGroups = useMemo(
    () => (mode === 'ai_chat' ? registry?.groupedOptionsForChat : registry?.groupedOptionsForTask) ?? [],
    [mode, registry]
  );

  const allOptions = useMemo(() => rawGroups.flatMap((g) => g.options), [rawGroups]);
  const selectedOption = useMemo(
    () =>
      allOptions.find(
        (o) => canonicalizeAIProviderId(o.providerId) === canonicalSelected && o.modelId === modelId
      ) ?? null,
    [allOptions, canonicalSelected, modelId]
  );

  const readyCount = useMemo(() => allOptions.filter((o) => o.isReady).length, [allOptions]);
  const displayLabel = formatWindowsAIProviderDisplayName(providerId, modelId, registry);
  const isReady = selectedOption ? selectedOption.isReady : true;

  useEffect(() => {
    if (!open) return;
    setQuery('');
    setCustomModelInput('');
    const t = window.setTimeout(() => searchInputRef.current?.focus(), 20);
    const onPointerDown = (e: MouseEvent) => {
      if (containerRef.current && !containerRef.current.contains(e.target as Node)) {
        setOpen(false);
      }
    };
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.stopPropagation();
        setOpen(false);
      }
    };
    window.addEventListener('mousedown', onPointerDown);
    window.addEventListener('keydown', onKeyDown, true);
    return () => {
      window.clearTimeout(t);
      window.removeEventListener('mousedown', onPointerDown);
      window.removeEventListener('keydown', onKeyDown, true);
    };
  }, [open]);

  const sections = useMemo(() => {
    const q = query.trim().toLowerCase();
    const out: Array<{ category: 'cli_agent' | 'local' | 'byok'; title: string; providers: ProviderGroupCard[] }> = [];

    for (const group of rawGroups) {
      if (filter === 'cli_agent' && group.category !== 'cli_agent') continue;
      if (filter === 'local' && group.category !== 'local') continue;
      if (filter === 'byok' && group.category !== 'byok') continue;

      const byProvider = new Map<string, AIProviderOptionPayload[]>();
      const order: string[] = [];
      for (const opt of group.options) {
        if (filter === 'ready' && !opt.isReady) continue;
        if (!byProvider.has(opt.providerId)) {
          byProvider.set(opt.providerId, []);
          order.push(opt.providerId);
        }
        byProvider.get(opt.providerId)!.push(opt);
      }

      const cards: ProviderGroupCard[] = [];
      for (const pid of order) {
        const opts = byProvider.get(pid) ?? [];
        const first = opts[0];
        if (!first) continue;
        const pName = friendlyProviderName(pid, registry);
        const matchingOpts = !q
          ? opts
          : pName.toLowerCase().includes(q) || pid.toLowerCase().includes(q)
            ? opts
            : opts.filter((o) => o.modelId.toLowerCase().includes(q) || o.displayName.toLowerCase().includes(q));
        if (matchingOpts.length === 0) continue;

        const badge = first.isReady
          ? 'Ready'
          : pid.startsWith('byok:')
            ? 'API key'
            : first.unavailableReason?.toLowerCase().includes('sign')
              ? 'Sign in'
              : 'Setup';

        cards.push({
          providerId: pid,
          providerName: pName,
          category: group.category,
          isReady: first.isReady,
          statusBadge: badge,
          statusDetail: first.isReady ? null : first.unavailableReason,
          options: matchingOpts,
        });
      }
      if (cards.length > 0) {
        out.push({ category: group.category, title: group.title, providers: cards });
      }
    }
    return out;
  }, [rawGroups, filter, query, registry]);

  const handleRefresh = async () => {
    if (!onRefreshRegistry || refreshing) return;
    setRefreshing(true);
    try {
      await onRefreshRegistry();
    } finally {
      setRefreshing(false);
    }
  };

  return (
    <div ref={containerRef} style={{ position: 'relative', display: variant === 'compactPill' ? 'inline-block' : 'block', width: variant === 'formField' ? '100%' : undefined }}>
      <button
        type="button"
        disabled={disabled}
        onClick={() => !disabled && setOpen((v) => !v)}
        style={
          variant === 'compactPill'
            ? {
                display: 'inline-flex',
                alignItems: 'center',
                gap: 6,
                padding: '3px 9px',
                borderRadius: 999,
                border: `1px solid ${open ? 'var(--accent)' : 'var(--border)'}`,
                background: open ? 'rgba(75,85,200,0.12)' : 'var(--bg-subtle)',
                color: 'var(--text-primary)',
                fontSize: 11,
                fontWeight: 500,
                cursor: disabled ? 'default' : 'pointer',
              }
            : {
                display: 'flex',
                alignItems: 'center',
                gap: 8,
                width: '100%',
                padding: '6px 10px',
                borderRadius: 8,
                border: `1px solid ${open ? 'var(--accent)' : 'var(--border)'}`,
                background: 'var(--bg-input)',
                color: 'var(--text-primary)',
                fontSize: 12.5,
                fontWeight: 500,
                textAlign: 'left',
                cursor: disabled ? 'default' : 'pointer',
              }
        }
      >
        <PlatformBrandBadge providerId={providerId} size={variant === 'compactPill' ? 14 : 16} />
        <span style={{ flex: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
          {displayLabel}
        </span>
        <span
          style={{
            width: 6,
            height: 6,
            borderRadius: 99,
            background: isReady ? '#22c55e' : '#f59e0b',
            flexShrink: 0,
          }}
        />
        <span style={{ fontSize: 10, color: 'var(--text-secondary)', flexShrink: 0 }}>▾</span>
      </button>

      {open && (
        <div
          className="summon-panel"
          style={{
            position: 'absolute',
            left: 0,
            ...(variant === 'compactPill' ? { bottom: 'calc(100% + 6px)' } : { top: 'calc(100% + 6px)' }),
            width: variant === 'formField' ? 'min(420px, 100%)' : 420,
            maxWidth: 'calc(100vw - 32px)',
            zIndex: 960,
            display: 'flex',
            flexDirection: 'column',
            overflow: 'hidden',
            boxShadow: '0 16px 36px rgba(0,0,0,0.28)',
          }}
          onPointerDown={(e) => e.stopPropagation()}
        >
          {/* Search + Filter Bar */}
          <div style={{ padding: '10px 12px 8px', display: 'flex', flexDirection: 'column', gap: 7, borderBottom: '1px solid var(--border)' }}>
            <input
              ref={searchInputRef}
              className="summon-input"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder="Search agents, providers, or models…"
              style={{ fontSize: 12, padding: '6px 9px' }}
            />
            <div style={{ display: 'flex', gap: 4, flexWrap: 'wrap' }}>
              {(
                [
                  { id: 'all', label: 'All' },
                  { id: 'ready', label: readyCount > 0 ? `Ready (${readyCount})` : 'Ready' },
                  { id: 'cli_agent', label: 'Agents' },
                  { id: 'local', label: 'Local' },
                  { id: 'byok', label: 'API Keys' },
                ] as const
              ).map((chip) => {
                const active = filter === chip.id;
                return (
                  <button
                    key={chip.id}
                    type="button"
                    onClick={() => setFilter(chip.id)}
                    style={{
                      border: 'none',
                      borderRadius: 999,
                      padding: '3px 9px',
                      fontSize: 10.5,
                      fontWeight: active ? 600 : 500,
                      background: active ? 'var(--accent)' : 'var(--bg-subtle)',
                      color: active ? 'var(--accent-text, #fff)' : 'var(--text-secondary)',
                      cursor: 'pointer',
                    }}
                  >
                    {chip.label}
                  </button>
                );
              })}
            </div>
          </div>

          {/* Scrollable Provider Cards */}
          <div style={{ maxHeight: 320, overflowY: 'auto', padding: 10, display: 'flex', flexDirection: 'column', gap: 10 }}>
            {sections.length === 0 ? (
              <div style={{ padding: '20px 10px', textAlign: 'center', fontSize: 12, color: 'var(--text-secondary)' }}>
                {filter === 'ready'
                  ? 'No ready agents or API keys yet. Configure them in Settings → AI & Agents.'
                  : 'No matching agents or models.'}
              </div>
            ) : (
              sections.map((sec) => (
                <div key={sec.category} style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
                  <div
                    style={{
                      fontSize: 9.5,
                      fontWeight: 700,
                      letterSpacing: '0.06em',
                      textTransform: 'uppercase',
                      color: 'var(--text-secondary)',
                      fontFamily: 'var(--font-mono, monospace)',
                      paddingLeft: 2,
                    }}
                  >
                    {sec.title}
                  </div>
                  {sec.providers.map((prov) => {
                    const isProvSelected = canonicalizeAIProviderId(prov.providerId) === canonicalSelected;
                    return (
                      <div
                        key={prov.providerId}
                        style={{
                          padding: '9px 10px',
                          borderRadius: 8,
                          border: `1px solid ${isProvSelected ? 'var(--accent)' : 'var(--border)'}`,
                          background: isProvSelected ? 'rgba(75,85,200,0.08)' : 'var(--bg-subtle)',
                          display: 'flex',
                          flexDirection: 'column',
                          gap: 6,
                        }}
                      >
                        <div style={{ display: 'flex', alignItems: 'center', gap: 7 }}>
                          <PlatformBrandBadge providerId={prov.providerId} size={17} />
                          <div style={{ flex: 1, minWidth: 0 }}>
                            <div style={{ fontSize: 12, fontWeight: 600, color: 'var(--text-primary)' }}>
                              {prov.providerName}
                            </div>
                            {prov.statusDetail && (
                              <div style={{ fontSize: 10.5, color: 'var(--text-secondary)', lineHeight: 1.3 }}>
                                {prov.statusDetail}
                              </div>
                            )}
                          </div>
                          <span
                            style={{
                              fontSize: 10,
                              fontWeight: 600,
                              padding: '2px 7px',
                              borderRadius: 999,
                              background: prov.isReady ? 'rgba(34,197,94,0.14)' : 'rgba(245,158,11,0.14)',
                              color: prov.isReady ? '#16a34a' : '#d97706',
                            }}
                          >
                            {prov.statusBadge}
                          </span>
                        </div>

                        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5 }}>
                          {prov.options.map((opt) => {
                            const selected =
                              canonicalizeAIProviderId(opt.providerId) === canonicalSelected &&
                              opt.modelId === modelId;
                            const label = opt.modelId === 'default' || !opt.modelId ? 'Default' : opt.modelId;
                            return (
                              <button
                                key={opt.id}
                                type="button"
                                onClick={() => {
                                  onSelect(opt.providerId, opt.modelId);
                                  setOpen(false);
                                }}
                                style={{
                                  border: `1px solid ${selected ? 'transparent' : 'var(--border)'}`,
                                  borderRadius: 6,
                                  padding: '3.5px 8px',
                                  fontSize: 11,
                                  fontWeight: selected ? 600 : 500,
                                  background: selected ? 'var(--accent)' : 'var(--bg-panel)',
                                  color: selected
                                    ? 'var(--accent-text, #fff)'
                                    : prov.isReady
                                      ? 'var(--text-primary)'
                                      : 'var(--text-secondary)',
                                  cursor: 'pointer',
                                }}
                              >
                                {selected ? `✓ ${label}` : label}
                              </button>
                            );
                          })}
                        </div>
                      </div>
                    );
                  })}
                </div>
              ))
            )}
          </div>

          {/* Custom Model ID entry for current provider */}
          <form
            onSubmit={(e) => {
              e.preventDefault();
              const trimmed = customModelInput.trim();
              if (!trimmed) return;
              onSelect(canonicalSelected, trimmed);
              setCustomModelInput('');
              setOpen(false);
            }}
            style={{
              padding: '7px 12px',
              borderTop: '1px solid var(--border)',
              display: 'flex',
              alignItems: 'center',
              gap: 6,
            }}
          >
            <input
              className="summon-input"
              value={customModelInput}
              onChange={(e) => setCustomModelInput(e.target.value)}
              placeholder={`Custom model ID for ${friendlyProviderName(canonicalSelected, registry)}…`}
              style={{ flex: 1, fontSize: 11, padding: '4px 7px', fontFamily: 'var(--font-mono)' }}
            />
            <button
              type="submit"
              className="summon-btn"
              disabled={!customModelInput.trim()}
              style={{ fontSize: 11, padding: '4px 8px' }}
            >
              Use
            </button>
          </form>

          {/* Footer */}
          <div
            style={{
              padding: '7px 12px',
              borderTop: '1px solid var(--border)',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'space-between',
              fontSize: 11,
            }}
          >
            <button
              type="button"
              onClick={() => {
                setOpen(false);
                void window.summon.openSettings?.('ai');
              }}
              style={{
                border: 'none',
                background: 'transparent',
                color: 'var(--icon-accent, var(--accent))',
                fontWeight: 600,
                padding: 0,
                cursor: 'pointer',
              }}
            >
              Configure Agents &amp; API Keys…
            </button>
            {onRefreshRegistry && (
              <button
                type="button"
                disabled={refreshing}
                onClick={() => void handleRefresh()}
                style={{
                  border: 'none',
                  background: 'transparent',
                  color: 'var(--text-secondary)',
                  cursor: refreshing ? 'default' : 'pointer',
                  padding: 0,
                }}
              >
                {refreshing ? 'Checking…' : '↻ Refresh'}
              </button>
            )}
          </div>
        </div>
      )}
    </div>
  );
};

// Single-Surface Inline Merge-Tag Filler Modal (`EXP01`) — 1:1 mirror of macOS InlineMergeTagFillerPopover.swift.
// Renders `ResolvedPiece[]` directly as prose + inline controls (`text`, `multiline`, `select`, `toggle`, `clipboard`),
// with live multi-occurrence sync, Preset switching, Remember Last Used, ↓ recent-5 history, and browser occlusion safety.

import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  PlaceholderContext,
  PlaceholderDocument,
  computeInitialPlaceholderValues,
  containsShellControlCharacters,
  isControlOptional,
  parseToggleBool,
  renderPlaceholders,
  resolveSystemToken,
} from '../../shared/placeholderEngine';
import {
  BaseCardOptionsPayload,
  CARD_TYPE_META,
  Card,
  CardPlaceholderPreset,
  cardDisplayTitle,
  newUpperUUID,
} from '../../shared/types';
import { estimateTokens } from '../../shared/tokenEstimator';
import { IconGlyph } from '../components/IconGlyph';
import { useCanvasStore } from '../store/useCanvasStore';

export interface ActivePlaceholderFillerSession {
  cardId: string;
  document: PlaceholderDocument;
  context: PlaceholderContext;
  primaryActionLabel: string;
  skipAutoPasteDefault: boolean;
  onSubmit: (rendered: string, values: Record<string, string>, skipAutoPaste: boolean) => void | Promise<void>;
}

export const InlineMergeTagFillerModal: React.FC = () => {
  const session = useCanvasStore((s) => s.activeFillerSession);
  const closeFiller = useCanvasStore((s) => s.setActiveFillerSession);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const local = useCanvasStore((s) => s.local);
  const mutate = useCanvasStore((s) => s.mutate);
  const showToast = useCanvasStore((s) => s.showToast);

  const card: Card | undefined = session ? cardsById[session.cardId] : undefined;
  const presets: CardPlaceholderPreset[] = card?.presets ?? [];
  const localOverride = session ? local.cardLocalOverrides[session.cardId] : undefined;
  const lastUsedValues = localOverride?.lastPlaceholderValues ?? {};
  const recentByKey = localOverride?.recentPlaceholderValues ?? {};
  const hasLastUsed = Object.keys(lastUsedValues).length > 0;

  const initialRemember = Boolean(
    (card?.typePayload as BaseCardOptionsPayload | null | undefined)?.rememberLastUsedInputs
  );

  const [values, setValues] = useState<Record<string, string>>({});
  const [selectedPresetId, setSelectedPresetId] = useState<string | null>(null);
  const [rememberLastUsed, setRememberLastUsed] = useState<boolean>(initialRemember);
  const [emptyWarningKey, setEmptyWarningKey] = useState<string | null>(null);
  const [expandedSystemIds, setExpandedSystemIds] = useState<Record<string, boolean>>({});
  const [presetMenuOpen, setPresetMenuOpen] = useState(false);
  const [savingPreset, setSavingPreset] = useState(false);
  const [newPresetName, setNewPresetName] = useState('');
  const [recentDropdownKey, setRecentDropdownKey] = useState<string | null>(null);

  const controlRefsByKey = useRef<Record<string, HTMLElement | null>>({});

  useEffect(() => {
    if (!session || !card) return;
    const rem = Boolean((card.typePayload as BaseCardOptionsPayload | null | undefined)?.rememberLastUsedInputs);
    const defPreset = (card.presets ?? []).find((p) => p.isDefaultPreset) ?? null;
    setRememberLastUsed(rem);
    setSelectedPresetId(defPreset?.id ?? null);
    setEmptyWarningKey(null);
    setExpandedSystemIds({});
    setPresetMenuOpen(false);
    setSavingPreset(false);
    setRecentDropdownKey(null);

    const initVals = computeInitialPlaceholderValues(session.document, session.context, {
      activePresetValues: defPreset?.values ?? null,
      lastUsedValues: local.cardLocalOverrides[session.cardId]?.lastPlaceholderValues ?? null,
      useLastUsed: rem,
    });
    setValues(initVals);

    // Focus first interactive tag immediately on open
    requestAnimationFrame(() => {
      const firstKey = session.document.fields[0]?.canonicalKey;
      if (firstKey && controlRefsByKey.current[firstKey]) {
        controlRefsByKey.current[firstKey]?.focus();
      }
    });
  }, [session?.cardId, session?.document]);

  const renderedPreview = useMemo(() => {
    if (!session) return '';
    return renderPlaceholders(session.document, values, session.context);
  }, [session, values]);

  const estimatedTokens = useMemo(
    () => estimateTokens(renderedPreview).estimatedTokens,
    [renderedPreview]
  );

  if (!session || !card) return null;

  const updateField = (canonicalKey: string, nextVal: string) => {
    setValues((prev) => ({ ...prev, [canonicalKey]: nextVal }));
    if (emptyWarningKey === canonicalKey && nextVal.trim().length > 0) {
      setEmptyWarningKey(null);
    }
  };

  const focusRelativeField = (currentKey: string, delta: number) => {
    const keys = session.document.fields.map((f) => f.canonicalKey);
    if (keys.length === 0) return;
    const idx = keys.indexOf(currentKey);
    const nextKey = keys[(idx + delta + keys.length) % keys.length];
    controlRefsByKey.current[nextKey]?.focus();
  };

  const attemptSubmit = (skipAutoPaste?: boolean) => {
    const missing = session.document.fields.find((f) => {
      if (isControlOptional(f.control)) return false;
      return (values[f.canonicalKey] ?? '').trim().length === 0;
    });

    if (missing && emptyWarningKey !== missing.canonicalKey) {
      setEmptyWarningKey(missing.canonicalKey);
      controlRefsByKey.current[missing.canonicalKey]?.focus();
      return;
    }

    const rendered = renderPlaceholders(session.document, values, session.context);

    // Persist machine-local Last Used & last-5 recent values per key
    const nextRecent: Record<string, string[]> = { ...recentByKey };
    for (const [k, v] of Object.entries(values)) {
      const trimmed = v.trim();
      if (!trimmed) continue;
      const existing = nextRecent[k] ?? [];
      nextRecent[k] = [trimmed, ...existing.filter((x) => x !== trimmed)].slice(0, 5);
    }
    void mutate({
      type: 'setCardLocalOverride',
      cardId: card.id,
      override: {
        ...(localOverride ?? {}),
        lastPlaceholderValues: { ...values },
        recentPlaceholderValues: nextRecent,
      },
    });

    const cb = session.onSubmit;
    const skip = skipAutoPaste ?? session.skipAutoPasteDefault;
    closeFiller(null);
    void cb(rendered, values, skip);
  };

  const applyPreset = (preset: CardPlaceholderPreset) => {
    setSelectedPresetId(preset.id);
    setPresetMenuOpen(false);
    setEmptyWarningKey(null);
    setValues(
      computeInitialPlaceholderValues(session.document, session.context, {
        activePresetValues: preset.values,
      })
    );
  };

  const commitNewPreset = async () => {
    const trimmed = newPresetName.trim();
    if (!trimmed) return;
    if (presets.length >= 25) {
      showToast('A card can store up to 25 saved presets.', 'error');
      return;
    }
    const created: CardPlaceholderPreset = {
      id: newUpperUUID(),
      name: trimmed,
      values: { ...values },
      isDefaultPreset: false,
    };
    await mutate({
      type: 'updateCard',
      cardId: card.id,
      patch: { presets: [...presets, created] },
    });
    setSelectedPresetId(created.id);
    setSavingPreset(false);
    setNewPresetName('');
  };

  const toggleRememberLastUsed = async (checked: boolean) => {
    setRememberLastUsed(checked);
    const prevPayload = (card.typePayload ?? {}) as Record<string, unknown>;
    await mutate({
      type: 'updateCard',
      cardId: card.id,
      patch: { typePayload: { ...prevPayload, rememberLastUsedInputs: checked } as Card['typePayload'] },
    });
  };

  const seenFirstOccurrence = new Set<string>();
  const activePreset = presets.find((p) => p.id === selectedPresetId) ?? null;

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 840,
        background: 'rgba(0,0,0,0.34)',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: 20,
      }}
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) closeFiller(null);
      }}
    >
      <div
        className="summon-panel"
        style={{
          width: 580,
          maxWidth: '94vw',
          maxHeight: '82vh',
          display: 'flex',
          flexDirection: 'column',
          overflow: 'hidden',
        }}
        onKeyDown={(e) => {
          if (e.key === 'Escape') {
            e.stopPropagation();
            if (recentDropdownKey) {
              setRecentDropdownKey(null);
            } else if (savingPreset) {
              setSavingPreset(false);
            } else if (presetMenuOpen) {
              setPresetMenuOpen(false);
            } else {
              closeFiller(null);
            }
          }
        }}
      >
        {/* Header Bar */}
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: 8,
            padding: '10px 14px',
            borderBottom: '1px solid var(--border)',
          }}
        >
          <IconGlyph
            symbolName={CARD_TYPE_META[card.cardType].badgeIconName}
            fallbackCardType={card.cardType}
            size={15}
          />
          <div style={{ fontWeight: 650, fontSize: 14, flex: 1, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
            {cardDisplayTitle(card)}
          </div>

          {/* Preset Dropdown */}
          <div style={{ position: 'relative' }}>
            <button
              type="button"
              className="summon-btn"
              style={{ fontSize: 11.5, padding: '4px 8px' }}
              onClick={() => setPresetMenuOpen((v) => !v)}
            >
              {activePreset ? activePreset.name : presets.length > 0 ? 'Default' : 'Presets'} ▾
            </button>
            {presetMenuOpen && (
              <div
                className="summon-panel"
                style={{
                  position: 'absolute',
                  top: '110%',
                  right: 0,
                  minWidth: 195,
                  padding: 6,
                  zIndex: 900,
                  display: 'flex',
                  flexDirection: 'column',
                  gap: 2,
                }}
              >
                {presets.map((p) => (
                  <button
                    key={p.id}
                    type="button"
                    className="summon-btn"
                    style={{ textAlign: 'left', fontSize: 12, justifyContent: 'space-between' }}
                    onClick={() => applyPreset(p)}
                  >
                    <span>{p.isDefaultPreset ? `★ ${p.name}` : p.name}</span>
                    {selectedPresetId === p.id && <span>✓</span>}
                  </button>
                ))}
                {presets.length > 0 && <hr style={{ border: 'none', borderTop: '1px solid var(--border)', margin: '4px 0' }} />}
                {hasLastUsed && (
                  <button
                    type="button"
                    className="summon-btn"
                    style={{ textAlign: 'left', fontSize: 12 }}
                    onClick={() => {
                      setPresetMenuOpen(false);
                      setSelectedPresetId(null);
                      setValues(
                        computeInitialPlaceholderValues(session.document, session.context, {
                          lastUsedValues,
                          useLastUsed: true,
                        })
                      );
                    }}
                  >
                    ↺ Last Used Values
                  </button>
                )}
                <button
                  type="button"
                  className="summon-btn"
                  style={{ textAlign: 'left', fontSize: 12 }}
                  onClick={() => {
                    setPresetMenuOpen(false);
                    setSelectedPresetId(null);
                    setValues(computeInitialPlaceholderValues(session.document, session.context));
                  }}
                >
                  Reset to Defaults
                </button>
                <button
                  type="button"
                  className="summon-btn"
                  style={{ textAlign: 'left', fontSize: 12, color: 'var(--accent)' }}
                  onClick={() => {
                    setPresetMenuOpen(false);
                    setSavingPreset(true);
                  }}
                >
                  + Save Current as Preset…
                </button>
              </div>
            )}
          </div>

          <label style={{ display: 'flex', alignItems: 'center', gap: 4, fontSize: 11.5, cursor: 'pointer' }}>
            <input
              type="checkbox"
              checked={rememberLastUsed}
              onChange={(e) => void toggleRememberLastUsed(e.target.checked)}
            />
            Last used
          </label>

          <span
            style={{
              fontSize: 11,
              fontFamily: 'var(--font-mono)',
              color: 'var(--text-secondary)',
              padding: '2px 6px',
              borderRadius: 99,
              background: 'var(--bg-subtle)',
            }}
          >
            ~{estimatedTokens} tok
          </span>

          <button type="button" className="summon-icon-btn" onClick={() => closeFiller(null)}>
            <IconGlyph lucideName="X" size={15} />
          </button>
        </div>

        {/* Optional Save Preset Bar */}
        {savingPreset && (
          <div
            style={{
              display: 'flex',
              gap: 8,
              padding: '8px 14px',
              borderBottom: '1px solid var(--border)',
              background: 'var(--bg-subtle)',
            }}
          >
            <input
              className="summon-input"
              autoFocus
              value={newPresetName}
              onChange={(e) => setNewPresetName(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') void commitNewPreset();
              }}
              placeholder="Preset name (e.g. Staging Deploy)…"
              style={{ flex: 1 }}
            />
            <button type="button" className="summon-btn-primary" onClick={() => void commitNewPreset()}>
              Save
            </button>
            <button type="button" className="summon-btn" onClick={() => setSavingPreset(false)}>
              Cancel
            </button>
          </div>
        )}

        {/* Single Unified Rendered Flow Body */}
        <div
          style={{
            padding: '14px 16px',
            overflowY: 'auto',
            flex: 1,
            fontSize: 13.5,
            lineHeight: 1.85,
            whiteSpace: 'pre-wrap',
            wordBreak: 'break-word',
          }}
        >
          {session.document.pieces.map((piece, idx) => {
            if (piece.kind === 'literal') {
              return <React.Fragment key={`lit-${idx}`}>{piece.text}</React.Fragment>;
            }

            if (piece.kind === 'system') {
              const resolved = resolveSystemToken(piece.spec.token, session.context);
              const isLongClip =
                piece.spec.token.kind === 'clipboard' && (resolved.length > 80 || resolved.includes('\n'));
              const expanded = Boolean(expandedSystemIds[piece.spec.id]);
              if (isLongClip) {
                const lines = resolved.split('\n').length;
                return (
                  <button
                    key={piece.spec.id}
                    type="button"
                    onClick={() =>
                      setExpandedSystemIds((prev) => ({ ...prev, [piece.spec.id]: !prev[piece.spec.id] }))
                    }
                    style={{
                      display: 'inline',
                      padding: '1px 7px',
                      borderRadius: 6,
                      border: '1px solid var(--border)',
                      background: 'var(--bg-subtle)',
                      color: 'var(--text-secondary)',
                      fontSize: 12,
                      cursor: 'pointer',
                    }}
                  >
                    {expanded ? `▾ ${resolved}` : `Clipboard · ${lines} lines ▾`}
                  </button>
                );
              }
              return (
                <span
                  key={piece.spec.id}
                  title={piece.spec.rawSyntax}
                  style={{
                    padding: '1px 6px',
                    borderRadius: 6,
                    background: 'var(--bg-subtle)',
                    color: 'var(--text-secondary)',
                    fontSize: 12.5,
                  }}
                >
                  {resolved || 'Empty'}
                </span>
              );
            }

            const { spec } = piece;
            const val = values[spec.canonicalKey] ?? '';
            const isPrimary = !seenFirstOccurrence.has(spec.canonicalKey);
            if (isPrimary) seenFirstOccurrence.add(spec.canonicalKey);

            const isWarn = emptyWarningKey === spec.canonicalKey;
            const isUnsafeShell =
              card.cardType === 'terminal' &&
              spec.transform !== 'shellquote' &&
              containsShellControlCharacters(val);

            if (spec.control.kind === 'text') {
              const widthCh = Math.min(36, Math.max(9, (val || spec.displayLabel).length + 3));
              const recents = recentByKey[spec.canonicalKey] ?? [];
              return (
                <span key={spec.id} style={{ position: 'relative', display: 'inline-block', margin: '0 2px' }}>
                  <input
                    ref={(el) => {
                      if (isPrimary) controlRefsByKey.current[spec.canonicalKey] = el;
                    }}
                    tabIndex={isPrimary ? 0 : -1}
                    value={val}
                    placeholder={spec.control.isOptional ? `${spec.displayLabel} (optional)` : spec.displayLabel}
                    onChange={(e) => updateField(spec.canonicalKey, e.target.value)}
                    onKeyDown={(e) => {
                      if (e.key === 'Tab') {
                        e.preventDefault();
                        focusRelativeField(spec.canonicalKey, e.shiftKey ? -1 : 1);
                      } else if (e.key === 'ArrowDown' && recents.length > 0) {
                        e.preventDefault();
                        setRecentDropdownKey(spec.id);
                      } else if (e.key === 'Enter') {
                        e.preventDefault();
                        attemptSubmit(e.altKey ? true : undefined);
                      }
                    }}
                    style={{
                      width: `${widthCh}ch`,
                      padding: '1px 7px',
                      borderRadius: 6,
                      border: `1.5px solid ${isWarn || isUnsafeShell ? '#f59e0b' : 'var(--accent)'}`,
                      background: 'var(--bg-input)',
                      color: 'var(--text-primary)',
                      fontSize: 13,
                      fontWeight: 550,
                      outline: 'none',
                    }}
                    title={isUnsafeShell ? 'Contains shell control characters (;, |, &&, $(), `)' : undefined}
                  />
                  {recentDropdownKey === spec.id && recents.length > 0 && (
                    <div
                      className="summon-panel"
                      style={{
                        position: 'absolute',
                        top: '115%',
                        left: 0,
                        minWidth: 160,
                        padding: 4,
                        zIndex: 910,
                        display: 'flex',
                        flexDirection: 'column',
                        gap: 2,
                      }}
                    >
                      {recents.map((r) => (
                        <button
                          key={r}
                          type="button"
                          className="summon-btn"
                          style={{ textAlign: 'left', fontSize: 12 }}
                          onClick={() => {
                            updateField(spec.canonicalKey, r);
                            setRecentDropdownKey(null);
                          }}
                        >
                          {r.slice(0, 60)}
                        </button>
                      ))}
                    </div>
                  )}
                </span>
              );
            }

            if (spec.control.kind === 'multiline') {
              return (
                <textarea
                  key={spec.id}
                  ref={(el) => {
                    if (isPrimary) controlRefsByKey.current[spec.canonicalKey] = el;
                  }}
                  tabIndex={isPrimary ? 0 : -1}
                  value={val}
                  rows={3}
                  placeholder={spec.displayLabel}
                  onChange={(e) => updateField(spec.canonicalKey, e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter' && (e.ctrlKey || e.metaKey)) {
                      e.preventDefault();
                      attemptSubmit(e.altKey ? true : undefined);
                    } else if (e.key === 'Tab') {
                      e.preventDefault();
                      focusRelativeField(spec.canonicalKey, e.shiftKey ? -1 : 1);
                    }
                  }}
                  style={{
                    display: 'block',
                    width: '100%',
                    margin: '6px 0',
                    padding: '6px 9px',
                    borderRadius: 8,
                    border: `1.5px solid ${isWarn ? '#f59e0b' : 'var(--accent)'}`,
                    background: 'var(--bg-input)',
                    color: 'var(--text-primary)',
                    fontSize: 13,
                    resize: 'vertical',
                    fontFamily: 'inherit',
                  }}
                />
              );
            }

            if (spec.control.kind === 'select') {
              return (
                <select
                  key={spec.id}
                  ref={(el) => {
                    if (isPrimary) controlRefsByKey.current[spec.canonicalKey] = el;
                  }}
                  tabIndex={isPrimary ? 0 : -1}
                  value={val || spec.control.defaultOption}
                  onChange={(e) => updateField(spec.canonicalKey, e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === 'Tab') {
                      e.preventDefault();
                      focusRelativeField(spec.canonicalKey, e.shiftKey ? -1 : 1);
                    } else if (e.key === 'Enter') {
                      e.preventDefault();
                      attemptSubmit(e.altKey ? true : undefined);
                    }
                  }}
                  style={{
                    display: 'inline',
                    margin: '0 2px',
                    padding: '2px 6px',
                    borderRadius: 6,
                    border: '1.5px solid var(--accent)',
                    background: 'var(--bg-input)',
                    color: 'var(--text-primary)',
                    fontSize: 12.5,
                    fontWeight: 600,
                  }}
                >
                  {spec.control.options.map((opt) => (
                    <option key={opt} value={opt}>
                      {opt}
                    </option>
                  ))}
                </select>
              );
            }

            // toggle / toggle+
            const isOn = val ? parseToggleBool(val) : spec.control.defaultOn;
            return (
              <button
                key={spec.id}
                ref={(el) => {
                  if (isPrimary) controlRefsByKey.current[spec.canonicalKey] = el;
                }}
                tabIndex={isPrimary ? 0 : -1}
                type="button"
                onClick={() => updateField(spec.canonicalKey, isOn ? 'false' : 'true')}
                onKeyDown={(e) => {
                  if (e.key === 'Tab') {
                    e.preventDefault();
                    focusRelativeField(spec.canonicalKey, e.shiftKey ? -1 : 1);
                  } else if (e.key === 'Enter') {
                    e.preventDefault();
                    attemptSubmit(e.altKey ? true : undefined);
                  }
                }}
                style={{
                  display: 'inline',
                  margin: '0 2px',
                  padding: '1px 7px',
                  borderRadius: 6,
                  border: `1px solid ${isOn ? 'var(--accent)' : 'var(--border)'}`,
                  background: isOn ? 'var(--bg-subtle)' : 'transparent',
                  color: isOn ? 'var(--text-primary)' : 'var(--text-secondary)',
                  textDecoration: isOn ? 'none' : 'line-through',
                  fontSize: 12.5,
                  cursor: 'pointer',
                }}
              >
                {isOn ? `✓ ${spec.control.clauseText}` : `+ ${spec.control.clauseText}`}
              </button>
            );
          })}
        </div>

        {/* Footer */}
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: 10,
            padding: '10px 14px',
            borderTop: '1px solid var(--border)',
          }}
        >
          <div style={{ flex: 1, fontSize: 11.5, color: emptyWarningKey ? '#f59e0b' : 'var(--text-secondary)' }}>
            {emptyWarningKey
              ? `“${session.document.fieldsByKey[emptyWarningKey]?.displayLabel ?? emptyWarningKey}” is empty — press Enter again to leave blank`
              : 'Tab to jump · ↓ recent · Ctrl+Enter submits multiline · Esc cancels'}
          </div>
          <button type="button" className="summon-btn" onClick={() => closeFiller(null)}>
            Cancel
          </button>
          <button
            type="button"
            className="summon-btn-primary"
            onClick={(e) => attemptSubmit(e.altKey ? true : undefined)}
          >
            {session.primaryActionLabel}
          </button>
        </div>
      </div>
    </div>
  );
};

// Dedicated Card Editor Sections for Wave 3 Workbench Cards:
// Scratchpad (Raw Markdown toggle + Lock), Checklist (Item editor + @Card link with cycle guard),
// File Board (Vault vs Shortcut default), Launcher (URL / Open Target / Workspace Preset + confirm/dismiss),
// and Macro (Multi-step workflow composer with up to 25 steps + cycle validation).

import React, { useState } from 'react';
import { flattenMacroSteps, validateLauncherUrlTarget } from '../../../shared/launcherAndMacro';
import {
  Card,
  ChecklistOutputSeparator,
  ChecklistPayload,
  FileBoardPayload,
  LauncherKind,
  LauncherPayload,
  MacroErrorPolicy,
  MacroPayload,
  MacroStep,
  ScratchpadPayload,
  cardDisplayTitle,
  newUpperUUID,
} from '../../../shared/types';
import { useCanvasStore } from '../../store/useCanvasStore';

interface WorkbenchCardEditorPanelProps {
  card: Card;
}

export const WorkbenchCardEditorPanel: React.FC<WorkbenchCardEditorPanelProps> = ({ card }) => {
  const mutate = useCanvasStore((s) => s.mutate);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const profiles = useCanvasStore((s) => s.profiles);
  const [newCheckText, setNewCheckText] = useState('');

  const profileCards = Object.values(cardsById).filter(
    (c) => c.profileId === card.profileId && c.id !== card.id
  );

  if (card.cardType === 'scratchpad') {
    const sp: ScratchpadPayload =
      card.typePayload && 'markdown' in card.typePayload
        ? (card.typePayload as ScratchpadPayload)
        : { markdown: '', isLocked: false };

    return (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
          <label style={{ fontSize: 12, fontWeight: 600 }}>Raw Markdown Content</label>
          <label style={{ fontSize: 11.5, display: 'flex', alignItems: 'center', gap: 5 }}>
            <input
              type="checkbox"
              checked={sp.isLocked}
              onChange={(e) =>
                void mutate({
                  type: 'updateCard',
                  cardId: card.id,
                  patch: { typePayload: { ...sp, isLocked: e.target.checked } },
                })
              }
            />
            Read-Only Lock
          </label>
        </div>
        <textarea
          value={sp.markdown}
          onChange={(e) =>
            void mutate({
              type: 'updateCard',
              cardId: card.id,
              patch: { typePayload: { ...sp, markdown: e.target.value } },
            })
          }
          rows={8}
          placeholder="# Heading&#10;- Bullet item&#10;`inline code`"
          style={{
            width: '100%',
            padding: 8,
            borderRadius: 8,
            border: '1px solid var(--border-subtle)',
            background: 'var(--surface-input)',
            color: 'var(--text-primary)',
            fontFamily: 'monospace',
            fontSize: 12,
          }}
        />
      </div>
    );
  }

  if (card.cardType === 'checklist') {
    const cp: ChecklistPayload =
      card.typePayload && 'items' in card.typePayload && 'outputSeparator' in card.typePayload
        ? (card.typePayload as ChecklistPayload)
        : { items: [], outputSeparator: 'double_newline' };

    const updateCP = (next: ChecklistPayload) =>
      void mutate({ type: 'updateCard', cardId: card.id, patch: { typePayload: next } });

    return (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
          <label style={{ fontSize: 12, fontWeight: 600 }}>Checklist Items ({cp.items.length}/200)</label>
          <select
            value={cp.outputSeparator}
            onChange={(e) =>
              updateCP({ ...cp, outputSeparator: e.target.value as ChecklistOutputSeparator })
            }
            style={{ fontSize: 11.5, padding: '3px 6px', borderRadius: 6 }}
          >
            <option value="double_newline">Join checked with blank line</option>
            <option value="single_newline">Join checked with newline</option>
            <option value="markdown_bullets">Join checked as bullets</option>
          </select>
        </div>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 5, maxHeight: 200, overflowY: 'auto' }}>
          {cp.items.map((item, idx) => (
            <div key={item.id} style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
              <input
                type="checkbox"
                checked={item.isChecked}
                onChange={(e) => {
                  const next = [...cp.items];
                  next[idx] = { ...item, isChecked: e.target.checked, updatedAtMs: Date.now() };
                  updateCP({ ...cp, items: next });
                }}
              />
              <input
                type="text"
                value={item.text}
                onChange={(e) => {
                  const next = [...cp.items];
                  next[idx] = { ...item, text: e.target.value, updatedAtMs: Date.now() };
                  updateCP({ ...cp, items: next });
                }}
                style={{ flex: 1, fontSize: 12, padding: '3px 6px', borderRadius: 6 }}
              />
              <select
                value={item.linkedCardId ?? ''}
                onChange={(e) => {
                  const next = [...cp.items];
                  next[idx] = { ...item, linkedCardId: e.target.value || null, updatedAtMs: Date.now() };
                  updateCP({ ...cp, items: next });
                }}
                style={{ maxWidth: 130, fontSize: 11, padding: '2px 4px', borderRadius: 6 }}
                title="Optional @Card linked to this checklist item"
              >
                <option value="">No @Card link</option>
                {profileCards
                  .filter((c) => c.cardType === 'snippet' || c.cardType === 'scratchpad')
                  .map((c) => (
                    <option key={c.id} value={c.id}>
                      @{cardDisplayTitle(c)}
                    </option>
                  ))}
              </select>
              <label
                title="Default checked state when Reset (↺) is clicked"
                style={{ display: 'flex', alignItems: 'center', gap: 3, fontSize: 10.5, color: 'var(--text-secondary)' }}
              >
                <input
                  type="checkbox"
                  checked={Boolean(item.defaultChecked)}
                  onChange={(e) => {
                    const next = [...cp.items];
                    next[idx] = { ...item, defaultChecked: e.target.checked, updatedAtMs: Date.now() };
                    updateCP({ ...cp, items: next });
                  }}
                />
                Def
              </label>
              <button
                type="button"
                className="summon-btn"
                style={{ fontSize: 11, padding: '2px 6px' }}
                onClick={() => updateCP({ ...cp, items: cp.items.filter((x) => x.id !== item.id) })}
              >
                ×
              </button>
            </div>
          ))}
        </div>

        <div style={{ display: 'flex', gap: 6 }}>
          <input
            type="text"
            value={newCheckText}
            disabled={cp.items.length >= 200}
            onChange={(e) => setNewCheckText(e.target.value)}
            placeholder={cp.items.length >= 200 ? 'Maximum 200 items reached' : 'New checklist clause…'}
            style={{ flex: 1, fontSize: 12, padding: '4px 8px', borderRadius: 6 }}
            onKeyDown={(e) => {
              if (e.key === 'Enter' && newCheckText.trim() && cp.items.length < 200) {
                e.preventDefault();
                updateCP({
                  ...cp,
                  items: [
                    ...cp.items,
                    {
                      id: newUpperUUID(),
                      text: newCheckText.trim(),
                      isChecked: false,
                      defaultChecked: false,
                      linkedCardId: null,
                      updatedAtMs: Date.now(),
                    },
                  ],
                });
                setNewCheckText('');
              }
            }}
          />
          <button
            type="button"
            className="summon-btn"
            disabled={cp.items.length >= 200 || !newCheckText.trim()}
            onClick={() => {
              if (!newCheckText.trim() || cp.items.length >= 200) return;
              updateCP({
                ...cp,
                items: [
                  ...cp.items,
                  {
                    id: newUpperUUID(),
                    text: newCheckText.trim(),
                    isChecked: false,
                    defaultChecked: false,
                    linkedCardId: null,
                    updatedAtMs: Date.now(),
                  },
                ],
              });
              setNewCheckText('');
            }}
          >
            Add
          </button>
        </div>
      </div>
    );
  }

  if (card.cardType === 'file_board') {
    const fb: FileBoardPayload =
      card.typePayload && 'defaultStorageMode' in card.typePayload
        ? (card.typePayload as FileBoardPayload)
        : { viewMode: 'list', defaultStorageMode: 'managed', items: [] };

    return (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
        <div style={{ display: 'flex', gap: 12, alignItems: 'center', fontSize: 12 }}>
          <label>Default Drop Storage:</label>
          <select
            value={fb.defaultStorageMode}
            onChange={(e) =>
              void mutate({
                type: 'updateCard',
                cardId: card.id,
                patch: {
                  typePayload: { ...fb, defaultStorageMode: e.target.value as 'managed' | 'shortcut' },
                },
              })
            }
          >
            <option value="managed">Managed Vault Copy (≤ 25 MB/file, portable)</option>
            <option value="shortcut">Local Shortcut (zero copy, local PC path)</option>
          </select>
        </div>
        <div style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
          Currently staging {fb.items.length} item{fb.items.length === 1 ? '' : 's'}. Drag files onto the File Board card on the canvas or drag them back out into any app.
        </div>
      </div>
    );
  }

  if (card.cardType === 'launcher') {
    const lp: LauncherPayload =
      card.typePayload && 'kind' in card.typePayload && 'target' in card.typePayload
        ? (card.typePayload as LauncherPayload)
        : {
            kind: 'url',
            target: 'https://',
            shortcutInputSegments: [],
            confirmBeforeLaunch: false,
            dismissOverlayOnLaunch: true,
          };

    const urlValidation = lp.kind === 'url' && lp.target.trim() ? validateLauncherUrlTarget(lp.target) : null;

    const updateLP = (patch: Partial<LauncherPayload>) =>
      void mutate({ type: 'updateCard', cardId: card.id, patch: { typePayload: { ...lp, ...patch } } });

    return (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
        <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
          <label style={{ fontSize: 12, fontWeight: 600 }}>Action Type:</label>
          <select
            value={lp.kind}
            onChange={(e) => {
              const nextKind = e.target.value as LauncherKind;
              if (nextKind === 'system_preset') {
                const validPreset =
                  lp.target === 'unpin_all' ||
                  lp.target === 'clear_clipboard' ||
                  lp.target === 'copy_datetime' ||
                  lp.target.startsWith('switch_profile:');
                updateLP({ kind: nextKind, target: validPreset ? lp.target : 'unpin_all' });
              } else {
                updateLP({ kind: nextKind });
              }
            }}
            style={{ fontSize: 12, padding: '4px 8px', borderRadius: 6 }}
          >
            <option value="url">URL / Deep Link Template (supports {'{{placeholders}}'})</option>
            <option value="open_target">Open App / File / Folder Path</option>
            <option value="system_preset">Summon Workspace Action</option>
          </select>
        </div>

        {lp.kind === 'system_preset' ? (
          <select
            value={lp.target}
            onChange={(e) => updateLP({ target: e.target.value })}
            style={{ fontSize: 12, padding: '5px 8px', borderRadius: 6 }}
          >
            <option value="unpin_all">Unpin All Floating Cards</option>
            <option value="clear_clipboard">Clear System Clipboard</option>
            <option value="copy_datetime">Copy ISO Date &amp; Time</option>
            {profiles.map((p) => (
              <option key={p.id} value={`switch_profile:${p.id}`}>
                Switch Profile → {p.name}
              </option>
            ))}
          </select>
        ) : (
          <input
            type="text"
            value={lp.target}
            onChange={(e) => updateLP({ target: e.target.value })}
            placeholder={
              lp.kind === 'url'
                ? 'https://github.com/org/repo/issues/{{urlencode: Ticket}}'
                : 'C:\\Projects\\MyRepo'
            }
            style={{ fontSize: 12, padding: '6px 8px', borderRadius: 6 }}
          />
        )}

        {urlValidation && !urlValidation.ok && (
          <div style={{ fontSize: 11.5, color: '#ef4444' }}>{urlValidation.error}</div>
        )}

        <div style={{ display: 'flex', gap: 16, fontSize: 12 }}>
          <label style={{ display: 'flex', alignItems: 'center', gap: 5 }}>
            <input
              type="checkbox"
              checked={lp.confirmBeforeLaunch}
              onChange={(e) => updateLP({ confirmBeforeLaunch: e.target.checked })}
            />
            Ask confirmation before launching
          </label>
          <label style={{ display: 'flex', alignItems: 'center', gap: 5 }}>
            <input
              type="checkbox"
              checked={lp.dismissOverlayOnLaunch}
              onChange={(e) => updateLP({ dismissOverlayOnLaunch: e.target.checked })}
            />
            Dismiss overlay on launch
          </label>
        </div>
      </div>
    );
  }

  if (card.cardType === 'macro') {
    const mp: MacroPayload =
      card.typePayload && 'steps' in card.typePayload
        ? (card.typePayload as MacroPayload)
        : { steps: [], errorPolicy: 'stop_on_error', dismissOverlayOnComplete: true };

    const updateMP = (patch: Partial<MacroPayload>) =>
      void mutate({ type: 'updateCard', cardId: card.id, patch: { typePayload: { ...mp, ...patch } } });

    const preflight = flattenMacroSteps(card.id, cardsById);

    return (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <label style={{ fontSize: 12, fontWeight: 600 }}>Macro Steps ({mp.steps.length}/25)</label>
          <select
            value={mp.errorPolicy}
            onChange={(e) => updateMP({ errorPolicy: e.target.value as MacroErrorPolicy })}
            style={{ fontSize: 11.5, padding: '2px 6px', borderRadius: 6 }}
          >
            <option value="stop_on_error">Stop on first error</option>
            <option value="continue">Continue remaining steps</option>
          </select>
        </div>

        {!preflight.ok && preflight.code !== 'empty_macro' && (
          <div style={{ fontSize: 11.5, color: '#ef4444' }}>{preflight.error}</div>
        )}

        <div style={{ display: 'flex', flexDirection: 'column', gap: 5, maxHeight: 200, overflowY: 'auto' }}>
          {mp.steps.map((step, idx) => (
            <div key={step.id} style={{ display: 'flex', gap: 6, alignItems: 'center' }}>
              <span style={{ fontSize: 11, opacity: 0.7, width: 18 }}>{idx + 1}.</span>
              <select
                value={step.kind}
                onChange={(e) => {
                  const next = [...mp.steps];
                  next[idx] = { ...step, kind: e.target.value as MacroStep['kind'] };
                  updateMP({ steps: next });
                }}
                style={{ fontSize: 11.5, padding: '2px 4px', borderRadius: 6 }}
              >
                <option value="card">Run Card</option>
                <option value="delay">Wait Delay</option>
                <option value="pin_toggle">Pin Toggle</option>
                <option value="switch_profile">Switch Profile</option>
              </select>

              {(step.kind === 'card' || step.kind === 'pin_toggle') && (
                <>
                  <select
                    value={step.targetCardId ?? ''}
                    onChange={(e) => {
                      const next = [...mp.steps];
                      next[idx] = { ...step, targetCardId: e.target.value || null };
                      updateMP({ steps: next });
                    }}
                    style={{ flex: 1, fontSize: 11.5, padding: '2px 4px', borderRadius: 6 }}
                  >
                    <option value="">Choose card…</option>
                    {profileCards.map((c) => (
                      <option key={c.id} value={c.id}>
                        {cardDisplayTitle(c)} ({c.cardType})
                      </option>
                    ))}
                  </select>
                  {step.kind === 'pin_toggle' && (
                    <select
                      value={step.pinAction ?? 'pin'}
                      onChange={(e) => {
                        const next = [...mp.steps];
                        next[idx] = { ...step, pinAction: e.target.value as MacroStep['pinAction'] };
                        updateMP({ steps: next });
                      }}
                      style={{ fontSize: 11, padding: '2px 4px', borderRadius: 6 }}
                    >
                      <option value="pin">Pin</option>
                      <option value="unpin">Unpin</option>
                    </select>
                  )}
                  {step.kind === 'card' && step.targetCardId && cardsById[step.targetCardId]?.cardType === 'browser' && (
                    <select
                      value={step.browserAction ?? 'open'}
                      onChange={(e) => {
                        const next = [...mp.steps];
                        next[idx] = { ...step, browserAction: e.target.value as MacroStep['browserAction'] };
                        updateMP({ steps: next });
                      }}
                      style={{ fontSize: 11, padding: '2px 4px', borderRadius: 6 }}
                    >
                      <option value="open">Open</option>
                      <option value="minimize">Minimize</option>
                      <option value="close">Close</option>
                    </select>
                  )}
                  {step.kind === 'card' && step.targetCardId && cardsById[step.targetCardId]?.cardType === 'ai_task' && (
                    <select
                      value={step.aiRunMode === 'background' ? 'background' : 'wait'}
                      onChange={(e) => {
                        const next = [...mp.steps];
                        next[idx] = { ...step, aiRunMode: e.target.value as MacroStep['aiRunMode'] };
                        updateMP({ steps: next });
                      }}
                      style={{ fontSize: 11, padding: '2px 4px', borderRadius: 6 }}
                    >
                      <option value="wait">Wait for output</option>
                      <option value="background">Run in background</option>
                    </select>
                  )}
                </>
              )}

              {step.kind === 'delay' && (
                <input
                  type="number"
                  min={0.5}
                  max={30}
                  step={0.5}
                  value={step.delaySeconds}
                  onChange={(e) => {
                    const next = [...mp.steps];
                    next[idx] = { ...step, delaySeconds: Number(e.target.value) || 1 };
                    updateMP({ steps: next });
                  }}
                  style={{ width: 72, fontSize: 11.5, padding: '2px 6px', borderRadius: 6 }}
                />
              )}

              {step.kind === 'switch_profile' && (
                <select
                  value={step.targetProfileId ?? ''}
                  onChange={(e) => {
                    const next = [...mp.steps];
                    next[idx] = { ...step, targetProfileId: e.target.value || null };
                    updateMP({ steps: next });
                  }}
                  style={{ flex: 1, fontSize: 11.5, padding: '2px 4px', borderRadius: 6 }}
                >
                  <option value="">Choose profile…</option>
                  {profiles.map((p) => (
                    <option key={p.id} value={p.id}>
                      {p.name}
                    </option>
                  ))}
                </select>
              )}

              <button
                type="button"
                className="summon-btn"
                style={{ fontSize: 11, padding: '2px 6px' }}
                onClick={() => updateMP({ steps: mp.steps.filter((s) => s.id !== step.id) })}
              >
                ×
              </button>
            </div>
          ))}
        </div>

        <label style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 12 }}>
          <input
            type="checkbox"
            checked={mp.dismissOverlayOnComplete}
            onChange={(e) => updateMP({ dismissOverlayOnComplete: e.target.checked })}
          />
          Dismiss overlay when Macro finishes
        </label>

        <button
          type="button"
          className="summon-btn"
          disabled={mp.steps.length >= 25}
          onClick={() => {
            const newStep: MacroStep = {
              id: newUpperUUID(),
              kind: 'card',
              targetCardId: profileCards[0]?.id ?? null,
              aiRunMode: 'wait',
              browserAction: 'open',
              pinAction: 'pin',
              delaySeconds: 1,
              targetProfileId: null,
            };
            updateMP({ steps: [...mp.steps, newStep] });
          }}
        >
          + Add Macro Step
        </button>
      </div>
    );
  }

  return null;
};

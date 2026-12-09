// Profile Management Modal: Create, Rename, Switch, Delete, Export Profile, Export Workspace, Import .summon.json.

import React, { useMemo, useState } from 'react';
import { CROSS_PLATFORM_APP_CATALOG } from '../../shared/crossPlatformAppCatalog';
import { IconGlyph } from '../components/IconGlyph';
import { useCanvasStore } from '../store/useCanvasStore';

export const ProfileModals: React.FC = () => {
  const profiles = useCanvasStore((s) => s.profiles);
  const cardsById = useCanvasStore((s) => s.cardsById);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const usableSize = useCanvasStore((s) => s.usableSize);
  const mutate = useCanvasStore((s) => s.mutate);
  const setProfileModalOpen = useCanvasStore((s) => s.setProfileModalOpen);
  const setStarterBoardsModalOpen = useCanvasStore((s) => s.setStarterBoardsModalOpen);
  const setExportModalScope = useCanvasStore((s) => s.setExportModalScope);
  const setImportModalPayload = useCanvasStore((s) => s.setImportModalPayload);
  const showToast = useCanvasStore((s) => s.showToast);

  const [newName, setNewName] = useState('');
  const [renamingId, setRenamingId] = useState<string | null>(null);
  const [renameDraft, setRenameDraft] = useState('');
  const [confirmDeleteId, setConfirmDeleteId] = useState<string | null>(null);

  const cardCountsByProfile = useMemo(() => {
    const counts: Record<string, number> = {};
    for (const card of Object.values(cardsById)) {
      counts[card.profileId] = (counts[card.profileId] ?? 0) + 1;
    }
    return counts;
  }, [cardsById]);

  const handleCreate = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!newName.trim()) return;
    const res = await mutate({ type: 'createProfile', name: newName.trim(), usableSize });
    if (res.ok) setNewName('');
  };

  const handleImport = async () => {
    const res = await window.summon.pickAndInspectImport();
    if (res.cancelled) return;
    if (!res.ok || !res.payload) {
      showToast(res.error ?? 'Import inspection failed.', 'error');
      return;
    }
    setProfileModalOpen(false);
    setImportModalPayload(res.payload);
  };

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 840,
        background: 'rgba(0,0,0,0.42)',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: 20,
      }}
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) setProfileModalOpen(false);
      }}
    >
      <div
        className="summon-panel"
        style={{ width: 480, maxWidth: '100%', maxHeight: '84vh', padding: 18, display: 'flex', flexDirection: 'column', gap: 14 }}
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
          <div style={{ fontWeight: 700, fontSize: 15, fontFamily: 'var(--font-title)' }}>
            Manage Profiles &amp; Workspace Transfer
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <button
              type="button"
              className="summon-btn"
              style={{ fontSize: 11.5, padding: '3px 8px' }}
              onClick={() => {
                setProfileModalOpen(false);
                setStarterBoardsModalOpen(true);
              }}
            >
              Browse Starter Boards…
            </button>
            <button type="button" className="summon-icon-btn" onClick={() => setProfileModalOpen(false)}>
              <IconGlyph lucideName="X" size={16} />
            </button>
          </div>
        </div>

        {/* Create Profile */}
        <form onSubmit={(e) => void handleCreate(e)} style={{ display: 'flex', gap: 8 }}>
          <input
            className="summon-input"
            value={newName}
            onChange={(e) => setNewName(e.target.value)}
            placeholder="New profile name (e.g. Work, Prompts, Dev)…"
          />
          <button type="submit" className="summon-btn primary" disabled={!newName.trim()}>
            Add
          </button>
        </form>

        {/* Profile List */}
        <div style={{ overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: 6, maxHeight: 300 }}>
          {profiles.map((p) => {
            const isActive = p.id === activeProfileId;
            const isRenaming = renamingId === p.id;
            const count = cardCountsByProfile[p.id] ?? 0;
            return (
              <div
                key={p.id}
                style={{
                  padding: '8px 10px',
                  borderRadius: 9,
                  border: isActive ? '1.5px solid var(--accent)' : '1px solid var(--border)',
                  background: 'var(--bg-subtle)',
                  display: 'flex',
                  alignItems: 'center',
                  gap: 8,
                }}
              >
                {isRenaming ? (
                  <form
                    style={{ flex: 1, display: 'flex', gap: 6 }}
                    onSubmit={async (e) => {
                      e.preventDefault();
                      const res = await mutate({
                        type: 'renameProfile',
                        profileId: p.id,
                        name: renameDraft,
                      });
                      if (res.ok) setRenamingId(null);
                    }}
                  >
                    <input
                      className="summon-input"
                      autoFocus
                      value={renameDraft}
                      onChange={(e) => setRenameDraft(e.target.value)}
                      onKeyDown={(e) => {
                        if (e.key === 'Escape') {
                          e.preventDefault();
                          e.stopPropagation();
                          setRenamingId(null);
                        }
                      }}
                      style={{ padding: '4px 8px' }}
                    />
                    <button type="submit" className="summon-btn primary" style={{ padding: '4px 8px' }}>
                      Save
                    </button>
                  </form>
                ) : (
                  <div
                    style={{ flex: 1, cursor: 'pointer' }}
                    onClick={() => void mutate({ type: 'switchProfile', profileId: p.id })}
                  >
                    <div style={{ fontWeight: 600, fontSize: 13 }}>{p.name}</div>
                    <div style={{ fontSize: 11, color: 'var(--text-secondary)' }}>
                      {count} {count === 1 ? 'card' : 'cards'} {isActive ? '· Active' : ''}
                    </div>
                    <div
                      style={{ display: 'flex', flexWrap: 'wrap', gap: 4, marginTop: 5, alignItems: 'center' }}
                      onClick={(e) => e.stopPropagation()}
                    >
                      {(p.appBindings ?? []).map((rule, ruleIdx) => (
                        <span
                          key={`${rule.canonicalAppId ?? rule.displayName}-${ruleIdx}`}
                          style={{
                            fontSize: 10.5,
                            padding: '1px 6px',
                            borderRadius: 99,
                            background: 'var(--bg-panel)',
                            border: '1px solid var(--border)',
                            display: 'inline-flex',
                            alignItems: 'center',
                            gap: 4,
                          }}
                        >
                          {rule.displayName}
                          <button
                            type="button"
                            style={{ border: 'none', background: 'transparent', color: 'inherit', cursor: 'pointer', padding: 0, fontSize: 11 }}
                            title={`Remove ${rule.displayName} auto-switch binding`}
                            onClick={() =>
                              void mutate({
                                type: 'updateProfileAppBindings',
                                profileId: p.id,
                                appBindings: (p.appBindings ?? []).filter((_, i) => i !== ruleIdx),
                              })
                            }
                          >
                            ×
                          </button>
                        </span>
                      ))}
                      <select
                        aria-label={`Bind app to ${p.name}`}
                        value=""
                        onChange={(e) => {
                          const chosen = CROSS_PLATFORM_APP_CATALOG.find((a) => a.canonicalAppId === e.target.value);
                          if (!chosen) return;
                          const existing = p.appBindings ?? [];
                          if (existing.some((b) => b.canonicalAppId === chosen.canonicalAppId)) return;
                          void mutate({
                            type: 'updateProfileAppBindings',
                            profileId: p.id,
                            appBindings: [...existing, chosen],
                          });
                        }}
                        style={{
                          fontSize: 10.5,
                          padding: '1px 4px',
                          borderRadius: 6,
                          border: '1px solid var(--border)',
                          background: 'var(--bg-panel)',
                          color: 'var(--text-secondary)',
                        }}
                      >
                        <option value="">+ Auto-switch app…</option>
                        {CROSS_PLATFORM_APP_CATALOG.filter(
                          (a) => !(p.appBindings ?? []).some((b) => b.canonicalAppId === a.canonicalAppId),
                        ).map((app) => (
                          <option key={app.canonicalAppId ?? app.displayName} value={app.canonicalAppId ?? ''}>
                            {app.displayName}
                          </option>
                        ))}
                      </select>
                    </div>
                  </div>
                )}

                {!isRenaming && (
                  <>
                    <button
                      type="button"
                      className="summon-icon-btn"
                      title="Rename profile"
                      onClick={() => {
                        setRenamingId(p.id);
                        setRenameDraft(p.name);
                      }}
                    >
                      <IconGlyph lucideName="Pencil" size={13} />
                    </button>
                    <button
                      type="button"
                      className="summon-icon-btn"
                      title={`Export “${p.name}” (.summon.json)`}
                      onClick={() => {
                        setProfileModalOpen(false);
                        setExportModalScope({ kind: 'profile', profileId: p.id });
                      }}
                    >
                      <IconGlyph lucideName="Archive" size={14} />
                    </button>
                    {confirmDeleteId === p.id ? (
                      <div style={{ display: 'flex', alignItems: 'center', gap: 4 }}>
                        <button
                          type="button"
                          className="summon-btn danger"
                          style={{ padding: '2px 7px', fontSize: 11 }}
                          onClick={() => {
                            setConfirmDeleteId(null);
                            void mutate({ type: 'deleteProfile', profileId: p.id });
                          }}
                        >
                          Delete
                        </button>
                        <button
                          type="button"
                          className="summon-btn"
                          style={{ padding: '2px 6px', fontSize: 11 }}
                          onClick={() => setConfirmDeleteId(null)}
                        >
                          Cancel
                        </button>
                      </div>
                    ) : (
                      <button
                        type="button"
                        className="summon-icon-btn"
                        title="Delete profile"
                        disabled={profiles.length <= 1}
                        onClick={() => setConfirmDeleteId(p.id)}
                      >
                        <IconGlyph lucideName="Trash2" size={14} />
                      </button>
                    )}
                  </>
                )}
              </div>
            );
          })}
        </div>

        {/* Workspace Export / Import Actions */}
        <div
          style={{
            borderTop: '1px solid var(--border)',
            paddingTop: 12,
            display: 'flex',
            justifyContent: 'space-between',
            gap: 8,
            flexWrap: 'wrap',
          }}
        >
          <div style={{ display: 'flex', gap: 8 }}>
            <button
              type="button"
              className="summon-btn"
              onClick={() => {
                setProfileModalOpen(false);
                setExportModalScope({ kind: 'workspace' });
              }}
            >
              Export Workspace…
            </button>
            <button type="button" className="summon-btn" onClick={() => void handleImport()}>
              Import .summon.json…
            </button>
          </div>
          <button type="button" className="summon-btn primary" onClick={() => setProfileModalOpen(false)}>
            Done
          </button>
        </div>
      </div>
    </div>
  );
};

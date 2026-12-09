// Multi-Agent Supervision HUD Pill for Windows Overlay Top Chrome
// (1:1 parity with macOS `ActiveAIRunsHudPill.swift`).
// Hidden when idle; surfaces running, approval-needed, and unread AI cards across all profiles.

import React, { useEffect, useMemo, useRef, useState } from 'react';
import { cardDisplayTitle } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { useCanvasStore } from '../../store/useCanvasStore';

interface ActiveAIRunEntry {
  cardId: string;
  cardTitle: string;
  profileId: string;
  profileName: string;
  status: 'running' | 'needs_input' | 'completed' | 'failed';
  subtitle: string;
  hasUnread: boolean;
}

export const ActiveAIRunsHudPill: React.FC = () => {
  // Primitive signature selector avoids subscribing to `cardsById` when no AI runs are active or unread.
  const activeSignature = useCanvasStore((s) => {
    const parts: string[] = [];
    for (const st of Object.values(s.aiTaskStatesByCardId)) {
      const isInteresting =
        st.status === 'needs_input' ||
        st.status === 'running' ||
        (st.hasUnreadResult && (st.status === 'completed' || st.status === 'failed'));
      if (!isInteresting) continue;
      const card = s.cardsById[st.cardId];
      if (!card) continue;
      parts.push(`${card.id}\u001f${cardDisplayTitle(card)}\u001f${card.profileId}\u001f${st.status}\u001f${st.statusSubtitle || ''}\u001f${st.hasUnreadResult ? 1 : 0}`);
    }
    return parts.join('\u001e');
  });
  const profiles = useCanvasStore((s) => s.profiles);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const mutate = useCanvasStore((s) => s.mutate);
  const setOpenAITaskCardId = useCanvasStore((s) => s.setOpenAITaskCardId);

  const [open, setOpen] = useState(false);
  const rootRef = useRef<HTMLDivElement | null>(null);

  const profileNameById = useMemo(() => {
    const m = new Map<string, string>();
    for (const p of profiles) m.set(p.id, p.name);
    return m;
  }, [profiles]);

  const entries = useMemo<ActiveAIRunEntry[]>(() => {
    if (!activeSignature) return [];
    const out: ActiveAIRunEntry[] = [];
    for (const raw of activeSignature.split('\u001e')) {
      const [cardId, cardTitle, profileId, status, subtitle, unreadFlag] = raw.split('\u001f');
      if (!cardId) continue;
      out.push({
        cardId,
        cardTitle,
        profileId,
        profileName: profileNameById.get(profileId) ?? 'Profile',
        status: status as ActiveAIRunEntry['status'],
        subtitle: subtitle || status,
        hasUnread: unreadFlag === '1',
      });
    }
    const rank = (s: ActiveAIRunEntry['status']) =>
      s === 'needs_input' ? 0 : s === 'running' ? 1 : s === 'failed' ? 2 : 3;
    return out.sort((a, b) => rank(a.status) - rank(b.status));
  }, [activeSignature, profileNameById]);

  useEffect(() => {
    if (entries.length === 0 && open) setOpen(false);
  }, [entries.length, open]);

  useEffect(() => {
    if (!open) return;
    const onPointerDown = (e: MouseEvent) => {
      if (rootRef.current && !rootRef.current.contains(e.target as Node)) {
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
      window.removeEventListener('mousedown', onPointerDown);
      window.removeEventListener('keydown', onKeyDown, true);
    };
  }, [open]);

  if (entries.length === 0) return null;

  const needsApprovalCount = entries.filter((e) => e.status === 'needs_input').length;
  const runningCount = entries.filter((e) => e.status === 'running').length;
  const readyCount = entries.filter((e) => e.status === 'completed' || e.status === 'failed').length;

  const dotColor = needsApprovalCount > 0 ? '#f59e0b' : runningCount > 0 ? 'var(--accent)' : '#22c55e';
  const label =
    needsApprovalCount > 0
      ? `${needsApprovalCount} approval needed`
      : runningCount > 0
        ? `${runningCount} AI running`
        : `${readyCount} AI ready`;

  const handleJump = async (entry: ActiveAIRunEntry) => {
    setOpen(false);
    if (entry.profileId !== activeProfileId) {
      await mutate({ type: 'switchProfile', profileId: entry.profileId });
    }
    setOpenAITaskCardId(entry.cardId);
  };

  return (
    <div ref={rootRef} style={{ position: 'relative', pointerEvents: 'auto' }}>
      <button
        type="button"
        className="summon-panel"
        onClick={() => setOpen((v) => !v)}
        style={{
          padding: '5px 12px',
          borderRadius: 999,
          fontSize: 11.5,
          fontWeight: 600,
          display: 'inline-flex',
          alignItems: 'center',
          gap: 7,
          color: 'var(--text-primary)',
          cursor: 'pointer',
          border: needsApprovalCount > 0 ? '1px solid rgba(245, 158, 11, 0.55)' : undefined,
        }}
      >
        <span
          style={{
            width: 7,
            height: 7,
            borderRadius: 999,
            background: dotColor,
            boxShadow: `0 0 8px ${dotColor}`,
          }}
        />
        <span>{label}</span>
        <IconGlyph lucideName={open ? 'ChevronUp' : 'ChevronDown'} size={12} />
      </button>

      {open && (
        <div
          className="summon-panel"
          style={{
            position: 'absolute',
            top: 'calc(100% + 6px)',
            left: '50%',
            transform: 'translateX(-50%)',
            width: 310,
            padding: 8,
            zIndex: 820,
            display: 'flex',
            flexDirection: 'column',
            gap: 6,
          }}
        >
          <div style={{ fontSize: 11, fontWeight: 700, color: 'var(--text-secondary)', padding: '2px 4px' }}>
            Active AI Runs ({entries.length})
          </div>
          {entries.map((entry) => (
            <div
              key={entry.cardId}
              style={{
                padding: '7px 8px',
                borderRadius: 8,
                background: 'var(--bg-subtle)',
                border: '1px solid var(--border)',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'space-between',
                gap: 8,
              }}
            >
              <button
                type="button"
                onClick={() => void handleJump(entry)}
                style={{
                  flex: 1,
                  minWidth: 0,
                  textAlign: 'left',
                  background: 'transparent',
                  border: 'none',
                  padding: 0,
                  color: 'var(--text-primary)',
                  cursor: 'pointer',
                }}
              >
                <div style={{ fontSize: 12, fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                  {entry.cardTitle}
                </div>
                <div style={{ fontSize: 10.5, color: 'var(--text-secondary)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                  {entry.profileName} · {entry.subtitle}
                </div>
              </button>
              <div style={{ display: 'flex', gap: 4, flexShrink: 0 }}>
                <button
                  type="button"
                  className="summon-btn primary"
                  style={{ fontSize: 10.5, padding: '2px 7px' }}
                  onClick={() => void handleJump(entry)}
                >
                  Open
                </button>
                {(entry.status === 'running' || entry.status === 'needs_input') && (
                  <button
                    type="button"
                    className="summon-btn danger"
                    style={{ fontSize: 10.5, padding: '2px 6px' }}
                    onClick={() => void window.summon.aiTaskStop(entry.cardId)}
                  >
                    Stop
                  </button>
                )}
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  );
};

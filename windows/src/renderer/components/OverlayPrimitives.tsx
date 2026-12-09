// Shared overlay UI primitives reused across Canvas Elements (Zones, Cards, Modals):
// inline click/pencil title editor and standardized modal backdrop scrim.

import React, { useEffect, useState } from 'react';
import { IconGlyph } from './IconGlyph';
import { InstantTooltip } from './InstantTooltip';

export interface InlineEditableTitleProps {
  title: string;
  placeholder?: string;
  isEditing: boolean;
  onStartEditing: () => void;
  onCancelEditing: () => void;
  onCommit: (nextTitle: string) => void;
  allowEmptyCommit?: boolean;
  inputWidth?: number;
  textStyle?: React.CSSProperties;
  tooltipLabel?: string;
  renameButtonTooltip?: string;
  color?: string;
}

export const InlineEditableTitle: React.FC<InlineEditableTitleProps> = ({
  title,
  placeholder = 'Untitled',
  isEditing,
  onStartEditing,
  onCancelEditing,
  onCommit,
  allowEmptyCommit = false,
  inputWidth = 140,
  textStyle,
  tooltipLabel,
  renameButtonTooltip = 'Rename',
  color,
}) => {
  const [draft, setDraft] = useState(title);
  const [hovered, setHovered] = useState(false);

  useEffect(() => {
    if (isEditing) {
      setDraft(title);
    }
  }, [isEditing, title]);

  const commit = () => {
    const trimmed = draft.trim();
    if (!allowEmptyCommit && !trimmed) {
      onCancelEditing();
      return;
    }
    onCommit(trimmed || title);
  };

  if (isEditing) {
    return (
      <input
        type="text"
        value={draft}
        autoFocus
        placeholder={placeholder}
        onChange={(e) => setDraft(e.target.value)}
        onBlur={commit}
        onKeyDown={(e) => {
          if (e.key === 'Enter') {
            e.stopPropagation();
            commit();
          } else if (e.key === 'Escape') {
            e.stopPropagation();
            setDraft(title);
            onCancelEditing();
          }
        }}
        style={{
          fontSize: 11.5,
          fontWeight: 600,
          width: inputWidth,
          background: 'var(--bg-input)',
          color: 'var(--text-primary)',
          border: '1px solid var(--border)',
          borderRadius: 4,
          padding: '1px 5px',
          outline: 'none',
        }}
      />
    );
  }

  const labelEl = (
    <span
      style={{
        fontSize: 11.5,
        fontWeight: 600,
        overflow: 'hidden',
        textOverflow: 'ellipsis',
        whiteSpace: 'nowrap',
        color,
        ...textStyle,
      }}
    >
      {title || placeholder}
    </span>
  );

  return (
    <div
      onMouseEnter={() => setHovered(true)}
      onMouseLeave={() => setHovered(false)}
      onDoubleClick={(e) => {
        e.stopPropagation();
        onStartEditing();
      }}
      style={{
        display: 'inline-flex',
        alignItems: 'center',
        gap: 4,
        minWidth: 0,
      }}
    >
      {tooltipLabel ? <InstantTooltip label={tooltipLabel}>{labelEl}</InstantTooltip> : labelEl}
      <InstantTooltip label={renameButtonTooltip}>
        <button
          type="button"
          className="summon-icon-btn"
          onClick={(e) => {
            e.stopPropagation();
            onStartEditing();
          }}
          style={{
            width: 18,
            height: 18,
            padding: 0,
            flexShrink: 0,
            color,
            opacity: hovered ? 1 : 0,
            pointerEvents: hovered ? 'auto' : 'none',
          }}
        >
          <IconGlyph lucideName="Pencil" size={10} />
        </button>
      </InstantTooltip>
    </div>
  );
};

export interface ModalBackdropProps {
  zIndex?: number;
  background?: string;
  alignItems?: 'center' | 'flex-start';
  padding?: string | number;
  onDismiss: () => void;
  children: React.ReactNode;
}

export const ModalBackdrop: React.FC<ModalBackdropProps> = ({
  zIndex = 850,
  background = 'rgba(0,0,0,0.42)',
  alignItems = 'center',
  padding,
  onDismiss,
  children,
}) => (
  <div
    style={{
      position: 'fixed',
      inset: 0,
      zIndex,
      display: 'flex',
      alignItems,
      justifyContent: 'center',
      padding,
      background,
    }}
    onMouseDown={(e) => {
      if (e.target === e.currentTarget) onDismiss();
    }}
  >
    {children}
  </div>
);

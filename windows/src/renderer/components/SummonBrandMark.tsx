// Official Summon Lumen foil-key SVG logo mark, brand lockup, and tactile keycap badge
// matching macOS `SummonDesignSystem.swift` and `codex/lumen-marketing-site` 1:1.

import React from 'react';

export interface SummonLogoKeyMarkProps {
  size?: number;
}

/** Tactile Summon key mark with pearlescent iridescent foil border and crisp S-key glyph. */
export const SummonLogoKeyMark: React.FC<SummonLogoKeyMarkProps> = ({ size = 24 }) => {
  const radius = Math.max(5, Math.round(size * 0.27));
  const glyphSize = Math.max(10, Math.round(size * 0.56));
  const gradId = `summon-foil-grad-${size}`;

  return (
    <span
      className="summon-logo-key"
      aria-hidden="true"
      style={{
        width: size,
        height: size,
        borderRadius: radius,
        display: 'inline-flex',
        alignItems: 'center',
        justifyContent: 'center',
        position: 'relative',
        flexShrink: 0,
        background: 'var(--bg-panel, #FFFFFF)',
        boxShadow: '0 2px 0 rgba(14, 15, 18, 0.14), 0 4px 10px rgba(14, 15, 18, 0.08)',
      }}
    >
      <svg
        width={size}
        height={size}
        viewBox="0 0 24 24"
        fill="none"
        style={{ position: 'absolute', inset: 0, pointerEvents: 'none' }}
      >
        <defs>
          <linearGradient id={gradId} x1="0" y1="0" x2="24" y2="24" gradientUnits="userSpaceOnUse">
            <stop offset="0%" stopColor="#94A8FF" />
            <stop offset="32%" stopColor="#C8A2FF" />
            <stop offset="65%" stopColor="#8EE3F5" />
            <stop offset="100%" stopColor="#FFC79A" />
          </linearGradient>
        </defs>
        <rect
          x="0.75"
          y="0.75"
          width="22.5"
          height="22.5"
          rx="6"
          stroke={`url(#${gradId})`}
          strokeWidth="1.5"
        />
      </svg>
      <svg
        width={glyphSize}
        height={glyphSize}
        viewBox="0 0 16 16"
        fill="none"
        style={{ position: 'relative', zIndex: 1 }}
      >
        <path
          d="M11.6 4.7C11.6 3.55 10.1 2.75 8.1 2.75C6.1 2.75 4.75 3.6 4.75 4.85C4.75 6.05 5.85 6.65 8.05 7.15C10.35 7.65 11.75 8.35 11.75 10.05C11.75 11.75 10.25 12.85 8.0 12.85C5.75 12.85 4.35 11.95 4.25 10.55"
          stroke="var(--text-primary, #0E0F12)"
          strokeWidth="1.85"
          strokeLinecap="round"
        />
      </svg>
    </span>
  );
};

export interface SummonBrandLockupProps {
  markSize?: number;
  titleSize?: number;
  badgeText?: string;
}

/** Official lowercase `summon` wordmark (Space Grotesk) paired with the foil-key logo mark. */
export const SummonBrandLockup: React.FC<SummonBrandLockupProps> = ({
  markSize = 24,
  titleSize = 15.5,
  badgeText,
}) => (
  <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}>
    <SummonLogoKeyMark size={markSize} />
    <span
      style={{
        fontFamily: 'var(--font-brand)',
        fontWeight: 700,
        fontSize: titleSize,
        letterSpacing: '-0.03em',
        lineHeight: 1,
        color: 'var(--text-primary)',
      }}
    >
      summon
    </span>
    {badgeText && <span className="summon-tag-pill">{badgeText}</span>}
  </span>
);

export interface SummonKeycapProps {
  label: string;
  compact?: boolean;
}

/** Tactile foil-edged keyboard shortcut keycap (`Ctrl+Space`, `Esc`, etc.). */
export const SummonKeycap: React.FC<SummonKeycapProps> = ({ label, compact = false }) => (
  <kbd className={`summon-keycap${compact ? ' compact' : ''}`}>{label}</kbd>
);

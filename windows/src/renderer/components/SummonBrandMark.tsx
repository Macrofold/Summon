// Official Summon Lumen foil-key SVG logo mark (caret `⌃` over spacebar tray `␣`),
// brand lockup, and tactile keycap badge matching macOS `SummonDesignSystem.swift` 1:1.

import React from 'react';

export interface SummonLogoKeyMarkProps {
  size?: number;
}

/** Tactile Summon key mark with iridescent Lumen foil drop-edge and official `⌃ / ␣` glyph. */
export const SummonLogoKeyMark: React.FC<SummonLogoKeyMarkProps> = ({ size = 24 }) => {
  const radius = Math.max(4, Math.round(size * 0.27));
  const edgeDrop = Math.max(2, Math.round(size * 0.14));
  const strokeWidth = Math.max(1.4, Number((size * 0.085).toFixed(2)));

  return (
    <span
      className="summon-logo-key"
      aria-hidden="true"
      style={{
        width: size,
        height: size + edgeDrop,
        display: 'inline-flex',
        alignItems: 'flex-start',
        justifyContent: 'center',
        position: 'relative',
        flexShrink: 0,
      }}
    >
      {/* Subtle Lumen 6-stop foil drop-edge beneath the tactile keycap */}
      <span
        style={{
          position: 'absolute',
          inset: 0,
          borderRadius: radius + 1,
          background:
            'conic-gradient(from 200deg at 50% 50%, #BFE6EE, #C3C7F0, #F2C9E6, #F5E0B4, #C4ECDA, #BCD0F4, #BFE6EE)',
          filter: 'saturate(0.75)',
        }}
      />
      <span
        style={{
          position: 'relative',
          zIndex: 1,
          width: size,
          height: size,
          borderRadius: radius,
          background: 'var(--bg-panel, #FFFFFF)',
          border: '1px solid var(--border, #E1E3E8)',
          display: 'inline-flex',
          alignItems: 'center',
          justifyContent: 'center',
          boxSizing: 'border-box',
        }}
      >
        <svg
          width={Math.round(size * 0.72)}
          height={Math.round(size * 0.72)}
          viewBox="0 0 24 24"
          fill="none"
          aria-hidden="true"
        >
          <path
            d="M7.5 10.5L12 6L16.5 10.5"
            stroke="var(--text-primary, #0E0F12)"
            strokeWidth={strokeWidth}
            strokeLinecap="round"
            strokeLinejoin="round"
          />
          <path
            d="M5 14V18H19V14"
            stroke="var(--text-primary, #0E0F12)"
            strokeWidth={strokeWidth}
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </svg>
      </span>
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

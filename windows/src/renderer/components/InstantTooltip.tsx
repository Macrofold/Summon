// 0 ms Instant Custom Portal Tooltip + AI Platform Brand Logos matching macOS SummonTooltip & PlatformBrandLogoView.

import React, { useLayoutEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';

export interface InstantTooltipProps {
  label: string | null | undefined;
  placement?: 'top' | 'bottom';
  children: React.ReactElement<React.HTMLAttributes<HTMLElement>>;
}

/**
 * Wraps any interactive element and renders a crisp, zero-delay (0 ms) styled tooltip in a fixed portal
 * without browser native `title=` 1-second delay or fade lag.
 */
export const InstantTooltip: React.FC<InstantTooltipProps> = ({ label, placement = 'top', children }) => {
  const [anchor, setAnchor] = useState<{ x: number; y: number; top: number; bottom: number } | null>(null);
  const tipRef = useRef<HTMLDivElement | null>(null);
  const [pos, setPos] = useState<{ left: number; top: number } | null>(null);

  const trimmed = label?.trim() ?? '';

  useLayoutEffect(() => {
    if (!anchor || !trimmed) {
      setPos(null);
      return;
    }
    const el = tipRef.current;
    const tipW = el?.offsetWidth ?? 160;
    const tipH = el?.offsetHeight ?? 26;
    const pad = 8;
    const clampedLeft = Math.max(pad, Math.min(window.innerWidth - tipW - pad, anchor.x - tipW / 2));
    const preferTop = placement === 'top';
    let top = preferTop ? anchor.top - tipH - 7 : anchor.bottom + 7;
    if (top < pad) top = anchor.bottom + 7;
    if (top + tipH > window.innerHeight - pad) top = Math.max(pad, anchor.top - tipH - 7);
    setPos({ left: Math.round(clampedLeft), top: Math.round(top) });
  }, [anchor, trimmed, placement]);

  if (!trimmed) return children;

  const origEnter = children.props.onMouseEnter;
  const origLeave = children.props.onMouseLeave;
  const origPointerDown = children.props.onPointerDown;

  const cloned = React.cloneElement(children, {
    onMouseEnter: (e: React.MouseEvent<HTMLElement>) => {
      const rect = e.currentTarget.getBoundingClientRect();
      setAnchor({ x: rect.left + rect.width / 2, y: rect.top + rect.height / 2, top: rect.top, bottom: rect.bottom });
      origEnter?.(e);
    },
    onMouseLeave: (e: React.MouseEvent<HTMLElement>) => {
      setAnchor(null);
      origLeave?.(e);
    },
    onPointerDown: (e: React.PointerEvent<HTMLElement>) => {
      setAnchor(null);
      origPointerDown?.(e);
    },
  });

  return (
    <>
      {cloned}
      {anchor &&
        createPortal(
          <div
            ref={tipRef}
            role="tooltip"
            style={{
              position: 'fixed',
              left: pos ? pos.left : -9999,
              top: pos ? pos.top : -9999,
              zIndex: 9999,
              pointerEvents: 'none',
              padding: '5px 9px',
              borderRadius: 7,
              background: 'var(--bg-panel, #17181c)',
              color: 'var(--text-primary, #f3f4f6)',
              border: '1px solid var(--border-strong, rgba(148,163,184,0.4))',
              boxShadow: '0 8px 24px rgba(0,0,0,0.36)',
              fontSize: 11.5,
              fontWeight: 500,
              lineHeight: 1.3,
              maxWidth: 260,
              whiteSpace: 'pre-wrap',
            }}
          >
            {trimmed}
          </div>,
          document.body
        )}
    </>
  );
};

// MARK: - AI Platform Brand Badges

type BrandKind = 'claude' | 'openai' | 'gemini' | 'grok' | 'opencode' | 'ollama' | 'openrouter' | 'apple' | 'generic';

function detectBrand(providerId: string | null | undefined): BrandKind {
  const low = (providerId ?? '').toLowerCase();
  if (low.includes('claude') || low.includes('anthropic')) return 'claude';
  if (low.includes('openrouter')) return 'openrouter';
  if (low.includes('codex') || low.includes('openai') || low.includes('gpt')) return 'openai';
  if (low.includes('gemini') || low.includes('google')) return 'gemini';
  if (low.includes('grok') || low.includes('xai')) return 'grok';
  if (low.includes('opencode')) return 'opencode';
  if (low.includes('ollama')) return 'ollama';
  if (low.includes('apple')) return 'apple';
  return 'generic';
}

const BRAND_STYLE: Record<BrandKind, { bg: string; fg: string; glyph: string; label: string }> = {
  claude: { bg: '#D97757', fg: '#FFFFFF', glyph: '✳', label: 'Claude' },
  openai: { bg: '#10A37F', fg: '#FFFFFF', glyph: '◎', label: 'OpenAI' },
  gemini: { bg: '#4285F4', fg: '#FFFFFF', glyph: '✦', label: 'Gemini' },
  grok: { bg: '#18181B', fg: '#FFFFFF', glyph: '𝕏', label: 'Grok' },
  opencode: { bg: '#6366F1', fg: '#FFFFFF', glyph: '⌘', label: 'OpenCode' },
  ollama: { bg: '#334155', fg: '#FFFFFF', glyph: '🦙', label: 'Ollama' },
  openrouter: { bg: '#7C3AED', fg: '#FFFFFF', glyph: '⇄', label: 'OpenRouter' },
  apple: { bg: '#1F2937', fg: '#FFFFFF', glyph: '', label: 'Apple' },
  generic: { bg: '#475569', fg: '#FFFFFF', glyph: '✦', label: 'AI' },
};

export const PlatformBrandBadge: React.FC<{ providerId?: string | null; size?: number }> = ({
  providerId,
  size = 16,
}) => {
  const brand = detectBrand(providerId);
  const spec = BRAND_STYLE[brand];
  return (
    <span
      aria-label={spec.label}
      style={{
        display: 'inline-flex',
        alignItems: 'center',
        justifyContent: 'center',
        width: size,
        height: size,
        borderRadius: Math.max(4, Math.round(size * 0.28)),
        background: spec.bg,
        color: spec.fg,
        fontSize: Math.max(9, Math.round(size * 0.64)),
        fontWeight: 700,
        lineHeight: 1,
        flexShrink: 0,
        boxShadow: 'inset 0 0 0 1px rgba(255,255,255,0.16)',
      }}
    >
      {spec.glyph}
    </span>
  );
};

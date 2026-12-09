// 0 ms Instant Custom Portal Tooltip + AI Platform Brand Logos matching macOS SummonTooltip & PlatformBrandLogoView.

import React, { useLayoutEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';

export interface InstantTooltipProps {
  label: string | null | undefined;
  subtitle?: string | null;
  tags?: readonly string[];
  placement?: 'top' | 'bottom';
  children: React.ReactElement<React.HTMLAttributes<HTMLElement>>;
}

/**
 * Wraps any interactive element and renders a crisp, zero-delay (0 ms) styled tooltip in a fixed portal
 * without browser native `title=` 1-second delay or fade lag.
 */
export const InstantTooltip: React.FC<InstantTooltipProps> = ({
  label,
  subtitle,
  tags,
  placement = 'top',
  children,
}) => {
  const [anchor, setAnchor] = useState<{ x: number; y: number; top: number; bottom: number } | null>(null);
  const tipRef = useRef<HTMLDivElement | null>(null);
  const [pos, setPos] = useState<{ left: number; top: number } | null>(null);

  const trimmed = label?.trim() ?? '';
  const trimmedSubtitle = subtitle?.trim() ?? '';
  const cleanTags = (tags ?? []).map((t) => t.trim()).filter(Boolean);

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
  }, [anchor, trimmed, trimmedSubtitle, cleanTags.length, placement]);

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

  const isRich = Boolean(trimmedSubtitle || cleanTags.length > 0);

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
              padding: isRich ? '8px 11px' : '5px 9px',
              borderRadius: isRich ? 8 : 7,
              background: 'var(--tip-bg, #0E0F12)',
              color: '#FFFFFF',
              border: '1px solid var(--tip-border, rgba(255,255,255,0.14))',
              boxShadow: '0 8px 24px rgba(14,15,18,0.34)',
              fontSize: 11.5,
              fontWeight: isRich ? 600 : 500,
              lineHeight: 1.35,
              maxWidth: isRich ? 304 : 260,
              whiteSpace: 'pre-wrap',
            }}
          >
            <div>{trimmed}</div>
            {trimmedSubtitle && (
              <div
                style={{
                  marginTop: 3,
                  fontSize: 10.5,
                  fontWeight: 400,
                  lineHeight: 1.4,
                  color: 'rgba(255,255,255,0.80)',
                }}
              >
                {trimmedSubtitle}
              </div>
            )}
            {cleanTags.length > 0 && (
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 4, marginTop: 6 }}>
                {cleanTags.map((tag) => (
                  <span
                    key={tag}
                    style={{
                      fontSize: 9,
                      fontWeight: 500,
                      fontFamily: 'var(--font-mono)',
                      padding: '2px 6px',
                      borderRadius: 4,
                      background: 'rgba(255,255,255,0.12)',
                      color: 'rgba(255,255,255,0.88)',
                    }}
                  >
                    {tag}
                  </span>
                ))}
              </div>
            )}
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

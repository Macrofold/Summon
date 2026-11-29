// Curated card color palette & WCAG 2.1 contrast math mirroring Summon/Models/ColorPalette.swift 1:1.

export interface CardColorPreset {
  id: string;
  name: string;
  backgroundHex: string;
  foregroundHex: string;
}

export interface RGBComponents {
  r: number;
  g: number;
  b: number;
}

export const PRESET_PORCELAIN: CardColorPreset = {
  id: 'porcelain',
  name: 'Porcelain',
  backgroundHex: '#F5F2EC',
  foregroundHex: '#332F2A',
};
export const PRESET_SLATE: CardColorPreset = {
  id: 'slate',
  name: 'Slate',
  backgroundHex: '#E5EAF1',
  foregroundHex: '#253244',
};
export const PRESET_MIST: CardColorPreset = {
  id: 'mist',
  name: 'Mist',
  backgroundHex: '#E0EDE9',
  foregroundHex: '#1E4036',
};
export const PRESET_SAGE: CardColorPreset = {
  id: 'sage',
  name: 'Sage',
  backgroundHex: '#E7EBD8',
  foregroundHex: '#3A4424',
};
export const PRESET_SAND: CardColorPreset = {
  id: 'sand',
  name: 'Sand',
  backgroundHex: '#EFE4D1',
  foregroundHex: '#4A3928',
};
export const PRESET_PEACH: CardColorPreset = {
  id: 'peach',
  name: 'Peach',
  backgroundHex: '#F4DFD4',
  foregroundHex: '#5B3328',
};
export const PRESET_ROSE: CardColorPreset = {
  id: 'rose',
  name: 'Rose',
  backgroundHex: '#F1DDE4',
  foregroundHex: '#592B3F',
};
export const PRESET_LAVENDER: CardColorPreset = {
  id: 'lavender',
  name: 'Lavender',
  backgroundHex: '#E7E0F2',
  foregroundHex: '#3E315E',
};
export const PRESET_MIDNIGHT: CardColorPreset = {
  id: 'midnight',
  name: 'Midnight',
  backgroundHex: '#242A38',
  foregroundHex: '#F2F4F8',
};
export const PRESET_FOREST: CardColorPreset = {
  id: 'forest',
  name: 'Forest',
  backgroundHex: '#203D36',
  foregroundHex: '#E9F3EC',
};

export const CARD_COLOR_PRESETS: readonly CardColorPreset[] = [
  PRESET_PORCELAIN,
  PRESET_SLATE,
  PRESET_MIST,
  PRESET_SAGE,
  PRESET_SAND,
  PRESET_PEACH,
  PRESET_ROSE,
  PRESET_LAVENDER,
  PRESET_MIDNIGHT,
  PRESET_FOREST,
];

export const FOREGROUND_SWATCHES: readonly string[] = [
  '#332F2A', '#253244', '#1E4036', '#3A4424', '#4A3928',
  '#5B3328', '#592B3F', '#3E315E', '#111111', '#F2F4F8', '#E9F3EC', '#FFFFFF',
];

export const BACKGROUND_SWATCHES: readonly string[] = [
  '#F5F2EC', '#E5EAF1', '#E0EDE9', '#E7EBD8', '#EFE4D1',
  '#F4DFD4', '#F1DDE4', '#E7E0F2', '#242A38', '#203D36', '#FFFFFF', '#181A1F',
];

export function getCardColorPreset(id: string | null | undefined): CardColorPreset | undefined {
  if (!id) return undefined;
  return CARD_COLOR_PRESETS.find((p) => p.id === id);
}

export function matchingCardColorPreset(backgroundHex: string, foregroundHex: string): CardColorPreset | undefined {
  const bg = normalizeHex(backgroundHex);
  const fg = normalizeHex(foregroundHex);
  return CARD_COLOR_PRESETS.find(
    (p) => normalizeHex(p.backgroundHex) === bg && normalizeHex(p.foregroundHex) === fg
  );
}

export function parseHex(hex: string): RGBComponents | null {
  const cleaned = hex.trim().replace(/^#/, '');
  if (!/^[0-9a-fA-F]{6}$/.test(cleaned)) return null;
  const value = Number.parseInt(cleaned, 16);
  return {
    r: ((value >> 16) & 0xff) / 255,
    g: ((value >> 8) & 0xff) / 255,
    b: (value & 0xff) / 255,
  };
}

export function hexStringFromRgb(r: number, g: number, b: number): string {
  const toByte = (v: number) => Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16).padStart(2, '0');
  return `#${toByte(r)}${toByte(g)}${toByte(b)}`.toUpperCase();
}

export function normalizeHex(hex: string): string {
  const rgb = parseHex(hex);
  if (!rgb) return '#F5F2EC';
  return hexStringFromRgb(rgb.r, rgb.g, rgb.b);
}

export function hexToRgba(hex: string, alpha: number): string {
  const rgb = parseHex(hex) ?? { r: 0.96, g: 0.95, b: 0.93 };
  const clampedAlpha = Math.max(0, Math.min(1, alpha));
  return `rgba(${Math.round(rgb.r * 255)}, ${Math.round(rgb.g * 255)}, ${Math.round(rgb.b * 255)}, ${clampedAlpha})`;
}

/** WCAG 2.1 relative luminance in sRGB. */
export function relativeLuminance(hex: string): number {
  const rgb = parseHex(hex);
  if (!rgb) return 0.5;
  const linearize = (c: number) => (c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4));
  return 0.2126 * linearize(rgb.r) + 0.7152 * linearize(rgb.g) + 0.0722 * linearize(rgb.b);
}

/** WCAG 2.1 contrast ratio between 1.0 and 21.0. */
export function contrastRatio(foregroundHex: string, backgroundHex: string): number {
  const l1 = relativeLuminance(foregroundHex);
  const l2 = relativeLuminance(backgroundHex);
  const lighter = Math.max(l1, l2);
  const darker = Math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

export function isLowContrast(foregroundHex: string, backgroundHex: string): boolean {
  return contrastRatio(foregroundHex, backgroundHex) < 4.5;
}

export function isDarkColor(hex: string): boolean {
  return relativeLuminance(hex) < 0.28;
}

export function subtleBorderCss(backgroundHex: string, increasedContrast = false): string {
  const isDark = isDarkColor(backgroundHex);
  if (increasedContrast) {
    return isDark ? 'rgba(255, 255, 255, 0.42)' : 'rgba(0, 0, 0, 0.36)';
  }
  return isDark ? 'rgba(255, 255, 255, 0.14)' : 'rgba(0, 0, 0, 0.10)';
}

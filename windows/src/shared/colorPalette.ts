// Curated card color palette & WCAG 2.1 contrast math mirroring Summon/Models/ColorPalette.swift 1:1.

export interface CardColorPreset {
  id: string;
  name: string;
  backgroundHex: string;
  foregroundHex: string;
  darkBackgroundHex?: string;
  darkForegroundHex?: string;
}

export interface RGBComponents {
  r: number;
  g: number;
  b: number;
}

export const PRESET_THEME_DEFAULT: CardColorPreset = {
  id: 'theme_default',
  name: 'Default',
  backgroundHex: '#FFFFFF',
  foregroundHex: '#0E0F12',
  darkBackgroundHex: '#1C1F26',
  darkForegroundHex: '#F4F5F7',
};

export const PRESET_PORCELAIN: CardColorPreset = {
  id: 'porcelain',
  name: 'Porcelain',
  backgroundHex: '#F5F2EC',
  foregroundHex: '#332F2A',
  darkBackgroundHex: '#272522',
  darkForegroundHex: '#F0ECE6',
};
export const PRESET_SLATE: CardColorPreset = {
  id: 'slate',
  name: 'Slate',
  backgroundHex: '#E5EAF1',
  foregroundHex: '#253244',
  darkBackgroundHex: '#212A37',
  darkForegroundHex: '#E7EEF8',
};
export const PRESET_MIST: CardColorPreset = {
  id: 'mist',
  name: 'Mist',
  backgroundHex: '#E0EDE9',
  foregroundHex: '#1E4036',
  darkBackgroundHex: '#1C2F2A',
  darkForegroundHex: '#E3F2EC',
};
export const PRESET_SAGE: CardColorPreset = {
  id: 'sage',
  name: 'Sage',
  backgroundHex: '#E7EBD8',
  foregroundHex: '#3A4424',
  darkBackgroundHex: '#262D1F',
  darkForegroundHex: '#E9EEDB',
};
export const PRESET_SAND: CardColorPreset = {
  id: 'sand',
  name: 'Sand',
  backgroundHex: '#EFE4D1',
  foregroundHex: '#4A3928',
  darkBackgroundHex: '#2F271E',
  darkForegroundHex: '#F3E8D8',
};
export const PRESET_PEACH: CardColorPreset = {
  id: 'peach',
  name: 'Peach',
  backgroundHex: '#F4DFD4',
  foregroundHex: '#5B3328',
  darkBackgroundHex: '#35231E',
  darkForegroundHex: '#F7E6DD',
};
export const PRESET_ROSE: CardColorPreset = {
  id: 'rose',
  name: 'Rose',
  backgroundHex: '#F1DDE4',
  foregroundHex: '#592B3F',
  darkBackgroundHex: '#332029',
  darkForegroundHex: '#F5E2EA',
};
export const PRESET_LAVENDER: CardColorPreset = {
  id: 'lavender',
  name: 'Lavender',
  backgroundHex: '#E7E0F2',
  foregroundHex: '#3E315E',
  darkBackgroundHex: '#282238',
  darkForegroundHex: '#ECE6F8',
};
export const PRESET_MIDNIGHT: CardColorPreset = {
  id: 'midnight',
  name: 'Midnight',
  backgroundHex: '#242A38',
  foregroundHex: '#F2F4F8',
  darkBackgroundHex: '#191E29',
  darkForegroundHex: '#F2F4F8',
};
export const PRESET_FOREST: CardColorPreset = {
  id: 'forest',
  name: 'Forest',
  backgroundHex: '#203D36',
  foregroundHex: '#E9F3EC',
  darkBackgroundHex: '#162C27',
  darkForegroundHex: '#E9F3EC',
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

export const ALL_CARD_COLOR_PRESETS_WITH_DEFAULT: readonly CardColorPreset[] = [
  PRESET_THEME_DEFAULT,
  ...CARD_COLOR_PRESETS,
];

export const FOREGROUND_SWATCHES: readonly string[] = [
  '#0E0F12', '#3A1F2B', '#0B1020', '#14213D', '#12284C', '#1F1E1B',
  '#5B3328', '#592B3F', '#3E315E', '#F4F5F7', '#F3EDE0', '#FFFFFF',
];

export const BACKGROUND_SWATCHES: readonly string[] = [
  '#FFFFFF', '#F5F6F8', '#FBF4EC', '#F1F4F9', '#EAF2FF', '#FAF8F3',
  '#F4DFD4', '#F1DDE4', '#E7E0F2', '#1C1F26', '#262E2B', '#14181F',
];

export const DARK_BACKGROUND_SWATCHES: readonly string[] = [
  '#1C1F26', '#15181F', '#272522', '#212A37', '#1C2F2A', '#262D1F',
  '#2F271E', '#35231E', '#332029', '#282238', '#191E29', '#162C27',
];

/** Derives a calm, legible dark-surface counterpart from any pastel/light hex while preserving hue character. */
export function derivedDarkBackground(fromLightHex: string): string {
  const rgb = parseHex(fromLightHex);
  if (!rgb) return '#23252C';
  const dr = Math.max(0.10, Math.min(0.24, rgb.r * 0.21));
  const dg = Math.max(0.10, Math.min(0.24, rgb.g * 0.21));
  const db = Math.max(0.11, Math.min(0.26, rgb.b * 0.22));
  return hexStringFromRgb(dr, dg, db);
}

/** Resolves a card's active Light or Dark background/foreground hex pair cleanly matching macOS `Card.resolvedColors(for:)`. */
export function resolveCardColors(
  card: {
    backgroundColorHex: string;
    foregroundColorHex: string;
    darkBackgroundColorHex?: string | null;
    darkForegroundColorHex?: string | null;
    colorPresetId?: string | null;
  },
  isDark: boolean,
  themeDefaults?: {
    lightBg: string;
    lightFg: string;
    darkBg: string;
    darkFg: string;
  },
): { backgroundHex: string; foregroundHex: string } {
  if (card.colorPresetId === PRESET_THEME_DEFAULT.id) {
    if (isDark) {
      return {
        backgroundHex: themeDefaults?.darkBg || (PRESET_THEME_DEFAULT.darkBackgroundHex ?? '#1C1F26'),
        foregroundHex: themeDefaults?.darkFg || (PRESET_THEME_DEFAULT.darkForegroundHex ?? '#F4F5F7'),
      };
    }
    return {
      backgroundHex: themeDefaults?.lightBg || PRESET_THEME_DEFAULT.backgroundHex,
      foregroundHex: themeDefaults?.lightFg || PRESET_THEME_DEFAULT.foregroundHex,
    };
  }
  if (!isDark) {
    return {
      backgroundHex: card.backgroundColorHex,
      foregroundHex: card.foregroundColorHex,
    };
  }
  const preset = getCardColorPreset(card.colorPresetId) ?? matchingCardColorPreset(card.backgroundColorHex, card.foregroundColorHex);
  if (card.darkBackgroundColorHex || card.darkForegroundColorHex) {
    const bg = card.darkBackgroundColorHex ?? preset?.darkBackgroundHex ?? derivedDarkBackground(card.backgroundColorHex);
    const fg = card.darkForegroundColorHex ?? preset?.darkForegroundHex ?? (isDarkColor(bg) ? '#ECEEF4' : '#1D1D1F');
    return { backgroundHex: bg, foregroundHex: fg };
  }
  if (preset && preset.darkBackgroundHex && preset.darkForegroundHex) {
    return { backgroundHex: preset.darkBackgroundHex, foregroundHex: preset.darkForegroundHex };
  }
  if (isDarkColor(card.backgroundColorHex)) {
    return { backgroundHex: card.backgroundColorHex, foregroundHex: card.foregroundColorHex };
  }
  return {
    backgroundHex: derivedDarkBackground(card.backgroundColorHex),
    foregroundHex: '#ECEEF4',
  };
}

export function getCardColorPreset(id: string | null | undefined): CardColorPreset | undefined {
  if (!id) return undefined;
  if (id === PRESET_THEME_DEFAULT.id) return PRESET_THEME_DEFAULT;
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

/**
 * Picks the mathematically higher-contrast ink (`#0E0F12` vs `#FFFFFF`) for filled badges,
 * Macro step circles, and checkboxes on top of `backgroundHex`. Mirrors macOS `ColorPalette.contrastingInkHex`.
 */
export function contrastingInkHex(backgroundHex: string): string {
  const darkContrast = contrastRatio('#0E0F12', backgroundHex);
  const lightContrast = contrastRatio('#FFFFFF', backgroundHex);
  return darkContrast > lightContrast ? '#0E0F12' : '#FFFFFF';
}

export function subtleBorderCss(backgroundHex: string, increasedContrast = false): string {
  const isDark = isDarkColor(backgroundHex);
  if (increasedContrast) {
    return isDark ? 'rgba(255, 255, 255, 0.42)' : 'rgba(0, 0, 0, 0.36)';
  }
  return isDark ? 'rgba(255, 255, 255, 0.14)' : 'rgba(0, 0, 0, 0.10)';
}

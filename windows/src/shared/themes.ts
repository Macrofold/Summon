// All 18 dual-mode Light/Dark themes & Terminal ANSI palettes mirroring Summon/Models/AppTheme.swift
// and Summon/Engine/TerminalSessionManager.swift verbatim.

import {
  CardColorPreset,
  PRESET_MIDNIGHT,
  PRESET_MIST,
  PRESET_PORCELAIN,
  PRESET_SLATE,
  hexToRgba,
  normalizeHex,
  relativeLuminance,
} from './colorPalette';
import {
  BackdropBlurStyle,
  CustomTheme,
  DEFAULT_BACKDROP_TINT_DARK,
  DEFAULT_BACKDROP_TINT_LIGHT,
  SurfaceEffectPreference,
  ThemeFontStyle,
  ThemeMaterialStyle,
  ThemeOverrides,
} from './types';

export type ThemeCategory = 'All' | 'Editorial' | 'Classics' | 'Nature' | 'Expressive';
export const THEME_CATEGORIES: readonly ThemeCategory[] = [
  'All',
  'Editorial',
  'Classics',
  'Nature',
  'Expressive',
];

export type ColorSchemeMode = 'light' | 'dark';

export interface ThemeStyleTraits {
  titleFont: ThemeFontStyle;
  bodyFont: ThemeFontStyle;
  materialStyle: ThemeMaterialStyle;
  panelCornerRadius: number;
  cardCornerRadius: number;
  controlCornerRadius: number;
  borderWidth: number;
  prefersGlassChrome: boolean;
}

export interface ThemeModePalette {
  backdropScrimHex: string;
  backdropOpacity: number;
  backdropOpaqueHex: string;
  panelSurfaceHex: string;
  panelHeaderHex: string;
  inputBackgroundHex: string;
  subtleFillHex: string;
  borderHex: string;
  strongBorderHex: string;
  textPrimaryHex: string;
  textSecondaryHex: string;
  textTertiaryHex: string;
  accentHex: string;
  accentTextHex: string;
  glassTintHex: string;
  gridDotHex: string;
  glowHex: string | null;
  shadowOpacity: number;
}

export interface AppTheme {
  id: string;
  name: string;
  tagline: string;
  category: Exclude<ThemeCategory, 'All'>;
  traits: ThemeStyleTraits;
  light: ThemeModePalette;
  dark: ThemeModePalette;
  cardPresets: readonly CardColorPreset[];
}

export interface ResolvedTheme {
  theme: AppTheme;
  colorScheme: ColorSchemeMode;
  surfaceOverride: SurfaceEffectPreference;
  effectiveMaterialStyle: ThemeMaterialStyle;
  palette: ThemeModePalette;
  isDark: boolean;
}

export const DEFAULT_THEME_ID = 'studio';

export const FONT_FAMILY_MAP: Record<ThemeFontStyle, string> = {
  system: "'Segoe UI Variable', 'Segoe UI', system-ui, -apple-system, sans-serif",
  serif: "Georgia, 'Cambria', 'Times New Roman', serif",
  rounded: "'Segoe UI Variable Display', 'Segoe UI', 'Nunito', system-ui, sans-serif",
  monospaced: "'Cascadia Mono', 'Consolas', 'Courier New', monospace",
};

export interface StyleHoverMeta {
  displayName: string;
  shortDescription: string;
  detailedDescription: string;
  lucideIcon: string;
  tags: readonly string[];
}

export const BACKDROP_BLUR_META: Record<BackdropBlurStyle, StyleHoverMeta> = {
  none: {
    displayName: 'None',
    shortDescription: 'Crisp unblurred desktop with tint only',
    detailedDescription: 'Leaves desktop windows razor-sharp behind your cards, applying only your Light or Dark tint slider.',
    lucideIcon: 'Eye',
    tags: ['0 px Blur', 'Sharp Desktop', 'Zero GPU Blur'],
  },
  clearFrost: {
    displayName: 'Clear Frost',
    shortDescription: 'Pure tint-free optical frosted glass blur',
    detailedDescription: 'Balanced, neutral optical glass blur that melts background text cleanly without shifting desktop colors.',
    lucideIcon: 'Layers',
    tags: ['Balanced Blur', 'True Color', 'Crisp Glass'],
  },
  appleVibrancy: {
    displayName: 'Vibrant Glass',
    shortDescription: 'Vivid color-boosted luminous glass blur',
    detailedDescription: 'Boosts underlying wallpaper and window color saturation with a luminous glass sheen that pops through the tint veil.',
    lucideIcon: 'WandSparkles',
    tags: ['2× Color Boost', 'Luminous Sheen', 'Rich Vibrancy'],
  },
  softMist: {
    displayName: 'Soft Mist',
    shortDescription: 'Light 5 px soft-focus atmospheric veil',
    detailedDescription: 'Delicate, low-radius soft focus with an airy atmospheric haze—calms visual clutter while keeping window structure recognizable.',
    lucideIcon: 'Sparkles',
    tags: ['Light Soft-Focus', 'Airy Haze', 'Fastest Blur'],
  },
  cinemaBokeh: {
    displayName: 'Cinema Bokeh',
    shortDescription: 'Deep 35 px painterly blur with subtle vignette',
    detailedDescription: 'Wide, deep painterly blur with a gentle edge vignette that melts entire desktop windows into calm abstract color pools.',
    lucideIcon: 'Camera',
    tags: ['Deep Melt', 'Lens Vignette', 'Max Separation'],
  },
  etchedGlass: {
    displayName: 'Etched Glass',
    shortDescription: 'Matte sandblasted frost with tactile micro-grain',
    detailedDescription: 'Architectural matte sandblasted glass layered with crisp micro-etch grain and muted color saturation.',
    lucideIcon: 'Box',
    tags: ['Sandblasted Grain', 'Matte Frost', 'Architectural'],
  },
};

export const MATERIAL_STYLE_LABELS: Record<ThemeMaterialStyle, string> = {
  clearGlass: 'Clear Glass',
  frostedGlass: 'Frosted Glass',
  luminousGlass: 'Smoked Glass',
  tactilePaper: 'Tactile Paper',
  industrialMatte: 'Machined Matte',
  prismGlass: 'Prism Glass',
  crtPhosphor: 'CRT Phosphor',
};

export const MATERIAL_STYLE_META: Record<ThemeMaterialStyle, StyleHoverMeta> = {
  clearGlass: {
    displayName: 'Clear Glass',
    shortDescription: 'Ultra-translucent live glass + bright crystal rim',
    detailedDescription: 'Ultra-translucent live frosted blur over your desktop with crystal specular top rims and light color glaze.',
    lucideIcon: 'Sparkles',
    tags: ['Live Blur', 'Ultra-Translucent', 'Specular Rim'],
  },
  frostedGlass: {
    displayName: 'Frosted Glass',
    shortDescription: 'Balanced frosted vibrancy + overhead sheen',
    detailedDescription: 'Balanced frosted glass vibrancy with overhead sheen, soft dual shadows, and effortless readability.',
    lucideIcon: 'Layers',
    tags: ['Live Blur', 'Glass Sheen', 'Crisp Contrast'],
  },
  luminousGlass: {
    displayName: 'Smoked Glass',
    shortDescription: 'Deep smoked glass + directional accent rim',
    detailedDescription: 'Deep smoked translucent glass with directional accent rim highlights and subtle atmospheric glow.',
    lucideIcon: 'MoonStar',
    tags: ['Smoked Blur', 'Directional Rim', 'Soft Glow'],
  },
  tactilePaper: {
    displayName: 'Tactile Paper',
    shortDescription: 'Warm matte cotton grain + hairline ink border',
    detailedDescription: 'Matte archival cotton-paper grain with quiet deckled hairline borders and warm tactile elevation.',
    lucideIcon: 'FileText',
    tags: ['Paper Grain', 'Matte', 'Hairline Ink'],
  },
  industrialMatte: {
    displayName: 'Machined Matte',
    shortDescription: 'Anodized matte chassis + machined bevels',
    detailedDescription: 'Anodized precision matte chassis inspired by Dieter Rams with machined top/bottom inner bevels.',
    lucideIcon: 'Box',
    tags: ['Machined Bevel', 'Matte', 'Architectural'],
  },
  prismGlass: {
    displayName: 'Prism Glass',
    shortDescription: 'Smoked glass + iridescent neon gradient rim',
    detailedDescription: 'Smoked translucent glass framed by an iridescent magenta-to-cyan gradient rim and neon ambient bloom.',
    lucideIcon: 'Palette',
    tags: ['Iridescent Rim', 'Smoked Blur', 'Neon Bloom'],
  },
  crtPhosphor: {
    displayName: 'CRT Phosphor',
    shortDescription: 'Micro-scanlines + phosphor edge luminescence',
    detailedDescription: 'Tactile hardware instrument surface with subtle horizontal micro-scanlines and phosphor edge luminescence.',
    lucideIcon: 'Terminal',
    tags: ['Scanlines', 'Phosphor Glow', 'Instrument'],
  },
};

export const ALL_MATERIAL_STYLES: readonly ThemeMaterialStyle[] = [
  'clearGlass',
  'frostedGlass',
  'luminousGlass',
  'prismGlass',
  'tactilePaper',
  'industrialMatte',
  'crtPhosphor',
];

export const ALL_BACKDROP_BLUR_STYLES: readonly BackdropBlurStyle[] = [
  'none',
  'clearFrost',
  'appleVibrancy',
  'softMist',
  'cinemaBokeh',
  'etchedGlass',
];

export interface BlurFilterCssSpec {
  blurPx: number;
  saturate: number;
  hasEtchedGrain: boolean;
  mistHazeOpacity: number;
  vibrancySheenOpacity: number;
  etchedMatteLiftOpacity: number;
  cinemaVignetteOpacity: number;
}

/**
 * Maps Summon's 6 `BackdropBlurStyle` presets + `intensity` (`0..1`) into concrete GPU filter parameters,
 * matching macOS `BackdropBlurOpticalSpec` 1:1 so every preset is visually distinct across Light & Dark modes.
 */
export function resolveBackdropBlurFilterSpec(
  style: BackdropBlurStyle,
  intensity: number,
  reduceTransparency: boolean,
  isDark = true
): BlurFilterCssSpec {
  const clamped = Math.max(0, Math.min(1, Number.isFinite(intensity) ? intensity : 0.5));
  if (reduceTransparency || style === 'none' || clamped < 0.01) {
    return {
      blurPx: 0,
      saturate: 1,
      hasEtchedGrain: false,
      mistHazeOpacity: 0,
      vibrancySheenOpacity: 0,
      etchedMatteLiftOpacity: 0,
      cinemaVignetteOpacity: 0,
    };
  }
  switch (style) {
    case 'softMist':
      return {
        blurPx: Math.round((1.5 + 7.5 * clamped) * 10) / 10,
        saturate: Math.round((0.88 - 0.14 * clamped) * 100) / 100,
        hasEtchedGrain: false,
        mistHazeOpacity: (isDark ? 0.08 : 0.14) * clamped,
        vibrancySheenOpacity: 0,
        etchedMatteLiftOpacity: 0,
        cinemaVignetteOpacity: 0,
      };
    case 'clearFrost':
      return {
        blurPx: Math.round((4 + 20 * clamped) * 10) / 10,
        saturate: 1.04,
        hasEtchedGrain: false,
        mistHazeOpacity: 0,
        vibrancySheenOpacity: 0,
        etchedMatteLiftOpacity: 0,
        cinemaVignetteOpacity: 0,
      };
    case 'appleVibrancy':
      return {
        blurPx: Math.round((6 + 24 * clamped) * 10) / 10,
        saturate: Math.round((1.45 + 0.95 * clamped) * 100) / 100,
        hasEtchedGrain: false,
        mistHazeOpacity: 0,
        vibrancySheenOpacity: (isDark ? 0.075 : 0.105) * clamped,
        etchedMatteLiftOpacity: 0,
        cinemaVignetteOpacity: 0,
      };
    case 'etchedGlass':
      return {
        blurPx: Math.round((5 + 21 * clamped) * 10) / 10,
        saturate: 0.88,
        hasEtchedGrain: true,
        mistHazeOpacity: 0,
        vibrancySheenOpacity: 0,
        etchedMatteLiftOpacity: (isDark ? 0.055 : 0.105) * clamped,
        cinemaVignetteOpacity: 0,
      };
    case 'cinemaBokeh':
      return {
        blurPx: Math.round((14 + 42 * clamped) * 10) / 10,
        saturate: Math.round((1.22 + 0.28 * clamped) * 100) / 100,
        hasEtchedGrain: false,
        mistHazeOpacity: 0,
        vibrancySheenOpacity: 0,
        etchedMatteLiftOpacity: 0,
        cinemaVignetteOpacity: (isDark ? 0.24 : 0.14) * clamped,
      };
  }
}

// Exact Tokyo Night / One Dark Pro 16-color Terminal ANSI palettes matching TerminalSessionManager.swift
export interface TerminalAnsiPalette {
  background: string;
  foreground: string;
  cursor: string;
  cursorAccent: string;
  selectionBackground: string;
  black: string;
  red: string;
  green: string;
  yellow: string;
  blue: string;
  magenta: string;
  cyan: string;
  white: string;
  brightBlack: string;
  brightRed: string;
  brightGreen: string;
  brightYellow: string;
  brightBlue: string;
  brightMagenta: string;
  brightCyan: string;
  brightWhite: string;
}

export const TERMINAL_ANSI_DARK: TerminalAnsiPalette = {
  background: '#161821',
  foreground: '#E0E8F7',
  cursor: '#7AA3F7',
  cursorAccent: '#161821',
  selectionBackground: 'rgba(122, 162, 247, 0.32)',
  black: '#24283B',
  red: '#F7768E',
  green: '#9ECE6A',
  yellow: '#E0AF68',
  blue: '#7AA2F7',
  magenta: '#BB9AF7',
  cyan: '#7DCFFF',
  white: '#C0CAF5',
  brightBlack: '#565F89',
  brightRed: '#FF899D',
  brightGreen: '#B9F27C',
  brightYellow: '#FFC777',
  brightBlue: '#89B4FA',
  brightMagenta: '#D0B3FF',
  brightCyan: '#9AE6FF',
  brightWhite: '#ECF0FF',
};

export const TERMINAL_ANSI_LIGHT: TerminalAnsiPalette = {
  background: '#F7F7FA',
  foreground: '#1C2129',
  cursor: '#2E59B8',
  cursorAccent: '#F7F7FA',
  selectionBackground: 'rgba(46, 89, 184, 0.22)',
  black: '#24292F',
  red: '#CF222E',
  green: '#116329',
  yellow: '#9A6700',
  blue: '#0969DA',
  magenta: '#8250DF',
  cyan: '#1B7C83',
  white: '#57606A',
  brightBlack: '#6E7781',
  brightRed: '#E5534B',
  brightGreen: '#2DA44E',
  brightYellow: '#BF8700',
  brightBlue: '#218BFF',
  brightMagenta: '#A475F9',
  brightCyan: '#3192AA',
  brightWhite: '#24292F',
};

// MARK: - Curated Catalog of 18 Dual-Mode Themes

export const THEME_STUDIO: AppTheme = {
  id: 'studio',
  name: 'Studio',
  tagline: 'Restrained glass & quiet monochrome clarity',
  category: 'Editorial',
  traits: {
    titleFont: 'system', bodyFont: 'system', materialStyle: 'frostedGlass',
    panelCornerRadius: 18, cardCornerRadius: 16, controlCornerRadius: 10,
    borderWidth: 1, prefersGlassChrome: true,
  },
  light: {
    backdropScrimHex: '#0B0D12', backdropOpacity: 0.20, backdropOpaqueHex: '#E8EAEF',
    panelSurfaceHex: '#FAFAFB', panelHeaderHex: '#F2F3F6', inputBackgroundHex: '#FFFFFF',
    subtleFillHex: '#ECEEF2', borderHex: '#DCDFE6', strongBorderHex: '#6B7280',
    textPrimaryHex: '#14161A', textSecondaryHex: '#555B66', textTertiaryHex: '#7A818E',
    accentHex: '#0B7E60', accentTextHex: '#FFFFFF',
    glassTintHex: '#FFFFFF', gridDotHex: '#1F242D', glowHex: null, shadowOpacity: 0.16,
  },
  dark: {
    backdropScrimHex: '#050608', backdropOpacity: 0.42, backdropOpaqueHex: '#101216',
    panelSurfaceHex: '#17181C', panelHeaderHex: '#1F2127', inputBackgroundHex: '#111216',
    subtleFillHex: '#252830', borderHex: '#2F333E', strongBorderHex: '#8B93A3',
    textPrimaryHex: '#F3F4F6', textSecondaryHex: '#A4ABB8', textTertiaryHex: '#777F8D',
    accentHex: '#20B890', accentTextHex: '#0A1713',
    glassTintHex: '#1E2028', gridDotHex: '#E5E7EB', glowHex: null, shadowOpacity: 0.44,
  },
  cardPresets: [PRESET_PORCELAIN, PRESET_SLATE, PRESET_MIST, PRESET_MIDNIGHT],
};

export const THEME_BRAUN_SWISS: AppTheme = {
  id: 'braun-swiss',
  name: 'Braun Swiss',
  tagline: 'Dieter Rams precision grid & signal orange',
  category: 'Editorial',
  traits: {
    titleFont: 'system', bodyFont: 'system', materialStyle: 'industrialMatte',
    panelCornerRadius: 9, cardCornerRadius: 8, controlCornerRadius: 6,
    borderWidth: 1, prefersGlassChrome: false,
  },
  light: {
    backdropScrimHex: '#1A1917', backdropOpacity: 0.22, backdropOpaqueHex: '#E5E3DD',
    panelSurfaceHex: '#F7F6F3', panelHeaderHex: '#ECEAE4', inputBackgroundHex: '#FFFFFF',
    subtleFillHex: '#E8E6DF', borderHex: '#D4D1C8', strongBorderHex: '#4D4B45',
    textPrimaryHex: '#181816', textSecondaryHex: '#57554F', textTertiaryHex: '#7C7971',
    accentHex: '#C64514', accentTextHex: '#FFFFFF',
    glassTintHex: '#F3F1EC', gridDotHex: '#2E2C28', glowHex: null, shadowOpacity: 0.14,
  },
  dark: {
    backdropScrimHex: '#080807', backdropOpacity: 0.46, backdropOpaqueHex: '#121210',
    panelSurfaceHex: '#181816', panelHeaderHex: '#22211E', inputBackgroundHex: '#121210',
    subtleFillHex: '#2B2A26', borderHex: '#383631', strongBorderHex: '#9A968C',
    textPrimaryHex: '#EFECE6', textSecondaryHex: '#ABA69B', textTertiaryHex: '#807C73',
    accentHex: '#F06A35', accentTextHex: '#1A0D06',
    glassTintHex: '#242320', gridDotHex: '#DFDBD2', glowHex: null, shadowOpacity: 0.48,
  },
  cardPresets: [
    { id: 'braun-paper', name: 'Archival', backgroundHex: '#F7F6F3', foregroundHex: '#181816' },
    { id: 'braun-stone', name: 'Limestone', backgroundHex: '#E7E4DC', foregroundHex: '#2B2925' },
    { id: 'braun-chassis', name: 'Chassis', backgroundHex: '#232220', foregroundHex: '#EFECE6' },
    { id: 'braun-signal', name: 'Signal', backgroundHex: '#FDECE4', foregroundHex: '#7C2D12' },
  ],
};

export const THEME_KYOTO_WASHI: AppTheme = {
  id: 'kyoto-washi',
  name: 'Kyoto Washi',
  tagline: 'Warm cotton paper, serif headings & hanko ink',
  category: 'Editorial',
  traits: {
    titleFont: 'serif', bodyFont: 'system', materialStyle: 'tactilePaper',
    panelCornerRadius: 14, cardCornerRadius: 12, controlCornerRadius: 8,
    borderWidth: 1, prefersGlassChrome: false,
  },
  light: {
    backdropScrimHex: '#211C17', backdropOpacity: 0.22, backdropOpaqueHex: '#EAE3D7',
    panelSurfaceHex: '#F8F4EC', panelHeaderHex: '#EFE8DC', inputBackgroundHex: '#FCF9F3',
    subtleFillHex: '#EAE2D3', borderHex: '#DDD3C2', strongBorderHex: '#6A5D4B',
    textPrimaryHex: '#26201A', textSecondaryHex: '#62574A', textTertiaryHex: '#877A6B',
    accentHex: '#B84030', accentTextHex: '#FFFFFF',
    glassTintHex: '#F6F0E4', gridDotHex: '#4D4135', glowHex: null, shadowOpacity: 0.14,
  },
  dark: {
    backdropScrimHex: '#0C0A08', backdropOpacity: 0.48, backdropOpaqueHex: '#151310',
    panelSurfaceHex: '#1C1917', panelHeaderHex: '#25211E', inputBackgroundHex: '#151311',
    subtleFillHex: '#2E2925', borderHex: '#3D3630', strongBorderHex: '#A69888',
    textPrimaryHex: '#F2EAE0', textSecondaryHex: '#B5A898', textTertiaryHex: '#8A7D6E',
    accentHex: '#E06855', accentTextHex: '#1F0C09',
    glassTintHex: '#28231F', gridDotHex: '#E6DDD0', glowHex: null, shadowOpacity: 0.46,
  },
  cardPresets: [
    { id: 'washi-cream', name: 'Washi', backgroundHex: '#F7F1E4', foregroundHex: '#2E251D' },
    { id: 'washi-matcha', name: 'Matcha', backgroundHex: '#E5ECDC', foregroundHex: '#2F3D24' },
    { id: 'washi-sakura', name: 'Sakura', backgroundHex: '#F5E5E3', foregroundHex: '#5C2A27' },
    { id: 'washi-sumi', name: 'Sumi Ink', backgroundHex: '#221F1D', foregroundHex: '#F2EAE0' },
  ],
};

export const THEME_ALABASTER_MONOGRAPH: AppTheme = {
  id: 'alabaster-monograph',
  name: 'Monograph',
  tagline: 'Editorial ivory & obsidian gallery monochrome',
  category: 'Editorial',
  traits: {
    titleFont: 'serif', bodyFont: 'system', materialStyle: 'tactilePaper',
    panelCornerRadius: 12, cardCornerRadius: 10, controlCornerRadius: 7,
    borderWidth: 1, prefersGlassChrome: false,
  },
  light: {
    backdropScrimHex: '#0A0A0B', backdropOpacity: 0.18, backdropOpaqueHex: '#EBEAE6',
    panelSurfaceHex: '#FAF9F7', panelHeaderHex: '#F2F0EC', inputBackgroundHex: '#FFFFFF',
    subtleFillHex: '#ECEAE5', borderHex: '#DAD7D0', strongBorderHex: '#3F3F46',
    textPrimaryHex: '#121214', textSecondaryHex: '#525258', textTertiaryHex: '#7A7A82',
    accentHex: '#242529', accentTextHex: '#FAFAFA',
    glassTintHex: '#FAF9F7', gridDotHex: '#27272A', glowHex: null, shadowOpacity: 0.13,
  },
  dark: {
    backdropScrimHex: '#000000', backdropOpacity: 0.50, backdropOpaqueHex: '#0C0C0E',
    panelSurfaceHex: '#121315', panelHeaderHex: '#1A1B1E', inputBackgroundHex: '#0C0D0F',
    subtleFillHex: '#222429', borderHex: '#2F3138', strongBorderHex: '#9EA1AA',
    textPrimaryHex: '#F5F5F4', textSecondaryHex: '#A3A3A8', textTertiaryHex: '#75757C',
    accentHex: '#E7E5E4', accentTextHex: '#121315',
    glassTintHex: '#1B1C20', gridDotHex: '#E4E4E7', glowHex: null, shadowOpacity: 0.50,
  },
  cardPresets: [
    { id: 'mono-ivory', name: 'Ivory', backgroundHex: '#FAF9F5', foregroundHex: '#18181B' },
    { id: 'mono-pebble', name: 'Pebble', backgroundHex: '#EAE9E5', foregroundHex: '#27272A' },
    { id: 'mono-graphite', name: 'Graphite', backgroundHex: '#27272A', foregroundHex: '#F4F4F5' },
    { id: 'mono-obsidian', name: 'Obsidian', backgroundHex: '#141417', foregroundHex: '#FAFAF9' },
  ],
};

export const THEME_CATPPUCCIN: AppTheme = {
  id: 'catppuccin',
  name: 'Catppuccin',
  tagline: 'Soothing Latte & Mocha pastels with mauve accents',
  category: 'Classics',
  traits: {
    titleFont: 'rounded', bodyFont: 'system', materialStyle: 'frostedGlass',
    panelCornerRadius: 18, cardCornerRadius: 16, controlCornerRadius: 10,
    borderWidth: 1, prefersGlassChrome: true,
  },
  light: {
    backdropScrimHex: '#1E1E2E', backdropOpacity: 0.22, backdropOpaqueHex: '#DCE0E8',
    panelSurfaceHex: '#EFF1F5', panelHeaderHex: '#E6E9EF', inputBackgroundHex: '#F8F9FC',
    subtleFillHex: '#DCE0E8', borderHex: '#CCD0DA', strongBorderHex: '#6C6F85',
    textPrimaryHex: '#4C4F69', textSecondaryHex: '#5C5F77', textTertiaryHex: '#7C7F93',
    accentHex: '#8839EF', accentTextHex: '#FFFFFF',
    glassTintHex: '#EFF1F5', gridDotHex: '#6C6F85', glowHex: null, shadowOpacity: 0.16,
  },
  dark: {
    backdropScrimHex: '#11111B', backdropOpacity: 0.46, backdropOpaqueHex: '#11111B',
    panelSurfaceHex: '#1E1E2E', panelHeaderHex: '#181825', inputBackgroundHex: '#141420',
    subtleFillHex: '#313244', borderHex: '#45475A', strongBorderHex: '#9399B2',
    textPrimaryHex: '#CDD6F4', textSecondaryHex: '#BAC2DE', textTertiaryHex: '#9399B2',
    accentHex: '#CBA6F7', accentTextHex: '#1E1E2E',
    glassTintHex: '#242438', gridDotHex: '#BAC2DE', glowHex: '#CBA6F7', shadowOpacity: 0.46,
  },
  cardPresets: [
    { id: 'ctp-latte', name: 'Latte', backgroundHex: '#EFF1F5', foregroundHex: '#4C4F69' },
    { id: 'ctp-mocha', name: 'Mocha', backgroundHex: '#1E1E2E', foregroundHex: '#CDD6F4' },
    { id: 'ctp-flamingo', name: 'Flamingo', backgroundHex: '#F5E0DC', foregroundHex: '#572B36' },
    { id: 'ctp-sky', name: 'Sapphire', backgroundHex: '#DCEAF7', foregroundHex: '#1E3A5F' },
  ],
};

export const THEME_ROSE_PINE: AppTheme = {
  id: 'rose-pine',
  name: 'Rosé Pine',
  tagline: 'Dreamy Dawn & twilight pine-forest warmth',
  category: 'Classics',
  traits: {
    titleFont: 'rounded', bodyFont: 'system', materialStyle: 'luminousGlass',
    panelCornerRadius: 17, cardCornerRadius: 15, controlCornerRadius: 10,
    borderWidth: 1, prefersGlassChrome: true,
  },
  light: {
    backdropScrimHex: '#26233A', backdropOpacity: 0.22, backdropOpaqueHex: '#F2E9E1',
    panelSurfaceHex: '#FAF4ED', panelHeaderHex: '#F2E9E1', inputBackgroundHex: '#FFFAF3',
    subtleFillHex: '#ECE2D8', borderHex: '#DFDAD9', strongBorderHex: '#6E6A86',
    textPrimaryHex: '#575279', textSecondaryHex: '#6E6A86', textTertiaryHex: '#87829E',
    accentHex: '#286983', accentTextHex: '#FFFFFF',
    glassTintHex: '#FAF4ED', gridDotHex: '#797593', glowHex: null, shadowOpacity: 0.15,
  },
  dark: {
    backdropScrimHex: '#100E18', backdropOpacity: 0.48, backdropOpaqueHex: '#14121E',
    panelSurfaceHex: '#191724', panelHeaderHex: '#1F1D2E', inputBackgroundHex: '#14121E',
    subtleFillHex: '#26233A', borderHex: '#393552', strongBorderHex: '#908CAA',
    textPrimaryHex: '#E0DEF4', textSecondaryHex: '#B5B1CD', textTertiaryHex: '#8E8AA6',
    accentHex: '#EBBCBA', accentTextHex: '#191724',
    glassTintHex: '#232136', gridDotHex: '#C4A7E7', glowHex: '#EBBCBA', shadowOpacity: 0.46,
  },
  cardPresets: [
    { id: 'rp-dawn', name: 'Dawn', backgroundHex: '#FAF4ED', foregroundHex: '#575279' },
    { id: 'rp-twilight', name: 'Twilight', backgroundHex: '#1F1D2E', foregroundHex: '#E0DEF4' },
    { id: 'rp-foam', name: 'Foam', backgroundHex: '#E1EFEF', foregroundHex: '#234959' },
    { id: 'rp-iris', name: 'Iris', backgroundHex: '#EFE9F8', foregroundHex: '#49376B' },
  ],
};

export const THEME_NORD: AppTheme = {
  id: 'nord',
  name: 'Nord',
  tagline: 'Crisp arctic Snow Storm & Polar Night frost',
  category: 'Classics',
  traits: {
    titleFont: 'system', bodyFont: 'system', materialStyle: 'frostedGlass',
    panelCornerRadius: 14, cardCornerRadius: 10, controlCornerRadius: 8,
    borderWidth: 1, prefersGlassChrome: true,
  },
  light: {
    backdropScrimHex: '#2E3440', backdropOpacity: 0.22, backdropOpaqueHex: '#D8DEE9',
    panelSurfaceHex: '#ECEFF4', panelHeaderHex: '#E5E9F0', inputBackgroundHex: '#F7F9FC',
    subtleFillHex: '#D8DEE9', borderHex: '#C7D0DF', strongBorderHex: '#4C566A',
    textPrimaryHex: '#2E3440', textSecondaryHex: '#4C566A', textTertiaryHex: '#6B768B',
    accentHex: '#3B6B94', accentTextHex: '#FFFFFF',
    glassTintHex: '#ECEFF4', gridDotHex: '#4C566A', glowHex: null, shadowOpacity: 0.15,
  },
  dark: {
    backdropScrimHex: '#191D24', backdropOpacity: 0.46, backdropOpaqueHex: '#20252E',
    panelSurfaceHex: '#2E3440', panelHeaderHex: '#272C36', inputBackgroundHex: '#242933',
    subtleFillHex: '#3B4252', borderHex: '#4C566A', strongBorderHex: '#A3B1C6',
    textPrimaryHex: '#ECEFF4', textSecondaryHex: '#D8DEE9', textTertiaryHex: '#9BA7BC',
    accentHex: '#88C0D0', accentTextHex: '#1E252D',
    glassTintHex: '#323947', gridDotHex: '#88C0D0', glowHex: null, shadowOpacity: 0.44,
  },
  cardPresets: [
    { id: 'nord-snow', name: 'Snow', backgroundHex: '#ECEFF4', foregroundHex: '#2E3440' },
    { id: 'nord-polar', name: 'Polar', backgroundHex: '#2E3440', foregroundHex: '#ECEFF4' },
    { id: 'nord-frost', name: 'Frost', backgroundHex: '#DCEBF0', foregroundHex: '#264653' },
    { id: 'nord-aurora', name: 'Aurora', backgroundHex: '#E4ECDF', foregroundHex: '#364A2B' },
  ],
};

export const THEME_TOKYO_NIGHT: AppTheme = {
  id: 'tokyo-night',
  name: 'Tokyo Night',
  tagline: 'Electric twilight indigo & luminous sky highlights',
  category: 'Classics',
  traits: {
    titleFont: 'system', bodyFont: 'system', materialStyle: 'luminousGlass',
    panelCornerRadius: 16, cardCornerRadius: 14, controlCornerRadius: 9,
    borderWidth: 1, prefersGlassChrome: true,
  },
  light: {
    backdropScrimHex: '#1A1B26', backdropOpacity: 0.24, backdropOpaqueHex: '#D5D6DB',
    panelSurfaceHex: '#E9EAEF', panelHeaderHex: '#DFE0E8', inputBackgroundHex: '#F5F6FA',
    subtleFillHex: '#D6D8E3', borderHex: '#C2C6D6', strongBorderHex: '#4C5680',
    textPrimaryHex: '#263259', textSecondaryHex: '#4D587E', textTertiaryHex: '#6B769B',
    accentHex: '#2E59B8', accentTextHex: '#FFFFFF',
    glassTintHex: '#E6E8F0', gridDotHex: '#3760BF', glowHex: null, shadowOpacity: 0.16,
  },
  dark: {
    backdropScrimHex: '#0D0E16', backdropOpacity: 0.50, backdropOpaqueHex: '#11121B',
    panelSurfaceHex: '#1A1B26', panelHeaderHex: '#16161E', inputBackgroundHex: '#13141D',
    subtleFillHex: '#24283B', borderHex: '#343B58', strongBorderHex: '#8996C8',
    textPrimaryHex: '#C0CAF5', textSecondaryHex: '#9AA5CE', textTertiaryHex: '#737AA2',
    accentHex: '#7AA2F7', accentTextHex: '#131726',
    glassTintHex: '#1F2335', gridDotHex: '#7AA2F7', glowHex: '#7AA2F7', shadowOpacity: 0.50,
  },
  cardPresets: [
    { id: 'tn-night', name: 'Night', backgroundHex: '#1F2335', foregroundHex: '#C0CAF5' },
    { id: 'tn-storm', name: 'Storm', backgroundHex: '#292E42', foregroundHex: '#DDE4FF' },
    { id: 'tn-day', name: 'Daylight', backgroundHex: '#E6E8F0', foregroundHex: '#263259' },
    { id: 'tn-cyan', name: 'Neon Sky', backgroundHex: '#DCF1FA', foregroundHex: '#16425B' },
  ],
};

export const THEME_KANAGAWA: AppTheme = {
  id: 'kanagawa',
  name: 'Kanagawa',
  tagline: 'Hokusai woodblock ink, lotus parchment & wave blue',
  category: 'Classics',
  traits: {
    titleFont: 'serif', bodyFont: 'system', materialStyle: 'tactilePaper',
    panelCornerRadius: 14, cardCornerRadius: 12, controlCornerRadius: 8,
    borderWidth: 1, prefersGlassChrome: false,
  },
  light: {
    backdropScrimHex: '#1F1F28', backdropOpacity: 0.24, backdropOpaqueHex: '#E5DFC5',
    panelSurfaceHex: '#F4EED2', panelHeaderHex: '#EAE2C0', inputBackgroundHex: '#FAF6E4',
    subtleFillHex: '#E5DDB8', borderHex: '#D4CA9E', strongBorderHex: '#545464',
    textPrimaryHex: '#363646', textSecondaryHex: '#59596B', textTertiaryHex: '#7A7889',
    accentHex: '#4D699B', accentTextHex: '#FFFFFF',
    glassTintHex: '#F2ECBC', gridDotHex: '#545464', glowHex: null, shadowOpacity: 0.16,
  },
  dark: {
    backdropScrimHex: '#121218', backdropOpacity: 0.48, backdropOpaqueHex: '#16161D',
    panelSurfaceHex: '#1F1F28', panelHeaderHex: '#181820', inputBackgroundHex: '#16161D',
    subtleFillHex: '#2A2A37', borderHex: '#3D3D50', strongBorderHex: '#9A9AB0',
    textPrimaryHex: '#DCD7BA', textSecondaryHex: '#B5B096', textTertiaryHex: '#8A8673',
    accentHex: '#7E9CD8', accentTextHex: '#141824',
    glassTintHex: '#252532', gridDotHex: '#DCD7BA', glowHex: null, shadowOpacity: 0.48,
  },
  cardPresets: [
    { id: 'kana-lotus', name: 'Lotus', backgroundHex: '#F2ECBC', foregroundHex: '#3D3D4E' },
    { id: 'kana-wave', name: 'Wave', backgroundHex: '#1F1F28', foregroundHex: '#DCD7BA' },
    { id: 'kana-sakura', name: 'Blossom', backgroundHex: '#F3E1E7', foregroundHex: '#692B40' },
    { id: 'kana-spring', name: 'Bamboo', backgroundHex: '#E4ECDF', foregroundHex: '#2F472B' },
  ],
};

export const THEME_GRUVBOX: AppTheme = {
  id: 'gruvbox',
  name: 'Gruvbox',
  tagline: 'Warm earthy 70s groove & burnished amber',
  category: 'Classics',
  traits: {
    titleFont: 'system', bodyFont: 'system', materialStyle: 'industrialMatte',
    panelCornerRadius: 12, cardCornerRadius: 10, controlCornerRadius: 7,
    borderWidth: 1, prefersGlassChrome: false,
  },
  light: {
    backdropScrimHex: '#282828', backdropOpacity: 0.24, backdropOpaqueHex: '#EBDBB2',
    panelSurfaceHex: '#FBF1C7', panelHeaderHex: '#F2E5BC', inputBackgroundHex: '#FDF8E0',
    subtleFillHex: '#EBDBB2', borderHex: '#D5C4A1', strongBorderHex: '#665C54',
    textPrimaryHex: '#3C3836', textSecondaryHex: '#5D544D', textTertiaryHex: '#7C6F64',
    accentHex: '#AF3A03', accentTextHex: '#FFFFFF',
    glassTintHex: '#F9F5D7', gridDotHex: '#665C54', glowHex: null, shadowOpacity: 0.16,
  },
  dark: {
    backdropScrimHex: '#141617', backdropOpacity: 0.48, backdropOpaqueHex: '#1D2021',
    panelSurfaceHex: '#282828', panelHeaderHex: '#1F1F1F', inputBackgroundHex: '#1D2021',
    subtleFillHex: '#3C3836', borderHex: '#504945', strongBorderHex: '#A89984',
    textPrimaryHex: '#EBDBB2', textSecondaryHex: '#C5B492', textTertiaryHex: '#9A8B73',
    accentHex: '#FE8019', accentTextHex: '#1D140B',
    glassTintHex: '#32302F', gridDotHex: '#D5C4A1', glowHex: null, shadowOpacity: 0.48,
  },
  cardPresets: [
    { id: 'gruv-cream', name: 'Parchment', backgroundHex: '#FBF1C7', foregroundHex: '#3C3836' },
    { id: 'gruv-dark', name: 'Espresso', backgroundHex: '#282828', foregroundHex: '#EBDBB2' },
    { id: 'gruv-aqua', name: 'Patina', backgroundHex: '#E1ECE2', foregroundHex: '#2C4A34' },
    { id: 'gruv-ochre', name: 'Ochre', backgroundHex: '#F7E5BE', foregroundHex: '#5C3D0E' },
  ],
};

export const THEME_SOLARIZED: AppTheme = {
  id: 'solarized',
  name: 'Solarized',
  tagline: 'Precision CIELAB light parchment & deep ocean teal',
  category: 'Classics',
  traits: {
    titleFont: 'system', bodyFont: 'system', materialStyle: 'frostedGlass',
    panelCornerRadius: 14, cardCornerRadius: 10, controlCornerRadius: 8,
    borderWidth: 1, prefersGlassChrome: true,
  },
  light: {
    backdropScrimHex: '#002B36', backdropOpacity: 0.22, backdropOpaqueHex: '#EEE8D5',
    panelSurfaceHex: '#FDF6E3', panelHeaderHex: '#EEE8D5', inputBackgroundHex: '#FFFDF5',
    subtleFillHex: '#E8E1CC', borderHex: '#D8D0B8', strongBorderHex: '#586E75',
    textPrimaryHex: '#073642', textSecondaryHex: '#486067', textTertiaryHex: '#6B8288',
    accentHex: '#1E74B3', accentTextHex: '#FFFFFF',
    glassTintHex: '#FDF6E3', gridDotHex: '#586E75', glowHex: null, shadowOpacity: 0.14,
  },
  dark: {
    backdropScrimHex: '#001920', backdropOpacity: 0.48, backdropOpaqueHex: '#002029',
    panelSurfaceHex: '#002B36', panelHeaderHex: '#073642', inputBackgroundHex: '#00222B',
    subtleFillHex: '#0D4250', borderHex: '#1A5362', strongBorderHex: '#839496',
    textPrimaryHex: '#EEE8D5', textSecondaryHex: '#A4B3B5', textTertiaryHex: '#7A8F92',
    accentHex: '#2AA198', accentTextHex: '#001F1D',
    glassTintHex: '#073642', gridDotHex: '#93A1A1', glowHex: null, shadowOpacity: 0.48,
  },
  cardPresets: [
    { id: 'sol-light', name: 'Base3', backgroundHex: '#FDF6E3', foregroundHex: '#073642' },
    { id: 'sol-dark', name: 'Base03', backgroundHex: '#002B36', foregroundHex: '#EEE8D5' },
    { id: 'sol-cyan', name: 'Lagoon', backgroundHex: '#DEF0EE', foregroundHex: '#0E4C47' },
    { id: 'sol-violet', name: 'Violet', backgroundHex: '#E8E8F7', foregroundHex: '#393C7A' },
  ],
};

export const THEME_DRACULA: AppTheme = {
  id: 'dracula',
  name: 'Dracula',
  tagline: 'Vibrant Alucard daylight & iconic violet midnight',
  category: 'Classics',
  traits: {
    titleFont: 'rounded', bodyFont: 'system', materialStyle: 'luminousGlass',
    panelCornerRadius: 16, cardCornerRadius: 14, controlCornerRadius: 9,
    borderWidth: 1, prefersGlassChrome: true,
  },
  light: {
    backdropScrimHex: '#282A36', backdropOpacity: 0.24, backdropOpaqueHex: '#EFE9D8',
    panelSurfaceHex: '#FFFDF5', panelHeaderHex: '#F5F0E1', inputBackgroundHex: '#FFFFFF',
    subtleFillHex: '#EFE9D8', borderHex: '#DDD5C1', strongBorderHex: '#555066',
    textPrimaryHex: '#22212C', textSecondaryHex: '#555269', textTertiaryHex: '#7B7791',
    accentHex: '#644AC9', accentTextHex: '#FFFFFF',
    glassTintHex: '#FFFDF5', gridDotHex: '#6272A4', glowHex: null, shadowOpacity: 0.16,
  },
  dark: {
    backdropScrimHex: '#14151C', backdropOpacity: 0.50, backdropOpaqueHex: '#1B1C25',
    panelSurfaceHex: '#282A36', panelHeaderHex: '#21222C', inputBackgroundHex: '#1E1F29',
    subtleFillHex: '#383B4C', borderHex: '#4B4F66', strongBorderHex: '#9DA8D4',
    textPrimaryHex: '#F8F8F2', textSecondaryHex: '#BCC2DC', textTertiaryHex: '#8C95BA',
    accentHex: '#BD93F9', accentTextHex: '#1C1829',
    glassTintHex: '#2E3040', gridDotHex: '#BD93F9', glowHex: '#BD93F9', shadowOpacity: 0.50,
  },
  cardPresets: [
    { id: 'drac-night', name: 'Nosferatu', backgroundHex: '#282A36', foregroundHex: '#F8F8F2' },
    { id: 'drac-alucard', name: 'Alucard', backgroundHex: '#FFFBEB', foregroundHex: '#282A36' },
    { id: 'drac-orchid', name: 'Orchid', backgroundHex: '#F5E2F2', foregroundHex: '#5E1E52' },
    { id: 'drac-mint', name: 'Spectral', backgroundHex: '#DEF7EA', foregroundHex: '#144D31' },
  ],
};

export const THEME_EVERFOREST: AppTheme = {
  id: 'everforest',
  name: 'Everforest',
  tagline: 'Organic botanical moss & eye-soothing forest tones',
  category: 'Nature',
  traits: {
    titleFont: 'system', bodyFont: 'system', materialStyle: 'frostedGlass',
    panelCornerRadius: 18, cardCornerRadius: 16, controlCornerRadius: 10,
    borderWidth: 1, prefersGlassChrome: true,
  },
  light: {
    backdropScrimHex: '#272E33', backdropOpacity: 0.22, backdropOpaqueHex: '#EFEBD4',
    panelSurfaceHex: '#FDF6E3', panelHeaderHex: '#F4F0D9', inputBackgroundHex: '#FFFDF5',
    subtleFillHex: '#ECE7CE', borderHex: '#DCD6BA', strongBorderHex: '#5C6A72',
    textPrimaryHex: '#3A464C', textSecondaryHex: '#5C6A72', textTertiaryHex: '#7D8B8E',
    accentHex: '#5C7A1F', accentTextHex: '#FFFFFF',
    glassTintHex: '#F8F3DF', gridDotHex: '#5C6A72', glowHex: null, shadowOpacity: 0.14,
  },
  dark: {
    backdropScrimHex: '#161B1E', backdropOpacity: 0.46, backdropOpaqueHex: '#1E2326',
    panelSurfaceHex: '#2D353B', panelHeaderHex: '#272E33', inputBackgroundHex: '#232A2E',
    subtleFillHex: '#38434A', borderHex: '#4A565D', strongBorderHex: '#9DA9A0',
    textPrimaryHex: '#D3C6AA', textSecondaryHex: '#AEB7A8', textTertiaryHex: '#859289',
    accentHex: '#A7C080', accentTextHex: '#1E2617',
    glassTintHex: '#323B41', gridDotHex: '#A7C080', glowHex: null, shadowOpacity: 0.46,
  },
  cardPresets: [
    { id: 'ef-meadow', name: 'Meadow', backgroundHex: '#F4F0D9', foregroundHex: '#3A464C' },
    { id: 'ef-canopy', name: 'Canopy', backgroundHex: '#2D353B', foregroundHex: '#D3C6AA' },
    { id: 'ef-lichen', name: 'Lichen', backgroundHex: '#E3ECD9', foregroundHex: '#314421' },
    { id: 'ef-cedar', name: 'Cedar', backgroundHex: '#F3E4D5', foregroundHex: '#593722' },
  ],
};

export const THEME_AYU_MIRAGE: AppTheme = {
  id: 'ayu-mirage',
  name: 'Ayu Mirage',
  tagline: 'Warm sunlit minimal light & golden-hour twilight slate',
  category: 'Nature',
  traits: {
    titleFont: 'system', bodyFont: 'system', materialStyle: 'luminousGlass',
    panelCornerRadius: 16, cardCornerRadius: 14, controlCornerRadius: 9,
    borderWidth: 1, prefersGlassChrome: true,
  },
  light: {
    backdropScrimHex: '#1F2430', backdropOpacity: 0.20, backdropOpaqueHex: '#ECEEF2',
    panelSurfaceHex: '#FCFCFC', panelHeaderHex: '#F3F4F6', inputBackgroundHex: '#FFFFFF',
    subtleFillHex: '#ECEEF2', borderHex: '#DCE0E6', strongBorderHex: '#575F66',
    textPrimaryHex: '#2C323B', textSecondaryHex: '#5C6570', textTertiaryHex: '#828A94',
    accentHex: '#A85800', accentTextHex: '#FFFFFF',
    glassTintHex: '#FCFCFC', gridDotHex: '#575F66', glowHex: null, shadowOpacity: 0.14,
  },
  dark: {
    backdropScrimHex: '#10131A', backdropOpacity: 0.48, backdropOpaqueHex: '#171B24',
    panelSurfaceHex: '#1F2430', panelHeaderHex: '#1A1E29', inputBackgroundHex: '#171B24',
    subtleFillHex: '#2B3142', borderHex: '#3B4358', strongBorderHex: '#9BA3B4',
    textPrimaryHex: '#DFDDD6', textSecondaryHex: '#ACB2BF', textTertiaryHex: '#7E8696',
    accentHex: '#FFCC66', accentTextHex: '#241905',
    glassTintHex: '#252B39', gridDotHex: '#FFCC66', glowHex: null, shadowOpacity: 0.48,
  },
  cardPresets: [
    { id: 'ayu-sun', name: 'Sunlight', backgroundHex: '#FFF9EC', foregroundHex: '#4D3714' },
    { id: 'ayu-mirage', name: 'Mirage', backgroundHex: '#1F2430', foregroundHex: '#DFDDD6' },
    { id: 'ayu-breeze', name: 'Breeze', backgroundHex: '#E4F1FA', foregroundHex: '#1C3F59' },
    { id: 'ayu-coral', name: 'Coral', backgroundHex: '#FCE6E3', foregroundHex: '#612520' },
  ],
};

export const THEME_COASTAL_MIST: AppTheme = {
  id: 'coastal-mist',
  name: 'Coastal Mist',
  tagline: 'Pacific sea-glass light & calm deep fjord blue',
  category: 'Nature',
  traits: {
    titleFont: 'rounded', bodyFont: 'system', materialStyle: 'luminousGlass',
    panelCornerRadius: 17, cardCornerRadius: 15, controlCornerRadius: 10,
    borderWidth: 1, prefersGlassChrome: true,
  },
  light: {
    backdropScrimHex: '#0E2029', backdropOpacity: 0.22, backdropOpaqueHex: '#DCE9ED',
    panelSurfaceHex: '#F2F7F9', panelHeaderHex: '#E6F0F3', inputBackgroundHex: '#FAFCFD',
    subtleFillHex: '#DFECF0', borderHex: '#C9DCE2', strongBorderHex: '#3B6470',
    textPrimaryHex: '#132E36', textSecondaryHex: '#3F5E68', textTertiaryHex: '#64828C',
    accentHex: '#0B6E8A', accentTextHex: '#FFFFFF',
    glassTintHex: '#EEF6F8', gridDotHex: '#2A5866', glowHex: null, shadowOpacity: 0.15,
  },
  dark: {
    backdropScrimHex: '#071217', backdropOpacity: 0.48, backdropOpaqueHex: '#0C181E',
    panelSurfaceHex: '#12222A', panelHeaderHex: '#0E1C23', inputBackgroundHex: '#0C181E',
    subtleFillHex: '#1D323D', borderHex: '#2B4654', strongBorderHex: '#82A8BA',
    textPrimaryHex: '#E3F2F7', textSecondaryHex: '#A6C2CE', textTertiaryHex: '#7A98A6',
    accentHex: '#38BDF8', accentTextHex: '#08202E',
    glassTintHex: '#172B35', gridDotHex: '#38BDF8', glowHex: '#38BDF8', shadowOpacity: 0.48,
  },
  cardPresets: [
    { id: 'coast-foam', name: 'Seafoam', backgroundHex: '#E7F4F6', foregroundHex: '#163C45' },
    { id: 'coast-fjord', name: 'Fjord', backgroundHex: '#142731', foregroundHex: '#E3F2F7' },
    { id: 'coast-drift', name: 'Driftwood', backgroundHex: '#F0EAE1', foregroundHex: '#453A2E' },
    { id: 'coast-kelp', name: 'Kelp', backgroundHex: '#DFEFE8', foregroundHex: '#1D4537' },
  ],
};

export const THEME_MONOKAI_PRO: AppTheme = {
  id: 'monokai-pro',
  name: 'Monokai Pro',
  tagline: 'Studio-filtered charcoal octagon & vivid berry-gold',
  category: 'Expressive',
  traits: {
    titleFont: 'system', bodyFont: 'system', materialStyle: 'frostedGlass',
    panelCornerRadius: 14, cardCornerRadius: 10, controlCornerRadius: 8,
    borderWidth: 1, prefersGlassChrome: true,
  },
  light: {
    backdropScrimHex: '#282A3A', backdropOpacity: 0.22, backdropOpaqueHex: '#ECEAE4',
    panelSurfaceHex: '#FAF8F5', panelHeaderHex: '#F1EEE8', inputBackgroundHex: '#FFFFFF',
    subtleFillHex: '#ECE8E1', borderHex: '#DBD6CC', strongBorderHex: '#5B565C',
    textPrimaryHex: '#2C292D', textSecondaryHex: '#5E5A60', textTertiaryHex: '#837F85',
    accentHex: '#C72E5B', accentTextHex: '#FFFFFF',
    glassTintHex: '#FAF8F5', gridDotHex: '#5B565C', glowHex: null, shadowOpacity: 0.15,
  },
  dark: {
    backdropScrimHex: '#14151F', backdropOpacity: 0.50, backdropOpaqueHex: '#1B1C28',
    panelSurfaceHex: '#282A3A', panelHeaderHex: '#212230', inputBackgroundHex: '#1E1F2B',
    subtleFillHex: '#36394F', borderHex: '#4A4E69', strongBorderHex: '#9CA2BC',
    textPrimaryHex: '#EAF2F1', textSecondaryHex: '#B5C0C0', textTertiaryHex: '#879299',
    accentHex: '#FF657A', accentTextHex: '#240B11',
    glassTintHex: '#2F3245', gridDotHex: '#FFD866', glowHex: '#FF657A', shadowOpacity: 0.50,
  },
  cardPresets: [
    { id: 'mono-pro-oct', name: 'Octagon', backgroundHex: '#282A3A', foregroundHex: '#EAF2F1' },
    { id: 'mono-pro-berry', name: 'Berry', backgroundHex: '#FCE4EA', foregroundHex: '#691930' },
    { id: 'mono-pro-gold', name: 'Spectrum', backgroundHex: '#FDF4D7', foregroundHex: '#54410E' },
    { id: 'mono-pro-mint', name: 'Mint', backgroundHex: '#E2F4EB', foregroundHex: '#1D4A38' },
  ],
};

export const THEME_SYNTHWAVE_84: AppTheme = {
  id: 'synthwave-84',
  name: 'Synthwave ’84',
  tagline: 'Retro-futuristic outrun indigo, magenta & laser cyan',
  category: 'Expressive',
  traits: {
    titleFont: 'rounded', bodyFont: 'system', materialStyle: 'prismGlass',
    panelCornerRadius: 16, cardCornerRadius: 14, controlCornerRadius: 9,
    borderWidth: 1.1, prefersGlassChrome: true,
  },
  light: {
    backdropScrimHex: '#1A0933', backdropOpacity: 0.25, backdropOpaqueHex: '#EFE2FA',
    panelSurfaceHex: '#FAF2FF', panelHeaderHex: '#F1E3FC', inputBackgroundHex: '#FFFFFF',
    subtleFillHex: '#EBDAF8', borderHex: '#D8BDF0', strongBorderHex: '#63388A',
    textPrimaryHex: '#2B144A', textSecondaryHex: '#5D3B82', textTertiaryHex: '#8261A6',
    accentHex: '#C2186A', accentTextHex: '#FFFFFF',
    glassTintHex: '#F7EBFF', gridDotHex: '#8A2BE2', glowHex: '#D946EF', shadowOpacity: 0.18,
  },
  dark: {
    backdropScrimHex: '#090214', backdropOpacity: 0.54, backdropOpaqueHex: '#0E0521',
    panelSurfaceHex: '#190E33', panelHeaderHex: '#130A29', inputBackgroundHex: '#110824',
    subtleFillHex: '#29184F', borderHex: '#44287A', strongBorderHex: '#B58CEB',
    textPrimaryHex: '#F5ECFF', textSecondaryHex: '#C6B0E3', textTertiaryHex: '#967BB8',
    accentHex: '#FF42A1', accentTextHex: '#1E0515',
    glassTintHex: '#241347', gridDotHex: '#00E5FF', glowHex: '#FF42A1', shadowOpacity: 0.56,
  },
  cardPresets: [
    { id: 'sw-void', name: 'Outrun', backgroundHex: '#1C103A', foregroundHex: '#F5ECFF' },
    { id: 'sw-magenta', name: 'Laser Pink', backgroundHex: '#FCE3F1', foregroundHex: '#691243' },
    { id: 'sw-cyan', name: 'Holo Cyan', backgroundHex: '#DCF9FD', foregroundHex: '#0F4A57' },
    { id: 'sw-sunset', name: 'Sunset', backgroundHex: '#FEEAD8', foregroundHex: '#6B2D0F' },
  ],
};

export const THEME_AMBER_TERMINAL: AppTheme = {
  id: 'amber-terminal',
  name: 'Amber Terminal',
  tagline: 'Tactile monospace craft, ledger vellum & CRT phosphor',
  category: 'Expressive',
  traits: {
    titleFont: 'monospaced', bodyFont: 'system', materialStyle: 'crtPhosphor',
    panelCornerRadius: 8, cardCornerRadius: 7, controlCornerRadius: 5,
    borderWidth: 1, prefersGlassChrome: false,
  },
  light: {
    backdropScrimHex: '#1C140A', backdropOpacity: 0.24, backdropOpaqueHex: '#EAE1CF',
    panelSurfaceHex: '#F7F2E7', panelHeaderHex: '#EDE5D4', inputBackgroundHex: '#FDFBF5',
    subtleFillHex: '#E8DEC9', borderHex: '#D4C6AA', strongBorderHex: '#6B532C',
    textPrimaryHex: '#2B2010', textSecondaryHex: '#614D2E', textTertiaryHex: '#87714E',
    accentHex: '#A84E06', accentTextHex: '#FFFFFF',
    glassTintHex: '#F5EFE0', gridDotHex: '#6E5224', glowHex: null, shadowOpacity: 0.15,
  },
  dark: {
    backdropScrimHex: '#080603', backdropOpacity: 0.56, backdropOpaqueHex: '#0E0B07',
    panelSurfaceHex: '#15120D', panelHeaderHex: '#1C1811', inputBackgroundHex: '#0F0D09',
    subtleFillHex: '#262016', borderHex: '#3D3221', strongBorderHex: '#B88C44',
    textPrimaryHex: '#F7C96E', textSecondaryHex: '#C79E54', textTertiaryHex: '#96753C',
    accentHex: '#FFB000', accentTextHex: '#1A1203',
    glassTintHex: '#211B12', gridDotHex: '#FFB000', glowHex: '#FFB000', shadowOpacity: 0.55,
  },
  cardPresets: [
    { id: 'crt-phosphor', name: 'Phosphor', backgroundHex: '#17130C', foregroundHex: '#F7C96E' },
    { id: 'crt-vellum', name: 'Ledger', backgroundHex: '#F7F2E7', foregroundHex: '#2B2010' },
    { id: 'crt-green', name: 'P31 Green', backgroundHex: '#101B14', foregroundHex: '#7EE787' },
    { id: 'crt-copper', name: 'Copper', backgroundHex: '#F5E5CE', foregroundHex: '#57330E' },
  ],
};

export const ALL_THEMES: readonly AppTheme[] = [
  THEME_STUDIO,
  THEME_BRAUN_SWISS,
  THEME_KYOTO_WASHI,
  THEME_ALABASTER_MONOGRAPH,
  THEME_CATPPUCCIN,
  THEME_ROSE_PINE,
  THEME_NORD,
  THEME_TOKYO_NIGHT,
  THEME_KANAGAWA,
  THEME_GRUVBOX,
  THEME_SOLARIZED,
  THEME_DRACULA,
  THEME_EVERFOREST,
  THEME_AYU_MIRAGE,
  THEME_COASTAL_MIST,
  THEME_MONOKAI_PRO,
  THEME_SYNTHWAVE_84,
  THEME_AMBER_TERMINAL,
];

export function getThemeById(id: string | null | undefined, customThemes: readonly CustomTheme[] = []): AppTheme {
  if (!id) return THEME_STUDIO;
  const custom = customThemes.find((t) => t.id === id);
  if (custom) return materializeCustomTheme(custom);
  // Accept legacy alias "monograph" used in golden fixture windows-workspace-v1.summon.json
  if (id === 'monograph') return THEME_ALABASTER_MONOGRAPH;
  return ALL_THEMES.find((t) => t.id === id) ?? THEME_STUDIO;
}

export function getThemesInCategory(category: ThemeCategory): readonly AppTheme[] {
  return category === 'All' ? ALL_THEMES : ALL_THEMES.filter((t) => t.category === category);
}

export function applyThemeOverrides(
  base: AppTheme,
  overrides: ThemeOverrides,
  meta?: {
    idOverride?: string;
    nameOverride?: string;
    taglineOverride?: string;
    materialOverride?: ThemeMaterialStyle;
  }
): AppTheme {
  const newTraits: ThemeStyleTraits = {
    ...base.traits,
    titleFont: overrides.titleFontStyle ?? base.traits.titleFont,
    materialStyle: meta?.materialOverride ?? base.traits.materialStyle,
    cardCornerRadius:
      typeof overrides.cardCornerRadius === 'number' ? overrides.cardCornerRadius : base.traits.cardCornerRadius,
    panelCornerRadius:
      typeof overrides.cardCornerRadius === 'number' ? overrides.cardCornerRadius + 2 : base.traits.panelCornerRadius,
  };

  const patchPalette = (
    p: ThemeModePalette,
    accentHex: string | null | undefined,
    surfaceHex: string | null | undefined,
    scrimHex: string | null | undefined
  ): ThemeModePalette => {
    const finalAccent = accentHex ? normalizeHex(accentHex) : p.accentHex;
    const finalAccentText = accentHex
      ? relativeLuminance(finalAccent) > 0.42
        ? '#111111'
        : '#FFFFFF'
      : p.accentTextHex;
    const finalSurface = surfaceHex ? normalizeHex(surfaceHex) : p.panelSurfaceHex;
    const finalScrim = scrimHex ? normalizeHex(scrimHex) : p.backdropScrimHex;
    return {
      ...p,
      backdropScrimHex: finalScrim,
      panelSurfaceHex: finalSurface,
      panelHeaderHex: surfaceHex ? finalSurface : p.panelHeaderHex,
      accentHex: finalAccent,
      accentTextHex: finalAccentText,
    };
  };

  return {
    ...base,
    id: meta?.idOverride ?? base.id,
    name: meta?.nameOverride ?? base.name,
    tagline: meta?.taglineOverride ?? base.tagline,
    traits: newTraits,
    light: patchPalette(
      base.light,
      overrides.lightAccentHex,
      overrides.lightPanelSurfaceHex,
      overrides.lightBackdropScrimHex
    ),
    dark: patchPalette(
      base.dark,
      overrides.darkAccentHex,
      overrides.darkPanelSurfaceHex,
      overrides.darkBackdropScrimHex
    ),
  };
}

export function materializeCustomTheme(custom: CustomTheme): AppTheme {
  const base = getThemeById(custom.baseThemeId);
  const material =
    custom.surfaceEffect === 'themeDefault' ? base.traits.materialStyle : custom.surfaceEffect;
  return applyThemeOverrides(base, custom.overrides, {
    idOverride: custom.id,
    nameOverride: custom.name,
    taglineOverride: `Custom theme based on ${base.name} · ${BACKDROP_BLUR_META[custom.backdropBlurStyle].displayName} blur`,
    materialOverride: material,
  });
}

export function resolveTheme(
  theme: AppTheme,
  colorScheme: ColorSchemeMode,
  surfaceOverride: SurfaceEffectPreference = 'themeDefault',
  liveOverrides?: ThemeOverrides
): ResolvedTheme {
  const effectiveTheme = liveOverrides ? applyThemeOverrides(theme, liveOverrides) : theme;
  const effectiveMaterialStyle =
    surfaceOverride === 'themeDefault' ? effectiveTheme.traits.materialStyle : surfaceOverride;
  return {
    theme: effectiveTheme,
    colorScheme,
    surfaceOverride,
    effectiveMaterialStyle,
    palette: colorScheme === 'dark' ? effectiveTheme.dark : effectiveTheme.light,
    isDark: colorScheme === 'dark',
  };
}

/**
 * Computes overlay backdrop scrim CSS color with >= 0.01 alpha floor so backdrop click-to-dismiss
 * always intercepts mouse hits over underlying desktop windows.
 */
export function resolveBackdropScrimCss(
  resolved: ResolvedTheme,
  lightIntensity = DEFAULT_BACKDROP_TINT_LIGHT,
  darkIntensity = DEFAULT_BACKDROP_TINT_DARK
): string {
  const raw = resolved.isDark ? darkIntensity : lightIntensity;
  const clamped = Math.max(0.0, Math.min(0.6, raw));
  const effectiveAlpha = Math.max(0.01, clamped);
  return hexToRgba(resolved.palette.backdropScrimHex, effectiveAlpha);
}

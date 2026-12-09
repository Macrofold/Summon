// Unified 3-state element appearance resolution (`workspace` | `theme` | `custom`) & shared CSS builder
// mirroring `Summon/Models/ElementAppearance.swift` and `ElementSurfaceDecorator.swift` 1:1.

import type React from 'react';
import { hexToRgba, normalizeHex, PRESET_THEME_DEFAULT, relativeLuminance } from './colorPalette';
import {
  AppTheme,
  ColorSchemeMode,
  FONT_FAMILY_MAP,
  THEME_LUMEN,
  applyThemeOverrides,
  getIconAccentHex,
  getThemeById,
  resolveBackdropBlurFilterSpec,
  resolveCardColorsForTheme,
  resolveTheme,
  usesThemeDefaultSurface,
  zoneHasCustomSurfaceColors,
} from './themes';
import {
  BackdropBlurStyle,
  Card,
  CardFrameStyle,
  ComponentAppearanceSpec,
  CustomTheme,
  ElementAppearanceConfig,
  ElementAppearanceSource,
  ProfileThemeSettings,
  SpatialZone,
  SpatialZoneTint,
  SurfaceBorderStyle,
  SurfaceEffectPreference,
  SurfaceFontFamily,
  SurfaceModeAppearance,
  SurfaceShadowStyle,
  ThemeFontStyle,
  ThemeMaterialStyle,
  ThemeOverrides,
} from './types';

export const DEFAULT_ZONE_LIGHT_OPACITY = 0.06;
export const DEFAULT_ZONE_DARK_OPACITY = 0.05;
export const DEFAULT_ZONE_BLUR_STYLE: BackdropBlurStyle = 'clearFrost';
export const DEFAULT_ZONE_BLUR_INTENSITY = 0.12;

export const CARD_FRAME_STYLES: ReadonlyArray<{
  id: CardFrameStyle;
  label: string;
  description: string;
}> = [
  { id: 'standard', label: 'Standard', description: 'Clean hairline perimeter' },
  { id: 'spectralRim', label: 'Spectral Rim', description: 'Iridescent prismatic edge' },
  { id: 'cutMetal', label: 'Cut Metal', description: 'Machined top lip & alloy edge' },
  { id: 'boundLeaf', label: 'Bound Leaf', description: 'Left binding rule & leaf stack' },
  { id: 'ticketMark', label: 'Bench Ticket', description: 'Registration tab & crisp edge' },
  { id: 'draftingSheet', label: 'Drafting Sheet', description: 'Corner fold mark & offset' },
  { id: 'photoMount', label: 'Photo Mount', description: 'Bold frame & corner tabs' },
  { id: 'keycapBevel', label: 'Keycap Dish', description: 'Sculpted top & deep bottom lip' },
  { id: 'decoDouble', label: 'Deco Double', description: 'Architectural inset double rule' },
  { id: 'steppedShell', label: 'Stepped Shell', description: 'Cartridge shell with deep base' },
  { id: 'recessedBay', label: 'Recessed Bay', description: 'Recessed hardware rack inset' },
  { id: 'inkedHalftone', label: 'Inked Panel', description: 'Bold inked outline & offset' },
  { id: 'seaGlass', label: 'Sea Glass', description: 'Soft luminous tumbled-glass rim' },
];

export const SURFACE_BORDER_STYLES: ReadonlyArray<{ id: SurfaceBorderStyle; label: string }> = [
  { id: 'solid', label: 'Solid' },
  { id: 'dashed', label: 'Dashed' },
  { id: 'double', label: 'Double' },
  { id: 'accentRail', label: 'Accent Rail' },
  { id: 'none', label: 'None' },
];

export const SURFACE_SHADOW_STYLES: ReadonlyArray<{ id: SurfaceShadowStyle; label: string }> = [
  { id: 'ambient', label: 'Ambient' },
  { id: 'none', label: 'Flat' },
  { id: 'crispOffset', label: 'Crisp Offset' },
  { id: 'elevated', label: 'Elevated' },
];

export const SURFACE_FONT_FAMILIES: ReadonlyArray<{
  id: SurfaceFontFamily;
  label: string;
  cssFamily: string;
  fallbackStyle: ThemeFontStyle;
}> = [
  { id: 'geist', label: 'Geist', cssFamily: "'Geist', system-ui, sans-serif", fallbackStyle: 'system' },
  { id: 'geist-mono', label: 'Geist Mono', cssFamily: "'Geist Mono', monospace", fallbackStyle: 'monospaced' },
  { id: 'space-grotesk', label: 'Space Grotesk', cssFamily: "'Space Grotesk', 'Geist', sans-serif", fallbackStyle: 'system' },
  { id: 'fraunces', label: 'Fraunces', cssFamily: "'Fraunces', Georgia, serif", fallbackStyle: 'serif' },
  { id: 'nunito', label: 'Nunito', cssFamily: "'Nunito', system-ui, sans-serif", fallbackStyle: 'rounded' },
  { id: 'jetbrains-mono', label: 'JetBrains Mono', cssFamily: "'JetBrains Mono', monospace", fallbackStyle: 'monospaced' },
  { id: 'unbounded', label: 'Unbounded', cssFamily: "'Unbounded', 'Geist', sans-serif", fallbackStyle: 'system' },
  { id: 'syne', label: 'Syne', cssFamily: "'Syne', 'Geist', sans-serif", fallbackStyle: 'system' },
  { id: 'instrument-sans', label: 'Instrument Sans', cssFamily: "'Instrument Sans', 'Geist', sans-serif", fallbackStyle: 'system' },
  { id: 'newsreader', label: 'Newsreader', cssFamily: "'Newsreader', Georgia, serif", fallbackStyle: 'serif' },
  { id: 'crimson-pro', label: 'Crimson Pro', cssFamily: "'Crimson Pro', Georgia, serif", fallbackStyle: 'serif' },
  { id: 'cinzel', label: 'Cinzel', cssFamily: "'Cinzel', Georgia, serif", fallbackStyle: 'serif' },
];

const ZONE_TINT_HEX: Record<SpatialZoneTint, string> = {
  neutral: '#94A3B8',
  slate: '#64748B',
  blue: '#3B82F6',
  teal: '#14B8A6',
  green: '#22C55E',
  amber: '#F59E0B',
  rose: '#F43F5E',
  violet: '#8B5CF6',
};

export function resolveFontFamilyCss(
  style: ThemeFontStyle,
  familyId?: string | null
): string {
  if (familyId) {
    const lower = familyId.trim().toLowerCase();
    const match = SURFACE_FONT_FAMILIES.find(
      (f) => f.id === lower || f.label.toLowerCase() === lower || f.cssFamily.toLowerCase().includes(`'${lower}'`)
    );
    if (match) return match.cssFamily;
    if (familyId.includes(',')) return familyId;
  }
  return FONT_FAMILY_MAP[style] ?? FONT_FAMILY_MAP.system;
}

export function normalizeStoredFontFamilyId(raw?: string | null): string | null {
  if (!raw) return null;
  const trimmed = raw.trim().toLowerCase();
  if (!trimmed) return null;
  for (const f of SURFACE_FONT_FAMILIES) {
    if (
      f.id === trimmed ||
      f.label.toLowerCase() === trimmed ||
      trimmed.includes(`'${f.label.toLowerCase()}'`) ||
      trimmed.startsWith(f.label.toLowerCase().replace(/\s+/g, ''))
    ) {
      return f.id;
    }
  }
  return null;
}

function mergeModeAppearance(
  override: SurfaceModeAppearance | undefined,
  base: SurfaceModeAppearance | undefined
): SurfaceModeAppearance {
  return {
    backgroundColorHex: override?.backgroundColorHex ?? base?.backgroundColorHex ?? null,
    backgroundOpacity: override?.backgroundOpacity ?? base?.backgroundOpacity ?? null,
    foregroundColorHex: override?.foregroundColorHex ?? base?.foregroundColorHex ?? null,
    accentColorHex: override?.accentColorHex ?? base?.accentColorHex ?? null,
    borderColorHex: override?.borderColorHex ?? base?.borderColorHex ?? null,
  };
}

export function mergeComponentAppearanceSpec(
  override: ComponentAppearanceSpec | null | undefined,
  base: ComponentAppearanceSpec
): ComponentAppearanceSpec {
  if (!override) return base;
  const titleFontFamily =
    override.titleFontFamily !== undefined
      ? override.titleFontFamily
      : override.titleFontStyle != null
        ? null
        : (base.titleFontFamily ?? null);
  const bodyFontFamily =
    override.bodyFontFamily !== undefined
      ? override.bodyFontFamily
      : override.bodyFontStyle != null
        ? null
        : (base.bodyFontFamily ?? null);

  return {
    light: mergeModeAppearance(override.light, base.light),
    dark: mergeModeAppearance(override.dark, base.dark),
    materialStyle: override.materialStyle ?? base.materialStyle ?? null,
    frameStyle: override.frameStyle ?? base.frameStyle ?? null,
    blurStyle: override.blurStyle ?? base.blurStyle ?? null,
    blurIntensity: override.blurIntensity ?? base.blurIntensity ?? null,
    borderStyle: override.borderStyle ?? base.borderStyle ?? null,
    borderWidth: override.borderWidth ?? base.borderWidth ?? null,
    cornerRadius: override.cornerRadius ?? base.cornerRadius ?? null,
    shadowStyle: override.shadowStyle ?? base.shadowStyle ?? null,
    titleFontStyle: override.titleFontStyle ?? base.titleFontStyle ?? null,
    titleFontFamily,
    bodyFontStyle: override.bodyFontStyle ?? base.bodyFontStyle ?? null,
    bodyFontFamily,
  };
}

export function defaultCardFillOpacity(material: ThemeMaterialStyle, isDark: boolean): number {
  switch (material) {
    case 'clearGlass':
      return isDark ? 0.68 : 0.72;
    case 'frostedGlass':
      return isDark ? 0.82 : 0.86;
    case 'luminousGlass':
    case 'prismGlass':
      return isDark ? 0.88 : 0.9;
    default:
      return 1.0;
  }
}

export function defaultCardSpecForTheme(
  theme: AppTheme,
  overrides?: ThemeOverrides,
  surfaceEffect: SurfaceEffectPreference = 'themeDefault'
): ComponentAppearanceSpec {
  const matOverride = surfaceEffect === 'themeDefault' ? undefined : surfaceEffect;
  const materialized = overrides || matOverride
    ? applyThemeOverrides(theme, overrides ?? {}, { materialOverride: matOverride })
    : theme;
  const material = materialized.traits.materialStyle;
  const base: ComponentAppearanceSpec = {
    light: {
      backgroundColorHex: materialized.light.panelSurfaceHex,
      backgroundOpacity: defaultCardFillOpacity(material, false),
      foregroundColorHex: materialized.light.textPrimaryHex,
      accentColorHex: getIconAccentHex(materialized.light),
      borderColorHex: materialized.light.borderHex,
    },
    dark: {
      backgroundColorHex: materialized.dark.panelSurfaceHex,
      backgroundOpacity: defaultCardFillOpacity(material, true),
      foregroundColorHex: materialized.dark.textPrimaryHex,
      accentColorHex: getIconAccentHex(materialized.dark),
      borderColorHex: materialized.dark.borderHex,
    },
    materialStyle: material,
    frameStyle: materialized.traits.cardFrameStyle ?? 'standard',
    blurStyle: 'none',
    blurIntensity: 0,
    borderStyle: materialized.traits.borderStyle ?? 'solid',
    borderWidth: materialized.traits.borderWidth,
    cornerRadius: materialized.traits.cardCornerRadius,
    shadowStyle: materialized.traits.shadowStyle ?? 'ambient',
    titleFontStyle: materialized.traits.titleFont,
    titleFontFamily: normalizeStoredFontFamilyId(materialized.traits.customTitleFontFamily),
    bodyFontStyle: materialized.traits.bodyFont,
    bodyFontFamily: normalizeStoredFontFamilyId(materialized.traits.customBodyFontFamily),
  };
  return overrides?.cardDefaults ? mergeComponentAppearanceSpec(overrides.cardDefaults, base) : base;
}

export function defaultZoneSpecForTheme(
  theme: AppTheme,
  overrides?: ThemeOverrides
): ComponentAppearanceSpec {
  const materialized = overrides ? applyThemeOverrides(theme, overrides) : theme;
  const base: ComponentAppearanceSpec = {
    light: {
      backgroundColorHex: materialized.light.panelSurfaceHex,
      backgroundOpacity: DEFAULT_ZONE_LIGHT_OPACITY,
      foregroundColorHex: materialized.light.textPrimaryHex,
      accentColorHex: getIconAccentHex(materialized.light),
      borderColorHex: materialized.light.borderHex,
    },
    dark: {
      backgroundColorHex: materialized.dark.panelSurfaceHex,
      backgroundOpacity: DEFAULT_ZONE_DARK_OPACITY,
      foregroundColorHex: materialized.dark.textPrimaryHex,
      accentColorHex: getIconAccentHex(materialized.dark),
      borderColorHex: materialized.dark.borderHex,
    },
    materialStyle: 'frostedGlass',
    frameStyle: materialized.traits.cardFrameStyle ?? 'standard',
    blurStyle: DEFAULT_ZONE_BLUR_STYLE,
    blurIntensity: DEFAULT_ZONE_BLUR_INTENSITY,
    borderStyle: materialized.traits.borderStyle ?? 'solid',
    borderWidth: Math.max(1, materialized.traits.borderWidth),
    cornerRadius: Math.max(10, materialized.traits.panelCornerRadius),
    shadowStyle: 'ambient',
    titleFontStyle: materialized.traits.titleFont,
    titleFontFamily: normalizeStoredFontFamilyId(materialized.traits.customTitleFontFamily),
    bodyFontStyle: materialized.traits.bodyFont,
    bodyFontFamily: normalizeStoredFontFamilyId(materialized.traits.customBodyFontFamily),
  };
  return overrides?.zoneDefaults ? mergeComponentAppearanceSpec(overrides.zoneDefaults, base) : base;
}

export interface ResolvedElementAppearance {
  source: ElementAppearanceSource;
  effectiveThemeId: string;
  effectiveThemeName: string;
  isDark: boolean;

  backgroundColorHex: string;
  backgroundOpacity: number;
  foregroundColorHex: string;
  accentColorHex: string;
  borderColorHex: string;

  materialStyle: ThemeMaterialStyle;
  frameStyle: CardFrameStyle;
  blurStyle: BackdropBlurStyle;
  blurIntensity: number;
  borderStyle: SurfaceBorderStyle;
  borderWidth: number;
  cornerRadius: number;
  shadowStyle: SurfaceShadowStyle;

  titleFontStyle: ThemeFontStyle;
  titleFontFamily: string | null;
  titleFontCss: string;
  bodyFontStyle: ThemeFontStyle;
  bodyFontFamily: string | null;
  bodyFontCss: string;

  hasLiveBlur: boolean;
  isBackgroundDark: boolean;
  fullSpec: ComponentAppearanceSpec;
}

export function getEffectiveCardBinding(card: Card): ElementAppearanceConfig {
  if (card.appearance) return card.appearance;
  return usesThemeDefaultSurface(card)
    ? { source: 'workspace' }
    : { source: 'custom', customStyle: null };
}

export function getEffectiveZoneBinding(zone: SpatialZone): ElementAppearanceConfig {
  if (zone.appearance) return zone.appearance;
  if (
    zoneHasCustomSurfaceColors(zone) ||
    zone.surfaceStyle === 'clean_flat' ||
    (zone.tint !== 'neutral' && zone.tint !== 'slate')
  ) {
    return { source: 'custom', customStyle: null };
  }
  return { source: 'workspace' };
}

function resolveElementAppearanceInternal(params: {
  isZone: boolean;
  binding: ElementAppearanceConfig;
  legacyCard?: Card;
  legacyZone?: SpatialZone;
  colorScheme: ColorSchemeMode;
  profileThemeSettings: ProfileThemeSettings;
  customThemes: readonly CustomTheme[];
  liveEditedThemeSettings?: ProfileThemeSettings | null;
}): ResolvedElementAppearance {
  const {
    isZone,
    binding,
    legacyCard,
    legacyZone,
    colorScheme,
    profileThemeSettings,
    customThemes,
    liveEditedThemeSettings,
  } = params;
  const isDark = colorScheme === 'dark';

  const findCustom = (id: string) => customThemes.find((t) => t.id === id);

  const wsCustom = findCustom(profileThemeSettings.themeId);
  const wsBase = getThemeById(wsCustom ? wsCustom.baseThemeId : profileThemeSettings.themeId);
  const wsId = wsCustom ? wsCustom.id : wsBase.id;
  const wsName = wsCustom
    ? wsCustom.name
    : profileThemeSettings.hasUnsavedThemeEdits
      ? `Custom (${wsBase.name})`
      : wsBase.name;

  let effectiveSpec: ComponentAppearanceSpec;
  let effectiveThemeId: string;
  let effectiveThemeName: string;

  if (binding.source === 'workspace') {
    effectiveSpec = isZone
      ? defaultZoneSpecForTheme(wsBase, profileThemeSettings.themeOverrides)
      : defaultCardSpecForTheme(wsBase, profileThemeSettings.themeOverrides, profileThemeSettings.surfaceEffect);
    effectiveThemeId = wsId;
    effectiveThemeName = wsName;
  } else if (binding.source === 'theme') {
    const targetId = binding.themeId ?? wsId;
    const saved = findCustom(targetId);
    if (saved) {
      const base = getThemeById(saved.baseThemeId);
      const isLiveEdited = Boolean(liveEditedThemeSettings && liveEditedThemeSettings.themeId === saved.id);
      const ov = isLiveEdited ? liveEditedThemeSettings!.themeOverrides : saved.overrides;
      const se = isLiveEdited ? liveEditedThemeSettings!.surfaceEffect : saved.surfaceEffect;
      effectiveSpec = isZone ? defaultZoneSpecForTheme(base, ov) : defaultCardSpecForTheme(base, ov, se);
      effectiveThemeId = saved.id;
      effectiveThemeName = saved.name;
    } else {
      const builtIn = getThemeById(targetId);
      effectiveSpec = isZone ? defaultZoneSpecForTheme(builtIn) : defaultCardSpecForTheme(builtIn);
      effectiveThemeId = builtIn.id;
      effectiveThemeName = builtIn.name;
    }
  } else {
    // Custom elements merge against neutral Lumen defaults (NOT workspace theme) so workspace switches never alter them.
    const neutralFallback = isZone ? defaultZoneSpecForTheme(THEME_LUMEN) : defaultCardSpecForTheme(THEME_LUMEN);
    if (binding.customStyle) {
      effectiveSpec = mergeComponentAppearanceSpec(binding.customStyle, neutralFallback);
    } else {
      effectiveSpec = {
        ...neutralFallback,
        light: { ...(neutralFallback.light ?? {}) },
        dark: { ...(neutralFallback.dark ?? {}) },
      };
      if (!isZone && legacyCard && !usesThemeDefaultSurface(legacyCard)) {
        const lumenLight = resolveTheme(THEME_LUMEN, 'light');
        const lumenDark = resolveTheme(THEME_LUMEN, 'dark');
        const lc = resolveCardColorsForTheme(legacyCard, lumenLight);
        const dc = resolveCardColorsForTheme(legacyCard, lumenDark);
        effectiveSpec.light!.backgroundColorHex = lc.backgroundHex;
        effectiveSpec.light!.foregroundColorHex = lc.foregroundHex;
        effectiveSpec.dark!.backgroundColorHex = dc.backgroundHex;
        effectiveSpec.dark!.foregroundColorHex = dc.foregroundHex;
      } else if (isZone && legacyZone) {
        if (zoneHasCustomSurfaceColors(legacyZone)) {
          const lumenLight = resolveTheme(THEME_LUMEN, 'light');
          const lumenDark = resolveTheme(THEME_LUMEN, 'dark');
          const lc = resolveCardColorsForTheme(
            {
              backgroundColorHex: legacyZone.backgroundColorHex ?? PRESET_THEME_DEFAULT.backgroundHex,
              foregroundColorHex: legacyZone.foregroundColorHex ?? PRESET_THEME_DEFAULT.foregroundHex,
              darkBackgroundColorHex: legacyZone.darkBackgroundColorHex,
              darkForegroundColorHex: legacyZone.darkForegroundColorHex,
              colorPresetId: legacyZone.colorPresetId,
            },
            lumenLight
          );
          const dc = resolveCardColorsForTheme(
            {
              backgroundColorHex: legacyZone.backgroundColorHex ?? PRESET_THEME_DEFAULT.backgroundHex,
              foregroundColorHex: legacyZone.foregroundColorHex ?? PRESET_THEME_DEFAULT.foregroundHex,
              darkBackgroundColorHex: legacyZone.darkBackgroundColorHex,
              darkForegroundColorHex: legacyZone.darkForegroundColorHex,
              colorPresetId: legacyZone.colorPresetId,
            },
            lumenDark
          );
          effectiveSpec.light!.backgroundColorHex = lc.backgroundHex;
          effectiveSpec.light!.foregroundColorHex = lc.foregroundHex;
          effectiveSpec.dark!.backgroundColorHex = dc.backgroundHex;
          effectiveSpec.dark!.foregroundColorHex = dc.foregroundHex;
          effectiveSpec.light!.backgroundOpacity = 0.16;
          effectiveSpec.dark!.backgroundOpacity = 0.14;
        }
        if (legacyZone.surfaceStyle === 'clean_flat') {
          effectiveSpec.blurStyle = 'none';
          effectiveSpec.blurIntensity = 0;
          effectiveSpec.materialStyle = 'cleanFlat';
          effectiveSpec.light!.backgroundOpacity = zoneHasCustomSurfaceColors(legacyZone) ? 0.86 : 0.62;
          effectiveSpec.dark!.backgroundOpacity = zoneHasCustomSurfaceColors(legacyZone) ? 0.78 : 0.48;
        }
        if (legacyZone.tint !== 'neutral') {
          const tintHex = ZONE_TINT_HEX[legacyZone.tint];
          effectiveSpec.light!.accentColorHex = tintHex;
          effectiveSpec.dark!.accentColorHex = tintHex;
          effectiveSpec.light!.borderColorHex = tintHex;
          effectiveSpec.dark!.borderColorHex = tintHex;
        }
      }
    }
    effectiveThemeId = 'custom';
    effectiveThemeName = 'Custom';
  }

  const modeSpec = isDark ? (effectiveSpec.dark ?? {}) : (effectiveSpec.light ?? {});
  const fallbackPalette = binding.source === 'custom'
    ? (isDark ? THEME_LUMEN.dark : THEME_LUMEN.light)
    : (isDark ? wsBase.dark : wsBase.light);

  const backgroundColorHex = normalizeHex(modeSpec.backgroundColorHex ?? fallbackPalette.panelSurfaceHex);
  const foregroundColorHex = normalizeHex(modeSpec.foregroundColorHex ?? fallbackPalette.textPrimaryHex);
  const accentColorHex = normalizeHex(modeSpec.accentColorHex ?? getIconAccentHex(fallbackPalette));
  const borderColorHex = normalizeHex(modeSpec.borderColorHex ?? fallbackPalette.borderHex);
  const materialStyle: ThemeMaterialStyle = effectiveSpec.materialStyle ?? (isZone ? 'frostedGlass' : 'cleanFlat');
  const defaultOpacity = isZone
    ? (isDark ? DEFAULT_ZONE_DARK_OPACITY : DEFAULT_ZONE_LIGHT_OPACITY)
    : defaultCardFillOpacity(materialStyle, isDark);
  const backgroundOpacity = Math.max(0, Math.min(1, modeSpec.backgroundOpacity ?? defaultOpacity));
  const blurStyle: BackdropBlurStyle = effectiveSpec.blurStyle ?? (isZone ? DEFAULT_ZONE_BLUR_STYLE : 'none');
  const blurIntensity = Math.max(0, Math.min(1, effectiveSpec.blurIntensity ?? (isZone ? DEFAULT_ZONE_BLUR_INTENSITY : 0)));
  const titleFontStyle: ThemeFontStyle = effectiveSpec.titleFontStyle ?? 'system';
  const bodyFontStyle: ThemeFontStyle = effectiveSpec.bodyFontStyle ?? 'system';
  const titleFontFamily = effectiveSpec.titleFontFamily ?? null;
  const bodyFontFamily = effectiveSpec.bodyFontFamily ?? null;

  return {
    source: binding.source,
    effectiveThemeId,
    effectiveThemeName,
    isDark,
    backgroundColorHex,
    backgroundOpacity,
    foregroundColorHex,
    accentColorHex,
    borderColorHex,
    materialStyle,
    frameStyle: effectiveSpec.frameStyle ?? 'standard',
    blurStyle,
    blurIntensity,
    borderStyle: effectiveSpec.borderStyle ?? 'solid',
    borderWidth: Math.max(0, Math.min(4, effectiveSpec.borderWidth ?? 1)),
    cornerRadius: Math.max(0, Math.min(24, effectiveSpec.cornerRadius ?? (isZone ? 12 : 10))),
    shadowStyle: effectiveSpec.shadowStyle ?? 'ambient',
    titleFontStyle,
    titleFontFamily,
    titleFontCss: resolveFontFamilyCss(titleFontStyle, titleFontFamily),
    bodyFontStyle,
    bodyFontFamily,
    bodyFontCss: resolveFontFamilyCss(bodyFontStyle, bodyFontFamily),
    hasLiveBlur: blurStyle !== 'none' && blurIntensity >= 0.01,
    isBackgroundDark: relativeLuminance(backgroundColorHex) < 0.35,
    fullSpec: effectiveSpec,
  };
}

export function resolveCardAppearance(
  card: Card,
  colorScheme: ColorSchemeMode,
  profileThemeSettings: ProfileThemeSettings,
  customThemes: readonly CustomTheme[],
  liveEditedThemeSettings?: ProfileThemeSettings | null
): ResolvedElementAppearance {
  return resolveElementAppearanceInternal({
    isZone: false,
    binding: getEffectiveCardBinding(card),
    legacyCard: card,
    colorScheme,
    profileThemeSettings,
    customThemes,
    liveEditedThemeSettings,
  });
}

export function resolveZoneAppearance(
  zone: SpatialZone,
  colorScheme: ColorSchemeMode,
  profileThemeSettings: ProfileThemeSettings,
  customThemes: readonly CustomTheme[],
  liveEditedThemeSettings?: ProfileThemeSettings | null
): ResolvedElementAppearance {
  return resolveElementAppearanceInternal({
    isZone: true,
    binding: getEffectiveZoneBinding(zone),
    legacyZone: zone,
    colorScheme,
    profileThemeSettings,
    customThemes,
    liveEditedThemeSettings,
  });
}

/**
 * Computes per-element optical blur CSS matching macOS `BackdropBlurOpticalSpec.resolveForElement`:
 * smoothly scales from ~1px at 2% (3.2px at 12% default Zone blur) up to full optical radius at 100%.
 */
export function resolveElementBackdropFilterCss(
  appearance: ResolvedElementAppearance,
  reduceTransparency: boolean,
  hasActiveWindowBackdropBlur: boolean
): string | undefined {
  if (reduceTransparency || hasActiveWindowBackdropBlur || !appearance.hasLiveBlur) {
    return undefined;
  }
  const t = Math.max(0, Math.min(1, appearance.blurIntensity));
  const full = resolveBackdropBlurFilterSpec(appearance.blurStyle, t, false, appearance.isDark);
  if (full.blurPx <= 0) return undefined;
  const lowRamp = Math.min(1, t / 0.25);
  const blurPx = Math.round(full.blurPx * (0.28 + 0.72 * lowRamp) * 10) / 10;
  const saturate = Math.round((1 + (full.saturate - 1) * lowRamp) * 100) / 100;
  return `blur(${blurPx}px) saturate(${saturate})`;
}

/**
 * Generates shared inline CSS surface styling (background, opacity, optical blur, borders,
 * all 13 `CardFrameStyle` decorations, corner radius, and elevation shadow) for Cards, Pinned Cards,
 * Spatial Zones, and live Inspector previews.
 */
export function buildElementSurfaceCss(
  appearance: ResolvedElementAppearance,
  opts: {
    isFocused?: boolean;
    isFocusedZone?: boolean;
    isHovered?: boolean;
    isMinimizedZone?: boolean;
    includeShadow?: boolean;
    reduceTransparency?: boolean;
    hasActiveWindowBackdropBlur?: boolean;
    highContrast?: boolean;
  } = {}
): React.CSSProperties {
  const {
    isFocused = false,
    isFocusedZone = false,
    isHovered = false,
    isMinimizedZone = false,
    includeShadow = true,
    reduceTransparency = false,
    hasActiveWindowBackdropBlur = false,
    highContrast = false,
  } = opts;

  const effectiveOpacity = reduceTransparency
    ? 0.98
    : isMinimizedZone
      ? Math.min(1, Math.max(appearance.backgroundOpacity + 0.14, 0.22))
      : appearance.backgroundOpacity;

  const bgFill =
    effectiveOpacity >= 0.995
      ? appearance.backgroundColorHex
      : hexToRgba(appearance.backgroundColorHex, effectiveOpacity);

  const strokeColor = highContrast ? appearance.foregroundColorHex : appearance.borderColorHex;
  const bw = highContrast ? Math.max(1.5, appearance.borderWidth) : appearance.borderWidth;

  let border = 'none';
  if (isFocusedZone) {
    border = `1.5px dashed ${appearance.accentColorHex}`;
  } else if (appearance.borderStyle !== 'none' && bw > 0) {
    if (appearance.borderStyle === 'dashed') {
      border = `${bw}px dashed ${strokeColor}`;
    } else if (appearance.borderStyle === 'double') {
      border = `${Math.max(3, bw + 1.5)}px double ${strokeColor}`;
    } else {
      border = `${bw}px solid ${strokeColor}`;
    }
  }

  const shadows: string[] = [];
  if (appearance.borderStyle === 'accentRail') {
    shadows.push(`inset 3px 0 0 0 ${appearance.accentColorHex}`);
  }

  // Frame-specific lightweight CSS border & inset accents (13 Desktop Theme Study styles)
  const isDarkFace = appearance.isBackgroundDark;
  switch (appearance.frameStyle) {
    case 'spectralRim':
      shadows.push(`0 0 0 1.5px ${hexToRgba(appearance.accentColorHex, isDarkFace ? 0.62 : 0.45)}`);
      break;
    case 'cutMetal':
      shadows.push(
        `inset 0 2px 0 ${isDarkFace ? 'rgba(255,255,255,0.22)' : 'rgba(255,255,255,0.92)'}`,
        `inset 0 -3px 0 ${isDarkFace ? 'rgba(0,0,0,0.52)' : 'rgba(0,0,0,0.22)'}`
      );
      break;
    case 'boundLeaf':
      shadows.push(
        `inset 3px 0 0 ${appearance.accentColorHex}`,
        `0 2px 0 ${hexToRgba(strokeColor, 0.65)}`
      );
      break;
    case 'ticketMark':
      shadows.push(`inset -18px 0 0 -15px ${appearance.accentColorHex}`);
      break;
    case 'draftingSheet':
      shadows.push(`inset 0 0 0 1px ${hexToRgba(strokeColor, 0.45)}`);
      break;
    case 'photoMount':
      shadows.push(`inset 0 0 0 2px ${hexToRgba(strokeColor, 0.72)}`);
      break;
    case 'keycapBevel':
      shadows.push(
        `inset 0 2px 3px ${isDarkFace ? 'rgba(255,255,255,0.14)' : 'rgba(255,255,255,0.75)'}`,
        `inset 0 -3px 0 ${hexToRgba(strokeColor, isDarkFace ? 0.6 : 0.42)}`
      );
      break;
    case 'decoDouble':
      shadows.push(`inset 0 0 0 3px ${appearance.backgroundColorHex}`, `inset 0 0 0 4px ${hexToRgba(strokeColor, 0.7)}`);
      break;
    case 'steppedShell':
      shadows.push(`inset 0 -4px 0 ${hexToRgba(strokeColor, 0.82)}`);
      break;
    case 'recessedBay':
      shadows.push(
        `inset 0 3px 5px ${isDarkFace ? 'rgba(0,0,0,0.45)' : 'rgba(0,0,0,0.16)'}`,
        `inset 0 -1px 0 ${isDarkFace ? 'rgba(255,255,255,0.16)' : 'rgba(255,255,255,0.7)'}`
      );
      break;
    case 'inkedHalftone':
      if (appearance.borderStyle === 'solid' && bw < 2) {
        border = `2px solid ${strokeColor}`;
      }
      break;
    case 'seaGlass':
      shadows.push(
        `inset 2px 1px 4px ${isDarkFace ? 'rgba(200,255,245,0.28)' : 'rgba(255,255,255,0.85)'}`,
        `inset -2px -2px 4px ${hexToRgba(strokeColor, 0.3)}`
      );
      break;
    default:
      break;
  }

  if (includeShadow) {
    if (appearance.shadowStyle === 'crispOffset') {
      const d = isFocused ? 4 : 3;
      shadows.push(`${d}px ${d}px 0 ${hexToRgba(strokeColor, appearance.isDark ? 0.52 : 0.32)}`);
    } else if (appearance.shadowStyle === 'none' && !isFocused) {
      // flat
    } else if (isFocused) {
      shadows.push(
        appearance.isDark
          ? '0 3px 6px rgba(0,0,0,0.42), 0 12px 26px rgba(0,0,0,0.62)'
          : '0 3px 6px rgba(0,0,0,0.16), 0 12px 26px rgba(0,0,0,0.30)'
      );
    } else if (appearance.shadowStyle === 'elevated') {
      shadows.push(
        appearance.isDark
          ? `0 ${isHovered ? 12 : 8}px ${isHovered ? 26 : 18}px rgba(0,0,0,${isHovered ? 0.52 : 0.38})`
          : `0 ${isHovered ? 10 : 7}px ${isHovered ? 24 : 16}px rgba(0,0,0,${isHovered ? 0.24 : 0.16})`
      );
    } else {
      shadows.push(
        appearance.isDark
          ? `0 ${isHovered ? 8 : 4}px ${isHovered ? 18 : 10}px rgba(0,0,0,${isHovered ? 0.42 : 0.26})`
          : `0 ${isHovered ? 8 : 4}px ${isHovered ? 18 : 10}px rgba(0,0,0,${isHovered ? 0.18 : 0.10})`
      );
    }
  }

  const backdropFilter = resolveElementBackdropFilterCss(
    appearance,
    reduceTransparency,
    hasActiveWindowBackdropBlur
  );

  return {
    background: bgFill,
    color: appearance.foregroundColorHex,
    border,
    borderRadius: appearance.cornerRadius,
    boxShadow: shadows.length > 0 ? shadows.join(', ') : 'none',
    backdropFilter,
    WebkitBackdropFilter: backdropFilter,
    fontFamily: appearance.bodyFontCss,
  };
}

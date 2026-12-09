// Applies the active Summon dual-mode theme + Reading Text Scale CSS custom properties cleanly.

import React, { createContext, useContext, useEffect, useMemo } from 'react';
import { hexToRgba } from '../../shared/colorPalette';
import {
  ColorSchemeMode,
  FONT_FAMILY_MAP,
  ResolvedTheme,
  getIconAccentHex,
  getThemeById,
  resolveTheme,
  supportsPointerSheen,
} from '../../shared/themes';
import {
  PortableSettings,
  ProfileThemeSettings,
  READING_TEXT_SCALE_MULTIPLIER,
  profileThemeSettingsFromPortable,
} from '../../shared/types';

const ThemeContext = createContext<ResolvedTheme | null>(null);

export interface ThemeProviderProps {
  settings: PortableSettings;
  themeSettings?: ProfileThemeSettings;
  systemColorScheme: ColorSchemeMode;
  reduceTransparency?: boolean;
  highContrast?: boolean;
  children: React.ReactNode;
}

export const ThemeProvider: React.FC<ThemeProviderProps> = ({
  settings,
  themeSettings,
  systemColorScheme,
  reduceTransparency = false,
  highContrast = false,
  children,
}) => {
  const effectiveThemeSettings = useMemo(
    () => themeSettings ?? profileThemeSettingsFromPortable(settings),
    [themeSettings, settings]
  );

  const resolved = useMemo(() => {
    const colorScheme: ColorSchemeMode =
      settings.appearancePreference === 'system'
        ? systemColorScheme
        : settings.appearancePreference;
    const base = getThemeById(effectiveThemeSettings.themeId, settings.customThemes);
    return resolveTheme(
      base,
      colorScheme,
      effectiveThemeSettings.surfaceEffect,
      effectiveThemeSettings.themeOverrides
    );
  }, [
    settings.appearancePreference,
    settings.customThemes,
    effectiveThemeSettings.themeId,
    effectiveThemeSettings.surfaceEffect,
    effectiveThemeSettings.themeOverrides,
    systemColorScheme,
  ]);

  useEffect(() => {
    const root = document.documentElement;
    const { palette, theme } = resolved;
    const scale = READING_TEXT_SCALE_MULTIPLIER[settings.readingTextScale] ?? 1.0;

    const iconAccent = getIconAccentHex(palette);
    root.style.setProperty('--bg-panel', palette.panelSurfaceHex);
    root.style.setProperty('--bg-panel-glass', hexToRgba(palette.panelSurfaceHex, reduceTransparency ? 0.98 : 0.86));
    root.style.setProperty('--bg-header', palette.panelHeaderHex);
    root.style.setProperty('--bg-input', palette.inputBackgroundHex);
    root.style.setProperty('--bg-subtle', palette.subtleFillHex);
    root.style.setProperty('--border', palette.borderHex);
    root.style.setProperty('--border-strong', palette.strongBorderHex);
    root.style.setProperty('--text-primary', palette.textPrimaryHex);
    root.style.setProperty('--text-secondary', palette.textSecondaryHex);
    root.style.setProperty('--text-tertiary', palette.textTertiaryHex);
    root.style.setProperty('--accent', palette.accentHex);
    root.style.setProperty('--accent-text', palette.accentTextHex);
    root.style.setProperty('--icon-accent', iconAccent);
    root.style.setProperty('--icon-accent-soft', hexToRgba(iconAccent, resolved.isDark ? 0.16 : 0.08));
    root.style.setProperty('--icon-accent-border', hexToRgba(iconAccent, resolved.isDark ? 0.42 : 0.34));
    root.style.setProperty('--glass-tint', hexToRgba(palette.glassTintHex, resolved.isDark ? 0.16 : 0.22));
    root.style.setProperty('--grid-dot', palette.gridDotHex);
    root.style.setProperty('--shadow-opacity', String(palette.shadowOpacity));
    root.style.setProperty('--radius-panel', `${theme.traits.panelCornerRadius}px`);
    root.style.setProperty('--radius-card', `${theme.traits.cardCornerRadius}px`);
    root.style.setProperty('--radius-control', `${theme.traits.controlCornerRadius}px`);
    root.style.setProperty('--radius-well', '8px');
    root.style.setProperty('--radius-chip', '6px');
    root.style.setProperty('--radius-hud', '12px');
    root.style.setProperty('--border-width', `${highContrast ? Math.max(1.5, theme.traits.borderWidth) : theme.traits.borderWidth}px`);
    root.style.setProperty('--font-title', theme.traits.customTitleFontFamily ?? FONT_FAMILY_MAP[theme.traits.titleFont]);
    root.style.setProperty('--font-body', theme.traits.customBodyFontFamily ?? FONT_FAMILY_MAP[theme.traits.bodyFont]);
    root.style.setProperty('--font-mono', "'Geist Mono', 'JetBrains Mono', ui-monospace, monospace");
    root.style.setProperty('--font-brand', "'Space Grotesk', 'Geist', system-ui, sans-serif");
    root.style.setProperty('--title-weight', String(theme.traits.titleWeight ?? 600));
    root.style.setProperty('--text-scale', String(scale));
    root.style.setProperty('--glow-color', effectiveThemeSettings.runningGlowColorHex);
    root.style.setProperty('--glow-color-soft', hexToRgba(effectiveThemeSettings.runningGlowColorHex, 0.38));
    // Elevated Dark-mode tooltip surface matching macOS `SummonTooltipBubbleContent`
    root.style.setProperty('--tip-bg', resolved.isDark ? '#1C1F26' : '#0E0F12');
    root.style.setProperty('--tip-border', resolved.isDark ? '#343946' : 'rgba(255, 255, 255, 0.14)');
    const prefersReducedMotion =
      typeof window !== 'undefined' && typeof window.matchMedia === 'function'
        ? window.matchMedia('(prefers-reduced-motion: reduce)').matches
        : false;
    root.dataset.colorScheme = resolved.colorScheme;
    root.dataset.materialStyle = resolved.effectiveMaterialStyle;
    root.dataset.pointerSheen =
      supportsPointerSheen(resolved.effectiveMaterialStyle) && !reduceTransparency && !prefersReducedMotion
        ? 'true'
        : 'false';
    root.dataset.reduceTransparency = reduceTransparency ? 'true' : 'false';
    root.dataset.highContrast = highContrast ? 'true' : 'false';
  }, [resolved, settings.readingTextScale, effectiveThemeSettings.runningGlowColorHex, reduceTransparency, highContrast]);

  return <ThemeContext.Provider value={resolved}>{children}</ThemeContext.Provider>;
};

export function useResolvedTheme(): ResolvedTheme {
  const ctx = useContext(ThemeContext);
  if (!ctx) {
    throw new Error('useResolvedTheme must be used inside ThemeProvider');
  }
  return ctx;
}

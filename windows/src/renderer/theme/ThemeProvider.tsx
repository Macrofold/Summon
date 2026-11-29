// Applies the active Summon dual-mode theme + Reading Text Scale CSS custom properties cleanly.

import React, { createContext, useContext, useEffect, useMemo } from 'react';
import { hexToRgba } from '../../shared/colorPalette';
import {
  ColorSchemeMode,
  FONT_FAMILY_MAP,
  ResolvedTheme,
  getThemeById,
  resolveTheme,
} from '../../shared/themes';
import { PortableSettings, READING_TEXT_SCALE_MULTIPLIER } from '../../shared/types';

const ThemeContext = createContext<ResolvedTheme | null>(null);

export interface ThemeProviderProps {
  settings: PortableSettings;
  systemColorScheme: ColorSchemeMode;
  children: React.ReactNode;
}

export const ThemeProvider: React.FC<ThemeProviderProps> = ({
  settings,
  systemColorScheme,
  children,
}) => {
  const resolved = useMemo(() => {
    const colorScheme: ColorSchemeMode =
      settings.appearancePreference === 'system'
        ? systemColorScheme
        : settings.appearancePreference;
    const base = getThemeById(settings.themeId, settings.customThemes);
    return resolveTheme(base, colorScheme, settings.surfaceEffect, settings.themeOverrides);
  }, [
    settings.appearancePreference,
    settings.themeId,
    settings.customThemes,
    settings.surfaceEffect,
    settings.themeOverrides,
    systemColorScheme,
  ]);

  useEffect(() => {
    const root = document.documentElement;
    const { palette, theme } = resolved;
    const scale = READING_TEXT_SCALE_MULTIPLIER[settings.readingTextScale] ?? 1.0;

    root.style.setProperty('--bg-panel', palette.panelSurfaceHex);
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
    root.style.setProperty('--grid-dot', palette.gridDotHex);
    root.style.setProperty('--shadow-opacity', String(palette.shadowOpacity));
    root.style.setProperty('--radius-panel', `${theme.traits.panelCornerRadius}px`);
    root.style.setProperty('--radius-card', `${theme.traits.cardCornerRadius}px`);
    root.style.setProperty('--radius-control', `${theme.traits.controlCornerRadius}px`);
    root.style.setProperty('--border-width', `${theme.traits.borderWidth}px`);
    root.style.setProperty('--font-title', FONT_FAMILY_MAP[theme.traits.titleFont]);
    root.style.setProperty('--font-body', FONT_FAMILY_MAP[theme.traits.bodyFont]);
    root.style.setProperty('--text-scale', String(scale));
    root.style.setProperty('--glow-color', settings.runningGlowColorHex);
    root.style.setProperty('--glow-color-soft', hexToRgba(settings.runningGlowColorHex, 0.38));
    root.dataset.colorScheme = resolved.colorScheme;
  }, [resolved, settings.readingTextScale, settings.runningGlowColorHex]);

  return <ThemeContext.Provider value={resolved}>{children}</ThemeContext.Provider>;
};

export function useResolvedTheme(): ResolvedTheme {
  const ctx = useContext(ThemeContext);
  if (!ctx) {
    throw new Error('useResolvedTheme must be used inside ThemeProvider');
  }
  return ctx;
}

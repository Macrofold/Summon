// Shared Inspector form sections reused across Cards, Spatial Zones, and future canvas elements:
// Identity (Title + Description), full-header clickable CollapsibleSection, and Light/Dark Color Appearance.

import React from 'react';
import {
  ALL_CARD_COLOR_PRESETS_WITH_DEFAULT,
  CardColorPreset,
  PRESET_THEME_DEFAULT,
  isLowContrast,
} from '../../../shared/colorPalette';
import { ResolvedTheme } from '../../../shared/themes';
import { IconGlyph } from '../../components/IconGlyph';

export interface ElementIdentitySectionProps {
  titleLabel?: string;
  titlePlaceholder: string;
  titleValue: string;
  onTitleChange: (value: string) => void;
  onTitleFocus?: () => void;
  onTitleBlur?: () => void;
  descriptionLabel?: string;
  descriptionPlaceholder: string;
  descriptionValue: string;
  onDescriptionChange: (value: string) => void;
  multilineDescription?: boolean;
}

export const ElementIdentitySection: React.FC<ElementIdentitySectionProps> = ({
  titleLabel = 'Title (optional)',
  titlePlaceholder,
  titleValue,
  onTitleChange,
  onTitleFocus,
  onTitleBlur,
  descriptionLabel = 'Description (optional hover preview & search)',
  descriptionPlaceholder,
  descriptionValue,
  onDescriptionChange,
  multilineDescription = false,
}) => (
  <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
    <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
      <span style={{ fontSize: 11.5, fontWeight: 600, color: 'var(--text-secondary)' }}>
        {titleLabel}
      </span>
      <input
        className="summon-input"
        value={titleValue}
        onFocus={onTitleFocus}
        onBlur={onTitleBlur}
        onChange={(e) => onTitleChange(e.target.value)}
        placeholder={titlePlaceholder}
      />
    </label>

    <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
      <span style={{ fontSize: 11.5, fontWeight: 600, color: 'var(--text-secondary)' }}>
        {descriptionLabel}
      </span>
      {multilineDescription ? (
        <textarea
          className="summon-input"
          rows={2}
          value={descriptionValue}
          onChange={(e) => onDescriptionChange(e.target.value)}
          placeholder={descriptionPlaceholder}
          style={{ resize: 'vertical', minHeight: 54 }}
        />
      ) : (
        <input
          className="summon-input"
          value={descriptionValue}
          onChange={(e) => onDescriptionChange(e.target.value)}
          placeholder={descriptionPlaceholder}
        />
      )}
    </label>
  </div>
);

export interface CollapsibleSectionProps {
  title: string;
  iconName?: string;
  expanded: boolean;
  onToggle: () => void;
  topBorder?: boolean;
  children: React.ReactNode;
}

/** Full-width clickable accordion header (never requires clicking a tiny chevron). */
export const CollapsibleSection: React.FC<CollapsibleSectionProps> = ({
  title,
  iconName,
  expanded,
  onToggle,
  topBorder = true,
  children,
}) => (
  <div
    style={{
      borderTop: topBorder ? '1px solid var(--border)' : undefined,
      paddingTop: topBorder ? 10 : 0,
      display: 'flex',
      flexDirection: 'column',
      gap: 10,
    }}
  >
    <button
      type="button"
      className="summon-btn"
      aria-expanded={expanded}
      onClick={onToggle}
      style={{
        width: '100%',
        justifyContent: 'space-between',
        padding: '6px 10px',
        fontSize: 12,
        background: 'var(--bg-subtle)',
      }}
    >
      <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, fontWeight: 600 }}>
        {iconName && <IconGlyph lucideName={iconName} size={13} />}
        {title}
      </span>
      <IconGlyph lucideName={expanded ? 'ChevronUp' : 'ChevronDown'} size={13} />
    </button>
    {expanded && children}
  </div>
);

export interface SurfaceColorPatch {
  backgroundColorHex?: string | null;
  foregroundColorHex?: string | null;
  darkBackgroundColorHex?: string | null;
  darkForegroundColorHex?: string | null;
  colorPresetId?: string | null;
}

export interface ElementColorAppearanceSectionProps {
  colorPresetId: string | null | undefined;
  resolvedColors: { backgroundHex: string; foregroundHex: string };
  resolvedTheme: ResolvedTheme;
  /** When true, picking `Default` clears custom color hexes back to `null` (used by Spatial Zones). */
  clearCustomColorsOnThemeDefault?: boolean;
  onPatchColors: (patch: SurfaceColorPatch) => void;
}

export const ElementColorAppearanceSection: React.FC<ElementColorAppearanceSectionProps> = ({
  colorPresetId,
  resolvedColors,
  resolvedTheme,
  clearCustomColorsOnThemeDefault = false,
  onPatchColors,
}) => {
  const lowContrast = isLowContrast(resolvedColors.foregroundHex, resolvedColors.backgroundHex);
  const isCurrentlyThemeDefault =
    colorPresetId === PRESET_THEME_DEFAULT.id ||
    (clearCustomColorsOnThemeDefault && !colorPresetId);

  const handleSelectPreset = (preset: CardColorPreset) => {
    const isThemeDefault = preset.id === PRESET_THEME_DEFAULT.id;
    if (isThemeDefault && clearCustomColorsOnThemeDefault) {
      onPatchColors({
        backgroundColorHex: null,
        foregroundColorHex: null,
        darkBackgroundColorHex: null,
        darkForegroundColorHex: null,
        colorPresetId: PRESET_THEME_DEFAULT.id,
      });
      return;
    }
    onPatchColors({
      backgroundColorHex: preset.backgroundHex,
      foregroundColorHex: preset.foregroundHex,
      darkBackgroundColorHex: isThemeDefault ? null : (preset.darkBackgroundHex ?? null),
      darkForegroundColorHex: isThemeDefault ? null : (preset.darkForegroundHex ?? null),
      colorPresetId: preset.id,
    });
  };

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, alignItems: 'center' }}>
        {ALL_CARD_COLOR_PRESETS_WITH_DEFAULT.map((preset) => {
          const isThemeDefault = preset.id === PRESET_THEME_DEFAULT.id;
          const selected = isThemeDefault
            ? isCurrentlyThemeDefault
            : colorPresetId === preset.id;
          const swatchBg = isThemeDefault
            ? resolvedTheme.palette.panelSurfaceHex
            : resolvedTheme.isDark
              ? (preset.darkBackgroundHex ?? preset.backgroundHex)
              : preset.backgroundHex;
          const swatchFg = isThemeDefault
            ? resolvedTheme.palette.textPrimaryHex
            : resolvedTheme.isDark
              ? (preset.darkForegroundHex ?? preset.foregroundHex)
              : preset.foregroundHex;
          return (
            <button
              key={preset.id}
              type="button"
              title={isThemeDefault ? 'Default (follows profile theme)' : preset.name}
              onClick={() => handleSelectPreset(preset)}
              style={{
                minWidth: isThemeDefault ? 54 : 24,
                height: 24,
                padding: isThemeDefault ? '0 7px' : 0,
                borderRadius: 7,
                background: swatchBg,
                border: selected ? '2px solid var(--accent)' : '1px solid var(--border-strong)',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                color: swatchFg,
                fontSize: 10,
                fontWeight: 700,
              }}
            >
              {isThemeDefault ? 'Default' : 'A'}
            </button>
          );
        })}

        <label style={{ display: 'inline-flex', alignItems: 'center', gap: 4, fontSize: 11, marginLeft: 4 }}>
          {resolvedTheme.isDark ? 'Dark BG' : 'Light BG'}
          <input
            type="color"
            value={resolvedColors.backgroundHex}
            onChange={(e) => {
              const wasDefault = isCurrentlyThemeDefault;
              onPatchColors(
                resolvedTheme.isDark
                  ? {
                      ...(wasDefault
                        ? {
                            backgroundColorHex: resolvedTheme.theme.light.panelSurfaceHex,
                            foregroundColorHex: resolvedTheme.theme.light.textPrimaryHex,
                          }
                        : {}),
                      darkBackgroundColorHex: e.target.value,
                      colorPresetId: null,
                    }
                  : {
                      ...(wasDefault ? { foregroundColorHex: resolvedTheme.theme.light.textPrimaryHex } : {}),
                      backgroundColorHex: e.target.value,
                      colorPresetId: null,
                    }
              );
            }}
            style={{ width: 22, height: 22, border: 'none', background: 'transparent', padding: 0 }}
          />
        </label>

        <label style={{ display: 'inline-flex', alignItems: 'center', gap: 4, fontSize: 11 }}>
          {resolvedTheme.isDark ? 'Dark Text' : 'Light Text'}
          <input
            type="color"
            value={resolvedColors.foregroundHex}
            onChange={(e) => {
              const wasDefault = isCurrentlyThemeDefault;
              onPatchColors(
                resolvedTheme.isDark
                  ? {
                      ...(wasDefault
                        ? {
                            backgroundColorHex: resolvedTheme.theme.light.panelSurfaceHex,
                            foregroundColorHex: resolvedTheme.theme.light.textPrimaryHex,
                            darkBackgroundColorHex: resolvedTheme.theme.dark.panelSurfaceHex,
                          }
                        : {}),
                      darkForegroundColorHex: e.target.value,
                      colorPresetId: null,
                    }
                  : {
                      ...(wasDefault ? { backgroundColorHex: resolvedTheme.theme.light.panelSurfaceHex } : {}),
                      foregroundColorHex: e.target.value,
                      colorPresetId: null,
                    }
              );
            }}
            style={{ width: 22, height: 22, border: 'none', background: 'transparent', padding: 0 }}
          />
        </label>
      </div>

      {lowContrast && (
        <div style={{ fontSize: 11.5, color: '#fbbf24' }}>
          Low text contrast (&lt; 4.5:1 WCAG AA). Consider choosing a darker ink or lighter background.
        </div>
      )}
    </div>
  );
};

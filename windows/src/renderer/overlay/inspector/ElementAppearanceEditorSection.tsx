// Shared 3-state Appearance Source selector (`Workspace Theme` | `Theme` | `Custom`) and composable
// Light/Dark appearance knobs editor reused across Card Editor, Zone Editor, and Theme Studio (Cards & Zones tabs).
// Mirrors macOS `Summon/Views/Inspector/ElementAppearanceEditorSection.swift` 1:1.

import React, { useMemo, useState } from 'react';
import {
  CARD_COLOR_PRESETS,
  CardColorPreset,
  PRESET_THEME_DEFAULT,
  isLowContrast,
} from '../../../shared/colorPalette';
import {
  CARD_FRAME_STYLES,
  ResolvedElementAppearance,
  SURFACE_BORDER_STYLES,
  SURFACE_FONT_FAMILIES,
  SURFACE_SHADOW_STYLES,
  mergeComponentAppearanceSpec,
} from '../../../shared/elementAppearance';
import {
  ALL_BACKDROP_BLUR_STYLES,
  ALL_MATERIAL_STYLES,
  BACKDROP_BLUR_META,
  CLASSIC_THEMES,
  LUMEN_THEMES,
  MATERIAL_STYLE_LABELS,
  STUDIO_CRAFT_THEMES,
  getThemeById,
} from '../../../shared/themes';
import {
  BackdropBlurStyle,
  CardFrameStyle,
  ComponentAppearanceSpec,
  CustomTheme,
  ElementAppearanceConfig,
  ProfileThemeSettings,
  SurfaceBorderStyle,
  SurfaceModeAppearance,
  SurfaceShadowStyle,
  ThemeFontStyle,
  ThemeMaterialStyle,
  formatIso8601UtcSeconds,
  newUpperUUID,
} from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';

const FONT_STYLE_OPTIONS: ReadonlyArray<{ id: ThemeFontStyle; label: string }> = [
  { id: 'system', label: 'System Sans' },
  { id: 'serif', label: 'System Serif' },
  { id: 'rounded', label: 'System Rounded' },
  { id: 'monospaced', label: 'System Monospace' },
];

export function cloneComponentAppearanceSpec(spec: ComponentAppearanceSpec): ComponentAppearanceSpec {
  return {
    ...spec,
    light: spec.light ? { ...spec.light } : {},
    dark: spec.dark ? { ...spec.dark } : {},
  };
}

/**
 * Snapshots the element's current resolved Light+Dark appearance and applies `mutator`,
 * guaranteeing zero visual jump on the first custom tweak and total isolation from future workspace theme changes.
 */
export function buildMutatedCustomAppearance(
  current: ResolvedElementAppearance,
  mutator: (draft: ComponentAppearanceSpec) => void
): {
  appearance: ElementAppearanceConfig;
  legacyColors: {
    backgroundColorHex: string;
    foregroundColorHex: string;
    darkBackgroundColorHex: string | null;
    darkForegroundColorHex: string | null;
    colorPresetId: string | null;
  };
  legacyZoneSurfaceStyle: 'frosted_blur' | 'clean_flat';
} {
  const draft = cloneComponentAppearanceSpec(current.fullSpec);
  mutator(draft);
  const hasBlur = (draft.blurStyle ?? 'none') !== 'none' && (draft.blurIntensity ?? 0) >= 0.01;
  return {
    appearance: {
      source: 'custom',
      themeId: null,
      customStyle: draft,
    },
    legacyColors: {
      backgroundColorHex: draft.light?.backgroundColorHex ?? current.backgroundColorHex,
      foregroundColorHex: draft.light?.foregroundColorHex ?? current.foregroundColorHex,
      darkBackgroundColorHex: draft.dark?.backgroundColorHex ?? null,
      darkForegroundColorHex: draft.dark?.foregroundColorHex ?? null,
      colorPresetId: null,
    },
    legacyZoneSurfaceStyle: hasBlur ? 'frosted_blur' : 'clean_flat',
  };
}

export interface ElementAppearanceSourceBarProps {
  binding: ElementAppearanceConfig;
  resolved: ResolvedElementAppearance;
  profileTheme: ProfileThemeSettings;
  customThemes: readonly CustomTheme[];
  isZone: boolean;
  onSelectWorkspaceTheme: () => void;
  onSelectThemeId: (themeId: string) => void;
  onSaveAsCustomTheme: (theme: CustomTheme) => void;
}

export const ElementAppearanceSourceBar: React.FC<ElementAppearanceSourceBarProps> = ({
  binding,
  resolved,
  profileTheme,
  customThemes,
  isZone,
  onSelectWorkspaceTheme,
  onSelectThemeId,
  onSaveAsCustomTheme,
}) => {
  const [savingTheme, setSavingTheme] = useState(false);
  const [themeNameDraft, setThemeNameDraft] = useState('');

  const workspaceThemeName = useMemo(() => {
    const custom = customThemes.find((t) => t.id === profileTheme.themeId);
    if (custom) return custom.name;
    return getThemeById(profileTheme.themeId).name;
  }, [customThemes, profileTheme.themeId]);

  const selectValue =
    binding.source === 'workspace'
      ? '__workspace__'
      : binding.source === 'theme'
        ? (binding.themeId ?? '__workspace__')
        : '__custom__';

  const statusText =
    binding.source === 'workspace'
      ? `Following Workspace (${workspaceThemeName})`
      : binding.source === 'theme'
        ? `Theme: ${resolved.effectiveThemeName}`
        : 'Custom Appearance (independent of workspace theme)';

  const handleConfirmSaveTheme = () => {
    const trimmed = themeNameDraft.trim();
    if (!trimmed) return;
    const now = formatIso8601UtcSeconds();
    const baseTheme = getThemeById(profileTheme.themeId, customThemes);
    const baseId = customThemes.find((t) => t.id === profileTheme.themeId)?.baseThemeId ?? baseTheme.id;
    const spec = cloneComponentAppearanceSpec(resolved.fullSpec);
    const customTheme: CustomTheme = {
      id: `custom-${newUpperUUID()}`,
      name: trimmed,
      baseThemeId: baseId,
      surfaceEffect: spec.materialStyle ?? profileTheme.surfaceEffect,
      backdropBlurStyle: profileTheme.backdropBlurStyle,
      backdropBlurIntensity: profileTheme.backdropBlurIntensity,
      backdropTintLight: profileTheme.backdropTintLight,
      backdropTintDark: profileTheme.backdropTintDark,
      runningGlowColorHex: profileTheme.runningGlowColorHex,
      overrides: {
        ...profileTheme.themeOverrides,
        ...(isZone ? { zoneDefaults: spec } : { cardDefaults: spec }),
      },
      createdAt: now,
      updatedAt: now,
    };
    onSaveAsCustomTheme(customTheme);
    setSavingTheme(false);
    setThemeNameDraft('');
  };

  return (
    <div
      style={{
        display: 'flex',
        flexDirection: 'column',
        gap: 7,
        padding: 9,
        borderRadius: 9,
        background: 'var(--bg-subtle)',
        border: '1px solid var(--border)',
      }}
    >
      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 6, flexWrap: 'wrap' }}>
        <span
          style={{
            display: 'inline-flex',
            alignItems: 'center',
            gap: 5,
            fontSize: 11,
            fontWeight: 600,
            color: binding.source === 'custom' ? 'var(--accent)' : 'var(--text-secondary)',
          }}
        >
          <IconGlyph
            lucideName={binding.source === 'custom' ? 'Sparkles' : binding.source === 'theme' ? 'Palette' : 'Layers'}
            size={12}
          />
          {statusText}
        </span>

        <div style={{ display: 'flex', alignItems: 'center', gap: 5 }}>
          {binding.source === 'custom' && !savingTheme && (
            <button
              type="button"
              className="summon-btn"
              style={{ padding: '2px 8px', fontSize: 11 }}
              onClick={() => {
                setThemeNameDraft(`${workspaceThemeName} Custom`);
                setSavingTheme(true);
              }}
            >
              Save as Theme…
            </button>
          )}
          {binding.source !== 'workspace' && (
            <button
              type="button"
              className="summon-btn"
              style={{ padding: '2px 8px', fontSize: 11 }}
              onClick={onSelectWorkspaceTheme}
              title="Reset to follow the active workspace theme"
            >
              <IconGlyph lucideName="RotateCcw" size={11} />
              Workspace Theme
            </button>
          )}
        </div>
      </div>

      {/* Theme Picker Dropdown (Workspace Theme / My Themes / Lumen / Studio Craft / Classic) */}
      <label style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: 11.5 }}>
        <span style={{ color: 'var(--text-secondary)', fontWeight: 600, flexShrink: 0 }}>Theme</span>
        <select
          className="summon-input"
          aria-label="Element theme source"
          value={selectValue}
          onChange={(e) => {
            const val = e.target.value;
            if (val === '__workspace__') {
              onSelectWorkspaceTheme();
            } else if (val !== '__custom__') {
              onSelectThemeId(val);
            }
          }}
          style={{ flex: 1, padding: '4px 8px', fontSize: 12 }}
        >
          <option value="__workspace__">Workspace Theme ({workspaceThemeName})</option>
          {binding.source === 'custom' && <option value="__custom__">Custom Appearance</option>}
          {customThemes.length > 0 && (
            <optgroup label={`My Themes (${customThemes.length})`}>
              {customThemes.map((ct) => (
                <option key={ct.id} value={ct.id}>
                  {ct.name}
                </option>
              ))}
            </optgroup>
          )}
          <optgroup label={`Lumen (${LUMEN_THEMES.length})`}>
            {LUMEN_THEMES.map((t) => (
              <option key={t.id} value={t.id}>
                {t.name}
              </option>
            ))}
          </optgroup>
          <optgroup label={`Studio Craft (${STUDIO_CRAFT_THEMES.length})`}>
            {STUDIO_CRAFT_THEMES.map((t) => (
              <option key={t.id} value={t.id}>
                {t.name}
              </option>
            ))}
          </optgroup>
          <optgroup label={`Classic (${CLASSIC_THEMES.length})`}>
            {CLASSIC_THEMES.map((t) => (
              <option key={t.id} value={t.id}>
                {t.name}
              </option>
            ))}
          </optgroup>
        </select>
      </label>

      {savingTheme && (
        <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
          <input
            className="summon-input"
            autoFocus
            value={themeNameDraft}
            onChange={(e) => setThemeNameDraft(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') handleConfirmSaveTheme();
              if (e.key === 'Escape') {
                e.stopPropagation();
                setSavingTheme(false);
              }
            }}
            placeholder="New theme name…"
            style={{ flex: 1, padding: '4px 8px', fontSize: 12 }}
          />
          <button
            type="button"
            className="summon-btn primary"
            style={{ padding: '4px 10px', fontSize: 11.5 }}
            disabled={!themeNameDraft.trim()}
            onClick={handleConfirmSaveTheme}
          >
            Save
          </button>
          <button
            type="button"
            className="summon-btn"
            style={{ padding: '4px 8px', fontSize: 11.5 }}
            onClick={() => setSavingTheme(false)}
          >
            Cancel
          </button>
        </div>
      )}
    </div>
  );
};

export interface AppearanceKnobsEditorProps {
  spec: ComponentAppearanceSpec;
  defaultScheme: 'light' | 'dark';
  isZone?: boolean;
  /** Optional quick reset button (used inside Theme Studio Cards/Zones tabs). */
  onResetDefaults?: () => void;
  onMutateSpec: (mutator: (draft: ComponentAppearanceSpec) => void) => void;
}

export const AppearanceKnobsEditor: React.FC<AppearanceKnobsEditorProps> = ({
  spec,
  defaultScheme,
  isZone = false,
  onResetDefaults,
  onMutateSpec,
}) => {
  const [editScheme, setEditScheme] = useState<'light' | 'dark'>(defaultScheme);
  const [surfaceOpen, setSurfaceOpen] = useState(false);
  const [fontsOpen, setFontsOpen] = useState(false);

  const modeSpec: SurfaceModeAppearance = editScheme === 'dark' ? (spec.dark ?? {}) : (spec.light ?? {});
  const bgHex = modeSpec.backgroundColorHex ?? (editScheme === 'dark' ? '#16181D' : '#FFFFFF');
  const fgHex = modeSpec.foregroundColorHex ?? (editScheme === 'dark' ? '#F3F5F8' : '#0E0F12');
  const accentHex = modeSpec.accentColorHex ?? (editScheme === 'dark' ? '#818CF8' : '#4B55C8');
  const borderHex = modeSpec.borderColorHex ?? (editScheme === 'dark' ? '#2A2F3A' : '#E2E4E9');
  const bgOpacity = modeSpec.backgroundOpacity ?? (isZone ? (editScheme === 'dark' ? 0.05 : 0.06) : 1);

  const blurStyle: BackdropBlurStyle = spec.blurStyle ?? (isZone ? 'clearFrost' : 'none');
  const blurIntensity = blurStyle === 'none' ? 0 : (spec.blurIntensity ?? (isZone ? 0.12 : 0));
  const materialStyle: ThemeMaterialStyle = spec.materialStyle ?? (isZone ? 'frostedGlass' : 'cleanFlat');
  const frameStyle: CardFrameStyle = spec.frameStyle ?? 'standard';
  const borderStyle: SurfaceBorderStyle = spec.borderStyle ?? 'solid';
  const borderWidth = spec.borderWidth ?? 1;
  const cornerRadius = spec.cornerRadius ?? (isZone ? 12 : 10);
  const shadowStyle: SurfaceShadowStyle = spec.shadowStyle ?? 'ambient';

  const mutateMode = (fn: (m: SurfaceModeAppearance) => void) => {
    onMutateSpec((draft) => {
      if (editScheme === 'dark') {
        if (!draft.dark) draft.dark = {};
        fn(draft.dark);
      } else {
        if (!draft.light) draft.light = {};
        fn(draft.light);
      }
    });
  };

  const applyColorPreset = (preset: CardColorPreset) => {
    onMutateSpec((draft) => {
      if (!draft.light) draft.light = {};
      if (!draft.dark) draft.dark = {};
      draft.light.backgroundColorHex = preset.backgroundHex;
      draft.light.foregroundColorHex = preset.foregroundHex;
      draft.dark.backgroundColorHex = preset.darkBackgroundHex ?? preset.backgroundHex;
      draft.dark.foregroundColorHex = preset.darkForegroundHex ?? preset.foregroundHex;
    });
  };

  const encodeFontSelect = (style: ThemeFontStyle | null | undefined, family: string | null | undefined) => {
    if (family) return `family:${family}`;
    return `style:${style ?? 'system'}`;
  };

  const lowContrast = bgOpacity >= 0.45 && isLowContrast(fgHex, bgHex);

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
      {/* Mode Switcher (Light vs Dark) */}
      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
        <div style={{ display: 'inline-flex', gap: 4 }}>
          {(['light', 'dark'] as const).map((mode) => (
            <button
              key={mode}
              type="button"
              className={`summon-btn${editScheme === mode ? ' primary' : ''}`}
              style={{ padding: '3px 9px', fontSize: 11.5 }}
              onClick={() => setEditScheme(mode)}
            >
              <IconGlyph lucideName={mode === 'dark' ? 'MoonStar' : 'Sun'} size={11} />
              {mode === 'dark' ? 'Dark Mode' : 'Light Mode'}
            </button>
          ))}
        </div>
        {onResetDefaults && (
          <button
            type="button"
            className="summon-btn"
            style={{ padding: '3px 8px', fontSize: 11 }}
            onClick={onResetDefaults}
          >
            <IconGlyph lucideName="RotateCcw" size={11} />
            Reset
          </button>
        )}
      </div>

      {/* Frost & Editable Blur Bar + Fill Opacity */}
      <div
        style={{
          display: 'flex',
          flexDirection: 'column',
          gap: 7,
          padding: 9,
          borderRadius: 9,
          background: 'var(--bg-subtle)',
          border: '1px solid var(--border)',
        }}
      >
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', fontSize: 11.5 }}>
          <span style={{ fontWeight: 600, color: 'var(--text-secondary)' }}>
            {isZone ? 'Zone Frost & Blur' : 'Frost & Blur'}
          </span>
          <span style={{ fontSize: 11, fontFamily: 'var(--font-mono)', color: 'var(--text-secondary)' }}>
            {blurStyle === 'none' || blurIntensity < 0.01
              ? 'Off (Crisp)'
              : `${BACKDROP_BLUR_META[blurStyle].displayName} · ${Math.round(blurIntensity * 100)}%`}
          </span>
        </div>

        {/* Editable Blur Bar Slider */}
        <label style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 11, color: 'var(--text-secondary)' }}>
            <span>Blur Strength</span>
            <span>{Math.round(blurIntensity * 100)}%</span>
          </div>
          <input
            type="range"
            aria-label="Blur strength"
            min={0}
            max={1}
            step={0.02}
            value={blurIntensity}
            onChange={(e) => {
              const val = Number(e.target.value);
              onMutateSpec((draft) => {
                if (val < 0.01) {
                  draft.blurStyle = 'none';
                  draft.blurIntensity = 0;
                } else {
                  if (!draft.blurStyle || draft.blurStyle === 'none') {
                    draft.blurStyle = 'clearFrost';
                  }
                  draft.blurIntensity = val;
                }
              });
            }}
          />
        </label>

        {/* 6 Frost Types */}
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, minmax(0, 1fr))', gap: 4 }}>
          {ALL_BACKDROP_BLUR_STYLES.map((styleId) => (
            <button
              key={styleId}
              type="button"
              className={`summon-btn${blurStyle === styleId ? ' primary' : ''}`}
              style={{ padding: '3px 6px', fontSize: 10.5 }}
              onClick={() =>
                onMutateSpec((draft) => {
                  draft.blurStyle = styleId;
                  if (styleId === 'none') {
                    draft.blurIntensity = 0;
                  } else if (!draft.blurIntensity || draft.blurIntensity < 0.02) {
                    draft.blurIntensity = isZone ? 0.12 : 0.25;
                  }
                })
              }
            >
              {BACKDROP_BLUR_META[styleId].displayName}
            </button>
          ))}
        </div>

        {/* Fill Opacity (Light/Dark Independent) */}
        <label style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 11, color: 'var(--text-secondary)' }}>
            <span>{editScheme === 'dark' ? 'Dark' : 'Light'} Fill Opacity</span>
            <span>{Math.round(bgOpacity * 100)}%</span>
          </div>
          <input
            type="range"
            aria-label="Fill opacity"
            min={0}
            max={1}
            step={0.02}
            value={bgOpacity}
            onChange={(e) => {
              const val = Number(e.target.value);
              mutateMode((m) => {
                m.backgroundOpacity = val;
              });
            }}
          />
        </label>
      </div>

      {/* Quick Color Presets + 4 Independent Color Pickers */}
      <div style={{ display: 'flex', flexDirection: 'column', gap: 7 }}>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5, alignItems: 'center' }}>
          {CARD_COLOR_PRESETS.filter((p) => p.id !== PRESET_THEME_DEFAULT.id).map((preset) => {
            const swatchBg = editScheme === 'dark' ? (preset.darkBackgroundHex ?? preset.backgroundHex) : preset.backgroundHex;
            const swatchFg = editScheme === 'dark' ? (preset.darkForegroundHex ?? preset.foregroundHex) : preset.foregroundHex;
            return (
              <button
                key={preset.id}
                type="button"
                title={preset.name}
                onClick={() => applyColorPreset(preset)}
                style={{
                  width: 24,
                  height: 24,
                  borderRadius: 6,
                  background: swatchBg,
                  color: swatchFg,
                  border: '1px solid var(--border-strong)',
                  fontSize: 10,
                  fontWeight: 700,
                  cursor: 'pointer',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                }}
              >
                A
              </button>
            );
          })}
        </div>

        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4, minmax(0, 1fr))', gap: 6 }}>
          {(
            [
              { label: 'Background', value: bgHex, key: 'backgroundColorHex' },
              { label: 'Text', value: fgHex, key: 'foregroundColorHex' },
              { label: 'Accent', value: accentHex, key: 'accentColorHex' },
              { label: 'Border', value: borderHex, key: 'borderColorHex' },
            ] as const
          ).map((item) => (
            <label
              key={item.key}
              style={{
                display: 'flex',
                flexDirection: 'column',
                alignItems: 'center',
                gap: 3,
                padding: '5px 4px',
                borderRadius: 7,
                background: 'var(--bg-subtle)',
                border: '1px solid var(--border)',
                fontSize: 10.5,
                cursor: 'pointer',
              }}
            >
              <input
                type="color"
                value={item.value}
                onChange={(e) => {
                  const hex = e.target.value;
                  mutateMode((m) => {
                    m[item.key] = hex;
                  });
                }}
                style={{ width: 26, height: 20, border: 'none', background: 'transparent', padding: 0, cursor: 'pointer' }}
              />
              <span style={{ color: 'var(--text-secondary)' }}>{item.label}</span>
            </label>
          ))}
        </div>

        {lowContrast && (
          <div style={{ display: 'flex', alignItems: 'center', gap: 5, fontSize: 11, color: '#fbbf24' }}>
            <IconGlyph lucideName="AlertTriangle" size={12} />
            Low contrast (&lt; 4.5:1 WCAG AA) between text and background.
          </div>
        )}
      </div>

      {/* Collapsible: Surface, Frame Styling, Border & Shape */}
      <div style={{ borderTop: '1px solid var(--border)', paddingTop: 6, display: 'flex', flexDirection: 'column', gap: 8 }}>
        <button
          type="button"
          className="summon-btn"
          aria-expanded={surfaceOpen}
          onClick={() => setSurfaceOpen((v) => !v)}
          style={{ width: '100%', justifyContent: 'space-between', padding: '5px 9px', fontSize: 11.5, background: 'var(--bg-subtle)' }}
        >
          <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, fontWeight: 600 }}>
            <IconGlyph lucideName="SlidersHorizontal" size={12} />
            Surface, Frame, Border &amp; Shadow
          </span>
          <IconGlyph lucideName={surfaceOpen ? 'ChevronUp' : 'ChevronDown'} size={12} />
        </button>

        {surfaceOpen && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 9 }}>
            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8 }}>
              <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ fontSize: 11, color: 'var(--text-secondary)', fontWeight: 600 }}>Surface Material</span>
                <select
                  className="summon-input"
                  value={materialStyle}
                  onChange={(e) =>
                    onMutateSpec((draft) => {
                      draft.materialStyle = e.target.value as ThemeMaterialStyle;
                    })
                  }
                  style={{ padding: '4px 7px', fontSize: 11.5 }}
                >
                  {ALL_MATERIAL_STYLES.map((m) => (
                    <option key={m} value={m}>
                      {MATERIAL_STYLE_LABELS[m]}
                    </option>
                  ))}
                </select>
              </label>

              <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ fontSize: 11, color: 'var(--text-secondary)', fontWeight: 600 }}>Frame Styling</span>
                <select
                  className="summon-input"
                  value={frameStyle}
                  onChange={(e) =>
                    onMutateSpec((draft) => {
                      draft.frameStyle = e.target.value as CardFrameStyle;
                    })
                  }
                  style={{ padding: '4px 7px', fontSize: 11.5 }}
                >
                  {CARD_FRAME_STYLES.map((f) => (
                    <option key={f.id} value={f.id}>
                      {f.label} — {f.description}
                    </option>
                  ))}
                </select>
              </label>
            </div>

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8 }}>
              <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ fontSize: 11, color: 'var(--text-secondary)', fontWeight: 600 }}>Border Style</span>
                <select
                  className="summon-input"
                  value={borderStyle}
                  onChange={(e) =>
                    onMutateSpec((draft) => {
                      draft.borderStyle = e.target.value as SurfaceBorderStyle;
                    })
                  }
                  style={{ padding: '4px 7px', fontSize: 11.5 }}
                >
                  {SURFACE_BORDER_STYLES.map((b) => (
                    <option key={b.id} value={b.id}>
                      {b.label}
                    </option>
                  ))}
                </select>
              </label>

              <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ fontSize: 11, color: 'var(--text-secondary)', fontWeight: 600 }}>Shadow</span>
                <select
                  className="summon-input"
                  value={shadowStyle}
                  onChange={(e) =>
                    onMutateSpec((draft) => {
                      draft.shadowStyle = e.target.value as SurfaceShadowStyle;
                    })
                  }
                  style={{ padding: '4px 7px', fontSize: 11.5 }}
                >
                  {SURFACE_SHADOW_STYLES.map((s) => (
                    <option key={s.id} value={s.id}>
                      {s.label}
                    </option>
                  ))}
                </select>
              </label>
            </div>

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8 }}>
              <label style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 11, color: 'var(--text-secondary)' }}>
                  <span>Border Width</span>
                  <span>{borderWidth.toFixed(1)} px</span>
                </div>
                <input
                  type="range"
                  min={0}
                  max={4}
                  step={0.5}
                  value={borderWidth}
                  onChange={(e) =>
                    onMutateSpec((draft) => {
                      draft.borderWidth = Number(e.target.value);
                    })
                  }
                />
              </label>

              <label style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 11, color: 'var(--text-secondary)' }}>
                  <span>Corner Radius</span>
                  <span>{Math.round(cornerRadius)} px</span>
                </div>
                <input
                  type="range"
                  min={0}
                  max={24}
                  step={1}
                  value={cornerRadius}
                  onChange={(e) =>
                    onMutateSpec((draft) => {
                      draft.cornerRadius = Number(e.target.value);
                    })
                  }
                />
              </label>
            </div>
          </div>
        )}
      </div>

      {/* Collapsible: Typography (Title & Body Fonts) */}
      <div style={{ borderTop: '1px solid var(--border)', paddingTop: 6, display: 'flex', flexDirection: 'column', gap: 8 }}>
        <button
          type="button"
          className="summon-btn"
          aria-expanded={fontsOpen}
          onClick={() => setFontsOpen((v) => !v)}
          style={{ width: '100%', justifyContent: 'space-between', padding: '5px 9px', fontSize: 11.5, background: 'var(--bg-subtle)' }}
        >
          <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, fontWeight: 600 }}>
            <IconGlyph lucideName="Type" size={12} />
            Typography (Title &amp; Body Fonts)
          </span>
          <IconGlyph lucideName={fontsOpen ? 'ChevronUp' : 'ChevronDown'} size={12} />
        </button>

        {fontsOpen && (
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8 }}>
            <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
              <span style={{ fontSize: 11, color: 'var(--text-secondary)', fontWeight: 600 }}>Title Font</span>
              <select
                className="summon-input"
                value={encodeFontSelect(spec.titleFontStyle, spec.titleFontFamily)}
                onChange={(e) => {
                  const val = e.target.value;
                  onMutateSpec((draft) => {
                    if (val.startsWith('family:')) {
                      const famId = val.slice('family:'.length);
                      const meta = SURFACE_FONT_FAMILIES.find((f) => f.id === famId);
                      draft.titleFontFamily = famId;
                      draft.titleFontStyle = meta?.fallbackStyle ?? 'system';
                    } else {
                      draft.titleFontFamily = null;
                      draft.titleFontStyle = val.slice('style:'.length) as ThemeFontStyle;
                    }
                  });
                }}
                style={{ padding: '4px 7px', fontSize: 11.5 }}
              >
                <optgroup label="System Styles">
                  {FONT_STYLE_OPTIONS.map((o) => (
                    <option key={o.id} value={`style:${o.id}`}>
                      {o.label}
                    </option>
                  ))}
                </optgroup>
                <optgroup label="Bundled Typefaces">
                  {SURFACE_FONT_FAMILIES.map((f) => (
                    <option key={f.id} value={`family:${f.id}`}>
                      {f.label}
                    </option>
                  ))}
                </optgroup>
              </select>
            </label>

            <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
              <span style={{ fontSize: 11, color: 'var(--text-secondary)', fontWeight: 600 }}>Body Font</span>
              <select
                className="summon-input"
                value={encodeFontSelect(spec.bodyFontStyle, spec.bodyFontFamily)}
                onChange={(e) => {
                  const val = e.target.value;
                  onMutateSpec((draft) => {
                    if (val.startsWith('family:')) {
                      const famId = val.slice('family:'.length);
                      const meta = SURFACE_FONT_FAMILIES.find((f) => f.id === famId);
                      draft.bodyFontFamily = famId;
                      draft.bodyFontStyle = meta?.fallbackStyle ?? 'system';
                    } else {
                      draft.bodyFontFamily = null;
                      draft.bodyFontStyle = val.slice('style:'.length) as ThemeFontStyle;
                    }
                  });
                }}
                style={{ padding: '4px 7px', fontSize: 11.5 }}
              >
                <optgroup label="System Styles">
                  {FONT_STYLE_OPTIONS.map((o) => (
                    <option key={o.id} value={`style:${o.id}`}>
                      {o.label}
                    </option>
                  ))}
                </optgroup>
                <optgroup label="Bundled Typefaces">
                  {SURFACE_FONT_FAMILIES.map((f) => (
                    <option key={f.id} value={`family:${f.id}`}>
                      {f.label}
                    </option>
                  ))}
                </optgroup>
              </select>
            </label>
          </div>
        )}
      </div>
    </div>
  );
};

export { mergeComponentAppearanceSpec };

// Progressive-disclosure 3-route Theme Studio shared by Settings -> Themes & Appearance (`compact: false`)
// and the Floating HUD Quick-Switcher Popover (`compact: true`), mirroring macOS `ThemeStudioView.swift` 1:1.
// Routes: Overview (active showcase) -> Edit Theme (blur, tint, 7 surface materials, glow, overrides, save)
//         -> Change Theme (My Themes CRUD + 18-theme Library across 4 categories).

import React, { useEffect, useMemo, useRef, useState } from 'react';
import { isLowContrast } from '../../shared/colorPalette';
import {
  ALL_BACKDROP_BLUR_STYLES,
  ALL_MATERIAL_STYLES,
  ALL_THEMES,
  AppTheme,
  BACKDROP_BLUR_META,
  MATERIAL_STYLE_LABELS,
  MATERIAL_STYLE_META,
  THEME_CATEGORIES,
  ThemeCategory,
  getThemeById,
  getThemesInCategory,
} from '../../shared/themes';
import {
  AppearancePreference,
  BackdropBlurStyle,
  CustomTheme,
  ReadingTextScale,
  ThemeFontStyle,
  ThemeMaterialStyle,
  ThemeOverrides,
  formatIso8601UtcSeconds,
  newUpperUUID,
} from '../../shared/types';
import { useCanvasStore } from '../store/useCanvasStore';
import { useResolvedTheme } from '../theme/ThemeProvider';
import { IconGlyph } from './IconGlyph';

type StudioRoute = 'overview' | 'edit' | 'browse';
type BrowserSource = 'myThemes' | 'library';
type NamePromptMode =
  | { kind: 'saveNew'; suggestedName: string }
  | { kind: 'rename'; themeId: string; currentName: string };

type HoverTarget =
  | { kind: 'blur'; style: BackdropBlurStyle }
  | { kind: 'material'; material: ThemeMaterialStyle }
  | { kind: 'theme'; theme: AppTheme; isSelected: boolean; customMaterial?: ThemeMaterialStyle };

interface AnchoredHoverState {
  target: HoverTarget;
  anchorRect: { left: number; top: number; width: number; height: number };
}

const FONT_STYLE_LABELS: Record<ThemeFontStyle, string> = {
  system: 'System',
  serif: 'Serif',
  rounded: 'Rounded',
  monospaced: 'Monospace',
};

export interface ThemeStudioProps {
  compact?: boolean;
  onClose?: () => void;
}

export const ThemeStudio: React.FC<ThemeStudioProps> = ({ compact = false, onClose }) => {
  const settings = useCanvasStore((s) => s.settings);
  const mutate = useCanvasStore((s) => s.mutate);
  const resolved = useResolvedTheme();

  const activeCustomTheme = useMemo(
    () => settings.customThemes.find((t) => t.id === settings.themeId) ?? null,
    [settings.customThemes, settings.themeId]
  );

  const [route, setRoute] = useState<StudioRoute>('overview');
  const [browserSource, setBrowserSource] = useState<BrowserSource>(
    activeCustomTheme ? 'myThemes' : 'library'
  );
  const [category, setCategory] = useState<ThemeCategory>('All');
  const [editScheme, setEditScheme] = useState<'light' | 'dark'>(resolved.colorScheme);
  const [namePrompt, setNamePrompt] = useState<NamePromptMode | null>(null);
  const [promptInput, setPromptInput] = useState('');
  const [savedNotice, setSavedNotice] = useState<string | null>(null);
  const [activeHover, setActiveHover] = useState<AnchoredHoverState | null>(null);
  const studioContainerRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    setActiveHover(null);
  }, [route, browserSource, category]);

  const baseBuiltInTheme = useMemo(
    () => getThemeById(activeCustomTheme ? activeCustomTheme.baseThemeId : resolved.theme.id, []),
    [activeCustomTheme, resolved.theme.id]
  );

  const bindHoverTarget = (target: HoverTarget) => ({
    onMouseEnter: (e: React.MouseEvent<HTMLElement>) => {
      const container = studioContainerRef.current;
      if (!container) return;
      const cRect = container.getBoundingClientRect();
      const tRect = e.currentTarget.getBoundingClientRect();
      setActiveHover({
        target,
        anchorRect: {
          left: tRect.left - cRect.left,
          top: tRect.top - cRect.top,
          width: tRect.width,
          height: tRect.height,
        },
      });
    },
    onMouseLeave: () => {
      setActiveHover(null);
    },
  });

  const selectSurfaceMaterial = (material: ThemeMaterialStyle) => {
    const normalized = material === baseBuiltInTheme.traits.materialStyle ? 'themeDefault' : material;
    patchThemeEdit({ surfaceEffect: normalized });
  };

  const visibleThemes = useMemo(() => getThemesInCategory(category), [category]);

  const flashSaved = (msg: string) => {
    setSavedNotice(msg);
    setTimeout(() => {
      setSavedNotice((cur) => (cur === msg ? null : cur));
    }, 2200);
  };

  const applyBuiltInTheme = (themeId: string) => {
    void mutate({
      type: 'updatePortableSettings',
      patch: {
        themeId,
        surfaceEffect: 'themeDefault',
        themeOverrides: {},
        hasUnsavedThemeEdits: false,
      },
    });
  };

  const applyCustomTheme = (ct: CustomTheme) => {
    void mutate({
      type: 'updatePortableSettings',
      patch: {
        themeId: ct.id,
        surfaceEffect: ct.surfaceEffect,
        backdropBlurStyle: ct.backdropBlurStyle,
        backdropBlurIntensity: ct.backdropBlurIntensity,
        backdropTintLight: ct.backdropTintLight,
        backdropTintDark: ct.backdropTintDark,
        runningGlowColorHex: ct.runningGlowColorHex,
        themeOverrides: ct.overrides,
        hasUnsavedThemeEdits: false,
      },
    });
  };

  const patchThemeEdit = (patch: Partial<typeof settings>) => {
    void mutate({
      type: 'updatePortableSettings',
      patch: {
        ...patch,
        hasUnsavedThemeEdits: true,
      },
    });
  };

  const patchOverride = (ovPatch: Partial<ThemeOverrides>) => {
    patchThemeEdit({
      themeOverrides: {
        ...settings.themeOverrides,
        ...ovPatch,
      },
    });
  };

  const triggerSaveFlow = () => {
    if (activeCustomTheme) {
      const updated: CustomTheme = {
        ...activeCustomTheme,
        surfaceEffect: settings.surfaceEffect,
        backdropBlurStyle: settings.backdropBlurStyle,
        backdropBlurIntensity: settings.backdropBlurIntensity,
        backdropTintLight: settings.backdropTintLight,
        backdropTintDark: settings.backdropTintDark,
        runningGlowColorHex: settings.runningGlowColorHex,
        overrides: settings.themeOverrides,
        updatedAt: formatIso8601UtcSeconds(),
      };
      void mutate({ type: 'saveCustomTheme', theme: updated });
      flashSaved(`Saved “${updated.name}”`);
    } else {
      const suggested = `${resolved.theme.name} Custom`;
      setPromptInput(suggested);
      setNamePrompt({ kind: 'saveNew', suggestedName: suggested });
    }
  };

  const confirmNamePrompt = () => {
    const trimmed = promptInput.trim();
    if (!trimmed || !namePrompt) return;
    if (namePrompt.kind === 'saveNew') {
      const now = formatIso8601UtcSeconds();
      const baseThemeId = activeCustomTheme ? activeCustomTheme.baseThemeId : resolved.theme.id;
      const custom: CustomTheme = {
        id: `custom-${newUpperUUID()}`,
        name: trimmed,
        baseThemeId,
        surfaceEffect: settings.surfaceEffect,
        backdropBlurStyle: settings.backdropBlurStyle,
        backdropBlurIntensity: settings.backdropBlurIntensity,
        backdropTintLight: settings.backdropTintLight,
        backdropTintDark: settings.backdropTintDark,
        runningGlowColorHex: settings.runningGlowColorHex,
        overrides: settings.themeOverrides,
        createdAt: now,
        updatedAt: now,
      };
      void mutate({ type: 'saveCustomTheme', theme: custom });
      flashSaved(`Saved “${trimmed}” to My Themes`);
    } else {
      void mutate({ type: 'renameCustomTheme', themeId: namePrompt.themeId, name: trimmed });
      flashSaved(`Renamed to “${trimmed}”`);
    }
    setNamePrompt(null);
  };

  const activeContrastWarning = isLowContrast(
    resolved.palette.textPrimaryHex,
    resolved.palette.panelSurfaceHex
  );

  const cardBoxStyle: React.CSSProperties = {
    padding: compact ? 12 : 16,
    borderRadius: 11,
    background: 'var(--bg-subtle)',
    border: '1px solid var(--border)',
    display: 'flex',
    flexDirection: 'column',
    gap: compact ? 8 : 12,
  };

  return (
    <div
      ref={studioContainerRef}
      style={{ position: 'relative', display: 'flex', flexDirection: 'column', gap: compact ? 10 : 16 }}
    >
      {compact && (
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'space-between',
            paddingBottom: 6,
            borderBottom: '1px solid var(--border)',
          }}
        >
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            {route !== 'overview' && (
              <button
                type="button"
                className="summon-icon-btn"
                title="Back to Overview"
                onClick={() => setRoute('overview')}
              >
                <IconGlyph lucideName="ChevronLeft" size={15} />
              </button>
            )}
            <strong style={{ fontSize: 13.5, fontFamily: 'var(--font-title)' }}>
              {route === 'overview' ? 'Theme Studio' : route === 'edit' ? 'Edit Theme' : 'Change Theme'}
            </strong>
          </div>
          {onClose && (
            <button type="button" className="summon-icon-btn" title="Close" onClick={onClose}>
              <IconGlyph lucideName="X" size={14} />
            </button>
          )}
        </div>
      )}

      {savedNotice && (
        <div
          style={{
            padding: '6px 10px',
            borderRadius: 8,
            border: '1px solid var(--accent)',
            background: 'var(--bg-header)',
            fontSize: 12,
            fontWeight: 500,
          }}
        >
          {savedNotice}
        </div>
      )}

      {/* ROUTE 1: OVERVIEW HUB */}
      {route === 'overview' && (
        <>
          <div style={cardBoxStyle}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
              <strong style={{ fontSize: 13 }}>Appearance Mode</strong>
              <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                Active: {resolved.isDark ? 'Dark' : 'Light'}
              </span>
            </div>
            <div style={{ display: 'flex', gap: 6 }}>
              {(['system', 'light', 'dark'] as AppearancePreference[]).map((mode) => (
                <button
                  key={mode}
                  type="button"
                  className={`summon-btn${settings.appearancePreference === mode ? ' primary' : ''}`}
                  style={{ flex: 1, textTransform: 'capitalize' }}
                  onClick={() =>
                    void mutate({
                      type: 'updatePortableSettings',
                      patch: { appearancePreference: mode },
                    })
                  }
                >
                  {mode}
                </button>
              ))}
            </div>
          </div>

          <div style={cardBoxStyle}>
            <div style={{ display: 'flex', gap: 12, alignItems: 'flex-start' }}>
              {/* Mini live theme preview swatch */}
              <div
                style={{
                  width: compact ? 116 : 168,
                  height: compact ? 76 : 104,
                  borderRadius: 10,
                  background: resolved.palette.backdropOpaqueHex,
                  border: `1px solid ${resolved.palette.borderHex}`,
                  padding: 8,
                  display: 'flex',
                  flexDirection: 'column',
                  justifyContent: 'space-between',
                  flexShrink: 0,
                }}
              >
                <div style={{ display: 'flex', gap: 5 }}>
                  <span style={{ width: 22, height: 14, borderRadius: 4, background: resolved.palette.panelSurfaceHex, border: `1px solid ${resolved.palette.borderHex}` }} />
                  <span style={{ width: 28, height: 14, borderRadius: 4, background: resolved.palette.accentHex }} />
                </div>
                <div
                  style={{
                    padding: '4px 6px',
                    borderRadius: 6,
                    background: resolved.palette.panelSurfaceHex,
                    border: `1px solid ${resolved.palette.borderHex}`,
                    color: resolved.palette.textPrimaryHex,
                    fontSize: 10,
                    fontWeight: 600,
                    fontFamily: 'var(--font-title)',
                  }}
                >
                  {activeCustomTheme ? activeCustomTheme.name : resolved.theme.name}
                </div>
              </div>

              <div style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 5 }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 6 }}>
                  <span style={{ fontSize: 10, letterSpacing: '0.06em', fontWeight: 700, color: 'var(--text-tertiary)' }}>
                    CURRENT THEME
                  </span>
                  <span
                    style={{
                      fontSize: 10.5,
                      padding: '1px 7px',
                      borderRadius: 99,
                      background: 'var(--bg-header)',
                      border: '1px solid var(--border)',
                    }}
                  >
                    {settings.hasUnsavedThemeEdits
                      ? 'Unsaved edits'
                      : activeCustomTheme
                        ? 'My Theme'
                        : 'Built-in'}
                  </span>
                </div>
                <div style={{ fontWeight: 700, fontSize: compact ? 15 : 18, fontFamily: 'var(--font-title)' }}>
                  {activeCustomTheme ? activeCustomTheme.name : resolved.theme.name}
                </div>
                <div style={{ fontSize: 11.5, color: 'var(--text-secondary)', lineHeight: 1.35 }}>
                  {resolved.theme.tagline}
                </div>
                <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap', marginTop: 2 }}>
                  <span
                    {...bindHoverTarget({ kind: 'material', material: resolved.effectiveMaterialStyle })}
                    style={{ fontSize: 10.5, padding: '2px 7px', borderRadius: 6, background: 'var(--bg-header)', border: '1px solid var(--border)', display: 'inline-flex', alignItems: 'center', gap: 4 }}
                  >
                    <IconGlyph lucideName={MATERIAL_STYLE_META[resolved.effectiveMaterialStyle].lucideIcon} size={11} />
                    {MATERIAL_STYLE_LABELS[resolved.effectiveMaterialStyle]}
                  </span>
                  <span
                    {...bindHoverTarget({ kind: 'blur', style: settings.backdropBlurStyle })}
                    style={{ fontSize: 10.5, padding: '2px 7px', borderRadius: 6, background: 'var(--bg-header)', border: '1px solid var(--border)', display: 'inline-flex', alignItems: 'center', gap: 4 }}
                  >
                    <IconGlyph lucideName={BACKDROP_BLUR_META[settings.backdropBlurStyle].lucideIcon} size={11} />
                    {settings.backdropBlurStyle === 'none'
                      ? 'No Blur'
                      : `${BACKDROP_BLUR_META[settings.backdropBlurStyle].displayName} ${Math.round(settings.backdropBlurIntensity * 100)}%`}
                  </span>
                </div>
              </div>
            </div>

            <div
              style={{
                borderTop: '1px solid var(--border)',
                paddingTop: 10,
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'space-between',
                gap: 8,
                flexWrap: 'wrap',
              }}
            >
              <div style={{ display: 'flex', alignItems: 'center', gap: 10, fontSize: 11.5, color: 'var(--text-secondary)' }}>
                <span style={{ display: 'inline-flex', alignItems: 'center', gap: 5 }}>
                  <span
                    style={{
                      width: 8,
                      height: 8,
                      borderRadius: 99,
                      background: settings.runningGlowColorHex,
                      boxShadow: `0 0 6px ${settings.runningGlowColorHex}`,
                    }}
                  />
                  Glow
                </span>
                <span>
                  Tint: {Math.round(settings.backdropTintLight * 100)}% L · {Math.round(settings.backdropTintDark * 100)}% D
                </span>
              </div>

              <div style={{ display: 'flex', gap: 6 }}>
                {settings.hasUnsavedThemeEdits && (
                  <button type="button" className="summon-btn" onClick={triggerSaveFlow}>
                    {activeCustomTheme ? 'Save' : 'Save Theme…'}
                  </button>
                )}
                <button
                  type="button"
                  className="summon-btn"
                  onClick={() => {
                    setBrowserSource(activeCustomTheme ? 'myThemes' : 'library');
                    setRoute('browse');
                  }}
                >
                  Change Theme
                </button>
                <button
                  type="button"
                  className="summon-btn primary"
                  onClick={() => {
                    setEditScheme(resolved.colorScheme);
                    setRoute('edit');
                  }}
                >
                  Edit Theme
                </button>
              </div>
            </div>
          </div>

          {!compact && (
            <div style={cardBoxStyle}>
              <strong style={{ fontSize: 13 }}>Reading Text Scale</strong>
              <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                {(
                  [
                    { id: 'standard', label: 'Standard (1.0×)' },
                    { id: 'large', label: 'Large (1.18×)' },
                    { id: 'extraLarge', label: 'Extra Large (1.36×)' },
                  ] as Array<{ id: ReadingTextScale; label: string }>
                ).map((item) => (
                  <button
                    key={item.id}
                    type="button"
                    className={`summon-btn${settings.readingTextScale === item.id ? ' primary' : ''}`}
                    onClick={() =>
                      void mutate({
                        type: 'updatePortableSettings',
                        patch: { readingTextScale: item.id },
                      })
                    }
                  >
                    {item.label}
                  </button>
                ))}
              </div>
            </div>
          )}
        </>
      )}

      {/* ROUTE 2: EDIT THEME */}
      {route === 'edit' && (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
          {!compact && (
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
              <button type="button" className="summon-btn" onClick={() => setRoute('overview')}>
                <IconGlyph lucideName="ChevronLeft" size={14} />
                Back to Overview
              </button>
              <div style={{ display: 'flex', gap: 6 }}>
                <button
                  type="button"
                  className="summon-btn"
                  onClick={() => {
                    const base = activeCustomTheme
                      ? activeCustomTheme.baseThemeId
                      : resolved.theme.id;
                    applyBuiltInTheme(base);
                  }}
                >
                  Revert
                </button>
                <button
                  type="button"
                  className="summon-btn"
                  onClick={() => {
                    const suggested = `${activeCustomTheme?.name ?? resolved.theme.name} Copy`;
                    setPromptInput(suggested);
                    setNamePrompt({ kind: 'saveNew', suggestedName: suggested });
                  }}
                >
                  Save As…
                </button>
                <button type="button" className="summon-btn primary" onClick={triggerSaveFlow}>
                  {activeCustomTheme ? 'Save' : 'Save to My Themes…'}
                </button>
              </div>
            </div>
          )}

          {/* Backdrop Blur & Tint */}
          <div style={cardBoxStyle}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
              <strong style={{ fontSize: 12.5 }}>Backdrop Blur &amp; Tint</strong>
              <span style={{ fontSize: 10.5, color: 'var(--text-secondary)' }}>
                {BACKDROP_BLUR_META[settings.backdropBlurStyle].shortDescription}
              </span>
            </div>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 6 }}>
              {ALL_BACKDROP_BLUR_STYLES.map((styleId) => (
                <button
                  key={styleId}
                  type="button"
                  className={`summon-btn${settings.backdropBlurStyle === styleId ? ' primary' : ''}`}
                  style={{ fontSize: 11.5, padding: '5px 6px', gap: 5 }}
                  onClick={() =>
                    patchThemeEdit({
                      backdropBlurStyle: styleId,
                      ...(styleId !== 'none' && settings.backdropBlurIntensity < 0.02
                        ? { backdropBlurIntensity: 0.5 }
                        : {}),
                    })
                  }
                  {...bindHoverTarget({ kind: 'blur', style: styleId })}
                >
                  <IconGlyph lucideName={BACKDROP_BLUR_META[styleId].lucideIcon} size={12} />
                  {BACKDROP_BLUR_META[styleId].displayName}
                </button>
              ))}
            </div>

            {settings.backdropBlurStyle !== 'none' && (
              <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                  Blur Strength ({Math.round(settings.backdropBlurIntensity * 100)}%)
                </span>
                <input
                  type="range"
                  min={0}
                  max={1}
                  step={0.05}
                  value={settings.backdropBlurIntensity}
                  onChange={(e) => patchThemeEdit({ backdropBlurIntensity: Number(e.target.value) })}
                />
              </label>
            )}

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10 }}>
              <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                  Light Tint ({Math.round(settings.backdropTintLight * 100)}%)
                </span>
                <input
                  type="range"
                  min={0}
                  max={0.6}
                  step={0.02}
                  value={settings.backdropTintLight}
                  onChange={(e) => patchThemeEdit({ backdropTintLight: Number(e.target.value) })}
                />
              </label>
              <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                  Dark Tint ({Math.round(settings.backdropTintDark * 100)}%)
                </span>
                <input
                  type="range"
                  min={0}
                  max={0.6}
                  step={0.02}
                  value={settings.backdropTintDark}
                  onChange={(e) => patchThemeEdit({ backdropTintDark: Number(e.target.value) })}
                />
              </label>
            </div>
          </div>

          {/* Preset-Sync Surface Materials (7 Physical Finishes) */}
          <div style={cardBoxStyle}>
            <strong style={{ fontSize: 12.5 }}>Card Surface &amp; Materiality</strong>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: 6 }}>
              {ALL_MATERIAL_STYLES.slice(0, 4).map((mat) => {
                const selected = resolved.effectiveMaterialStyle === mat;
                return (
                  <button
                    key={mat}
                    type="button"
                    className={`summon-btn${selected ? ' primary' : ''}`}
                    style={{ fontSize: 11, padding: '5px 6px', gap: 4 }}
                    onClick={() => selectSurfaceMaterial(mat)}
                    {...bindHoverTarget({ kind: 'material', material: mat })}
                  >
                    <IconGlyph lucideName={MATERIAL_STYLE_META[mat].lucideIcon} size={11.5} />
                    {MATERIAL_STYLE_LABELS[mat].replace(' Glass', '')}
                  </button>
                );
              })}
            </div>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 6 }}>
              {ALL_MATERIAL_STYLES.slice(4).map((mat) => {
                const selected = resolved.effectiveMaterialStyle === mat;
                return (
                  <button
                    key={mat}
                    type="button"
                    className={`summon-btn${selected ? ' primary' : ''}`}
                    style={{ fontSize: 11, padding: '5px 6px', gap: 4 }}
                    onClick={() => selectSurfaceMaterial(mat)}
                    {...bindHoverTarget({ kind: 'material', material: mat })}
                  >
                    <IconGlyph lucideName={MATERIAL_STYLE_META[mat].lucideIcon} size={11.5} />
                    {MATERIAL_STYLE_LABELS[mat]}
                  </button>
                );
              })}
            </div>
          </div>

          {/* Palette Overrides, Glow & Typography */}
          <div style={cardBoxStyle}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
              <strong style={{ fontSize: 12.5 }}>Colors, Glow &amp; Typography</strong>
              <div style={{ display: 'flex', gap: 4 }}>
                {(['light', 'dark'] as const).map((sc) => (
                  <button
                    key={sc}
                    type="button"
                    className={`summon-btn${editScheme === sc ? ' primary' : ''}`}
                    style={{ padding: '2px 8px', fontSize: 11, textTransform: 'capitalize' }}
                    onClick={() => setEditScheme(sc)}
                  >
                    {sc}
                  </button>
                ))}
              </div>
            </div>

            <div style={{ display: 'flex', gap: 14, flexWrap: 'wrap', alignItems: 'center' }}>
              <label style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 12 }}>
                Accent
                <input
                  type="color"
                  value={
                    (editScheme === 'light'
                      ? settings.themeOverrides.lightAccentHex
                      : settings.themeOverrides.darkAccentHex) ||
                    (editScheme === 'light' ? resolved.theme.light.accentHex : resolved.theme.dark.accentHex)
                  }
                  onChange={(e) =>
                    patchOverride(
                      editScheme === 'light'
                        ? { lightAccentHex: e.target.value }
                        : { darkAccentHex: e.target.value }
                    )
                  }
                  style={{ width: 28, height: 24, border: 'none', background: 'transparent' }}
                />
              </label>

              <label style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 12 }}>
                Surface
                <input
                  type="color"
                  value={
                    (editScheme === 'light'
                      ? settings.themeOverrides.lightPanelSurfaceHex
                      : settings.themeOverrides.darkPanelSurfaceHex) ||
                    (editScheme === 'light'
                      ? resolved.theme.light.panelSurfaceHex
                      : resolved.theme.dark.panelSurfaceHex)
                  }
                  onChange={(e) =>
                    patchOverride(
                      editScheme === 'light'
                        ? { lightPanelSurfaceHex: e.target.value }
                        : { darkPanelSurfaceHex: e.target.value }
                    )
                  }
                  style={{ width: 28, height: 24, border: 'none', background: 'transparent' }}
                />
              </label>

              <label style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 12 }}>
                Running Glow
                <input
                  type="color"
                  value={settings.runningGlowColorHex}
                  onChange={(e) => patchThemeEdit({ runningGlowColorHex: e.target.value })}
                  style={{ width: 28, height: 24, border: 'none', background: 'transparent' }}
                />
              </label>
            </div>

            {activeContrastWarning && (
              <div style={{ fontSize: 11.5, color: '#fbbf24' }}>
                Custom surface contrast is below WCAG AA (4.5:1) against current text color.
              </div>
            )}

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10 }}>
              <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                  Card Radius ({Math.round(settings.themeOverrides.cardCornerRadius ?? resolved.theme.traits.cardCornerRadius)} px)
                </span>
                <input
                  type="range"
                  min={4}
                  max={24}
                  step={1}
                  value={settings.themeOverrides.cardCornerRadius ?? resolved.theme.traits.cardCornerRadius}
                  onChange={(e) => patchOverride({ cardCornerRadius: Number(e.target.value) })}
                />
              </label>

              <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>Title Font</span>
                <select
                  className="summon-input"
                  value={settings.themeOverrides.titleFontStyle ?? resolved.theme.traits.titleFont}
                  onChange={(e) => patchOverride({ titleFontStyle: e.target.value as ThemeFontStyle })}
                  style={{ padding: '4px 8px', fontSize: 12 }}
                >
                  {(Object.keys(FONT_STYLE_LABELS) as ThemeFontStyle[]).map((f) => (
                    <option key={f} value={f}>
                      {FONT_STYLE_LABELS[f]}
                    </option>
                  ))}
                </select>
              </label>
            </div>

            {compact && (
              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 6, paddingTop: 4 }}>
                <button
                  type="button"
                  className="summon-btn"
                  onClick={() => applyBuiltInTheme(activeCustomTheme?.baseThemeId ?? resolved.theme.id)}
                >
                  Revert
                </button>
                <button type="button" className="summon-btn primary" onClick={triggerSaveFlow}>
                  {activeCustomTheme ? 'Save' : 'Save Theme…'}
                </button>
              </div>
            )}
          </div>
        </div>
      )}

      {/* ROUTE 3: CHANGE THEME (MY THEMES + 18-THEME LIBRARY) */}
      {route === 'browse' && (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
            {!compact && (
              <button type="button" className="summon-btn" onClick={() => setRoute('overview')}>
                <IconGlyph lucideName="ChevronLeft" size={14} />
                Overview
              </button>
            )}
            <div style={{ display: 'flex', gap: 6 }}>
              <button
                type="button"
                className={`summon-btn${browserSource === 'myThemes' ? ' primary' : ''}`}
                onClick={() => setBrowserSource('myThemes')}
              >
                My Themes ({settings.customThemes.length})
              </button>
              <button
                type="button"
                className={`summon-btn${browserSource === 'library' ? ' primary' : ''}`}
                onClick={() => setBrowserSource('library')}
              >
                Theme Library ({ALL_THEMES.length})
              </button>
            </div>
          </div>

          {browserSource === 'myThemes' ? (
            settings.customThemes.length === 0 ? (
              <div style={{ ...cardBoxStyle, alignItems: 'center', textAlign: 'center', padding: 20 }}>
                <div style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
                  No saved custom themes yet. Customize any theme in Edit Theme and save it to My Themes.
                </div>
                <button type="button" className="summon-btn primary" onClick={() => setRoute('edit')}>
                  Customize Current Theme
                </button>
              </div>
            ) : (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                {settings.customThemes.map((ct) => {
                  const base = getThemeById(ct.baseThemeId, []);
                  const selected = settings.themeId === ct.id;
                  return (
                    <div
                      key={ct.id}
                      style={{
                        padding: 10,
                        borderRadius: 10,
                        border: selected ? '2px solid var(--accent)' : '1px solid var(--border)',
                        background: 'var(--bg-subtle)',
                        display: 'flex',
                        alignItems: 'center',
                        justifyContent: 'space-between',
                        gap: 8,
                      }}
                    >
                      <button
                        type="button"
                        onClick={() => applyCustomTheme(ct)}
                        {...bindHoverTarget({
                          kind: 'theme',
                          theme: getThemeById(ct.id, [ct]),
                          isSelected: selected,
                          customMaterial: ct.surfaceEffect === 'themeDefault' ? undefined : ct.surfaceEffect,
                        })}
                        style={{
                          flex: 1,
                          textAlign: 'left',
                          border: 'none',
                          background: 'transparent',
                          padding: 0,
                          display: 'flex',
                          alignItems: 'center',
                          gap: 10,
                        }}
                      >
                        <div style={{ display: 'flex', gap: 3 }}>
                          <span style={{ width: 14, height: 14, borderRadius: 4, background: ct.overrides.lightPanelSurfaceHex || base.light.panelSurfaceHex }} />
                          <span style={{ width: 14, height: 14, borderRadius: 4, background: ct.overrides.darkPanelSurfaceHex || base.dark.panelSurfaceHex }} />
                          <span style={{ width: 14, height: 14, borderRadius: 4, background: ct.overrides.darkAccentHex || base.dark.accentHex }} />
                        </div>
                        <div>
                          <div style={{ fontWeight: 600, fontSize: 13 }}>{ct.name}</div>
                          <div style={{ fontSize: 11, color: 'var(--text-secondary)' }}>
                            Based on {base.name}
                          </div>
                        </div>
                      </button>

                      <div style={{ display: 'flex', gap: 4 }}>
                        <button
                          type="button"
                          className="summon-icon-btn"
                          title="Rename theme"
                          onClick={() => {
                            setPromptInput(ct.name);
                            setNamePrompt({ kind: 'rename', themeId: ct.id, currentName: ct.name });
                          }}
                        >
                          <IconGlyph lucideName="Pencil" size={13} />
                        </button>
                        <button
                          type="button"
                          className="summon-icon-btn"
                          title="Duplicate theme"
                          onClick={() => void mutate({ type: 'duplicateCustomTheme', themeId: ct.id })}
                        >
                          <IconGlyph lucideName="Copy" size={13} />
                        </button>
                        <button
                          type="button"
                          className="summon-icon-btn"
                          title="Delete theme"
                          onClick={() => void mutate({ type: 'deleteCustomTheme', themeId: ct.id })}
                        >
                          <IconGlyph lucideName="Trash2" size={13} />
                        </button>
                      </div>
                    </div>
                  );
                })}
              </div>
            )
          ) : (
            <>
              <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                {THEME_CATEGORIES.map((cat) => (
                  <button
                    key={cat}
                    type="button"
                    className={`summon-btn${category === cat ? ' primary' : ''}`}
                    style={{ padding: '4px 9px', fontSize: 11.5 }}
                    onClick={() => setCategory(cat)}
                  >
                    {cat}
                  </button>
                ))}
              </div>
              <div
                style={{
                  display: 'grid',
                  gridTemplateColumns: compact ? 'repeat(2, 1fr)' : 'repeat(auto-fill, minmax(175px, 1fr))',
                  gap: 8,
                }}
              >
                {visibleThemes.map((t) => {
                  const selected = settings.themeId === t.id && !activeCustomTheme;
                  const customMat =
                    selected && settings.surfaceEffect !== 'themeDefault'
                      ? resolved.effectiveMaterialStyle
                      : undefined;
                  return (
                    <button
                      key={t.id}
                      type="button"
                      onClick={() => applyBuiltInTheme(t.id)}
                      {...bindHoverTarget({ kind: 'theme', theme: t, isSelected: selected, customMaterial: customMat })}
                      style={{
                        textAlign: 'left',
                        padding: 10,
                        borderRadius: 10,
                        border: selected ? '2px solid var(--accent)' : '1px solid var(--border)',
                        background: 'var(--bg-subtle)',
                        display: 'flex',
                        flexDirection: 'column',
                        gap: 5,
                      }}
                    >
                      <div style={{ display: 'flex', gap: 4 }}>
                        <span style={{ width: 14, height: 14, borderRadius: 4, background: t.light.panelSurfaceHex, border: '1px solid rgba(0,0,0,0.15)' }} />
                        <span style={{ width: 14, height: 14, borderRadius: 4, background: t.dark.panelSurfaceHex, border: '1px solid rgba(255,255,255,0.15)' }} />
                        <span style={{ width: 14, height: 14, borderRadius: 4, background: t.dark.accentHex }} />
                      </div>
                      <div style={{ fontWeight: 650, fontSize: 12.5 }}>{t.name}</div>
                      <div style={{ fontSize: 11, color: 'var(--text-secondary)', lineHeight: 1.3 }}>
                        {t.tagline}
                      </div>
                    </button>
                  );
                })}
              </div>
            </>
          )}
        </div>
      )}

      {/* Instant Zero-Delay UI Hover Popover Card */}
      {!namePrompt && activeHover && studioContainerRef.current && (
        <StudioHoverPopoverCard
          hover={activeHover}
          containerWidth={studioContainerRef.current.clientWidth}
          containerHeight={studioContainerRef.current.clientHeight}
          compact={compact}
          activeBlurStyle={settings.backdropBlurStyle}
          activeMaterialStyle={resolved.effectiveMaterialStyle}
          baseTheme={baseBuiltInTheme}
        />
      )}

      {/* Inline Save / Rename Theme Modal */}
      {namePrompt && (
        <div
          style={{
            position: 'fixed',
            inset: 0,
            zIndex: 995,
            background: 'rgba(0,0,0,0.45)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
          }}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setNamePrompt(null);
          }}
        >
          <div className="summon-panel" style={{ width: 340, padding: 16, display: 'flex', flexDirection: 'column', gap: 10 }}>
            <strong style={{ fontSize: 14 }}>
              {namePrompt.kind === 'saveNew' ? 'Save to My Themes' : 'Rename Theme'}
            </strong>
            <input
              className="summon-input"
              autoFocus
              value={promptInput}
              onChange={(e) => setPromptInput(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') confirmNamePrompt();
                if (e.key === 'Escape') {
                  e.preventDefault();
                  e.stopPropagation();
                  setNamePrompt(null);
                }
              }}
              placeholder="Theme name…"
            />
            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 8 }}>
              <button type="button" className="summon-btn" onClick={() => setNamePrompt(null)}>
                Cancel
              </button>
              <button
                type="button"
                className="summon-btn primary"
                disabled={!promptInput.trim()}
                onClick={confirmNamePrompt}
              >
                {namePrompt.kind === 'saveNew' ? 'Save Theme' : 'Rename'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

interface StudioHoverPopoverCardProps {
  hover: AnchoredHoverState;
  containerWidth: number;
  containerHeight: number;
  compact: boolean;
  activeBlurStyle: BackdropBlurStyle;
  activeMaterialStyle: ThemeMaterialStyle;
  baseTheme: AppTheme;
}

const StudioHoverPopoverCard: React.FC<StudioHoverPopoverCardProps> = ({
  hover,
  containerWidth,
  containerHeight,
  compact,
  activeBlurStyle,
  activeMaterialStyle,
  baseTheme,
}) => {
  const detail = useMemo(() => {
    const t = hover.target;
    if (t.kind === 'blur') {
      const meta = BACKDROP_BLUR_META[t.style];
      return {
        title: meta.displayName,
        badge: 'Backdrop Blur',
        icon: meta.lucideIcon,
        description: meta.detailedDescription,
        tags: meta.tags,
        isActive: activeBlurStyle === t.style,
      };
    }
    if (t.kind === 'material') {
      const meta = MATERIAL_STYLE_META[t.material];
      return {
        title: meta.displayName,
        badge: baseTheme.traits.materialStyle === t.material ? `${baseTheme.name} Default` : 'Surface Finish',
        icon: meta.lucideIcon,
        description: meta.detailedDescription,
        tags: meta.tags,
        isActive: activeMaterialStyle === t.material,
      };
    }
    const displayedMaterial = t.customMaterial ?? t.theme.traits.materialStyle;
    const matMeta = MATERIAL_STYLE_META[displayedMaterial];
    return {
      title: t.theme.name,
      badge: t.customMaterial ? `${matMeta.displayName} · Custom` : matMeta.displayName,
      icon: matMeta.lucideIcon,
      description: t.customMaterial
        ? `${t.theme.tagline}. Customized with ${matMeta.displayName.toLowerCase()} — click ${t.theme.name} again to restore ${MATERIAL_STYLE_META[t.theme.traits.materialStyle].displayName.toLowerCase()}.`
        : `${t.theme.tagline}. Pairs a dual Light/Dark WCAG AA palette with ${matMeta.displayName.toLowerCase()}.`,
      tags: [t.theme.category, matMeta.displayName, 'Light + Dark'],
      isActive: t.isSelected,
    };
  }, [hover.target, activeBlurStyle, activeMaterialStyle, baseTheme]);

  const cardWidth = Math.min(compact ? 286 : 316, Math.max(210, containerWidth - 16));
  const estHeight = 112;
  const anchorCenterX = hover.anchorRect.left + hover.anchorRect.width / 2;
  const left = Math.min(
    Math.max(8, anchorCenterX - cardWidth / 2),
    Math.max(8, containerWidth - cardWidth - 8)
  );
  const placeAbove =
    hover.anchorRect.top >= estHeight + 14 ||
    hover.anchorRect.top > containerHeight - (hover.anchorRect.top + hover.anchorRect.height);
  const top = placeAbove
    ? Math.max(6, hover.anchorRect.top - estHeight - 8)
    : hover.anchorRect.top + hover.anchorRect.height + 8;
  const caretLeft = Math.max(18, Math.min(cardWidth - 18, anchorCenterX - left));

  return (
    <div
      aria-hidden="true"
      style={{
        position: 'absolute',
        left,
        top,
        width: cardWidth,
        zIndex: 920,
        pointerEvents: 'none',
        padding: '10px 11px',
        borderRadius: 12,
        background: 'var(--bg-panel)',
        border: '1px solid var(--accent)',
        boxShadow: '0 14px 34px rgba(0, 0, 0, 0.36), 0 2px 6px rgba(0, 0, 0, 0.18)',
        display: 'flex',
        flexDirection: 'column',
        gap: 7,
      }}
    >
      <span
        style={{
          position: 'absolute',
          left: caretLeft - 5,
          [placeAbove ? 'bottom' : 'top']: -6,
          width: 10,
          height: 10,
          background: 'var(--bg-panel)',
          transform: 'rotate(45deg)',
          borderLeft: placeAbove ? 'none' : '1px solid var(--accent)',
          borderTop: placeAbove ? 'none' : '1px solid var(--accent)',
          borderRight: placeAbove ? '1px solid var(--accent)' : 'none',
          borderBottom: placeAbove ? '1px solid var(--accent)' : 'none',
        }}
      />
      <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
        <span
          style={{
            width: 26,
            height: 26,
            borderRadius: 7,
            background: 'var(--bg-header)',
            border: '1px solid var(--border)',
            color: 'var(--accent)',
            display: 'inline-flex',
            alignItems: 'center',
            justifyContent: 'center',
            flexShrink: 0,
          }}
        >
          <IconGlyph lucideName={detail.icon} size={13} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 6 }}>
            <strong style={{ fontSize: 12.5, fontFamily: 'var(--font-title)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
              {detail.title}
            </strong>
            {detail.isActive && (
              <span
                style={{
                  fontSize: 9.5,
                  fontWeight: 600,
                  padding: '1px 6px',
                  borderRadius: 99,
                  background: 'var(--bg-header)',
                  color: 'var(--accent)',
                  border: '1px solid var(--accent)',
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: 3,
                }}
              >
                <IconGlyph lucideName="CheckCircle2" size={9.5} />
                Active
              </span>
            )}
          </div>
          <div style={{ fontSize: 10, fontWeight: 600, color: 'var(--accent)' }}>{detail.badge}</div>
        </div>
      </div>
      <div style={{ fontSize: 11.2, lineHeight: 1.45, color: 'var(--text-secondary)' }}>
        {detail.description}
      </div>
      <div style={{ display: 'flex', gap: 5, flexWrap: 'wrap' }}>
        {detail.tags.map((tag) => (
          <span
            key={tag}
            style={{
              fontSize: 9.5,
              fontWeight: 500,
              padding: '2px 6.5px',
              borderRadius: 99,
              background: 'var(--bg-subtle)',
              border: '1px solid var(--border)',
              color: 'var(--text-primary)',
              display: 'inline-flex',
              alignItems: 'center',
              gap: 4,
            }}
          >
            <span style={{ width: 4, height: 4, borderRadius: 99, background: 'var(--accent)' }} />
            {tag}
          </span>
        ))}
      </div>
    </div>
  );
};

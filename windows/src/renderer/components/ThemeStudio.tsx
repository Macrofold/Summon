// Progressive-disclosure 3-route Theme Studio shared by Settings -> Themes & Appearance (`compact: false`)
// and the Floating HUD Quick-Switcher Popover (`compact: true`), mirroring macOS `ThemeStudioView.swift` 1:1.
// Routes: Overview (active showcase) -> Edit Theme (blur, tint, 7 surface materials, glow, overrides, save)
//         -> Change Theme (My Themes CRUD + 18-theme Library across 4 categories).

import React, { useEffect, useMemo, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { isLowContrast } from '../../shared/colorPalette';
import {
  ALL_BACKDROP_BLUR_STYLES,
  ALL_MATERIAL_STYLES,
  ALL_THEMES,
  AppTheme,
  BACKDROP_BLUR_META,
  CLASSIC_THEMES,
  LUMEN_THEMES,
  MATERIAL_STYLE_LABELS,
  STUDIO_CRAFT_THEMES,
  THEME_CATEGORIES,
  ThemeCategory,
  defaultRunningGlowHexForTheme,
  getIconAccentHex,
  getThemeById,
  getThemesInCategory,
  supportsPointerSheen,
} from '../../shared/themes';
import {
  defaultCardSpecForTheme,
  defaultZoneSpecForTheme,
} from '../../shared/elementAppearance';
import {
  AppearancePreference,
  CustomTheme,
  ProfileThemeSettings,
  ReadingTextScale,
  SurfaceEffectPreference,
  ThemeFontStyle,
  ThemeOverrides,
  formatIso8601UtcSeconds,
  newUpperUUID,
  resolveProfileThemeSettings,
} from '../../shared/types';
import {
  AppearanceKnobsEditor,
  cloneComponentAppearanceSpec,
} from '../overlay/inspector/ElementAppearanceEditorSection';
import { useCanvasStore } from '../store/useCanvasStore';
import { useResolvedTheme } from '../theme/ThemeProvider';
import { IconGlyph } from './IconGlyph';
import { InstantTooltip } from './InstantTooltip';

export type ThemeStudioRoute = 'overview' | 'edit' | 'browse';
type StudioRoute = ThemeStudioRoute;
type BrowserSource = 'myThemes' | 'library';
type NamePromptMode =
  | { kind: 'saveNew'; suggestedName: string }
  | { kind: 'rename'; themeId: string; currentName: string };

const FONT_STYLE_LABELS: Record<ThemeFontStyle, string> = {
  system: 'System',
  serif: 'Serif',
  rounded: 'Rounded',
  monospaced: 'Monospace',
};

export interface ThemeStudioProps {
  compact?: boolean;
  onClose?: () => void;
  onRouteChange?: (route: ThemeStudioRoute) => void;
}

export const ThemeStudio: React.FC<ThemeStudioProps> = ({ compact = false, onClose, onRouteChange }) => {
  const settings = useCanvasStore((s) => s.settings);
  const profiles = useCanvasStore((s) => s.profiles);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const mutate = useCanvasStore((s) => s.mutate);
  const resolved = useResolvedTheme();

  const activeProfile = useMemo(
    () => profiles.find((p) => p.id === activeProfileId) ?? profiles[0] ?? null,
    [profiles, activeProfileId]
  );
  const profileTheme = useMemo(
    () => resolveProfileThemeSettings(activeProfile, settings),
    [activeProfile, settings]
  );

  const activeCustomTheme = useMemo(
    () => settings.customThemes.find((t) => t.id === profileTheme.themeId) ?? null,
    [settings.customThemes, profileTheme.themeId]
  );

  const [route, setRouteState] = useState<StudioRoute>('overview');
  const setRoute = (next: StudioRoute) => {
    setRouteState(next);
    onRouteChange?.(next);
  };
  const [browserSource, setBrowserSource] = useState<BrowserSource>(
    activeCustomTheme ? 'myThemes' : 'library'
  );
  const [category, setCategory] = useState<ThemeCategory>('All');
  const [editScheme, setEditScheme] = useState<'light' | 'dark'>(resolved.colorScheme);
  const [editTarget, setEditTarget] = useState<'backdrop' | 'cards' | 'zones'>('backdrop');
  const [namePrompt, setNamePrompt] = useState<NamePromptMode | null>(null);
  const [promptInput, setPromptInput] = useState('');
  const [savedNotice, setSavedNotice] = useState<string | null>(null);

  const visibleThemes = useMemo(() => getThemesInCategory(category), [category]);

  const flashSaved = (msg: string) => {
    setSavedNotice(msg);
    setTimeout(() => {
      setSavedNotice((cur) => (cur === msg ? null : cur));
    }, 2200);
  };

  const applyBuiltInTheme = (themeId: string) => {
    void mutate({
      type: 'updateProfileTheme',
      profileId: activeProfile?.id,
      patch: {
        themeId,
        surfaceEffect: 'themeDefault',
        runningGlowColorHex: defaultRunningGlowHexForTheme(themeId),
        themeOverrides: {},
        hasUnsavedThemeEdits: false,
      },
    });
  };

  const applyCustomTheme = (ct: CustomTheme) => {
    void mutate({
      type: 'updateProfileTheme',
      profileId: activeProfile?.id,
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

  const pendingThemePatchRef = useRef<Partial<ProfileThemeSettings> | null>(null);
  const pendingProfileIdRef = useRef<string | undefined>(undefined);
  const patchDebounceTimerRef = useRef<number | null>(null);

  const flushPendingThemePatch = () => {
    if (patchDebounceTimerRef.current) {
      window.clearTimeout(patchDebounceTimerRef.current);
      patchDebounceTimerRef.current = null;
    }
    const pending = pendingThemePatchRef.current;
    const targetProfileId = pendingProfileIdRef.current;
    if (pending) {
      pendingThemePatchRef.current = null;
      pendingProfileIdRef.current = undefined;
      void mutate({
        type: 'updateProfileTheme',
        profileId: targetProfileId,
        patch: {
          ...pending,
          hasUnsavedThemeEdits: true,
        },
      });
    }
  };

  useEffect(() => flushPendingThemePatch, []);

  const patchThemeEdit = (patch: Partial<ProfileThemeSettings>, debounceMs = 0) => {
    if (debounceMs <= 0) {
      flushPendingThemePatch();
      void mutate({
        type: 'updateProfileTheme',
        profileId: activeProfile?.id,
        patch: {
          ...patch,
          hasUnsavedThemeEdits: true,
        },
      });
      return;
    }
    pendingProfileIdRef.current = activeProfile?.id;
    pendingThemePatchRef.current = {
      ...(pendingThemePatchRef.current ?? {}),
      ...patch,
      ...(patch.themeOverrides
        ? {
            themeOverrides: {
              ...profileTheme.themeOverrides,
              ...(pendingThemePatchRef.current?.themeOverrides ?? {}),
              ...patch.themeOverrides,
            },
          }
        : {}),
    };
    if (patchDebounceTimerRef.current) window.clearTimeout(patchDebounceTimerRef.current);
    patchDebounceTimerRef.current = window.setTimeout(flushPendingThemePatch, debounceMs);
  };

  const patchOverride = (ovPatch: Partial<ThemeOverrides>, debounceMs = 0) => {
    patchThemeEdit(
      {
        themeOverrides: {
          ...profileTheme.themeOverrides,
          ...ovPatch,
        },
      },
      debounceMs
    );
  };

  const triggerSaveFlow = () => {
    if (activeCustomTheme) {
      const updated: CustomTheme = {
        ...activeCustomTheme,
        surfaceEffect: profileTheme.surfaceEffect,
        backdropBlurStyle: profileTheme.backdropBlurStyle,
        backdropBlurIntensity: profileTheme.backdropBlurIntensity,
        backdropTintLight: profileTheme.backdropTintLight,
        backdropTintDark: profileTheme.backdropTintDark,
        runningGlowColorHex: profileTheme.runningGlowColorHex,
        overrides: profileTheme.themeOverrides,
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
        surfaceEffect: profileTheme.surfaceEffect,
        backdropBlurStyle: profileTheme.backdropBlurStyle,
        backdropBlurIntensity: profileTheme.backdropBlurIntensity,
        backdropTintLight: profileTheme.backdropTintLight,
        backdropTintDark: profileTheme.backdropTintDark,
        runningGlowColorHex: profileTheme.runningGlowColorHex,
        overrides: profileTheme.themeOverrides,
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
    <div style={{ position: 'relative', display: 'flex', flexDirection: 'column', gap: compact ? 10 : 16 }}>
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
                App-wide · Active: {resolved.isDark ? 'Dark' : 'Light'}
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
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 6, flexWrap: 'wrap' }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 6, minWidth: 0 }}>
                    <span style={{ fontSize: 10, letterSpacing: '0.06em', fontWeight: 700, color: 'var(--text-tertiary)' }}>
                      THEME · {(activeProfile?.name ?? 'PROFILE').toUpperCase()}
                    </span>
                    {!compact && profiles.length > 1 && (
                      <select
                        className="summon-input"
                        aria-label="Switch active profile for theme"
                        value={activeProfile?.id ?? ''}
                        onChange={(e) => {
                          flushPendingThemePatch();
                          void mutate({ type: 'switchProfile', profileId: e.target.value });
                        }}
                        style={{ padding: '1px 6px', fontSize: 10.5, height: 22 }}
                      >
                        {profiles.map((p) => (
                          <option key={p.id} value={p.id}>
                            {p.name}
                          </option>
                        ))}
                      </select>
                    )}
                  </div>
                  <span
                    style={{
                      fontSize: 10.5,
                      padding: '1px 7px',
                      borderRadius: 99,
                      background: 'var(--bg-header)',
                      border: '1px solid var(--border)',
                    }}
                  >
                    {profileTheme.hasUnsavedThemeEdits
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
                  <span style={{ fontSize: 10.5, padding: '2px 7px', borderRadius: 6, background: 'var(--bg-header)', border: '1px solid var(--border)' }}>
                    {MATERIAL_STYLE_LABELS[resolved.effectiveMaterialStyle]}
                  </span>
                  <span style={{ fontSize: 10.5, padding: '2px 7px', borderRadius: 6, background: 'var(--bg-header)', border: '1px solid var(--border)' }}>
                    {profileTheme.backdropBlurStyle === 'none'
                      ? 'No Blur'
                      : `${BACKDROP_BLUR_META[profileTheme.backdropBlurStyle].displayName} ${Math.round(profileTheme.backdropBlurIntensity * 100)}%`}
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
                      background: profileTheme.runningGlowColorHex,
                      boxShadow: `0 0 6px ${profileTheme.runningGlowColorHex}`,
                    }}
                  />
                  Glow
                </span>
                <span>
                  Tint: {Math.round(profileTheme.backdropTintLight * 100)}% L · {Math.round(profileTheme.backdropTintDark * 100)}% D
                </span>
              </div>

              <div style={{ display: 'flex', gap: 6 }}>
                {profileTheme.hasUnsavedThemeEdits && (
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
                    flushPendingThemePatch();
                    if (activeCustomTheme) {
                      applyCustomTheme(activeCustomTheme);
                    } else {
                      applyBuiltInTheme(resolved.theme.id);
                    }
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

          {/* 3-Tab Edit Target Selector: Backdrop | Cards | Zones */}
          <div style={{ display: 'flex', gap: 5 }}>
            {(
              [
                { id: 'backdrop', label: 'Backdrop' },
                { id: 'cards', label: 'Cards' },
                { id: 'zones', label: 'Zones' },
              ] as const
            ).map((tab) => (
              <button
                key={tab.id}
                type="button"
                className={`summon-btn${editTarget === tab.id ? ' primary' : ''}`}
                style={{ flex: 1, fontSize: 11.5, padding: '5px 8px' }}
                onClick={() => setEditTarget(tab.id)}
              >
                {tab.label}
              </button>
            ))}
          </div>

          {editTarget === 'cards' && (
            <div style={cardBoxStyle}>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
                <strong style={{ fontSize: 12.5 }}>Default Card Appearance</strong>
                <span style={{ fontSize: 11, color: 'var(--text-secondary)' }}>
                  Applies to every card following this theme across Light &amp; Dark modes. Cards with custom edits keep their own style.
                </span>
              </div>
              <AppearanceKnobsEditor
                spec={defaultCardSpecForTheme(
                  getThemeById(profileTheme.themeId, settings.customThemes),
                  profileTheme.themeOverrides,
                  profileTheme.surfaceEffect
                )}
                defaultScheme={resolved.colorScheme}
                isZone={false}
                onResetDefaults={() => patchOverride({ cardDefaults: null })}
                onMutateSpec={(mutator) => {
                  const base = defaultCardSpecForTheme(
                    getThemeById(profileTheme.themeId, settings.customThemes),
                    profileTheme.themeOverrides,
                    profileTheme.surfaceEffect
                  );
                  const draft = cloneComponentAppearanceSpec(base);
                  mutator(draft);
                  patchOverride({ cardDefaults: draft });
                }}
              />
            </div>
          )}

          {editTarget === 'zones' && (
            <div style={cardBoxStyle}>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
                <strong style={{ fontSize: 12.5 }}>Default Zone Appearance</strong>
                <span style={{ fontSize: 11, color: 'var(--text-secondary)' }}>
                  Applies to every spatial zone following this theme across Light &amp; Dark modes (including default blur strength &amp; opacity).
                </span>
              </div>
              <AppearanceKnobsEditor
                spec={defaultZoneSpecForTheme(
                  getThemeById(profileTheme.themeId, settings.customThemes),
                  profileTheme.themeOverrides
                )}
                defaultScheme={resolved.colorScheme}
                isZone={true}
                onResetDefaults={() => patchOverride({ zoneDefaults: null })}
                onMutateSpec={(mutator) => {
                  const base = defaultZoneSpecForTheme(
                    getThemeById(profileTheme.themeId, settings.customThemes),
                    profileTheme.themeOverrides
                  );
                  const draft = cloneComponentAppearanceSpec(base);
                  mutator(draft);
                  patchOverride({ zoneDefaults: draft });
                }}
              />
            </div>
          )}

          {editTarget === 'backdrop' && (
          <>
          {/* Backdrop Blur & Tint */}
          <div style={cardBoxStyle}>
            <strong style={{ fontSize: 12.5 }}>Backdrop Blur &amp; Tint</strong>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 6 }}>
              {ALL_BACKDROP_BLUR_STYLES.map((styleId) => (
                <InstantTooltip
                  key={styleId}
                  label={BACKDROP_BLUR_META[styleId].displayName}
                  subtitle={BACKDROP_BLUR_META[styleId].detailedDescription}
                  tags={BACKDROP_BLUR_META[styleId].tags}
                >
                  <button
                    type="button"
                    className={`summon-btn${profileTheme.backdropBlurStyle === styleId ? ' primary' : ''}`}
                    style={{ fontSize: 11.5, padding: '5px 6px' }}
                    onClick={() => patchThemeEdit({ backdropBlurStyle: styleId })}
                  >
                    {BACKDROP_BLUR_META[styleId].displayName}
                  </button>
                </InstantTooltip>
              ))}
            </div>

            {profileTheme.backdropBlurStyle !== 'none' && (
              <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                  Blur Strength ({Math.round(profileTheme.backdropBlurIntensity * 100)}%)
                </span>
                <input
                  type="range"
                  min={0}
                  max={1}
                  step={0.05}
                  value={profileTheme.backdropBlurIntensity}
                  onChange={(e) => patchThemeEdit({ backdropBlurIntensity: Number(e.target.value) }, 90)}
                  onPointerUp={flushPendingThemePatch}
                />
              </label>
            )}

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10 }}>
              <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                  Light Tint ({Math.round(profileTheme.backdropTintLight * 100)}%)
                </span>
                <input
                  type="range"
                  min={0}
                  max={0.6}
                  step={0.02}
                  value={profileTheme.backdropTintLight}
                  onChange={(e) => patchThemeEdit({ backdropTintLight: Number(e.target.value) }, 90)}
                  onPointerUp={flushPendingThemePatch}
                />
              </label>
              <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
                  Dark Tint ({Math.round(profileTheme.backdropTintDark * 100)}%)
                </span>
                <input
                  type="range"
                  min={0}
                  max={0.6}
                  step={0.02}
                  value={profileTheme.backdropTintDark}
                  onChange={(e) => patchThemeEdit({ backdropTintDark: Number(e.target.value) }, 90)}
                  onPointerUp={flushPendingThemePatch}
                />
              </label>
            </div>
          </div>

          {/* Surface Materials (All 8 finishes + Theme Default) */}
          <div style={cardBoxStyle}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8 }}>
              <strong style={{ fontSize: 12.5 }}>Surface Material (8 Finishes)</strong>
              {supportsPointerSheen(resolved.effectiveMaterialStyle) && (
                <span className="summon-tag-pill">Cursor Sheen</span>
              )}
            </div>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, minmax(0, 1fr))', gap: 6 }}>
              {(['themeDefault', ...ALL_MATERIAL_STYLES] as SurfaceEffectPreference[]).map((mat) => (
                <button
                  key={mat}
                  type="button"
                  className={`summon-btn${profileTheme.surfaceEffect === mat ? ' primary' : ''}`}
                  style={{ fontSize: 11.5, padding: '5px 7px' }}
                  onClick={() => patchThemeEdit({ surfaceEffect: mat })}
                >
                  {mat === 'themeDefault' ? 'Theme Default' : MATERIAL_STYLE_LABELS[mat]}
                </button>
              ))}
            </div>
            <div style={{ fontSize: 11, color: 'var(--text-secondary)', lineHeight: 1.38 }}>
              {supportsPointerSheen(resolved.effectiveMaterialStyle)
                ? 'Slow gradient glass finish active — card surfaces respond to pointer movement with a subtle cursor-follow sheen.'
                : 'Choose Clear, Frosted, Smoked, Prism, or Machined Matte for slow-gradient card surfaces with cursor-follow sheen.'}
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
                      ? profileTheme.themeOverrides.lightAccentHex
                      : profileTheme.themeOverrides.darkAccentHex) ||
                    (editScheme === 'light' ? resolved.theme.light.accentHex : resolved.theme.dark.accentHex)
                  }
                  onChange={(e) =>
                    patchOverride(
                      editScheme === 'light'
                        ? { lightAccentHex: e.target.value }
                        : { darkAccentHex: e.target.value },
                      110
                    )
                  }
                  onBlur={flushPendingThemePatch}
                  style={{ width: 28, height: 24, border: 'none', background: 'transparent' }}
                />
              </label>

              <label style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 12 }}>
                Surface
                <input
                  type="color"
                  value={
                    (editScheme === 'light'
                      ? profileTheme.themeOverrides.lightPanelSurfaceHex
                      : profileTheme.themeOverrides.darkPanelSurfaceHex) ||
                    (editScheme === 'light'
                      ? resolved.theme.light.panelSurfaceHex
                      : resolved.theme.dark.panelSurfaceHex)
                  }
                  onChange={(e) =>
                    patchOverride(
                      editScheme === 'light'
                        ? { lightPanelSurfaceHex: e.target.value }
                        : { darkPanelSurfaceHex: e.target.value },
                      110
                    )
                  }
                  onBlur={flushPendingThemePatch}
                  style={{ width: 28, height: 24, border: 'none', background: 'transparent' }}
                />
              </label>

              <label style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 12 }}>
                Running Glow
                <input
                  type="color"
                  value={profileTheme.runningGlowColorHex}
                  onChange={(e) => patchThemeEdit({ runningGlowColorHex: e.target.value }, 110)}
                  onBlur={flushPendingThemePatch}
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
                  Card Radius ({Math.round(profileTheme.themeOverrides.cardCornerRadius ?? resolved.theme.traits.cardCornerRadius)} px)
                </span>
                <input
                  type="range"
                  min={3}
                  max={22}
                  step={1}
                  value={profileTheme.themeOverrides.cardCornerRadius ?? resolved.theme.traits.cardCornerRadius}
                  onChange={(e) => patchOverride({ cardCornerRadius: Number(e.target.value) }, 90)}
                  onPointerUp={flushPendingThemePatch}
                />
              </label>

              <label style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>Title Font</span>
                <select
                  className="summon-input"
                  value={profileTheme.themeOverrides.titleFontStyle ?? resolved.theme.traits.titleFont}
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
          </div>
          </>
          )}

          {compact && (
            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 6, paddingTop: 4 }}>
              <button
                type="button"
                className="summon-btn"
                onClick={() => {
                  flushPendingThemePatch();
                  if (activeCustomTheme) {
                    applyCustomTheme(activeCustomTheme);
                  } else {
                    applyBuiltInTheme(resolved.theme.id);
                  }
                }}
              >
                Revert
              </button>
              <button type="button" className="summon-btn primary" onClick={triggerSaveFlow}>
                {activeCustomTheme ? 'Save' : 'Save Theme…'}
              </button>
            </div>
          )}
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
                  const selected = profileTheme.themeId === ct.id;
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
              {(() => {
                const renderThemeTile = (t: AppTheme) => {
                  const selected = profileTheme.themeId === t.id && !profileTheme.hasUnsavedThemeEdits;
                  const pal = resolved.isDark ? t.dark : t.light;
                  const materialLabel = MATERIAL_STYLE_LABELS[t.traits.materialStyle];
                  return (
                    <InstantTooltip
                      key={t.id}
                      label={`${t.name} · ${materialLabel}`}
                      subtitle={t.tagline}
                      tags={[materialLabel, t.category, 'Light & Dark']}
                    >
                      <button
                        type="button"
                        onClick={() => applyBuiltInTheme(t.id)}
                        style={{
                          textAlign: 'left',
                          padding: 10,
                          borderRadius: Math.max(6, Math.min(14, t.traits.cardCornerRadius)),
                          border: selected ? '2px solid var(--icon-accent, var(--accent))' : '1px solid var(--border)',
                          background: 'var(--bg-panel)',
                          display: 'flex',
                          flexDirection: 'column',
                          gap: 5,
                        }}
                      >
                        <div style={{ display: 'flex', alignItems: 'center', gap: 4 }}>
                          <span style={{ width: 14, height: 14, borderRadius: 4, background: t.light.panelSurfaceHex, border: '1px solid rgba(0,0,0,0.16)' }} />
                          <span style={{ width: 14, height: 14, borderRadius: 4, background: t.dark.panelSurfaceHex, border: '1px solid rgba(255,255,255,0.18)' }} />
                          <span style={{ width: 14, height: 14, borderRadius: 4, background: getIconAccentHex(pal) }} />
                          <span style={{ marginLeft: 'auto', fontSize: 9.5, fontFamily: 'var(--font-mono)', color: 'var(--text-tertiary)' }}>
                            {materialLabel}
                          </span>
                        </div>
                        <div
                          style={{
                            fontWeight: t.traits.titleWeight ?? 600,
                            fontSize: 13,
                            fontFamily: t.traits.customTitleFontFamily ?? 'var(--font-title)',
                          }}
                        >
                          {t.name}
                        </div>
                        <div style={{ fontSize: 11, color: 'var(--text-secondary)', lineHeight: 1.32 }}>
                          {t.tagline}
                        </div>
                      </button>
                    </InstantTooltip>
                  );
                };

                const gridStyle: React.CSSProperties = {
                  display: 'grid',
                  gridTemplateColumns: compact ? 'repeat(auto-fill, minmax(220px, 1fr))' : 'repeat(auto-fill, minmax(210px, 1fr))',
                  gap: 10,
                };

                if (category === 'All') {
                  return (
                    <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
                      <div style={{ display: 'flex', flexDirection: 'column', gap: 7 }}>
                        <span className="summon-eyebrow">
                          Lumen Design System · {LUMEN_THEMES.length}
                        </span>
                        <div style={gridStyle}>{LUMEN_THEMES.map(renderThemeTile)}</div>
                      </div>
                      <div style={{ borderTop: '1px solid var(--border)', paddingTop: 12, display: 'flex', flexDirection: 'column', gap: 7 }}>
                        <span className="summon-eyebrow">
                          Studio Craft · {STUDIO_CRAFT_THEMES.length}
                        </span>
                        <div style={gridStyle}>{STUDIO_CRAFT_THEMES.map(renderThemeTile)}</div>
                      </div>
                      <div style={{ borderTop: '1px solid var(--border)', paddingTop: 12, display: 'flex', flexDirection: 'column', gap: 7 }}>
                        <span className="summon-eyebrow">
                          Classic Themes · {CLASSIC_THEMES.length}
                        </span>
                        <div style={gridStyle}>{CLASSIC_THEMES.map(renderThemeTile)}</div>
                      </div>
                    </div>
                  );
                }

                return <div style={gridStyle}>{visibleThemes.map(renderThemeTile)}</div>;
              })()}
            </>
          )}
        </div>
      )}

      {/* Inline Save / Rename Theme Modal (portaled to document.body so transformed ancestors never clip position: fixed) */}
      {namePrompt &&
        createPortal(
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
          </div>,
          document.body
        )}
    </div>
  );
};

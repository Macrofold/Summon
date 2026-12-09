// First-class Spatial Zone Inspector built from the shared `InspectorShell`,
// `ElementIdentitySection`, `CollapsibleSection`, and `ElementAppearanceEditorSection` hierarchy.

import React, { useEffect, useState } from 'react';
import { PRESET_THEME_DEFAULT } from '../../../shared/colorPalette';
import {
  buildElementSurfaceCss,
  getEffectiveZoneBinding,
  resolveZoneAppearance,
} from '../../../shared/elementAppearance';
import { SpatialZone, SpatialZoneTint, resolveProfileThemeSettings } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { useCanvasStore } from '../../store/useCanvasStore';
import { useResolvedTheme } from '../../theme/ThemeProvider';
import {
  AppearanceKnobsEditor,
  ElementAppearanceSourceBar,
  buildMutatedCustomAppearance,
} from './ElementAppearanceEditorSection';
import { CollapsibleSection, ElementIdentitySection } from './InspectorSections';
import { InspectorShell } from './InspectorShell';

const EMPTY_MEMBER_IDS: string[] = [];

const ZONE_TINT_OPTIONS: Array<{ id: SpatialZoneTint; label: string; rgb: string; hex: string }> = [
  { id: 'neutral', label: 'Neutral', rgb: '148, 163, 184', hex: '#94A3B8' },
  { id: 'slate', label: 'Slate', rgb: '100, 116, 139', hex: '#64748B' },
  { id: 'blue', label: 'Blue', rgb: '59, 130, 246', hex: '#3B82F6' },
  { id: 'teal', label: 'Teal', rgb: '20, 184, 166', hex: '#14B8A6' },
  { id: 'green', label: 'Green', rgb: '34, 197, 94', hex: '#22C55E' },
  { id: 'amber', label: 'Amber', rgb: '245, 158, 11', hex: '#F59E0B' },
  { id: 'rose', label: 'Rose', rgb: '244, 63, 94', hex: '#F43F5E' },
  { id: 'violet', label: 'Violet', rgb: '139, 92, 246', hex: '#8B5CF6' },
];

export const ZoneInspectorContent: React.FC<{ zoneId: string }> = ({ zoneId }) => {
  const zone = useCanvasStore((s) => s.zonesById[zoneId]);
  const memberIds = useCanvasStore((s) =>
    s.zonesById[zoneId]?.isMinimized
      ? (s.zonesById[zoneId]?.minimizedCardIds ?? EMPTY_MEMBER_IDS)
      : (s.zoneMemberCardIdsByZoneId[zoneId] ?? EMPTY_MEMBER_IDS)
  );
  const settings = useCanvasStore((s) => s.settings);
  const profiles = useCanvasStore((s) => s.profiles);
  const activeProfileId = useCanvasStore((s) => s.activeProfileId);
  const reduceTransparency = useCanvasStore((s) => s.reduceTransparency);
  const mutate = useCanvasStore((s) => s.mutate);
  const toggleZoneMinimized = useCanvasStore((s) => s.toggleZoneMinimized);
  const closeInspector = useCanvasStore((s) => s.closeInspector);
  const showToast = useCanvasStore((s) => s.showToast);
  const resolvedTheme = useResolvedTheme();

  const [titleInput, setTitleInput] = useState(zone?.title ?? '');
  const [descriptionInput, setDescriptionInput] = useState(zone?.zoneDescription ?? '');
  const [appearanceExpanded, setAppearanceExpanded] = useState(true);
  const [confirmingDelete, setConfirmingDelete] = useState(false);

  useEffect(() => {
    if (!zone) return;
    setTitleInput(zone.title);
    setDescriptionInput(zone.zoneDescription ?? '');
    setConfirmingDelete(false);
  }, [zone?.id]);

  if (!zone) return null;

  const ownerProfile =
    profiles.find((p) => p.id === zone.profileId) ??
    profiles.find((p) => p.id === activeProfileId) ??
    profiles[0];
  const profileTheme = resolveProfileThemeSettings(ownerProfile, settings);
  const zoneBinding = getEffectiveZoneBinding(zone);
  const resolvedZone = resolveZoneAppearance(
    zone,
    resolvedTheme.colorScheme,
    profileTheme,
    settings.customThemes,
    profileTheme.hasUnsavedThemeEdits ? profileTheme : null
  );
  const zonePreviewCss = buildElementSurfaceCss(resolvedZone, {
    reduceTransparency,
    includeShadow: true,
  });

  const updateZone = (patch: Partial<SpatialZone>) => {
    void mutate({
      type: 'upsertZone',
      zone: {
        ...zone,
        ...patch,
      },
    });
  };

  const handleDeleteRequest = () => {
    if (memberIds.length > 0) {
      setConfirmingDelete(true);
    } else {
      void mutate({ type: 'deleteZone', zoneId: zone.id, deleteContainedCards: false });
      closeInspector();
    }
  };

  return (
    <InspectorShell
      surface={{ kind: 'zoneEditor', zoneId: zone.id }}
      headerTitle="Edit Zone"
      typeBadgeLabel="Zone"
      headerIcon={<IconGlyph lucideName="Layers" size={15} style={{ color: 'var(--accent)' }} />}
      deleteLabel="Delete Zone"
      onDelete={handleDeleteRequest}
      onClose={closeInspector}
      minSize={{ width: 420, height: 420 }}
    >
      {/* 1. Shared Title & Description */}
      <ElementIdentitySection
        titleLabel="Title"
        titlePlaceholder="Zone title"
        titleValue={titleInput}
        onTitleChange={(val) => {
          setTitleInput(val);
          updateZone({ title: val.trim() || 'Zone' });
        }}
        descriptionLabel="Description (optional)"
        descriptionPlaceholder="Shown when hovering this zone's title…"
        descriptionValue={descriptionInput}
        onDescriptionChange={(val) => {
          setDescriptionInput(val);
          updateZone({ zoneDescription: val });
        }}
        multilineDescription
      />

      {/* 2. Unified Appearance, Theme Binding, Editable Blur Bar & Light/Dark Knobs */}
      <CollapsibleSection
        title="Appearance"
        iconName="Palette"
        expanded={appearanceExpanded}
        onToggle={() => setAppearanceExpanded((v) => !v)}
      >
        {/* Live Zone Preview Tile over Gradient Backdrop */}
        <div
          style={{
            borderRadius: 10,
            padding: 8,
            background: resolvedTheme.isDark
              ? 'linear-gradient(135deg, #1E293B, #312E81)'
              : 'linear-gradient(135deg, #DBEAFE, #E0E7FF)',
            display: 'flex',
          }}
        >
          <div
            style={{
              ...zonePreviewCss,
              flex: 1,
              padding: '8px 10px',
              minHeight: 54,
              display: 'flex',
              flexDirection: 'column',
              justifyContent: 'space-between',
              gap: 3,
              overflow: 'hidden',
            }}
          >
            <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 6 }}>
              <span
                style={{
                  fontFamily: resolvedZone.titleFontCss,
                  fontSize: 12,
                  fontWeight: 700,
                  whiteSpace: 'nowrap',
                  overflow: 'hidden',
                  textOverflow: 'ellipsis',
                }}
              >
                {zone.title || 'Zone'}
              </span>
              <span style={{ fontSize: 10, opacity: 0.78 }}>
                {resolvedZone.hasLiveBlur
                  ? `Blur ${Math.round(resolvedZone.blurIntensity * 100)}%`
                  : 'Flat'}
              </span>
            </div>
            <span style={{ fontFamily: resolvedZone.bodyFontCss, fontSize: 10.5, opacity: 0.76 }}>
              {memberIds.length} {memberIds.length === 1 ? 'card' : 'cards'} · {resolvedZone.effectiveThemeName}
            </span>
          </div>
        </div>

        {/* 3-State Binding Source Bar (Workspace Theme / Theme / Custom + Save as Theme) */}
        <ElementAppearanceSourceBar
          binding={zoneBinding}
          resolved={resolvedZone}
          profileTheme={profileTheme}
          customThemes={settings.customThemes}
          isZone={true}
          onSelectWorkspaceTheme={() =>
            updateZone({
              appearance: { source: 'workspace' },
              tint: 'neutral',
              surfaceStyle: 'frosted_blur',
              backgroundColorHex: null,
              foregroundColorHex: null,
              darkBackgroundColorHex: null,
              darkForegroundColorHex: null,
              colorPresetId: PRESET_THEME_DEFAULT.id,
            })
          }
          onSelectThemeId={(themeId) =>
            updateZone({
              appearance: { source: 'theme', themeId },
              tint: 'neutral',
              surfaceStyle: 'frosted_blur',
              backgroundColorHex: null,
              foregroundColorHex: null,
              darkBackgroundColorHex: null,
              darkForegroundColorHex: null,
              colorPresetId: PRESET_THEME_DEFAULT.id,
            })
          }
          onSaveAsCustomTheme={(customTheme) => {
            void mutate({ type: 'saveCustomTheme', theme: customTheme, applyToActiveProfile: false });
            updateZone({
              appearance: { source: 'theme', themeId: customTheme.id },
              tint: 'neutral',
              backgroundColorHex: null,
              foregroundColorHex: null,
              darkBackgroundColorHex: null,
              darkForegroundColorHex: null,
              colorPresetId: PRESET_THEME_DEFAULT.id,
            });
            showToast(`Saved “${customTheme.name}” to My Themes.`, 'info');
          }}
        />

        {/* Quick Accent Tint Chips */}
        <div style={{ display: 'flex', flexDirection: 'column', gap: 5 }}>
          <span style={{ fontSize: 11, fontWeight: 600, color: 'var(--text-secondary)' }}>
            Quick Accent Tint
          </span>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5 }}>
            {ZONE_TINT_OPTIONS.map((t) => {
              const selected = zone.tint === t.id;
              return (
                <button
                  key={t.id}
                  type="button"
                  onClick={() => {
                    const next = buildMutatedCustomAppearance(resolvedZone, (draft) => {
                      if (!draft.light) draft.light = {};
                      if (!draft.dark) draft.dark = {};
                      draft.light.accentColorHex = t.hex;
                      draft.dark.accentColorHex = t.hex;
                      draft.light.borderColorHex = t.hex;
                      draft.dark.borderColorHex = t.hex;
                    });
                    updateZone({
                      tint: t.id,
                      appearance: next.appearance,
                      surfaceStyle: next.legacyZoneSurfaceStyle,
                      ...next.legacyColors,
                    });
                  }}
                  style={{
                    display: 'inline-flex',
                    alignItems: 'center',
                    gap: 5,
                    padding: '3px 8px',
                    borderRadius: 7,
                    fontSize: 11,
                    fontWeight: 500,
                    background: selected ? `rgba(${t.rgb}, 0.18)` : 'var(--bg-subtle)',
                    border: selected ? '1.5px solid var(--accent)' : '1px solid var(--border)',
                    color: 'var(--text-primary)',
                    cursor: 'pointer',
                  }}
                >
                  <span
                    style={{
                      width: 8,
                      height: 8,
                      borderRadius: '50%',
                      background: `rgb(${t.rgb})`,
                      flexShrink: 0,
                    }}
                  />
                  {t.label}
                </button>
              );
            })}
          </div>
        </div>

        {/* Full Light & Dark Appearance Knobs with Always-Visible Editable Blur Bar */}
        <AppearanceKnobsEditor
          spec={resolvedZone.fullSpec}
          defaultScheme={resolvedTheme.colorScheme}
          isZone={true}
          onMutateSpec={(mutator) => {
            const next = buildMutatedCustomAppearance(resolvedZone, mutator);
            updateZone({
              appearance: next.appearance,
              surfaceStyle: next.legacyZoneSurfaceStyle,
              ...next.legacyColors,
            });
          }}
        />
      </CollapsibleSection>

      {/* 3. Zone State & Contents */}
      <div
        style={{
          borderTop: '1px solid var(--border)',
          paddingTop: 12,
          display: 'flex',
          flexDirection: 'column',
          gap: 8,
        }}
      >
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
            <strong style={{ fontSize: 12.5 }}>Zone State &amp; Contents</strong>
            <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
              {memberIds.length === 0
                ? 'No cards currently inside this zone'
                : `${memberIds.length} ${memberIds.length === 1 ? 'card' : 'cards'} grouped in this zone`}
            </span>
          </div>
          <button
            type="button"
            className="summon-btn"
            style={{ fontSize: 12, padding: '5px 10px' }}
            onClick={() => void toggleZoneMinimized(zone.id)}
          >
            <IconGlyph lucideName={zone.isMinimized ? 'Maximize2' : 'Minimize2'} size={13} />
            {zone.isMinimized ? 'Expand Zone' : 'Minimize Zone'}
          </button>
        </div>
        <span style={{ fontSize: 11, color: 'var(--text-secondary)', opacity: 0.82 }}>
          Drag a zone to move it together with its cards. Hold Alt while dragging to move only the zone frame, or hold Shift to snap to the grid.
        </span>
      </div>

      {/* 4. Safe Delete Confirmation when cards are grouped inside */}
      {confirmingDelete && (
        <div
          style={{
            padding: 12,
            borderRadius: 10,
            background: 'rgba(239, 68, 68, 0.10)',
            border: '1px solid rgba(239, 68, 68, 0.35)',
            display: 'flex',
            flexDirection: 'column',
            gap: 8,
          }}
        >
          <strong style={{ fontSize: 12.5 }}>Delete “{zone.title || 'Zone'}”?</strong>
          <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>
            This zone contains {memberIds.length} {memberIds.length === 1 ? 'card' : 'cards'}. Choose whether to keep those cards on the canvas or delete them with the zone.
          </span>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, alignItems: 'center' }}>
            <button
              type="button"
              className="summon-btn"
              onClick={() => {
                setConfirmingDelete(false);
                void mutate({ type: 'deleteZone', zoneId: zone.id, deleteContainedCards: false });
                closeInspector();
              }}
            >
              Delete Zone (Keep Cards)
            </button>
            <button
              type="button"
              className="summon-btn danger"
              onClick={() => {
                setConfirmingDelete(false);
                void mutate({ type: 'deleteZone', zoneId: zone.id, deleteContainedCards: true });
                closeInspector();
              }}
            >
              Delete Zone &amp; {memberIds.length} {memberIds.length === 1 ? 'Card' : 'Cards'}
            </button>
            <button
              type="button"
              className="summon-btn"
              style={{ marginLeft: 'auto' }}
              onClick={() => setConfirmingDelete(false)}
            >
              Cancel
            </button>
          </div>
        </div>
      )}
    </InspectorShell>
  );
};

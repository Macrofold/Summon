// First-class Spatial Zone Inspector built from the shared `InspectorShell`,
// `ElementIdentitySection`, `CollapsibleSection`, and `ElementColorAppearanceSection` hierarchy.

import React, { useEffect, useState } from 'react';
import { hexToRgba } from '../../../shared/colorPalette';
import { resolveZoneColorsForTheme, zoneHasCustomSurfaceColors } from '../../../shared/themes';
import { SpatialZone, SpatialZoneSurfaceStyle, SpatialZoneTint } from '../../../shared/types';
import { IconGlyph } from '../../components/IconGlyph';
import { useCanvasStore } from '../../store/useCanvasStore';
import { useResolvedTheme } from '../../theme/ThemeProvider';
import {
  CollapsibleSection,
  ElementColorAppearanceSection,
  ElementIdentitySection,
} from './InspectorSections';
import { InspectorShell } from './InspectorShell';

const EMPTY_MEMBER_IDS: string[] = [];

const ZONE_TINT_OPTIONS: Array<{ id: SpatialZoneTint; label: string; rgb: string }> = [
  { id: 'neutral', label: 'Neutral', rgb: '148, 163, 184' },
  { id: 'slate', label: 'Slate', rgb: '100, 116, 139' },
  { id: 'blue', label: 'Blue', rgb: '59, 130, 246' },
  { id: 'teal', label: 'Teal', rgb: '20, 184, 166' },
  { id: 'green', label: 'Green', rgb: '34, 197, 94' },
  { id: 'amber', label: 'Amber', rgb: '245, 158, 11' },
  { id: 'rose', label: 'Rose', rgb: '244, 63, 94' },
  { id: 'violet', label: 'Violet', rgb: '139, 92, 246' },
];

export const ZoneInspectorContent: React.FC<{ zoneId: string }> = ({ zoneId }) => {
  const zone = useCanvasStore((s) => s.zonesById[zoneId]);
  const memberIds = useCanvasStore((s) =>
    s.zonesById[zoneId]?.isMinimized
      ? (s.zonesById[zoneId]?.minimizedCardIds ?? EMPTY_MEMBER_IDS)
      : (s.zoneMemberCardIdsByZoneId[zoneId] ?? EMPTY_MEMBER_IDS)
  );
  const mutate = useCanvasStore((s) => s.mutate);
  const toggleZoneMinimized = useCanvasStore((s) => s.toggleZoneMinimized);
  const closeInspector = useCanvasStore((s) => s.closeInspector);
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

  const surfaceStyle: SpatialZoneSurfaceStyle = zone.surfaceStyle ?? 'frosted_blur';
  const hasCustomColor = zoneHasCustomSurfaceColors(zone);
  const resolvedColors = resolveZoneColorsForTheme(zone, resolvedTheme);
  const tintMeta = ZONE_TINT_OPTIONS.find((t) => t.id === zone.tint) ?? ZONE_TINT_OPTIONS[0];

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

  const previewBg =
    surfaceStyle === 'frosted_blur'
      ? hasCustomColor
        ? hexToRgba(resolvedColors.backgroundHex, resolvedTheme.isDark ? 0.22 : 0.24)
        : `linear-gradient(180deg, rgba(255,255,255,${resolvedTheme.isDark ? 0.04 : 0.12}) 0%, transparent 45%), ${hexToRgba(
            resolvedTheme.palette.panelSurfaceHex,
            resolvedTheme.isDark ? 0.08 : 0.10
          )}`
      : hasCustomColor
        ? resolvedColors.backgroundHex
        : resolvedTheme.palette.panelSurfaceHex;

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

      {/* 2. Surface Style, Accent Tint & Custom Light/Dark Colors */}
      <CollapsibleSection
        title="Appearance"
        iconName="Palette"
        expanded={appearanceExpanded}
        onToggle={() => setAppearanceExpanded((v) => !v)}
      >
        {/* Surface Style + Live Preview */}
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12 }}>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
            <span style={{ fontSize: 11.5, fontWeight: 600, color: 'var(--text-secondary)' }}>
              Surface Style
            </span>
            <div style={{ display: 'flex', gap: 5 }}>
              {([
                { id: 'frosted_blur', label: 'Frosted Blur' },
                { id: 'clean_flat', label: 'Clean Flat' },
              ] as const).map((opt) => (
                <button
                  key={opt.id}
                  type="button"
                  className={`summon-btn${surfaceStyle === opt.id ? ' primary' : ''}`}
                  style={{ padding: '4px 10px', fontSize: 12 }}
                  onClick={() => updateZone({ surfaceStyle: opt.id })}
                >
                  {opt.label}
                </button>
              ))}
            </div>
            <span style={{ fontSize: 11, color: 'var(--text-secondary)' }}>
              {surfaceStyle === 'frosted_blur'
                ? 'Frosted translucent backdrop (default)'
                : 'Crisp matte surface matching Lumen cards'}
            </span>
          </div>

          {/* Live Zone Preview Tile */}
          <div
            style={{
              width: 116,
              height: 58,
              borderRadius: 10,
              padding: 4,
              flexShrink: 0,
              background: resolvedTheme.isDark
                ? 'linear-gradient(135deg, #1E293B, #312E81)'
                : 'linear-gradient(135deg, #DBEAFE, #E0E7FF)',
              display: 'flex',
            }}
          >
            <div
              style={{
                flex: 1,
                borderRadius: 7,
                padding: '6px 8px',
                background: previewBg,
                backdropFilter: surfaceStyle === 'frosted_blur' ? 'blur(3px) saturate(1.04)' : 'none',
                border: `1px solid rgba(${tintMeta.rgb}, 0.45)`,
                color: hasCustomColor ? resolvedColors.foregroundHex : 'var(--text-primary)',
                display: 'flex',
                flexDirection: 'column',
                justifyContent: 'flex-start',
                gap: 2,
                overflow: 'hidden',
              }}
            >
              <span
                style={{
                  fontSize: 10,
                  fontWeight: 700,
                  whiteSpace: 'nowrap',
                  overflow: 'hidden',
                  textOverflow: 'ellipsis',
                }}
              >
                {zone.title || 'Zone'}
              </span>
              <span style={{ fontSize: 9, opacity: 0.72 }}>
                {memberIds.length} {memberIds.length === 1 ? 'card' : 'cards'}
              </span>
            </div>
          </div>
        </div>

        {/* Accent Tint Chips */}
        <div style={{ display: 'flex', flexDirection: 'column', gap: 5 }}>
          <span style={{ fontSize: 11.5, fontWeight: 600, color: 'var(--text-secondary)' }}>
            Accent Tint
          </span>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
            {ZONE_TINT_OPTIONS.map((t) => {
              const selected = zone.tint === t.id;
              return (
                <button
                  key={t.id}
                  type="button"
                  onClick={() => updateZone({ tint: t.id })}
                  style={{
                    display: 'inline-flex',
                    alignItems: 'center',
                    gap: 6,
                    padding: '4px 9px',
                    borderRadius: 7,
                    fontSize: 11.5,
                    fontWeight: 500,
                    background: selected ? `rgba(${t.rgb}, 0.18)` : 'var(--bg-subtle)',
                    border: selected ? '1.5px solid var(--accent)' : '1px solid var(--border)',
                    color: 'var(--text-primary)',
                    cursor: 'pointer',
                  }}
                >
                  <span
                    style={{
                      width: 9,
                      height: 9,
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

        {/* Shared Light/Dark Presets & Custom Surface Colors */}
        <ElementColorAppearanceSection
          colorPresetId={zone.colorPresetId}
          resolvedColors={resolvedColors}
          resolvedTheme={resolvedTheme}
          clearCustomColorsOnThemeDefault
          onPatchColors={(patch) => updateZone(patch)}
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

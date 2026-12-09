import { extractFieldMetadata } from './conflictResolver';
import {
  toIsoWholeSecond,
  type CardRevisionRow,
  type CardRow,
  type CustomThemeRow,
  type UserPreferencesRow,
  type WorkspaceActivityRow,
  type WorkspaceRow,
  type ZoneRow
} from '../types';

export function serializeWorkspaceWire(row: WorkspaceRow): Record<string, unknown> {
  const { timestamps } = extractFieldMetadata(row.field_timestamps);
  return {
    ...(row.extra_fields ?? {}),
    id: row.id.toUpperCase(),
    name: row.name,
    creationOrder: row.creation_order,
    masterListFrame: row.master_list_frame,
    masterListScrollOffset: row.master_list_scroll_offset,
    appBindings: row.app_bindings ?? [],
    ...(row.theme_settings ? { themeSettings: row.theme_settings } : {}),
    serverRev: Number(row.server_rev),
    fieldTimestamps: timestamps,
    deletedAt: row.deleted_at ? toIsoWholeSecond(row.deleted_at) : null,
    deletedByDeviceId: row.deleted_by_device_id ? row.deleted_by_device_id.toUpperCase() : null,
    createdAt: toIsoWholeSecond(row.created_at),
    updatedAt: toIsoWholeSecond(row.updated_at)
  };
}

export function serializeZoneWire(row: ZoneRow): Record<string, unknown> {
  const { timestamps } = extractFieldMetadata(row.field_timestamps);
  return {
    ...(row.extra_fields ?? {}),
    id: row.id.toUpperCase(),
    profileId: row.workspace_id.toUpperCase(),
    title: row.title,
    zoneDescription: row.zone_description ?? '',
    tint: row.tint,
    surfaceStyle: row.surface_style || 'frosted_blur',
    backgroundColorHex: row.background_color_hex ?? null,
    foregroundColorHex: row.foreground_color_hex ?? null,
    darkBackgroundColorHex: row.dark_background_color_hex ?? null,
    darkForegroundColorHex: row.dark_foreground_color_hex ?? null,
    colorPresetId: row.color_preset_id ?? null,
    appearance: row.appearance_json ?? null,
    expandedFrame: row.expanded_frame,
    collapsedFrame: row.collapsed_frame,
    isMinimized: row.is_minimized,
    minimizedCardIds: row.minimized_card_ids ?? [],
    zIndex: row.z_index,
    serverRev: Number(row.server_rev),
    fieldTimestamps: timestamps,
    deletedAt: row.deleted_at ? toIsoWholeSecond(row.deleted_at) : null,
    deletedByDeviceId: row.deleted_by_device_id ? row.deleted_by_device_id.toUpperCase() : null,
    createdAt: toIsoWholeSecond(row.created_at),
    updatedAt: toIsoWholeSecond(row.updated_at)
  };
}

export function serializeCardWire(row: CardRow): Record<string, unknown> {
  const { timestamps } = extractFieldMetadata(row.field_timestamps);
  return {
    ...(row.extra_fields ?? {}),
    id: row.id.toUpperCase(),
    profileId: row.workspace_id.toUpperCase(),
    cardType: row.card_type,
    title: row.title,
    cardDescription: row.card_description,
    segments: row.segments,
    labelMode: row.label_mode,
    showTitleOnCard: row.show_title_on_card,
    symbolName: row.symbol_name,
    imageAssetId: row.image_asset_id ? row.image_asset_id.trim().toLowerCase() : null,
    terminalDirectory: row.terminal_directory,
    terminalCommand: row.terminal_command,
    terminalShell: row.terminal_shell,
    showMiniTerminalOnCard: row.show_mini_terminal,
    browserURL: row.browser_url,
    browserExpandedFrame: row.browser_expanded_frame,
    backgroundColorHex: row.background_color_hex,
    foregroundColorHex: row.foreground_color_hex,
    darkBackgroundColorHex: row.dark_background_color_hex ?? null,
    darkForegroundColorHex: row.dark_foreground_color_hex ?? null,
    colorPresetId: row.color_preset_id,
    appearance: row.appearance_json ?? null,
    isDedicatedVisible: row.is_dedicated_visible,
    hasBeenDisplayedOnCanvas: row.has_been_displayed,
    frame: row.frame,
    zIndex: row.z_index,
    presets: row.presets ?? [],
    typePayload: row.type_payload ?? {},
    serverRev: Number(row.server_rev),
    fieldTimestamps: timestamps,
    deletedAt: row.deleted_at ? toIsoWholeSecond(row.deleted_at) : null,
    deletedByDeviceId: row.deleted_by_device_id ? row.deleted_by_device_id.toUpperCase() : null,
    createdAt: toIsoWholeSecond(row.created_at),
    updatedAt: toIsoWholeSecond(row.updated_at)
  };
}

export function serializeCustomThemeWire(row: CustomThemeRow): Record<string, unknown> {
  const { timestamps } = extractFieldMetadata(row.field_timestamps);
  return {
    ...row.payload,
    id: row.id,
    name: row.name,
    serverRev: Number(row.server_rev),
    fieldTimestamps: timestamps,
    deletedAt: row.deleted_at ? toIsoWholeSecond(row.deleted_at) : null,
    createdAt: toIsoWholeSecond(row.created_at),
    updatedAt: toIsoWholeSecond(row.updated_at)
  };
}

export function serializePreferencesWire(row: UserPreferencesRow): Record<string, unknown> {
  const { timestamps } = extractFieldMetadata(row.field_timestamps);
  return {
    ergonomics: row.ergonomics,
    activeAppearance: row.active_appearance,
    shortcutsByOS: row.shortcuts_by_os,
    serverRev: Number(row.server_rev),
    fieldTimestamps: timestamps,
    updatedAt: toIsoWholeSecond(row.updated_at)
  };
}

export function serializeRevisionWire(
  row: CardRevisionRow,
  options: { includeSnapshot: boolean }
): Record<string, unknown> {
  const base: Record<string, unknown> = {
    id: row.id.toUpperCase(),
    cardId: row.card_id.toUpperCase(),
    profileId: row.workspace_id.toUpperCase(),
    actorUserId: row.actor_user_id.toUpperCase(),
    actorDeviceId: row.actor_device_id ? row.actor_device_id.toUpperCase() : null,
    actorDeviceName: row.actor_device_name,
    revisionKind: row.revision_kind,
    label: row.label,
    isPinned: row.is_pinned,
    summary: row.summary,
    contentHash: row.content_hash.trim(),
    byteSize: row.byte_size,
    createdAt: toIsoWholeSecond(row.created_at)
  };
  if (options.includeSnapshot) {
    base.snapshot = row.snapshot;
  }
  return base;
}

export function serializeActivityWire(row: WorkspaceActivityRow): Record<string, unknown> {
  return {
    id: row.id.toUpperCase(),
    workspaceId: row.workspace_id.toUpperCase(),
    actorDeviceName: row.actor_device_name,
    eventType: row.event_type,
    targetCardId: row.target_card_id ? row.target_card_id.toUpperCase() : null,
    targetTitle: row.target_title,
    createdAt: toIsoWholeSecond(row.created_at)
  };
}

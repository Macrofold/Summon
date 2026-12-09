import Foundation
import CoreGraphics

// MARK: - Spatial Zone Inspector & First-Class Mutation APIs

extension CanvasStore {
    public func zone(by id: UUID) -> SpatialZone? {
        zonesById[id]
    }

    /// Number of cards currently belonging to `zone` (live containment when expanded, saved snapshot when minimized).
    public func memberCount(for zone: SpatialZone) -> Int {
        zone.isMinimized
            ? zone.minimizedCardIds.count
            : (activeZoneMemberCardIdsByZoneId[zone.id]?.count ?? 0)
    }

    /// Opens Summon's unified floating Canvas Element Inspector for a Spatial Zone, placing it contextually beside the zone.
    public func openZoneEditor(for zoneId: UUID, allowProfileSwitch: Bool = false) {
        guard let target = zonesById[zoneId] else { return }
        if target.profileId != activeProfileId {
            guard allowProfileSwitch else { return }
            switchProfile(to: target.profileId)
        }
        let previousCardId = editingCardId
        if previousCardId != nil {
            sealActiveEditingRevisionIfNeeded()
        }
        commitPendingSaveAsyncIfDirty()

        isNewCardTypePickerOpen = false
        isMasterListDropdownOpen = false
        isAtPickerOpen = false
        isIconPickerOpen = false
        deleteBlockedParents = nil
        deleteBlockedCardId = nil
        deleteConfirmationCardId = nil
        editorBackStack.removeAll()

        bringZoneToFront(zoneId: zoneId)

        let displayFrame = adaptedZoneDisplayFrame(for: target)
        activeEditorAnchorFrame = computeContextualEditorFrame(
            near: displayFrame,
            preferredSizeOverride: settings.editorFrame.map { CGSize(width: $0.width, height: $0.height) }
                ?? CGSize(width: 480, height: 560)
        )
        editingTarget = .zone(zoneId)
        currentEditorCaretLocation = 0
        editorReloadVersion += 1
        _ = focusSurface(.zoneEditor(zoneId))

        if let previousCardId {
            applyDeferredRemoteUpdateIfAny(for: previousCardId)
        }
    }

    /// Brings a Spatial Zone to the front of the Zone layer (`Layer 2.5`, strictly below cards).
    public func bringZoneToFront(zoneId: UUID) {
        guard var zone = zonesById[zoneId], zone.profileId == activeProfileId else { return }
        let maxZ = activeZonesOrdered.map(\.zIndex).max() ?? 0
        guard zone.zIndex < maxZ || maxZ == 0 else { return }
        zone.zIndex = maxZ + 1
        upsertZone(zone, changedFields: ["frame"])
    }

    public func updateZoneTitle(zoneId: UUID, rawInput: String) {
        mutateZone(zoneId, changedFields: ["title"]) { zone in
            let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
            zone.title = trimmed.isEmpty ? "Zone" : rawInput
        }
    }

    public func updateZoneDescription(zoneId: UUID, description: String) {
        mutateZone(zoneId, changedFields: ["zoneDescription"]) { zone in
            zone.zoneDescription = description
        }
    }

    public func updateZoneTint(zoneId: UUID, tint: SpatialZoneTint) {
        mutateZone(zoneId, changedFields: ["tint"]) { zone in
            zone.tint = tint
        }
    }

    public func updateZoneSurfaceStyle(zoneId: UUID, style: SpatialZoneSurfaceStyle) {
        mutateZone(zoneId, changedFields: ["appearance"]) { zone in
            zone.surfaceStyle = style
        }
    }

    public func applyZoneColorPreset(zoneId: UUID, preset: CardColorPreset) {
        mutateZone(zoneId, changedFields: ["appearance"]) { zone in
            if preset.id == ColorPalette.themeDefault.id {
                zone.backgroundColorHex = nil
                zone.foregroundColorHex = nil
                zone.darkBackgroundColorHex = nil
                zone.darkForegroundColorHex = nil
                zone.colorPresetId = ColorPalette.themeDefault.id
            } else {
                zone.surfaceColors.applyPreset(preset)
            }
        }
    }

    public func setZoneBackgroundColor(zoneId: UUID, hex: String) {
        let themeLightFg = zonesById[zoneId].map { resolvedAppTheme(forProfileId: $0.profileId).light.textPrimaryHex }
            ?? activeTheme.light.textPrimaryHex
        mutateZone(zoneId, changedFields: ["appearance"]) { zone in
            zone.surfaceColors.setLightBackground(hex, defaultLightForegroundHex: themeLightFg)
        }
    }

    public func setZoneForegroundColor(zoneId: UUID, hex: String) {
        let themeLightBg = zonesById[zoneId].map { resolvedAppTheme(forProfileId: $0.profileId).light.panelSurfaceHex }
            ?? activeTheme.light.panelSurfaceHex
        mutateZone(zoneId, changedFields: ["appearance"]) { zone in
            zone.surfaceColors.setLightForeground(hex, defaultLightBackgroundHex: themeLightBg)
        }
    }

    public func setZoneDarkBackgroundColor(zoneId: UUID, hex: String) {
        let zoneTheme = zonesById[zoneId].map { resolvedAppTheme(forProfileId: $0.profileId) } ?? activeTheme
        mutateZone(zoneId, changedFields: ["appearance"]) { zone in
            zone.surfaceColors.setDarkBackground(
                hex,
                defaultLightBackgroundHex: zoneTheme.light.panelSurfaceHex,
                defaultLightForegroundHex: zoneTheme.light.textPrimaryHex
            )
        }
    }

    public func setZoneDarkForegroundColor(zoneId: UUID, hex: String) {
        let zoneTheme = zonesById[zoneId].map { resolvedAppTheme(forProfileId: $0.profileId) } ?? activeTheme
        mutateZone(zoneId, changedFields: ["appearance"]) { zone in
            zone.surfaceColors.setDarkForeground(
                hex,
                defaultLightBackgroundHex: zoneTheme.light.panelSurfaceHex,
                defaultLightForegroundHex: zoneTheme.light.textPrimaryHex,
                defaultDarkBackgroundHex: zoneTheme.dark.panelSurfaceHex
            )
        }
    }

    // MARK: - Helpers

    internal func adaptedZoneDisplayFrame(for zone: SpatialZone) -> CGRect {
        let stored = zone.isMinimized ? zone.collapsedFrame.cgRect : zone.expandedFrame.cgRect
        let minSize = zone.isMinimized ? SpatialZone.minimumCollapsedSize : SpatialZone.minimumExpandedSize
        let w = min(max(minSize.width, stored.width), max(minSize.width, usableCanvasSize.width - 16))
        let h = min(max(minSize.height, stored.height), max(minSize.height, usableCanvasSize.height - 16))
        let x = min(max(8, stored.origin.x), max(8, usableCanvasSize.width - w - 8))
        let y = min(max(8, stored.origin.y), max(8, usableCanvasSize.height - h - 8))
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func mutateZone(
        _ zoneId: UUID,
        changedFields: [String],
        _ mutation: (inout SpatialZone) -> Void
    ) {
        guard var updated = zonesById[zoneId] else { return }
        let before = updated
        mutation(&updated)
        guard updated != before else { return }
        upsertZone(updated, changedFields: changedFields)
    }
}

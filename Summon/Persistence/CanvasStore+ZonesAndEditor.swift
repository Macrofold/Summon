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
        guard zonesById[zoneId] != nil else { return }
        if tint == .neutral {
            mutateZone(zoneId, changedFields: ["tint", "appearance"]) { zone in
                zone.tint = .neutral
                if var spec = zone.appearance?.customStyle {
                    let base = resolvedAppTheme(forProfileId: zone.profileId)
                    spec.light.borderColorHex = base.light.borderHex
                    spec.dark.borderColorHex = base.dark.borderHex
                    spec.light.accentColorHex = base.light.iconAccentHex
                    spec.dark.accentColorHex = base.dark.iconAccentHex
                    zone.appearance = .custom(spec)
                }
            }
            return
        }
        mutateZoneCustomAppearance(zoneId: zoneId) { spec in
            spec.light.accentColorHex = tint.accentHex
            spec.dark.accentColorHex = tint.accentHex
            spec.light.borderColorHex = tint.accentHex
            spec.dark.borderColorHex = tint.accentHex
        }
        if var updated = zonesById[zoneId], updated.tint != tint {
            updated.tint = tint
            upsertZone(updated, changedFields: ["tint"])
        }
    }

    public func updateZoneSurfaceStyle(zoneId: UUID, style: SpatialZoneSurfaceStyle) {
        mutateZoneCustomAppearance(zoneId: zoneId) { spec in
            switch style {
            case .frostedBlur:
                spec.blurStyle = (spec.blurStyle == nil || spec.blurStyle == BackdropBlurStyle.none) ? ElementAppearanceResolver.defaultZoneBlurStyle : spec.blurStyle
                if (spec.blurIntensity ?? 0) < 0.02 {
                    spec.blurIntensity = ElementAppearanceResolver.defaultZoneBlurIntensity
                }
                spec.materialStyle = .frostedGlass
                if (spec.light.backgroundOpacity ?? 1.0) > 0.45 {
                    spec.light.backgroundOpacity = ElementAppearanceResolver.defaultZoneLightOpacity
                }
                if (spec.dark.backgroundOpacity ?? 1.0) > 0.45 {
                    spec.dark.backgroundOpacity = ElementAppearanceResolver.defaultZoneDarkOpacity
                }
            case .cleanFlat:
                spec.blurStyle = BackdropBlurStyle.none
                spec.blurIntensity = 0.0
                spec.materialStyle = .cleanFlat
                if (spec.light.backgroundOpacity ?? 0.06) < 0.40 {
                    spec.light.backgroundOpacity = 0.62
                }
                if (spec.dark.backgroundOpacity ?? 0.05) < 0.40 {
                    spec.dark.backgroundOpacity = 0.48
                }
            }
        }
    }

    public func applyZoneColorPreset(zoneId: UUID, preset: CardColorPreset) {
        if preset.id == ColorPalette.themeDefault.id {
            setZoneAppearanceSource(zoneId: zoneId, source: .workspace)
            return
        }
        mutateZoneCustomAppearance(zoneId: zoneId) { spec in
            spec.light.backgroundColorHex = ColorPalette.normalizeHex(preset.backgroundHex)
            spec.light.foregroundColorHex = ColorPalette.normalizeHex(preset.foregroundHex)
            spec.dark.backgroundColorHex = ColorPalette.normalizeHex(preset.darkBackgroundHex)
            spec.dark.foregroundColorHex = ColorPalette.normalizeHex(preset.darkForegroundHex)
            if (spec.light.backgroundOpacity ?? 0.06) < 0.14 {
                spec.light.backgroundOpacity = 0.16
            }
            if (spec.dark.backgroundOpacity ?? 0.05) < 0.12 {
                spec.dark.backgroundOpacity = 0.14
            }
        }
    }

    public func setZoneBackgroundColor(zoneId: UUID, hex: String) {
        let normalized = ColorPalette.normalizeHex(hex)
        mutateZoneCustomAppearance(zoneId: zoneId) { spec in
            spec.light.backgroundColorHex = normalized
            if (spec.light.backgroundOpacity ?? 0.06) < 0.14 {
                spec.light.backgroundOpacity = 0.16
            }
        }
    }

    public func setZoneForegroundColor(zoneId: UUID, hex: String) {
        let normalized = ColorPalette.normalizeHex(hex)
        mutateZoneCustomAppearance(zoneId: zoneId) { spec in
            spec.light.foregroundColorHex = normalized
        }
    }

    public func setZoneDarkBackgroundColor(zoneId: UUID, hex: String) {
        let normalized = ColorPalette.normalizeHex(hex)
        mutateZoneCustomAppearance(zoneId: zoneId) { spec in
            spec.dark.backgroundColorHex = normalized
            if (spec.dark.backgroundOpacity ?? 0.05) < 0.12 {
                spec.dark.backgroundOpacity = 0.14
            }
        }
    }

    public func setZoneDarkForegroundColor(zoneId: UUID, hex: String) {
        let normalized = ColorPalette.normalizeHex(hex)
        mutateZoneCustomAppearance(zoneId: zoneId) { spec in
            spec.dark.foregroundColorHex = normalized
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

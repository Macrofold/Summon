import SwiftUI

// MARK: - Unified Element Appearance Resolution, 3-State Binding & Theme Propagation

extension CanvasStore {
    /// O(1) lookup map of saved `My Themes` entries by ID for fast per-card and per-zone resolution.
    public var customThemesById: [String: CustomTheme] {
        Dictionary(uniqueKeysWithValues: settings.customThemes.map { ($0.id, $0) })
    }

    /// Resolves a `Card`'s effective Light/Dark appearance (`workspace` -> active profile theme,
    /// `theme(id)` -> live built-in or saved `My Themes` entry, `custom` -> isolated element knobs).
    public func resolvedCardAppearance(for card: Card, colorScheme: ColorScheme) -> ResolvedElementAppearance {
        let profileTheme = themeSettings(forProfileId: card.profileId)
        let activeSettings = activeThemeSettings
        return ElementAppearanceResolver.resolveCard(
            card,
            colorScheme: colorScheme,
            profileThemeSettings: profileTheme,
            customThemesById: customThemesById,
            liveEditedThemeSettings: activeSavedCustomTheme != nil ? activeSettings : nil
        )
    }

    /// Resolves a `SpatialZone`'s effective Light/Dark appearance (`workspace`, `theme(id)`, or `custom`).
    public func resolvedZoneAppearance(for zone: SpatialZone, colorScheme: ColorScheme) -> ResolvedElementAppearance {
        let profileTheme = themeSettings(forProfileId: zone.profileId)
        let activeSettings = activeThemeSettings
        return ElementAppearanceResolver.resolveZone(
            zone,
            colorScheme: colorScheme,
            profileThemeSettings: profileTheme,
            customThemesById: customThemesById,
            liveEditedThemeSettings: activeSavedCustomTheme != nil ? activeSettings : nil
        )
    }

    /// Binds an individual `Card` cleanly to `Workspace Theme` (default) or a specific built-in / `My Themes` theme.
    /// Clears custom overrides so the card is no longer Custom and dynamically tracks the target theme.
    public func setCardAppearanceSource(
        cardId: UUID,
        source: ElementAppearanceSource,
        themeId: String? = nil
    ) {
        mutateCard(cardId) { card in
            switch source {
            case .workspace:
                card.appearance = .workspaceDefault
                card.surfaceColors.resetToThemeDefault()
            case .theme:
                let validId: String = {
                    if let themeId, customThemesById[themeId] != nil {
                        return themeId
                    }
                    return ThemeCatalog.theme(id: themeId).id
                }()
                card.appearance = .theme(validId)
                card.surfaceColors.resetToThemeDefault()
            case .custom:
                let current = resolvedCardAppearance(for: card, colorScheme: .light)
                card.appearance = .custom(current.fullSpec)
                syncLegacyCardColors(&card, from: current.fullSpec)
            }
        }
    }

    /// Mutates any appearance knob on an individual `Card`.
    /// When the card was bound to `Workspace Theme` or a specific `Theme`, seeds a full Light+Dark
    /// `customStyle` snapshot from its current resolved appearance so nothing jumps visually,
    /// flips `source` to `.custom`, applies the edit, and syncs flat legacy color fields.
    public func mutateCardCustomAppearance(
        cardId: UUID,
        _ mutate: (inout ComponentAppearanceSpec) -> Void
    ) {
        guard let existing = cardsById[cardId] else { return }
        var spec: ComponentAppearanceSpec
        if existing.effectiveAppearanceBinding.source == .custom,
           let savedSpec = existing.appearance?.customStyle {
            spec = savedSpec
        } else {
            spec = resolvedCardAppearance(for: existing, colorScheme: .light).fullSpec
        }
        let before = spec
        mutate(&spec)
        if existing.effectiveAppearanceBinding.source == .custom && spec == before {
            return
        }
        mutateCard(cardId) { card in
            card.appearance = .custom(spec)
            syncLegacyCardColors(&card, from: spec)
        }
    }

    /// Binds an individual `SpatialZone` cleanly to `Workspace Theme` or a specific built-in / `My Themes` theme.
    public func setZoneAppearanceSource(
        zoneId: UUID,
        source: ElementAppearanceSource,
        themeId: String? = nil
    ) {
        guard var updated = zonesById[zoneId] else { return }
        let before = updated
        switch source {
        case .workspace:
            updated.appearance = .workspaceDefault
            updated.tint = .neutral
            updated.surfaceStyle = .frostedBlur
            updated.surfaceColors.resetToThemeDefault()
        case .theme:
            let validId: String = {
                if let themeId, customThemesById[themeId] != nil {
                    return themeId
                }
                return ThemeCatalog.theme(id: themeId).id
            }()
            updated.appearance = .theme(validId)
            updated.tint = .neutral
            updated.surfaceStyle = .frostedBlur
            updated.surfaceColors.resetToThemeDefault()
        case .custom:
            let current = resolvedZoneAppearance(for: updated, colorScheme: .light)
            updated.appearance = .custom(current.fullSpec)
            syncLegacyZoneFields(&updated, from: current.fullSpec)
        }
        guard updated != before else { return }
        upsertZone(updated, changedFields: ["appearance", "tint"])
    }

    /// Mutates any appearance knob on an individual `SpatialZone` (including the editable blur bar,
    /// frost type, opacity, colors, border, radius, frame style, and fonts).
    /// Transitions cleanly from `.workspace` or `.theme` to `.custom` with zero visual jump.
    public func mutateZoneCustomAppearance(
        zoneId: UUID,
        _ mutate: (inout ComponentAppearanceSpec) -> Void
    ) {
        guard var updated = zonesById[zoneId] else { return }
        var spec: ComponentAppearanceSpec
        if updated.effectiveAppearanceBinding.source == .custom,
           let savedSpec = updated.appearance?.customStyle {
            spec = savedSpec
        } else {
            spec = resolvedZoneAppearance(for: updated, colorScheme: .light).fullSpec
        }
        let beforeSpec = spec
        mutate(&spec)
        if updated.effectiveAppearanceBinding.source == .custom && spec == beforeSpec {
            return
        }
        updated.appearance = .custom(spec)
        syncLegacyZoneFields(&updated, from: spec)
        upsertZone(updated, changedFields: ["appearance"])
    }

    /// Promotes a Card's current appearance into a brand-new saved `CustomTheme` in `My Themes`
    /// and binds that Card live to the new theme so future edits to the theme update the Card automatically.
    @discardableResult
    public func saveElementAppearanceAsCustomTheme(name: String, fromCardId cardId: UUID) -> CustomTheme? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let card = cardsById[cardId] else { return nil }
        let resolved = resolvedCardAppearance(for: card, colorScheme: .light)
        let profileTheme = themeSettings(forProfileId: card.profileId)
        let baseId = baseBuiltInTheme(forProfileId: card.profileId).id
        var overrides = profileTheme.themeOverrides
        overrides.cardDefaults = resolved.fullSpec
        let created = createAndRegisterCustomTheme(
            name: trimmed,
            baseThemeId: baseId,
            from: profileTheme,
            overrides: overrides
        )
        setCardAppearanceSource(cardId: cardId, source: .theme, themeId: created.id)
        return created
    }

    /// Promotes a Spatial Zone's current appearance into a brand-new saved `CustomTheme` in `My Themes`
    /// and binds that Zone live to the new theme.
    @discardableResult
    public func saveElementAppearanceAsCustomTheme(name: String, fromZoneId zoneId: UUID) -> CustomTheme? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let zone = zonesById[zoneId] else { return nil }
        let resolved = resolvedZoneAppearance(for: zone, colorScheme: .light)
        let profileTheme = themeSettings(forProfileId: zone.profileId)
        let baseId = baseBuiltInTheme(forProfileId: zone.profileId).id
        var overrides = profileTheme.themeOverrides
        overrides.zoneDefaults = resolved.fullSpec
        let created = createAndRegisterCustomTheme(
            name: trimmed,
            baseThemeId: baseId,
            from: profileTheme,
            overrides: overrides
        )
        setZoneAppearanceSource(zoneId: zoneId, source: .theme, themeId: created.id)
        return created
    }

    // MARK: - Theme Studio Separate Card & Zone Default Knobs

    /// Updates default Card appearance knobs on the active workspace theme (marks unsaved theme edits).
    public func updateThemeCardDefaults(_ mutate: (inout ComponentAppearanceSpec) -> Void) {
        let baseSpec = ElementAppearanceResolver.defaultCardSpec(
            for: activeBaseBuiltInTheme,
            overrides: activeThemeSettings.themeOverrides,
            surfaceEffect: activeThemeSettings.surfaceEffect
        )
        var next = baseSpec
        mutate(&next)
        guard next != baseSpec else { return }
        updateThemeOverrides { overrides in
            overrides.cardDefaults = next
            if let radius = next.cornerRadius {
                overrides.cardCornerRadius = radius
            }
            if let titleFont = next.titleFontStyle {
                overrides.titleFontStyle = titleFont
            }
        }
    }

    /// Updates default Spatial Zone appearance knobs on the active workspace theme (marks unsaved theme edits).
    public func updateThemeZoneDefaults(_ mutate: (inout ComponentAppearanceSpec) -> Void) {
        let baseSpec = ElementAppearanceResolver.defaultZoneSpec(
            for: activeBaseBuiltInTheme,
            overrides: activeThemeSettings.themeOverrides
        )
        var next = baseSpec
        mutate(&next)
        guard next != baseSpec else { return }
        updateThemeOverrides { overrides in
            overrides.zoneDefaults = next
        }
    }

    public func resetThemeCardDefaults() {
        updateThemeOverrides { overrides in
            overrides.cardDefaults = nil
            overrides.cardCornerRadius = nil
            overrides.titleFontStyle = nil
        }
    }

    public func resetThemeZoneDefaults() {
        updateThemeOverrides { overrides in
            overrides.zoneDefaults = nil
        }
    }

    // MARK: - Internal Helpers

    private func createAndRegisterCustomTheme(
        name: String,
        baseThemeId: String,
        from profileTheme: ProfileThemeSettings,
        overrides: ThemeOverrides
    ) -> CustomTheme {
        let now = Date()
        let created = CustomTheme(
            name: name,
            baseThemeId: baseThemeId,
            surfaceEffect: profileTheme.surfaceEffect,
            backdropBlurStyle: profileTheme.backdropBlurStyle,
            backdropBlurIntensity: profileTheme.backdropBlurIntensity,
            backdropTintLight: profileTheme.backdropTintLight,
            backdropTintDark: profileTheme.backdropTintDark,
            runningGlowColorHex: profileTheme.runningGlowColorHex,
            overrides: overrides,
            createdAt: now,
            updatedAt: now
        )
        settings.customThemes.insert(created, at: 0)
        dirtyCustomThemeIds.insert(created.id)
        enqueueCustomThemeUpsertIfSignedIn(created)
        markDirtyAndCommitAsync(portable: true, local: false)
        return created
    }

    internal func syncLegacyCardColors(_ card: inout Card, from spec: ComponentAppearanceSpec, explicitPresetId: String? = nil) {
        if let lightBg = spec.light.backgroundColorHex {
            card.backgroundColorHex = ColorPalette.normalizeHex(lightBg)
        }
        if let lightFg = spec.light.foregroundColorHex {
            card.foregroundColorHex = ColorPalette.normalizeHex(lightFg)
        }
        if let darkBg = spec.dark.backgroundColorHex {
            card.darkBackgroundColorHex = ColorPalette.normalizeHex(darkBg)
        }
        if let darkFg = spec.dark.foregroundColorHex {
            card.darkForegroundColorHex = ColorPalette.normalizeHex(darkFg)
        }
        if let explicitPresetId, explicitPresetId != ColorPalette.themeDefault.id {
            card.colorPresetId = explicitPresetId
        } else {
            card.colorPresetId = nil
        }
    }

    internal func syncLegacyZoneFields(_ zone: inout SpatialZone, from spec: ComponentAppearanceSpec) {
        let hasBlur = (spec.blurStyle ?? .clearFrost) != .none && (spec.blurIntensity ?? 0.12) >= 0.01
        zone.surfaceStyle = hasBlur ? .frostedBlur : .cleanFlat
        zone.backgroundColorHex = spec.light.backgroundColorHex.map(ColorPalette.normalizeHex)
        zone.foregroundColorHex = spec.light.foregroundColorHex.map(ColorPalette.normalizeHex)
        zone.darkBackgroundColorHex = spec.dark.backgroundColorHex.map(ColorPalette.normalizeHex)
        zone.darkForegroundColorHex = spec.dark.foregroundColorHex.map(ColorPalette.normalizeHex)
        zone.colorPresetId = nil
    }

    /// Rebinds any Cards or Spatial Zones directly referencing a deleted `CustomTheme` to its `baseThemeId`
    /// so no canvas element retains a dangling theme reference.
    internal func cascadeDeletedCustomThemeFallback(removed: CustomTheme) {
        let fallbackId = ThemeCatalog.theme(id: removed.baseThemeId).id
        let cardIds = Array(cardsById.keys)
        for id in cardIds {
            if let card = cardsById[id],
               card.appearance?.source == .theme,
               card.appearance?.themeId == removed.id {
                mutateCard(id) { updated in
                    updated.appearance = .theme(fallbackId)
                }
            }
        }
        let zoneIds = Array(zonesById.keys)
        for id in zoneIds {
            if var zone = zonesById[id],
               zone.appearance?.source == .theme,
               zone.appearance?.themeId == removed.id {
                zone.appearance = .theme(fallbackId)
                upsertZone(zone, changedFields: ["appearance"])
            }
        }
    }
}

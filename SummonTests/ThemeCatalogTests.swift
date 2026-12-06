import XCTest
import SwiftUI
@testable import Summon

final class ThemeCatalogTests: XCTestCase {
    // Verify we have all 27 unique themes: 9 clean Lumen Design System themes first, followed by 18 Classic themes
    func testThemeCatalogCompletenessAndUniqueness() {
        let themes = ThemeCatalog.allThemes
        XCTAssertEqual(themes.count, 27)
        XCTAssertEqual(ThemeCatalog.lumenThemes.count, 9)
        XCTAssertEqual(ThemeCatalog.classicThemes.count, 18)
        XCTAssertEqual(Array(themes.prefix(9)).map(\.id), ThemeCatalog.lumenThemes.map(\.id))
        XCTAssertEqual(Array(themes.dropFirst(9)).map(\.id), ThemeCatalog.classicThemes.map(\.id))
        XCTAssertEqual(ThemeCatalog.defaultThemeId, "lumen")

        // Verify Clean Flat default and cursor-follow pointer sheen eligibility on gradient/glass finishes
        XCTAssertEqual(ThemeCatalog.lumen.traits.materialStyle, .cleanFlat)
        XCTAssertFalse(ThemeMaterialStyle.cleanFlat.supportsPointerSheen)
        XCTAssertTrue(ThemeMaterialStyle.clearGlass.supportsPointerSheen)
        XCTAssertTrue(ThemeMaterialStyle.frostedGlass.supportsPointerSheen)
        XCTAssertTrue(ThemeMaterialStyle.luminousGlass.supportsPointerSheen)
        XCTAssertTrue(ThemeMaterialStyle.prismGlass.supportsPointerSheen)
        XCTAssertTrue(ThemeMaterialStyle.industrialMatte.supportsPointerSheen)

        let ids = Set(themes.map(\.id))
        XCTAssertEqual(ids.count, themes.count, "All theme IDs must be unique")

        for category in ThemeCategory.allCases where category != .all {
            XCTAssertGreaterThanOrEqual(
                ThemeCatalog.themes(in: category).count,
                3,
                "Category \(category.rawValue) should contain at least 3 distinct themes"
            )
        }

        // Unknown theme IDs fall back gracefully to Lumen default
        XCTAssertEqual(ThemeCatalog.theme(id: "nonexistent-theme").id, ThemeCatalog.defaultThemeId)
    }

    // Rigorous WCAG AA (>= 4.5:1) legibility verification across ALL 18 themes × Light & Dark modes (36 palettes!)
    func testEveryThemeMeetsWCAGContrastInBothLightAndDarkModes() {
        for theme in ThemeCatalog.allThemes {
            for scheme: ColorScheme in [.light, .dark] {
                let p = theme.palette(for: scheme)
                let label = "\(theme.name) (\(scheme == .dark ? "Dark" : "Light"))"

                // Validate hex parsing on every token
                let allHexes = [
                    p.backdropScrimHex, p.backdropOpaqueHex, p.panelSurfaceHex,
                    p.panelHeaderHex, p.inputBackgroundHex, p.subtleFillHex,
                    p.borderHex, p.strongBorderHex, p.textPrimaryHex,
                    p.textSecondaryHex, p.textTertiaryHex, p.accentHex,
                    p.accentTextHex, p.glassTintHex, p.gridDotHex
                ] + (p.glowHex.map { [$0] } ?? [])

                for hex in allHexes {
                    XCTAssertNotNil(ColorPalette.parseHex(hex), "Invalid hex '\(hex)' in \(label)")
                }

                // Primary text over panel, header, and input MUST meet WCAG AA (>= 4.5:1)
                let panelRatio = ColorPalette.contrastRatio(foregroundHex: p.textPrimaryHex, backgroundHex: p.panelSurfaceHex)
                XCTAssertGreaterThanOrEqual(panelRatio, 4.5, "\(label) primary text on panelSurface contrast \(panelRatio) < 4.5")

                let inputRatio = ColorPalette.contrastRatio(foregroundHex: p.textPrimaryHex, backgroundHex: p.inputBackgroundHex)
                XCTAssertGreaterThanOrEqual(inputRatio, 4.5, "\(label) primary text on inputBackground contrast \(inputRatio) < 4.5")

                let headerRatio = ColorPalette.contrastRatio(foregroundHex: p.textPrimaryHex, backgroundHex: p.panelHeaderHex)
                XCTAssertGreaterThanOrEqual(headerRatio, 4.5, "\(label) primary text on panelHeader contrast \(headerRatio) < 4.5")

                // Accent button label over accent fill MUST meet WCAG AA (>= 4.5:1)
                let accentRatio = ColorPalette.contrastRatio(foregroundHex: p.accentTextHex, backgroundHex: p.accentHex)
                XCTAssertGreaterThanOrEqual(accentRatio, 4.5, "\(label) accentText on accent contrast \(accentRatio) < 4.5")
            }

            // Every theme's 4 optional card presets must also meet WCAG AA (>= 4.5:1)
            XCTAssertEqual(theme.cardPresets.count, 4, "\(theme.name) should provide 4 curated card presets")
            for preset in theme.cardPresets {
                let ratio = ColorPalette.contrastRatio(foregroundHex: preset.foregroundHex, backgroundHex: preset.backgroundHex)
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(theme.name) card preset '\(preset.name)' contrast \(ratio) < 4.5")
            }
        }
    }

    // Theme & AppearancePreference persist across relaunch without altering saved card colors (§6.4)
    @MainActor
    func testThemeAndAppearancePersistenceLeavesCardColorsUntouched() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_ThemeTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = CanvasStorePersistence(baseDirectory: tempDir)
        let store = CanvasStore(persistence: persistence, clipboard: MockClipboard())
        store.autosaveDebounceNanoseconds = 0

        let card = store.createCard(openInEditor: false)
        let originalBg = card.backgroundColorHex
        let originalFg = card.foregroundColorHex

        // Switch theme, surface effect & appearance mode
        store.updateAppearance(.dark)
        store.updateTheme(id: ThemeCatalog.synthwave84.id)
        store.updateSurfaceEffect(.clearGlass)
        store.flushPendingSave()

        // Saved card colors MUST remain completely independent of theme & appearance changes (§6.4)
        XCTAssertEqual(store.card(by: card.id)?.backgroundColorHex, originalBg)
        XCTAssertEqual(store.card(by: card.id)?.foregroundColorHex, originalFg)

        // Relaunch restores exact theme, surface effect, and appearance preference
        let relaunched = CanvasStore(persistence: persistence, clipboard: MockClipboard())
        XCTAssertEqual(relaunched.settings.appearancePreference, .dark)
        XCTAssertEqual(relaunched.settings.themeId, ThemeCatalog.synthwave84.id)
        XCTAssertEqual(relaunched.settings.surfaceEffect, .clearGlass)
        XCTAssertEqual(relaunched.activeTheme.id, ThemeCatalog.synthwave84.id)

        // Verify all surface effects & themes expose rich hover descriptions and tags
        for effect in SurfaceEffectPreference.allCases {
            XCTAssertFalse(effect.detailedDescription.isEmpty)
            XCTAssertFalse(effect.tags.isEmpty)
        }
        for theme in ThemeCatalog.allThemes {
            XCTAssertFalse(theme.detailedDescription.isEmpty)
            XCTAssertGreaterThanOrEqual(theme.tags.count, 3)
        }
        XCTAssertEqual(
            ThemeCatalog.kyotoWashi.resolve(for: .light, surfaceOverride: .clearGlass).effectiveMaterialStyle,
            .clearGlass
        )
        XCTAssertEqual(
            ThemeCatalog.kyotoWashi.resolve(for: .light, surfaceOverride: .themeDefault).effectiveMaterialStyle,
            .tactilePaper
        )

        // Verify Preset-Sync: selecting a new theme automatically restores its signature finish,
        // and selecting a theme's native material normalizes surfaceEffect back to .themeDefault
        relaunched.updateTheme(id: ThemeCatalog.braunSwiss.id)
        XCTAssertEqual(relaunched.settings.surfaceEffect, .themeDefault)
        XCTAssertEqual(
            relaunched.activeTheme.resolve(for: .light, surfaceOverride: relaunched.settings.surfaceEffect).effectiveMaterialStyle,
            .industrialMatte
        )
        relaunched.updateSurfaceMaterial(.prismGlass)
        XCTAssertEqual(relaunched.settings.surfaceEffect, .prismGlass)
        // Re-selecting Braun Swiss cleanly restores its native Machined Matte finish
        relaunched.updateTheme(id: ThemeCatalog.braunSwiss.id)
        XCTAssertEqual(relaunched.settings.surfaceEffect, .themeDefault)
        // Explicitly picking a theme's own native finish also stays canonical (.themeDefault)
        relaunched.updateSurfaceMaterial(.industrialMatte)
        XCTAssertEqual(relaunched.settings.surfaceEffect, .themeDefault)

        // Switching back to System mode works cleanly
        relaunched.updateAppearance(.system)
        XCTAssertEqual(relaunched.settings.appearancePreference, .system)

        // Escape dismisses quick theme picker cleanly before overlay
        relaunched.isThemePickerOpen = true
        XCTAssertTrue(relaunched.handleEscapeKey())
        XCTAssertFalse(relaunched.isThemePickerOpen)
    }

    @MainActor
    func testCustomThemeLifecycleAndPersistence() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_CustomThemeTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = CanvasStorePersistence(baseDirectory: tempDir)
        let store = CanvasStore(persistence: persistence, clipboard: MockClipboard())
        store.autosaveDebounceNanoseconds = 0

        // Start from a built-in theme and customize blur, tint, glow, and accent
        store.updateTheme(id: ThemeCatalog.alabasterMonograph.id)
        XCTAssertFalse(store.settings.hasUnsavedThemeEdits)
        store.updateBackdropBlurStyle(.appleVibrancy)
        store.updateBackdropBlurIntensity(0.72)
        store.updateBackdropTintLight(0.18)
        store.updateBackdropTintDark(0.28)
        store.updateRunningGlowColor(hex: "#06B6D4")
        store.updateThemeOverrides {
            $0.lightAccentHex = "#0EA5E9"
            $0.cardCornerRadius = 18
        }
        XCTAssertTrue(store.settings.hasUnsavedThemeEdits)
        XCTAssertEqual(store.activeTheme.light.accentHex, "#0EA5E9")
        XCTAssertEqual(store.activeTheme.traits.cardCornerRadius, 18)

        // Save as a brand-new named theme in My Themes
        let saved = store.saveCurrentTheme(asNewName: "Ocean Frost")
        XCTAssertEqual(saved.name, "Ocean Frost")
        XCTAssertEqual(store.settings.themeId, saved.id)
        XCTAssertFalse(store.settings.hasUnsavedThemeEdits)
        XCTAssertEqual(store.settings.customThemes.count, 1)

        // Edit the existing My Themes entry and save in place (without creating a duplicate)
        store.updateBackdropBlurStyle(.cinemaBokeh)
        XCTAssertTrue(store.settings.hasUnsavedThemeEdits)
        let updated = store.saveCurrentTheme()
        XCTAssertEqual(updated.id, saved.id)
        XCTAssertEqual(updated.backdropBlurStyle, .cinemaBokeh)
        XCTAssertEqual(store.settings.customThemes.count, 1)
        XCTAssertFalse(store.settings.hasUnsavedThemeEdits)

        // Persist across relaunch
        store.flushPendingSave()
        let relaunched = CanvasStore(persistence: persistence, clipboard: MockClipboard())
        XCTAssertEqual(relaunched.settings.customThemes.count, 1)
        XCTAssertEqual(relaunched.activeSavedCustomTheme?.name, "Ocean Frost")
        XCTAssertEqual(relaunched.settings.backdropBlurStyle, .cinemaBokeh)
        XCTAssertEqual(relaunched.activeTheme.light.accentHex, "#0EA5E9")

        // Delete restores base built-in theme cleanly
        relaunched.deleteCustomTheme(id: saved.id)
        XCTAssertTrue(relaunched.settings.customThemes.isEmpty)
        XCTAssertEqual(relaunched.settings.themeId, ThemeCatalog.alabasterMonograph.id)
    }

    @MainActor
    func testSelectingBuiltInThemeUpdatesPairedGlowColor() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_ThemeGlowTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: tempDir), clipboard: MockClipboard())

        // Every built-in theme defines a valid hex defaultRunningGlowHex
        for theme in ThemeCatalog.allThemes {
            XCTAssertNotNil(ColorPalette.parseHex(theme.defaultRunningGlowHex), "Invalid paired glow hex on \(theme.id)")
        }

        store.updateTheme(id: ThemeCatalog.dracula.id)
        XCTAssertEqual(store.settings.runningGlowColorHex, ThemeCatalog.dracula.defaultRunningGlowHex)

        store.updateTheme(id: ThemeCatalog.rosePine.id)
        XCTAssertEqual(store.settings.runningGlowColorHex, ThemeCatalog.rosePine.defaultRunningGlowHex)
        XCTAssertNotEqual(ThemeCatalog.dracula.defaultRunningGlowHex, ThemeCatalog.rosePine.defaultRunningGlowHex)

        // Manual override + revert restores the active built-in theme's paired glow (not hardcoded #3B82F6)
        store.updateRunningGlowColor(hex: "#FF00FF")
        XCTAssertEqual(store.settings.runningGlowColorHex, "#FF00FF")
        store.revertUnsavedThemeEdits()
        XCTAssertEqual(store.settings.runningGlowColorHex, ThemeCatalog.rosePine.defaultRunningGlowHex)
    }

    func testAllCardPresetsAndThemeDefaultCardColorsMeetWCAGInBothLightAndDarkModes() {
        // Every curated card preset (including adaptive themeDefault) must pass WCAG AA >= 4.5:1 in BOTH modes
        for preset in ColorPalette.allPresetsWithDefault {
            let lightRatio = ColorPalette.contrastRatio(foregroundHex: preset.foregroundHex, backgroundHex: preset.backgroundHex)
            XCTAssertGreaterThanOrEqual(lightRatio, 4.5, "Preset '\(preset.name)' Light contrast \(lightRatio) < 4.5")
            let darkRatio = ColorPalette.contrastRatio(foregroundHex: preset.darkForegroundHex, backgroundHex: preset.darkBackgroundHex)
            XCTAssertGreaterThanOrEqual(darkRatio, 4.5, "Preset '\(preset.name)' Dark contrast \(darkRatio) < 4.5")
        }

        // Every built-in theme's default Light & Dark card colors must pass WCAG AA >= 4.5:1
        for theme in ThemeCatalog.allThemes {
            let lightResolved = theme.resolve(for: .light)
            let darkResolved = theme.resolve(for: .dark)
            let lRatio = ColorPalette.contrastRatio(
                foregroundHex: lightResolved.defaultCardForegroundHex,
                backgroundHex: lightResolved.defaultCardBackgroundHex
            )
            let dRatio = ColorPalette.contrastRatio(
                foregroundHex: darkResolved.defaultCardForegroundHex,
                backgroundHex: darkResolved.defaultCardBackgroundHex
            )
            XCTAssertGreaterThanOrEqual(lRatio, 4.5, "\(theme.name) Light default card contrast \(lRatio) < 4.5")
            XCTAssertGreaterThanOrEqual(dRatio, 4.5, "\(theme.name) Dark default card contrast \(dRatio) < 4.5")
        }

        // Verify Card.resolvedColors adapts automatically between Light & Dark AND honors independent Dark overrides
        let studioLight = ThemeCatalog.studio.resolve(for: .light)
        let studioDark = ThemeCatalog.studio.resolve(for: .dark)

        var card = Card(
            profileId: UUID(),
            cardType: .snippet,
            title: "Adaptive",
            backgroundColorHex: ColorPalette.themeDefault.backgroundHex,
            foregroundColorHex: ColorPalette.themeDefault.foregroundHex,
            colorPresetId: ColorPalette.themeDefault.id
        )
        XCTAssertEqual(card.resolvedColors(for: studioLight).backgroundHex, studioLight.defaultCardBackgroundHex)
        XCTAssertEqual(card.resolvedColors(for: studioDark).backgroundHex, studioDark.defaultCardBackgroundHex)
        XCTAssertNotEqual(studioLight.defaultCardBackgroundHex, studioDark.defaultCardBackgroundHex)

        // Independent custom Dark mode override leaves Light color intact
        card.darkBackgroundColorHex = "#1A2233"
        card.darkForegroundColorHex = "#F4F6FB"
        XCTAssertEqual(card.resolvedColors(for: studioLight).backgroundHex, studioLight.defaultCardBackgroundHex)
        XCTAssertEqual(card.resolvedColors(for: studioDark).backgroundHex, "#1A2233")
        XCTAssertEqual(card.resolvedColors(for: studioDark).foregroundHex, "#F4F6FB")
    }

    func testContrastingInkAndThemeDefaultSurfaceContract() {
        // Every built-in theme's iconAccent (Light + Dark) and every card preset foreground
        // must pair cleanly with `ColorPalette.contrastingInkHex` for filled badges & checkmarks.
        for theme in ThemeCatalog.allThemes {
            for mode in [(theme.light, "Light"), (theme.dark, "Dark")] {
                let iconHex = mode.0.iconAccentHex
                let inkHex = ColorPalette.contrastingInkHex(forBackgroundHex: iconHex)
                let ratio = ColorPalette.contrastRatio(foregroundHex: inkHex, backgroundHex: iconHex)
                XCTAssertGreaterThanOrEqual(
                    ratio,
                    4.4,
                    "\(theme.name) \(mode.1) iconAccent \(iconHex) + \(inkHex) contrast \(ratio) too low"
                )
            }
        }
        for preset in ColorPalette.allPresetsWithDefault {
            for bgHex in [preset.foregroundHex, preset.darkForegroundHex] {
                let inkHex = ColorPalette.contrastingInkHex(forBackgroundHex: bgHex)
                let ratio = ColorPalette.contrastRatio(foregroundHex: inkHex, backgroundHex: bgHex)
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "Preset '\(preset.name)' fill \(bgHex) + \(inkHex) contrast \(ratio) < 4.5")
            }
        }

        // `usesThemeDefaultSurface` must be true ONLY for `theme_default`, never for custom hex (`nil`) or named presets.
        let pid = UUID()
        let themeDefaultCard = Card(profileId: pid, cardType: .snippet, title: "Default", colorPresetId: ColorPalette.themeDefault.id)
        let customHexCard = Card(profileId: pid, cardType: .snippet, title: "Custom", colorPresetId: nil)
        let namedPresetCard = Card(profileId: pid, cardType: .snippet, title: "Midnight", colorPresetId: ColorPalette.midnight.id)
        XCTAssertTrue(themeDefaultCard.usesThemeDefaultSurface)
        XCTAssertFalse(customHexCard.usesThemeDefaultSurface)
        XCTAssertFalse(namedPresetCard.usesThemeDefaultSurface)
    }

    @MainActor
    func testCardTitleCacheUpdatesOnlyOnTitleLifecycleNotFrameOrBodyEdits() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_TitleCacheTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: tempDir), clipboard: MockClipboard())
        store.autosaveDebounceNanoseconds = 0

        let card = store.createCard(ofType: .snippet, openInEditor: false)
        XCTAssertEqual(store.cachedCardShortTitle(for: card.id), card.displayShortTitle)

        let revAfterCreate = store.cardTitleRevision
        // Frame drag / description edit must NOT bump cardTitleRevision (prevents 150-card re-render fan-out)
        store.commitCardFrame(cardId: card.id, frame: CGRect(x: 120, y: 140, width: 240, height: 150))
        store.updateCardDescription(cardId: card.id, description: "Updated summary")
        XCTAssertEqual(store.cardTitleRevision, revAfterCreate)

        // Renaming MUST bump cardTitleRevision and update cached short title immediately
        store.updateCardTitle(cardId: card.id, rawInput: "Beta")
        XCTAssertGreaterThan(store.cardTitleRevision, revAfterCreate)
        XCTAssertEqual(store.cachedCardShortTitle(for: card.id), "Beta")

        // Deleting MUST bump cardTitleRevision and evict the cached title
        let revBeforeDelete = store.cardTitleRevision
        _ = store.deleteCard(cardId: card.id)
        XCTAssertGreaterThan(store.cardTitleRevision, revBeforeDelete)
        XCTAssertNil(store.cachedCardShortTitle(for: card.id))
    }
}

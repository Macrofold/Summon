import XCTest
import SwiftUI
@testable import Summon

final class ThemeCatalogTests: XCTestCase {
    // Verify we have all 43 unique themes: 9 Lumen Design System themes, 16 Studio Craft themes, and 18 Classic themes
    func testThemeCatalogCompletenessAndUniqueness() {
        let themes = ThemeCatalog.allThemes
        XCTAssertEqual(themes.count, 43)
        XCTAssertEqual(ThemeCatalog.lumenThemes.count, 9)
        XCTAssertEqual(ThemeCatalog.studioCraftThemes.count, 16)
        XCTAssertEqual(ThemeCatalog.classicThemes.count, 18)
        XCTAssertEqual(Array(themes.prefix(9)).map(\.id), ThemeCatalog.lumenThemes.map(\.id))
        XCTAssertEqual(Array(themes.dropFirst(9).prefix(16)).map(\.id), ThemeCatalog.studioCraftThemes.map(\.id))
        XCTAssertEqual(Array(themes.dropFirst(25)).map(\.id), ThemeCatalog.classicThemes.map(\.id))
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

        // Relaunch restores exact per-profile theme, surface effect, and global appearance preference
        let relaunched = CanvasStore(persistence: persistence, clipboard: MockClipboard())
        XCTAssertEqual(relaunched.settings.appearancePreference, .dark)
        XCTAssertEqual(relaunched.activeThemeSettings.themeId, ThemeCatalog.synthwave84.id)
        XCTAssertEqual(relaunched.activeThemeSettings.surfaceEffect, .clearGlass)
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
        XCTAssertEqual(relaunched.activeThemeSettings.surfaceEffect, .themeDefault)
        XCTAssertEqual(
            relaunched.activeTheme.resolve(for: .light, surfaceOverride: relaunched.activeThemeSettings.surfaceEffect).effectiveMaterialStyle,
            .industrialMatte
        )
        relaunched.updateSurfaceMaterial(.prismGlass)
        XCTAssertEqual(relaunched.activeThemeSettings.surfaceEffect, .prismGlass)
        // Re-selecting Braun Swiss cleanly restores its native Machined Matte finish
        relaunched.updateTheme(id: ThemeCatalog.braunSwiss.id)
        XCTAssertEqual(relaunched.activeThemeSettings.surfaceEffect, .themeDefault)
        // Explicitly picking a theme's own native finish also stays canonical (.themeDefault)
        relaunched.updateSurfaceMaterial(.industrialMatte)
        XCTAssertEqual(relaunched.activeThemeSettings.surfaceEffect, .themeDefault)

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
        XCTAssertFalse(store.activeThemeSettings.hasUnsavedThemeEdits)
        store.updateBackdropBlurStyle(.appleVibrancy)
        store.updateBackdropBlurIntensity(0.72)
        store.updateBackdropTintLight(0.18)
        store.updateBackdropTintDark(0.28)
        store.updateRunningGlowColor(hex: "#06B6D4")
        store.updateThemeOverrides {
            $0.lightAccentHex = "#0EA5E9"
            $0.cardCornerRadius = 18
        }
        XCTAssertTrue(store.activeThemeSettings.hasUnsavedThemeEdits)
        XCTAssertEqual(store.activeTheme.light.accentHex, "#0EA5E9")
        XCTAssertEqual(store.activeTheme.traits.cardCornerRadius, 18)

        // Save as a brand-new named theme in My Themes
        let saved = store.saveCurrentTheme(asNewName: "Ocean Frost")
        XCTAssertEqual(saved.name, "Ocean Frost")
        XCTAssertEqual(store.activeThemeSettings.themeId, saved.id)
        XCTAssertFalse(store.activeThemeSettings.hasUnsavedThemeEdits)
        XCTAssertEqual(store.settings.customThemes.count, 1)

        // Edit the existing My Themes entry and save in place (without creating a duplicate)
        store.updateBackdropBlurStyle(.cinemaBokeh)
        XCTAssertTrue(store.activeThemeSettings.hasUnsavedThemeEdits)
        let updated = store.saveCurrentTheme()
        XCTAssertEqual(updated.id, saved.id)
        XCTAssertEqual(updated.backdropBlurStyle, .cinemaBokeh)
        XCTAssertEqual(store.settings.customThemes.count, 1)
        XCTAssertFalse(store.activeThemeSettings.hasUnsavedThemeEdits)

        // Persist across relaunch
        store.flushPendingSave()
        let relaunched = CanvasStore(persistence: persistence, clipboard: MockClipboard())
        XCTAssertEqual(relaunched.settings.customThemes.count, 1)
        XCTAssertEqual(relaunched.activeSavedCustomTheme?.name, "Ocean Frost")
        XCTAssertEqual(relaunched.activeThemeSettings.backdropBlurStyle, .cinemaBokeh)
        XCTAssertEqual(relaunched.activeTheme.light.accentHex, "#0EA5E9")

        // Delete restores base built-in theme cleanly
        relaunched.deleteCustomTheme(id: saved.id)
        XCTAssertTrue(relaunched.settings.customThemes.isEmpty)
        XCTAssertEqual(relaunched.activeThemeSettings.themeId, ThemeCatalog.alabasterMonograph.id)
    }

    @MainActor
    func testBackdropBlurOpticalDistinctnessAndFreshDefault() {
        // 1. Fresh workspace default backdrop blur is zero (.none), while keeping 50% ready for active presets
        XCTAssertEqual(AppSettings.defaultBackdropBlurStyle, .none)
        XCTAssertEqual(AppSettings().backdropBlurStyle, .none)
        XCTAssertEqual(PortableSettings().backdropBlurStyle, .none)
        XCTAssertEqual(AppSettings.defaultBackdropBlurIntensity, 0.50, accuracy: 0.001)

        // 2. Every BackdropBlurStyle exposes rich tooltip/accessibility metadata
        for style in BackdropBlurStyle.allCases {
            XCTAssertFalse(style.symbolName.isEmpty)
            XCTAssertFalse(style.shortDescription.isEmpty)
            XCTAssertFalse(style.detailedDescription.isEmpty)
            XCTAssertGreaterThanOrEqual(style.tags.count, 3)
        }

        // 3. All 6 BackdropBlurStyle presets produce clearly separated optical profiles in Light & Dark modes
        for isDark in [false, true] {
            let noneSpec = BackdropBlurOpticalSpec.resolve(style: .none, intensity: 0.5, isDark: isDark)
            let mistSpec = BackdropBlurOpticalSpec.resolve(style: .softMist, intensity: 0.5, isDark: isDark)
            let clearSpec = BackdropBlurOpticalSpec.resolve(style: .clearFrost, intensity: 0.5, isDark: isDark)
            let vibrantSpec = BackdropBlurOpticalSpec.resolve(style: .appleVibrancy, intensity: 0.5, isDark: isDark)
            let etchedSpec = BackdropBlurOpticalSpec.resolve(style: .etchedGlass, intensity: 0.5, isDark: isDark)
            let cinemaSpec = BackdropBlurOpticalSpec.resolve(style: .cinemaBokeh, intensity: 0.5, isDark: isDark)

            XCTAssertEqual(noneSpec.blurRadius, 0)
            XCTAssertLessThan(mistSpec.blurRadius, clearSpec.blurRadius - 6.0)
            XCTAssertGreaterThan(mistSpec.mistHazeOpacity, 0.03)

            XCTAssertEqual(clearSpec.mistHazeOpacity, 0)
            XCTAssertEqual(clearSpec.etchedGrainOpacity, 0)

            XCTAssertGreaterThan(vibrantSpec.saturation, 1.85)
            XCTAssertGreaterThan(vibrantSpec.vibrancySheenOpacity, 0.03)

            XCTAssertGreaterThan(etchedSpec.etchedGrainOpacity, 0.10)
            XCTAssertGreaterThan(etchedSpec.etchedMatteLiftOpacity, 0.02)
            XCTAssertLessThan(etchedSpec.saturation, 0.95)

            XCTAssertGreaterThan(cinemaSpec.blurRadius, clearSpec.blurRadius * 2.2)
            XCTAssertGreaterThan(cinemaSpec.cinemaVignetteOpacity, 0.05)

            // Every pair of presets must produce a distinct optical spec
            let allSpecs = [noneSpec, mistSpec, clearSpec, vibrantSpec, etchedSpec, cinemaSpec]
            for i in 0..<allSpecs.count {
                for j in (i + 1)..<allSpecs.count {
                    XCTAssertNotEqual(allSpecs[i], allSpecs[j], "Blur styles at indices \(i) and \(j) must differ")
                }
            }
        }
    }

    @MainActor
    func testActiveBrowserCacheAndLogNInPlaceCardMutationIntegrity() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_CacheScaleTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = CanvasStorePersistence(baseDirectory: tempDir)
        let store = CanvasStore(persistence: persistence, clipboard: MockClipboard())
        store.autosaveDebounceNanoseconds = 0

        let snippetA = store.createCard(ofType: .snippet, openInEditor: false)
        store.updateCardTitle(cardId: snippetA.id, rawInput: "Alpha Snippet")
        let browserCard = store.createCard(ofType: .browser, openInEditor: false)
        store.updateCardTitle(cardId: browserCard.id, rawInput: "Docs Browser")
        let snippetZ = store.createCard(ofType: .snippet, openInEditor: false)
        store.updateCardTitle(cardId: snippetZ.id, rawInput: "Zulu Snippet")

        XCTAssertEqual(store.activeBrowserCards.map(\.id), [browserCard.id])

        // In-place non-title mutation (frame & description) updates sorted, dedicated, and browser caches via binary search
        store.updateCardDescription(cardId: browserCard.id, description: "Live API docs")
        store.commitCardFrame(cardId: snippetZ.id, frame: CGRect(x: 320, y: 240, width: 220, height: 110))

        XCTAssertEqual(store.activeBrowserCards.first?.cardDescription, "Live API docs")
        XCTAssertEqual(
            store.activeDedicatedCardsOrdered.first(where: { $0.id == snippetZ.id })?.frame.x,
            320
        )
        XCTAssertEqual(
            store.activeProfileCardsSorted.first(where: { $0.id == snippetZ.id })?.frame.x,
            320
        )

        // Fresh store starts at zero blur (.none); if intensity was dragged to 0% and user picks a preset, restores 50%
        XCTAssertEqual(store.activeThemeSettings.backdropBlurStyle, .none)
        store.updateBackdropBlurIntensity(0.0)
        store.updateBackdropBlurStyle(.clearFrost)
        XCTAssertEqual(store.activeThemeSettings.backdropBlurStyle, .clearFrost)
        XCTAssertEqual(store.activeThemeSettings.backdropBlurIntensity, AppSettings.defaultBackdropBlurIntensity, accuracy: 0.001)

        #if DIRECT_DISTRIBUTION
        // TerminalSession pins an opaque matched backing layer and disables partial RGBA8Uint format swapping to prevent flicker
        let termCard = store.createCard(ofType: .terminal, openInEditor: false)
        let session = store.terminalManager.getOrCreateSession(for: termCard)
        XCTAssertFalse(session.terminalView.disableFullRedrawOnAnyChanges)
        XCTAssertEqual(session.terminalView.layer?.isOpaque, true)
        XCTAssertEqual(session.terminalView.layer?.backgroundColor, session.resolvedBackgroundCGColor)
        #endif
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
        XCTAssertEqual(store.activeThemeSettings.runningGlowColorHex, ThemeCatalog.dracula.defaultRunningGlowHex)

        store.updateTheme(id: ThemeCatalog.rosePine.id)
        XCTAssertEqual(store.activeThemeSettings.runningGlowColorHex, ThemeCatalog.rosePine.defaultRunningGlowHex)
        XCTAssertNotEqual(ThemeCatalog.dracula.defaultRunningGlowHex, ThemeCatalog.rosePine.defaultRunningGlowHex)

        // Manual override + revert restores the active built-in theme's paired glow (not hardcoded #3B82F6)
        store.updateRunningGlowColor(hex: "#FF00FF")
        XCTAssertEqual(store.activeThemeSettings.runningGlowColorHex, "#FF00FF")
        store.revertUnsavedThemeEdits()
        XCTAssertEqual(store.activeThemeSettings.runningGlowColorHex, ThemeCatalog.rosePine.defaultRunningGlowHex)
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

        // Verify Card.resolvedColors adapts automatically between Light & Dark for theme_default
        // (even if legacy stale dark hex fields are present), AND honors independent Dark overrides
        // once a card has custom appearance (colorPresetId == nil).
        let studioLight = ThemeCatalog.studio.resolve(for: .light)
        let studioDark = ThemeCatalog.studio.resolve(for: .dark)
        let goldenLight = ThemeCatalog.goldenHour.resolve(for: .light)
        let goldenDark = ThemeCatalog.goldenHour.resolve(for: .dark)

        var card = Card(
            profileId: UUID(),
            cardType: .snippet,
            title: "Adaptive",
            backgroundColorHex: ColorPalette.themeDefault.backgroundHex,
            foregroundColorHex: ColorPalette.themeDefault.foregroundHex,
            darkBackgroundColorHex: "#1C1F26",
            darkForegroundColorHex: "#F1F5F9",
            colorPresetId: ColorPalette.themeDefault.id
        )
        XCTAssertEqual(card.resolvedColors(for: studioLight).backgroundHex, studioLight.defaultCardBackgroundHex)
        XCTAssertEqual(card.resolvedColors(for: studioDark).backgroundHex, studioDark.defaultCardBackgroundHex)
        XCTAssertEqual(card.resolvedColors(for: goldenLight).backgroundHex, goldenLight.defaultCardBackgroundHex)
        XCTAssertEqual(card.resolvedColors(for: goldenDark).backgroundHex, goldenDark.defaultCardBackgroundHex)
        XCTAssertNotEqual(studioLight.defaultCardBackgroundHex, studioDark.defaultCardBackgroundHex)

        // Independent custom Dark mode override (custom appearance: colorPresetId == nil) leaves Light color intact
        card.colorPresetId = nil
        card.backgroundColorHex = studioLight.defaultCardBackgroundHex
        card.foregroundColorHex = studioLight.defaultCardForegroundHex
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

    @MainActor
    func testPerProfileThemeIsolationMigrationImportAndCustomThemePropagation() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_PerProfileThemeTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = CanvasStorePersistence(baseDirectory: tempDir)
        let store = CanvasStore(persistence: persistence, clipboard: MockClipboard())
        store.autosaveDebounceNanoseconds = 0

        let profileAId = try XCTUnwrap(store.activeProfileId)
        let profileB = try store.createProfile(named: "Work").get()
        // createProfile auto-switches to the newly created profile; switch back to Profile A
        store.switchProfile(to: profileAId)
        XCTAssertEqual(store.activeProfileId, profileAId)

        // 1. Customizing Profile A's theme, finish, blur, tint, glow, and overrides leaves Profile B untouched
        store.updateTheme(id: ThemeCatalog.synthwave84.id)
        store.updateSurfaceEffect(.clearGlass)
        store.updateBackdropBlurStyle(.cinemaBokeh)
        store.updateBackdropBlurIntensity(0.74)
        store.updateBackdropTintLight(0.14)
        store.updateBackdropTintDark(0.36)
        store.updateRunningGlowColor(hex: "#EC4899")
        store.updateThemeOverrides { $0.lightAccentHex = "#F43F5E" }

        XCTAssertEqual(store.themeSettings(forProfileId: profileAId).themeId, ThemeCatalog.synthwave84.id)
        XCTAssertEqual(store.themeSettings(forProfileId: profileAId).surfaceEffect, .clearGlass)
        XCTAssertEqual(store.themeSettings(forProfileId: profileAId).backdropBlurStyle, .cinemaBokeh)
        XCTAssertEqual(store.resolvedAppTheme(forProfileId: profileAId).light.accentHex, "#F43F5E")

        XCTAssertEqual(store.themeSettings(forProfileId: profileB.id).themeId, ThemeCatalog.defaultThemeId)
        XCTAssertEqual(store.themeSettings(forProfileId: profileB.id).surfaceEffect, .themeDefault)
        XCTAssertEqual(store.themeSettings(forProfileId: profileB.id).backdropBlurStyle, .none)
        XCTAssertEqual(store.resolvedAppTheme(forProfileId: profileB.id).id, ThemeCatalog.defaultThemeId)

        // 2. Switching to Profile B and customizing it leaves Profile A untouched across relaunch
        store.switchProfile(to: profileB.id)
        store.updateTheme(id: ThemeCatalog.kyotoWashi.id)
        store.updateBackdropBlurStyle(.softMist)
        XCTAssertTrue(store.flushPendingSave(checkpointForQuit: true))
        persistence.closeForQuit()

        let relaunchedPersistence = CanvasStorePersistence(baseDirectory: tempDir)
        let relaunched = CanvasStore(persistence: relaunchedPersistence, clipboard: MockClipboard())
        relaunched.autosaveDebounceNanoseconds = 0
        XCTAssertEqual(relaunched.themeSettings(forProfileId: profileAId).themeId, ThemeCatalog.synthwave84.id)
        XCTAssertEqual(relaunched.themeSettings(forProfileId: profileAId).backdropBlurStyle, .cinemaBokeh)
        XCTAssertEqual(relaunched.themeSettings(forProfileId: profileAId).runningGlowColorHex, "#EC4899")
        XCTAssertEqual(relaunched.resolvedAppTheme(forProfileId: profileAId).light.accentHex, "#F43F5E")
        XCTAssertEqual(relaunched.themeSettings(forProfileId: profileB.id).themeId, ThemeCatalog.kyotoWashi.id)
        XCTAssertEqual(relaunched.themeSettings(forProfileId: profileB.id).backdropBlurStyle, .softMist)

        // 3. Shared My Themes propagation: saving in place updates cleanly-bound sibling profiles without clobbering unsaved edits,
        //    and deleting a custom theme falls back every referencing profile to its baseThemeId while leaving unrelated profiles alone
        let profileC = try relaunched.createProfile(named: "Research").get()
        relaunched.switchProfile(to: profileAId)
        let customTheme = relaunched.saveCurrentTheme(asNewName: "Neon Lab")
        relaunched.switchProfile(to: profileB.id)
        relaunched.updateTheme(id: customTheme.id)
        XCTAssertFalse(relaunched.themeSettings(forProfileId: profileB.id).hasUnsavedThemeEdits)

        // Edit & save custom theme in place from Profile A -> Profile B cleanly follows the update
        relaunched.switchProfile(to: profileAId)
        relaunched.updateBackdropBlurStyle(.etchedGlass)
        _ = relaunched.saveCurrentTheme()
        XCTAssertEqual(relaunched.themeSettings(forProfileId: profileB.id).backdropBlurStyle, .etchedGlass)
        XCTAssertEqual(relaunched.themeSettings(forProfileId: profileC.id).themeId, ThemeCatalog.defaultThemeId)

        // Single-profile export of Profile B while Profile C is active must bundle Profile B's saved custom theme
        relaunched.switchProfile(to: profileC.id)
        let customExportSnap = relaunched.makeExportSnapshot()
        let customProfileExportData = try WorkspaceExchangeService.buildExportData(
            scope: .profile(profileB.id),
            profiles: customExportSnap.profiles,
            cards: customExportSnap.cards,
            portableSettings: customExportSnap.portableSettings,
            imageStore: relaunched.imageStore,
            options: ExportOptions()
        )
        let inspectedCustomProfileExport = try WorkspaceExchangeService.inspectImportData(customProfileExportData)
        XCTAssertEqual(inspectedCustomProfileExport.envelope.customThemes.map(\.id), [customTheme.id])

        // Deleting custom theme reverts Profile A & Profile B to synthwave84 (baseThemeId) and leaves Profile C untouched
        relaunched.deleteCustomTheme(id: customTheme.id)
        XCTAssertEqual(relaunched.themeSettings(forProfileId: profileAId).themeId, ThemeCatalog.synthwave84.id)
        XCTAssertEqual(relaunched.themeSettings(forProfileId: profileB.id).themeId, ThemeCatalog.synthwave84.id)
        XCTAssertEqual(relaunched.themeSettings(forProfileId: profileC.id).themeId, ThemeCatalog.defaultThemeId)

        // 4. Export & importAsNewProfiles preserves imported profile theme without altering existing profiles
        relaunched.switchProfile(to: profileAId)
        relaunched.updateTheme(id: ThemeCatalog.tokyoNight.id)
        let exportSnap = relaunched.makeExportSnapshot()
        let exportData = try WorkspaceExchangeService.buildExportData(
            scope: .profile(profileAId),
            profiles: exportSnap.profiles,
            cards: exportSnap.cards,
            portableSettings: exportSnap.portableSettings,
            imageStore: relaunched.imageStore,
            options: ExportOptions()
        )
        let inspected = try WorkspaceExchangeService.inspectImportData(exportData)

        let destDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_PerProfileImportDest_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: destDir) }
        let destStore = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: destDir), clipboard: MockClipboard())
        let destInitialProfileId = try XCTUnwrap(destStore.activeProfileId)
        destStore.updateTheme(id: ThemeCatalog.braunSwiss.id)

        _ = try destStore.commitValidatedImport(
            inspected,
            options: ImportOptions(mode: .importAsNewProfiles, importCustomThemes: true, applyImportedActiveTheme: true)
        )
        let importedProfileId = try XCTUnwrap(destStore.activeProfileId)
        XCTAssertNotEqual(importedProfileId, destInitialProfileId)
        XCTAssertEqual(destStore.themeSettings(forProfileId: importedProfileId).themeId, ThemeCatalog.tokyoNight.id)
        XCTAssertEqual(destStore.themeSettings(forProfileId: destInitialProfileId).themeId, ThemeCatalog.braunSwiss.id)

        // 5. Legacy upgrade materialization: profiles with nil themeSettings inherit legacy settings.themeId independently
        let legacyDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_LegacyThemeMigration_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: legacyDir) }
        let legacyPersistence = CanvasStorePersistence(baseDirectory: legacyDir)
        let legacyP1 = Profile(name: "Legacy One", themeSettings: nil)
        let legacyP2 = Profile(name: "Legacy Two", themeSettings: nil)
        var legacySettings = AppSettings()
        legacySettings.themeId = ThemeCatalog.nord.id
        legacySettings.backdropBlurStyle = .clearFrost
        let legacySnapshot = CanvasStoreSnapshot(
            profiles: [legacyP1, legacyP2],
            cards: [],
            settings: legacySettings
        )
        try legacyPersistence.saveSnapshot(legacySnapshot)

        let migratedStore = CanvasStore(persistence: legacyPersistence, clipboard: MockClipboard())
        migratedStore.switchProfile(to: legacyP1.id)
        XCTAssertEqual(migratedStore.themeSettings(forProfileId: legacyP1.id).themeId, ThemeCatalog.nord.id)
        XCTAssertEqual(migratedStore.themeSettings(forProfileId: legacyP2.id).themeId, ThemeCatalog.nord.id)
        migratedStore.updateTheme(id: ThemeCatalog.dracula.id)
        XCTAssertEqual(migratedStore.themeSettings(forProfileId: legacyP1.id).themeId, ThemeCatalog.dracula.id)
        XCTAssertEqual(migratedStore.themeSettings(forProfileId: legacyP2.id).themeId, ThemeCatalog.nord.id)
    }

    @MainActor
    func testUncustomizedCardsFollowProfileThemeInLightAndDarkAcrossAllTypes() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_DefaultCardsFollowTheme_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: tempDir), clipboard: MockClipboard())
        store.autosaveDebounceNanoseconds = 0
        let profileAId = try XCTUnwrap(store.activeProfileId)

        // Create and explicitly customize one card FIRST to prove sticky color memory never hijacks future new cards
        let customCard = store.createCard(ofType: .snippet, openInEditor: false)
        store.setCardBackgroundColor(cardId: customCard.id, hex: "#1F4E5F")
        store.setCardForegroundColor(cardId: customCard.id, hex: "#F4FAFC")

        let namedPresetCard = store.createCard(ofType: .snippet, openInEditor: false)
        store.applyColorPreset(cardId: namedPresetCard.id, preset: ColorPalette.midnight)

        // Create uncustomized cards across every CardType: all must start on theme_default with nil dark hex overrides
        var uncustomizedIds: [UUID] = []
        for cardType in CardType.allCases {
            let created = store.createCard(ofType: cardType, openInEditor: false)
            XCTAssertEqual(created.colorPresetId, ColorPalette.themeDefault.id, "\(cardType) must default to theme_default")
            XCTAssertNil(created.darkBackgroundColorHex, "\(cardType) must not stamp static darkBackgroundColorHex")
            XCTAssertNil(created.darkForegroundColorHex, "\(cardType) must not stamp static darkForegroundColorHex")
            uncustomizedIds.append(created.id)
        }

        // Switch through multiple built-in themes and verify every uncustomized card updates in BOTH Light and Dark mode,
        // while the custom hex card and named-preset card remain untouched
        for themeId in [ThemeCatalog.studio.id, ThemeCatalog.goldenHour.id, ThemeCatalog.tokyoNight.id, ThemeCatalog.lumen.id] {
            store.updateTheme(id: themeId)
            let resolvedLight = store.activeTheme.resolve(for: .light)
            let resolvedDark = store.activeTheme.resolve(for: .dark)

            for id in uncustomizedIds {
                let card = try XCTUnwrap(store.card(by: id))
                XCTAssertEqual(card.resolvedColors(for: resolvedLight).backgroundHex, resolvedLight.defaultCardBackgroundHex)
                XCTAssertEqual(card.resolvedColors(for: resolvedLight).foregroundHex, resolvedLight.defaultCardForegroundHex)
                XCTAssertEqual(card.resolvedColors(for: resolvedDark).backgroundHex, resolvedDark.defaultCardBackgroundHex)
                XCTAssertEqual(card.resolvedColors(for: resolvedDark).foregroundHex, resolvedDark.defaultCardForegroundHex)
            }

            let savedCustom = try XCTUnwrap(store.card(by: customCard.id))
            XCTAssertEqual(savedCustom.resolvedColors(for: resolvedLight).backgroundHex, "#1F4E5F")
            XCTAssertEqual(savedCustom.resolvedColors(for: resolvedLight).foregroundHex, "#F4FAFC")

            let savedPreset = try XCTUnwrap(store.card(by: namedPresetCard.id))
            XCTAssertEqual(savedPreset.resolvedColors(for: resolvedLight).backgroundHex, ColorPalette.midnight.backgroundHex)
            XCTAssertEqual(savedPreset.resolvedColors(for: resolvedDark).backgroundHex, ColorPalette.midnight.darkBackgroundHex)
        }

        // Theme Studio Panel Surface override on Lumen (default theme) also updates theme_default cards
        store.updateTheme(id: ThemeCatalog.lumen.id)
        store.updateThemeOverrides {
            $0.lightPanelSurfaceHex = "#F3E8FF"
            $0.darkPanelSurfaceHex = "#241936"
        }
        let sampleDefaultCard = try XCTUnwrap(store.card(by: uncustomizedIds[0]))
        XCTAssertEqual(sampleDefaultCard.resolvedColors(for: store.activeTheme.resolve(for: .light)).backgroundHex, "#F3E8FF")
        XCTAssertEqual(sampleDefaultCard.resolvedColors(for: store.activeTheme.resolve(for: .dark)).backgroundHex, "#241936")

        // Editing a theme_default card's dark background color detaches it cleanly while snapshotting its current Light colors
        store.updateTheme(id: ThemeCatalog.goldenHour.id)
        let goldenLightBg = store.activeTheme.resolve(for: .light).defaultCardBackgroundHex
        store.setCardDarkBackgroundColor(cardId: sampleDefaultCard.id, hex: "#14261C")
        let detached = try XCTUnwrap(store.card(by: sampleDefaultCard.id))
        XCTAssertNil(detached.colorPresetId)
        XCTAssertEqual(detached.backgroundColorHex, goldenLightBg)
        XCTAssertEqual(detached.darkBackgroundColorHex, "#14261C")

        // Re-selecting Default preset clears custom dark overrides and re-links the card to theme changes
        store.applyColorPreset(cardId: sampleDefaultCard.id, preset: ColorPalette.themeDefault)
        let relinked = try XCTUnwrap(store.card(by: sampleDefaultCard.id))
        XCTAssertEqual(relinked.colorPresetId, ColorPalette.themeDefault.id)
        XCTAssertNil(relinked.darkBackgroundColorHex)
        XCTAssertNil(relinked.darkForegroundColorHex)
        store.updateTheme(id: ThemeCatalog.dracula.id)
        let draculaDark = store.activeTheme.resolve(for: .dark)
        XCTAssertEqual(relinked.resolvedColors(for: draculaDark).backgroundHex, draculaDark.defaultCardBackgroundHex)

        // Changing a sibling profile's theme never affects Profile A's cards
        let profileB = try store.createProfile(named: "Sibling").get()
        store.switchProfile(to: profileB.id)
        store.updateTheme(id: ThemeCatalog.kyotoWashi.id)
        let profileADark = store.resolvedAppTheme(forProfileId: profileAId).resolve(for: .dark)
        XCTAssertEqual(relinked.resolvedColors(for: profileADark).backgroundHex, draculaDark.defaultCardBackgroundHex)
    }
}

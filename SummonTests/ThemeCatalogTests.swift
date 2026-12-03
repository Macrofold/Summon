import XCTest
import SwiftUI
@testable import Summon

final class ThemeCatalogTests: XCTestCase {
    // Verify we have a rich, diverse catalog of 18 unique themes across all 4 categories
    func testThemeCatalogCompletenessAndUniqueness() {
        let themes = ThemeCatalog.allThemes
        XCTAssertEqual(themes.count, 18)

        let ids = Set(themes.map(\.id))
        XCTAssertEqual(ids.count, themes.count, "All theme IDs must be unique")

        for category in ThemeCategory.allCases where category != .all {
            XCTAssertGreaterThanOrEqual(
                ThemeCatalog.themes(in: category).count,
                3,
                "Category \(category.rawValue) should contain at least 3 distinct themes"
            )
        }

        // Unknown theme IDs fall back gracefully to Studio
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
    func testBackdropBlurOpticalDistinctnessHoverDetailsAndSummonTiming() {
        // 1. Symmetrical summon show & hide micro-fade stays locked at crisp 40 ms
        XCTAssertEqual(OverlayWindowController.summonFadeInDuration, 0.04, accuracy: 0.0001)
        XCTAssertEqual(OverlayWindowController.summonFadeOutDuration, 0.04, accuracy: 0.0001)

        // 1b. Fresh workspace default backdrop blur is zero (.none), while keeping 50% ready for active presets
        XCTAssertEqual(AppSettings.defaultBackdropBlurStyle, .none)
        XCTAssertEqual(AppSettings().backdropBlurStyle, .none)
        XCTAssertEqual(PortableSettings().backdropBlurStyle, .none)
        XCTAssertEqual(AppSettings.defaultBackdropBlurIntensity, 0.50, accuracy: 0.001)

        // 2. Every BackdropBlurStyle exposes rich UI hover popover metadata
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

        // 4. Instant UI Hover Popover detail payloads accurately track active vs previewed states
        let resolvedStudio = ThemeCatalog.studio.resolve(for: .dark)
        let activeBlurDetail = StyleHoverDetail.forBackdropBlur(.clearFrost, resolved: resolvedStudio, isSelected: true)
        XCTAssertTrue(activeBlurDetail.isCurrentlyActive)
        XCTAssertEqual(activeBlurDetail.subtitleBadge, "Backdrop Blur")
        XCTAssertEqual(activeBlurDetail.tags.count, 3)

        let customMaterialDetail = StyleHoverDetail.forMaterial(
            .prismGlass,
            activeTheme: ThemeCatalog.studio,
            resolved: resolvedStudio,
            isSelected: false
        )
        XCTAssertFalse(customMaterialDetail.isCurrentlyActive)
        XCTAssertEqual(customMaterialDetail.subtitleBadge, "Surface Finish")

        let defaultMaterialDetail = StyleHoverDetail.forMaterial(
            .frostedGlass,
            activeTheme: ThemeCatalog.studio,
            resolved: resolvedStudio,
            isSelected: true
        )
        XCTAssertTrue(defaultMaterialDetail.isCurrentlyActive)
        XCTAssertEqual(defaultMaterialDetail.subtitleBadge, "Studio Default")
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
        XCTAssertEqual(store.settings.backdropBlurStyle, .none)
        store.updateBackdropBlurIntensity(0.0)
        store.updateBackdropBlurStyle(.clearFrost)
        XCTAssertEqual(store.settings.backdropBlurStyle, .clearFrost)
        XCTAssertEqual(store.settings.backdropBlurIntensity, AppSettings.defaultBackdropBlurIntensity, accuracy: 0.001)

        // TerminalSession pins an opaque matched backing layer and disables partial RGBA8Uint format swapping to prevent flicker
        let termCard = store.createCard(ofType: .terminal, openInEditor: false)
        let session = store.terminalManager.getOrCreateSession(for: termCard)
        XCTAssertFalse(session.terminalView.disableFullRedrawOnAnyChanges)
        XCTAssertEqual(session.terminalView.layer?.isOpaque, true)
        XCTAssertEqual(session.terminalView.layer?.backgroundColor, session.resolvedBackgroundCGColor)
    }
}

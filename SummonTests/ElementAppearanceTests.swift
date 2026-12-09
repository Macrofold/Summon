import XCTest
import SwiftUI
@testable import Summon

@MainActor
final class ElementAppearanceTests: XCTestCase {
    private func makeIsolatedStore() throws -> (CanvasStore, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_ElementAppearance_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let persistence = CanvasStorePersistence(baseDirectory: dir)
        let store = CanvasStore(persistence: persistence, clipboard: MockClipboard())
        store.autosaveDebounceNanoseconds = 0
        return (store, dir)
    }

    func testThreeStateBindingIsolationMixedThemesAndReset() throws {
        let (store, dir) = try makeIsolatedStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        // 1. New cards & zones default to .workspace
        let wsCard = store.createCard(openInEditor: false)
        let themedCard = store.createCard(openInEditor: false)
        let customCard = store.createCard(openInEditor: false)
        let wsZone = store.createSpatialZone(title: "Default Zone")
        let customZone = store.createSpatialZone(title: "Custom Zone")

        XCTAssertEqual(wsCard.effectiveAppearanceBinding.source, .workspace)
        XCTAssertEqual(wsZone.effectiveAppearanceBinding.source, .workspace)

        // Default Zone uses subtle mostly-transparent frosted blur (Clear Frost 12%, ~3.2px, 5-6% opacity)
        let defaultZoneDark = store.resolvedZoneAppearance(for: wsZone, colorScheme: .dark)
        XCTAssertEqual(defaultZoneDark.blurStyle, .clearFrost)
        XCTAssertEqual(defaultZoneDark.blurIntensity, 0.12, accuracy: 0.001)
        XCTAssertTrue(defaultZoneDark.hasLiveBlur)
        XCTAssertEqual(defaultZoneDark.backgroundOpacity, 0.05, accuracy: 0.001)

        // Default Card uses crisp opaque surface with zero blur
        let defaultCardDark = store.resolvedCardAppearance(for: wsCard, colorScheme: .dark)
        XCTAssertEqual(defaultCardDark.blurStyle, .none)
        XCTAssertFalse(defaultCardDark.hasLiveBlur)

        // 2. Bind themedCard directly to Studio Craft "phosphor" (distinct frame style & palette)
        store.setCardAppearanceSource(cardId: themedCard.id, source: .theme, themeId: "phosphor")
        let themedBefore = store.resolvedCardAppearance(for: store.card(by: themedCard.id)!, colorScheme: .dark)
        XCTAssertEqual(themedBefore.source, .theme)
        XCTAssertEqual(themedBefore.effectiveThemeId, "phosphor")
        XCTAssertEqual(themedBefore.backgroundColorHex, ThemeCatalog.phosphor.dark.panelSurfaceHex)

        // 3. Mutate customCard and customZone — snapshot prevents jumps and isolates from workspace switches
        store.mutateCardCustomAppearance(cardId: customCard.id) { spec in
            spec.dark.backgroundColorHex = "#1A2233"
            spec.dark.foregroundColorHex = "#F8FAFC"
            spec.light.backgroundColorHex = "#FFF8EB"
            spec.light.foregroundColorHex = "#1E1B18"
            spec.blurStyle = .softMist
            spec.blurIntensity = 0.40
            spec.frameStyle = .keycapBevel
            spec.titleFontStyle = .monospaced
        }
        store.mutateZoneCustomAppearance(zoneId: customZone.id) { spec in
            spec.blurStyle = .clearFrost
            spec.blurIntensity = 0.72
            spec.dark.backgroundOpacity = 0.24
        }

        let customBeforeDark = store.resolvedCardAppearance(for: store.card(by: customCard.id)!, colorScheme: .dark)
        let customBeforeLight = store.resolvedCardAppearance(for: store.card(by: customCard.id)!, colorScheme: .light)
        let customZoneBefore = store.resolvedZoneAppearance(for: store.zonesById[customZone.id]!, colorScheme: .dark)
        XCTAssertEqual(customBeforeDark.source, .custom)
        XCTAssertEqual(customBeforeDark.backgroundColorHex, "#1A2233")
        XCTAssertEqual(customBeforeLight.backgroundColorHex, "#FFF8EB")
        XCTAssertEqual(customBeforeDark.frameStyle, .keycapBevel)
        XCTAssertTrue(customBeforeDark.hasLiveBlur)
        XCTAssertEqual(customZoneBefore.blurIntensity, 0.72, accuracy: 0.001)

        // 4. Switch Workspace theme to Studio Craft "sunday-comics"
        store.updateTheme(id: "sunday-comics")

        // Workspace-bound card & zone follow the new workspace theme
        let wsCardAfter = store.resolvedCardAppearance(for: store.card(by: wsCard.id)!, colorScheme: .light)
        let wsZoneAfter = store.resolvedZoneAppearance(for: store.zonesById[wsZone.id]!, colorScheme: .light)
        XCTAssertEqual(wsCardAfter.effectiveThemeId, "sunday-comics")
        XCTAssertEqual(wsCardAfter.frameStyle, .inkedHalftone)
        XCTAssertEqual(wsCardAfter.backgroundColorHex, ThemeCatalog.sundayComics.light.panelSurfaceHex)
        XCTAssertEqual(wsZoneAfter.effectiveThemeId, "sunday-comics")

        // Theme-bound card stays pinned to "phosphor"
        let themedAfter = store.resolvedCardAppearance(for: store.card(by: themedCard.id)!, colorScheme: .dark)
        XCTAssertEqual(themedAfter.effectiveThemeId, "phosphor")
        XCTAssertEqual(themedAfter.backgroundColorHex, ThemeCatalog.phosphor.dark.panelSurfaceHex)

        // Custom card & custom zone are 100% untouched in BOTH Light & Dark modes (including fonts/frame/blur!)
        let customAfterDark = store.resolvedCardAppearance(for: store.card(by: customCard.id)!, colorScheme: .dark)
        let customAfterLight = store.resolvedCardAppearance(for: store.card(by: customCard.id)!, colorScheme: .light)
        let customZoneAfter = store.resolvedZoneAppearance(for: store.zonesById[customZone.id]!, colorScheme: .dark)
        XCTAssertEqual(customAfterDark.backgroundColorHex, "#1A2233")
        XCTAssertEqual(customAfterLight.backgroundColorHex, "#FFF8EB")
        XCTAssertEqual(customAfterDark.frameStyle, .keycapBevel)
        XCTAssertEqual(customAfterDark.titleFontStyle, .monospaced)
        XCTAssertEqual(customAfterDark.blurStyle, .softMist)
        XCTAssertEqual(customZoneAfter.blurIntensity, 0.72, accuracy: 0.001)

        // 5. Re-binding customCard to Workspace Theme clears custom overrides cleanly
        store.setCardAppearanceSource(cardId: customCard.id, source: .workspace)
        let resetCard = store.resolvedCardAppearance(for: store.card(by: customCard.id)!, colorScheme: .light)
        XCTAssertEqual(resetCard.source, .workspace)
        XCTAssertEqual(resetCard.effectiveThemeId, "sunday-comics")
        XCTAssertEqual(resetCard.frameStyle, .inkedHalftone)
    }

    func testCustomThemeLivePropagationSaveFromCardCascadeDeleteAndSQLiteExchangeRoundTrip() throws {
        let (store, dir) = try makeIsolatedStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let wsCard = store.createCard(openInEditor: false)
        let specialCard = store.createCard(openInEditor: false)
        let specialZone = store.createSpatialZone(title: "Blur Zone")

        // Customize specialCard and save it as a new "My Theme" without hijacking the workspace theme
        store.mutateCardCustomAppearance(cardId: specialCard.id) { spec in
            spec.light.backgroundColorHex = "#F3E8FF"
            spec.light.foregroundColorHex = "#2E1065"
            spec.dark.backgroundColorHex = "#1E1038"
            spec.dark.foregroundColorHex = "#F3E8FF"
            spec.frameStyle = .decoDouble
        }
        let savedTheme = store.saveElementAppearanceAsCustomTheme(
            name: "Velvet Deco",
            fromCardId: specialCard.id
        )
        XCTAssertNotNil(savedTheme)
        let themeId = savedTheme!.id

        // Workspace stays on Lumen while specialCard now points live to "Velvet Deco" (not custom!)
        XCTAssertEqual(store.activeThemeSettings.themeId, ThemeCatalog.defaultThemeId)
        XCTAssertEqual(store.card(by: specialCard.id)?.appearance?.source, .theme)
        XCTAssertEqual(store.card(by: specialCard.id)?.appearance?.themeId, themeId)

        // Bind specialZone to the same saved custom theme as well
        store.setZoneAppearanceSource(zoneId: specialZone.id, source: .theme, themeId: themeId)
        XCTAssertEqual(store.zonesById[specialZone.id]?.appearance?.themeId, themeId)

        // Edit the saved custom theme's cardDefaults & zoneDefaults in Theme Studio and save in place ->
        // both specialCard and specialZone live-update!
        let firstProfileId = store.profiles.first!.id
        let secondProfile = try store.createProfile(named: "Studio").get()
        store.switchProfile(to: secondProfile.id)
        store.updateTheme(id: themeId)
        store.updateThemeCardDefaults { spec in
            spec.light.backgroundColorHex = "#DCFCE7"
            spec.light.foregroundColorHex = "#052E16"
        }
        store.updateThemeZoneDefaults { spec in
            spec.blurIntensity = 0.64
        }
        _ = store.saveCurrentTheme()

        // Switch back to first profile (still on Lumen!) and verify specialCard + specialZone picked up live edits
        store.switchProfile(to: firstProfileId)
        let liveCard = store.resolvedCardAppearance(for: store.card(by: specialCard.id)!, colorScheme: .light)
        let liveZone = store.resolvedZoneAppearance(for: store.zonesById[specialZone.id]!, colorScheme: .light)
        XCTAssertEqual(liveCard.backgroundColorHex, "#DCFCE7")
        XCTAssertEqual(liveZone.blurIntensity, 0.64, accuracy: 0.001)
        // Meanwhile wsCard still follows Lumen
        XCTAssertEqual(store.resolvedCardAppearance(for: store.card(by: wsCard.id)!, colorScheme: .light).effectiveThemeId, "lumen")

        // Single-profile export MUST bundle "Velvet Deco" because specialCard/specialZone reference it!
        let exportData = try WorkspaceExchangeService.buildExportData(
            scope: .profile(firstProfileId),
            profiles: store.profiles,
            zones: Array(store.zonesById.values),
            cards: Array(store.cardsById.values),
            portableSettings: PortableSettings(from: store.settings),
            imageStore: store.imageStore
        )
        let envelope = try SummonJSONCoding.makeDecoder().decode(SummonExportEnvelope.self, from: exportData)
        XCTAssertTrue(envelope.customThemes.contains(where: { $0.id == themeId }))

        // SQLite relaunch preserves both card.appearance and zone.appearance cleanly
        store.flushPendingSave()
        let relaunched = CanvasStore(persistence: CanvasStorePersistence(baseDirectory: dir), clipboard: MockClipboard())
        XCTAssertEqual(relaunched.card(by: specialCard.id)?.appearance, .theme(themeId))
        XCTAssertEqual(relaunched.zonesById[specialZone.id]?.appearance, .theme(themeId))

        // Deleting "Velvet Deco" cascades fallback on referencing workspaces, cards, and zones to baseThemeId!
        relaunched.deleteCustomTheme(id: themeId)
        XCTAssertEqual(relaunched.card(by: specialCard.id)?.appearance?.source, .theme)
        XCTAssertEqual(relaunched.card(by: specialCard.id)?.appearance?.themeId, savedTheme!.baseThemeId)
        XCTAssertEqual(relaunched.zonesById[specialZone.id]?.appearance?.source, .theme)
        XCTAssertEqual(relaunched.zonesById[specialZone.id]?.appearance?.themeId, savedTheme!.baseThemeId)
    }

    func testElementBlurOpticalCurveSmoothness() {
        let off = BackdropBlurOpticalSpec.resolveForElement(style: .none, intensity: 0.5, isDark: true)
        XCTAssertEqual(off.blurRadius, 0)

        let zoneDefault = BackdropBlurOpticalSpec.resolveForElement(style: .clearFrost, intensity: 0.12, isDark: true)
        let mid = BackdropBlurOpticalSpec.resolveForElement(style: .clearFrost, intensity: 0.50, isDark: true)
        let full = BackdropBlurOpticalSpec.resolveForElement(style: .clearFrost, intensity: 1.0, isDark: true)

        XCTAssertGreaterThan(zoneDefault.blurRadius, 1.0)
        XCTAssertLessThan(zoneDefault.blurRadius, 6.0)
        XCTAssertGreaterThan(mid.blurRadius, zoneDefault.blurRadius)
        XCTAssertGreaterThan(full.blurRadius, mid.blurRadius)
    }
}

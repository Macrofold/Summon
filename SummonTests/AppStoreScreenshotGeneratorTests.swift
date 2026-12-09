import XCTest
import SwiftUI
import AppKit
@testable import Summon

/// Opt-in Retina 2560×1600 Mac App Store screenshot generator using the app's real live SwiftUI views.
/// Activated only when `TEST_RUNNER_GENERATE_APP_STORE_SCREENSHOTS=1` is passed to `xcodebuild test`
/// so regular test runs stay sub-second. Writes PNGs into the sandbox temp directory and prints
/// `SCREENSHOTS_OUTPUT_DIR=<path>` for copying into `AppStore/Screenshots/`.
@MainActor
final class AppStoreScreenshotGeneratorTests: XCTestCase {
    func testGenerateAppStoreScreenshotsIfRequested() throws {
        guard ProcessInfo.processInfo.environment["GENERATE_APP_STORE_SCREENSHOTS"] == "1" else {
            return
        }

        let outputDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_AppStore_Screenshots", isDirectory: true)
        try? FileManager.default.removeItem(at: outputDir)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_ShotGen_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let canvasSize = CGSize(width: 1280, height: 800)

        // Screenshot 1: Lumen (Default Light) — Freeform canvas with styled cards, icons, hover description, and floating HUD
        do {
            let store = makeSampleStore(tempDir: tempDir.appendingPathComponent("s1"), canvasSize: canvasSize)
            store.updateTheme(id: ThemeCatalog.lumen.id)
            store.updateAppearance(.light)
            let reviewCardId = store.activeProfileCardsSorted.first(where: { $0.title == "Code Review Prompt" })?.id
            let view = simulatedDesktopWrapper(darkBackdrop: false, size: canvasSize) {
                OverlayRootView(store: store, onDismissBackdrop: {}, onOpenSettings: {})
            }
            try renderRetinaPNG(
                view: view,
                size: canvasSize,
                isDarkAppearance: false,
                afterInitialLayout: {
                    store.activeDescriptionCardId = reviewCardId
                },
                to: outputDir.appendingPathComponent("01_studio_light_canvas.png")
            )
        }

        // Screenshot 2: Tokyo Night (Dark) — Shared Card Editor + Used By backlinks + Top-Most Target Highlight
        do {
            let store = makeSampleStore(tempDir: tempDir.appendingPathComponent("s2"), canvasSize: canvasSize)
            store.updateTheme(id: ThemeCatalog.tokyoNight.id)
            store.updateAppearance(.dark)
            if let rulesCard = store.activeProfileCardsSorted.first(where: { $0.title == "Review Rules" }),
               let parentCard = store.activeProfileCardsSorted.first(where: { $0.title == "Code Review Prompt" }) {
                store.commitEditorFrame(CGRect(x: 410, y: 88, width: 510, height: 630))
                store.openEditor(for: rulesCard.id, pushCurrentToBackStack: false)
                store.highlightedCardId = parentCard.id
            }
            let view = simulatedDesktopWrapper(darkBackdrop: true, size: canvasSize) {
                OverlayRootView(store: store, onDismissBackdrop: {}, onOpenSettings: {})
            }
            try renderRetinaPNG(
                view: view,
                size: canvasSize,
                isDarkAppearance: true,
                to: outputDir.appendingPathComponent("02_tokyo_night_editor_backlinks.png")
            )
        }

        // Screenshot 3: Kyoto Washi (Light) — Visual 18-Theme Gallery in Settings
        do {
            let store = makeSampleStore(tempDir: tempDir.appendingPathComponent("s3"), canvasSize: canvasSize)
            store.updateTheme(id: ThemeCatalog.kyotoWashi.id)
            store.updateAppearance(.light)
            let hotKeyManager = GlobalHotKeyManager()
            let view = ZStack {
                LinearGradient(
                    colors: [ColorPalette.color(fromHex: "#EDE5D7"), ColorPalette.color(fromHex: "#DFD3BF")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                VStack(spacing: 18) {
                    VStack(spacing: 4) {
                        Text("27 Handcrafted Light & Dark Themes")
                            .font(.system(size: 28, weight: .bold, design: .serif))
                            .foregroundStyle(ColorPalette.color(fromHex: "#26201A"))
                        Text("Automatically adapts with macOS appearance—or choose Light or Dark anytime.")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(ColorPalette.color(fromHex: "#62574A"))
                    }
                    SettingsView(store: store, hotKeyManager: hotKeyManager)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: Color.black.opacity(0.22), radius: 28, y: 12)
                }
            }
            .frame(width: canvasSize.width, height: canvasSize.height)
            try renderRetinaPNG(
                view: view,
                size: canvasSize,
                isDarkAppearance: false,
                to: outputDir.appendingPathComponent("03_kyoto_washi_themes_gallery.png")
            )
        }

        // Screenshot 4: Catppuccin Mocha (Dark) — Open Legend Profile + Shift-to-Grid Guides
        do {
            let store = makeSampleStore(tempDir: tempDir.appendingPathComponent("s4"), canvasSize: canvasSize)
            if let openLegend = store.profiles.first(where: { $0.name == "Open Legend" }) {
                store.switchProfile(to: openLegend.id)
            }
            store.updateTheme(id: ThemeCatalog.catppuccin.id)
            store.updateAppearance(.dark)
            store.isShiftSnappingActive = true
            store.activeSnapPoint = CGPoint(x: 80, y: 96)
            let view = simulatedDesktopWrapper(darkBackdrop: true, size: canvasSize) {
                OverlayRootView(store: store, onDismissBackdrop: {}, onOpenSettings: {})
            }
            try renderRetinaPNG(
                view: view,
                size: canvasSize,
                isDarkAppearance: true,
                afterInitialLayout: {
                    store.activeDescriptionCardId = nil
                },
                to: outputDir.appendingPathComponent("04_catppuccin_mocha_profiles_grid.png")
            )
        }

        let files = try FileManager.default.contentsOfDirectory(atPath: outputDir.path).filter { $0.hasSuffix(".png") }
        XCTAssertEqual(files.count, 4, "Expected 4 generated screenshots, found \(files)")
        print("SCREENSHOTS_OUTPUT_DIR=\(outputDir.path)")
    }

    // MARK: - Sample Showcase Workspace

    private func makeSampleStore(tempDir: URL, canvasSize: CGSize) -> CanvasStore {
        let persistence = CanvasStorePersistence(baseDirectory: tempDir)
        let store = CanvasStore(persistence: persistence, clipboard: MockClipboard())
        store.autosaveDebounceNanoseconds = 10_000_000_000
        store.beginOverlayInvocation(usableSize: canvasSize)

        let avina = try! store.createProfile(named: "Avina").get()
        let openLegend = try! store.createProfile(named: "Open Legend").get()

        // Populate Open Legend profile
        store.switchProfile(to: openLegend.id)
        store.commitMasterListFrame(CGRect(x: 924, y: 64, width: 320, height: 672))
        let olVoice = Card(
            profileId: openLegend.id,
            title: "Narrator Voice",
            cardDescription: "Vivid sensory tabletop narration without railroading player choices",
            segments: [.text("Describe scenes with crisp sensory detail and leave clear openings for player action.")],
            labelMode: .icon,
            symbolName: "scroll",
            backgroundColorHex: "#1E1E2E",
            foregroundColorHex: "#CDD6F4",
            colorPresetId: nil,
            isDedicatedVisible: true,
            frame: StoredRect(x: 80, y: 96, width: 168, height: 120),
            zIndex: 1
        )
        let olBanes = Card(
            profileId: openLegend.id,
            title: "Bane & Boon Rulings",
            cardDescription: "Quick reference for Open Legend advantage/disadvantage and bane durations",
            segments: [.text("Roll attribute dice with exploding max faces; apply attribute tier thresholds for banes.")],
            labelMode: .text,
            backgroundColorHex: "#F5E0DC",
            foregroundColorHex: "#572B36",
            colorPresetId: nil,
            isDedicatedVisible: true,
            frame: StoredRect(x: 272, y: 96, width: 272, height: 152),
            zIndex: 2
        )
        let olEncounter = Card(
            profileId: openLegend.id,
            title: "Encounter Builder",
            cardDescription: "Composable GM encounter prompt referencing narrator voice and bane rules",
            segments: [
                .text("Design a tactical scene:\n"),
                .reference(CardReference(targetCardId: olVoice.id)),
                .text("\n"),
                .reference(CardReference(targetCardId: olBanes.id))
            ],
            labelMode: .text,
            backgroundColorHex: "#DCEAF7",
            foregroundColorHex: "#1E3A5F",
            colorPresetId: nil,
            isDedicatedVisible: true,
            frame: StoredRect(x: 80, y: 272, width: 352, height: 220),
            zIndex: 3
        )
        let olNPC = Card(
            profileId: openLegend.id,
            title: "NPC Improv Seed",
            cardDescription: "Three-line character motive, flaw, and voice quirk generator",
            segments: [.text("Give this NPC one urgent motive, one secret flaw, and one memorable vocal tell.")],
            labelMode: .icon,
            symbolName: "dice",
            backgroundColorHex: "#E7E0F2",
            foregroundColorHex: "#3E315E",
            colorPresetId: ColorPalette.lavender.id,
            isDedicatedVisible: true,
            frame: StoredRect(x: 464, y: 288, width: 208, height: 168),
            zIndex: 4
        )
        store.insertCardsBulk([olVoice, olBanes, olEncounter, olNPC])

        // Populate Avina profile (default featured board)
        store.switchProfile(to: avina.id)
        store.commitMasterListFrame(CGRect(x: 924, y: 64, width: 320, height: 672))

        let reviewRules = Card(
            profileId: avina.id,
            title: "Review Rules",
            cardDescription: "Strict correctness, security, and performance review criteria",
            segments: [.text("Check correctness, thread safety, input validation, and O(N) scaling hotspots.")],
            labelMode: .icon,
            symbolName: "checkmark.shield",
            backgroundColorHex: ColorPalette.mist.backgroundHex,
            foregroundColorHex: ColorPalette.mist.foregroundHex,
            colorPresetId: ColorPalette.mist.id,
            isDedicatedVisible: true,
            frame: StoredRect(x: 56, y: 84, width: 176, height: 140),
            zIndex: 1
        )
        let toneClause = Card(
            profileId: avina.id,
            title: "Direct Tone",
            cardDescription: "Concise, signal-rich engineering output without filler",
            segments: [.text("Be concise, specific, and cite exact file paths and line numbers.")],
            labelMode: .text,
            backgroundColorHex: ColorPalette.sand.backgroundHex,
            foregroundColorHex: ColorPalette.sand.foregroundHex,
            colorPresetId: ColorPalette.sand.id,
            isDedicatedVisible: true,
            frame: StoredRect(x: 256, y: 84, width: 224, height: 140),
            zIndex: 2
        )
        let reviewPrompt = Card(
            profileId: avina.id,
            title: "Code Review Prompt",
            cardDescription: "Use before merging Swift or TypeScript pull requests; embeds live Review Rules and Direct Tone.",
            segments: [
                .text("Review this pull request carefully:\n"),
                .reference(CardReference(targetCardId: reviewRules.id)),
                .text("\n"),
                .reference(CardReference(targetCardId: toneClause.id))
            ],
            labelMode: .text,
            backgroundColorHex: ColorPalette.porcelain.backgroundHex,
            foregroundColorHex: ColorPalette.porcelain.foregroundHex,
            colorPresetId: ColorPalette.porcelain.id,
            isDedicatedVisible: true,
            frame: StoredRect(x: 56, y: 252, width: 332, height: 224),
            zIndex: 3
        )
        let archAudit = Card(
            profileId: avina.id,
            title: "Architecture Audit",
            cardDescription: "Deep modularity, coupling, and extensibility evaluation prompt",
            segments: [
                .text("Audit architecture & boundaries:\n"),
                .reference(CardReference(targetCardId: reviewRules.id))
            ],
            labelMode: .text,
            backgroundColorHex: ColorPalette.slate.backgroundHex,
            foregroundColorHex: ColorPalette.slate.foregroundHex,
            colorPresetId: ColorPalette.slate.id,
            isDedicatedVisible: true,
            frame: StoredRect(x: 416, y: 252, width: 256, height: 184),
            zIndex: 4
        )
        let bugTriage = Card(
            profileId: avina.id,
            title: "Root Cause Triage",
            cardDescription: "Step-by-step hypothesis narrowing for production regressions",
            segments: [.text("List top 3 root-cause hypotheses ranked by probability with minimal repro steps.")],
            labelMode: .icon,
            showTitleOnCard: false,
            symbolName: "ladybug",
            backgroundColorHex: ColorPalette.rose.backgroundHex,
            foregroundColorHex: ColorPalette.rose.foregroundHex,
            colorPresetId: ColorPalette.rose.id,
            isDedicatedVisible: true,
            frame: StoredRect(x: 504, y: 84, width: 168, height: 140),
            zIndex: 5
        )
        let releaseNotes = Card(
            profileId: avina.id,
            title: "Release Notes Draft",
            cardDescription: "List-only changelog prompt kept tidy off the canvas",
            segments: [.text("Summarize user-facing changes in clear bullet points.")],
            labelMode: .text,
            backgroundColorHex: ColorPalette.sage.backgroundHex,
            foregroundColorHex: ColorPalette.sage.foregroundHex,
            colorPresetId: ColorPalette.sage.id,
            isDedicatedVisible: false,
            hasBeenDisplayedOnCanvas: false,
            frame: StoredRect(x: 80, y: 500, width: 240, height: 144),
            zIndex: 6
        )
        let perfCheck = Card(
            profileId: avina.id,
            title: "Latency Profiler",
            cardDescription: "Memory, allocation, and main-thread I/O checklist",
            segments: [.text("Identify synchronous main-thread I/O, repeated O(N) scans, and cache misses.")],
            labelMode: .text,
            backgroundColorHex: ColorPalette.midnight.backgroundHex,
            foregroundColorHex: ColorPalette.midnight.foregroundHex,
            colorPresetId: ColorPalette.midnight.id,
            isDedicatedVisible: true,
            frame: StoredRect(x: 416, y: 460, width: 256, height: 168),
            zIndex: 7
        )

        store.insertCardsBulk([reviewRules, toneClause, reviewPrompt, archAudit, bugTriage, releaseNotes, perfCheck])
        return store
    }

    /// Draws a restrained simulated code-editor backdrop behind the translucent overlay so screenshots
    /// demonstrate how the floating canvas sits gracefully above active work.
    @ViewBuilder
    private func simulatedDesktopWrapper<Content: View>(
        darkBackdrop: Bool,
        size: CGSize,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ZStack {
            LinearGradient(
                colors: darkBackdrop
                    ? [Color(red: 0.08, green: 0.10, blue: 0.15), Color(red: 0.12, green: 0.10, blue: 0.18)]
                    : [Color(red: 0.88, green: 0.91, blue: 0.95), Color(red: 0.93, green: 0.91, blue: 0.88)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Subtle simulated working editor window underneath
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Circle().fill(Color.red.opacity(0.6)).frame(width: 10, height: 10)
                    Circle().fill(Color.yellow.opacity(0.6)).frame(width: 10, height: 10)
                    Circle().fill(Color.green.opacity(0.6)).frame(width: 10, height: 10)
                    Text("Codex — Workspace")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(darkBackdrop ? Color.white.opacity(0.45) : Color.black.opacity(0.45))
                        .padding(.leading, 8)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)

                VStack(alignment: .leading, spacing: 12) {
                    ForEach(0..<14, id: \.self) { row in
                        RoundedRectangle(cornerRadius: 4)
                            .fill((darkBackdrop ? Color.white : Color.black).opacity(row % 3 == 0 ? 0.10 : 0.055))
                            .frame(width: CGFloat(240 + (row * 97) % 520), height: 11)
                    }
                }
                .padding(24)
                Spacer()
            }
            .frame(width: size.width - 140, height: size.height - 110)
            .background((darkBackdrop ? Color(white: 0.11) : Color.white).opacity(0.86), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder((darkBackdrop ? Color.white : Color.black).opacity(0.10), lineWidth: 1)
            )

            content()
        }
        .frame(width: size.width, height: size.height)
    }

    private func renderRetinaPNG<V: View>(
        view: V,
        size: CGSize,
        isDarkAppearance: Bool,
        afterInitialLayout: (() -> Void)? = nil,
        to url: URL
    ) throws {
        // Render through a real offscreen NSWindow + NSHostingView at 2x Retina scale so both SwiftUI
        // AND AppKit NSViewRepresentable controls (TextKit 2 NSTextView, NSVisualEffectView, TabView) render faithfully.
        let hostingView = NSHostingView(rootView: view)
        hostingView.frame = NSRect(origin: .zero, size: size)

        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: -4000, y: -4000), size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: isDarkAppearance ? .darkAqua : .aqua)
        window.contentView = hostingView
        window.isOpaque = false
        window.backgroundColor = .clear
        window.orderFront(nil)

        // Allow SwiftUI + AppKit layout and TextKit 2 attachment views to settle, then clear any default first-responder focus
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.25))
        window.makeFirstResponder(nil)
        afterInitialLayout?()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.20))
        hostingView.layoutSubtreeIfNeeded()

        let pixelW = Int(size.width * 2)
        let pixelH = Int(size.height * 2)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelW,
            pixelsHigh: pixelH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            window.orderOut(nil)
            XCTFail("Could not allocate Retina bitmap for \(url.lastPathComponent)")
            return
        }
        rep.size = size
        hostingView.cacheDisplay(in: hostingView.bounds, to: rep)
        window.orderOut(nil)

        guard let png = rep.representation(using: .png, properties: [:]) else {
            XCTFail("Failed to encode PNG for \(url.lastPathComponent)")
            return
        }
        try png.write(to: url, options: .atomic)
    }
}

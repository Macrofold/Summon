import Foundation

/// Curated built-in Starter Board template bundled as a validated `.summon.json` file (`EXP10`, `OQ-FLOW-05`).
public struct StarterBoardDescriptor: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let filename: String
    public let title: String
    public let audience: String
    public let summary: String
    public let symbolName: String
    public let accentHex: String
    public let themeId: String

    public init(
        id: String,
        filename: String,
        title: String,
        audience: String,
        summary: String,
        symbolName: String,
        accentHex: String,
        themeId: String = ThemeCatalog.defaultThemeId
    ) {
        self.id = id
        self.filename = filename
        self.title = title
        self.audience = audience
        self.summary = summary
        self.symbolName = symbolName
        self.accentHex = accentHex
        self.themeId = themeId
    }
}

public enum StarterBoardCatalog {
    public static let allBoards: [StarterBoardDescriptor] = [
        StarterBoardDescriptor(
            id: "builder-command-center",
            filename: "builder-command-center.summon.json",
            title: "Builder · Command Center",
            audience: "Developers & Builders",
            summary: "Review a PR in a worktree, Ask the repo, @Conventions-backed Implement a feature prompt, Dev Server, Local preview, and Release checklist.",
            symbolName: "chevron.left.forwardslash.chevron.right",
            accentHex: "#2B5BFF",
            themeId: "gridline"
        ),
        StarterBoardDescriptor(
            id: "life-game-plan",
            filename: "life-game-plan.summon.json",
            title: "Life · Game Plan",
            audience: "Daily Focus & Personal",
            summary: "Today calendar, To-do & Groceries checklists, Family details scratchpad, For forms snippet, Summer photos drop shelf, and Dinner ideas AI chat.",
            symbolName: "sun.max",
            accentHex: "#D9480F",
            themeId: "golden-hour"
        ),
        StarterBoardDescriptor(
            id: "marketer-brand-voice",
            filename: "marketer-brand-voice.summon.json",
            title: "Marketer · Brand Voice",
            audience: "Marketers & Growth",
            summary: "Composable @Voice library (Everyday, Social, Incident), Rewrite in our voice & Subject Lines AI tasks, Campaign brief presets, Launch checklist & Logos.",
            symbolName: "megaphone",
            accentHex: "#2747F5",
            themeId: "billboard"
        ),
        StarterBoardDescriptor(
            id: "designer-taste-studio",
            filename: "designer-taste-studio.summon.json",
            title: "Designer · Taste Studio",
            audience: "Designers & Art Directors",
            summary: "Locked Brand palette & Type pairing tables, Logo files drop shelf, Critique this layout AI task, Name this colour chat, Print-ready checklist & Figma.",
            symbolName: "paintpalette",
            accentHex: "#3D3BF3",
            themeId: "gallery"
        ),
        StarterBoardDescriptor(
            id: "seller-talk-tracks",
            filename: "seller-talk-tracks.summon.json",
            title: "Seller · Talk Tracks",
            audience: "Sales & Account Execs",
            summary: "Pin-ready Talk track, Prep for call macro, Discovery checklist, My Zoom link, Research a company & Summarise notes AI tasks, Follow-up presets & Deck.",
            symbolName: "phone.fill",
            accentHex: "#1F5FE0",
            themeId: "daylight"
        ),
        StarterBoardDescriptor(
            id: "writer-quiet-page",
            filename: "writer-quiet-page.summon.json",
            title: "Writer · Quiet Page",
            audience: "Writers & Editors",
            summary: "@House voice-linked Polish paragraph, Find the word AI chat, Synonyms by tone, Outline & Lines I am saving scratchpads, locked Style sheet & Revisions.",
            symbolName: "pencil.line",
            accentHex: "#B5573A",
            themeId: "quiet-page"
        ),
        StarterBoardDescriptor(
            id: "leader-next-decision",
            filename: "leader-next-decision.summon.json",
            title: "Leader · Next Decision",
            audience: "Leaders & Execs",
            summary: "Today calendar, pin-ready Top 3 this week, Decision log, Summarise this thread & Argue the other side AI tasks, Before I decide, Weekly update & Board pack.",
            symbolName: "compass.drawing",
            accentHex: "#A8831C",
            themeId: "compass"
        ),
        StarterBoardDescriptor(
            id: "gamer-quest-log",
            filename: "gamer-quest-log.summon.json",
            title: "Gamer · Quest Log",
            audience: "Gamers & Tabletop GMs",
            summary: "Boss wiki & Crafting recipes browsers, What is a good build? AI chat, Boss weakness task, Run notes, Before the Spire checklist, Materials & LFG snippet.",
            symbolName: "gamecontroller",
            accentHex: "#C54B12",
            themeId: "elemental"
        ),
    ]

    public static func templateURL(for board: StarterBoardDescriptor, bundle: Bundle = .main) -> URL? {
        let stem = board.filename.replacingOccurrences(of: ".summon.json", with: "")
        if let url = bundle.url(forResource: stem, withExtension: "summon.json", subdirectory: "StarterBoards") {
            return url
        }
        if let folderURL = bundle.url(forResource: "StarterBoards", withExtension: nil) {
            let candidate = folderURL.appendingPathComponent(board.filename)
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        // Fallback for direct source runs / unit test harnesses
        let sourceCandidate = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/StarterBoards/\(board.filename)")
        if FileManager.default.fileExists(atPath: sourceCandidate.path) {
            return sourceCandidate
        }
        return nil
    }

    public static func loadValidatedPayload(
        for board: StarterBoardDescriptor,
        bundle: Bundle = .main
    ) throws -> ValidatedImportPayload {
        guard let url = templateURL(for: board, bundle: bundle) else {
            throw WorkspaceExchangeError.unreadableFile("Bundled starter board ‘\(board.filename)’ could not be located.")
        }
        let data = try Data(contentsOf: url)
        return try WorkspaceExchangeService.inspectImportData(data)
    }

    /// Loads the `.summon.json` starter board and stages any embedded images/vault files off `@MainActor`,
    /// then commits the validated workspace on `@MainActor` without blocking the floating overlay UI.
    @MainActor
    public static func installStarterBoardAsync(
        _ board: StarterBoardDescriptor,
        into store: CanvasStore,
        bundle: Bundle = .main,
        applyBoardTheme: Bool = false
    ) async -> Result<ImportCommitResult, Error> {
        let imageStore = store.imageStore
        let preparedResult: Result<(ValidatedImportPayload, StagedImportAssets), Error> = await Task.detached(priority: .userInitiated) {
            do {
                let payload = try loadValidatedPayload(for: board, bundle: bundle)
                let stagedImages = WorkspaceExchangeService.stageEmbeddedImages(payload.envelope.embeddedAssets, into: imageStore)
                let stagedVault = WorkspaceExchangeService.stageEmbeddedVaultAssets(payload.envelope.embeddedVaultAssets, into: imageStore)
                let mergedStaged = StagedImportAssets(
                    assetIdRemap: stagedImages.assetIdRemap.merging(stagedVault.assetIdRemap) { _, newer in newer },
                    importedCount: stagedImages.importedCount + stagedVault.importedCount,
                    skippedCount: stagedImages.skippedCount + stagedVault.skippedCount
                )
                return .success((payload, mergedStaged))
            } catch {
                return .failure(error)
            }
        }.value

        switch preparedResult {
        case .failure(let error):
            store.errorBanner = error.localizedDescription
            return .failure(error)
        case .success(let (payload, mergedStaged)):
            do {
                let result = try store.commitValidatedImport(
                    payload,
                    options: ImportOptions(mode: .importAsNewProfiles, importCustomThemes: true, applyImportedActiveTheme: false),
                    stagedAssets: mergedStaged
                )
                if applyBoardTheme {
                    store.updateTheme(id: board.themeId)
                }
                store.markOnboardingCompleted()
                store.isStarterBoardsGalleryOpen = false
                store.showToast("Installed “\(board.title)” (\(result.importedCardCount) cards)")
                return .success(result)
            } catch {
                store.errorBanner = error.localizedDescription
                return .failure(error)
            }
        }
    }

    @MainActor
    public static func installStarterBoard(
        _ board: StarterBoardDescriptor,
        into store: CanvasStore,
        bundle: Bundle = .main,
        applyBoardTheme: Bool = false
    ) -> Result<ImportCommitResult, Error> {
        do {
            let payload = try loadValidatedPayload(for: board, bundle: bundle)
            let stagedImages = WorkspaceExchangeService.stageEmbeddedImages(payload.envelope.embeddedAssets, into: store.imageStore)
            let stagedVault = WorkspaceExchangeService.stageEmbeddedVaultAssets(payload.envelope.embeddedVaultAssets, into: store.imageStore)
            let mergedStaged = StagedImportAssets(
                assetIdRemap: stagedImages.assetIdRemap.merging(stagedVault.assetIdRemap) { _, newer in newer },
                importedCount: stagedImages.importedCount + stagedVault.importedCount,
                skippedCount: stagedImages.skippedCount + stagedVault.skippedCount
            )
            let result = try store.commitValidatedImport(
                payload,
                options: ImportOptions(mode: .importAsNewProfiles, importCustomThemes: true, applyImportedActiveTheme: false),
                stagedAssets: mergedStaged
            )
            if applyBoardTheme {
                store.updateTheme(id: board.themeId)
            }
            store.markOnboardingCompleted()
            store.isStarterBoardsGalleryOpen = false
            store.showToast("Installed “\(board.title)” (\(result.importedCardCount) cards)")
            return .success(result)
        } catch {
            store.errorBanner = error.localizedDescription
            return .failure(error)
        }
    }
}

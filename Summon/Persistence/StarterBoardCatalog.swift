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

    public init(
        id: String,
        filename: String,
        title: String,
        audience: String,
        summary: String,
        symbolName: String,
        accentHex: String
    ) {
        self.id = id
        self.filename = filename
        self.title = title
        self.audience = audience
        self.summary = summary
        self.symbolName = symbolName
        self.accentHex = accentHex
    }
}

public enum StarterBoardCatalog {
    public static let allBoards: [StarterBoardDescriptor] = [
        StarterBoardDescriptor(
            id: "ai-coding-cockpit",
            filename: "ai-coding-cockpit.summon.json",
            title: "AI Coding Cockpit",
            audience: "AI Developers & Builders",
            summary: "Composable @Persona + @CodingRules prompts, Review Focus checklist, AI Worktree Task, Quick Repo Chat, Dev Server terminal & localhost preview.",
            symbolName: "cpu",
            accentHex: "#3B82F6"
        ),
        StarterBoardDescriptor(
            id: "visual-focus-daily-desk",
            filename: "visual-focus-daily-desk.summon.json",
            title: "Visual Focus & Daily Desk",
            audience: "Visual Thinkers & Knowledge Workers",
            summary: "Pin-ready Today's Top 3 checklist, Quick Brain Dump scratchpad, composable End-of-Day Summary, smart date follow-ups & keyboard cheat sheet.",
            symbolName: "sun.max",
            accentHex: "#F59E0B"
        ),
        StarterBoardDescriptor(
            id: "designer-creator-brand-kit",
            filename: "designer-creator-brand-kit.summon.json",
            title: "Designer & Creator Brand Kit",
            audience: "Designers, Creators & Agencies",
            summary: "Locked Brand Color Tokens table, 1-click hex cards, Brand Assets File Board, tone-selectable client replies & Start Design Review macro.",
            symbolName: "paintpalette",
            accentHex: "#EC4899"
        ),
        StarterBoardDescriptor(
            id: "indie-builder-founder-desk",
            filename: "indie-builder-founder-desk.summon.json",
            title: "Indie Builder & Founder Desk",
            audience: "Founders, PMs & Solopreneurs",
            summary: "Resettable Launch Checklist, composable Support Replies, clipboard GitHub Issue opener, Weekly Wins scratchpad & AI Polish Paragraph.",
            symbolName: "rocket",
            accentHex: "#14B8A6"
        ),
        StarterBoardDescriptor(
            id: "tabletop-gm-screen",
            filename: "tabletop-gm-screen.summon.json",
            title: "Tabletop GM Screen",
            audience: "Game Masters & Worldbuilders",
            summary: "Locked Rules Quick-Ref table, live Session Notes scratchpad, NPC Generator with presets, Session Prep checklist & World Map drop shelf.",
            symbolName: "die.face.5",
            accentHex: "#8B5CF6"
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
        bundle: Bundle = .main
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
        bundle: Bundle = .main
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

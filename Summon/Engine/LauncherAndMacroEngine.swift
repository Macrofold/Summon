import Foundation
import AppKit
import Observation

// MARK: - Launcher Execution Engine (`EXP04`, `OQ-CARD-06`)

public enum LauncherExecutionError: LocalizedError, Equatable, Sendable {
    case blockedScheme(String)
    case invalidTarget(String)
    case launchFailed(String)

    public var errorDescription: String? {
        switch self {
        case .blockedScheme(let scheme):
            return "Blocked unsafe URL scheme ‘\(scheme):’."
        case .invalidTarget(let msg):
            return msg
        case .launchFailed(let msg):
            return msg
        }
    }
}

public enum LauncherExecutor {
    public static let blockedURLSchemes: Set<String> = ["javascript", "vbscript", "data"]

    /// Validates that a URL/deep link target is safe (blocks `javascript:`, `vbscript:`, `data:`, and `file:` in URL mode).
    public static func validateURLTarget(_ raw: String) -> Result<URL, LauncherExecutionError> {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.invalidTarget("Launcher URL target is empty."))
        }
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), !scheme.isEmpty else {
            return .failure(.invalidTarget("Invalid URL or deep link: \(trimmed)"))
        }
        if blockedURLSchemes.contains(scheme) || scheme == "file" {
            return .failure(.blockedScheme(scheme))
        }
        return .success(url)
    }

    @MainActor
    public static func execute(
        card: Card,
        payload: LauncherPayload,
        renderedTarget: String,
        renderedShortcutInput: String,
        store: CanvasStore,
        onUnpinAll: (() -> Void)? = nil
    ) async -> Result<String, LauncherExecutionError> {
        switch payload.kind {
        case .url:
            switch validateURLTarget(renderedTarget) {
            case .failure(let err):
                return .failure(err)
            case .success(let url):
                let opened = NSWorkspace.shared.open(url)
                return opened
                    ? .success("Launched \(card.displayTitle)")
                    : .failure(.launchFailed("macOS could not open \(url.absoluteString)."))
            }

        case .openTarget:
            let trimmed = renderedTarget.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return .failure(.invalidTarget("Open target path is empty."))
            }
            let expanded = (trimmed as NSString).expandingTildeInPath
            // Prefer security-scoped bookmark stored when the user picked the file/folder via NSOpenPanel (essential under MAS App Sandbox!)
            var targetURL = URL(fileURLWithPath: expanded)
            var usedBookmark = false
            if let b64 = store.localCardOverrides[card.id]?.bookmarksByKey["launcherTarget"],
               let bookmarkData = Data(base64Encoded: b64) {
                var stale = false
                #if DIRECT_DISTRIBUTION
                let resolveOpts: URL.BookmarkResolutionOptions = []
                #else
                let resolveOpts: URL.BookmarkResolutionOptions = [.withSecurityScope]
                #endif
                if let resolved = try? URL(resolvingBookmarkData: bookmarkData, options: resolveOpts, relativeTo: nil, bookmarkDataIsStale: &stale) {
                    let resolvedNorm = TerminalPathNormalizer.normalizeForStorage(resolved.path)
                    if resolvedNorm == TerminalPathNormalizer.normalizeForStorage(expanded) {
                        targetURL = resolved
                        usedBookmark = true
                        if stale {
                            let accessed = resolved.startAccessingSecurityScopedResource()
                            #if DIRECT_DISTRIBUTION
                            let createOpts: URL.BookmarkCreationOptions = []
                            #else
                            let createOpts: URL.BookmarkCreationOptions = [.withSecurityScope]
                            #endif
                            if let fresh = try? resolved.bookmarkData(options: createOpts, includingResourceValuesForKeys: nil, relativeTo: nil) {
                                store.setLocalBookmark(cardId: card.id, itemKey: "launcherTarget", bookmarkBase64: fresh.base64EncodedString())
                            }
                            if accessed { resolved.stopAccessingSecurityScopedResource() }
                        }
                    }
                }
            }
            let accessed = usedBookmark ? targetURL.startAccessingSecurityScopedResource() : false
            guard FileManager.default.fileExists(atPath: targetURL.path) else {
                if accessed { targetURL.stopAccessingSecurityScopedResource() }
                return .failure(.launchFailed("Path not found on this Mac: \(trimmed)"))
            }
            let resolvedURL = targetURL
            let openErr: Error? = await withCheckedContinuation { continuation in
                NSWorkspace.shared.open(resolvedURL, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                    if accessed { resolvedURL.stopAccessingSecurityScopedResource() }
                    continuation.resume(returning: error)
                }
            }
            if let openErr {
                return .failure(.launchFailed("macOS could not open \(trimmed): \(openErr.localizedDescription)"))
            }
            return .success("Opened \(targetURL.lastPathComponent)")

        case .appleShortcut:
            let name = renderedTarget.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                return .failure(.invalidTarget("Apple Shortcut name is empty."))
            }
            #if DIRECT_DISTRIBUTION
            // Run `/usr/bin/shortcuts run <name>` off `@MainActor`, draining stderr asynchronously with a 30 s timeout (`OQ-CARD-06`)
            return await Task.detached(priority: .userInitiated) {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
                proc.arguments = ["run", name]
                let stdinPipe = Pipe()
                let stderrPipe = Pipe()
                proc.standardInput = stdinPipe
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = stderrPipe
                final class LockedStderrBuffer: @unchecked Sendable {
                    private let lock = NSLock()
                    private var data = Data()
                    func append(_ chunk: Data) {
                        lock.lock()
                        if data.count < 64 * 1024 { data.append(chunk) }
                        lock.unlock()
                    }
                    func stringValue() -> String {
                        lock.lock()
                        defer { lock.unlock() }
                        return String(data: data, encoding: .utf8)?
                            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    }
                }
                let stderrBox = LockedStderrBuffer()
                stderrPipe.fileHandleForReading.readabilityHandler = { handle in
                    let chunk = handle.availableData
                    guard !chunk.isEmpty else { return }
                    stderrBox.append(chunk)
                }
                do {
                    try proc.run()
                    if let data = renderedShortcutInput.data(using: .utf8), !data.isEmpty {
                        try? stdinPipe.fileHandleForWriting.write(contentsOf: data)
                    }
                    try? stdinPipe.fileHandleForWriting.close()

                    let deadline = Date().addingTimeInterval(30)
                    while proc.isRunning && Date() < deadline {
                        try? await Task.sleep(nanoseconds: 50_000_000)
                    }
                    let didTimeout = proc.isRunning
                    if didTimeout {
                        proc.terminate()
                        try? await Task.sleep(nanoseconds: 200_000_000)
                    }
                    stderrPipe.fileHandleForReading.readabilityHandler = nil
                    stderrBox.append(stderrPipe.fileHandleForReading.readDataToEndOfFile())
                    let errStr = stderrBox.stringValue()

                    if didTimeout {
                        return .failure(.launchFailed("Shortcut ‘\(name)’ timed out after 30 seconds."))
                    }
                    if proc.terminationStatus == 0 {
                        return .success("Ran shortcut ‘\(name)’")
                    }
                    return .failure(.launchFailed(errStr.isEmpty ? "Shortcut ‘\(name)’ exited with code \(proc.terminationStatus)." : errStr))
                } catch {
                    stderrPipe.fileHandleForReading.readabilityHandler = nil
                    return .failure(.launchFailed(error.localizedDescription))
                }
            }.value
            #else
            // 100% App-Sandbox compliant URL scheme handoff (`OQ-CARD-06`)
            var comps = URLComponents(string: "shortcuts://run-shortcut")!
            var items = [URLQueryItem(name: "name", value: name)]
            if !renderedShortcutInput.isEmpty {
                items.append(URLQueryItem(name: "input", value: "text"))
                items.append(URLQueryItem(name: "text", value: renderedShortcutInput))
            }
            comps.queryItems = items
            guard let url = comps.url, NSWorkspace.shared.open(url) else {
                return .failure(.launchFailed("Could not open Shortcuts for ‘\(name)’."))
            }
            return .success("Triggered shortcut ‘\(name)’")
            #endif

        case .systemPreset:
            let preset = renderedTarget.trimmingCharacters(in: .whitespacesAndNewlines)
            if preset.hasPrefix("switch_profile:") {
                let rawId = String(preset.dropFirst("switch_profile:".count))
                if let uuid = UUID(uuidString: rawId), store.profiles.contains(where: { $0.id == uuid }) {
                    store.switchProfile(to: uuid)
                    return .success("Switched profile")
                }
                return .failure(.invalidTarget("Target profile not found."))
            }
            if preset == "unpin_all" {
                onUnpinAll?()
                return .success("Unpinned all floating cards")
            }
            if preset == "clear_clipboard" {
                NSPasteboard.general.clearContents()
                return .success("Clipboard cleared")
            }
            if preset == "copy_datetime" {
                let stamp = ISO8601DateFormatter().string(from: Date())
                _ = store.clipboard.publishPlainText(stamp)
                return .success("Copied \(stamp)")
            }
            return .failure(.invalidTarget("Unknown workspace preset: \(preset)"))
        }
    }
}

// MARK: - Composable Macro Execution Engine (`EXP04`, `OQ-CARD-05`)

public enum MacroPreflightError: LocalizedError, Equatable, Sendable {
    case cycleDetected([String])
    case stepLimitExceeded(maxSteps: Int)
    case emptyMacro

    public var errorDescription: String? {
        switch self {
        case .cycleDetected(let chain):
            return "Circular Macro detected: \(chain.joined(separator: " → "))."
        case .stepLimitExceeded(let maxSteps):
            return "Macro exceeds the \(maxSteps)-step safety limit."
        case .emptyMacro:
            return "This Macro has no steps configured."
        }
    }
}

public struct MacroRunProgress: Equatable, Sendable {
    public let macroCardId: UUID
    public var currentStepIndex: Int
    public var totalSteps: Int
    public var currentStepLabel: String
    public var completedSteps: Int
    public var errors: [String]
}

@MainActor
@Observable
public final class MacroExecutionEngine {
    public static let maxFlattenedSteps = 25

    public private(set) var activeRunsByCardId: [UUID: MacroRunProgress] = [:]
    @ObservationIgnored private var activeTasksByCardId: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private weak var runtimeRegistry: ActiveCardRuntimeRegistry?

    public init(runtimeRegistry: ActiveCardRuntimeRegistry? = nil) {
        self.runtimeRegistry = runtimeRegistry
    }

    public func bindRuntimeRegistry(_ registry: ActiveCardRuntimeRegistry) {
        self.runtimeRegistry = registry
    }

    /// Static preflight (`OQ-CARD-05`): iteratively expands nested Macros, blocks cycles, and enforces `≤ 25` steps.
    public static func flattenSteps(
        rootCardId: UUID,
        snapshot: [UUID: Card]
    ) -> Result<[MacroStep], MacroPreflightError> {
        guard let root = snapshot[rootCardId],
              let rootPayload = root.typePayload.macroPayload,
              !rootPayload.steps.isEmpty else {
            return .failure(.emptyMacro)
        }

        var flattened: [MacroStep] = []
        var stack: [(cardId: UUID, title: String, steps: [MacroStep], idx: Int)] = [
            (root.id, root.title, rootPayload.steps, 0)
        ]
        var activeIds: Set<UUID> = [root.id]

        while !stack.isEmpty {
            let lastIdx = stack.count - 1
            if stack[lastIdx].idx >= stack[lastIdx].steps.count {
                let finished = stack.removeLast()
                activeIds.remove(finished.cardId)
                continue
            }

            let step = stack[lastIdx].steps[stack[lastIdx].idx]
            stack[lastIdx].idx += 1

            if step.kind == .card, let targetId = step.targetCardId,
               let target = snapshot[targetId], target.cardType == .macro {
                if activeIds.contains(target.id) {
                    let chain = stack.map(\.title) + [target.title]
                    return .failure(.cycleDetected(chain))
                }
                if let nestedSteps = target.typePayload.macroPayload?.steps {
                    activeIds.insert(target.id)
                    stack.append((target.id, target.title, nestedSteps, 0))
                }
                continue
            }

            flattened.append(step)
            if flattened.count > maxFlattenedSteps {
                return .failure(.stepLimitExceeded(maxSteps: maxFlattenedSteps))
            }
        }

        guard !flattened.isEmpty else { return .failure(.emptyMacro) }
        return .success(flattened)
    }

    /// Collects a synthetic combined template containing all interactive `{{placeholders}}` across every flattened step
    /// so the user fills ONE unified `InlineMergeTagFiller` up front before Step 1 runs!
    public static func combinedPlaceholderTemplate(
        steps: [MacroStep],
        snapshot: [UUID: Card],
        ownerProfileId: UUID,
        runtimeOutputs: RuntimeOutputSnapshot
    ) -> String {
        var parts: [String] = []
        for step in steps where step.kind == .card {
            guard let tid = step.targetCardId, let card = snapshot[tid] else { continue }
            guard !card.typePayload.disablePlaceholders else { continue }
            switch card.cardType {
            case .snippet, .aiTask:
                if case .success(let text) = ReferenceResolver.resolveCard(
                    cardId: tid,
                    ownerProfileId: ownerProfileId,
                    snapshot: snapshot,
                    runtimeOutputs: runtimeOutputs,
                    escapeUntrustedPlaceholders: true
                ) {
                    parts.append(text)
                } else {
                    // If a step references an un-run upstream @AITask, still collect its own text segments
                    // so interactive {{placeholders}} on downstream steps are never dropped!
                    let segs: [ContentSegment] = card.cardType == .aiTask
                        ? (card.typePayload.aiTaskPayload?.promptSegments ?? [])
                        : card.segments
                    let fallbackText = segs.compactMap { seg -> String? in
                        if case .text(let s) = seg { return s }
                        return nil
                    }.joined()
                    if !fallbackText.isEmpty {
                        parts.append(fallbackText)
                    }
                }
            case .terminal:
                parts.append(card.terminalCommand)
            case .browser:
                parts.append(card.browserURL)
            case .launcher:
                if let lp = card.typePayload.launcherPayload {
                    parts.append(lp.target)
                    if !lp.shortcutInputSegments.isEmpty,
                       case .success(let txt) = ReferenceResolver.resolveSelection(
                           segments: lp.shortcutInputSegments,
                           sourceCardId: tid,
                           sourceCardTitle: card.title,
                           ownerProfileId: ownerProfileId,
                           snapshot: snapshot,
                           runtimeOutputs: runtimeOutputs,
                           escapeUntrustedPlaceholders: true
                       ) {
                        parts.append(txt)
                    }
                }
            default:
                break
            }
        }
        return parts.joined(separator: "\n")
    }

    public func stop(macroCardId: UUID) {
        activeTasksByCardId.removeValue(forKey: macroCardId)?.cancel()
        activeRunsByCardId.removeValue(forKey: macroCardId)
        runtimeRegistry?.clearState(for: macroCardId)
    }

    public func stopAll() {
        for task in activeTasksByCardId.values { task.cancel() }
        activeTasksByCardId.removeAll()
        for id in activeRunsByCardId.keys { runtimeRegistry?.clearState(for: id) }
        activeRunsByCardId.removeAll()
    }

    public func execute(
        macroCard: Card,
        flattenedSteps: [MacroStep],
        placeholderValues: [String: String],
        placeholderContext: PlaceholderContext,
        store: CanvasStore
    ) {
        guard activeTasksByCardId[macroCard.id] == nil else { return }
        let payload = macroCard.typePayload.macroPayload ?? MacroPayload()

        // Detect direct & transitive downstream `@AITask` dependencies to auto-force `.wait` mode where needed
        var waitedAITaskIds = Set<UUID>()
        for (idx, step) in flattenedSteps.enumerated() where step.kind == .card {
            guard let tid = step.targetCardId, let aiCard = store.cardsById[tid], aiCard.cardType == .aiTask else { continue }
            for downstream in flattenedSteps[(idx + 1)...] where downstream.kind == .card {
                guard let dtid = downstream.targetCardId else { continue }
                if ReferenceGraph.canReach(from: dtid, destination: tid, in: aiCard.profileId, cardsById: store.cardsById) {
                    waitedAITaskIds.insert(tid)
                    break
                }
            }
        }

        activeRunsByCardId[macroCard.id] = MacroRunProgress(
            macroCardId: macroCard.id,
            currentStepIndex: 0,
            totalSteps: flattenedSteps.count,
            currentStepLabel: "Starting…",
            completedSteps: 0,
            errors: []
        )
        runtimeRegistry?.setState(.running, for: macroCard.id)

        let task = Task { @MainActor [weak self, weak store] in
            guard let self, let store else { return }
            defer {
                self.activeTasksByCardId.removeValue(forKey: macroCard.id)
                self.activeRunsByCardId.removeValue(forKey: macroCard.id)
                self.runtimeRegistry?.clearState(for: macroCard.id)
            }

            var errors: [String] = []
            for (index, step) in flattenedSteps.enumerated() {
                if Task.isCancelled { break }
                let label = self.stepLabel(step, store: store)
                self.activeRunsByCardId[macroCard.id] = MacroRunProgress(
                    macroCardId: macroCard.id,
                    currentStepIndex: index,
                    totalSteps: flattenedSteps.count,
                    currentStepLabel: label,
                    completedSteps: index,
                    errors: errors
                )

                let stepError = await self.runStep(
                    step,
                    isLastStep: index == flattenedSteps.count - 1,
                    forceWaitAI: step.targetCardId.map { waitedAITaskIds.contains($0) } ?? false,
                    placeholderValues: placeholderValues,
                    placeholderContext: placeholderContext,
                    store: store
                )
                if let stepError {
                    errors.append("\(label): \(stepError)")
                    if payload.errorPolicy == .stopOnError {
                        store.errorBanner = "Macro stopped on step \(index + 1): \(stepError)"
                        return
                    }
                }
            }

            if !Task.isCancelled {
                if errors.isEmpty {
                    store.showToast("Macro “\(macroCard.displayTitle)” completed (\(flattenedSteps.count) steps)")
                    if payload.dismissOverlayOnComplete {
                        store.onDismissOverlayForLaunch?()
                    }
                } else {
                    store.errorBanner = "Macro finished with \(errors.count) warning(s): \(errors.first ?? "")"
                    store.showToast("Macro finished with \(errors.count) warning(s)")
                }
            }
        }
        activeTasksByCardId[macroCard.id] = task
    }

    private func runStep(
        _ step: MacroStep,
        isLastStep: Bool,
        forceWaitAI: Bool,
        placeholderValues: [String: String],
        placeholderContext: PlaceholderContext,
        store: CanvasStore
    ) async -> String? {
        func render(_ template: String, dialect: PlaceholderShellDialect = .posix) -> String {
            var ctx = placeholderContext
            ctx.shellDialect = dialect
            let doc = PlaceholderEngine.parse(template)
            return PlaceholderEngine.render(document: doc, values: placeholderValues, context: ctx)
        }

        switch step.kind {
        case .delay:
            let secs = max(0.5, min(30.0, step.delaySeconds))
            try? await Task.sleep(nanoseconds: UInt64(secs * 1_000_000_000))
            return nil

        case .switchProfile:
            if let pid = step.targetProfileId, store.profiles.contains(where: { $0.id == pid }) {
                store.switchProfile(to: pid)
                return nil
            }
            return "Target profile not found."

        case .pinToggle:
            guard let tid = step.targetCardId else { return "Missing target card." }
            switch step.pinAction {
            case .pin:
                if let pin = store.onPinCard {
                    pin(tid)
                } else {
                    store.onTogglePinCard?(tid)
                }
            case .unpin:
                if let unpin = store.onUnpinCard {
                    unpin(tid)
                } else {
                    store.onTogglePinCard?(tid)
                }
            }
            return nil

        case .card:
            guard let tid = step.targetCardId, let card = store.cardsById[tid] else {
                return "Referenced card not found."
            }
            switch card.cardType {
            case .snippet:
                let snap = store.buildRuntimeOutputSnapshot()
                let shouldEscape = !store.isPlaceholdersDisabled(for: card)
                switch ReferenceResolver.resolveCard(
                    cardId: tid,
                    ownerProfileId: card.profileId,
                    snapshot: store.cardsById,
                    runtimeOutputs: snap,
                    escapeUntrustedPlaceholders: shouldEscape
                ) {
                case .success(let raw):
                    let final = store.isPlaceholdersDisabled(for: card) ? raw : render(raw)
                    _ = store.clipboard.publishPlainText(final)
                    if isLastStep && AutoPasteService.isAutoPasteActive(settingEnabled: store.settings.autoPasteEnabled) {
                        if let dismissAndPaste = store.onDismissAndAutoPaste {
                            dismissAndPaste()
                        } else {
                            AutoPasteService.pasteIntoPreviousApp(store.previousFrontmostAppProvider?())
                        }
                    }
                    return nil
                case .failure(let err):
                    return err.localizedDescription
                }

            case .terminal:
                #if DIRECT_DISTRIBUTION
                let cfg = store.effectiveTerminalConfig(for: card)
                let cmd = store.isPlaceholdersDisabled(for: card) ? card.terminalCommand : render(card.terminalCommand, dialect: .posix)
                store.terminalManager.runConfiguredCommandIfIdle(
                    for: card,
                    workingDirectoryOverride: cfg.effectiveDirectory,
                    commandOverride: cmd
                )
                return nil
                #else
                return "Terminal execution requires Summon Direct (skipped “\(card.title.isEmpty ? "Terminal" : card.title)” in Mac App Store edition)."
                #endif

            case .browser:
                switch step.browserAction {
                case .open:
                    let url = store.isPlaceholdersDisabled(for: card) ? card.browserURL : render(card.browserURL)
                    store.expandBrowser(card: card, urlOverride: url)
                case .minimize:
                    store.minimizeBrowser(cardId: card.id)
                case .close:
                    store.closeBrowser(cardId: card.id)
                }
                return nil

            case .checklist:
                if var cp = card.typePayload.checklistPayload {
                    for i in cp.items.indices {
                        cp.items[i].isChecked = cp.items[i].defaultChecked
                        cp.items[i].updatedAtMs = Int64(Date().timeIntervalSince1970 * 1000)
                    }
                    store.updateCardTypePayload(cardId: card.id, typePayload: .checklist(cp))
                }
                return nil

            case .launcher:
                let lp = card.typePayload.launcherPayload ?? LauncherPayload()
                let disabled = store.isPlaceholdersDisabled(for: card)
                let renderedTarget = disabled ? lp.target : render(lp.target)
                let renderedInput: String
                if !lp.shortcutInputSegments.isEmpty,
                   case .success(let rawInput) = ReferenceResolver.resolveSelection(
                       segments: lp.shortcutInputSegments,
                       sourceCardId: card.id,
                       sourceCardTitle: card.title,
                       ownerProfileId: card.profileId,
                       snapshot: store.cardsById,
                       runtimeOutputs: store.buildRuntimeOutputSnapshot(),
                       escapeUntrustedPlaceholders: !disabled
                   ) {
                    renderedInput = disabled ? rawInput : render(rawInput)
                } else {
                    renderedInput = ""
                }
                let res = await LauncherExecutor.execute(
                    card: card,
                    payload: lp,
                    renderedTarget: renderedTarget,
                    renderedShortcutInput: renderedInput,
                    store: store,
                    onUnpinAll: store.onUnpinAllCards
                )
                if case .failure(let err) = res { return err.localizedDescription }
                return nil

            case .aiTask:
                let snap = store.buildRuntimeOutputSnapshot()
                let shouldEscape = !store.isPlaceholdersDisabled(for: card)
                guard case .success(let rawPrompt) = ReferenceResolver.resolveCard(
                    cardId: card.id,
                    ownerProfileId: card.profileId,
                    snapshot: store.cardsById,
                    runtimeOutputs: snap,
                    escapeUntrustedPlaceholders: shouldEscape
                ) else {
                    return "Failed to resolve AI Task prompt."
                }
                let prompt = store.isPlaceholdersDisabled(for: card) ? rawPrompt : render(rawPrompt)
                let dirOverride = store.localCardOverrides[card.id]?.terminalDirectoryOverride
                store.aiTaskManager.startRun(card: card, resolvedPrompt: prompt, workingDirectoryOverride: dirOverride)
                if forceWaitAI || step.aiRunMode == .wait {
                    var openedForApproval = false
                    // Wait until task transitions out of running/needsInput or Macro is cancelled
                    while !Task.isCancelled {
                        let st = store.aiTaskManager.state(for: card.id).status
                        if st == .needsInput && !openedForApproval {
                            openedForApproval = true
                            store.aiTaskManager.openResultWindow(for: card.id)
                            _ = store.focusSurface(.aiTaskWindow(card.id))
                            store.onRequestShowOverlayInteractive?()
                        }
                        if st == .completed { return nil }
                        if st == .failed { return store.aiTaskManager.state(for: card.id).errorMessage ?? "AI Task failed." }
                        if st == .idle { return "AI Task was stopped before completion." }
                        try? await Task.sleep(nanoseconds: 150_000_000)
                    }
                    if Task.isCancelled {
                        store.aiTaskManager.stopRun(cardId: card.id)
                    }
                }
                return nil

            case .aiChat:
                let dirOverride = store.localCardOverrides[card.id]?.terminalDirectoryOverride
                store.aiTaskManager.openChatSession(for: card, workingDirectoryOverride: dirOverride)
                _ = store.focusSurface(.aiTaskWindow(card.id))
                store.onRequestShowOverlayInteractive?()
                return nil

            case .scratchpad, .fileBoard:
                return "“\(card.title.isEmpty ? card.cardType.displayName : card.title)” (\(card.cardType.displayName)) is a passive canvas card and cannot be run as a Macro step."

            default:
                return nil
            }
        }
    }

    private func stepLabel(_ step: MacroStep, store: CanvasStore) -> String {
        switch step.kind {
        case .delay: return "Wait \(String(format: "%.1fs", step.delaySeconds))"
        case .switchProfile:
            let name = store.profiles.first(where: { $0.id == step.targetProfileId })?.name ?? "Profile"
            return "Switch to \(name)"
        case .pinToggle:
            let name = step.targetCardId.flatMap { store.cardsById[$0]?.displayTitle } ?? "Card"
            return "\(step.pinAction == .pin ? "Pin" : "Unpin") \(name)"
        case .card:
            return step.targetCardId.flatMap { store.cardsById[$0]?.displayTitle } ?? "Card step"
        }
    }
}

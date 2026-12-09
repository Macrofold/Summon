import Foundation
import AppKit
import SwiftUI
import Observation
#if DIRECT_DISTRIBUTION
import SwiftTerm
import Darwin
#endif

#if DIRECT_DISTRIBUTION
/// Live, persistent PTY terminal session owned per Terminal card (`SwiftTerm.LocalProcessTerminalView`).
/// Survives closing the card editor, dismissing/re-summoning the overlay, or switching profiles.
/// Detects ANY running child process via macOS kernel `tcgetpgrp` + `proc_listchildpids` (not just click state!).
@MainActor
@Observable
public final class TerminalSession: NSObject, LocalProcessTerminalViewDelegate {
    public let cardId: UUID
    public private(set) var isStarted: Bool = false
    public private(set) var isProcessRunning: Bool = false
    public private(set) var runningProcessName: String?
    public private(set) var recentPreviewLines: [String] = []
    public private(set) var recentStyledPreviewLines: [AttributedString] = []
    public private(set) var currentWorkingDirectory: String
    public private(set) var sandboxBlockedMessage: String?

    @ObservationIgnored public let terminalView: LocalProcessTerminalView
    @ObservationIgnored public var onProcessTerminated: (@MainActor (Int32?) -> Void)?
    @ObservationIgnored nonisolated(unsafe) private var monitorTimer: Timer?
    @ObservationIgnored private var pendingStartupCommandTask: Task<Void, Never>?
    @ObservationIgnored private var monitorTickCounter: Int = 0
    @ObservationIgnored private var appliedIsDark: Bool?
    @ObservationIgnored private var activeShellPid: pid_t = 0
    @ObservationIgnored private var activePreviewConsumers: Int = 0
    @ObservationIgnored public private(set) var resolvedBackgroundCGColor: CGColor = NSColor(
        srgbRed: 14.0 / 255.0,
        green: 17.0 / 255.0,
        blue: 22.0 / 255.0,
        alpha: 1.0
    ).cgColor

    /// Returns true whenever any embedded SwiftTerm terminal currently holds keyboard focus.
    public static var isAnyTerminalFocused: Bool {
        NSApp.keyWindow?.firstResponder is TerminalView
    }

    public static func isTerminalView(_ obj: AnyObject?) -> Bool {
        obj is TerminalView
    }

    public static var isRunningInsideAppSandbox: Bool {
        ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
    }

    public init(cardId: UUID, workingDirectory: String) {
        self.cardId = cardId
        self.currentWorkingDirectory = Self.resolvedDirectory(workingDirectory)
        self.terminalView = LocalProcessTerminalView(frame: NSRect(x: 0, y: 0, width: 480, height: 260))
        super.init()

        self.terminalView.processDelegate = self
        self.terminalView.scrollerStyle = .overlay
        // Keep a stable wide-gamut backing-layer pixel format inside `OverlayPanel`'s translucent `NSHostingView`:
        // SwiftTerm's `disableFullRedrawOnAnyChanges = true` mutates `layer.contentsFormat = .RGBA8Uint` inside
        // `viewWillDraw()` and clears partial bands to transparent (`context.clear(dirtyRect)`), which flickers
        // against AppKit/WindowServer backdrop compositing. Full draws of 15–25 rows take < 0.15 ms at 60 fps max.
        self.terminalView.disableFullRedrawOnAnyChanges = false
        // Configure font ONCE before shell launch so SwiftTerm's resetFont() never soft-resets an active PTY.
        self.terminalView.font = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        // Re-sync initial columns accounting for SwiftTerm's reservedScrollerWidth.
        self.terminalView.setFrameSize(self.terminalView.frame.size)
        applyTerminalColors(isDark: true)
    }

    deinit {
        monitorTimer?.invalidate()
    }

    public func applyTerminalColors(isDark: Bool) {
        let bgColor = isDark
            ? NSColor(srgbRed: 14.0 / 255.0, green: 17.0 / 255.0, blue: 22.0 / 255.0, alpha: 1.0) // Lumen --term-bg #0E1116
            : NSColor(calibratedRed: 0.97, green: 0.97, blue: 0.98, alpha: 1.0)
        resolvedBackgroundCGColor = bgColor.cgColor

        guard appliedIsDark != isDark else {
            syncTerminalBackingLayerStyle()
            return
        }
        appliedIsDark = isDark

        terminalView.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        terminalView.scrollerStyle = .overlay

        if isDark {
            terminalView.nativeBackgroundColor = bgColor
            terminalView.nativeForegroundColor = NSColor(calibratedRed: 0.88, green: 0.91, blue: 0.97, alpha: 1.0)
            terminalView.caretColor = NSColor(calibratedRed: 0.48, green: 0.64, blue: 0.97, alpha: 1.0)
            terminalView.selectedTextBackgroundColor = NSColor(calibratedRed: 0.24, green: 0.31, blue: 0.48, alpha: 0.72)
            terminalView.installColors(Self.darkAnsiPalette)
        } else {
            terminalView.nativeBackgroundColor = bgColor
            terminalView.nativeForegroundColor = NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.16, alpha: 1.0)
            terminalView.caretColor = NSColor(calibratedRed: 0.18, green: 0.35, blue: 0.72, alpha: 1.0)
            terminalView.installColors(Self.lightAnsiPalette)
        }
        syncTerminalBackingLayerStyle()
    }

    /// SwiftTerm's `nativeBackgroundColor` setter does not update `terminalView.layer?.backgroundColor`
    /// (leaving it at `NSColor.textBackgroundColor` from `setupOptions()`), which flashes through unpainted
    /// sub-row/sub-column strips after `context.clear(dirtyRect)`. Pin the backing layer opaque and matched.
    public func syncTerminalBackingLayerStyle() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        terminalView.wantsLayer = true
        terminalView.layer?.backgroundColor = resolvedBackgroundCGColor
        terminalView.layer?.isOpaque = true
        CATransaction.commit()
    }

    public func beginObservingPreview() {
        activePreviewConsumers += 1
        refreshPreviewLines()
    }

    public func endObservingPreview() {
        activePreviewConsumers = max(0, activePreviewConsumers - 1)
    }

    private static func termColor(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> SwiftTerm.Color {
        SwiftTerm.Color(red: UInt16(r) * 257, green: UInt16(g) * 257, blue: UInt16(b) * 257)
    }

    /// Vibrant Tokyo Night / One Dark Pro 16-color ANSI palette for crisp syntax highlighting.
    private static let darkAnsiPalette: [SwiftTerm.Color] = [
        // Normal 0..7: Black, Red, Green, Yellow, Blue, Magenta, Cyan, White
        termColor(0x24, 0x28, 0x3B),
        termColor(0xF7, 0x76, 0x8E),
        termColor(0x9E, 0xCE, 0x6A),
        termColor(0xE0, 0xAF, 0x68),
        termColor(0x7A, 0xA2, 0xF7),
        termColor(0xBB, 0x9A, 0xF7),
        termColor(0x7D, 0xCF, 0xFF),
        termColor(0xC0, 0xCA, 0xF5),
        // Bright 8..15
        termColor(0x56, 0x5F, 0x89),
        termColor(0xFF, 0x89, 0x9D),
        termColor(0xB9, 0xF2, 0x7C),
        termColor(0xFF, 0xC7, 0x77),
        termColor(0x89, 0xB4, 0xFA),
        termColor(0xD0, 0xB3, 0xFF),
        termColor(0x9A, 0xE6, 0xFF),
        termColor(0xEC, 0xF0, 0xFF)
    ]

    private static let lightAnsiPalette: [SwiftTerm.Color] = [
        termColor(0x24, 0x29, 0x2F),
        termColor(0xCF, 0x22, 0x2E),
        termColor(0x11, 0x63, 0x29),
        termColor(0x9A, 0x67, 0x00),
        termColor(0x09, 0x69, 0xDA),
        termColor(0x82, 0x50, 0xDF),
        termColor(0x1B, 0x7C, 0x83),
        termColor(0x57, 0x60, 0x6A),
        termColor(0x6E, 0x77, 0x81),
        termColor(0xE5, 0x53, 0x4B),
        termColor(0x2D, 0xA4, 0x4E),
        termColor(0xBF, 0x87, 0x00),
        termColor(0x21, 0x8B, 0xFF),
        termColor(0xA4, 0x75, 0xF9),
        termColor(0x31, 0x92, 0xAA),
        termColor(0x24, 0x29, 0x2F)
    ]

    /// Starts the interactive login shell PTY if not already alive.
    public func ensureShellStarted(directory: String? = nil) {
        guard !isStarted else { return }

        if let dir = directory, !dir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            currentWorkingDirectory = Self.resolvedDirectory(dir)
        }

        if Self.isRunningInsideAppSandbox {
            sandboxBlockedMessage = "Embedded live shell terminals require the Direct build (macOS App Sandbox restricts launching external shells/CLIs)."
            recentPreviewLines = [
                "Live terminal requires Summon Direct.",
                "Use the Direct build to run npm, python, claude, or shell tools."
            ]
            return
        }

        sandboxBlockedMessage = nil
        let shell = ProcessInfo.processInfo.environment["SHELL"].flatMap { $0.isEmpty ? nil : $0 } ?? "/bin/zsh"
        let env = Self.buildShellEnvironment()
        let execName = "-" + URL(fileURLWithPath: shell).lastPathComponent

        terminalView.startProcess(
            executable: shell,
            args: ["-l"],
            environment: env,
            execName: execName,
            currentDirectory: currentWorkingDirectory
        )
        activeShellPid = terminalView.process.shellPid
        isStarted = true
        startProcessMonitor()
    }

    /// Boots an interactive CLI agent executable (e.g. `claude`, `codex`, `gemini`) directly in this PTY (`EXP07`).
    /// Never modifies `terminalView.font` after launch so SwiftTerm never soft-resets active TUI modes.
    public func startInteractiveExecutable(
        executable: String,
        args: [String] = [],
        directory: String? = nil,
        extraPathEntries: [String] = []
    ) {
        if isStarted { terminate() }
        if let dir = directory, !dir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            currentWorkingDirectory = Self.resolvedDirectory(dir)
        }
        if Self.isRunningInsideAppSandbox {
            sandboxBlockedMessage = "Interactive CLI agent sessions require Summon Direct."
            return
        }
        sandboxBlockedMessage = nil
        let env = Self.buildShellEnvironment(extraPaths: extraPathEntries)
        let execName = URL(fileURLWithPath: executable).lastPathComponent
        terminalView.startProcess(
            executable: executable,
            args: args,
            environment: env,
            execName: execName,
            currentDirectory: currentWorkingDirectory
        )
        activeShellPid = terminalView.process.shellPid
        isStarted = true
        startProcessMonitor()
    }

    /// Extracts up to `maxLines` ANSI-clean scrollback + viewport lines directly from SwiftTerm's parsed buffer (`EXP09`, `OQ-COMP-04`).
    public func extractRecentCleanLines(maxLines: Int = 500) -> [String] {
        guard isStarted else { return recentPreviewLines }
        let terminal = terminalView.getTerminal()
        let clampedLimit = max(1, min(500, maxLines))
        let totalRows = terminal.getTopVisibleRow() + terminal.rows
        let startRow = max(0, totalRows - clampedLimit - 40)
        var lines: [String] = []
        lines.reserveCapacity(min(clampedLimit, totalRows - startRow + 1))

        for row in startRow..<totalRows {
            if let line = terminal.getScrollInvariantLine(row: row) {
                let text = ReferenceResolver.stripANSI(line.translateToString(trimRight: true))
                lines.append(text)
            }
        }
        while let last = lines.last, last.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.removeLast()
        }
        if lines.count > clampedLimit {
            return Array(lines.suffix(clampedLimit))
        }
        return lines
    }

    /// Runs the card's configured command ONLY when no process is currently running inside the terminal.
    /// Always `cd`s into the configured working directory first (if specified) before executing the command.
    /// If ANY command/server/CLI is already running, clicking the card safely does nothing.
    public func runConfiguredCommandIfIdle(directory: String, command: String) {
        let wasAlreadyStarted = isStarted
        ensureShellStarted(directory: directory)
        guard isStarted, sandboxBlockedMessage == nil else { return }

        // Synchronously refresh process status right before deciding so we never double-trigger
        pollRunningProcessState()
        guard !isProcessRunning else { return }

        let trimmedCmd = command.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDir = directory.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCmd.isEmpty || !trimmedDir.isEmpty else { return }

        let expandedDir = trimmedDir.isEmpty ? "" : (trimmedDir as NSString).expandingTildeInPath
        if !expandedDir.isEmpty {
            currentWorkingDirectory = expandedDir
        }

        let payload: String
        if !expandedDir.isEmpty && !trimmedCmd.isEmpty {
            payload = "cd \(Self.shellQuote(expandedDir)) && \(trimmedCmd)\r"
        } else if !expandedDir.isEmpty {
            payload = "cd \(Self.shellQuote(expandedDir))\r"
        } else {
            payload = "\(trimmedCmd)\r"
        }

        // Wait for a brand-new login shell (oh-my-zsh, nvm, pyenv, conda) to finish rc startup before injecting
        // the configured command, polling up to ~4.0 s rather than dropping the command if init exceeds 350 ms.
        if !wasAlreadyStarted {
            pendingStartupCommandTask?.cancel()
            pendingStartupCommandTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 280_000_000)
                guard let self, !Task.isCancelled, self.isStarted else { return }
                let deadline = ContinuousClock.now.advanced(by: .milliseconds(3_700))
                while !Task.isCancelled && self.isStarted && ContinuousClock.now < deadline {
                    self.pollRunningProcessState()
                    if !self.isProcessRunning {
                        break
                    }
                    try? await Task.sleep(nanoseconds: 120_000_000)
                }
                guard !Task.isCancelled, self.isStarted else { return }
                self.pollRunningProcessState()
                guard !self.isProcessRunning else { return }
                self.sendInput(payload)
                self.pollRunningProcessState()
            }
        } else {
            sendInput(payload)
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 120_000_000)
                self?.pollRunningProcessState()
            }
        }
    }

    public func sendInput(_ text: String) {
        guard isStarted, sandboxBlockedMessage == nil else { return }
        pendingStartupCommandTask?.cancel()
        pendingStartupCommandTask = nil
        monitorTickCounter = 0
        terminalView.send(txt: text)
    }

    public func sendInterrupt() {
        guard isStarted else { return }
        // Send ETX (Ctrl+C) directly into the PTY
        terminalView.send([0x03])
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 150_000_000)
            self?.pollRunningProcessState()
        }
    }

    public func clearScreen() {
        guard isStarted else { return }
        // Clear scrollback + viewport (macOS Terminal.app / iTerm2 ⌘K behavior) and redraw prompt cleanly.
        terminalView.feed(text: "\u{1B}[3J\u{1B}[2J\u{1B}[H")
        terminalView.send([0x0C]) // Ctrl+L
        terminalView.needsDisplay = true
    }

    /// Handles standard macOS terminal Command shortcuts (`⌘K` clear, `⌘C` copy, `⌘V` paste, `⌘A` select all)
    /// when SwiftTerm is hosted inside a non-activating NSPanel where macOS's menu bar belongs to another app.
    public static func handleCommandShortcut(chars: String, responder: NSResponder?) -> Bool {
        guard let termView = responder as? LocalProcessTerminalView else { return false }
        switch chars {
        case "k":
            termView.feed(text: "\u{1B}[3J\u{1B}[2J\u{1B}[H")
            termView.send([0x0C])
            termView.needsDisplay = true
            return true
        case "c":
            termView.copy(termView)
            return true
        case "v":
            termView.paste(termView)
            return true
        case "a":
            termView.selectAll(nil)
            return true
        default:
            return false
        }
    }

    public func restartShell(directory: String) {
        terminate()
        currentWorkingDirectory = Self.resolvedDirectory(directory)
        ensureShellStarted(directory: directory)
    }

    public func terminate() {
        pendingStartupCommandTask?.cancel()
        pendingStartupCommandTask = nil
        monitorTimer?.invalidate()
        monitorTimer = nil
        activeShellPid = 0
        if isStarted {
            let pid = terminalView.process.shellPid
            if pid > 0 {
                // Signal entire process group so dev servers / child tools shut down cleanly
                kill(-pid, SIGHUP)
                kill(pid, SIGTERM)
            }
            isStarted = false
        }
        isProcessRunning = false
        runningProcessName = nil
    }

    // MARK: - Kernel-Level Running Process Detection (tcgetpgrp + proc_listchildpids)

    private func startProcessMonitor() {
        monitorTimer?.invalidate()
        monitorTickCounter = 0
        monitorTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.monitorTickCounter &+= 1
                // Throttle background polling to every 2.0 s when hidden & idle (no active preview consumers,
                // no running child, and terminal view is not currently in a visible window).
                let isVisibleInWindow = (self.terminalView.window?.isVisible == true)
                if !isVisibleInWindow && self.activePreviewConsumers == 0 && !self.isProcessRunning {
                    guard self.monitorTickCounter % 5 == 0 else { return }
                }
                self.pollRunningProcessState()
                if self.activePreviewConsumers > 0 {
                    self.refreshPreviewLines()
                }
            }
        }
    }

    public func pollRunningProcessState() {
        guard isStarted else {
            if isProcessRunning { isProcessRunning = false }
            if runningProcessName != nil { runningProcessName = nil }
            return
        }

        let shellPid = terminalView.process.shellPid
        let masterFD = terminalView.process.childfd
        guard shellPid > 0 else {
            isProcessRunning = false
            runningProcessName = nil
            return
        }

        // Check 1: Foreground process group on the PTY differs from the shell's own PID
        var detectedPid: pid_t?
        if masterFD >= 0 {
            let fgPgrp = tcgetpgrp(masterFD)
            if fgPgrp > 0 && fgPgrp != shellPid {
                detectedPid = fgPgrp
            }
        }

        // Check 2: Any living child process spawned by the shell (covers background servers like `npm run dev &`)
        if detectedPid == nil {
            let children = Self.directChildPids(of: shellPid)
            if let firstChild = children.first {
                detectedPid = firstChild
            }
        }

        if let activePid = detectedPid {
            if !isProcessRunning { isProcessRunning = true }
            let name = Self.processName(for: activePid)
            if runningProcessName != name {
                runningProcessName = name
            }
        } else {
            if isProcessRunning { isProcessRunning = false }
            if runningProcessName != nil { runningProcessName = nil }
        }
    }

    public func refreshPreviewLines() {
        guard isStarted else { return }
        // Skip preview extraction when no Summon window is visible on screen (idle background overhead = 0).
        guard NSApp.windows.contains(where: { $0.isVisible }) else { return }
        let terminal = terminalView.getTerminal()
        let rows = terminal.rows
        var nonEmptyRows: [(row: Int, text: String)] = []
        nonEmptyRows.reserveCapacity(rows)

        for row in 0..<rows {
            guard let line = terminal.getLine(row: row) else { continue }
            let text = line.translateToString(trimRight: true)
            guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            nonEmptyRows.append((row, text))
        }

        let tailEntries = nonEmptyRows.suffix(7)
        let plainTail = tailEntries.map(\.text)
        // Only construct styled AttributedStrings for the visible 7-line tail when plain text actually changed.
        guard recentPreviewLines != plainTail else { return }
        recentPreviewLines = plainTail
        recentStyledPreviewLines = tailEntries.compactMap { entry in
            guard let line = terminal.getLine(row: entry.row) else { return nil }
            return Self.attributedLine(from: line, terminal: terminal, maxColumns: terminal.cols)
        }
    }

    private static func attributedLine(from line: BufferLine, terminal: Terminal, maxColumns: Int) -> AttributedString {
        var cells: [(Character, Attribute)] = []
        cells.reserveCapacity(maxColumns)
        var col = 0
        while col < maxColumns {
            let cell = line[col]
            let ch = terminal.getCharacter(for: cell)
            let normalized: Character = (ch == "\0") ? " " : ch
            cells.append((normalized, cell.attribute))
            col += max(1, Int(cell.width))
        }
        while let last = cells.last, last.0 == " " {
            cells.removeLast()
        }

        var result = AttributedString()
        var currentRun = ""
        var currentAttr: Attribute?

        func flushRun() {
            guard !currentRun.isEmpty else { return }
            var piece = AttributedString(currentRun)
            if let attr = currentAttr {
                piece.foregroundColor = swiftUIForeground(for: attr)
                if attr.style.contains(.bold) {
                    piece.inlinePresentationIntent = .stronglyEmphasized
                }
            }
            result.append(piece)
            currentRun = ""
        }

        for (ch, attr) in cells {
            if let current = currentAttr, current == attr {
                currentRun.append(ch)
            } else {
                flushRun()
                currentAttr = attr
                currentRun = String(ch)
            }
        }
        flushRun()
        return result
    }

    private static func swiftUIForeground(for attr: Attribute) -> SwiftUI.Color {
        let color = attr.style.contains(.inverse) ? attr.bg : attr.fg
        switch color {
        case .defaultColor:
            return SwiftUI.Color(red: 0.88, green: 0.91, blue: 0.97)
        case .defaultInvertedColor:
            return SwiftUI.Color(red: 0.085, green: 0.095, blue: 0.130)
        case .trueColor(let r, let g, let b):
            return SwiftUI.Color(red: Double(r) / 255.0, green: Double(g) / 255.0, blue: Double(b) / 255.0)
        case .ansi256(let code):
            let idx = Int(code)
            if idx < darkAnsiPalette.count {
                let c = darkAnsiPalette[idx]
                return SwiftUI.Color(
                    red: Double(c.red) / 65535.0,
                    green: Double(c.green) / 65535.0,
                    blue: Double(c.blue) / 65535.0
                )
            } else if idx < 232 {
                let cube = idx - 16
                let r = cube / 36
                let g = (cube % 36) / 6
                let b = cube % 6
                let levels: [Double] = [0, 95, 135, 175, 215, 255]
                return SwiftUI.Color(red: levels[r] / 255.0, green: levels[g] / 255.0, blue: levels[b] / 255.0)
            } else {
                let gray = Double(8 + (idx - 232) * 10) / 255.0
                return SwiftUI.Color(red: gray, green: gray, blue: gray)
            }
        }
    }

    // MARK: - LocalProcessTerminalViewDelegate

    nonisolated public func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    nonisolated public func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}

    nonisolated public func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        guard let directory, !directory.isEmpty else { return }
        Task { @MainActor [weak self] in
            if let url = URL(string: directory), url.isFileURL {
                self?.currentWorkingDirectory = url.path
            }
        }
    }

    nonisolated public func processTerminated(source: TerminalView, exitCode: Int32?) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            // Ignore late termination callbacks from a superseded shell after `restartShell` / `startInteractiveExecutable`.
            let currentPid = self.terminalView.process.shellPid
            if self.isStarted, self.activeShellPid > 0, currentPid == self.activeShellPid, kill(currentPid, 0) == 0 {
                return
            }
            self.activeShellPid = 0
            self.isStarted = false
            self.isProcessRunning = false
            self.runningProcessName = nil
            self.monitorTimer?.invalidate()
            self.monitorTimer = nil
            self.onProcessTerminated?(exitCode)
        }
    }

    // MARK: - Darwin libproc & Path Helpers

    private static func directChildPids(of parentPid: pid_t) -> [pid_t] {
        var pids = [pid_t](repeating: 0, count: 64)
        let bufferSize = Int32(pids.count * MemoryLayout<pid_t>.size)
        let count = pids.withUnsafeMutableBytes { rawBuf in
            proc_listchildpids(parentPid, rawBuf.baseAddress, bufferSize)
        }
        guard count > 0 else { return [] }
        return Array(pids.prefix(Int(count))).filter { $0 > 0 }
    }

    private static func processName(for pid: pid_t) -> String? {
        var nameBuf = [CChar](repeating: 0, count: 256)
        let len = proc_name(pid, &nameBuf, UInt32(nameBuf.count))
        guard len > 0 else { return nil }
        let bytes = nameBuf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    public static func resolvedDirectory(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return NSHomeDirectory()
        }
        let expanded = (trimmed as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir), isDir.boolValue {
            return expanded
        }
        return NSHomeDirectory()
    }

    private static func shellQuote(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func buildShellEnvironment(extraPaths: [String] = []) -> [String] {
        var env = ProcessInfo.processInfo.environment
        let defaultPaths = extraPaths + [
            "/opt/homebrew/bin",
            "/opt/homebrew/sbin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin",
            "\(NSHomeDirectory())/.local/bin",
            "\(NSHomeDirectory())/.cargo/bin"
        ]
        let existingPath = env["PATH"] ?? ""
        let merged = (defaultPaths + existingPath.split(separator: ":").map(String.init))
        var seen = Set<String>()
        env["PATH"] = merged.filter { !$0.isEmpty && seen.insert($0).inserted }.joined(separator: ":")
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["CLICOLOR"] = "1"
        env["TERM_PROGRAM"] = "Summon"
        env["LANG"] = env["LANG"] ?? "en_US.UTF-8"
        env["HOME"] = NSHomeDirectory()
        return env.map { "\($0.key)=\($0.value)" }
    }
}
#else
/// App Store sandbox-compliant stub for `TerminalSession` (zero `SwiftTerm` or Darwin PTY/libproc symbols).
@MainActor
@Observable
public final class TerminalSession: NSObject {
    public let cardId: UUID
    public private(set) var isStarted: Bool = false
    public private(set) var isProcessRunning: Bool = false
    public private(set) var runningProcessName: String?
    public private(set) var recentPreviewLines: [String] = []
    public private(set) var recentStyledPreviewLines: [AttributedString] = []
    public private(set) var currentWorkingDirectory: String
    public private(set) var sandboxBlockedMessage: String? = "Embedded live shell terminals require Summon Direct (macOS App Sandbox restricts spawning external shells/CLIs)."

    @ObservationIgnored public var onProcessTerminated: (@MainActor (Int32?) -> Void)?

    public static var isAnyTerminalFocused: Bool { false }
    public static func isTerminalView(_ obj: AnyObject?) -> Bool { false }
    public static var isRunningInsideAppSandbox: Bool { true }

    public init(cardId: UUID, workingDirectory: String) {
        self.cardId = cardId
        self.currentWorkingDirectory = Self.resolvedDirectory(workingDirectory)
        super.init()
    }

    public func applyTerminalColors(isDark: Bool) {}

    public func ensureShellStarted(directory: String? = nil) {
        if let dir = directory, !dir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            currentWorkingDirectory = Self.resolvedDirectory(dir)
        }
        sandboxBlockedMessage = "Embedded live shell terminals require Summon Direct (macOS App Sandbox restricts spawning external shells/CLIs)."
        recentPreviewLines = [
            "Live terminal requires Summon Direct.",
            "macOS App Sandbox restricts launching external shells/CLIs."
        ]
    }

    public func startInteractiveExecutable(
        executable: String,
        args: [String] = [],
        directory: String? = nil,
        extraPathEntries: [String] = []
    ) {
        ensureShellStarted(directory: directory)
    }

    public func extractRecentCleanLines(maxLines: Int = 500) -> [String] {
        Array(recentPreviewLines.suffix(max(1, min(500, maxLines))))
    }

    public func runConfiguredCommandIfIdle(directory: String, command: String) {
        ensureShellStarted(directory: directory)
    }

    public func sendInput(_ text: String) {}
    public func sendInterrupt() {}
    public func clearScreen() {}
    public static func handleCommandShortcut(chars: String, responder: NSResponder?) -> Bool { false }
    public func restartShell(directory: String) { ensureShellStarted(directory: directory) }
    public func terminate() {
        isStarted = false
        isProcessRunning = false
        runningProcessName = nil
    }
    public func pollRunningProcessState() {}
    public func refreshPreviewLines() {}
    public func beginObservingPreview() {}
    public func endObservingPreview() {}

    public static func resolvedDirectory(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return NSHomeDirectory() }
        let expanded = (trimmed as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir), isDir.boolValue {
            return expanded
        }
        return NSHomeDirectory()
    }
}
#endif

/// Manages all live `TerminalSession` instances keyed by `Card.id`.
@MainActor
@Observable
public final class TerminalSessionManager {
    public private(set) var sessionsByCardId: [UUID: TerminalSession] = [:]

    public init() {}

    public func session(for cardId: UUID) -> TerminalSession? {
        sessionsByCardId[cardId]
    }

    public func getOrCreateSession(for card: Card, workingDirectoryOverride: String? = nil) -> TerminalSession {
        if let existing = sessionsByCardId[card.id] {
            return existing
        }
        let dir = workingDirectoryOverride ?? card.terminalDirectory
        let created = TerminalSession(cardId: card.id, workingDirectory: dir)
        sessionsByCardId[card.id] = created
        return created
    }

    public func isProcessRunning(for cardId: UUID) -> Bool {
        sessionsByCardId[cardId]?.isProcessRunning ?? false
    }

    /// Captures clean ANSI-stripped scrollback lines for all active Terminal sessions (`EXP09`, `OQ-COMP-04`).
    public func snapshotTerminalLines(maxLines: Int = 500) -> [UUID: [String]] {
        var result: [UUID: [String]] = [:]
        for (cardId, session) in sessionsByCardId where session.isStarted {
            result[cardId] = session.extractRecentCleanLines(maxLines: maxLines)
        }
        return result
    }

    public func runConfiguredCommandIfIdle(
        for card: Card,
        workingDirectoryOverride: String? = nil,
        commandOverride: String? = nil
    ) {
        let effectiveDir = workingDirectoryOverride ?? card.terminalDirectory
        let session = getOrCreateSession(for: card, workingDirectoryOverride: effectiveDir)
        session.runConfiguredCommandIfIdle(directory: effectiveDir, command: commandOverride ?? card.terminalCommand)
    }

    public func terminateSession(for cardId: UUID) {
        sessionsByCardId[cardId]?.terminate()
        sessionsByCardId.removeValue(forKey: cardId)
    }

    public func terminateAllSessions() {
        for session in sessionsByCardId.values {
            session.terminate()
        }
        sessionsByCardId.removeAll()
    }

    /// Flushes pending CoreGraphics `draw(_:)` updates strictly on mounted terminal views before showing
    /// `OverlayPanel`, avoiding a 1-frame stale/blank terminal flash without paying full-window `displayIfNeeded()`.
    public func flushDisplayIfNeeded() {
        #if DIRECT_DISTRIBUTION
        for session in sessionsByCardId.values {
            let termView = session.terminalView
            if termView.window != nil && termView.needsDisplay {
                session.syncTerminalBackingLayerStyle()
                termView.displayIfNeeded()
            }
        }
        #endif
    }
}

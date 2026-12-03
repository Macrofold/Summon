import SwiftUI
import AppKit
#if DIRECT_DISTRIBUTION
import SwiftTerm

/// Hosts a persistent `TerminalSession.terminalView` (`SwiftTerm.LocalProcessTerminalView`) inside SwiftUI
/// with crisp inner padding, dark-aware overlay scrollbar, and exact frame-driven PTY column/row sizing
/// (`TIOCSWINSZ`) so line wrapping never clips or overflows at any card size or editor size.
///
/// Reuses the exact underlying AppKit PTY view seamlessly between the main canvas card and the Card Editor
/// without restarting or losing a single line of output.
struct EmbeddedTerminalView: NSViewRepresentable {
    let session: TerminalSession
    let workingDirectory: String
    let isDark: Bool
    var insetX: CGFloat = 8
    var insetY: CGFloat = 6
    var autoStartShellIfStopped: Bool = true

    func makeNSView(context: Context) -> TerminalContainerNSView {
        let container = TerminalContainerNSView()
        container.insetX = insetX
        container.insetY = insetY
        container.autoStartShellIfStopped = autoStartShellIfStopped
        container.wantsLayer = true
        container.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        container.layer?.backgroundColor = Self.containerBackgroundColor(isDark: isDark).cgColor
        attachTerminal(to: container)
        return container
    }

    func updateNSView(_ nsView: TerminalContainerNSView, context: Context) {
        nsView.insetX = insetX
        nsView.insetY = insetY
        nsView.autoStartShellIfStopped = autoStartShellIfStopped
        let targetAppearanceName: NSAppearance.Name = isDark ? .darkAqua : .aqua
        if nsView.appearance?.name != targetAppearanceName {
            nsView.appearance = NSAppearance(named: targetAppearanceName)
        }
        nsView.layer?.backgroundColor = Self.containerBackgroundColor(isDark: isDark).cgColor
        attachTerminal(to: nsView)
    }

    private static func containerBackgroundColor(isDark: Bool) -> NSColor {
        isDark
            ? NSColor(calibratedRed: 0.085, green: 0.095, blue: 0.130, alpha: 1.0)
            : NSColor(calibratedRed: 0.97, green: 0.97, blue: 0.98, alpha: 1.0)
    }

    private func attachTerminal(to container: TerminalContainerNSView) {
        session.applyTerminalColors(isDark: isDark)
        container.hostedTerminalView = session.terminalView
        container.workingDirectory = workingDirectory
        container.session = session

        let termView = session.terminalView
        let didReparent = (termView.superview !== container)
        if didReparent {
            termView.removeFromSuperview()
            termView.translatesAutoresizingMaskIntoConstraints = true
            termView.autoresizingMask = []
            container.addSubview(termView)
        }
        container.syncTerminalFrameAndStartIfReady(forceSizeSync: didReparent)
    }

    final class TerminalContainerNSView: NSView {
        weak var hostedTerminalView: LocalProcessTerminalView?
        weak var session: TerminalSession?
        var workingDirectory: String = ""
        var insetX: CGFloat = 8
        var insetY: CGFloat = 6
        var autoStartShellIfStopped: Bool = true

        override var acceptsFirstResponder: Bool { true }

        override func layout() {
            super.layout()
            syncTerminalFrameAndStartIfReady(forceSizeSync: false)
        }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            syncTerminalFrameAndStartIfReady(forceSizeSync: false)
        }

        func syncTerminalFrameAndStartIfReady(forceSizeSync: Bool) {
            guard let termView = hostedTerminalView else { return }
            guard bounds.width > 30 && bounds.height > 24 else { return }

            let targetFrame = NSRect(
                x: insetX,
                y: insetY,
                width: max(20, bounds.width - insetX * 2),
                height: max(18, bounds.height - insetY * 2)
            )

            // Apply exact padded frame BEFORE starting the shell so TIOCSWINSZ reports exact columns/rows on frame 1.
            if termView.frame != targetFrame {
                termView.frame = targetFrame
            } else if forceSizeSync {
                // Force SwiftTerm to recompute cols/rows (subtracting scroller width) and redraw on reparent.
                termView.setFrameSize(targetFrame.size)
            }

            if autoStartShellIfStopped, let session, !session.isStarted {
                session.ensureShellStarted(directory: workingDirectory)
            }
        }
    }
}
#else
/// App Store sandbox fallback: zero `SwiftTerm` dependency.
struct EmbeddedTerminalView: View {
    let session: TerminalSession
    let workingDirectory: String
    let isDark: Bool
    var insetX: CGFloat = 8
    var insetY: CGFloat = 6
    var autoStartShellIfStopped: Bool = true

    var body: some View {
        MiniTerminalPreviewView(
            session: session,
            commandHint: "",
            isRunning: false,
            runningGlowHex: "#10B981",
            hostedInEditor: false
        )
    }
}
#endif

/// Syntax-highlighted, wrapping fallback shown on the main card ONLY while its live PTY view is temporarily
/// hosted inside the open Card Editor (or when running in the App Store sandboxed build).
struct MiniTerminalPreviewView: View {
    let session: TerminalSession?
    let commandHint: String
    let isRunning: Bool
    let runningGlowHex: String
    var hostedInEditor: Bool = false
    var hostedLabel: String? = nil

    var body: some View {
        let styledLines = session?.recentStyledPreviewLines ?? []
        let plainLines = session?.recentPreviewLines ?? []
        let glowColor = ColorPalette.color(fromHex: runningGlowHex)

        VStack(alignment: .leading, spacing: 3) {
            if hostedInEditor {
                HStack(spacing: 5) {
                    Circle()
                        .fill(isRunning ? glowColor : SwiftUI.Color.white.opacity(0.45))
                        .frame(width: 6, height: 6)
                    Text(hostedLabel ?? "Live terminal open in editor")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(SwiftUI.Color.white.opacity(0.72))
                }
                .padding(.bottom, 2)
            }

            if let blocked = session?.sandboxBlockedMessage {
                Text(blocked)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(SwiftUI.Color.orange.opacity(0.95))
                    .fixedSize(horizontal: false, vertical: true)
            } else if !styledLines.isEmpty {
                ForEach(Array(styledLines.suffix(6).enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 10, design: .monospaced))
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if !plainLines.isEmpty {
                ForEach(Array(plainLines.suffix(6).enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(SwiftUI.Color.white.opacity(0.86))
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                let placeholder = commandHint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "$ ready — click header to run"
                    : "$ \(commandHint)"
                Text(placeholder)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(SwiftUI.Color.white.opacity(0.62))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(SwiftUI.Color(red: 0.085, green: 0.095, blue: 0.130).opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isRunning ? glowColor.opacity(0.55) : SwiftUI.Color.white.opacity(0.12),
                    lineWidth: isRunning ? 1.1 : 0.75
                )
        )
        .clipped()
    }
}

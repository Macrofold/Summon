import SwiftUI
import AppKit
import QuartzCore
#if DIRECT_DISTRIBUTION
import SwiftTerm

/// Hosts a persistent `TerminalSession.terminalView` (`SwiftTerm.LocalProcessTerminalView`) inside SwiftUI
/// with crisp inner padding, dark-aware overlay scrollbar, native `CALayer` corner clipping (avoiding SwiftUI
/// `CAShapeLayer` masks over `NSView`s), and exact frame-driven PTY column/row sizing (`TIOCSWINSZ`) so line
/// wrapping never clips or overflows at any card size or editor size.
///
/// Reuses the exact underlying AppKit PTY view seamlessly between the main canvas card and the Card Editor
/// without restarting or losing a single line of output.
struct EmbeddedTerminalView: NSViewRepresentable {
    static let allCorners: CACornerMask = [
        .layerMinXMinYCorner,
        .layerMaxXMinYCorner,
        .layerMinXMaxYCorner,
        .layerMaxXMaxYCorner
    ]
    /// Bottom-left and bottom-right corners in non-flipped AppKit `CALayer` coordinates (`y = 0` at bottom).
    static let bottomCorners: CACornerMask = [
        .layerMinXMinYCorner,
        .layerMaxXMinYCorner
    ]

    let session: TerminalSession
    let workingDirectory: String
    let isDark: Bool
    var insetX: CGFloat = 8
    var insetY: CGFloat = 6
    var cornerRadius: CGFloat = 8
    var maskedCorners: CACornerMask = Self.allCorners
    var autoStartShellIfStopped: Bool = true

    func makeNSView(context: Context) -> TerminalContainerNSView {
        let container = TerminalContainerNSView()
        container.insetX = insetX
        container.insetY = insetY
        container.cornerRadius = cornerRadius
        container.maskedCorners = maskedCorners
        container.autoStartShellIfStopped = autoStartShellIfStopped
        container.wantsLayer = true
        container.layerContentsRedrawPolicy = .onSetNeedsDisplay
        container.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        attachTerminal(to: container)
        return container
    }

    func updateNSView(_ nsView: TerminalContainerNSView, context: Context) {
        let insetsChanged = nsView.insetX != insetX || nsView.insetY != insetY
        nsView.insetX = insetX
        nsView.insetY = insetY
        nsView.cornerRadius = cornerRadius
        nsView.maskedCorners = maskedCorners
        nsView.autoStartShellIfStopped = autoStartShellIfStopped
        let targetAppearanceName: NSAppearance.Name = isDark ? .darkAqua : .aqua
        if nsView.appearance?.name != targetAppearanceName {
            nsView.appearance = NSAppearance(named: targetAppearanceName)
        }
        attachTerminal(to: nsView, forceLayoutSync: insetsChanged)
    }

    private func attachTerminal(to container: TerminalContainerNSView, forceLayoutSync: Bool = false) {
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
            container.needsSyncAfterAttach = true
        }
        container.syncLayerPresentation()
        container.syncTerminalFrameAndStartIfReady(forceSizeSync: didReparent || forceLayoutSync)
    }

    final class TerminalContainerNSView: NSView {
        weak var hostedTerminalView: LocalProcessTerminalView?
        weak var session: TerminalSession?
        var workingDirectory: String = ""
        var insetX: CGFloat = 8
        var insetY: CGFloat = 6
        var cornerRadius: CGFloat = 8
        var maskedCorners: CACornerMask = EmbeddedTerminalView.allCorners
        var autoStartShellIfStopped: Bool = true
        var needsSyncAfterAttach: Bool = true

        override var acceptsFirstResponder: Bool { true }
        override var isOpaque: Bool { cornerRadius <= 0 }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            syncLayerPresentation()
            if window != nil {
                needsSyncAfterAttach = true
                syncTerminalFrameAndStartIfReady(forceSizeSync: true)
            }
        }

        override func updateLayer() {
            super.updateLayer()
            syncLayerPresentation()
        }

        override func layout() {
            super.layout()
            syncLayerPresentation()
            syncTerminalFrameAndStartIfReady(forceSizeSync: false)
        }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            syncTerminalFrameAndStartIfReady(forceSizeSync: false)
        }

        func syncLayerPresentation() {
            guard let layer else { return }
            let bgColor = session?.resolvedBackgroundCGColor
                ?? NSColor(srgbRed: 14.0 / 255.0, green: 17.0 / 255.0, blue: 22.0 / 255.0, alpha: 1.0).cgColor

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.backgroundColor = bgColor
            layer.isOpaque = cornerRadius <= 0
            layer.cornerRadius = cornerRadius
            layer.cornerCurve = .continuous
            layer.maskedCorners = maskedCorners
            layer.masksToBounds = cornerRadius > 0
            session?.syncTerminalBackingLayerStyle()
            CATransaction.commit()
        }

        func syncTerminalFrameAndStartIfReady(forceSizeSync: Bool) {
            guard let termView = hostedTerminalView else { return }
            guard bounds.width > 30 && bounds.height > 24 else { return }

            let scale = max(1.0, window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0)
            let snap: (CGFloat) -> CGFloat = { ($0 * scale).rounded() / scale }
            let targetFrame = NSRect(
                x: snap(insetX),
                y: snap(insetY),
                width: max(20, snap(bounds.width - insetX * 2)),
                height: max(18, snap(bounds.height - insetY * 2))
            )

            // Apply exact pixel-snapped padded frame BEFORE starting the shell so TIOCSWINSZ reports exact columns/rows on frame 1
            // and sub-pixel SwiftUI floating-point layout jitter never triggers spurious `setFrameSize` / `needsDisplay` passes.
            // Also force a size sync & redraw once after reparenting/re-attaching (even when targetFrame matches old frame)
            // so returning from Pop-Out or Pinned windows never leaves a blank black canvas.
            if abs(termView.frame.origin.x - targetFrame.origin.x) > 0.01
                || abs(termView.frame.origin.y - targetFrame.origin.y) > 0.01
                || abs(termView.frame.size.width - targetFrame.size.width) > 0.01
                || abs(termView.frame.size.height - targetFrame.size.height) > 0.01 {
                termView.frame = targetFrame
                termView.needsLayout = true
                termView.needsDisplay = true
                needsSyncAfterAttach = false
            } else if forceSizeSync || needsSyncAfterAttach {
                termView.setFrameSize(targetFrame.size)
                termView.needsLayout = true
                termView.needsDisplay = true
                needsSyncAfterAttach = false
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
    static let allCorners: CACornerMask = [
        .layerMinXMinYCorner,
        .layerMaxXMinYCorner,
        .layerMinXMaxYCorner,
        .layerMaxXMaxYCorner
    ]
    static let bottomCorners: CACornerMask = [
        .layerMinXMinYCorner,
        .layerMaxXMinYCorner
    ]

    let session: TerminalSession
    let workingDirectory: String
    let isDark: Bool
    var insetX: CGFloat = 8
    var insetY: CGFloat = 6
    var cornerRadius: CGFloat = 8
    var maskedCorners: CACornerMask = Self.allCorners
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
            RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                .fill(LumenTokens.termBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                .strokeBorder(
                    isRunning ? glowColor.opacity(0.60) : SwiftUI.Color.white.opacity(0.12),
                    lineWidth: isRunning ? 1.1 : 1
                )
        )
        .clipped()
        .onAppear {
            session?.beginObservingPreview()
        }
        .onDisappear {
            session?.endObservingPreview()
        }
    }
}

/// Movable, 8-edge-resizable Pop-Out Floating Terminal Window sharing the exact `FloatingOverlayWindow` chrome
/// as Expanded Browser and AI Quick Chat. Docking back to card remembers Mini mode; hiding or closing directly
/// remembers Pop-Out mode so clicking the card next time pops straight back out.
struct ExpandedTerminalCardView: View {
    let card: Card
    let store: CanvasStore

    @Environment(\.resolvedTheme) private var theme

    private var adaptedFrame: CGRect {
        GeometryAdapter.adaptedBrowserExpandedFrame(
            stored: card.browserExpandedFrame?.cgRect,
            usableSize: store.usableCanvasSize
        )
    }

    var body: some View {
        let effective = store.effectiveTerminalConfig(for: card)
        let session = store.terminalManager.getOrCreateSession(
            for: card,
            workingDirectoryOverride: effective.effectiveDirectory
        )
        let isRunning = session.isProcessRunning
        let glowColor = ColorPalette.color(fromHex: store.activeThemeSettings.runningGlowColorHex)

        FloatingOverlayWindow(
            store: store,
            surface: .expandedTerminal(card.id),
            layerPriority: 30,
            subOrder: store.floatingWindowZOrderIndex(for: .expandedTerminal(card.id)),
            baseFrame: adaptedFrame,
            minSize: CGSize(width: 420, height: 280),
            cornerRadius: max(14, theme.traits.panelCornerRadius),
            elevation: 26,
            margin: 12,
            onCommitFrame: { finalFrame in
                store.commitTerminalExpandedFrame(cardId: card.id, frame: finalFrame)
            },
            header: {
                HStack(spacing: 8) {
                    // Top-left macOS controls: Close & Stop Process (×) and Hide Window (–)
                    HStack(spacing: 6) {
                        Button {
                            store.closeAndStopTerminal(cardId: card.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(Color.black.opacity(0.65))
                                .frame(width: 15, height: 15)
                                .background(Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)))
                        }
                        .buttonStyle(.plain)
                        .summonTooltip("Close & stop terminal (⌘W)", subtitle: "Stops the shell process to save memory. Next click pops out again.")

                        Button {
                            store.hideTerminalView(cardId: card.id)
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(Color.black.opacity(0.65))
                                .frame(width: 15, height: 15)
                                .background(Circle().fill(Color(red: 0.99, green: 0.74, blue: 0.18)))
                        }
                        .buttonStyle(.plain)
                        .summonTooltip("Hide window", subtitle: "Keeps the terminal running in the background. Next click pops out again.")
                    }

                    HStack(spacing: 6) {
                        Circle()
                            .fill(isRunning ? glowColor : theme.textTertiary.opacity(0.45))
                            .frame(width: 7, height: 7)
                            .shadow(color: isRunning ? glowColor.opacity(0.75) : .clear, radius: 4)
                        Text(card.displayTitle)
                            .font(.system(size: 13, weight: .semibold, design: theme.traits.titleFont.swiftUIDesign))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        if isRunning, let proc = session.runningProcessName {
                            Text(proc)
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(glowColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(glowColor.opacity(0.15)))
                        }
                    }

                    Spacer(minLength: 8)

                    Button {
                        store.dockTerminalToCard(cardId: card.id)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.down.right.and.arrow.up.left")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Dock to Card")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(theme.textPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(theme.subtleFill))
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Minimize into card", subtitle: "Moves this live terminal back onto the canvas card")

                    Button {
                        session.sendInterrupt()
                    } label: {
                        Text("^C")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 6).fill(theme.subtleFill))
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Send Ctrl+C interrupt")

                    Button {
                        session.clearScreen()
                    } label: {
                        Image(systemName: "eraser")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(theme.subtleFill))
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Clear terminal (⌘K)")

                    Button {
                        store.onTogglePinCard?(card.id)
                    } label: {
                        Image(systemName: "pin")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(theme.subtleFill))
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Pin to desktop", subtitle: "Keep this terminal floating above other apps")

                    Button {
                        store.openEditor(for: card.id, pushCurrentToBackStack: false)
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(theme.subtleFill))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Edit terminal settings")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
            },
            content: {
                VStack(spacing: 0) {
                    Divider().opacity(0.4)
                    if let blocked = session.sandboxBlockedMessage {
                        VStack(spacing: 8) {
                            Image(systemName: "terminal")
                                .font(.system(size: 24))
                                .foregroundStyle(.orange)
                            Text(blocked)
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 380)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(24)
                    } else {
                        EmbeddedTerminalView(
                            session: session,
                            workingDirectory: effective.effectiveDirectory,
                            isDark: true,
                            insetX: 10,
                            insetY: 8
                        )
                    }
                }
            }
        )
    }
}

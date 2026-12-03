import SwiftUI
import AppKit
import WebKit

/// Persistent WKWebView bridge inside SwiftUI (reuses the exact live WKWebView from `BrowserSession`
/// so minimizing/re-expanding preserves cookies, scroll position, media playback, and open forms).
struct EmbeddedWebViewBridge: NSViewRepresentable {
    let session: BrowserSession

    func makeNSView(context: Context) -> NSView {
        let container = NSView(frame: .zero)
        attachWebView(to: container)
        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        attachWebView(to: nsView)
    }

    private func attachWebView(to container: NSView) {
        guard let wv = session.webView else { return }
        if wv.superview !== container {
            wv.removeFromSuperview()
            wv.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(wv)
            NSLayoutConstraint.activate([
                wv.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                wv.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                wv.topAnchor.constraint(equalTo: container.topAnchor),
                wv.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ])
        }
    }
}

/// Movable, 8-edge Shift-snappable expanded embedded Browser card with clean native toolbar:
/// Close (×) & Minimize (–) on top-left, Back/Forward/Reload, editable URL bar,
/// Open in System Browser (↗) on top-right, and a `•••` settings popover (Find in page, Print,
/// Zoom, Desktop/Mobile viewport, Screenshot, History, Clear browsing data, and Home URL controls).
struct ExpandedBrowserCardView: View {
    let card: Card
    let session: BrowserSession
    let store: CanvasStore

    @State private var addressInput: String = ""
    @State private var isEditingAddress: Bool = false
    @State private var isMenuPopoverOpen: Bool = false
    @State private var isClearDataConfirmOpen: Bool = false

    @State private var isDragging = false
    @State private var dragStartOrigin: CGPoint?
    @State private var rawDragOrigin: CGPoint?
    @State private var liveOrigin: CGPoint?

    @State private var isResizing = false
    @State private var resizeStartFrame: CGRect?
    @State private var activeResizeEdge: ResizeEdge?
    @State private var lastResizeDelta: CGSize = .zero
    @State private var liveFrame: CGRect?

    @FocusState private var isFindFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    private var baseFrame: CGRect {
        GeometryAdapter.adaptedBrowserExpandedFrame(
            stored: card.browserExpandedFrame?.cgRect,
            usableSize: store.usableCanvasSize
        )
    }

    private var currentFrame: CGRect {
        if let liveFrame { return liveFrame }
        return CGRect(origin: liveOrigin ?? baseFrame.origin, size: baseFrame.size)
    }

    var body: some View {
        let frame = currentFrame

        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                browserToolbar(frame: frame)

                // Slim loading progress bar
                if session.isLoading {
                    GeometryReader { geo in
                        Rectangle()
                            .fill(theme.accent)
                            .frame(width: max(12, geo.size.width * session.estimatedProgress), height: 2)
                            .animation(.easeOut(duration: 0.12), value: session.estimatedProgress)
                    }
                    .frame(height: 2)
                } else {
                    Divider().opacity(theme.isDark ? 0.5 : 0.7)
                }

                // Inline Find in Page bar when activated
                if session.isFindBarVisible {
                    findBar
                    Divider().opacity(0.5)
                }

                // Live WebKit viewport (optionally constrained to mobile width when Device Mode is toggled)
                ZStack {
                    if session.isMobileViewport {
                        Color.black.opacity(theme.isDark ? 0.45 : 0.08)
                        EmbeddedWebViewBridge(session: session)
                            .frame(width: min(390, max(320, frame.width - 24)))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .shadow(color: Color.black.opacity(0.22), radius: 14, y: 4)
                            .padding(.vertical, 8)
                    } else {
                        EmbeddedWebViewBridge(session: session)
                    }

                    if let toast = session.statusToast {
                        VStack {
                            Spacer()
                            Text(toast)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.textPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .adaptiveGlassControl(cornerRadius: 999)
                                .padding(.bottom, 14)
                        }
                        .transition(.opacity)
                        .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: frame.width, height: frame.height)
            .contentPanelSurface(
                cornerRadius: max(14, theme.traits.panelCornerRadius),
                elevation: 26,
                isFocused: store.focusedSurface == .expandedBrowser(card.id)
            )

            // Native 8-edge & corner resize perimeter with Shift-to-grid snapping
            EdgeResizeOverlay(
                onResizeChanged: { edge, delta in
                    if !isResizing {
                        isResizing = true
                        resizeStartFrame = frame
                        activeResizeEdge = edge
                    }
                    lastResizeDelta = delta
                    applyResize(edge: edge, delta: delta, shiftHeld: NSEvent.modifierFlags.contains(.shift))
                },
                onResizeEnded: { _ in
                    if let finalFrame = liveFrame {
                        store.commitBrowserExpandedFrame(cardId: card.id, frame: finalFrame)
                    }
                    isResizing = false
                    resizeStartFrame = nil
                    activeResizeEdge = nil
                    liveFrame = nil
                    store.activeSnapPoint = nil
                    store.isShiftSnappingActive = false
                }
            )
        }
        .frame(width: frame.width, height: frame.height)
        .trackOverlayFocusSurface(
            .expandedBrowser(card.id),
            layerPriority: 30,
            subOrder: store.browserZOrderIndex(for: card.id)
        )
        .onAppear {
            addressInput = session.currentURLString
        }
        .onChange(of: session.currentURLString) { _, newURL in
            if !isEditingAddress {
                addressInput = newURL
            }
        }
        .onChange(of: store.isShiftSnappingActive) { _, shiftHeld in
            if isDragging, let raw = rawDragOrigin {
                let positioned = shiftHeld ? GeometryAdapter.snapToGrid(raw) : raw
                let clamped = GeometryAdapter.clampedDragOrigin(positioned, size: currentFrame.size, usableSize: store.usableCanvasSize)
                liveOrigin = clamped
                store.activeSnapPoint = shiftHeld ? clamped : nil
            } else if isResizing, let edge = activeResizeEdge {
                applyResize(edge: edge, delta: lastResizeDelta, shiftHeld: shiftHeld)
            }
        }
        .offset(x: frame.minX, y: frame.minY)
        .confirmationDialog(
            "Clear Browser Cookies & Storage?",
            isPresented: $isClearDataConfirmOpen,
            titleVisibility: .visible
        ) {
            Button("Clear Browsing Data", role: .destructive) {
                session.clearBrowsingData()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This signs you out of all websites opened inside Summon Browser cards and clears cached site data. Your cards, snippets, and saved Home URLs are not affected.")
        }
    }

    // MARK: - Top Browser Chrome Bar

    @ViewBuilder
    private func browserToolbar(frame: CGRect) -> some View {
        HStack(spacing: 8) {
            // Top-left Close (×) & Minimize (–) controls
            HStack(spacing: 6) {
                Button {
                    store.closeBrowser(cardId: card.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.65))
                        .frame(width: 15, height: 15)
                        .background(Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)))
                }
                .buttonStyle(.plain)
                .help("Close browser session (⌘W when focused)")
                .accessibilityLabel("Close browser")

                Button {
                    store.minimizeBrowser(cardId: card.id)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.65))
                        .frame(width: 15, height: 15)
                        .background(Circle().fill(Color(red: 0.99, green: 0.74, blue: 0.18)))
                }
                .buttonStyle(.plain)
                .help("Minimize to card (keeps page running in background)")
                .accessibilityLabel("Minimize browser")
            }

            // Back / Forward / Reload pill group (matches screenshot aesthetic)
            HStack(spacing: 2) {
                toolbarIconButton("chevron.left", disabled: !session.canGoBack, help: "Back") {
                    session.goBack()
                }
                toolbarIconButton("chevron.right", disabled: !session.canGoForward, help: "Forward") {
                    session.goForward()
                }
                toolbarIconButton(session.isLoading ? "xmark" : "arrow.clockwise", disabled: false, help: session.isLoading ? "Stop" : "Reload") {
                    session.reloadOrStop()
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .background(Capsule().fill(theme.subtleFill.opacity(0.85)))

            // Editable centered URL / Search bar
            HStack(spacing: 6) {
                Image(systemName: session.currentURLString.hasPrefix("https://") ? "lock.fill" : "globe")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(theme.textTertiary)

                TextField("Enter URL or search…", text: $addressInput, onEditingChanged: { editing in
                    isEditingAddress = editing
                    if !editing {
                        addressInput = session.currentURLString
                    }
                })
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(theme.textPrimary)
                .onSubmit {
                    isEditingAddress = false
                    session.navigate(to: addressInput)
                }

                if session.isMobileViewport {
                    Image(systemName: "iphone")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(theme.accent)
                        .help("Mobile viewport active")
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity)
            .background(Capsule().fill(theme.inputBackground))
            .overlay(Capsule().strokeBorder(theme.border, lineWidth: 0.85))

            // Top-right actions: Open in System Browser (↗) + Settings Menu (•••)
            HStack(spacing: 5) {
                Button {
                    session.openCurrentURLInSystemBrowser(fallbackHomeURL: card.browserURL)
                } label: {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(theme.subtleFill.opacity(0.85)))
                }
                .buttonStyle(.plain)
                .help("Open current URL in default system browser")
                .accessibilityLabel("Open in system browser")

                Button {
                    isMenuPopoverOpen.toggle()
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(theme.subtleFill.opacity(0.85)))
                }
                .buttonStyle(.plain)
                .popover(isPresented: $isMenuPopoverOpen, arrowEdge: .bottom) {
                    browserSettingsPopover
                        .applyAppTheme(store: store)
                }
                .help("Browser actions & settings")
                .accessibilityLabel("Browser menu")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            theme.panelHeader.opacity(theme.traits.materialStyle.usesFrostedBackdrop ? 0.55 : 0.96)
                .gesture(browserDragGesture(baseFrame: frame))
        )
    }

    @ViewBuilder
    private func toolbarIconButton(_ symbol: String, disabled: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(disabled ? theme.textTertiary.opacity(0.5) : theme.textPrimary)
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }

    // MARK: - Inline Find Bar

    private var findBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5))
                .foregroundStyle(theme.textSecondary)
            TextField("Find in page…", text: Binding(
                get: { session.findQuery },
                set: { session.findInPage($0, backwards: false) }
            ))
            .textFieldStyle(.plain)
            .font(.system(size: 12.5))
            .focused($isFindFocused)
            .onSubmit {
                session.findInPage(session.findQuery, backwards: false)
            }

            Button {
                session.findInPage(session.findQuery, backwards: true)
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)

            Button {
                session.findInPage(session.findQuery, backwards: false)
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)

            Button {
                session.isFindBarVisible = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .semibold))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(theme.panelHeader.opacity(0.65))
        .onAppear {
            DispatchQueue.main.async { isFindFocused = true }
        }
    }

    // MARK: - Clean `•••` Browser Settings Popover (Matches Screenshot)

    private var browserSettingsPopover: some View {
        VStack(alignment: .leading, spacing: 2) {
            menuRow("Find in page", icon: "magnifyingglass") {
                isMenuPopoverOpen = false
                session.isFindBarVisible = true
            }
            menuRow("Print", icon: "printer") {
                isMenuPopoverOpen = false
                session.printPage()
            }

            Divider().padding(.vertical, 4)

            // Inline Zoom row (- 100% + Reset)
            HStack(spacing: 8) {
                Text("Zoom")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                HStack(spacing: 4) {
                    Button {
                        session.adjustZoom(delta: -0.1)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 22, height: 22)
                            .background(RoundedRectangle(cornerRadius: 6).fill(theme.subtleFill))
                    }
                    .buttonStyle(.plain)

                    Text("\(Int((session.pageZoom * 100).rounded()))%")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.textPrimary)
                        .frame(width: 42)

                    Button {
                        session.adjustZoom(delta: 0.1)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 22, height: 22)
                            .background(RoundedRectangle(cornerRadius: 6).fill(theme.subtleFill))
                    }
                    .buttonStyle(.plain)

                    Button {
                        session.setZoom(1.0)
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
                    .help("Reset zoom to 100%")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)

            Divider().padding(.vertical, 4)

            menuRow(session.isMobileViewport ? "Switch to Desktop view" : "Mobile viewport mode", icon: session.isMobileViewport ? "desktopcomputer" : "iphone") {
                isMenuPopoverOpen = false
                session.setMobileViewport(!session.isMobileViewport)
            }
            menuRow("Take a screenshot", icon: "camera.viewfinder") {
                isMenuPopoverOpen = false
                session.copyScreenshotToClipboard()
            }

            Divider().padding(.vertical, 4)

            menuRow("Go to Home URL", icon: "house") {
                isMenuPopoverOpen = false
                session.navigate(to: card.browserURL)
            }
            menuRow("Set current page as Home URL", icon: "pin") {
                isMenuPopoverOpen = false
                store.updateBrowserURL(cardId: card.id, url: session.currentURLString)
            }
            menuRow("Open in system browser", icon: "arrow.up.right.square") {
                isMenuPopoverOpen = false
                session.openCurrentURLInSystemBrowser(fallbackHomeURL: card.browserURL)
            }

            if !session.historyBackItems.isEmpty {
                Divider().padding(.vertical, 4)
                Text("Recent History")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.textTertiary)
                    .padding(.horizontal, 10)
                    .padding(.top, 2)
                ForEach(session.historyBackItems.prefix(4), id: \.url) { item in
                    menuRow(item.title?.isEmpty == false ? item.title! : item.url.absoluteString, icon: "clock") {
                        isMenuPopoverOpen = false
                        session.navigateToHistoryItem(item)
                    }
                }
            }

            Divider().padding(.vertical, 4)

            menuRow("Clear browsing data…", icon: "trash", isDestructive: true) {
                isMenuPopoverOpen = false
                isClearDataConfirmOpen = true
            }
            menuRow("Edit card settings…", icon: "slider.horizontal.3") {
                isMenuPopoverOpen = false
                store.openEditor(for: card.id, pushCurrentToBackStack: false)
            }
        }
        .padding(8)
        .frame(width: 248)
        .background(theme.panelSurface)
    }

    @ViewBuilder
    private func menuRow(_ title: String, icon: String, isDestructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(isDestructive ? Color.red : theme.textSecondary)
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundStyle(isDestructive ? Color.red : theme.textPrimary)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Drag & Shift-Snap Resize Helpers

    private func applyResize(edge: ResizeEdge, delta: CGSize, shiftHeld: Bool) {
        guard let start = resizeStartFrame else { return }
        if store.isShiftSnappingActive != shiftHeld {
            store.isShiftSnappingActive = shiftHeld
        }
        let minSize = CGSize(
            width: min(Card.minimumBrowserExpandedSize.width, max(320, store.usableCanvasSize.width - 24)),
            height: min(Card.minimumBrowserExpandedSize.height, max(260, store.usableCanvasSize.height - 24))
        )
        let resized = GeometryAdapter.resizedRect(
            from: start,
            edge: edge,
            delta: delta,
            minSize: minSize,
            usableSize: store.usableCanvasSize,
            margin: 12,
            snapToGrid: shiftHeld
        )
        liveFrame = resized
        store.activeSnapPoint = shiftHeld ? GeometryAdapter.activeSnapGuidePoint(for: resized, edge: edge) : nil
    }

    private func browserDragGesture(baseFrame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("canvasSpace"))
            .onChanged { value in
                if !isDragging {
                    isDragging = true
                    dragStartOrigin = baseFrame.origin
                }
                if let start = dragStartOrigin {
                    let raw = CGPoint(x: start.x + value.translation.width, y: start.y + value.translation.height)
                    rawDragOrigin = raw
                    let shiftHeld = NSEvent.modifierFlags.contains(.shift)
                    if store.isShiftSnappingActive != shiftHeld {
                        store.isShiftSnappingActive = shiftHeld
                    }
                    let positioned = shiftHeld ? GeometryAdapter.snapToGrid(raw) : raw
                    let clamped = GeometryAdapter.clampedDragOrigin(positioned, size: baseFrame.size, usableSize: store.usableCanvasSize)
                    liveOrigin = clamped
                    store.activeSnapPoint = shiftHeld ? clamped : nil
                }
            }
            .onEnded { _ in
                if let finalOrigin = liveOrigin {
                    store.commitBrowserExpandedFrame(cardId: card.id, frame: CGRect(origin: finalOrigin, size: baseFrame.size))
                }
                isDragging = false
                dragStartOrigin = nil
                rawDragOrigin = nil
                liveOrigin = nil
                store.activeSnapPoint = nil
                store.isShiftSnappingActive = false
            }
    }
}

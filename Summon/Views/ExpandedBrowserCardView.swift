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

    @FocusState private var isFindFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    private var baseFrame: CGRect {
        GeometryAdapter.adaptedBrowserExpandedFrame(
            stored: card.browserExpandedFrame?.cgRect,
            usableSize: store.usableCanvasSize
        )
    }

    var body: some View {
        FloatingOverlayWindow(
            store: store,
            surface: .expandedBrowser(card.id),
            layerPriority: 30,
            subOrder: store.floatingWindowZOrderIndex(for: .expandedBrowser(card.id)),
            baseFrame: baseFrame,
            minSize: Card.minimumBrowserExpandedSize,
            cornerRadius: max(10, theme.traits.panelCornerRadius),
            elevation: 26,
            margin: 12,
            onCommitFrame: { finalFrame in
                store.commitBrowserExpandedFrame(cardId: card.id, frame: finalFrame)
            },
            header: {
                browserToolbar()
            },
            content: {
                VStack(spacing: 0) {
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
                            GeometryReader { geo in
                                EmbeddedWebViewBridge(session: session)
                                    .frame(width: min(390, max(320, geo.size.width - 24)))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .shadow(color: Color.black.opacity(0.22), radius: 14, y: 4)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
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
                            .allowsHitTesting(false)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        )
        .onAppear {
            addressInput = session.currentURLString
        }
        .onChange(of: session.currentURLString) { _, newURL in
            if !isEditingAddress {
                addressInput = newURL
            }
        }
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
    private func browserToolbar() -> some View {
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
                .summonTooltip("Close browser (⌘W)", subtitle: "Ends this browser session and returns to the card")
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
                .summonTooltip("Minimize to card", subtitle: "Keeps the page loaded and running in the background")
                .accessibilityLabel("Minimize browser")
            }

            // Back / Forward / Reload pill group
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
                .onExitCommand {
                    isEditingAddress = false
                    addressInput = session.currentURLString
                    if let panel = NSApp.keyWindow as? OverlayPanel {
                        panel.resetFocusToCanvasSink()
                    }
                }

                if session.isMobileViewport {
                    Image(systemName: "iphone")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(theme.accent)
                        .summonTooltip("Mobile viewport active")
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity)
            .background(Capsule().fill(theme.inputBackground))
            .overlay(Capsule().strokeBorder(theme.border, lineWidth: 0.85))

            // Top-right actions: Pin to Desktop + Open in System Browser (↗) + Settings Menu (•••)
            HStack(spacing: 5) {
                Button {
                    store.onTogglePinCard?(card.id)
                } label: {
                    Image(systemName: "pin")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(theme.subtleFill.opacity(0.85)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .summonTooltip("Pin to desktop", subtitle: "Keep this browser floating above other apps")
                .accessibilityLabel("Pin to desktop")

                Button {
                    session.openCurrentURLInSystemBrowser(fallbackHomeURL: card.browserURL)
                } label: {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(theme.subtleFill.opacity(0.85)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .summonTooltip("Open in default browser")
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
                .summonTooltip("Browser actions & settings")
                .accessibilityLabel("Browser menu")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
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
        .summonTooltip(help)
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
            .onExitCommand {
                session.isFindBarVisible = false
                if let panel = NSApp.keyWindow as? OverlayPanel {
                    panel.resetFocusToCanvasSink()
                }
            }

            Button {
                session.findInPage(session.findQuery, backwards: true)
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                session.findInPage(session.findQuery, backwards: false)
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                session.isFindBarVisible = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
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
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Reset zoom to 100%")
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
            menuRow("Set current page as Home URL", icon: "bookmark") {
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
                ForEach(Array(session.historyBackItems.prefix(4).enumerated()), id: \.offset) { _, item in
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
}

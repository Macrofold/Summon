import Foundation
import AppKit
import SwiftUI
import Observation

/// Pure testable state machine for Click-Through `Option`-hover temporary unlock (`EXP-W1-PIN-PASS`).
public struct ClickThroughUnlockEvaluator: Sendable {
    public static func shouldTemporarilyUnlock(
        isClickThroughEnabled: Bool,
        isOptionModifierDown: Bool,
        mouseLocation: CGPoint,
        panelFrame: CGRect
    ) -> Bool {
        guard isClickThroughEnabled else { return false }
        guard isOptionModifierDown else { return false }
        return panelFrame.contains(mouseLocation)
    }

    public static func effectiveOpacity(
        requested: Double,
        reduceTransparency: Bool
    ) -> Double {
        let clamped = max(0.30, min(1.0, requested))
        return reduceTransparency ? max(0.85, clamped) : clamped
    }
}

/// Lightweight borderless floating `NSPanel` for Tear-Off Pinned Cards (`EXP08a`).
final class PinnedCardPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Manages up to `6` simultaneously pinned Tear-Off Card floating windows (`EXP08a`),
/// supporting Opacity slider (`30–100%`, `≥ 85%` under Reduce Transparency), Click-Through Ghost Lock
/// with `Option`-hover unlock (`OQ-FLOW-01`), screen-sharing privacy (`panel.sharingType = .none`, `OQ-FLOW-02`),
/// zero-frame-1-blur-flash pre-layout + `CATransaction.flush()`, and zero-restart live `TerminalSession`/`WKWebView` embedding.
@MainActor
@Observable
public final class PinnedCardsWindowManager: NSObject, NSWindowDelegate {
    public static let maxPinnedCards = 6

    private unowned let store: CanvasStore
    private var panelsByCardId: [UUID: PinnedCardPanel] = [:]
    public private(set) var statesByCardId: [UUID: PinnedCardLocalState] = [:]
    public private(set) var temporarilyUnlockedCardIds: Set<UUID> = []

    @ObservationIgnored nonisolated(unsafe) private var globalFlagsMonitor: Any?
    @ObservationIgnored nonisolated(unsafe) private var localFlagsMonitor: Any?
    @ObservationIgnored nonisolated(unsafe) private var globalMouseMonitor: Any?
    @ObservationIgnored nonisolated(unsafe) private var localMouseMonitor: Any?
    @ObservationIgnored private var debouncedPersistTasks: [UUID: Task<Void, Never>] = [:]

    public var pinnedCardIds: [UUID] {
        Array(panelsByCardId.keys)
    }

    public init(store: CanvasStore) {
        self.store = store
        super.init()
    }

    deinit {
        if let globalFlagsMonitor { NSEvent.removeMonitor(globalFlagsMonitor) }
        if let localFlagsMonitor { NSEvent.removeMonitor(localFlagsMonitor) }
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
    }

    public func isPinned(_ cardId: UUID) -> Bool {
        panelsByCardId[cardId] != nil
    }

    /// Restores any previously pinned cards on app launch when `settings.restorePinsOnLaunch == true`.
    public func restoreSavedPinsIfEnabled() {
        guard store.settings.restorePinsOnLaunch else { return }
        var restoredCount = 0
        for (cardId, override) in store.localCardOverrides {
            guard restoredCount < Self.maxPinnedCards,
                  let saved = override.pinnedState,
                  saved.isPinned,
                  store.cardsById[cardId] != nil else { continue }
            pinCard(cardId: cardId, initialState: saved)
            restoredCount += 1
        }
    }

    @discardableResult
    public func pinCard(cardId: UUID, initialState: PinnedCardLocalState? = nil) -> Bool {
        guard let card = store.cardsById[cardId] else { return false }
        if let existing = panelsByCardId[cardId] {
            existing.orderFrontRegardless()
            return true
        }
        guard panelsByCardId.count < Self.maxPinnedCards else {
            store.errorBanner = "You can pin up to \(Self.maxPinnedCards) cards at a time. Unpin one first."
            return false
        }

        let defaultFrame = initialState?.frame ?? defaultPinFrame(for: card)
        var state = initialState ?? store.localCardOverrides[cardId]?.pinnedState ?? PinnedCardLocalState(
            isPinned: true,
            frame: defaultFrame,
            opacity: 0.96,
            clickThrough: false,
            hideFromCapture: false
        )
        state.isPinned = true
        state.frame = StoredRect(clampedPinFrame(state.frame.cgRect))
        statesByCardId[cardId] = state

        let rect = state.frame.cgRect
        let panel = PinnedCardPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel, .resizable],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.minSize = NSSize(width: 200, height: 110)
        panel.isMovableByWindowBackground = false
        panel.delegate = self
        panel.identifier = NSUserInterfaceItemIdentifier("summon-pinned-\(cardId.uuidString)")

        // Update store.pinnedCardIds BEFORE creating SwiftUI content so canvas views release shared NSViews immediately.
        store.pinnedCardIds.insert(cardId)

        let contentView = PinnedCardContentView(
            cardId: cardId,
            store: store,
            manager: self
        )
        .applyAppTheme(store: store)
        let hosting = NSHostingView(rootView: contentView)
        hosting.frame = NSRect(origin: .zero, size: rect.size)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting

        // Apply privacy & mouse passthrough state
        panel.sharingType = state.hideFromCapture ? .none : .readOnly
        panel.ignoresMouseEvents = state.clickThrough

        // Zero frame-1 blur flash invariant: pre-layout & flush at alpha 0 before fading to target opacity!
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let targetAlpha = ClickThroughUnlockEvaluator.effectiveOpacity(
            requested: state.opacity,
            reduceTransparency: reduceTransparency
        )
        panel.alphaValue = reduceMotion ? targetAlpha : 0.0
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        CATransaction.flush()

        panel.orderFrontRegardless()
        if !reduceMotion {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                panel.animator().alphaValue = targetAlpha
            }
        }

        panelsByCardId[cardId] = panel
        persistPinnedState(cardId: cardId, state: state, debounced: false)
        refreshClickThroughMonitors()
        return true
    }

    public func unpinCard(cardId: UUID) {
        debouncedPersistTasks.removeValue(forKey: cardId)?.cancel()
        store.pinnedCardIds.remove(cardId)
        if let panel = panelsByCardId.removeValue(forKey: cardId) {
            panel.orderOut(nil)
            panel.close()
        }
        temporarilyUnlockedCardIds.remove(cardId)
        if var state = statesByCardId[cardId] {
            state.isPinned = false
            statesByCardId.removeValue(forKey: cardId)
            persistPinnedState(cardId: cardId, state: state, debounced: false)
        } else {
            persistPinnedState(cardId: cardId, state: nil, debounced: false)
        }
        refreshClickThroughMonitors()
    }

    public func unpinAll() {
        for id in Array(panelsByCardId.keys) {
            unpinCard(cardId: id)
        }
    }

    public func togglePin(cardId: UUID) {
        if isPinned(cardId) {
            unpinCard(cardId: cardId)
        } else {
            pinCard(cardId: cardId)
        }
    }

    public func setOpacity(cardId: UUID, opacity: Double) {
        guard var state = statesByCardId[cardId], let panel = panelsByCardId[cardId] else { return }
        let clamped = max(0.30, min(1.0, opacity))
        state.opacity = clamped
        statesByCardId[cardId] = state
        let effective = ClickThroughUnlockEvaluator.effectiveOpacity(
            requested: clamped,
            reduceTransparency: NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        )
        panel.alphaValue = effective
        persistPinnedState(cardId: cardId, state: state, debounced: true)
    }

    public func setClickThrough(cardId: UUID, enabled: Bool) {
        guard var state = statesByCardId[cardId], let panel = panelsByCardId[cardId] else { return }
        state.clickThrough = enabled
        statesByCardId[cardId] = state
        temporarilyUnlockedCardIds.remove(cardId)
        panel.ignoresMouseEvents = enabled
        persistPinnedState(cardId: cardId, state: state, debounced: false)
        refreshClickThroughMonitors()
    }

    public func setHideFromCapture(cardId: UUID, hidden: Bool) {
        guard var state = statesByCardId[cardId], let panel = panelsByCardId[cardId] else { return }
        state.hideFromCapture = hidden
        statesByCardId[cardId] = state
        panel.sharingType = hidden ? .none : .readOnly
        persistPinnedState(cardId: cardId, state: state, debounced: false)
    }

    public func bringToCenter(cardId: UUID) {
        guard let panel = panelsByCardId[cardId] else { return }
        let screen = NSScreen.main ?? NSScreen.screens.first
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let origin = NSPoint(
            x: vf.midX - panel.frame.width / 2,
            y: vf.midY - panel.frame.height / 2
        )
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        saveFrame(for: cardId, frame: panel.frame)
    }

    // MARK: - NSWindowDelegate (Persist Move & Resize)

    public func windowDidMove(_ notification: Notification) {
        guard let panel = notification.object as? PinnedCardPanel,
              let cardId = cardId(for: panel) else { return }
        saveFrame(for: cardId, frame: panel.frame)
    }

    public func windowDidResize(_ notification: Notification) {
        guard let panel = notification.object as? PinnedCardPanel,
              let cardId = cardId(for: panel) else { return }
        saveFrame(for: cardId, frame: panel.frame)
    }

    private func cardId(for panel: PinnedCardPanel) -> UUID? {
        panelsByCardId.first(where: { $0.value === panel })?.key
    }

    private func saveFrame(for cardId: UUID, frame: NSRect) {
        guard var state = statesByCardId[cardId] else { return }
        state.frame = StoredRect(frame)
        statesByCardId[cardId] = state
        persistPinnedState(cardId: cardId, state: state, debounced: true)
    }

    /// Clamps a saved pin frame onto connected displays so disconnecting an external monitor never leaves a pinned card off-screen.
    private func clampedPinFrame(_ rect: CGRect) -> CGRect {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return rect }
        let width = max(200, rect.width)
        let height = max(110, rect.height)
        let candidate = CGRect(x: rect.origin.x, y: rect.origin.y, width: width, height: height)
        if let containing = screens.first(where: { $0.visibleFrame.intersects(candidate) }) {
            let vf = containing.visibleFrame
            let clampedW = min(width, vf.width - 16)
            let clampedH = min(height, vf.height - 16)
            let x = max(vf.minX + 8, min(candidate.origin.x, vf.maxX - clampedW - 8))
            let y = max(vf.minY + 8, min(candidate.origin.y, vf.maxY - clampedH - 8))
            return CGRect(x: x, y: y, width: clampedW, height: clampedH)
        }
        let fallbackVF = (NSScreen.main ?? screens[0]).visibleFrame
        let clampedW = min(width, fallbackVF.width - 16)
        let clampedH = min(height, fallbackVF.height - 16)
        return CGRect(
            x: fallbackVF.midX - clampedW / 2,
            y: fallbackVF.midY - clampedH / 2,
            width: clampedW,
            height: clampedH
        )
    }

    private func defaultPinFrame(for card: Card) -> StoredRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let offset = Double(panelsByCardId.count) * 28.0
        let width = max(280.0, min(520.0, card.frame.width))
        let height = max(180.0, min(420.0, card.frame.height))
        return StoredRect(
            x: vf.maxX - width - 36 - offset,
            y: vf.maxY - height - 56 - offset,
            width: width,
            height: height
        )
    }

    private func persistPinnedState(cardId: UUID, state: PinnedCardLocalState?, debounced: Bool = false) {
        let applyNow: @MainActor () -> Void = { [weak self] in
            guard let self else { return }
            var override = self.store.localCardOverrides[cardId] ?? CardLocalOverride()
            override.pinnedState = state
            if override.isEmpty {
                self.store.localCardOverrides.removeValue(forKey: cardId)
                self.store.dirtyOverrideCardIds.remove(cardId)
                self.store.deletedOverrideCardIds.insert(cardId)
            } else {
                self.store.localCardOverrides[cardId] = override
                self.store.deletedOverrideCardIds.remove(cardId)
                self.store.dirtyOverrideCardIds.insert(cardId)
            }
            self.store.markDirtyAndScheduleSave(portable: false, local: true)
        }
        debouncedPersistTasks.removeValue(forKey: cardId)?.cancel()
        if debounced {
            debouncedPersistTasks[cardId] = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard !Task.isCancelled else { return }
                self?.debouncedPersistTasks.removeValue(forKey: cardId)
                applyNow()
            }
        } else {
            applyNow()
        }
    }

    // MARK: - Option-Hover Click-Through Temporary Unlock Monitors (`OQ-FLOW-01`)

    private func refreshClickThroughMonitors() {
        let hasAnyClickThrough = statesByCardId.values.contains(where: \.clickThrough)
        if !hasAnyClickThrough {
            removeFlagsMonitors()
            removeMouseMonitors()
            temporarilyUnlockedCardIds.removeAll()
            return
        }

        guard globalFlagsMonitor == nil else { return }
        // Monitor ONLY `.flagsChanged` persistently; install `.mouseMoved` dynamically ONLY while Option is held!
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleModifierFlagsChanged()
            }
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged]) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleModifierFlagsChanged()
            }
            return event
        }
        handleModifierFlagsChanged()
    }

    private func handleModifierFlagsChanged() {
        let optionDown = NSEvent.modifierFlags.contains(.option)
        if optionDown {
            installMouseMonitorsIfNeeded()
        } else {
            removeMouseMonitors()
        }
        evaluateClickThroughUnlock()
    }

    private func installMouseMonitorsIfNeeded() {
        guard globalMouseMonitor == nil else { return }
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateClickThroughUnlock()
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            MainActor.assumeIsolated {
                self?.evaluateClickThroughUnlock()
            }
            return event
        }
    }

    private func removeFlagsMonitors() {
        if let globalFlagsMonitor {
            NSEvent.removeMonitor(globalFlagsMonitor)
            self.globalFlagsMonitor = nil
        }
        if let localFlagsMonitor {
            NSEvent.removeMonitor(localFlagsMonitor)
            self.localFlagsMonitor = nil
        }
    }

    private func removeMouseMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
    }

    private func evaluateClickThroughUnlock() {
        let optionDown = NSEvent.modifierFlags.contains(.option)
        let mouse = NSEvent.mouseLocation
        for (cardId, state) in statesByCardId where state.clickThrough {
            guard let panel = panelsByCardId[cardId] else { continue }
            let unlock = ClickThroughUnlockEvaluator.shouldTemporarilyUnlock(
                isClickThroughEnabled: true,
                isOptionModifierDown: optionDown,
                mouseLocation: mouse,
                panelFrame: panel.frame
            )
            if unlock {
                if !temporarilyUnlockedCardIds.contains(cardId) {
                    temporarilyUnlockedCardIds.insert(cardId)
                    panel.ignoresMouseEvents = false
                }
            } else {
                if temporarilyUnlockedCardIds.contains(cardId) {
                    temporarilyUnlockedCardIds.remove(cardId)
                    panel.ignoresMouseEvents = true
                }
            }
        }
    }
}

// MARK: - Pinned Card Floating Panel SwiftUI Body

private struct PinnedCardContentView: View {
    let cardId: UUID
    let store: CanvasStore
    let manager: PinnedCardsWindowManager
    @State private var isHovering = false
    @Environment(\.resolvedTheme) private var theme

    private var card: Card? { store.cardsById[cardId] }
    private var pinState: PinnedCardLocalState {
        manager.statesByCardId[cardId] ?? PinnedCardLocalState(
            isPinned: true,
            frame: StoredRect(x: 120, y: 120, width: 340, height: 240)
        )
    }
    private var isTempUnlocked: Bool { manager.temporarilyUnlockedCardIds.contains(cardId) }

    var body: some View {
        if let card {
            VStack(spacing: 0) {
                // Compact Floating Pin Hover Bar
                HStack(spacing: 6) {
                    Image(systemName: card.cardType.badgeIconName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.accent)
                    Text(card.title)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)

                    if isTempUnlocked {
                        Text("⌥ Unlocked")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.orange.opacity(0.16)))
                    }

                    Spacer(minLength: 4)

                    if isHovering || isTempUnlocked {
                        Slider(
                            value: Binding(
                                get: { pinState.opacity },
                                set: { manager.setOpacity(cardId: cardId, opacity: $0) }
                            ),
                            in: 0.30...1.0
                        )
                        .controlSize(.mini)
                        .frame(width: 56)
                        .help("Opacity (30–100%)")

                        Button {
                            manager.setClickThrough(cardId: cardId, enabled: !pinState.clickThrough)
                        } label: {
                            Image(systemName: pinState.clickThrough ? "hand.raised.slash.fill" : "hand.raised")
                                .font(.system(size: 11))
                                .foregroundStyle(pinState.clickThrough ? .orange : .secondary)
                        }
                        .buttonStyle(.plain)
                        .help(pinState.clickThrough ? "Unlock Click-Through" : "Enable Click-Through (hold ⌥ to unlock)")

                        Button {
                            manager.setHideFromCapture(cardId: cardId, hidden: !pinState.hideFromCapture)
                        } label: {
                            Image(systemName: pinState.hideFromCapture ? "eye.slash.fill" : "eye")
                                .font(.system(size: 11))
                                .foregroundStyle(pinState.hideFromCapture ? theme.accent : .secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Hide from screen sharing")
                    }

                    Button {
                        manager.unpinCard(cardId: cardId)
                    } label: {
                        Image(systemName: "pin.slash")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Unpin")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    ZStack {
                        Color.primary.opacity(0.05)
                        PinnedWindowDragHeaderView()
                    }
                )

                Divider().opacity(0.35)

                // Live Card Body (zero-restart live TerminalView / BrowserWebView or actionable snippet/notes)
                pinnedBody(for: card)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .contentPanelSurface(cornerRadius: 12, elevation: 18)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isTempUnlocked ? Color.orange : Color.clear, lineWidth: 2)
            )
            .onHover { hovering in
                isHovering = hovering
            }
        }
    }

    @ViewBuilder
    private func pinnedBody(for card: Card) -> some View {
        switch card.cardType {
        case .terminal:
            #if DIRECT_DISTRIBUTION
            let cfg = store.effectiveTerminalConfig(for: card)
            let session = store.terminalManager.getOrCreateSession(
                for: card,
                workingDirectoryOverride: cfg.effectiveDirectory
            )
            EmbeddedTerminalView(
                session: session,
                workingDirectory: cfg.effectiveDirectory,
                isDark: theme.isDark
            )
            .padding(4)
            #else
            VStack(spacing: 6) {
                Image(systemName: "terminal")
                    .font(.system(size: 18))
                    .foregroundStyle(.secondary)
                Text("Live Terminal cards run in Summon Direct.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            #endif

        case .browser:
            let session = store.browserManager.getOrCreateSession(for: card)
            Group {
                if let webView = session.webView {
                    BrowserWebViewContainer(webView: webView)
                } else {
                    VStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text(card.browserURL)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button("Load Page") {
                            session.ensureLive(homeURL: card.browserURL)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onAppear {
                        session.ensureLive(homeURL: card.browserURL)
                    }
                }
            }

        case .scratchpad:
            ScratchpadCardBodyView(card: card, store: store)
                .padding(6)

        case .checklist:
            ChecklistCardBodyView(card: card, store: store)
                .padding(6)

        case .fileBoard:
            FileBoardCardBodyView(card: card, store: store, isHostedInPinnedPanel: true)
                .padding(6)

        case .aiTask:
            let runState = store.aiTaskManager.state(for: card.id)
            VStack(alignment: .leading, spacing: 8) {
                ScrollView {
                    Text(runState.lastCompletedMarkdown.isEmpty ? (runState.statusSubtitle.isEmpty ? "Click Run to execute AI Task" : runState.statusSubtitle) : runState.lastCompletedMarkdown)
                        .font(.system(size: 12.5))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                HStack {
                    Text(runState.status.rawValue.capitalized)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Run") {
                        store.activateCard(cardId: card.id, forceNewAITaskRun: true, allowInactiveProfile: true)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            .padding(10)

        case .aiChat:
            #if DIRECT_DISTRIBUTION
            if let session = store.aiQuickChatManager.session(for: card.id) {
                EmbeddedTerminalView(
                    session: session,
                    workingDirectory: card.typePayload.aiChatPayload?.workingDirectory ?? "~",
                    isDark: theme.isDark,
                    autoStartShellIfStopped: false
                )
                .padding(4)
            } else {
                VStack(spacing: 8) {
                    Text("AI Quick Chat is closed.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Button("Start Chat") {
                        store.activateCard(cardId: card.id, allowInactiveProfile: true)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(12)
            }
            #else
            Text("Interactive AI Quick Chat requires Summon Direct.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(12)
            #endif

        default:
            let literalPreview = card.literalTextRuns.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            VStack(alignment: .leading, spacing: 8) {
                ScrollView {
                    Text(literalPreview.isEmpty ? card.cardDescription : literalPreview)
                        .font(.system(size: 12.5))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                HStack {
                    Spacer()
                    Button(CardBehaviorRegistry.primaryActionAccessibilityLabel(for: card.cardType)) {
                        store.activateCard(cardId: card.id, allowInactiveProfile: true)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            .padding(10)
        }
    }
}

private struct PinnedWindowDragHeaderView: NSViewRepresentable {
    final class DragNSView: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
    func makeNSView(context: Context) -> DragNSView { DragNSView() }
    func updateNSView(_ nsView: DragNSView, context: Context) {}
}

private struct BrowserWebViewContainer: NSViewRepresentable {
    let webView: NSView
    func makeNSView(context: Context) -> NSView {
        let host = NSView()
        attach(webView, to: host)
        return host
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        if webView.superview !== nsView {
            attach(webView, to: nsView)
        }
    }
    private func attach(_ child: NSView, to host: NSView) {
        child.removeFromSuperview()
        child.frame = host.bounds
        child.autoresizingMask = [.width, .height]
        host.addSubview(child)
    }
}

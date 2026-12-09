import SwiftUI
import AppKit
import QuickLookUI
import UniformTypeIdentifiers

// MARK: - Outward OS File-Drag State Machine (`EXP06`, `OQ-CARD-08`, `EXP-W3-FILE-DRAG`)

/// Pure testable state machine enforcing the AppKit/Win32 invariant:
/// Never call `panel.orderOut` / `win.hide()` mid-drag (which cancels the active OS drop!).
/// Instead, once the cursor exits the File Board card bounds by `> 24 pt`, fade overlay to `alpha = 0` + click-through,
/// and defer `hideOverlay` strictly until `draggingSessionEnded()` fires!
public struct OutwardFileDragStateMachine: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case idle
        case draggingInsideCard
        case draggingFadedOverlay // alpha=0 + ignoresMouseEvents=true, panel STILL ordered-in!
    }

    public enum Action: Equatable, Sendable {
        case none
        case fadeOverlayClickThroughKeepOrderedIn
        case completeDragAndHideOverlay
    }

    public private(set) var phase: Phase = .idle
    public private(set) var didDeferOrderOutUntilEnd: Bool = true
    private var cardScreenBounds: CGRect = .zero

    public init() {}

    public mutating func beginDrag(cardScreenBounds: CGRect) {
        self.cardScreenBounds = cardScreenBounds
        self.phase = .draggingInsideCard
    }

    public mutating func pointerMoved(screenPoint: CGPoint, exitMargin: CGFloat = 24) -> Action {
        guard phase == .draggingInsideCard else { return .none }
        let expanded = cardScreenBounds.insetBy(dx: -exitMargin, dy: -exitMargin)
        if !expanded.contains(screenPoint) {
            phase = .draggingFadedOverlay
            return .fadeOverlayClickThroughKeepOrderedIn
        }
        return .none
    }

    public mutating func dragSessionEnded() -> Action {
        let wasFaded = (phase == .draggingFadedOverlay)
        phase = .idle
        return wasFaded ? .completeDragAndHideOverlay : .none
    }
}

/// Shared native Quick Look presenter for File Board items (`EXP06`).
@MainActor
private final class FileBoardQuickLookPresenter: NSObject, QLPreviewPanelDataSource {
    static let shared = FileBoardQuickLookPresenter()
    private var previewURL: URL?
    private var didStartSecurityScope = false
    private var closeObserver: NSObjectProtocol?

    func present(url: URL) {
        releaseScope()
        if url.isFileURL {
            didStartSecurityScope = url.startAccessingSecurityScopedResource()
        }
        previewURL = url
        guard let panel = QLPreviewPanel.shared() else {
            releaseScope()
            return
        }
        installCloseObserver(for: panel)
        panel.dataSource = self
        // Float above both OverlayPanel (.floating) and PinnedCardPanels (.floating + 2) so Quick Look from a pinned File Board stays in front.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 3)
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    private func installCloseObserver(for panel: QLPreviewPanel) {
        if let closeObserver {
            NotificationCenter.default.removeObserver(closeObserver)
            self.closeObserver = nil
        }
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handlePanelClosed()
            }
        }
    }

    private func handlePanelClosed() {
        releaseScope()
        previewURL = nil
        if let closeObserver {
            NotificationCenter.default.removeObserver(closeObserver)
            self.closeObserver = nil
        }
    }

    private func releaseScope() {
        if didStartSecurityScope, let previewURL {
            previewURL.stopAccessingSecurityScopedResource()
        }
        didStartSecurityScope = false
    }

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { previewURL != nil ? 1 : 0 }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        MainActor.assumeIsolated { previewURL as NSURL? }
    }
}

/// Native AppKit `NSDraggingSource` view supporting single-file and multi-file (`Drag All`) OS drags
/// while driving `OutwardFileDragStateMachine` safely across macOS Spaces.
final class FileBoardNativeDragHandleView: NSView, NSDraggingSource {
    var urlsProvider: (() -> (urls: [URL], tempDir: URL?))?
    var cardBoundsProvider: (() -> CGRect)?
    var onFadeOverlayForOutwardDrag: (() -> Void)?
    var onDragSessionFinished: ((Bool) -> Void)?
    var onSingleClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var requiresDragThreshold: Bool = false

    private var stateMachine = OutwardFileDragStateMachine()
    private var activeSecurityScopedURLs: [URL] = []
    private var activeStagingTempDir: URL?

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : [.copy, .move]
    }

    override func mouseDown(with event: NSEvent) {
        if requiresDragThreshold {
            let downPt = event.locationInWindow
            var beganDrag = false
            window?.trackEvents(
                matching: [.leftMouseDragged, .leftMouseUp],
                timeout: 10.0,
                mode: .eventTracking
            ) { [weak self] nextEvent, stop in
                guard let self, let nextEvent else { stop.pointee = true; return }
                if nextEvent.type == .leftMouseUp {
                    stop.pointee = true
                    if !beganDrag {
                        if event.clickCount >= 2 {
                            self.onDoubleClick?()
                        } else {
                            self.onSingleClick?()
                        }
                    }
                    return
                }
                let dist = hypot(nextEvent.locationInWindow.x - downPt.x, nextEvent.locationInWindow.y - downPt.y)
                if dist >= 4 {
                    beganDrag = true
                    stop.pointee = true
                    self.startOSDrag(with: event)
                }
            }
            return
        }
        startOSDrag(with: event)
    }

    private func startOSDrag(with event: NSEvent) {
        let staged: (urls: [URL], tempDir: URL?) = urlsProvider?() ?? ([], nil)
        let urls = staged.urls
        guard !urls.isEmpty else {
            if let tempDir = staged.tempDir {
                try? FileManager.default.removeItem(at: tempDir)
            }
            return
        }

        releaseActiveSecurityScope()
        activeStagingTempDir = staged.tempDir
        activeSecurityScopedURLs = urls.filter { $0.isFileURL && $0.startAccessingSecurityScopedResource() }

        let items: [NSDraggingItem] = urls.enumerated().map { idx, url in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 36, height: 36)
            let pt = convert(event.locationInWindow, from: nil)
            let frame = NSRect(x: pt.x - 18 + CGFloat(idx * 4), y: pt.y - 18 - CGFloat(idx * 4), width: 36, height: 36)
            item.setDraggingFrame(frame, contents: icon)
            return item
        }

        let cardBounds = cardBoundsProvider?() ?? window?.convertToScreen(convert(bounds, to: nil)) ?? .zero
        stateMachine.beginDrag(cardScreenBounds: cardBounds)
        beginDraggingSession(with: items, event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) {
        if stateMachine.pointerMoved(screenPoint: screenPoint) == .fadeOverlayClickThroughKeepOrderedIn {
            onFadeOverlayForOutwardDrag?()
        }
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        releaseActiveSecurityScope()
        if let dirToClean = activeStagingTempDir {
            activeStagingTempDir = nil
            // Keep staged hardlinks alive briefly so target apps finish async file reads before cleanup.
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 60) {
                try? FileManager.default.removeItem(at: dirToClean)
            }
        }
        let shouldHide = stateMachine.dragSessionEnded() == .completeDragAndHideOverlay
        onDragSessionFinished?(shouldHide)
    }

    private func releaseActiveSecurityScope() {
        for url in activeSecurityScopedURLs {
            url.stopAccessingSecurityScopedResource()
        }
        activeSecurityScopedURLs.removeAll()
    }
}

/// Transparent native OS drag-hit overlay placed over a SwiftUI pill so text sizing, centering, and theme colors stay 100% SwiftUI-native.
private struct NativeDragPillRepresentable: NSViewRepresentable {
    let cardSize: CGSize
    let urlsProvider: () -> (urls: [URL], tempDir: URL?)
    let onFadeOverlay: () -> Void
    let onDragEnded: (Bool) -> Void

    func makeNSView(context: Context) -> FileBoardNativeDragHandleView {
        let v = FileBoardNativeDragHandleView(frame: .zero)
        updateCallbacks(v)
        return v
    }

    func updateNSView(_ nsView: FileBoardNativeDragHandleView, context: Context) {
        updateCallbacks(nsView)
    }

    private func updateCallbacks(_ v: FileBoardNativeDragHandleView) {
        let size = cardSize
        v.urlsProvider = urlsProvider
        v.cardBoundsProvider = { [weak v] in
            guard let v, let window = v.window else { return .zero }
            let pillRect = window.convertToScreen(v.convert(v.bounds, to: nil))
            let w = max(pillRect.width, size.width)
            let h = max(pillRect.height, size.height)
            // Drag pill sits near the top-right header edge; AppKit screen Y increases upward.
            return CGRect(x: pillRect.maxX - w, y: pillRect.maxY - h, width: w, height: h)
        }
        v.onFadeOverlayForOutwardDrag = onFadeOverlay
        v.onDragSessionFinished = onDragEnded
    }
}

/// Transparent single-item native OS drag overlay for individual grid tiles and list rows.
private struct SingleItemDragOverlay: NSViewRepresentable {
    let cardSize: CGSize
    let urlsProvider: () -> (urls: [URL], tempDir: URL?)
    let onSingleClick: () -> Void
    let onDoubleClick: () -> Void
    let onFadeOverlay: () -> Void
    let onDragEnded: (Bool) -> Void

    func makeNSView(context: Context) -> FileBoardNativeDragHandleView {
        let v = FileBoardNativeDragHandleView(frame: .zero)
        v.requiresDragThreshold = true
        updateCallbacks(v)
        return v
    }

    func updateNSView(_ nsView: FileBoardNativeDragHandleView, context: Context) {
        nsView.requiresDragThreshold = true
        updateCallbacks(nsView)
    }

    private func updateCallbacks(_ v: FileBoardNativeDragHandleView) {
        let size = cardSize
        v.urlsProvider = urlsProvider
        v.onSingleClick = onSingleClick
        v.onDoubleClick = onDoubleClick
        v.cardBoundsProvider = { [weak v] in
            guard let v, let window = v.window else { return .zero }
            let tileRect = window.convertToScreen(v.convert(v.bounds, to: nil))
            return CGRect(
                x: tileRect.midX - size.width / 2,
                y: tileRect.midY - size.height / 2,
                width: max(tileRect.width, size.width),
                height: max(tileRect.height, size.height)
            )
        }
        v.onFadeOverlayForOutwardDrag = onFadeOverlay
        v.onDragSessionFinished = onDragEnded
    }
}

private struct OversizedFilePrompt: Identifiable {
    let id = UUID()
    let url: URL
    let hasScopedAccess: Bool
    let isBoardCapExceeded: Bool
}

/// Interactive Cross-Space `File Board` Card Body (`EXP06`, `OQ-CARD-08`, `OQ-CARD-09`).
struct FileBoardCardBodyView: View {
    let card: Card
    let store: CanvasStore
    var foregroundColor: Color = .primary
    var isHostedInPinnedPanel: Bool = false

    @State private var isDropTargeted: Bool = false
    @State private var oversizedPrompts: [OversizedFilePrompt] = []
    @State private var undoClearItems: [FileBoardItem]? = nil
    @State private var undoClearTask: Task<Void, Never>? = nil
    @State private var selectedItemId: UUID? = nil
    @State private var renderedBoardSize: CGSize = .zero
    @FocusState private var isBoardFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    private var payload: FileBoardPayload {
        card.typePayload.fileBoardPayload ?? FileBoardPayload()
    }

    private var effectiveDragBoundsSize: CGSize {
        if renderedBoardSize.width > 40 && renderedBoardSize.height > 40 {
            return CGSize(width: renderedBoardSize.width, height: renderedBoardSize.height + 36)
        }
        return CGSize(width: card.frame.width, height: card.frame.height)
    }

    var body: some View {
        let items = payload.items
        VStack(spacing: 0) {
            // Header strip: Grid/List toggle, + Add, Paste, Drag All (N), Clear
            HStack(spacing: 5) {
                Button {
                    var next = payload
                    next.viewMode = (next.viewMode == .grid) ? .list : .grid
                    store.updateCardTypePayload(cardId: card.id, typePayload: .fileBoard(next))
                } label: {
                    Image(systemName: payload.viewMode == .grid ? "list.bullet" : "square.grid.2x2")
                        .font(.system(size: 10.5))
                        .foregroundStyle(foregroundColor.opacity(0.75))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .summonTooltip("Toggle Grid / List view")

                Button {
                    pickAndAddFiles()
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(foregroundColor.opacity(0.85))
                        .padding(.horizontal, 4)
                        .frame(minHeight: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    pasteFromClipboard()
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 10.5))
                        .foregroundStyle(foregroundColor.opacity(0.75))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .summonTooltip("Paste screenshot, file, or URL (⌘V)")

                Spacer()

                if !items.isEmpty {
                    Text("Drag All (\(items.count))")
                        .font(LumenFontRegistry.uiFont(size: 10.5, weight: .semibold))
                        .foregroundStyle(cardEffectiveIconAccent(for: card, theme: theme, foregroundColor: foregroundColor))
                        .lineLimit(1)
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .background(Capsule().fill(theme.accent.opacity(theme.isDark ? 0.22 : 0.14)))
                        .overlay(
                            NativeDragPillRepresentable(
                                cardSize: effectiveDragBoundsSize,
                                urlsProvider: { stagedDragURLs(for: items) },
                                onFadeOverlay: {
                                    if !isHostedInPinnedPanel { store.onFadeOverlayForFileDrag?() }
                                },
                                onDragEnded: { shouldHide in
                                    if !isHostedInPinnedPanel { store.onFinishOverlayFileDrag?(shouldHide) }
                                }
                            )
                        )
                        .summonTooltip("Drag all \(items.count) items into another app")

                    Button {
                        clearBoardWithUndo()
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10))
                            .foregroundStyle(foregroundColor.opacity(0.65))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Clear board", subtitle: "Keeps original disk files intact")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)

            if let prompt = oversizedPrompts.first {
                HStack(spacing: 6) {
                    Text(
                        prompt.isBoardCapExceeded
                            ? "Exceeds 100 MB board limit (\(prompt.url.lastPathComponent)):"
                            : "Over 25 MB vault limit (\(prompt.url.lastPathComponent)):"
                    )
                    .font(.system(size: 10.5))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    if oversizedPrompts.count > 1 {
                        Text("+\(oversizedPrompts.count - 1)")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Button("Add Shortcut") {
                        let current = oversizedPrompts.removeFirst()
                        addFile(url: current.url, forceShortcut: true, alreadyScoped: current.hasScopedAccess)
                        if current.hasScopedAccess {
                            current.url.stopAccessingSecurityScopedResource()
                        }
                    }
                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                    Button("Dismiss") {
                        let current = oversizedPrompts.removeFirst()
                        if current.hasScopedAccess {
                            current.url.stopAccessingSecurityScopedResource()
                        }
                    }
                    .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.orange.opacity(0.14))
            }

            if undoClearItems != nil {
                HStack(spacing: 6) {
                    Text("Board cleared")
                        .font(.system(size: 10.5))
                    Spacer()
                    Button("Undo") {
                        undoClearTask?.cancel()
                        undoClearTask = nil
                        if let prev = undoClearItems {
                            store.releaseUndoProtectedAssets(for: prev)
                            var next = payload
                            next.items = prev
                            store.updateCardTypePayload(cardId: card.id, typePayload: .fileBoard(next))
                            undoClearItems = nil
                        }
                    }
                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(theme.accent.opacity(0.14))
            }

            if items.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 18))
                        .foregroundStyle(foregroundColor.opacity(0.45))
                    Text("Drop files, screenshots, or URLs here")
                        .font(.system(size: 11))
                        .foregroundStyle(foregroundColor.opacity(0.55))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture {
                    _ = store.focusSurface(.card(card.id))
                }
                .padding(8)
            } else if payload.viewMode == .grid {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 74, maximum: 110), spacing: 6)], spacing: 6) {
                        ForEach(items) { item in
                            fileGridTile(item)
                        }
                    }
                    .padding(6)
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(items) { item in
                            fileListRow(item)
                        }
                    }
                    .padding(6)
                }
            }
        }
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { renderedBoardSize = geo.size }
                    .onChange(of: geo.size) { _, next in renderedBoardSize = next }
            }
        )
        .focusable(true)
        .focusEffectDisabled()
        .focused($isBoardFocused)
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isDropTargeted ? theme.accent : Color.clear, lineWidth: 2)
        )
        .onDrop(of: [.fileURL, .url, .image], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
            return true
        }
        .onPasteCommand(of: [.fileURL, .url, .image, .plainText]) { _ in
            pasteFromClipboard()
        }
        .onKeyPress(.space) {
            guard let id = selectedItemId,
                  let item = payload.items.first(where: { $0.id == id }) else {
                return .ignored
            }
            quickLookItem(item)
            return .handled
        }
        .onDisappear {
            for prompt in oversizedPrompts where prompt.hasScopedAccess {
                prompt.url.stopAccessingSecurityScopedResource()
            }
            oversizedPrompts.removeAll()
        }
    }

    @ViewBuilder
    private func fileItemContextMenu(_ item: FileBoardItem) -> some View {
        Button("Open") { openItem(item) }
        if item.mode != .url {
            Button("Quick Look") { quickLookItem(item) }
        }
        if let url = resolveURL(for: item) {
            Button("Reveal in Finder") {
                let accessed = url.isFileURL ? url.startAccessingSecurityScopedResource() : false
                NSWorkspace.shared.activateFileViewerSelecting([url])
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            Button("Copy File") {
                let accessed = url.isFileURL ? url.startAccessingSecurityScopedResource() : false
                let urlToCopy: URL = (item.mode == .managed)
                    ? store.imageStore.stageFileForOutwardDrag(sourceURL: url, displayName: item.name)
                    : url
                NSPasteboard.general.clearContents()
                NSPasteboard.general.writeObjects([urlToCopy as NSURL])
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
        }
        Divider()
        Button("Remove from Board", role: .destructive) { removeItem(item.id) }
    }

    @ViewBuilder
    private func fileGridTile(_ item: FileBoardItem) -> some View {
        let isSelected = selectedItemId == item.id
        let tileAccent = cardEffectiveIconAccent(for: card, theme: theme, foregroundColor: foregroundColor)
        let shape = RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
        VStack(spacing: 4) {
            Image(systemName: iconName(for: item))
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(isSelected ? tileAccent : foregroundColor.opacity(0.82))
            Text(item.name)
                .font(LumenFontRegistry.uiFont(size: 10.5, weight: .medium))
                .foregroundStyle(foregroundColor)
                .lineLimit(1)
            Text(item.mode == .managed ? ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file) : (item.mode == .url ? "Link" : "Shortcut"))
                .font(LumenFontRegistry.monoFont(size: 9, weight: .regular))
                .foregroundStyle(foregroundColor.opacity(0.55))
        }
        .padding(7)
        .frame(maxWidth: .infinity)
        .background(shape.fill(isSelected ? tileAccent.opacity(0.14) : foregroundColor.opacity(0.045)))
        .overlay(shape.strokeBorder(isSelected ? tileAccent.opacity(0.55) : foregroundColor.opacity(0.14), lineWidth: 1))
        .overlay(
            SingleItemDragOverlay(
                cardSize: effectiveDragBoundsSize,
                urlsProvider: { stagedDragURLs(for: [item]) },
                onSingleClick: {
                    selectedItemId = item.id
                    isBoardFocused = true
                    store.focusSurface(.card(card.id))
                },
                onDoubleClick: { openItem(item) },
                onFadeOverlay: {
                    if !isHostedInPinnedPanel { store.onFadeOverlayForFileDrag?() }
                },
                onDragEnded: { shouldHide in
                    if !isHostedInPinnedPanel { store.onFinishOverlayFileDrag?(shouldHide) }
                }
            )
        )
        .contextMenu { fileItemContextMenu(item) }
    }

    @ViewBuilder
    private func fileListRow(_ item: FileBoardItem) -> some View {
        let isSelected = selectedItemId == item.id
        let tileAccent = cardEffectiveIconAccent(for: card, theme: theme, foregroundColor: foregroundColor)
        let shape = RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: iconName(for: item))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(isSelected ? tileAccent : foregroundColor.opacity(0.78))
                Text(item.name)
                    .font(LumenFontRegistry.uiFont(size: 11.5, weight: .medium))
                    .foregroundStyle(foregroundColor)
                    .lineLimit(1)
                Spacer()
                Text(item.mode == .managed ? ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file) : (item.mode == .url ? "Link" : "Shortcut"))
                    .font(LumenFontRegistry.monoFont(size: 9.5, weight: .regular))
                    .foregroundStyle(foregroundColor.opacity(0.55))
            }
            .overlay(
                SingleItemDragOverlay(
                    cardSize: effectiveDragBoundsSize,
                    urlsProvider: { stagedDragURLs(for: [item]) },
                    onSingleClick: {
                        selectedItemId = item.id
                        isBoardFocused = true
                        store.focusSurface(.card(card.id))
                    },
                    onDoubleClick: { openItem(item) },
                    onFadeOverlay: {
                        if !isHostedInPinnedPanel { store.onFadeOverlayForFileDrag?() }
                    },
                    onDragEnded: { shouldHide in
                        if !isHostedInPinnedPanel { store.onFinishOverlayFileDrag?(shouldHide) }
                    }
                )
            )
            Button {
                removeItem(item.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5))
                    .foregroundStyle(foregroundColor.opacity(0.5))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .summonTooltip("Remove from board")
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(shape.fill(isSelected ? tileAccent.opacity(0.14) : foregroundColor.opacity(0.045)))
        .overlay(shape.strokeBorder(isSelected ? tileAccent.opacity(0.50) : foregroundColor.opacity(0.12), lineWidth: 1))
        .contextMenu { fileItemContextMenu(item) }
    }

    private func iconName(for item: FileBoardItem) -> String {
        if item.mode == .url { return "link" }
        switch item.fileExt.lowercased() {
        case "png", "jpg", "jpeg", "webp", "svg", "gif", "heic": return "photo"
        case "pdf": return "doc.richtext"
        case "zip", "tar", "gz": return "archivebox"
        default: return item.mode == .shortcut ? "folder.badge.gearshape" : "doc.fill"
        }
    }

    private func pickAndAddFiles() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        // Float above both OverlayPanel (.floating) and PinnedCardPanels (.floating + 2) so the file picker from a pinned File Board stays in front.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 3)
        if NativePanelPresenter.runModal(panel, store: store) == .OK {
            let preferShortcut = payload.defaultStorageMode == .shortcut
            for url in panel.urls {
                addFile(url: url, forceShortcut: preferShortcut)
            }
        }
    }

    private func pasteFromClipboard() {
        let pb = NSPasteboard.general
        if let urls = pb.readObjects(forClasses: [NSURL.self]) as? [URL], !urls.isEmpty {
            let preferShortcut = payload.defaultStorageMode == .shortcut
            for url in urls {
                if url.isFileURL {
                    addFile(url: url, forceShortcut: preferShortcut)
                } else {
                    addWebURL(url)
                }
            }
            return
        }
        if let img = NSImage(pasteboard: pb), let tiff = img.tiffRepresentation {
            let cardId = card.id
            let imageStore = store.imageStore
            Task.detached(priority: .userInitiated) {
                guard let rep = NSBitmapImageRep(data: tiff),
                      let png = rep.representation(using: .png, properties: [:]) else { return }
                let fmt = DateFormatter()
                fmt.dateFormat = "yyyy-MM-dd HH.mm.ss"
                let name = "Screenshot \(fmt.string(from: Date())).png"
                let result = Result { try imageStore.importVaultFile(data: png, fileExtension: "png") }
                await MainActor.run {
                    switch result {
                    case .success(let sha256):
                        let currentTotal = store.cardsById[cardId]?.typePayload.fileBoardPayload?.totalManagedBytes ?? 0
                        if currentTotal + Int64(png.count) > FileBoardPayload.maxBoardTotalBytes {
                            store.errorBanner = "File Board reached the 100 MB managed vault limit."
                            return
                        }
                        store.appendFileBoardItems(cardId: cardId, items: [
                            FileBoardItem(
                                name: name,
                                mode: .managed,
                                assetSha256: sha256,
                                fileExt: "png",
                                mimeType: "image/png",
                                byteSize: Int64(png.count)
                            )
                        ])
                    case .failure(let err):
                        store.errorBanner = err.localizedDescription
                    }
                }
            }
            return
        }
        if let str = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           let url = URL(string: str), let scheme = url.scheme?.lowercased(),
           (scheme == "http" || scheme == "https") {
            addWebURL(url)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) {
        let preferShortcut = payload.defaultStorageMode == .shortcut
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let resolvedURL: URL?
                    if let data = item as? Data {
                        resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let u = item as? URL {
                        resolvedURL = u
                    } else {
                        resolvedURL = nil
                    }
                    guard let url = resolvedURL else { return }
                    Task { @MainActor in
                        addFile(url: url, forceShortcut: preferShortcut)
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                    let resolvedURL: URL? = (item as? URL) ?? (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                    guard let url = resolvedURL, let scheme = url.scheme?.lowercased(),
                          (scheme == "http" || scheme == "https") else { return }
                    Task { @MainActor in
                        addWebURL(url)
                    }
                }
            } else if let matchedType = ImageAssetStore.allowedImageUTTypes.first(where: {
                provider.hasItemConformingToTypeIdentifier($0.identifier)
            }) ?? (provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) ? UTType.image : nil) {
                let cardId = card.id
                let imageStore = store.imageStore
                let ext = matchedType.preferredFilenameExtension ?? "png"
                let mime = matchedType.preferredMIMEType ?? "image/png"
                provider.loadDataRepresentation(forTypeIdentifier: matchedType.identifier) { data, _ in
                    guard let data, !data.isEmpty else { return }
                    Task.detached(priority: .userInitiated) {
                        let result = Result { try imageStore.importVaultFile(data: data, fileExtension: ext) }
                        await MainActor.run {
                            switch result {
                            case .success(let sha):
                                let currentTotal = store.cardsById[cardId]?.typePayload.fileBoardPayload?.totalManagedBytes ?? 0
                                if currentTotal + Int64(data.count) > FileBoardPayload.maxBoardTotalBytes {
                                    store.errorBanner = "File Board reached the 100 MB managed vault limit."
                                    return
                                }
                                store.appendFileBoardItems(cardId: cardId, items: [
                                    FileBoardItem(
                                        name: "Dropped Image.\(ext)",
                                        mode: .managed,
                                        assetSha256: sha,
                                        fileExt: ext,
                                        mimeType: mime,
                                        byteSize: Int64(data.count)
                                    )
                                ])
                            case .failure(let err):
                                store.errorBanner = err.localizedDescription
                            }
                        }
                    }
                }
            }
        }
    }

    private func addFile(url: URL, forceShortcut: Bool, alreadyScoped: Bool = false) {
        let accessed = alreadyScoped ? false : url.startAccessingSecurityScopedResource()
        var releaseOnReturn = accessed
        defer { if releaseOnReturn { url.stopAccessingSecurityScopedResource() } }

        let resolvedTargetURL = url.resolvingSymlinksInPath()
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: resolvedTargetURL.path, isDirectory: &isDir)
        guard exists else { return }

        if isDir.boolValue || forceShortcut {
            let itemId = UUID()
            // Store security-scoped bookmark in machine-local card_local_overrides (`OQ-CARD-09`)
            #if DIRECT_DISTRIBUTION
            let bookmarkOptions: URL.BookmarkCreationOptions = []
            #else
            let bookmarkOptions: URL.BookmarkCreationOptions = [.withSecurityScope]
            #endif
            if let bookmark = try? url.bookmarkData(options: bookmarkOptions, includingResourceValuesForKeys: nil, relativeTo: nil) {
                store.setLocalBookmark(cardId: card.id, itemKey: itemId.uuidString, bookmarkBase64: bookmark.base64EncodedString())
            }
            store.appendFileBoardItems(cardId: card.id, items: [
                FileBoardItem(
                    id: itemId,
                    name: url.lastPathComponent,
                    mode: .shortcut,
                    assetSha256: nil,
                    fileExt: url.pathExtension.lowercased(),
                    mimeType: isDir.boolValue ? "inode/directory" : "application/octet-stream",
                    byteSize: 0,
                    shortcutPath: TerminalPathNormalizer.normalizeForStorage(url.path)
                )
            ])
            return
        }

        // Check resolved file size (following symlinks so symlinks to huge files never bypass the 25 MB / 100 MB caps!)
        let values = try? resolvedTargetURL.resourceValues(forKeys: [.fileSizeKey])
        let size = Int64(values?.fileSize ?? 0)
        let exceedsSingleCap = size > FileBoardPayload.maxSingleFileBytes
        let exceedsBoardCap = (payload.totalManagedBytes + size) > FileBoardPayload.maxBoardTotalBytes
        if exceedsSingleCap || exceedsBoardCap {
            oversizedPrompts.append(
                OversizedFilePrompt(
                    url: url,
                    hasScopedAccess: accessed || alreadyScoped,
                    isBoardCapExceeded: !exceedsSingleCap && exceedsBoardCap
                )
            )
            releaseOnReturn = false // Keep access alive until user confirms or cancels shortcut fallback!
            return
        }

        // Offload up to 25 MB file read + SHA-256 + atomic fsync vault write off `@MainActor`
        releaseOnReturn = false
        let cardId = card.id
        let imageStore = store.imageStore
        let filename = url.lastPathComponent
        let keepScoped = accessed || alreadyScoped
        Task.detached(priority: .userInitiated) {
            let result = Result { try imageStore.importVaultFile(from: url) }
            await MainActor.run {
                switch result {
                case .success(let staged):
                    // Re-validate total board cap on `@MainActor` after parallel multi-drops finish so concurrent
                    // imports can never silently breach `maxBoardTotalBytes` (100 MB).
                    let currentTotal = store.cardsById[cardId]?.typePayload.fileBoardPayload?.totalManagedBytes ?? 0
                    if (currentTotal + staged.byteSize) > FileBoardPayload.maxBoardTotalBytes {
                        oversizedPrompts.append(
                            OversizedFilePrompt(
                                url: url,
                                hasScopedAccess: keepScoped,
                                isBoardCapExceeded: true
                            )
                        )
                        store.pruneUnreferencedImageAssets()
                        return
                    }
                    if keepScoped { url.stopAccessingSecurityScopedResource() }
                    let mime = UTType(filenameExtension: staged.fileExtension)?.preferredMIMEType ?? "application/octet-stream"
                    store.appendFileBoardItems(cardId: cardId, items: [
                        FileBoardItem(
                            name: filename,
                            mode: .managed,
                            assetSha256: staged.sha256,
                            fileExt: staged.fileExtension,
                            mimeType: mime,
                            byteSize: staged.byteSize
                        )
                    ])
                case .failure(let err):
                    if keepScoped { url.stopAccessingSecurityScopedResource() }
                    store.errorBanner = err.localizedDescription
                }
            }
        }
    }

    private func addWebURL(_ url: URL) {
        store.appendFileBoardItems(cardId: card.id, items: [
            FileBoardItem(
                name: url.host ?? url.absoluteString,
                mode: .url,
                fileExt: "url",
                mimeType: "text/uri-list",
                byteSize: 0,
                webUrl: url.absoluteString
            )
        ])
    }

    private func resolveURL(for item: FileBoardItem) -> URL? {
        switch item.mode {
        case .managed:
            _ = store.assetRefreshVersion
            guard let sha = item.assetSha256 else { return nil }
            return store.imageStore.findVaultAssetURL(for: sha, preferredExtension: item.fileExt)
        case .shortcut:
            if let b64 = store.localCardOverrides[card.id]?.bookmarksByKey[item.id.uuidString],
               let data = Data(base64Encoded: b64) {
                var stale = false
                #if DIRECT_DISTRIBUTION
                let resolveOptions: URL.BookmarkResolutionOptions = []
                #else
                let resolveOptions: URL.BookmarkResolutionOptions = [.withSecurityScope]
                #endif
                if let resolved = try? URL(resolvingBookmarkData: data, options: resolveOptions, relativeTo: nil, bookmarkDataIsStale: &stale) {
                    if stale {
                        #if DIRECT_DISTRIBUTION
                        let refreshOpts: URL.BookmarkCreationOptions = []
                        #else
                        let refreshOpts: URL.BookmarkCreationOptions = [.withSecurityScope]
                        #endif
                        let accessed = resolved.startAccessingSecurityScopedResource()
                        if let fresh = try? resolved.bookmarkData(options: refreshOpts, includingResourceValuesForKeys: nil, relativeTo: nil) {
                            store.setLocalBookmark(cardId: card.id, itemKey: item.id.uuidString, bookmarkBase64: fresh.base64EncodedString())
                        }
                        if accessed { resolved.stopAccessingSecurityScopedResource() }
                    }
                    return resolved
                }
            }
            if let path = item.shortcutPath {
                let expanded = (path as NSString).expandingTildeInPath
                return FileManager.default.fileExists(atPath: expanded) ? URL(fileURLWithPath: expanded) : nil
            }
            return nil
        case .url:
            return item.webUrl.flatMap(URL.init(string:))
        }
    }

    private func stagedDragURLs(for items: [FileBoardItem]) -> (urls: [URL], tempDir: URL?) {
        let needsStaging = items.contains(where: { $0.mode == .managed })
        let tempDir: URL? = needsStaging
            ? FileManager.default.temporaryDirectory.appendingPathComponent("SummonDrag-\(UUID().uuidString)", isDirectory: true)
            : nil
        var result: [URL] = []
        for item in items {
            guard let url = resolveURL(for: item), url.isFileURL else { continue }
            if item.mode == .managed {
                result.append(store.imageStore.stageFileForOutwardDrag(sourceURL: url, displayName: item.name, batchDirectory: tempDir))
            } else {
                result.append(url)
            }
        }
        return (result, result.isEmpty ? nil : tempDir)
    }

    private func quickLookItem(_ item: FileBoardItem) {
        guard let url = resolveURL(for: item), url.isFileURL else { return }
        FileBoardQuickLookPresenter.shared.present(url: url)
    }

    private func openItem(_ item: FileBoardItem) {
        guard let url = resolveURL(for: item) else {
            store.errorBanner = "File ‘\(item.name)’ is not available on this Mac."
            return
        }
        if url.isFileURL {
            let accessed = url.startAccessingSecurityScopedResource()
            NSWorkspace.shared.open(url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in
                if accessed {
                    url.stopAccessingSecurityScopedResource()
                }
            }
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    private func removeItem(_ itemId: UUID) {
        var next = payload
        next.items.removeAll { $0.id == itemId }
        store.updateCardTypePayload(cardId: card.id, typePayload: .fileBoard(next))
    }

    private func clearBoardWithUndo() {
        let snapshot = payload.items
        guard !snapshot.isEmpty else { return }
        undoClearItems = snapshot
        store.protectAssetsForUndo(snapshot)
        var next = payload
        next.items = []
        store.updateCardTypePayload(cardId: card.id, typePayload: .fileBoard(next))
        undoClearTask?.cancel()
        undoClearTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            store.releaseUndoProtectedAssets(for: snapshot)
            undoClearItems = nil
            store.pruneUnreferencedImageAssets()
        }
    }
}

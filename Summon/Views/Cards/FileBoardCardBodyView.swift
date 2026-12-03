import SwiftUI
import AppKit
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

/// Native AppKit `NSDraggingSource` view supporting single-file and multi-file (`Drag All`) OS drags
/// while driving `OutwardFileDragStateMachine` safely across macOS Spaces.
final class FileBoardNativeDragHandleView: NSView, NSDraggingSource {
    var urlsProvider: (() -> [URL])?
    var cardBoundsProvider: (() -> CGRect)?
    var onFadeOverlayForOutwardDrag: (() -> Void)?
    var onDragSessionFinished: ((Bool) -> Void)?

    private var stateMachine = OutwardFileDragStateMachine()

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : [.copy, .move]
    }

    override func mouseDown(with event: NSEvent) {
        let urls = urlsProvider?() ?? []
        guard !urls.isEmpty else { return }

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
        let shouldHide = stateMachine.dragSessionEnded() == .completeDragAndHideOverlay
        onDragSessionFinished?(shouldHide)
    }
}

private struct NativeDragPillRepresentable: NSViewRepresentable {
    let label: String
    let urlsProvider: () -> [URL]
    let onFadeOverlay: () -> Void
    let onDragEnded: (Bool) -> Void

    func makeNSView(context: Context) -> FileBoardNativeDragHandleView {
        let v = FileBoardNativeDragHandleView(frame: NSRect(x: 0, y: 0, width: 92, height: 22))
        let field = NSTextField(labelWithString: label)
        field.font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
        field.alignment = .center
        field.frame = v.bounds
        field.autoresizingMask = [.width, .height]
        v.addSubview(field)
        updateCallbacks(v)
        return v
    }

    func updateNSView(_ nsView: FileBoardNativeDragHandleView, context: Context) {
        if let tf = nsView.subviews.first as? NSTextField {
            tf.stringValue = label
        }
        updateCallbacks(nsView)
    }

    private func updateCallbacks(_ v: FileBoardNativeDragHandleView) {
        v.urlsProvider = urlsProvider
        v.onFadeOverlayForOutwardDrag = onFadeOverlay
        v.onDragSessionFinished = onDragEnded
    }
}

/// Interactive Cross-Space `File Board` Card Body (`EXP06`, `OQ-CARD-08`, `OQ-CARD-09`).
struct FileBoardCardBodyView: View {
    let card: Card
    let store: CanvasStore
    let foregroundColor: Color

    @State private var isDropTargeted: Bool = false
    @State private var oversizedPromptURL: URL? = nil
    @State private var undoClearItems: [FileBoardItem]? = nil

    private var payload: FileBoardPayload {
        card.typePayload.fileBoardPayload ?? FileBoardPayload()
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
                }
                .buttonStyle(.plain)
                .help("Toggle Grid / List view")

                Button {
                    pickAndAddFiles()
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(foregroundColor.opacity(0.85))
                }
                .buttonStyle(.plain)

                Button {
                    pasteFromClipboard()
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 10.5))
                        .foregroundStyle(foregroundColor.opacity(0.75))
                }
                .buttonStyle(.plain)
                .help("Paste screenshot, file, or URL (⌘V)")

                Spacer()

                if !items.isEmpty {
                    NativeDragPillRepresentable(
                        label: "Drag All (\(items.count))",
                        urlsProvider: { resolvedLocalURLs(for: items) },
                        onFadeOverlay: { store.onFadeOverlayForFileDrag?() },
                        onDragEnded: { shouldHide in store.onFinishOverlayFileDrag?(shouldHide) }
                    )
                    .frame(width: 84, height: 20)
                    .background(Capsule().fill(Color.accentColor.opacity(0.18)))

                    Button {
                        clearBoardWithUndo()
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10))
                            .foregroundStyle(foregroundColor.opacity(0.65))
                    }
                    .buttonStyle(.plain)
                    .help("Clear board (keeps original disk files intact)")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)

            if let oversizedURL = oversizedPromptURL {
                HStack(spacing: 6) {
                    Text("Over 25 MB vault limit:")
                        .font(.system(size: 10.5))
                    Button("Add as Local Shortcut Instead") {
                        addFile(url: oversizedURL, forceShortcut: true)
                        oversizedPromptURL = nil
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                    Button("Dismiss") { oversizedPromptURL = nil }
                        .controlSize(.mini)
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
                        if let prev = undoClearItems {
                            var next = payload
                            next.items = prev
                            store.updateCardTypePayload(cardId: card.id, typePayload: .fileBoard(next))
                            undoClearItems = nil
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.accentColor.opacity(0.14))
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
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isDropTargeted ? Color.accentColor : Color.clear, lineWidth: 2)
        )
        .onDrop(of: [.fileURL, .url, .image], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
            return true
        }
    }

    @ViewBuilder
    private func fileGridTile(_ item: FileBoardItem) -> some View {
        VStack(spacing: 4) {
            Image(systemName: iconName(for: item))
                .font(.system(size: 20))
                .foregroundStyle(foregroundColor.opacity(0.85))
            Text(item.name)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(foregroundColor)
                .lineLimit(1)
            Text(item.mode == .managed ? ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file) : (item.mode == .url ? "Link" : "Shortcut"))
                .font(.system(size: 9))
                .foregroundStyle(foregroundColor.opacity(0.55))
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 7).fill(foregroundColor.opacity(0.06)))
        .onTapGesture(count: 2) { openItem(item) }
        .contextMenu {
            Button("Open") { openItem(item) }
            if let url = resolveURL(for: item) {
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                Button("Copy File") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.writeObjects([url as NSURL])
                }
            }
            Divider()
            Button("Remove from Board", role: .destructive) { removeItem(item.id) }
        }
    }

    @ViewBuilder
    private func fileListRow(_ item: FileBoardItem) -> some View {
        HStack(spacing: 6) {
            Image(systemName: iconName(for: item))
                .font(.system(size: 12))
                .foregroundStyle(foregroundColor.opacity(0.8))
            Text(item.name)
                .font(.system(size: 11.5))
                .foregroundStyle(foregroundColor)
                .lineLimit(1)
            Spacer()
            Text(item.mode == .managed ? ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file) : item.mode.rawValue)
                .font(.system(size: 10))
                .foregroundStyle(foregroundColor.opacity(0.55))
            Button {
                removeItem(item.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5))
                    .foregroundStyle(foregroundColor.opacity(0.5))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(foregroundColor.opacity(0.05)))
        .onTapGesture(count: 2) { openItem(item) }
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
        panel.level = .floating
        if panel.runModal() == .OK {
            for url in panel.urls {
                addFile(url: url, forceShortcut: payload.defaultStorageMode == .shortcut)
            }
        }
    }

    private func pasteFromClipboard() {
        let pb = NSPasteboard.general
        if let urls = pb.readObjects(forClasses: [NSURL.self]) as? [URL], !urls.isEmpty {
            for url in urls {
                if url.isFileURL {
                    addFile(url: url, forceShortcut: payload.defaultStorageMode == .shortcut)
                } else {
                    addWebURL(url)
                }
            }
            return
        }
        if let img = NSImage(pasteboard: pb),
           let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            let fmt = DateFormatter()
            fmt.dateFormat = "yyyy-MM-dd HH.mm.ss"
            let name = "Screenshot \(fmt.string(from: Date())).png"
            addManagedData(png, filename: name, ext: "png", mimeType: "image/png")
            return
        }
        if let str = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           let url = URL(string: str), let scheme = url.scheme?.lowercased(),
           (scheme == "http" || scheme == "https") {
            addWebURL(url)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) {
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
                        addFile(url: url, forceShortcut: payload.defaultStorageMode == .shortcut)
                    }
                }
            }
        }
    }

    private func addFile(url: URL, forceShortcut: Bool) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
        guard exists else { return }

        if isDir.boolValue || forceShortcut {
            let itemId = UUID()
            // Store security-scoped bookmark in machine-local card_local_overrides (`OQ-CARD-09`)
            if let bookmark = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
                store.setLocalBookmark(cardId: card.id, itemKey: itemId.uuidString, bookmarkBase64: bookmark.base64EncodedString())
            }
            var next = payload
            next.items.append(FileBoardItem(
                id: itemId,
                name: url.lastPathComponent,
                mode: .shortcut,
                assetSha256: nil,
                fileExt: url.pathExtension.lowercased(),
                mimeType: isDir.boolValue ? "inode/directory" : "application/octet-stream",
                byteSize: 0,
                shortcutPath: TerminalPathNormalizer.normalizeForStorage(url.path)
            ))
            store.updateCardTypePayload(cardId: card.id, typePayload: .fileBoard(next))
            return
        }

        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        if size > FileBoardPayload.maxSingleFileBytes || (payload.totalManagedBytes + size) > FileBoardPayload.maxBoardTotalBytes {
            oversizedPromptURL = url
            return
        }

        guard let data = try? Data(contentsOf: url) else { return }
        let ext = url.pathExtension.isEmpty ? "bin" : url.pathExtension.lowercased()
        let mime = UTType(filenameExtension: ext)?.preferredMIMEType ?? "application/octet-stream"
        addManagedData(data, filename: url.lastPathComponent, ext: ext, mimeType: mime)
    }

    private func addManagedData(_ data: Data, filename: String, ext: String, mimeType: String) {
        do {
            let safeExt = ImageAssetStore.sanitizeVaultExtension(ext)
            let sha256 = try store.imageStore.importVaultFile(data: data, fileExtension: safeExt)
            var next = payload
            next.items.append(FileBoardItem(
                name: filename,
                mode: .managed,
                assetSha256: sha256,
                fileExt: safeExt,
                mimeType: mimeType,
                byteSize: Int64(data.count)
            ))
            store.updateCardTypePayload(cardId: card.id, typePayload: .fileBoard(next))
        } catch {
            store.errorBanner = error.localizedDescription
        }
    }

    private func addWebURL(_ url: URL) {
        var next = payload
        next.items.append(FileBoardItem(
            name: url.host ?? url.absoluteString,
            mode: .url,
            fileExt: "url",
            mimeType: "text/uri-list",
            byteSize: 0,
            webUrl: url.absoluteString
        ))
        store.updateCardTypePayload(cardId: card.id, typePayload: .fileBoard(next))
    }

    private func resolveURL(for item: FileBoardItem) -> URL? {
        switch item.mode {
        case .managed:
            guard let sha = item.assetSha256 else { return nil }
            return store.imageStore.findVaultAssetURL(for: sha, preferredExtension: item.fileExt)
        case .shortcut:
            if let b64 = store.localCardOverrides[card.id]?.bookmarksByKey[item.id.uuidString],
               let data = Data(base64Encoded: b64) {
                var stale = false
                if let resolved = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) {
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

    private func resolvedLocalURLs(for items: [FileBoardItem]) -> [URL] {
        items.compactMap { resolveURL(for: $0) }.filter(\.isFileURL)
    }

    private func openItem(_ item: FileBoardItem) {
        guard let url = resolveURL(for: item) else {
            store.errorBanner = "File ‘\(item.name)’ is not available on this Mac."
            return
        }
        let accessed = url.isFileURL ? url.startAccessingSecurityScopedResource() : false
        NSWorkspace.shared.open(url)
        if accessed { url.stopAccessingSecurityScopedResource() }
    }

    private func removeItem(_ itemId: UUID) {
        var next = payload
        next.items.removeAll { $0.id == itemId }
        store.updateCardTypePayload(cardId: card.id, typePayload: .fileBoard(next))
    }

    private func clearBoardWithUndo() {
        undoClearItems = payload.items
        var next = payload
        next.items = []
        store.updateCardTypePayload(cardId: card.id, typePayload: .fileBoard(next))
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            undoClearItems = nil
        }
    }
}

import SwiftUI
import AppKit

// MARK: - Active Inline Filler Session Model (`EXP01`)

@MainActor
@Observable
public final class InlineFillerSession: Identifiable {
    public let id = UUID()
    public let cardId: UUID
    public let cardTitle: String
    public let cardType: CardType
    public let document: PlaceholderDocument
    public let context: PlaceholderContext
    public let primaryActionLabel: String
    public let skipAutoPasteDefault: Bool

    public var values: [String: String]
    public var selectedPresetId: UUID?
    public var rememberLastUsed: Bool
    public var emptyWarningKey: String?
    public var focusedCanonicalKey: String?
    public var expandedSystemTokenIds: Set<String> = []
    public var isSavingPreset: Bool = false
    public var newPresetName: String = ""

    /// Incremented only when values change programmatically (Preset switch / Reset / mirror sync)
    /// so inline `NSTextField`s sync without stealing caret position during active typing.
    public var externalSyncGeneration: Int = 0

    public let onSubmit: (_ rendered: String, _ values: [String: String], _ skipAutoPaste: Bool) -> Void
    public let onCancel: () -> Void

    public init(
        card: Card,
        document: PlaceholderDocument,
        context: PlaceholderContext,
        primaryActionLabel: String,
        skipAutoPasteDefault: Bool,
        initialValues: [String: String],
        initialPresetId: UUID?,
        rememberLastUsed: Bool,
        onSubmit: @escaping (_ rendered: String, _ values: [String: String], _ skipAutoPaste: Bool) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.cardId = card.id
        self.cardTitle = card.displayTitle
        self.cardType = card.cardType
        self.document = document
        self.context = context
        self.primaryActionLabel = primaryActionLabel
        self.skipAutoPasteDefault = skipAutoPasteDefault
        self.values = initialValues
        self.selectedPresetId = initialPresetId
        self.rememberLastUsed = rememberLastUsed
        self.focusedCanonicalKey = document.fields.first?.canonicalKey
        self.onSubmit = onSubmit
        self.onCancel = onCancel
    }

    public var renderedPreview: String {
        PlaceholderEngine.render(document: document, values: values, context: context)
    }

    public var estimatedTokens: Int {
        TokenEstimator.estimate(renderedPreview).estimatedTokens
    }

    public func updateValue(_ newValue: String, for canonicalKey: String, programmatic: Bool = false) {
        values[canonicalKey] = newValue
        if emptyWarningKey == canonicalKey && !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            emptyWarningKey = nil
        }
        if programmatic {
            externalSyncGeneration &+= 1
        }
    }

    public func applyPreset(_ preset: CardPlaceholderPreset) {
        selectedPresetId = preset.id
        var next = PlaceholderEngine.initialValues(
            for: document,
            context: context,
            activePresetValues: preset.values
        )
        // Ensure every key has an entry
        for field in document.fields where next[field.canonicalKey] == nil {
            next[field.canonicalKey] = ""
        }
        values = next
        emptyWarningKey = nil
        externalSyncGeneration &+= 1
    }

    public func applyLastUsed(_ lastUsed: [String: String]) {
        selectedPresetId = nil
        values = PlaceholderEngine.initialValues(
            for: document,
            context: context,
            lastUsedValues: lastUsed,
            useLastUsed: true
        )
        emptyWarningKey = nil
        externalSyncGeneration &+= 1
    }

    public func resetToDefaults() {
        selectedPresetId = nil
        values = PlaceholderEngine.initialValues(for: document, context: context)
        emptyWarningKey = nil
        externalSyncGeneration &+= 1
    }

    /// Attempts submission. On first Enter with an empty required field, focuses and warns calmly;
    /// a second Enter submits cleanly with `""` (never trapping the user).
    public func attemptSubmit(skipAutoPaste: Bool? = nil) {
        let missingField = document.fields.first { field in
            guard !field.control.isOptional else { return false }
            let val = (values[field.canonicalKey] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return val.isEmpty
        }

        if let missing = missingField, emptyWarningKey != missing.canonicalKey {
            emptyWarningKey = missing.canonicalKey
            focusedCanonicalKey = missing.canonicalKey
            externalSyncGeneration &+= 1
            return
        }

        let rendered = PlaceholderEngine.render(document: document, values: values, context: context)
        onSubmit(rendered, values, skipAutoPaste ?? skipAutoPasteDefault)
    }
}

// MARK: - Inline Merge-Tag Filler Popover (`EXP01` Single-Surface UX)

struct InlineMergeTagFillerPopover: View {
    @Bindable var session: InlineFillerSession
    let store: CanvasStore
    @Environment(\.resolvedTheme) private var theme

    private var card: Card? { store.cardsById[session.cardId] }
    private var presets: [CardPlaceholderPreset] { card?.presets ?? [] }
    private var localOverride: CardLocalOverride? { store.localCardOverrides[session.cardId] }
    private var hasLastUsed: Bool { !(localOverride?.lastPlaceholderValues.isEmpty ?? true) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerBar
            Divider().opacity(0.45)

            if session.isSavingPreset {
                savePresetBar
                Divider().opacity(0.45)
            }

            // Single Unified Rendered Prose Flow Surface (`NSTextView` + `NSTextAttachmentViewProvider`)
            InlineMergeTagTextSurface(
                session: session,
                recentValuesByKey: localOverride?.recentPlaceholderValues ?? [:],
                isTerminalCard: session.cardType == .terminal,
                accentColor: NSColor(theme.accent),
                isDark: theme.isDark
            )
            .frame(minHeight: 110, maxHeight: 340)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Divider().opacity(0.45)
            footerBar
        }
        .frame(minWidth: 460, idealWidth: 560, maxWidth: 640)
        .contentPanelSurface(cornerRadius: max(10, theme.traits.panelCornerRadius), elevation: 24, isFocused: true)
        .onKeyPress(.escape) {
            if session.isSavingPreset {
                session.isSavingPreset = false
                return .handled
            }
            session.onCancel()
            return .handled
        }
        .onKeyPress(.return) {
            guard !session.isSavingPreset else { return .ignored }
            let altHeld = NSEvent.modifierFlags.contains(.option)
            session.attemptSubmit(skipAutoPaste: altHeld)
            return .handled
        }
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            LumenCardTypeIcon(cardType: session.cardType, size: 14)
            Text(session.cardTitle)
                .font(LumenFontRegistry.displayFont(size: 14.5, traits: theme.traits, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 8)

            // Preset Picker Menu
            Menu {
                if !presets.isEmpty {
                    ForEach(presets) { preset in
                        Button {
                            session.applyPreset(preset)
                        } label: {
                            HStack {
                                Text(preset.isDefaultPreset ? "★ \(preset.name)" : preset.name)
                                if session.selectedPresetId == preset.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                    Divider()
                }
                if hasLastUsed {
                    Button("↺ Last Used Values") {
                        if let last = localOverride?.lastPlaceholderValues {
                            session.applyLastUsed(last)
                        }
                    }
                }
                Button("Reset to Defaults") {
                    session.resetToDefaults()
                }
                Divider()
                Button("+ Save Current as Preset…") {
                    session.newPresetName = ""
                    session.isSavingPreset = true
                }
                if let activePresetId = session.selectedPresetId,
                   let activePreset = presets.first(where: { $0.id == activePresetId }) {
                    Button("Update “\(activePreset.name)”") {
                        updateExistingPreset(activePreset)
                    }
                    Button(activePreset.isDefaultPreset ? "Clear Default Preset" : "Set as Default Preset") {
                        toggleDefaultPreset(activePreset)
                    }
                    Button("Delete “\(activePreset.name)”", role: .destructive) {
                        deletePreset(activePreset)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 10.5))
                    Text(activePresetLabel)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            // Remember Last Used Toggle
            Toggle("Last used", isOn: Binding(
                get: { session.rememberLastUsed },
                set: { newVal in
                    session.rememberLastUsed = newVal
                    store.setRememberLastUsedInputs(cardId: session.cardId, enabled: newVal)
                }
            ))
            .toggleStyle(.checkbox)
            .font(.system(size: 11.5))

            // Live Token Estimate Pill
            Text("~\(session.estimatedTokens) tok")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(Color.primary.opacity(0.06))
                )

            Button(action: session.onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .summonTooltip("Cancel", subtitle: "Esc")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var savePresetBar: some View {
        HStack(spacing: 8) {
            TextField("Preset name (e.g. Staging Deploy)…", text: $session.newPresetName)
                .textFieldStyle(.plain)
                .font(LumenFontRegistry.uiFont(size: 12))
                .foregroundStyle(theme.textPrimary)
                .summonInputWell(horizontalPadding: 8, verticalPadding: 5)
                .onSubmit(commitNewPreset)
            Button("Save", action: commitNewPreset)
                .buttonStyle(SummonPrimaryButtonStyle(compact: true))
                .disabled(session.newPresetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel") {
                session.isSavingPreset = false
            }
            .buttonStyle(SummonSecondaryButtonStyle(compact: true))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(theme.subtleFill)
    }

    private var footerBar: some View {
        HStack(spacing: 10) {
            if let warnKey = session.emptyWarningKey,
               let field = session.document.fieldsByKey[warnKey] {
                Label("“\(field.displayLabel)” is empty — press Enter again to leave blank", systemImage: "info.circle")
                    .font(LumenFontRegistry.uiFont(size: 11.5))
                    .foregroundStyle(.orange)
                    .lineLimit(1)
            } else {
                Text("Tab to jump · ↓ recent · ⌘↵ submits multiline · Esc cancels")
                    .font(LumenFontRegistry.monoFont(size: 10, weight: .regular))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Button("Cancel", action: session.onCancel)
                .buttonStyle(SummonSecondaryButtonStyle())
            Button(session.primaryActionLabel) {
                session.attemptSubmit(skipAutoPaste: NSEvent.modifierFlags.contains(.option))
            }
            .buttonStyle(SummonPrimaryButtonStyle())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var activePresetLabel: String {
        if let id = session.selectedPresetId, let p = presets.first(where: { $0.id == id }) {
            return p.name
        }
        return presets.isEmpty ? "Presets" : "Default"
    }

    private func commitNewPreset() {
        let name = session.newPresetName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, var updated = card?.presets else { return }
        if updated.count >= CardPlaceholderPreset.maxPresetsPerCard {
            store.errorBanner = "A card can store up to \(CardPlaceholderPreset.maxPresetsPerCard) saved presets."
            return
        }
        let created = CardPlaceholderPreset(name: name, values: session.values, isDefaultPreset: false)
        updated.append(created)
        store.updateCardPresets(cardId: session.cardId, presets: updated)
        session.selectedPresetId = created.id
        session.isSavingPreset = false
        session.newPresetName = ""
    }

    private func updateExistingPreset(_ preset: CardPlaceholderPreset) {
        guard var updated = card?.presets,
              let idx = updated.firstIndex(where: { $0.id == preset.id }) else { return }
        updated[idx].values = session.values
        store.updateCardPresets(cardId: session.cardId, presets: updated)
    }

    private func toggleDefaultPreset(_ preset: CardPlaceholderPreset) {
        guard var updated = card?.presets else { return }
        let willBeDefault = !preset.isDefaultPreset
        for i in updated.indices {
            updated[i].isDefaultPreset = (updated[i].id == preset.id) ? willBeDefault : false
        }
        store.updateCardPresets(cardId: session.cardId, presets: updated)
    }

    private func deletePreset(_ preset: CardPlaceholderPreset) {
        guard var updated = card?.presets else { return }
        updated.removeAll { $0.id == preset.id }
        store.updateCardPresets(cardId: session.cardId, presets: updated)
        if session.selectedPresetId == preset.id {
            session.selectedPresetId = nil
        }
    }
}

// MARK: - AppKit NSTextView + NSTextAttachmentViewProvider Single-Surface Flow Renderer

private final class InlineTagAttachment: NSTextAttachment {
    let piece: ResolvedPiece
    weak var coordinator: InlineMergeTagTextSurface.Coordinator?

    init(piece: ResolvedPiece, coordinator: InlineMergeTagTextSurface.Coordinator) {
        self.piece = piece
        self.coordinator = coordinator
        super.init(data: nil, ofType: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewProvider(
        for parentView: NSView?,
        location: any NSTextLocation,
        textContainer: NSTextContainer?
    ) -> NSTextAttachmentViewProvider? {
        InlineTagAttachmentViewProvider(
            textAttachment: self,
            parentView: parentView,
            textLayoutManager: textContainer?.textLayoutManager,
            location: location
        )
    }
}

private final class InlineTagAttachmentViewProvider: NSTextAttachmentViewProvider {
    override func loadView() {
        nonisolated(unsafe) let provider = self
        MainActor.assumeIsolated {
            guard let attachment = provider.textAttachment as? InlineTagAttachment,
                  let coord = attachment.coordinator else {
                provider.view = NSView()
                return
            }
            provider.tracksTextAttachmentViewBounds = true
            provider.view = coord.makeInlineView(for: attachment.piece)
        }
    }

    override func attachmentBounds(
        for attributes: [NSAttributedString.Key: Any],
        location: any NSTextLocation,
        textContainer: NSTextContainer?,
        proposedLineFragment: CGRect,
        position: CGPoint
    ) -> CGRect {
        let maxContainerW = textContainer?.size.width ?? 480
        nonisolated(unsafe) let provider = self
        return MainActor.assumeIsolated {
            let measured: CGSize
            if let pillField = provider.view as? InlinePillTextField {
                measured = pillField.intrinsicContentSize
            } else if let popup = provider.view as? NSPopUpButton {
                let title = popup.titleOfSelectedItem ?? popup.itemTitles.first ?? ""
                let font = popup.font ?? NSFont.systemFont(ofSize: 12.5, weight: .medium)
                let textW = (title as NSString).size(withAttributes: [.font: font]).width
                let fitting = popup.fittingSize
                let frameW = popup.frame.size.width
                let width = max(72, ceil(textW) + 42, fitting.width, frameW)
                let height = max(24, fitting.height, popup.frame.size.height)
                measured = CGSize(width: width, height: height)
            } else if let button = provider.view as? NSButton {
                let fitting = button.fittingSize
                let frameSize = button.frame.size
                measured = CGSize(
                    width: max(56, fitting.width, frameSize.width) + 6,
                    height: max(23, fitting.height, frameSize.height)
                )
            } else {
                measured = provider.view?.fittingSize ?? CGSize(width: 84, height: 24)
            }
            let maxW = max(140, maxContainerW - 8)
            let width = min(maxW, max(52, measured.width))
            let height = max(23, measured.height)
            return CGRect(x: 0, y: -5, width: width, height: height)
        }
    }
}

/// Vertically centered, horizontally padded cell so inline merge-tag pills stay single-line and legible.
private final class InlinePillTextFieldCell: NSTextFieldCell {
    private let horizontalInset: CGFloat = 8

    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        let base = super.drawingRect(forBounds: rect)
        let textHeight = cellSize(forBounds: rect).height
        let yOffset = max(0, floor((rect.height - textHeight) * 0.5))
        return NSRect(
            x: base.origin.x + horizontalInset,
            y: rect.origin.y + yOffset,
            width: max(8, base.width - horizontalInset * 2),
            height: min(rect.height, textHeight)
        )
    }

    override func edit(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?) {
        super.edit(withFrame: drawingRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, event: event)
    }

    override func select(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, start selStart: Int, length selLength: Int) {
        super.select(withFrame: drawingRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, start: selStart, length: selLength)
    }
}

/// Custom single-line `NSTextField` supporting `Tab`/`Shift+Tab` jump, `↓` recent values popup, `Enter`/`⌘Enter`/`⌥Enter` submit, and `Esc` cancel.
private final class InlinePillTextField: NSTextField {
    override class var cellClass: AnyClass? {
        get { InlinePillTextFieldCell.self }
        set {}
    }

    var canonicalKey: String = ""
    var occurrenceId: String = ""
    var onTabNext: (() -> Void)?
    var onTabPrev: (() -> Void)?
    var onDownArrow: (() -> Void)?
    var onEnterSubmit: ((Bool) -> Void)?
    var onEscape: (() -> Void)?
    var onIntrinsicSizeChanged: (() -> Void)?

    override var intrinsicContentSize: NSSize {
        let displayStr = stringValue.isEmpty ? (placeholderString ?? "") : stringValue
        let fontToMeasure = font ?? NSFont.systemFont(ofSize: 13, weight: .medium)
        let measured = (displayStr as NSString).size(withAttributes: [.font: fontToMeasure]).width
        return NSSize(width: min(360, max(92, ceil(measured) + 28)), height: 25)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if (event.keyCode == 36 || event.keyCode == 76) && mods.contains(.command) {
            onEnterSubmit?(mods.contains(.option))
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func textDidChange(_ notification: Notification) {
        super.textDidChange(notification)
        invalidateIntrinsicContentSize()
        setFrameSize(intrinsicContentSize)
        onIntrinsicSizeChanged?()
    }
}

/// Custom multiline `NSTextView` block inside flow surface where `Enter` inserts newline and `⌘Enter` submits.
private final class InlineMultilineBlockTextView: NSTextView {
    var canonicalKey: String = ""
    var onValueChanged: ((String) -> Void)?
    var onCommandEnter: ((Bool) -> Void)?
    var onTabNext: (() -> Void)?
    var onTabPrev: (() -> Void)?
    var onEscape: (() -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if (event.keyCode == 36 || event.keyCode == 76) && mods.contains(.command) {
            onCommandEnter?(mods.contains(.option))
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if (event.keyCode == 36 || event.keyCode == 76) && mods.contains(.command) { // ⌘Enter submits
            onCommandEnter?(mods.contains(.option))
            return
        }
        if event.keyCode == 53 { // Esc
            onEscape?()
            return
        }
        if event.keyCode == 48 { // Tab / Shift+Tab
            if mods.contains(.shift) {
                onTabPrev?()
            } else {
                onTabNext?()
            }
            return
        }
        super.keyDown(with: event)
    }

    override func didChangeText() {
        super.didChangeText()
        onValueChanged?(string)
    }
}

private struct InlineMergeTagTextSurface: NSViewRepresentable {
    let session: InlineFillerSession
    let recentValuesByKey: [String: [String]]
    let isTerminalCard: Bool
    let accentColor: NSColor
    let isDark: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(
            session: session,
            recentValuesByKey: recentValuesByKey,
            isTerminalCard: isTerminalCard,
            accentColor: accentColor,
            isDark: isDark
        )
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.autohidesScrollers = true

        let textView = NSTextView()
        textView.isEditable = false
        textView.isSelectable = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 2, height: 4)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = 2
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]

        scrollView.documentView = textView
        context.coordinator.textView = textView
        context.coordinator.rebuildAttributedFlow()

        DispatchQueue.main.async {
            context.coordinator.focusFirstControl()
        }
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.recentValuesByKey = recentValuesByKey
        context.coordinator.accentColor = accentColor
        context.coordinator.isDark = isDark
        if context.coordinator.lastSyncedGeneration != session.externalSyncGeneration {
            context.coordinator.lastSyncedGeneration = session.externalSyncGeneration
            context.coordinator.syncControlsFromSession()
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        let session: InlineFillerSession
        var recentValuesByKey: [String: [String]]
        let isTerminalCard: Bool
        var accentColor: NSColor
        var isDark: Bool
        weak var textView: NSTextView?

        var lastSyncedGeneration: Int = 0
        /// First occurrence control per canonical key in Tab order (mirror occurrences skip Tab!).
        private var tabOrderControls: [(key: String, view: NSView)] = []
        private var textFieldsByKey: [String: [InlinePillTextField]] = [:]
        private var multilineViewsByKey: [String: [InlineMultilineBlockTextView]] = [:]
        private var popupsByKey: [String: [NSPopUpButton]] = [:]
        private var toggleButtonsByKey: [String: [(button: NSButton, clause: String)]] = [:]
        private var expandedClipboardChips: Set<String> = []
        private var isSynchronizing = false

        init(
            session: InlineFillerSession,
            recentValuesByKey: [String: [String]],
            isTerminalCard: Bool,
            accentColor: NSColor,
            isDark: Bool
        ) {
            self.session = session
            self.recentValuesByKey = recentValuesByKey
            self.isTerminalCard = isTerminalCard
            self.accentColor = accentColor
            self.isDark = isDark
        }

        func rebuildAttributedFlow() {
            guard let textView else { return }
            tabOrderControls.removeAll()
            textFieldsByKey.removeAll()
            multilineViewsByKey.removeAll()
            popupsByKey.removeAll()
            toggleButtonsByKey.removeAll()

            let para = NSMutableParagraphStyle()
            para.lineSpacing = 6
            let baseAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13.5, weight: .regular),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: para,
            ]

            let result = NSMutableAttributedString()
            for piece in session.document.pieces {
                switch piece {
                case .literal(let str):
                    result.append(NSAttributedString(string: str, attributes: baseAttrs))
                case .interactive, .system:
                    let attachment = InlineTagAttachment(piece: piece, coordinator: self)
                    let attStr = NSMutableAttributedString(attachment: attachment)
                    attStr.addAttributes(baseAttrs, range: NSRange(location: 0, length: attStr.length))
                    result.append(attStr)
                }
            }

            textView.textStorage?.setAttributedString(result)
            lastSyncedGeneration = session.externalSyncGeneration
        }

        func makeInlineView(for piece: ResolvedPiece) -> NSView {
            switch piece {
            case .literal:
                return NSView()
            case .system(let sys):
                return makeSystemChipView(sys)
            case .interactive(let spec):
                return makeInteractiveView(spec)
            }
        }

        private func makeSystemChipView(_ sys: SystemTokenSpec) -> NSView {
            let resolved = PlaceholderEngine.resolveSystemToken(sys.kind, context: session.context)
            let isLongClipboard: Bool
            if case .clipboard = sys.kind {
                isLongClipboard = resolved.count > 80 || resolved.contains("\n")
            } else {
                isLongClipboard = false
            }

            let button = NSButton()
            button.isBordered = false
            button.wantsLayer = true
            button.layer?.cornerRadius = 6
            button.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.07).cgColor
            button.font = NSFont.systemFont(ofSize: 12, weight: .medium)
            button.contentTintColor = NSColor.secondaryLabelColor

            if isLongClipboard {
                let lineCount = max(1, resolved.split(separator: "\n", omittingEmptySubsequences: false).count)
                let expanded = expandedClipboardChips.contains(sys.id)
                button.title = expanded ? " ▾ \(resolved.prefix(240)) " : " Clipboard · \(lineCount) lines ▾ "
                button.toolTip = String(resolved.prefix(600))
                button.target = self
                button.action = #selector(toggleSystemChipExpansion(_:))
                button.identifier = NSUserInterfaceItemIdentifier(sys.id)
            } else {
                let display = resolved.isEmpty ? "Empty" : resolved
                button.title = " \(display) "
                button.toolTip = sys.rawSyntax
            }
            button.sizeToFit()
            return button
        }

        @objc private func toggleSystemChipExpansion(_ sender: NSButton) {
            guard let id = sender.identifier?.rawValue else { return }
            if expandedClipboardChips.contains(id) {
                expandedClipboardChips.remove(id)
            } else {
                expandedClipboardChips.insert(id)
            }
            rebuildAttributedFlow()
        }

        private func makeInteractiveView(_ spec: PlaceholderTagSpec) -> NSView {
            let currentVal = session.values[spec.canonicalKey] ?? ""
            let isFirstForKey = !tabOrderControls.contains { $0.key == spec.canonicalKey }

            switch spec.control {
            case .text(let isOptional, _):
                let tf = InlinePillTextField()
                tf.canonicalKey = spec.canonicalKey
                tf.occurrenceId = spec.id
                tf.placeholderString = isOptional ? "\(spec.displayLabel) (optional)" : spec.displayLabel
                tf.stringValue = currentVal
                tf.font = NSFont.systemFont(ofSize: 13, weight: .medium)
                tf.usesSingleLineMode = true
                tf.lineBreakMode = .byClipping
                tf.cell?.wraps = false
                tf.cell?.isScrollable = true
                tf.alignment = .left
                tf.isBezeled = false
                tf.drawsBackground = true
                tf.backgroundColor = accentColor.withAlphaComponent(isDark ? 0.22 : 0.12)
                tf.focusRingType = .exterior
                tf.wantsLayer = true
                tf.layer?.cornerRadius = 6
                tf.layer?.borderWidth = session.emptyWarningKey == spec.canonicalKey ? 1.5 : 1.0
                tf.layer?.borderColor = (session.emptyWarningKey == spec.canonicalKey
                    ? NSColor.systemOrange
                    : accentColor.withAlphaComponent(0.45)).cgColor
                tf.delegate = self
                tf.onTabNext = { [weak self] in self?.focusRelative(from: spec.canonicalKey, delta: 1) }
                tf.onTabPrev = { [weak self] in self?.focusRelative(from: spec.canonicalKey, delta: -1) }
                tf.onDownArrow = { [weak self, weak tf] in
                    guard let self, let tf else { return }
                    self.showRecentMenu(for: spec.canonicalKey, anchor: tf)
                }
                tf.onEnterSubmit = { [weak self] altHeld in
                    self?.session.attemptSubmit(skipAutoPaste: altHeld)
                }
                tf.onEscape = { [weak self] in self?.session.onCancel() }
                tf.onIntrinsicSizeChanged = { [weak self] in self?.invalidateFlowLayout() }

                textFieldsByKey[spec.canonicalKey, default: []].append(tf)
                if isFirstForKey { tabOrderControls.append((spec.canonicalKey, tf)) }
                tf.setFrameSize(tf.intrinsicContentSize)
                return tf

            case .multiline:
                let container = NSScrollView(frame: NSRect(x: 0, y: 0, width: 460, height: 86))
                container.translatesAutoresizingMaskIntoConstraints = false
                container.widthAnchor.constraint(equalToConstant: 460).isActive = true
                container.heightAnchor.constraint(equalToConstant: 86).isActive = true
                container.hasVerticalScroller = true
                container.hasHorizontalScroller = false
                container.autohidesScrollers = true
                container.drawsBackground = true
                container.backgroundColor = accentColor.withAlphaComponent(isDark ? 0.14 : 0.08)
                container.wantsLayer = true
                container.layer?.cornerRadius = 8
                container.layer?.borderWidth = 1
                container.layer?.borderColor = accentColor.withAlphaComponent(0.4).cgColor

                let tv = InlineMultilineBlockTextView(frame: NSRect(x: 0, y: 0, width: 452, height: 82))
                tv.canonicalKey = spec.canonicalKey
                tv.string = currentVal
                tv.font = NSFont.systemFont(ofSize: 13)
                tv.textColor = .labelColor
                tv.insertionPointColor = .labelColor
                tv.drawsBackground = false
                tv.isRichText = false
                tv.isVerticallyResizable = true
                tv.isHorizontallyResizable = false
                tv.minSize = NSSize(width: 0, height: 82)
                tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
                tv.autoresizingMask = [.width]
                tv.textContainer?.widthTracksTextView = true
                tv.textContainer?.containerSize = NSSize(width: 452, height: CGFloat.greatestFiniteMagnitude)
                tv.textContainerInset = NSSize(width: 6, height: 6)
                tv.onValueChanged = { [weak self] text in
                    self?.propagateTextChange(key: spec.canonicalKey, value: text, sourceView: tv)
                }
                tv.onCommandEnter = { [weak self] altHeld in self?.session.attemptSubmit(skipAutoPaste: altHeld) }
                tv.onTabNext = { [weak self] in self?.focusRelative(from: spec.canonicalKey, delta: 1) }
                tv.onTabPrev = { [weak self] in self?.focusRelative(from: spec.canonicalKey, delta: -1) }
                tv.onEscape = { [weak self] in self?.session.onCancel() }
                container.documentView = tv

                multilineViewsByKey[spec.canonicalKey, default: []].append(tv)
                if isFirstForKey { tabOrderControls.append((spec.canonicalKey, tv)) }
                return container

            case .select(let options, let defaultOption):
                let popup = NSPopUpButton(frame: .zero, pullsDown: false)
                popup.addItems(withTitles: options)
                let chosen = currentVal.isEmpty ? defaultOption : currentVal
                popup.selectItem(withTitle: chosen)
                popup.controlSize = .small
                popup.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
                popup.identifier = NSUserInterfaceItemIdentifier(spec.canonicalKey)
                popup.target = self
                popup.action = #selector(selectChanged(_:))
                popup.sizeToFit()
                let titleW = ((popup.titleOfSelectedItem ?? chosen) as NSString)
                    .size(withAttributes: [.font: popup.font ?? NSFont.systemFont(ofSize: 12.5, weight: .medium)]).width
                popup.setFrameSize(NSSize(width: max(72, ceil(titleW) + 42, popup.frame.width), height: max(24, popup.frame.height)))

                popupsByKey[spec.canonicalKey, default: []].append(popup)
                if isFirstForKey { tabOrderControls.append((spec.canonicalKey, popup)) }
                return popup

            case .toggle(let clauseText, let defaultOn):
                let isOn = currentVal.isEmpty ? defaultOn : PlaceholderEngine.parseToggleBool(currentVal)
                let btn = NSButton(title: "", target: self, action: #selector(togglePillClicked(_:)))
                btn.isBordered = false
                btn.wantsLayer = true
                btn.layer?.cornerRadius = 6
                btn.identifier = NSUserInterfaceItemIdentifier(spec.canonicalKey)
                applyToggleStyle(button: btn, clause: clauseText, isOn: isOn)
                btn.sizeToFit()

                toggleButtonsByKey[spec.canonicalKey, default: []].append((btn, clauseText))
                if isFirstForKey { tabOrderControls.append((spec.canonicalKey, btn)) }
                return btn
            }
        }

        private func applyToggleStyle(button: NSButton, clause: String, isOn: Bool) {
            let label = isOn ? " ✓ \(clause) " : " + \(clause) "
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12.5, weight: isOn ? .medium : .regular),
                .foregroundColor: isOn ? NSColor.labelColor : NSColor.secondaryLabelColor,
                .strikethroughStyle: isOn ? 0 : NSUnderlineStyle.single.rawValue,
            ]
            button.attributedTitle = NSAttributedString(string: label, attributes: attrs)
            button.layer?.backgroundColor = (isOn
                ? accentColor.withAlphaComponent(isDark ? 0.28 : 0.16)
                : NSColor.labelColor.withAlphaComponent(0.06)).cgColor
            button.layer?.borderWidth = 1
            button.layer?.borderColor = (isOn ? accentColor.withAlphaComponent(0.5) : NSColor.separatorColor).cgColor
        }

        @objc private func selectChanged(_ sender: NSPopUpButton) {
            guard let key = sender.identifier?.rawValue,
                  let title = sender.selectedItem?.title else { return }
            session.updateValue(title, for: key)
            let font = sender.font ?? NSFont.systemFont(ofSize: 12.5, weight: .medium)
            let textW = (title as NSString).size(withAttributes: [.font: font]).width
            for popup in popupsByKey[key] ?? [] {
                if popup !== sender {
                    popup.selectItem(withTitle: title)
                }
                popup.sizeToFit()
                popup.setFrameSize(NSSize(width: max(72, ceil(textW) + 42, popup.frame.width), height: max(24, popup.frame.height)))
            }
            invalidateFlowLayout()
        }

        @objc private func togglePillClicked(_ sender: NSButton) {
            guard let key = sender.identifier?.rawValue else { return }
            let prev = PlaceholderEngine.parseToggleBool(session.values[key] ?? "false")
            let next = !prev
            session.updateValue(next ? "true" : "false", for: key)
            for entry in toggleButtonsByKey[key] ?? [] {
                applyToggleStyle(button: entry.button, clause: entry.clause, isOn: next)
                entry.button.sizeToFit()
            }
            invalidateFlowLayout()
        }

        private func invalidateFlowLayout() {
            guard let textView else { return }
            if let lm = textView.textLayoutManager, let content = lm.textContentManager {
                lm.invalidateLayout(for: content.documentRange)
            }
            textView.needsLayout = true
            textView.needsDisplay = true
        }

        private func propagateTextChange(key: String, value: String, sourceView: NSView) {
            guard !isSynchronizing else { return }
            isSynchronizing = true
            defer { isSynchronizing = false }
            session.updateValue(value, for: key)

            var sizeInvalidated = false
            for tf in textFieldsByKey[key] ?? [] where tf !== sourceView {
                if tf.stringValue != value {
                    tf.stringValue = value
                    tf.invalidateIntrinsicContentSize()
                    tf.setFrameSize(tf.intrinsicContentSize)
                    sizeInvalidated = true
                }
            }
            for tv in multilineViewsByKey[key] ?? [] where tv !== sourceView {
                if tv.string != value {
                    tv.string = value
                }
            }
            if isTerminalCard, let tf = sourceView as? InlinePillTextField {
                let unsafe = PlaceholderEngine.containsShellControlCharacters(value)
                tf.layer?.borderColor = (unsafe ? NSColor.systemOrange : accentColor.withAlphaComponent(0.45)).cgColor
                tf.toolTip = unsafe ? "Contains shell control characters (;, |, &&, $(), `)" : nil
            }
            if sizeInvalidated {
                invalidateFlowLayout()
            }
        }

        func syncControlsFromSession() {
            guard !isSynchronizing else { return }
            isSynchronizing = true
            defer { isSynchronizing = false }

            var resizedAny = false
            for (key, fields) in textFieldsByKey {
                let val = session.values[key] ?? ""
                let isWarn = session.emptyWarningKey == key
                for tf in fields {
                    if tf.stringValue != val {
                        tf.stringValue = val
                        tf.invalidateIntrinsicContentSize()
                        tf.setFrameSize(tf.intrinsicContentSize)
                        resizedAny = true
                    }
                    tf.layer?.borderWidth = isWarn ? 1.5 : 1.0
                    tf.layer?.borderColor = (isWarn ? NSColor.systemOrange : accentColor.withAlphaComponent(0.45)).cgColor
                }
            }
            if resizedAny {
                invalidateFlowLayout()
            }
            for (key, views) in multilineViewsByKey {
                let val = session.values[key] ?? ""
                for tv in views where tv.string != val {
                    tv.string = val
                }
            }
            for (key, popups) in popupsByKey {
                let val = session.values[key] ?? ""
                for p in popups {
                    p.selectItem(withTitle: val)
                    p.sizeToFit()
                    resizedAny = true
                }
            }
            for (key, entries) in toggleButtonsByKey {
                let isOn = PlaceholderEngine.parseToggleBool(session.values[key] ?? "false")
                for e in entries {
                    applyToggleStyle(button: e.button, clause: e.clause, isOn: isOn)
                    e.button.sizeToFit()
                    resizedAny = true
                }
            }
            if resizedAny {
                invalidateFlowLayout()
            }

            if let targetKey = session.focusedCanonicalKey,
               let target = tabOrderControls.first(where: { $0.key == targetKey })?.view {
                textView?.window?.makeFirstResponder(target)
            }
        }

        func focusFirstControl() {
            guard let first = tabOrderControls.first?.view else { return }
            textView?.window?.makeFirstResponder(first)
        }

        private func focusRelative(from key: String, delta: Int) {
            guard !tabOrderControls.isEmpty,
                  let idx = tabOrderControls.firstIndex(where: { $0.key == key }) else { return }
            let nextIdx = (idx + delta + tabOrderControls.count) % tabOrderControls.count
            let next = tabOrderControls[nextIdx]
            session.focusedCanonicalKey = next.key
            textView?.window?.makeFirstResponder(next.view)
        }

        private func showRecentMenu(for key: String, anchor: NSView) {
            let recents = recentValuesByKey[key] ?? []
            guard !recents.isEmpty else { return }
            let menu = NSMenu(title: "Recent Values")
            for val in recents.prefix(5) {
                let item = NSMenuItem(title: String(val.prefix(60)), action: #selector(pickRecentValue(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = [key, val]
                menu.addItem(item)
            }
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.height + 4), in: anchor)
        }

        @objc private func pickRecentValue(_ sender: NSMenuItem) {
            guard let pair = sender.representedObject as? [String], pair.count == 2 else { return }
            session.updateValue(pair[1], for: pair[0], programmatic: true)
            syncControlsFromSession()
        }

        // MARK: - NSTextFieldDelegate

        func controlTextDidChange(_ obj: Notification) {
            guard let tf = obj.object as? InlinePillTextField else { return }
            propagateTextChange(key: tf.canonicalKey, value: tf.stringValue, sourceView: tf)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard let tf = control as? InlinePillTextField else { return false }
            if commandSelector == #selector(NSResponder.insertTab(_:)) {
                tf.onTabNext?()
                return true
            }
            if commandSelector == #selector(NSResponder.insertBacktab(_:)) {
                tf.onTabPrev?()
                return true
            }
            if commandSelector == #selector(NSResponder.moveDown(_:)) {
                tf.onDownArrow?()
                return true
            }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                let altHeld = NSEvent.modifierFlags.contains(.option)
                tf.onEnterSubmit?(altHeld)
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                tf.onEscape?()
                return true
            }
            return false
        }
    }
}

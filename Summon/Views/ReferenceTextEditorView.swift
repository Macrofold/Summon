import SwiftUI
import AppKit

// MARK: - Live `@` Picker Session State

@MainActor
@Observable
final class AtMentionSession {
    var isOpen: Bool = false
    /// Range in `NSTextStorage` spanning `@` through the end of the current query.
    var triggerRange: NSRange = NSRange(location: NSNotFound, length: 0)
    var query: String = ""
    var results: [CardSearchResult] = []
    var selectedIndex: Int = 0
    /// Anchor position relative to the editor's container coordinates for positioning the picker near the caret.
    var caretAnchorRect: CGRect = .zero

    var selectedValidResult: CardSearchResult? {
        guard isOpen, results.indices.contains(selectedIndex) else { return nil }
        let candidate = results[selectedIndex]
        return candidate.isSelectable ? candidate : nil
    }

    func reset() {
        isOpen = false
        triggerRange = NSRange(location: NSNotFound, length: 0)
        query = ""
        results = []
        selectedIndex = 0
    }

    func selectFirstSelectableOrZero() {
        if let firstValid = results.firstIndex(where: \.isSelectable) {
            selectedIndex = firstValid
        } else {
            selectedIndex = 0
        }
    }

    func moveSelection(delta: Int) {
        guard !results.isEmpty else { return }
        let count = results.count
        var next = (selectedIndex + delta + count) % count
        // Prefer stepping onto selectable items if any exist, while still allowing inspection of disabled items
        if !results[next].isSelectable && results.contains(where: \.isSelectable) {
            var probes = 0
            while !results[next].isSelectable && probes < count {
                next = (next + (delta >= 0 ? 1 : -1) + count) % count
                probes += 1
            }
        }
        selectedIndex = next
    }
}

// MARK: - Embedded Card TextKit 2 Attachment & View Provider (§9.1)

final class EmbeddedCardAttachment: NSTextAttachment {
    let occurrenceId: UUID
    let targetCardId: UUID
    let options: CardReferenceOptions?
    weak var store: CanvasStore?
    var onEditChild: (@MainActor (UUID) -> Void)?

    init(
        occurrenceId: UUID = UUID(),
        targetCardId: UUID,
        options: CardReferenceOptions? = nil,
        store: CanvasStore?,
        onEditChild: (@MainActor (UUID) -> Void)?
    ) {
        self.occurrenceId = occurrenceId
        self.targetCardId = targetCardId
        self.options = options
        self.store = store
        self.onEditChild = onEditChild
        super.init(data: nil, ofType: nil)
    }

    required init?(coder: NSCoder) {
        self.occurrenceId = UUID()
        self.targetCardId = UUID()
        self.options = nil
        super.init(coder: coder)
    }

    override func viewProvider(
        for parentView: NSView?,
        location: any NSTextLocation,
        textContainer: NSTextContainer?
    ) -> NSTextAttachmentViewProvider? {
        EmbeddedCardAttachmentViewProvider(
            textAttachment: self,
            parentView: parentView,
            textLayoutManager: textContainer?.textLayoutManager,
            location: location
        )
    }
}

final class EmbeddedCardAttachmentViewProvider: NSTextAttachmentViewProvider {
    override init(
        textAttachment: NSTextAttachment,
        parentView: NSView?,
        textLayoutManager: NSTextLayoutManager?,
        location: any NSTextLocation
    ) {
        super.init(
            textAttachment: textAttachment,
            parentView: parentView,
            textLayoutManager: textLayoutManager,
            location: location
        )
        self.tracksTextAttachmentViewBounds = true
    }

    override func loadView() {
        nonisolated(unsafe) let provider = self
        MainActor.assumeIsolated {
            guard let attachment = provider.textAttachment as? EmbeddedCardAttachment,
                  let store = attachment.store else {
                provider.view = NSView(frame: NSRect(x: 0, y: 0, width: 160, height: 32))
                return
            }

            let targetId = attachment.targetCardId
            let chip = EmbeddedReferenceInlineView(
                targetCardId: targetId,
                store: store,
                onEditChild: { [weak attachment] in
                    attachment?.onEditChild?(targetId)
                }
            )
            .applyAppTheme(store: store)
            .environment(\.summonTooltipManager, store.tooltipManager)
            let hosting = NSHostingView(rootView: chip)
            hosting.translatesAutoresizingMaskIntoConstraints = true
            provider.view = hosting
        }
    }

    override func attachmentBounds(
        for attributes: [NSAttributedString.Key: Any],
        location: any NSTextLocation,
        textContainer: NSTextContainer?,
        proposedLineFragment: CGRect,
        position: CGPoint
    ) -> CGRect {
        nonisolated(unsafe) let provider = self
        return MainActor.assumeIsolated {
            let maxW = max(180, min(proposedLineFragment.width - 12, 420))
            if let hosting = provider.view {
                let fitting = hosting.fittingSize
                let width = min(max(fitting.width, 140), maxW)
                let height = max(fitting.height, 36)
                return CGRect(x: 0, y: -6, width: width, height: height)
            }
            return CGRect(x: 0, y: -6, width: min(260, maxW), height: 42)
        }
    }
}

/// Live SwiftUI presentation of an embedded reference inside the editor (§9.1):
/// Always reads the canonical child card from `CanvasStore` so renames/description/color updates appear immediately.
struct EmbeddedReferenceInlineView: View {
    let targetCardId: UUID
    let store: CanvasStore
    let onEditChild: () -> Void
    @State private var isHovering = false
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        let card = store.card(by: targetCardId)
        let resolved = card?.resolvedColors(for: theme)
        let bgColor = resolved.map { ColorPalette.color(fromHex: $0.backgroundHex) } ?? Color(nsColor: .controlBackgroundColor)
        let fgColor = resolved.map { ColorPalette.color(fromHex: $0.foregroundHex) } ?? Color.primary
        let scale = store.settings.readingTextScale

        HStack(alignment: .center, spacing: 8) {
            // Optional small icon or image alongside text without replacing the description (§9.1)
            if let card {
                CardVisualBadgeView(
                    card: card,
                    store: store,
                    style: .embeddedReference(foregroundColor: fgColor)
                )
            } else {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                if let card {
                    HStack(spacing: 4) {
                        Text(card.displayTitle)
                            .font(.system(size: 11.5 * scale.multiplier, weight: .semibold))
                            .foregroundStyle(fgColor)
                            .lineLimit(1)
                    }
                    // Child description (or displayTitle fallback if no description §9.1)
                    Text(card.hasDescription ? card.cardDescription : card.displayTitle)
                        .font(.system(size: 11 * scale.multiplier, weight: .regular))
                        .foregroundStyle(fgColor.opacity(card.hasDescription ? 0.85 : 0.65))
                        .lineLimit(2)
                } else {
                    Text("Missing referenced card")
                        .font(.system(size: 11.5 * scale.multiplier, weight: .semibold))
                        .foregroundStyle(.red)
                }
            }

            Spacer(minLength: 4)

            if card != nil {
                Button(action: onEditChild) {
                    Image(systemName: "pencil")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(fgColor.opacity(isHovering ? 1.0 : 0.72))
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(fgColor.opacity(isHovering ? 0.14 : 0.06))
                        )
                }
                .buttonStyle(.plain)
                .summonTooltip("Edit referenced card")
                .accessibilityLabel("Edit referenced card \(card?.displayTitle ?? "")")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                .fill(bgColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenTokens.radiusWell, style: .continuous)
                .stroke(
                    card == nil ? Color.red.opacity(0.65) : theme.iconAccent.opacity(0.65),
                    style: StrokeStyle(lineWidth: 1, dash: [3.5, 2.5])
                )
        )
        .onHover { hovering in
            isHovering = hovering
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibleLabel(for: card))
    }

    private func accessibleLabel(for card: Card?) -> String {
        guard let card else { return "Missing referenced card" }
        if card.hasDescription {
            return "Embedded card \(card.displayTitle): \(card.cardDescription)"
        }
        return "Embedded card \(card.displayTitle)"
    }
}

// MARK: - Custom TextKit 2 NSTextView (§7.3, §8.1, §8.3, §9.1, §13.3)

final class ReferenceNSTextView: NSTextView {
    weak var store: CanvasStore?
    var cardId: UUID?
    var mentionSession: AtMentionSession?
    var onSegmentsChanged: (([ContentSegment], Int) -> Void)?
    var onEditChildCard: ((UUID) -> Void)?
    var onCaretChanged: ((Int) -> Void)?
    var onShowTransientError: ((String) -> Void)?

    private var isProgrammaticUpdate = false
    private var isPastingOperation = false
    private var isMutatingTextInternally = false

    private var activeTextColor: NSColor = .labelColor

    // MARK: - Segment Serialization

    func applyThemeColors(textColor: NSColor, caretColor: NSColor) {
        activeTextColor = textColor
        insertionPointColor = caretColor
        selectedTextAttributes = [
            .backgroundColor: caretColor.withAlphaComponent(0.24)
        ]
        var attrs = typingAttributes
        attrs[.foregroundColor] = textColor
        typingAttributes = attrs

        if let textStorage, textStorage.length > 0 {
            let fullRange = NSRange(location: 0, length: textStorage.length)
            textStorage.beginEditing()
            textStorage.addAttribute(.foregroundColor, value: textColor, range: fullRange)
            textStorage.endEditing()
        }
    }

    func loadSegments(_ segments: [ContentSegment], caretLocation: Int, font: NSFont) {
        isProgrammaticUpdate = true
        defer { isProgrammaticUpdate = false }

        let attributed = NSMutableAttributedString()
        let baseAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: activeTextColor
        ]

        for segment in segments {
            switch segment {
            case .text(let literal):
                attributed.append(NSAttributedString(string: literal, attributes: baseAttrs))
            case .reference(let ref):
                let attachment = EmbeddedCardAttachment(
                    occurrenceId: ref.occurrenceId,
                    targetCardId: ref.targetCardId,
                    options: ref.options,
                    store: store,
                    onEditChild: { [weak self] childId in
                        self?.onEditChildCard?(childId)
                    }
                )
                let attachStr = NSMutableAttributedString(attachment: attachment)
                attachStr.addAttributes(baseAttrs, range: NSRange(location: 0, length: attachStr.length))
                attributed.append(attachStr)
            }
        }

        if let textStorage {
            textStorage.setAttributedString(attributed)
        }
        typingAttributes = baseAttrs
        let safeCaret = min(max(0, caretLocation), attributed.length)
        setSelectedRange(NSRange(location: safeCaret, length: 0))
        undoManager?.removeAllActions()
    }

    func extractSegments(in range: NSRange? = nil) -> [ContentSegment] {
        guard let textStorage else { return [] }
        let targetRange = range ?? NSRange(location: 0, length: textStorage.length)
        guard targetRange.location != NSNotFound,
              targetRange.length > 0,
              NSMaxRange(targetRange) <= textStorage.length else {
            return []
        }

        var segments: [ContentSegment] = []
        let fullNSString = textStorage.string as NSString

        textStorage.enumerateAttribute(
            .attachment,
            in: targetRange,
            options: []
        ) { value, subRange, _ in
            if let attachment = value as? EmbeddedCardAttachment {
                // Usually 1 character (`\u{FFFC}`); handle defensively if coalesced
                for _ in 0..<subRange.length {
                    segments.append(.reference(CardReference(
                        occurrenceId: attachment.occurrenceId,
                        targetCardId: attachment.targetCardId,
                        options: attachment.options
                    )))
                }
            } else {
                let text = fullNSString.substring(with: subRange)
                    .replacingOccurrences(of: "\u{FFFC}", with: "")
                if !text.isEmpty {
                    segments.append(.text(text))
                }
            }
        }

        return ContentSegment.normalized(segments)
    }

    // MARK: - `@` Trigger & Keyboard Interception (§8.1)

    override func insertText(_ string: Any, replacementRange: NSRange) {
        let inserted: String?
        if let s = string as? String {
            inserted = s
        } else if let attr = string as? NSAttributedString {
            inserted = attr.string
        } else {
            inserted = nil
        }

        // Do not trigger from pasting or unfinished IME composition (§8.1)
        let shouldCheckTrigger = !isPastingOperation && !hasMarkedText() && inserted == "@"

        if shouldCheckTrigger,
           let mentionSession,
           mentionSession.isOpen,
           mentionSession.query.isEmpty,
           mentionSession.triggerRange.location != NSNotFound,
           selectedRange().location == NSMaxRange(mentionSession.triggerRange) {
            // Immediate second `@@` escapes the trigger to one literal `@` (§8.1)
            closeMentionPicker()
            return
        }

        let insertionLocation = (replacementRange.location != NSNotFound)
            ? replacementRange.location
            : selectedRange().location

        isMutatingTextInternally = true
        super.insertText(string, replacementRange: replacementRange)
        isMutatingTextInternally = false

        if shouldCheckTrigger {
            openMentionPicker(at: insertionLocation)
        } else if mentionSession?.isOpen == true {
            refreshMentionQuery()
        }
    }

    override func deleteBackward(_ sender: Any?) {
        isMutatingTextInternally = true
        super.deleteBackward(sender)
        isMutatingTextInternally = false
        if mentionSession?.isOpen == true {
            refreshMentionQuery()
        }
    }

    override func deleteForward(_ sender: Any?) {
        isMutatingTextInternally = true
        super.deleteForward(sender)
        isMutatingTextInternally = false
        if mentionSession?.isOpen == true {
            refreshMentionQuery()
        }
    }

    override func keyDown(with event: NSEvent) {
        if let mentionSession, mentionSession.isOpen {
            switch event.keyCode {
            case 125: // Down arrow
                mentionSession.moveSelection(delta: 1)
                return
            case 126: // Up arrow
                mentionSession.moveSelection(delta: -1)
                return
            case 36, 76: // Return / Enter
                if let validResult = mentionSession.selectedValidResult {
                    insertMentionReference(for: validResult.card)
                    return
                } else {
                    // No actively selected valid result: close picker & perform ordinary Return without deleting trigger/query (§8.1)
                    closeMentionPicker()
                    super.keyDown(with: event)
                    return
                }
            case 53: // Escape
                // Close picker only, preserving literal trigger/query text (§4.2, §8.1)
                closeMentionPicker()
                return
            default:
                break
            }
        }
        super.keyDown(with: event)
    }

    override func didChangeText() {
        super.didChangeText()
        guard !isProgrammaticUpdate else { return }

        let segments = extractSegments()
        // Validate every reference after mutations (guards Undo/Redo restoring invalid/cyclic references §8.3, §13.3!)
        if let store, let cardId {
            if let rejection = ReferenceGraph.validateSegments(
                segments,
                for: cardId,
                in: store.activeProfileId,
                cardsById: store.cardsById
            ) {
                onShowTransientError?(rejection.detailedMessage)
                // Revert editor contents cleanly to the last valid stored segments
                if let validCard = store.card(by: cardId) {
                    let validSegments: [ContentSegment]
                    switch validCard.cardType {
                    case .aiTask:
                        validSegments = validCard.typePayload.aiTaskPayload?.promptSegments ?? validCard.segments
                    case .launcher:
                        validSegments = validCard.typePayload.launcherPayload?.shortcutInputSegments ?? validCard.segments
                    default:
                        validSegments = validCard.segments
                    }
                    let font = AppTypography.nsBodyFont(store.settings.readingTextScale)
                    loadSegments(validSegments, caretLocation: selectedRange().location, font: font)
                }
                closeMentionPicker()
                return
            }
        }

        if mentionSession?.isOpen == true {
            refreshMentionQuery()
        }
        onSegmentsChanged?(segments, selectedRange().location)
    }

    override func setSelectedRanges(
        _ ranges: [NSValue],
        affinity: NSSelectionAffinity,
        stillSelecting stillSelectingFlag: Bool
    ) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        guard !isProgrammaticUpdate else { return }
        let caret = selectedRange().location
        onCaretChanged?(caret)

        if !isMutatingTextInternally, let mentionSession, mentionSession.isOpen {
            let minLoc = mentionSession.triggerRange.location + 1
            let maxLoc = NSMaxRange(mentionSession.triggerRange)
            if caret < minLoc || caret > maxLoc || selectedRange().length > 0 {
                closeMentionPicker()
            }
        }
    }

    override func resignFirstResponder() -> Bool {
        closeMentionPicker()
        return super.resignFirstResponder()
    }

    // MARK: - `@` Picker Operations

    private func openMentionPicker(at triggerLocation: Int) {
        guard let mentionSession, let store else { return }
        mentionSession.triggerRange = NSRange(location: triggerLocation, length: 1)
        mentionSession.query = ""
        mentionSession.isOpen = true
        store.isAtPickerOpen = true
        updateMentionResultsAndAnchor()
    }

    func closeMentionPicker() {
        guard let mentionSession, mentionSession.isOpen else { return }
        mentionSession.reset()
        store?.isAtPickerOpen = false
    }

    private func refreshMentionQuery() {
        guard let mentionSession, mentionSession.isOpen, let textStorage else { return }
        let triggerLoc = mentionSession.triggerRange.location
        let caret = selectedRange().location

        guard triggerLoc != NSNotFound,
              triggerLoc < textStorage.length,
              caret > triggerLoc,
              selectedRange().length == 0 else {
            closeMentionPicker()
            return
        }

        let nsString = textStorage.string as NSString
        // Verify `@` is still at triggerLocation and no newline or attachment entered the query span
        let firstChar = nsString.substring(with: NSRange(location: triggerLoc, length: 1))
        guard firstChar == "@" else {
            closeMentionPicker()
            return
        }

        let spanRange = NSRange(location: triggerLoc, length: caret - triggerLoc)
        let spanText = nsString.substring(with: spanRange)
        if spanText.contains("\n") || spanText.contains("\u{FFFC}") {
            closeMentionPicker()
            return
        }

        mentionSession.triggerRange = spanRange
        mentionSession.query = String(spanText.dropFirst())
        updateMentionResultsAndAnchor()
    }

    private func updateMentionResultsAndAnchor() {
        guard let mentionSession, let store else { return }
        mentionSession.results = store.searchActiveProfile(
            query: mentionSession.query,
            sourceCardId: cardId
        )
        mentionSession.selectFirstSelectableOrZero()
        mentionSession.caretAnchorRect = computeCaretAnchorInScrollContainer()
    }

    func insertMentionReference(for targetCard: Card) {
        guard let mentionSession,
              let store,
              let cardId,
              let textStorage else { return }

        // Recheck live graph validity right at selection time (§8.3)
        if let rejection = ReferenceGraph.validateReference(
            from: cardId,
            to: targetCard.id,
            in: store.activeProfileId,
            cardsById: store.cardsById,
            requireProseReferenceTarget: true
        ) {
            onShowTransientError?(rejection.detailedMessage)
            updateMentionResultsAndAnchor()
            return
        }

        let replaceRange = mentionSession.triggerRange
        guard replaceRange.location != NSNotFound,
              NSMaxRange(replaceRange) <= textStorage.length else {
            closeMentionPicker()
            return
        }

        closeMentionPicker()

        let attachment = EmbeddedCardAttachment(
            occurrenceId: UUID(),
            targetCardId: targetCard.id,
            store: store,
            onEditChild: { [weak self] childId in
                self?.onEditChildCard?(childId)
            }
        )
        let font = AppTypography.nsBodyFont(store.settings.readingTextScale)
        let attachAttr = NSMutableAttributedString(attachment: attachment)
        attachAttr.addAttributes([
            .font: font,
            .foregroundColor: activeTextColor
        ], range: NSRange(location: 0, length: attachAttr.length))

        if shouldChangeText(in: replaceRange, replacementString: "\u{FFFC}") {
            textStorage.beginEditing()
            textStorage.replaceCharacters(in: replaceRange, with: attachAttr)
            textStorage.endEditing()
            setSelectedRange(NSRange(location: replaceRange.location + 1, length: 0))
            didChangeText()
        }
    }

    /// Inserts a validated `@Card` attachment directly at the current selection (used by "+ Add @Card" menus).
    func insertCardReferenceAtSelection(_ targetCard: Card) {
        guard let store, let cardId, let textStorage else { return }
        if let rejection = ReferenceGraph.validateReference(
            from: cardId,
            to: targetCard.id,
            in: store.activeProfileId,
            cardsById: store.cardsById,
            requireProseReferenceTarget: true
        ) {
            onShowTransientError?(rejection.detailedMessage)
            return
        }
        let range = selectedRange()
        let attachment = EmbeddedCardAttachment(
            occurrenceId: UUID(),
            targetCardId: targetCard.id,
            store: store,
            onEditChild: { [weak self] childId in
                self?.onEditChildCard?(childId)
            }
        )
        let font = AppTypography.nsBodyFont(store.settings.readingTextScale)
        let attachAttr = NSMutableAttributedString(attachment: attachment)
        attachAttr.addAttributes([
            .font: font,
            .foregroundColor: activeTextColor
        ], range: NSRange(location: 0, length: attachAttr.length))
        if shouldChangeText(in: range, replacementString: "\u{FFFC}") {
            textStorage.beginEditing()
            textStorage.replaceCharacters(in: range, with: attachAttr)
            textStorage.endEditing()
            setSelectedRange(NSRange(location: range.location + 1, length: 0))
            didChangeText()
        }
    }

    private func computeCaretAnchorInScrollContainer() -> CGRect {
        let loc = min(selectedRange().location, textStorage?.length ?? 0)
        var actual = NSRange()
        let screenRect = firstRect(forCharacterRange: NSRange(location: loc, length: 0), actualRange: &actual)
        guard let window, let container = enclosingScrollView, !screenRect.isEmpty else {
            return CGRect(x: 16, y: 32, width: 2, height: 18)
        }
        let windowRect = window.convertFromScreen(screenRect)
        let localRect = container.convert(windowRect, from: nil)
        // Convert from bottom-left AppKit coordinates to top-left SwiftUI coordinates inside the scroll container
        let flippedY = container.bounds.height - localRect.maxY
        return CGRect(x: max(8, localRect.minX), y: max(0, flippedY), width: max(2, localRect.width), height: max(16, localRect.height))
    }

    // MARK: - Selection Copy, Cut & Validated Paste (§7.3, §8.3, A11, A35)

    override func copy(_ sender: Any?) {
        _ = copySelectedSegmentsToClipboard()
    }

    override func cut(_ sender: Any?) {
        let range = selectedRange()
        guard range.length > 0 else { return }
        guard copySelectedSegmentsToClipboard() else { return }
        if shouldChangeText(in: range, replacementString: "") {
            textStorage?.deleteCharacters(in: range)
            didChangeText()
        }
    }

    private func copySelectedSegmentsToClipboard() -> Bool {
        let range = selectedRange()
        guard range.length > 0, let store, let cardId else { return false }

        let selectedSegments = extractSegments(in: range)
        guard !selectedSegments.isEmpty else { return false }

        let sourceTitle = store.card(by: cardId)?.title ?? "Snippet"
        let resolved = ReferenceResolver.resolveSelection(
            segments: selectedSegments,
            sourceCardId: cardId,
            sourceCardTitle: sourceTitle,
            ownerProfileId: store.activeProfileId,
            snapshot: store.cardsById,
            runtimeOutputs: store.buildRuntimeOutputSnapshot()
        )

        switch resolved {
        case .failure(let error):
            onShowTransientError?(error.errorDescription ?? "Could not copy selection.")
            return false
        case .success(let plainText):
            let fragment = InternalSnippetFragment(
                profileId: store.activeProfileId,
                segments: selectedSegments
            )
            let ok = store.clipboard.publishEditorSelection(
                plainText: plainText,
                internalFragment: fragment
            )
            if !ok {
                onShowTransientError?("Could not write selection to the macOS clipboard.")
            }
            // Selected-text copy NEVER dismisses the overlay (§7.3, A11)
            return ok
        }
    }

    override func paste(_ sender: Any?) {
        closeMentionPicker()
        guard let store, let cardId else {
            performPlainTextPaste()
            return
        }

        // Check for HMAC-verified internal reference fragment first (§7.3, A35)
        if let fragment = store.clipboard.readInternalFragment() {
            // Strict same-profile enforcement: reject cross-profile live reference paste without altering destination (§7.3, A35)
            guard fragment.profileId == store.activeProfileId else {
                onShowTransientError?("Cannot paste live card references from another profile. Use Edit → Paste as Plain Text (⇧⌥⌘V) to paste resolved wording.")
                return
            }

            // Re-validate every reference target against current graph (self-ref / cycle / missing target §8.3)
            if let rejection = ReferenceGraph.validateSegments(
                fragment.segments,
                for: cardId,
                in: store.activeProfileId,
                cardsById: store.cardsById
            ) {
                onShowTransientError?(rejection.detailedMessage)
                return
            }

            // Insert validated segments with fresh occurrence IDs while suppressing `@` trigger
            insertValidatedSegmentsAtSelection(fragment.segments)
            return
        }

        // External clipboard: plain text only; never imports images into visual label or triggers `@` picker (§6.5, §8.1)
        performPlainTextPaste()
    }

    override func pasteAsPlainText(_ sender: Any?) {
        closeMentionPicker()
        performPlainTextPaste()
    }

    private func performPlainTextPaste() {
        let plainText: String? = if let store {
            store.clipboard.readPlainText()
        } else {
            NSPasteboard.general.string(forType: .string)
        }
        guard let plainText, !plainText.isEmpty else { return }

        isPastingOperation = true
        defer { isPastingOperation = false }

        let range = selectedRange()
        let font = AppTypography.nsBodyFont(store?.settings.readingTextScale ?? .standard)
        let attr = NSAttributedString(string: plainText, attributes: [
            .font: font,
            .foregroundColor: activeTextColor
        ])

        if shouldChangeText(in: range, replacementString: plainText) {
            textStorage?.beginEditing()
            textStorage?.replaceCharacters(in: range, with: attr)
            textStorage?.endEditing()
            setSelectedRange(NSRange(location: range.location + attr.length, length: 0))
            didChangeText()
        }
    }

    private func insertValidatedSegmentsAtSelection(_ segments: [ContentSegment]) {
        guard let store, let textStorage else { return }
        isPastingOperation = true
        defer { isPastingOperation = false }

        let font = AppTypography.nsBodyFont(store.settings.readingTextScale)
        let baseAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: activeTextColor
        ]

        let built = NSMutableAttributedString()
        for segment in segments {
            switch segment {
            case .text(let literal):
                built.append(NSAttributedString(string: literal, attributes: baseAttrs))
            case .reference(let ref):
                let attachment = EmbeddedCardAttachment(
                    occurrenceId: UUID(), // Distinct occurrence identity
                    targetCardId: ref.targetCardId,
                    options: ref.options,
                    store: store,
                    onEditChild: { [weak self] childId in
                        self?.onEditChildCard?(childId)
                    }
                )
                let attr = NSMutableAttributedString(attachment: attachment)
                attr.addAttributes(baseAttrs, range: NSRange(location: 0, length: attr.length))
                built.append(attr)
            }
        }

        let range = selectedRange()
        if shouldChangeText(in: range, replacementString: built.string) {
            textStorage.beginEditing()
            textStorage.replaceCharacters(in: range, with: built)
            textStorage.endEditing()
            setSelectedRange(NSRange(location: range.location + built.length, length: 0))
            didChangeText()
        }
    }
}

// MARK: - SwiftUI Bridge

struct ReferenceTextEditorView: NSViewRepresentable {
    let cardId: UUID
    let segments: [ContentSegment]
    let reloadVersion: Int
    let initialCaretLocation: Int
    let readingTextScale: ReadingTextScale
    let resolvedTheme: ResolvedTheme
    let store: CanvasStore
    let mentionSession: AtMentionSession
    let onSegmentsChanged: ([ContentSegment], Int) -> Void
    let onEditChildCard: (UUID) -> Void
    let onCaretChanged: (Int) -> Void
    let onShowTransientError: (String) -> Void
    let onTextViewReady: (ReferenceNSTextView) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        // Construct TextKit 2 NSTextView explicitly (never touch .layoutManager)
        let textView = ReferenceNSTextView(usingTextLayoutManager: true)
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = true
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 8, height: 8)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.heightTracksTextView = false

        // Preserve user wording verbatim — disable automatic rewriting/substitutions (§6.5)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false

        configure(textView: textView)
        textView.applyThemeColors(
            textColor: resolvedTheme.textPrimaryNSColor,
            caretColor: resolvedTheme.accentNSColor
        )

        let font = AppTypography.nsBodyFont(readingTextScale)
        textView.loadSegments(segments, caretLocation: initialCaretLocation, font: font)
        context.coordinator.loadedCardId = cardId
        context.coordinator.loadedReloadVersion = reloadVersion
        context.coordinator.loadedScale = readingTextScale
        context.coordinator.loadedThemeId = resolvedTheme.theme.id
        context.coordinator.loadedColorScheme = resolvedTheme.colorScheme
        context.coordinator.loadedAccentHex = resolvedTheme.palette.accentHex

        scrollView.documentView = textView
        DispatchQueue.main.async {
            onTextViewReady(textView)
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? ReferenceNSTextView else { return }
        configure(textView: textView)

        if context.coordinator.loadedThemeId != resolvedTheme.theme.id
            || context.coordinator.loadedColorScheme != resolvedTheme.colorScheme
            || context.coordinator.loadedAccentHex != resolvedTheme.palette.accentHex {
            textView.applyThemeColors(
                textColor: resolvedTheme.textPrimaryNSColor,
                caretColor: resolvedTheme.accentNSColor
            )
            context.coordinator.loadedThemeId = resolvedTheme.theme.id
            context.coordinator.loadedColorScheme = resolvedTheme.colorScheme
            context.coordinator.loadedAccentHex = resolvedTheme.palette.accentHex
        }

        let shouldReload = context.coordinator.loadedCardId != cardId
            || context.coordinator.loadedReloadVersion != reloadVersion
            || context.coordinator.loadedScale != readingTextScale

        if shouldReload {
            let caret = (context.coordinator.loadedCardId == cardId)
                ? textView.selectedRange().location
                : initialCaretLocation
            let font = AppTypography.nsBodyFont(readingTextScale)
            textView.loadSegments(segments, caretLocation: caret, font: font)
            context.coordinator.loadedCardId = cardId
            context.coordinator.loadedReloadVersion = reloadVersion
            context.coordinator.loadedScale = readingTextScale
        }
    }

    private func configure(textView: ReferenceNSTextView) {
        textView.store = store
        textView.cardId = cardId
        textView.mentionSession = mentionSession
        textView.onSegmentsChanged = onSegmentsChanged
        textView.onEditChildCard = onEditChildCard
        textView.onCaretChanged = onCaretChanged
        textView.onShowTransientError = onShowTransientError
    }

    final class Coordinator {
        var loadedCardId: UUID?
        var loadedReloadVersion: Int = -1
        var loadedScale: ReadingTextScale = .standard
        var loadedThemeId: String = ""
        var loadedColorScheme: ColorScheme = .light
        var loadedAccentHex: String = ""
    }
}

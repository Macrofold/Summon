import SwiftUI
import AppKit
import MarkdownUI

/// Shared rich GitHub-Flavored Markdown renderer backed by `MarkdownUI`, styled to Summon's active theme
/// and foreground color, with optional interactive fenced-code headers and animated Copy checkmark.
struct SummonMarkdownView: View {
    let markdown: String
    let foregroundColor: Color
    var accentColor: Color = .accentColor
    var fontSize: CGFloat = 12.5
    var showCodeBlockHeaders: Bool = false

    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        Markdown(markdown)
            .markdownTheme(summonTheme)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var summonTheme: MarkdownUI.Theme {
        let fg = foregroundColor
        let muted = foregroundColor.opacity(0.68)
        let codeBg = foregroundColor.opacity(theme.isDark ? 0.11 : 0.065)
        let borderCol = foregroundColor.opacity(theme.isDark ? 0.18 : 0.13)
        let headerBg = foregroundColor.opacity(theme.isDark ? 0.09 : 0.055)
        let rowAltBg = foregroundColor.opacity(theme.isDark ? 0.035 : 0.025)
        let baseFont = fontSize
        let accent = accentColor
        let withHeaders = showCodeBlockHeaders

        return MarkdownUI.Theme()
            .text {
                ForegroundColor(fg)
                FontSize(baseFont)
            }
            .code {
                FontFamilyVariant(.monospaced)
                FontSize(.em(0.88))
                ForegroundColor(fg)
                BackgroundColor(codeBg)
            }
            .strong {
                FontWeight(.semibold)
            }
            .emphasis {
                FontStyle(.italic)
            }
            .strikethrough {
                StrikethroughStyle(.single)
            }
            .link {
                ForegroundColor(accent)
                UnderlineStyle(.single)
            }
            .heading1 { configuration in
                configuration.label
                    .relativeLineSpacing(.em(0.15))
                    .markdownMargin(top: 10, bottom: 6)
                    .markdownTextStyle {
                        FontWeight(.bold)
                        FontSize(.em(1.42))
                        ForegroundColor(fg)
                    }
            }
            .heading2 { configuration in
                configuration.label
                    .relativeLineSpacing(.em(0.15))
                    .markdownMargin(top: 8, bottom: 5)
                    .markdownTextStyle {
                        FontWeight(.semibold)
                        FontSize(.em(1.22))
                        ForegroundColor(fg)
                    }
            }
            .heading3 { configuration in
                configuration.label
                    .relativeLineSpacing(.em(0.15))
                    .markdownMargin(top: 6, bottom: 4)
                    .markdownTextStyle {
                        FontWeight(.semibold)
                        FontSize(.em(1.08))
                        ForegroundColor(fg)
                    }
            }
            .heading4 { configuration in
                configuration.label
                    .markdownMargin(top: 5, bottom: 3)
                    .markdownTextStyle {
                        FontWeight(.semibold)
                        FontSize(.em(1.0))
                        ForegroundColor(fg)
                    }
            }
            .paragraph { configuration in
                configuration.label
                    .fixedSize(horizontal: false, vertical: true)
                    .relativeLineSpacing(.em(0.2))
                    .markdownMargin(top: 0, bottom: 7)
            }
            .blockquote { configuration in
                HStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(accent.opacity(0.65))
                        .frame(width: 3)
                    configuration.label
                        .markdownTextStyle {
                            ForegroundColor(muted)
                            FontStyle(.italic)
                        }
                        .padding(.leading, 10)
                        .padding(.vertical, 2)
                }
                .fixedSize(horizontal: false, vertical: true)
                .markdownMargin(top: 2, bottom: 8)
            }
            .codeBlock { configuration in
                SummonCodeBlockView(
                    language: configuration.language,
                    content: configuration.content,
                    label: configuration.label,
                    foregroundColor: fg,
                    accentColor: accent,
                    backgroundColor: codeBg,
                    borderColor: borderCol,
                    showHeader: withHeaders
                )
                .markdownMargin(top: 2, bottom: 8)
            }
            .listItem { configuration in
                configuration.label
                    .markdownMargin(top: .em(0.15))
            }
            .table { configuration in
                configuration.label
                    .fixedSize(horizontal: false, vertical: true)
                    .markdownTableBorderStyle(.init(color: borderCol, width: 0.75))
                    .markdownTableBackgroundStyle(
                        .alternatingRows(Color.clear, rowAltBg, header: headerBg)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .markdownMargin(top: 2, bottom: 8)
            }
            .tableCell { configuration in
                configuration.label
                    .markdownTextStyle {
                        if configuration.row == 0 {
                            FontWeight(.semibold)
                        }
                        FontSize(.em(0.92))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 5)
                    .padding(.horizontal, 8)
            }
            .thematicBreak {
                Divider()
                    .overlay(borderCol)
                    .markdownMargin(top: 8, bottom: 8)
            }
    }
}

private struct SummonCodeBlockView: View {
    let language: String?
    let content: String
    let label: CodeBlockConfiguration.Label
    let foregroundColor: Color
    let accentColor: Color
    let backgroundColor: Color
    let borderColor: Color
    let showHeader: Bool

    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showHeader || !(language?.isEmpty ?? true) {
                HStack(spacing: 6) {
                    Text((language?.isEmpty == false ? language! : "code").lowercased())
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(foregroundColor.opacity(0.65))
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(content, forType: .string)
                        copied = true
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 1_400_000_000)
                            copied = false
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: copied ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 9.5, weight: .semibold))
                                .contentTransition(.symbolEffect(.replace))
                                .symbolEffect(.bounce, value: copied)
                            Text(copied ? "Copied" : "Copy")
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(copied ? Color.green : foregroundColor.opacity(0.72))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(foregroundColor.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Copy code block")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(foregroundColor.opacity(0.05))

                Divider().opacity(0.22)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                label
                    .fixedSize(horizontal: false, vertical: true)
                    .relativeLineSpacing(.em(0.18))
                    .markdownTextStyle {
                        FontFamilyVariant(.monospaced)
                        FontSize(.em(0.88))
                        ForegroundColor(foregroundColor.opacity(0.94))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
            }
        }
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(backgroundColor))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(borderColor, lineWidth: 0.75))
    }
}

/// Backward-compatible wrapper delegating cleanly to `SummonMarkdownView` (`MarkdownUI`).
struct BlockMarkdownView: View {
    let markdown: String
    let foregroundColor: Color
    var fontSize: CGFloat = 12.5
    var showCodeBlockHeaders: Bool = false

    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        SummonMarkdownView(
            markdown: markdown,
            foregroundColor: foregroundColor,
            accentColor: theme.accent,
            fontSize: fontSize,
            showCodeBlockHeaders: showCodeBlockHeaders
        )
    }
}

/// Native TextKit Markdown `NSTextView` supporting live shortcuts (`⌘B`, `⌘I`, `⌘U`, `⇧⌘X`, `⌘⇧D` timestamp),
/// `⌘K` link popover priority over Overlay Quick-Jump, live rich-Markdown syntax styling while typing,
/// and raw monospace mode when toggled (`EXP03`).
final class MarkdownNSTextView: NSTextView {
    var onCommandKLink: ((_ selectedText: String, _ range: NSRange) -> Void)?
    var onEscapeReleaseFocus: (() -> Void)?
    var onInsertTimestamp: (() -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""

        if isEditable {
            if mods == .command && key == "k" {
                let sel = selectedRange()
                let text = (string as NSString).substring(with: sel)
                onCommandKLink?(text, sel)
                return true
            }
            if mods == .command && key == "b" {
                wrapSelection(prefix: "**", suffix: "**")
                return true
            }
            if mods == .command && key == "i" {
                wrapSelection(prefix: "*", suffix: "*")
                return true
            }
            if mods == .command && key == "u" {
                wrapSelection(prefix: "<u>", suffix: "</u>")
                return true
            }
            if mods == [.command, .shift] && key == "x" {
                wrapSelection(prefix: "~~", suffix: "~~")
                return true
            }
            if mods == [.command, .shift] && key == "d" {
                onInsertTimestamp?()
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape releases focus back to canvas before dismissing overlay
            window?.makeFirstResponder(nil)
            onEscapeReleaseFocus?()
            return
        }
        super.keyDown(with: event)
    }

    func wrapSelection(prefix: String, suffix: String) {
        guard isEditable else { return }
        let sel = selectedRange()
        let current = (string as NSString).substring(with: sel)
        let replacement = "\(prefix)\(current)\(suffix)"
        if shouldChangeText(in: sel, replacementString: replacement) {
            replaceCharacters(in: sel, with: replacement)
            didChangeText()
            let innerStart = sel.location + (prefix as NSString).length
            setSelectedRange(NSRange(location: innerStart, length: (current as NSString).length))
        }
    }

    func prefixCurrentLine(with marker: String) {
        guard isEditable else { return }
        let ns = string as NSString
        let lineRange = ns.lineRange(for: selectedRange())
        let line = ns.substring(with: lineRange)
        let replacement = "\(marker)\(line)"
        if shouldChangeText(in: lineRange, replacementString: replacement) {
            replaceCharacters(in: lineRange, with: replacement)
            didChangeText()
        }
    }
}

/// Fast `< 1 ms` live Markdown text-storage highlighter for Rich Text editing mode.
/// Preserves exact plain-text character offsets (never mutates string characters) so undo, cursor,
/// selection, and `store.json` Markdown persistence remain 100% lossless.
enum LiveMarkdownStyler {
    private static let headingRegex = try! NSRegularExpression(pattern: "^(#{1,4})(\\s+)(.*)$", options: [.anchorsMatchLines])
    private static let boldRegex = try! NSRegularExpression(pattern: "(\\*\\*|__)(?=\\S)(.+?)(?<=\\S)\\1", options: [])
    private static let italicRegex = try! NSRegularExpression(pattern: "(?<![\\*_])([\\*_])(?=\\S)([^\\*_]+?)(?<=\\S)\\1(?![\\*_])", options: [])
    private static let strikeRegex = try! NSRegularExpression(pattern: "(~~)(?=\\S)(.+?)(?<=\\S)\\1", options: [])
    private static let inlineCodeRegex = try! NSRegularExpression(pattern: "(`)([^`\\n]+)(`)", options: [])
    private static let blockquoteRegex = try! NSRegularExpression(pattern: "^(>\\s?)(.*)$", options: [.anchorsMatchLines])
    private static let linkRegex = try! NSRegularExpression(pattern: "(\\[)([^\\]]+)(\\]\\()([^\\)]+)(\\))", options: [])

    static func apply(
        to textStorage: NSTextStorage,
        rawMonospace: Bool,
        foregroundColor: NSColor,
        accentColor: NSColor,
        fontSize: CGFloat,
        targetRange: NSRange? = nil
    ) {
        let totalLength = textStorage.length
        let fullRange = NSRange(location: 0, length: totalLength)
        let activeRange: NSRange
        if let targetRange,
           targetRange.location >= 0,
           targetRange.location + targetRange.length <= totalLength {
            activeRange = targetRange
        } else {
            activeRange = fullRange
        }
        let baseFont = rawMonospace
            ? NSFont.monospacedSystemFont(ofSize: max(11, fontSize - 0.5), weight: .regular)
            : NSFont.systemFont(ofSize: fontSize, weight: .regular)

        textStorage.beginEditing()
        defer { textStorage.endEditing() }

        textStorage.setAttributes([
            .font: baseFont,
            .foregroundColor: foregroundColor
        ], range: activeRange)

        guard !rawMonospace, activeRange.length > 0, totalLength <= 24_000 else { return }

        let text = textStorage.string
        let syntaxDimColor = foregroundColor.withAlphaComponent(0.32)
        let boldFont = NSFont.systemFont(ofSize: fontSize, weight: .bold)
        let italicFont = NSFontManager.shared.convert(baseFont, toHaveTrait: .italicFontMask)
        let codeFont = NSFont.monospacedSystemFont(ofSize: max(10.5, fontSize - 1), weight: .regular)
        let codeBg = foregroundColor.withAlphaComponent(0.09)

        // Headings
        for match in headingRegex.matches(in: text, range: activeRange) {
            let level = match.range(at: 1).length
            let scale: CGFloat = level == 1 ? 1.35 : (level == 2 ? 1.18 : 1.06)
            let hFont = NSFont.systemFont(ofSize: fontSize * scale, weight: .bold)
            textStorage.addAttribute(.font, value: hFont, range: match.range)
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: match.range(at: 1))
        }

        // Blockquotes
        for match in blockquoteRegex.matches(in: text, range: activeRange) {
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: match.range(at: 1))
            textStorage.addAttributes([
                .foregroundColor: foregroundColor.withAlphaComponent(0.72),
                .font: italicFont
            ], range: match.range(at: 2))
        }

        // Bold
        for match in boldRegex.matches(in: text, range: activeRange) {
            textStorage.addAttribute(.font, value: boldFont, range: match.range(at: 2))
            let openRange = NSRange(location: match.range.location, length: match.range(at: 1).length)
            let closeRange = NSRange(location: match.range.location + match.range.length - match.range(at: 1).length, length: match.range(at: 1).length)
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: openRange)
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: closeRange)
        }

        // Italic
        for match in italicRegex.matches(in: text, range: activeRange) {
            textStorage.addAttribute(.font, value: italicFont, range: match.range(at: 2))
            let openRange = NSRange(location: match.range.location, length: 1)
            let closeRange = NSRange(location: match.range.location + match.range.length - 1, length: 1)
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: openRange)
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: closeRange)
        }

        // Strikethrough
        for match in strikeRegex.matches(in: text, range: activeRange) {
            textStorage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: match.range(at: 2))
            textStorage.addAttribute(.foregroundColor, value: foregroundColor.withAlphaComponent(0.55), range: match.range(at: 2))
            let openRange = NSRange(location: match.range.location, length: 2)
            let closeRange = NSRange(location: match.range.location + match.range.length - 2, length: 2)
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: openRange)
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: closeRange)
        }

        // Inline code
        for match in inlineCodeRegex.matches(in: text, range: activeRange) {
            textStorage.addAttributes([
                .font: codeFont,
                .backgroundColor: codeBg
            ], range: match.range(at: 2))
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: match.range(at: 1))
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: match.range(at: 3))
        }

        // Links
        for match in linkRegex.matches(in: text, range: activeRange) {
            textStorage.addAttributes([
                .foregroundColor: accentColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue
            ], range: match.range(at: 2))
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: match.range(at: 1))
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: match.range(at: 3))
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: match.range(at: 4))
            textStorage.addAttribute(.foregroundColor, value: syntaxDimColor, range: match.range(at: 5))
        }
    }
}

struct MarkdownTextView: NSViewRepresentable {
    @Binding var markdown: String
    let isLocked: Bool
    let rawMonospace: Bool
    let autoFocusOnMount: Bool
    let foregroundColor: NSColor
    let accentColor: NSColor
    let fontSize: CGFloat
    let onFocusChanged: (Bool) -> Void
    let onCommandKLink: (_ selectedText: String, _ range: NSRange, _ textView: MarkdownNSTextView) -> Void
    let onTextViewReady: ((MarkdownNSTextView) -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder

        let tv = MarkdownNSTextView(frame: NSRect(x: 0, y: 0, width: 280, height: 180))
        tv.drawsBackground = false
        tv.isRichText = !rawMonospace
        tv.importsGraphics = false
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticLinkDetectionEnabled = rawMonospace
        tv.usesFindBar = false
        tv.allowsUndo = true
        tv.font = rawMonospace
            ? NSFont.monospacedSystemFont(ofSize: max(11, fontSize - 0.5), weight: .regular)
            : NSFont.systemFont(ofSize: fontSize)
        tv.textColor = foregroundColor
        tv.insertionPointColor = foregroundColor
        tv.textContainerInset = NSSize(width: 6, height: 6)
        tv.autoresizingMask = [.width]
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.textContainer?.widthTracksTextView = true
        tv.delegate = context.coordinator

        tv.onCommandKLink = { [weak tv] selText, range in
            guard let tv else { return }
            context.coordinator.parent.onCommandKLink(selText, range, tv)
        }
        tv.onInsertTimestamp = { [weak tv] in
            guard let tv, tv.isEditable else { return }
            let fmt = DateFormatter()
            fmt.dateFormat = "HH:mm"
            let stamp = "\n### \(fmt.string(from: Date())) — "
            tv.insertText(stamp, replacementRange: tv.selectedRange())
        }
        tv.onEscapeReleaseFocus = {
            context.coordinator.parent.onFocusChanged(false)
        }

        tv.string = markdown
        tv.isEditable = !isLocked
        tv.isSelectable = true
        if let storage = tv.textStorage {
            LiveMarkdownStyler.apply(
                to: storage,
                rawMonospace: rawMonospace,
                foregroundColor: foregroundColor,
                accentColor: accentColor,
                fontSize: fontSize
            )
        }
        scroll.documentView = tv
        context.coordinator.textView = tv
        onTextViewReady?(tv)

        if autoFocusOnMount && !isLocked {
            DispatchQueue.main.async { [weak tv] in
                guard let tv, let window = tv.window else { return }
                window.makeFirstResponder(tv)
                let end = (tv.string as NSString).length
                tv.setSelectedRange(NSRange(location: end, length: 0))
            }
        }
        return scroll
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = context.coordinator.textView else { return }
        tv.isEditable = !isLocked
        tv.isRichText = !rawMonospace
        tv.insertionPointColor = foregroundColor
        let modeOrStyleChanged = context.coordinator.lastRawMonospace != rawMonospace
            || context.coordinator.lastFontSize != fontSize
        context.coordinator.lastRawMonospace = rawMonospace
        context.coordinator.lastFontSize = fontSize

        if tv.string != markdown && !context.coordinator.isUpdatingFromTyping {
            let savedSel = tv.selectedRange()
            tv.string = markdown
            let clamped = min(savedSel.location, (markdown as NSString).length)
            tv.setSelectedRange(NSRange(location: clamped, length: 0))
            if let storage = tv.textStorage {
                LiveMarkdownStyler.apply(
                    to: storage,
                    rawMonospace: rawMonospace,
                    foregroundColor: foregroundColor,
                    accentColor: accentColor,
                    fontSize: fontSize
                )
            }
        } else if modeOrStyleChanged, let storage = tv.textStorage {
            LiveMarkdownStyler.apply(
                to: storage,
                rawMonospace: rawMonospace,
                foregroundColor: foregroundColor,
                accentColor: accentColor,
                fontSize: fontSize
            )
        }
        tv.typingAttributes = [
            .font: rawMonospace
                ? NSFont.monospacedSystemFont(ofSize: max(11, fontSize - 0.5), weight: .regular)
                : NSFont.systemFont(ofSize: fontSize),
            .foregroundColor: foregroundColor
        ]
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownTextView
        weak var textView: MarkdownNSTextView?
        var isUpdatingFromTyping = false
        var lastRawMonospace: Bool
        var lastFontSize: CGFloat

        init(parent: MarkdownTextView) {
            self.parent = parent
            self.lastRawMonospace = parent.rawMonospace
            self.lastFontSize = parent.fontSize
        }

        func textDidBeginEditing(_ notification: Notification) {
            parent.onFocusChanged(true)
        }

        func textDidEndEditing(_ notification: Notification) {
            parent.onFocusChanged(false)
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = textView else { return }
            isUpdatingFromTyping = true
            let currentText = tv.string
            if let storage = tv.textStorage {
                // Scope live regex highlighting strictly to the edited paragraph for O(paragraph) keystroke latency.
                let nsText = currentText as NSString
                let sel = tv.selectedRange()
                let safeLoc = min(max(0, sel.location), nsText.length)
                let paraRange = nsText.paragraphRange(for: NSRange(location: safeLoc, length: 0))
                LiveMarkdownStyler.apply(
                    to: storage,
                    rawMonospace: parent.rawMonospace,
                    foregroundColor: parent.foregroundColor,
                    accentColor: parent.accentColor,
                    fontSize: parent.fontSize,
                    targetRange: nsText.length > 500 ? paraRange : nil
                )
            }
            parent.markdown = currentText
            isUpdatingFromTyping = false
        }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            let url: URL?
            if let u = link as? URL { url = u }
            else if let s = link as? String { url = URL(string: s) }
            else { url = nil }
            guard let target = url else { return false }
            if parent.isLocked || NSEvent.modifierFlags.contains(.command) {
                NSWorkspace.shared.open(target)
                return true
            }
            return false
        }
    }
}

/// On-canvas & Editor Rich-Markdown Scratchpad Card surface (`EXP03`) with:
/// - Rich formatted Markdown by default (`MarkdownUI` rendering + live rich-styled editing on click)
/// - Crisp Raw Markdown toggle button (`M↓`) in the compact action bar
/// - 1-click Read-Only Lock (`🔒`), animated popping checkmark on Copy Markdown, and `⌘K` link popover
/// - Zero destructive Clear button (users edit or delete text directly)
struct ScratchpadCardBodyView: View {
    let card: Card
    let store: CanvasStore
    var foregroundColor: Color = .primary
    var showPermanentToolbar: Bool = false

    @State private var isFocused: Bool = false
    @State private var isEditingRich: Bool = false
    @State private var showRawMarkdown: Bool = false
    @State private var copiedCheckmark: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil
    @State private var activeTextView: MarkdownNSTextView? = nil
    @State private var linkPopoverState: (range: NSRange, label: String, url: String)? = nil
    @FocusState private var isLinkFieldFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    private var payload: ScratchpadPayload {
        store.cardsById[card.id]?.typePayload.scratchpadPayload ?? card.typePayload.scratchpadPayload ?? ScratchpadPayload()
    }

    var body: some View {
        let locked = payload.isLocked
        let shouldShowEditor = showRawMarkdown || (!locked && (isEditingRich || isFocused || payload.markdown.isEmpty))

        VStack(spacing: 0) {
            // Compact Scratchpad action bar (Read-Only Lock, Copy Markdown with animated checkmark, Raw Markdown toggle)
            HStack(spacing: 7) {
                Button {
                    var next = payload
                    next.isLocked.toggle()
                    if next.isLocked {
                        isEditingRich = false
                        isFocused = false
                    }
                    store.updateCardTypePayload(cardId: card.id, typePayload: .scratchpad(next))
                } label: {
                    Image(systemName: locked ? "lock.fill" : "lock.open")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(locked ? theme.accent : foregroundColor.opacity(0.68))
                }
                .buttonStyle(.plain)
                .summonTooltip(locked ? "Unlock note" : "Lock note (Read-Only)")

                Button {
                    _ = store.clipboard.publishPlainText(payload.markdown)
                    copiedCheckmark = true
                    copyResetTask?.cancel()
                    copyResetTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 1_400_000_000)
                        guard !Task.isCancelled else { return }
                        copiedCheckmark = false
                    }
                    let label = card.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.showToast(label.isEmpty ? "Copied Scratchpad" : "Copied “\(label)”")
                } label: {
                    Image(systemName: copiedCheckmark ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10.5, weight: copiedCheckmark ? .bold : .regular))
                        .foregroundStyle(copiedCheckmark ? Color.green : foregroundColor.opacity(0.74))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: copiedCheckmark)
                }
                .buttonStyle(.plain)
                .summonTooltip(copiedCheckmark ? "Copied!" : "Copy Markdown")

                Button {
                    showRawMarkdown.toggle()
                    if showRawMarkdown {
                        isEditingRich = true
                    }
                } label: {
                    HStack(spacing: 1.5) {
                        Text("M")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                        Image(systemName: "arrow.down")
                            .font(.system(size: 7.5, weight: .bold))
                    }
                    .foregroundStyle(showRawMarkdown ? theme.accentText : foregroundColor.opacity(0.72))
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(showRawMarkdown ? theme.accent : foregroundColor.opacity(0.10))
                    )
                }
                .buttonStyle(.plain)
                .summonTooltip(
                    showRawMarkdown ? "Switch to Rich Text" : "Show Raw Markdown",
                    subtitle: showRawMarkdown ? "Render formatted headings, lists & tables" : "Inspect and edit raw Markdown syntax"
                )

                Spacer()

                if locked {
                    Text("Read-Only")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(foregroundColor.opacity(0.6))
                } else if showRawMarkdown {
                    Text("Raw Markdown")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(foregroundColor.opacity(0.55))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)

            // Contextual Formatting Toolbar (shown when actively editing & unlocked)
            if !locked && (showPermanentToolbar || isFocused) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        toolbarBtn("H2") { activeTextView?.prefixCurrentLine(with: "## ") }
                        toolbarBtn("B") { activeTextView?.wrapSelection(prefix: "**", suffix: "**") }
                        toolbarBtn("I") { activeTextView?.wrapSelection(prefix: "*", suffix: "*") }
                        toolbarBtn("S") { activeTextView?.wrapSelection(prefix: "~~", suffix: "~~") }
                        toolbarBtn("•") { activeTextView?.prefixCurrentLine(with: "- ") }
                        toolbarBtn("1.") { activeTextView?.prefixCurrentLine(with: "1. ") }
                        toolbarBtn("☑") { activeTextView?.prefixCurrentLine(with: "- [ ] ") }
                        toolbarBtn("<>") { activeTextView?.wrapSelection(prefix: "`", suffix: "`") }
                        toolbarBtn("Link") {
                            if let tv = activeTextView {
                                let sel = tv.selectedRange()
                                let txt = (tv.string as NSString).substring(with: sel)
                                linkPopoverState = (sel, txt, "https://")
                            }
                        }
                        toolbarBtn("Table") {
                            activeTextView?.insertText("\n| Key | Action |\n| --- | --- |\n| ⌘K | Quick-Jump |\n", replacementRange: activeTextView?.selectedRange() ?? NSRange(location: 0, length: 0))
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                }
                .background(foregroundColor.opacity(0.06))
            }

            // Inline Cmd+K Link Popover Bar
            if let linkState = linkPopoverState {
                HStack(spacing: 6) {
                    TextField("URL (https://…)", text: Binding(
                        get: { linkState.url },
                        set: { linkPopoverState = (linkState.range, linkState.label, $0) }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .focused($isLinkFieldFocused)
                    .onAppear { isLinkFieldFocused = true }
                    .onSubmit { insertPendingLink(linkState) }
                    .onExitCommand { linkPopoverState = nil }
                    Button("Insert") {
                        insertPendingLink(linkState)
                    }
                    .controlSize(.small)
                    Button("Cancel") { linkPopoverState = nil }
                        .controlSize(.small)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(foregroundColor.opacity(0.07))
            }

            // Body: Rich Markdown by default (`MarkdownUI`), switching seamlessly to live-styled editor on click,
            // or raw monospace Markdown when Raw Markdown toggle is on.
            if shouldShowEditor {
                ZStack(alignment: .topLeading) {
                    if payload.markdown.isEmpty {
                        Text(showRawMarkdown ? "Type Markdown…" : "Start typing…")
                            .font(.system(size: 12.5, design: showRawMarkdown ? .monospaced : .default))
                            .foregroundStyle(foregroundColor.opacity(0.38))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .allowsHitTesting(false)
                    }
                    MarkdownTextView(
                        markdown: Binding(
                            get: { payload.markdown },
                            set: { newMd in
                                var next = payload
                                next.markdown = newMd
                                store.updateCardTypePayload(cardId: card.id, typePayload: .scratchpad(next))
                            }
                        ),
                        isLocked: locked,
                        rawMonospace: showRawMarkdown,
                        autoFocusOnMount: isEditingRich || store.pendingScratchpadFocusCardId == card.id,
                        foregroundColor: NSColor(foregroundColor),
                        accentColor: NSColor(theme.accent),
                        fontSize: 12.5,
                        onFocusChanged: { focused in
                            isFocused = focused
                            if !focused && !showRawMarkdown && !payload.markdown.isEmpty {
                                isEditingRich = false
                            }
                        },
                        onCommandKLink: { selText, range, tv in
                            activeTextView = tv
                            linkPopoverState = (range, selText, "https://")
                        },
                        onTextViewReady: { tv in
                            DispatchQueue.main.async {
                                activeTextView = tv
                                if store.pendingScratchpadFocusCardId == card.id {
                                    store.pendingScratchpadFocusCardId = nil
                                    isEditingRich = true
                                    tv.window?.makeFirstResponder(tv)
                                }
                            }
                        }
                    )
                }
            } else {
                ScrollView {
                    Group {
                        if payload.markdown.isEmpty {
                            Text(locked ? "Locked empty note" : "Click to start writing…")
                                .font(.system(size: 12.5))
                                .foregroundStyle(foregroundColor.opacity(0.45))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            SummonMarkdownView(
                                markdown: payload.markdown,
                                foregroundColor: foregroundColor,
                                accentColor: theme.accent,
                                fontSize: 12.5,
                                showCodeBlockHeaders: false
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, minHeight: 80, alignment: .topLeading)
                    .contentShape(Rectangle())
                }
                .onTapGesture {
                    guard !locked else { return }
                    isEditingRich = true
                }
            }
        }
        .onAppear {
            if store.pendingScratchpadFocusCardId == card.id {
                isEditingRich = true
            }
        }
        .onChange(of: store.pendingScratchpadFocusCardId) { _, targetId in
            if targetId == card.id {
                isEditingRich = true
                if let tv = activeTextView {
                    store.pendingScratchpadFocusCardId = nil
                    tv.window?.makeFirstResponder(tv)
                }
            }
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    @ViewBuilder
    private func toolbarBtn(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(foregroundColor.opacity(0.88))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4).fill(foregroundColor.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }

    private func insertPendingLink(_ linkState: (range: NSRange, label: String, url: String)) {
        let trimmedURL = linkState.url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty, let tv = activeTextView else {
            linkPopoverState = nil
            return
        }
        let maxLen = (tv.string as NSString).length
        let safeLoc = min(max(0, linkState.range.location), maxLen)
        let safeLen = min(max(0, linkState.range.length), maxLen - safeLoc)
        let safeRange = NSRange(location: safeLoc, length: safeLen)
        let label = linkState.label.isEmpty ? trimmedURL : linkState.label
        tv.insertText("[\(label)](\(trimmedURL))", replacementRange: safeRange)
        linkPopoverState = nil
        tv.window?.makeFirstResponder(tv)
    }
}

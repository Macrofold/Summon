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
            accentColor: theme.iconAccent,
            fontSize: fontSize,
            showCodeBlockHeaders: showCodeBlockHeaders
        )
    }
}

/// Raw monospace Markdown `NSTextView` shown when the user toggles the Raw Markdown (`M↓`) button,
/// supporting shortcuts (`⌘B`, `⌘I`, `⌘U`, `⇧⌘X`, `⌘⇧D` timestamp, `⌘K` link popover) and
/// innermost-first `Escape` focus release (`EXP03`).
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
        if event.keyCode == 53 { // Escape releases focus back to canvas sink before dismissing overlay
            if let panel = window as? OverlayPanel {
                panel.resetFocusToCanvasSink()
            } else {
                window?.makeFirstResponder(nil)
            }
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

/// Raw Markdown monospace editor backing the `M↓` raw-source toggle on Scratchpad cards.
struct MarkdownTextView: NSViewRepresentable {
    @Binding var markdown: String
    let isLocked: Bool
    let autoFocusOnMount: Bool
    let foregroundColor: NSColor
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
        let monoFont = NSFont.monospacedSystemFont(ofSize: max(11, fontSize - 0.5), weight: .regular)
        tv.drawsBackground = false
        tv.isRichText = false
        tv.importsGraphics = false
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticLinkDetectionEnabled = true
        tv.usesFindBar = false
        tv.allowsUndo = true
        tv.font = monoFont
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
        let monoFont = NSFont.monospacedSystemFont(ofSize: max(11, fontSize - 0.5), weight: .regular)
        tv.isEditable = !isLocked
        tv.font = monoFont
        tv.textColor = foregroundColor
        tv.insertionPointColor = foregroundColor

        if tv.string != markdown && !context.coordinator.isUpdatingFromTyping && !tv.hasMarkedText() {
            let savedSel = tv.selectedRange()
            tv.string = markdown
            let clamped = min(savedSel.location, (markdown as NSString).length)
            tv.setSelectedRange(NSRange(location: clamped, length: 0))
        }
        tv.typingAttributes = [
            .font: monoFont,
            .foregroundColor: foregroundColor
        ]
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownTextView
        weak var textView: MarkdownNSTextView?
        var isUpdatingFromTyping = false

        init(parent: MarkdownTextView) {
            self.parent = parent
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
            parent.markdown = tv.string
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

/// On-canvas & Pinned Notion-like Rich-Markdown Scratchpad Card surface (`EXP03`):
/// - Direct single-click rich-text editing powered by our shared offline TipTap (ProseMirror) bundle —
///   zero double-click to edit, zero preview-vs-edit swap, zero raw `**`/`# ` syntax clutter in Rich mode.
/// - 1-click Raw Markdown (`M↓`) toggle button to inspect or edit raw Markdown source directly.
/// - 1-click Read-Only Lock (`🔒`), animated Copy Markdown checkmark, contextual formatting bar on focus,
///   clickable inline checkboxes, editable tables, hover-copy code blocks, and `⌘K` link bar.
struct ScratchpadCardBodyView: View {
    let card: Card
    let store: CanvasStore
    var foregroundColor: Color = .primary
    var showPermanentToolbar: Bool = false
    var showLockedStatusText: Bool = true

    @State private var isFocused: Bool = false
    @State private var isRichPainted: Bool = false
    @State private var blurHideTask: Task<Void, Never>? = nil
    @State private var showRawMarkdown: Bool = false
    @State private var activeFormatting: ScratchpadActiveFormatting = ScratchpadActiveFormatting()
    @State private var copiedCheckmark: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil
    @State private var webController = ScratchpadWebEditorController()
    @State private var activeRawTextView: MarkdownNSTextView? = nil
    @State private var linkPopoverState: (rawRange: NSRange?, label: String, url: String)? = nil
    @FocusState private var isLinkFieldFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    private var payload: ScratchpadPayload {
        card.typePayload.scratchpadPayload ?? ScratchpadPayload()
    }

    private var resolvedCardColors: (backgroundHex: String, foregroundHex: String) {
        card.resolvedColors(for: theme)
    }

    private var accentSpec: CardIconAccentSpec {
        cardEffectiveIconAccentSpec(for: card, theme: theme, resolvedForegroundHex: resolvedCardColors.foregroundHex)
    }

    var body: some View {
        let locked = payload.isLocked
        let fontSize = 12.5 * store.settings.readingTextScale.multiplier

        VStack(spacing: 0) {
            // Compact Scratchpad action bar (Read-Only Lock, Copy Markdown with animated checkmark, Raw Markdown toggle)
            HStack(spacing: 7) {
                Button {
                    let targetLocked = !payload.isLocked
                    if targetLocked {
                        blurHideTask?.cancel()
                        blurHideTask = nil
                        isFocused = false
                        linkPopoverState = nil
                        flushRichMarkdown(commitToStore: false) { latestMd in
                            var next = payload
                            next.markdown = latestMd
                            next.isLocked = true
                            webController.blur()
                            store.updateCardTypePayload(cardId: card.id, typePayload: .scratchpad(next))
                        }
                    } else {
                        var next = payload
                        next.isLocked = false
                        store.updateCardTypePayload(cardId: card.id, typePayload: .scratchpad(next))
                    }
                } label: {
                    Image(systemName: locked ? "lock.fill" : "lock.open")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(locked ? theme.iconAccent : foregroundColor.opacity(0.65))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .summonTooltip(locked ? "Unlock note" : "Lock note (Read-Only)")

                Button {
                    flushRichMarkdown { latestMd in
                        _ = store.clipboard.publishPlainText(latestMd)
                        copiedCheckmark = true
                        copyResetTask?.cancel()
                        copyResetTask = Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 1_400_000_000)
                            guard !Task.isCancelled else { return }
                            copiedCheckmark = false
                        }
                        let label = card.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.showToast(label.isEmpty ? "Copied Scratchpad" : "Copied “\(label)”")
                    }
                } label: {
                    Image(systemName: copiedCheckmark ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10, weight: copiedCheckmark ? .bold : .regular))
                        .foregroundStyle(copiedCheckmark ? Color.green : foregroundColor.opacity(0.72))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: copiedCheckmark)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .summonTooltip(copiedCheckmark ? "Copied!" : "Copy Markdown")

                Button {
                    linkPopoverState = nil
                    if showRawMarkdown {
                        showRawMarkdown = false
                    } else {
                        flushRichMarkdown { _ in
                            webController.blur()
                            showRawMarkdown = true
                        }
                    }
                } label: {
                    HStack(spacing: 1.5) {
                        Text("M↓")
                            .font(LumenFontRegistry.monoFont(size: 8.5, weight: .semibold))
                    }
                    .foregroundStyle(showRawMarkdown ? theme.accentText : foregroundColor.opacity(0.72))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                            .fill(showRawMarkdown ? theme.accent : foregroundColor.opacity(0.07))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                            .strokeBorder(showRawMarkdown ? Color.clear : foregroundColor.opacity(0.14), lineWidth: 0.8)
                    )
                }
                .buttonStyle(.plain)
                .summonTooltip(
                    showRawMarkdown ? "Switch to Rich Text" : "Switch to Raw Markdown",
                    subtitle: showRawMarkdown ? "Edit formatted headings, checkboxes & tables directly" : "View and edit raw Markdown syntax"
                )

                Spacer()

                if locked && showLockedStatusText {
                    Text("READ-ONLY")
                        .font(LumenFontRegistry.monoFont(size: 9, weight: .medium))
                        .tracking(0.5)
                        .foregroundStyle(foregroundColor.opacity(0.55))
                } else if !locked && showRawMarkdown {
                    Text("RAW MD")
                        .font(LumenFontRegistry.monoFont(size: 9, weight: .medium))
                        .tracking(0.5)
                        .foregroundStyle(foregroundColor.opacity(0.55))
                }
            }
            .padding(.horizontal, LumenTokens.spaceCard)
            .padding(.vertical, 4)

            // Calm Contextual Formatting Toolbar (shown only while focused & unlocked)
            if !locked && (showPermanentToolbar || isFocused) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 3.5) {
                        toolbarBtn("H1", active: !showRawMarkdown && activeFormatting.h1, tooltip: "Heading 1 (# )") {
                            runToolbarAction(rich: "h1", rawPrefix: "# ")
                        }
                        toolbarBtn("H2", active: !showRawMarkdown && activeFormatting.h2, tooltip: "Heading 2 (## )") {
                            runToolbarAction(rich: "h2", rawPrefix: "## ")
                        }
                        toolbarBtn("H3", active: !showRawMarkdown && activeFormatting.h3, tooltip: "Heading 3 (### )") {
                            runToolbarAction(rich: "h3", rawPrefix: "### ")
                        }
                        toolbarBtn("B", active: !showRawMarkdown && activeFormatting.bold, tooltip: "Bold (⌘B)") {
                            runToolbarAction(rich: "bold", rawWrap: ("**", "**"))
                        }
                        toolbarBtn("I", active: !showRawMarkdown && activeFormatting.italic, tooltip: "Italic (⌘I)") {
                            runToolbarAction(rich: "italic", rawWrap: ("*", "*"))
                        }
                        toolbarBtn("U", active: !showRawMarkdown && activeFormatting.underline, tooltip: "Underline (⌘U)") {
                            runToolbarAction(rich: "underline", rawWrap: ("<u>", "</u>"))
                        }
                        toolbarBtn("S", active: !showRawMarkdown && activeFormatting.strike, tooltip: "Strikethrough (⇧⌘X)") {
                            runToolbarAction(rich: "strike", rawWrap: ("~~", "~~"))
                        }
                        toolbarBtn("•", active: !showRawMarkdown && activeFormatting.bulletList, tooltip: "Bullet List (⇧⌘8)") {
                            runToolbarAction(rich: "bulletList", rawPrefix: "- ")
                        }
                        toolbarBtn("1.", active: !showRawMarkdown && activeFormatting.orderedList, tooltip: "Numbered List (⇧⌘7)") {
                            runToolbarAction(rich: "orderedList", rawPrefix: "1. ")
                        }
                        toolbarBtn("☑", active: !showRawMarkdown && activeFormatting.taskList, tooltip: "Checkbox List (⇧⌘9)") {
                            runToolbarAction(rich: "taskList", rawPrefix: "- [ ] ")
                        }
                        toolbarBtn("<>", active: !showRawMarkdown && activeFormatting.code, tooltip: "Inline Code (⌘E)") {
                            runToolbarAction(rich: "code", rawWrap: ("`", "`"))
                        }
                        toolbarBtn("Code", active: !showRawMarkdown && activeFormatting.codeBlock, tooltip: "Code Block (```)") {
                            runToolbarAction(rich: "codeBlock", rawInsert: "\n```\n\n```\n")
                        }
                        toolbarBtn("Quote", active: !showRawMarkdown && activeFormatting.blockquote, tooltip: "Quote (> )") {
                            runToolbarAction(rich: "blockquote", rawPrefix: "> ")
                        }
                        toolbarBtn("Link", active: !showRawMarkdown && activeFormatting.link, tooltip: "Insert / Edit Link (⌘K)") {
                            openLinkPopover()
                        }
                        toolbarBtn("Table", active: !showRawMarkdown && activeFormatting.inTable, tooltip: "Insert 2×2 Table") {
                            runToolbarAction(rich: "table", rawInsert: "\n| Column 1 | Column 2 |\n| --- | --- |\n|  |  |\n")
                        }
                        if !showRawMarkdown && activeFormatting.inTable {
                            toolbarBtn("+Row", active: false, tooltip: "Add table row below") {
                                runToolbarAction(rich: "addRowAfter")
                            }
                            toolbarBtn("+Col", active: false, tooltip: "Add table column right") {
                                runToolbarAction(rich: "addColumnAfter")
                            }
                            toolbarBtn("✕Tbl", active: false, tooltip: "Delete table") {
                                runToolbarAction(rich: "deleteTable")
                            }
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
                        set: { linkPopoverState = (linkState.rawRange, linkState.label, $0) }
                    ))
                    .summonInputWell(horizontalPadding: 8, verticalPadding: 4)
                    .focused($isLinkFieldFocused)
                    .onAppear { isLinkFieldFocused = true }
                    .onSubmit { insertPendingLink(linkState) }
                    .onExitCommand { linkPopoverState = nil }

                    Button("Apply") {
                        insertPendingLink(linkState)
                    }
                    .buttonStyle(SummonPrimaryButtonStyle(compact: true))

                    if !showRawMarkdown && activeFormatting.link {
                        Button("Remove") {
                            webController.applyLink(url: "")
                            linkPopoverState = nil
                        }
                        .buttonStyle(SummonDestructiveButtonStyle(compact: true))
                    }

                    Button("Cancel") { linkPopoverState = nil }
                        .buttonStyle(SummonSecondaryButtonStyle(compact: true))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(foregroundColor.opacity(0.07))
            }

            // Body: Keep the offline TipTap WKWebView warm underneath Raw Markdown mode so `M↓` toggling
            // is 0 ms instant with zero HTML reload flash and zero wasted JS re-parses while typing raw Markdown.
            // While WKWebView finishes its first painted frame on fresh mount/profile switch, render an instant
            // zero-latency native Markdown preview underneath so Scratchpad cards never flicker white or blank.
            ZStack(alignment: .topLeading) {
                if !showRawMarkdown && !isRichPainted {
                    ScrollView(.vertical, showsIndicators: false) {
                        Group {
                            if payload.markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text("Click to start typing…")
                                    .font(.system(size: fontSize))
                                    .foregroundStyle(foregroundColor.opacity(0.38))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                SummonMarkdownView(
                                    markdown: payload.markdown,
                                    foregroundColor: foregroundColor,
                                    accentColor: accentSpec.color,
                                    fontSize: fontSize,
                                    showCodeBlockHeaders: false
                                )
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                    }
                    .allowsHitTesting(false)
                }

                ScratchpadRichWebViewRepresentable(
                    markdown: payload.markdown,
                    isLocked: locked,
                    isSuspended: showRawMarkdown,
                    backgroundHex: resolvedCardColors.backgroundHex,
                    foregroundHex: resolvedCardColors.foregroundHex,
                    accentHex: accentSpec.hex,
                    accentTextHex: ColorPalette.contrastingInkHex(forBackgroundHex: accentSpec.hex),
                    isDark: theme.isDark,
                    fontSize: fontSize,
                    autoFocusOnMount: store.pendingScratchpadFocusCardId == card.id,
                    controller: webController,
                    onMarkdownChanged: { newMd in
                        guard !payload.isLocked else { return }
                        var next = payload
                        if next.markdown != newMd {
                            next.markdown = newMd
                            store.updateCardTypePayload(cardId: card.id, typePayload: .scratchpad(next))
                        }
                    },
                    onFocusChanged: { focused in
                        handleEditorFocusChanged(focused)
                    },
                    onActiveFormattingChanged: { nextActive in
                        if activeFormatting != nextActive {
                            activeFormatting = nextActive
                        }
                    },
                    onOpenLinkPopover: { selectedText, existingHref in
                        blurHideTask?.cancel()
                        blurHideTask = nil
                        isFocused = true
                        linkPopoverState = (nil, selectedText, existingHref.isEmpty ? "https://" : existingHref)
                    },
                    onCopyCodeBlock: { codeText in
                        _ = store.clipboard.publishPlainText(codeText)
                        store.showToast("Copied code block")
                    },
                    onInteractionStart: {
                        store.focusSurface(.card(card.id))
                    },
                    onEscapeReleaseFocus: {
                        blurHideTask?.cancel()
                        blurHideTask = nil
                        isFocused = false
                        linkPopoverState = nil
                    },
                    onPainted: {
                        isRichPainted = true
                    },
                    onAutoFocusApplied: {
                        if store.pendingScratchpadFocusCardId == card.id {
                            store.pendingScratchpadFocusCardId = nil
                        }
                    }
                )
                .opacity(showRawMarkdown ? 0 : 1)
                .allowsHitTesting(!showRawMarkdown)

                if showRawMarkdown {
                    ZStack(alignment: .topLeading) {
                        if payload.markdown.isEmpty {
                            Text("Type raw Markdown…")
                                .font(.system(size: max(11, fontSize - 0.5), design: .monospaced))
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
                            autoFocusOnMount: !locked,
                            foregroundColor: NSColor(foregroundColor),
                            fontSize: fontSize,
                            onFocusChanged: { focused in
                                handleEditorFocusChanged(focused)
                            },
                            onCommandKLink: { selText, range, tv in
                                blurHideTask?.cancel()
                                blurHideTask = nil
                                isFocused = true
                                activeRawTextView = tv
                                linkPopoverState = (range, selText, "https://")
                            },
                            onTextViewReady: { tv in
                                DispatchQueue.main.async {
                                    activeRawTextView = tv
                                }
                            }
                        )
                    }
                }
            }
        }
        .onAppear {
            // If the rich WebView is already painted (re-appearing from cache), focus immediately;
            // otherwise `autoFocusOnMount` + `onAutoFocusApplied` focus it deterministically on paint.
            if store.pendingScratchpadFocusCardId == card.id {
                if showRawMarkdown {
                    if let tv = activeRawTextView, !locked {
                        store.pendingScratchpadFocusCardId = nil
                        tv.window?.makeFirstResponder(tv)
                    }
                } else if isRichPainted && !locked {
                    store.pendingScratchpadFocusCardId = nil
                    webController.focusEnd()
                }
            }
        }
        .onChange(of: store.pendingScratchpadFocusCardId) { _, targetId in
            if targetId == card.id {
                if showRawMarkdown {
                    if let tv = activeRawTextView, !locked {
                        store.pendingScratchpadFocusCardId = nil
                        tv.window?.makeFirstResponder(tv)
                    }
                } else if isRichPainted && !locked {
                    store.pendingScratchpadFocusCardId = nil
                    webController.focusEnd()
                }
            }
        }
        .onDisappear {
            blurHideTask?.cancel()
            blurHideTask = nil
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    private func handleEditorFocusChanged(_ focused: Bool) {
        blurHideTask?.cancel()
        blurHideTask = nil
        if focused {
            isFocused = true
            store.focusSurface(.card(card.id))
        } else {
            if !showRawMarkdown && !payload.isLocked {
                flushRichMarkdown(commitToStore: true) { _ in }
            }
            // Brief 120 ms debounce prevents SwiftUI's formatting toolbar from unmounting mid-click
            // when mouseDown on a toolbar button temporarily blurs WKWebView before mouseUp fires.
            blurHideTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 120_000_000)
                guard !Task.isCancelled else { return }
                if linkPopoverState == nil {
                    isFocused = false
                }
            }
        }
    }

    private func flushRichMarkdown(
        commitToStore: Bool = true,
        _ completion: @escaping @MainActor (String) -> Void
    ) {
        guard !showRawMarkdown else {
            completion(payload.markdown)
            return
        }
        webController.flushAndGetMarkdown(fallback: payload.markdown) { latestMd in
            if commitToStore && !payload.isLocked && latestMd != payload.markdown {
                var next = payload
                next.markdown = latestMd
                store.updateCardTypePayload(cardId: card.id, typePayload: .scratchpad(next))
            }
            completion(latestMd)
        }
    }

    @ViewBuilder
    private func toolbarBtn(
        _ title: String,
        active: Bool,
        tooltip: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(LumenFontRegistry.monoFont(size: 10.5, weight: .semibold))
                .foregroundStyle(active ? accentSpec.contrastingInk : foregroundColor.opacity(0.88))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: LumenTokens.radiusChip, style: .continuous)
                        .fill(active ? accentSpec.color : foregroundColor.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
        .summonTooltip(tooltip)
    }

    private func runToolbarAction(
        rich: String,
        rawPrefix: String? = nil,
        rawWrap: (String, String)? = nil,
        rawInsert: String? = nil
    ) {
        blurHideTask?.cancel()
        blurHideTask = nil
        isFocused = true
        if showRawMarkdown {
            guard let tv = activeRawTextView else { return }
            if let rawPrefix {
                tv.prefixCurrentLine(with: rawPrefix)
            } else if let rawWrap {
                tv.wrapSelection(prefix: rawWrap.0, suffix: rawWrap.1)
            } else if let rawInsert {
                tv.insertText(rawInsert, replacementRange: tv.selectedRange())
            }
        } else {
            webController.runCommand(rich)
        }
    }

    private func openLinkPopover() {
        blurHideTask?.cancel()
        blurHideTask = nil
        isFocused = true
        if showRawMarkdown {
            if let tv = activeRawTextView {
                let sel = tv.selectedRange()
                let txt = (tv.string as NSString).substring(with: sel)
                linkPopoverState = (sel, txt, "https://")
            }
        } else {
            webController.requestLinkSelection { selectedText, existingHref in
                linkPopoverState = (nil, selectedText, existingHref.isEmpty ? "https://" : existingHref)
            }
        }
    }

    private func insertPendingLink(_ linkState: (rawRange: NSRange?, label: String, url: String)) {
        let trimmedURL = linkState.url.trimmingCharacters(in: .whitespacesAndNewlines)
        if showRawMarkdown {
            guard !trimmedURL.isEmpty, let tv = activeRawTextView else {
                linkPopoverState = nil
                return
            }
            let baseRange = linkState.rawRange ?? tv.selectedRange()
            let maxLen = (tv.string as NSString).length
            let safeLoc = min(max(0, baseRange.location), maxLen)
            let safeLen = min(max(0, baseRange.length), maxLen - safeLoc)
            let safeRange = NSRange(location: safeLoc, length: safeLen)
            let label = linkState.label.isEmpty ? trimmedURL : linkState.label
            tv.insertText("[\(label)](\(trimmedURL))", replacementRange: safeRange)
            linkPopoverState = nil
            tv.window?.makeFirstResponder(tv)
        } else {
            webController.applyLink(url: trimmedURL, fallbackLabel: linkState.label.isEmpty ? nil : linkState.label)
            linkPopoverState = nil
        }
    }
}

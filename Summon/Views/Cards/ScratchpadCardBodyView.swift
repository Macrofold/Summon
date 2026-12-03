import SwiftUI
import AppKit

/// Native TextKit 2 Markdown `NSTextView` supporting live shortcuts (`⌘B`, `⌘I`, `⌘U`, `⇧⌘X`, `⌘⇧D` timestamp),
/// `⌘K` link popover priority over Overlay Quick-Jump, and Read-Only Cheat Sheet Lock (`isLocked`) (`EXP03`).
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

struct MarkdownTextView: NSViewRepresentable {
    @Binding var markdown: String
    let isLocked: Bool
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
        tv.drawsBackground = false
        tv.isRichText = false
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticLinkDetectionEnabled = true
        tv.usesFindBar = false
        tv.allowsUndo = true
        tv.font = NSFont.systemFont(ofSize: fontSize)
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
        return scroll
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = context.coordinator.textView else { return }
        tv.isEditable = !isLocked
        tv.textColor = foregroundColor
        tv.insertionPointColor = foregroundColor
        if tv.string != markdown && !context.coordinator.isUpdatingFromTyping {
            let savedSel = tv.selectedRange()
            tv.string = markdown
            let clamped = min(savedSel.location, (markdown as NSString).length)
            tv.setSelectedRange(NSRange(location: clamped, length: 0))
        }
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
            // Single-click opens links when Locked; Cmd+Click opens while unlocked
            if parent.isLocked || NSEvent.modifierFlags.contains(.command) {
                NSWorkspace.shared.open(target)
                return true
            }
            return false
        }
    }
}

/// Clean, dependency-free block Markdown renderer (headings, fenced code blocks, tables, lists, inline styling)
/// shared by locked Cheat Sheet `Scratchpad` cards and `AI Task` result windows.
struct BlockMarkdownView: View {
    let markdown: String
    let foregroundColor: Color
    var fontSize: CGFloat = 12.5

    private enum MarkdownBlock: Identifiable {
        case heading(level: Int, text: String)
        case codeBlock(language: String, code: String)
        case table(headers: [String], rows: [[String]])
        case bulletList(items: [String])
        case orderedList(items: [(number: Int, text: String)])
        case taskList(items: [(checked: Bool, text: String)])
        case paragraph(text: String)

        var id: String {
            switch self {
            case .heading(let l, let t): return "h\(l):\(t)"
            case .codeBlock(let lang, let c): return "c:\(lang):\(c.prefix(32))"
            case .table(let h, let r): return "t:\(h.joined()):\(r.count)"
            case .bulletList(let items): return "b:\(items.count):\(items.first ?? "")"
            case .orderedList(let items): return "o:\(items.count):\(items.first?.text ?? "")"
            case .taskList(let items): return "k:\(items.count):\(items.first?.text ?? "")"
            case .paragraph(let t): return "p:\(t.prefix(40))"
            }
        }
    }

    private static func parseOrderedItem(_ trimmed: String) -> (Int, String)? {
        let digits = trimmed.prefix(while: \.isNumber)
        guard !digits.isEmpty, let num = Int(digits) else { return nil }
        let rest = trimmed.dropFirst(digits.count)
        guard rest.hasPrefix(". ") else { return nil }
        return (num, String(rest.dropFirst(2)))
    }

    private static func parseTaskItem(_ trimmed: String) -> (Bool, String)? {
        if trimmed.hasPrefix("- [ ] ") || trimmed.hasPrefix("* [ ] ") {
            return (false, String(trimmed.dropFirst(6)))
        }
        if trimmed.hasPrefix("- [x] ") || trimmed.hasPrefix("- [X] ") || trimmed.hasPrefix("* [x] ") || trimmed.hasPrefix("* [X] ") {
            return (true, String(trimmed.dropFirst(6)))
        }
        return nil
    }

    private static func parseBlocks(_ raw: String) -> [MarkdownBlock] {
        let lines = raw.components(separatedBy: .newlines)
        var blocks: [MarkdownBlock] = []
        var i = 0

        func splitTableRow(_ line: String) -> [String] {
            var trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("|") { trimmed.removeFirst() }
            if trimmed.hasSuffix("|") { trimmed.removeLast() }
            return trimmed.split(separator: "|", omittingEmptySubsequences: false)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
        }

        func isTableDivider(_ line: String) -> Bool {
            let cells = splitTableRow(line)
            guard !cells.isEmpty else { return false }
            return cells.allSatisfy { cell in
                let stripped = cell.replacingOccurrences(of: ":", with: "").replacingOccurrences(of: "-", with: "")
                return !cell.isEmpty && stripped.isEmpty && cell.contains("-")
            }
        }

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                i += 1
                continue
            }

            // Fenced code block
            if trimmed.hasPrefix("```") {
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                i += 1
                var codeLines: [String] = []
                while i < lines.count && !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[i])
                    i += 1
                }
                if i < lines.count { i += 1 }
                blocks.append(.codeBlock(language: lang, code: codeLines.joined(separator: "\n")))
                continue
            }

            // Heading (#, ##, ###)
            if trimmed.hasPrefix("#") {
                let hashes = trimmed.prefix { $0 == "#" }.count
                if hashes >= 1 && hashes <= 4 && trimmed.dropFirst(hashes).first == " " {
                    let text = String(trimmed.dropFirst(hashes + 1))
                    blocks.append(.heading(level: hashes, text: text))
                    i += 1
                    continue
                }
            }

            // Markdown pipe table
            if trimmed.contains("|"), i + 1 < lines.count, isTableDivider(lines[i + 1]) {
                let headers = splitTableRow(trimmed)
                i += 2
                var rows: [[String]] = []
                while i < lines.count {
                    let rowTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                    if rowTrimmed.isEmpty || !rowTrimmed.contains("|") { break }
                    rows.append(splitTableRow(rowTrimmed))
                    i += 1
                }
                blocks.append(.table(headers: headers, rows: rows))
                continue
            }

            // Task checkbox list (- [ ] / - [x])
            if parseTaskItem(trimmed) != nil {
                var items: [(checked: Bool, text: String)] = []
                while i < lines.count {
                    let lt = lines[i].trimmingCharacters(in: .whitespaces)
                    if let parsed = parseTaskItem(lt) {
                        items.append(parsed)
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.taskList(items: items))
                continue
            }

            // Numbered ordered list (1. 2. ...)
            if parseOrderedItem(trimmed) != nil {
                var items: [(number: Int, text: String)] = []
                while i < lines.count {
                    let lt = lines[i].trimmingCharacters(in: .whitespaces)
                    if let parsed = parseOrderedItem(lt) {
                        items.append(parsed)
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.orderedList(items: items))
                continue
            }

            // Bullet list
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                var items: [String] = []
                while i < lines.count {
                    let lt = lines[i].trimmingCharacters(in: .whitespaces)
                    if parseTaskItem(lt) != nil { break }
                    if lt.hasPrefix("- ") || lt.hasPrefix("* ") {
                        items.append(String(lt.dropFirst(2)))
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.bulletList(items: items))
                continue
            }

            // Paragraph
            var paraLines: [String] = [line]
            i += 1
            while i < lines.count {
                let nt = lines[i].trimmingCharacters(in: .whitespaces)
                if nt.isEmpty || nt.hasPrefix("```") || nt.hasPrefix("# ") || nt.hasPrefix("## ") || nt.hasPrefix("### ") || nt.hasPrefix("#### ")
                    || nt.hasPrefix("- ") || nt.hasPrefix("* ")
                    || parseOrderedItem(nt) != nil
                    || (nt.contains("|") && i + 1 < lines.count && isTableDivider(lines[i + 1])) {
                    break
                }
                paraLines.append(lines[i])
                i += 1
            }
            blocks.append(.paragraph(text: paraLines.joined(separator: "\n")))
        }
        return blocks
    }

    private func inlineMarkdownText(_ raw: String) -> Text {
        // Render `<u>...</u>` spans produced by ⌘U as native underlined text alongside standard inline Markdown.
        if raw.contains("<u>") && raw.contains("</u>") {
            var remaining = raw[...]
            var result = AttributedString()
            while let open = remaining.range(of: "<u>"),
                  let close = remaining[open.upperBound...].range(of: "</u>") {
                let prefix = String(remaining[..<open.lowerBound])
                if !prefix.isEmpty {
                    result += (try? AttributedString(markdown: prefix, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(prefix)
                }
                let inner = String(remaining[open.upperBound..<close.lowerBound])
                var underlined = (try? AttributedString(markdown: inner, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(inner)
                underlined.underlineStyle = .single
                result += underlined
                remaining = remaining[close.upperBound...]
            }
            if !remaining.isEmpty {
                let tail = String(remaining)
                result += (try? AttributedString(markdown: tail, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(tail)
            }
            return Text(result)
        }
        if let attr = try? AttributedString(markdown: raw, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            return Text(attr)
        }
        return Text(raw)
    }

    var body: some View {
        let blocks = Self.parseBlocks(markdown)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .heading(let level, let text):
                    let scale: CGFloat = level == 1 ? 1.28 : (level == 2 ? 1.14 : 1.04)
                    inlineMarkdownText(text)
                        .font(.system(size: fontSize * scale, weight: .bold))
                        .foregroundStyle(foregroundColor)
                case .codeBlock(_, let code):
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(code)
                            .font(.system(size: max(10.5, fontSize - 1), design: .monospaced))
                            .foregroundStyle(foregroundColor.opacity(0.92))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(7)
                    .background(RoundedRectangle(cornerRadius: 6).fill(foregroundColor.opacity(0.08)))
                case .table(let headers, let rows):
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            ForEach(Array(headers.enumerated()), id: \.offset) { _, col in
                                inlineMarkdownText(col)
                                    .font(.system(size: max(10.5, fontSize - 1), weight: .semibold))
                                    .foregroundStyle(foregroundColor)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 4)
                            }
                        }
                        .background(foregroundColor.opacity(0.10))
                        ForEach(Array(rows.enumerated()), id: \.offset) { rIdx, row in
                            Divider().opacity(0.22)
                            HStack(spacing: 0) {
                                ForEach(0..<max(headers.count, row.count), id: \.self) { cIdx in
                                    let val = cIdx < row.count ? row[cIdx] : ""
                                    inlineMarkdownText(val)
                                        .font(.system(size: max(10.5, fontSize - 1)))
                                        .foregroundStyle(foregroundColor.opacity(0.92))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3.5)
                                }
                            }
                            .background(rIdx.isMultiple(of: 2) ? Color.clear : foregroundColor.opacity(0.035))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(foregroundColor.opacity(0.18), lineWidth: 0.75))
                case .bulletList(let items):
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .top, spacing: 5) {
                                Text("•")
                                    .font(.system(size: fontSize, weight: .bold))
                                    .foregroundStyle(foregroundColor.opacity(0.7))
                                inlineMarkdownText(item)
                                    .font(.system(size: fontSize))
                                    .foregroundStyle(foregroundColor)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                case .orderedList(let items):
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .top, spacing: 5) {
                                Text("\(item.number).")
                                    .font(.system(size: fontSize, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(foregroundColor.opacity(0.7))
                                inlineMarkdownText(item.text)
                                    .font(.system(size: fontSize))
                                    .foregroundStyle(foregroundColor)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                case .taskList(let items):
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .top, spacing: 5) {
                                Image(systemName: item.checked ? "checkmark.square.fill" : "square")
                                    .font(.system(size: max(11, fontSize - 0.5)))
                                    .foregroundStyle(foregroundColor.opacity(item.checked ? 0.55 : 0.78))
                                    .padding(.top, 1.5)
                                inlineMarkdownText(item.text)
                                    .font(.system(size: fontSize))
                                    .foregroundStyle(foregroundColor.opacity(item.checked ? 0.55 : 1.0))
                                    .strikethrough(item.checked)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                case .paragraph(let text):
                    inlineMarkdownText(text)
                        .font(.system(size: fontSize))
                        .foregroundStyle(foregroundColor)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }
}

/// On-canvas & Editor Rich-Markdown Scratchpad Card surface (`EXP03`) with contextual toolbar,
/// 1-click Read-Only Cheat Sheet Lock (`🔒`), `⌘K` link popover, and `5 s` Undo Clear.
struct ScratchpadCardBodyView: View {
    let card: Card
    let store: CanvasStore
    var foregroundColor: Color = .primary
    var showPermanentToolbar: Bool = false

    @State private var isFocused: Bool = false
    @State private var activeTextView: MarkdownNSTextView? = nil
    @State private var pendingUndoClearedMarkdown: String? = nil
    @State private var undoClearTask: Task<Void, Never>? = nil
    @State private var linkPopoverState: (range: NSRange, label: String, url: String)? = nil
    @FocusState private var isLinkFieldFocused: Bool
    @Environment(\.resolvedTheme) private var theme

    private var payload: ScratchpadPayload {
        card.typePayload.scratchpadPayload ?? ScratchpadPayload()
    }

    var body: some View {
        let locked = payload.isLocked
        VStack(spacing: 0) {
            // Compact Scratchpad action bar (Lock, Copy, Undoable Clear)
            HStack(spacing: 6) {
                Button {
                    var next = payload
                    next.isLocked.toggle()
                    store.updateCardTypePayload(cardId: card.id, typePayload: .scratchpad(next))
                } label: {
                    Image(systemName: locked ? "lock.fill" : "lock.open")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(locked ? theme.accent : foregroundColor.opacity(0.7))
                }
                .buttonStyle(.plain)
                .summonTooltip(locked ? "Unlock scratchpad" : "Lock as read-only cheat sheet")

                Button {
                    _ = store.clipboard.publishPlainText(payload.markdown)
                    store.showToast("Copied “\(card.title)”")
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10.5))
                        .foregroundStyle(foregroundColor.opacity(0.75))
                }
                .buttonStyle(.plain)
                .summonTooltip("Copy Markdown")

                if !locked && !payload.markdown.isEmpty {
                    Button {
                        clearWithUndo()
                    } label: {
                        Image(systemName: "delete.left")
                            .font(.system(size: 10.5))
                            .foregroundStyle(foregroundColor.opacity(0.68))
                    }
                    .buttonStyle(.plain)
                    .summonTooltip("Clear scratchpad", subtitle: "5-second undo")
                }

                Spacer()

                if locked {
                    Text("Read-Only")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(foregroundColor.opacity(0.6))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)

            // Contextual Formatting Toolbar (shown ONLY when focused & unlocked, or permanently in Card Editor)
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

            // 5-second Undo Clear banner
            if pendingUndoClearedMarkdown != nil {
                HStack(spacing: 8) {
                    Text("Scratchpad cleared")
                        .font(.system(size: 11, weight: .medium))
                    Spacer()
                    Button("Undo") {
                        restoreClearedMarkdown()
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(theme.accent.opacity(0.14))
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

            // Rich Markdown Body (Read-only formatted block Markdown when locked, live TextKit 2 NSTextView when unlocked)
            if locked {
                ScrollView {
                    Group {
                        if payload.markdown.isEmpty {
                            Text("Locked empty scratchpad")
                                .font(.system(size: 12.5))
                                .foregroundStyle(foregroundColor.opacity(0.55))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            BlockMarkdownView(markdown: payload.markdown, foregroundColor: foregroundColor, fontSize: 12.5)
                        }
                    }
                    .padding(8)
                }
            } else {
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
                    foregroundColor: NSColor(foregroundColor),
                    fontSize: 12.5,
                    onFocusChanged: { focused in isFocused = focused },
                    onCommandKLink: { selText, range, tv in
                        activeTextView = tv
                        linkPopoverState = (range, selText, "https://")
                    },
                    onTextViewReady: { tv in
                        DispatchQueue.main.async { activeTextView = tv }
                    }
                )
            }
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

    private func clearWithUndo() {
        let prev = payload.markdown
        guard !prev.isEmpty else { return }
        // Record pre-clear Version History snapshot before clearing
        _ = store.saveNamedVersion(for: card.id, label: "Before Clear")
        pendingUndoClearedMarkdown = prev
        var next = payload
        next.markdown = ""
        store.updateCardTypePayload(cardId: card.id, typePayload: .scratchpad(next))
        undoClearTask?.cancel()
        undoClearTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            pendingUndoClearedMarkdown = nil
        }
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

    private func restoreClearedMarkdown() {
        guard let prev = pendingUndoClearedMarkdown else { return }
        undoClearTask?.cancel()
        pendingUndoClearedMarkdown = nil
        var next = payload
        next.markdown = prev
        store.updateCardTypePayload(cardId: card.id, typePayload: .scratchpad(next))
    }
}

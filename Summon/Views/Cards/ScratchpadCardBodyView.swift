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

/// On-canvas & Editor Rich-Markdown Scratchpad Card surface (`EXP03`) with contextual toolbar,
/// 1-click Read-Only Cheat Sheet Lock (`🔒`), `⌘K` link popover, and `5 s` Undo Clear.
struct ScratchpadCardBodyView: View {
    let card: Card
    let store: CanvasStore
    let foregroundColor: Color
    let showPermanentToolbar: Bool

    @State private var isFocused: Bool = false
    @State private var activeTextView: MarkdownNSTextView? = nil
    @State private var pendingUndoClearedMarkdown: String? = nil
    @State private var undoClearTask: Task<Void, Never>? = nil
    @State private var linkPopoverState: (range: NSRange, label: String, url: String)? = nil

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
                        .foregroundStyle(locked ? Color.accentColor : foregroundColor.opacity(0.7))
                }
                .buttonStyle(.plain)
                .help(locked ? "Locked (Read-Only Cheat Sheet) — click to unlock" : "Lock as Read-Only Cheat Sheet")

                Button {
                    _ = store.clipboard.publishPlainText(payload.markdown)
                    store.showToast("Copied “\(card.title)”")
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10.5))
                        .foregroundStyle(foregroundColor.opacity(0.75))
                }
                .buttonStyle(.plain)
                .help("Copy Markdown")

                if !locked && !payload.markdown.isEmpty {
                    Button {
                        clearWithUndo()
                    } label: {
                        Image(systemName: "delete.left")
                            .font(.system(size: 10.5))
                            .foregroundStyle(foregroundColor.opacity(0.68))
                    }
                    .buttonStyle(.plain)
                    .help("Clear scratchpad (5s undo)")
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
                .background(Color.accentColor.opacity(0.14))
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
                    Button("Insert") {
                        let label = linkState.label.isEmpty ? linkState.url : linkState.label
                        activeTextView?.insertText("[\(label)](\(linkState.url))", replacementRange: linkState.range)
                        linkPopoverState = nil
                    }
                    .controlSize(.small)
                    Button("Cancel") { linkPopoverState = nil }
                        .controlSize(.small)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(foregroundColor.opacity(0.07))
            }

            // Rich Markdown Body (Read-only rendered Markdown when locked, live TextKit 2 NSTextView when unlocked)
            if locked {
                ScrollView {
                    let rendered = (try? AttributedString(markdown: payload.markdown, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
                    Group {
                        if let rendered, !payload.markdown.isEmpty {
                            Text(rendered)
                        } else {
                            Text(payload.markdown.isEmpty ? "Locked empty scratchpad" : payload.markdown)
                                .foregroundStyle(foregroundColor.opacity(0.55))
                        }
                    }
                    .font(.system(size: 12.5))
                    .foregroundStyle(foregroundColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .textSelection(.enabled)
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

    private func restoreClearedMarkdown() {
        guard let prev = pendingUndoClearedMarkdown else { return }
        undoClearTask?.cancel()
        pendingUndoClearedMarkdown = nil
        var next = payload
        next.markdown = prev
        store.updateCardTypePayload(cardId: card.id, typePayload: .scratchpad(next))
    }
}

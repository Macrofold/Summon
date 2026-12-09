import SwiftUI
import AppKit
@preconcurrency import WebKit

/// Snapshot of active formatting styles at the current TipTap selection/caret,
/// driving live highlighted states in Summon's contextual formatting toolbar.
struct ScratchpadActiveFormatting: Equatable, Sendable {
    var h1 = false
    var h2 = false
    var h3 = false
    var bold = false
    var italic = false
    var underline = false
    var strike = false
    var code = false
    var bulletList = false
    var orderedList = false
    var taskList = false
    var blockquote = false
    var codeBlock = false
    var link = false
    var inTable = false

    init() {}

    init(from dict: [String: Any]) {
        h1 = dict["h1"] as? Bool ?? false
        h2 = dict["h2"] as? Bool ?? false
        h3 = dict["h3"] as? Bool ?? false
        bold = dict["bold"] as? Bool ?? false
        italic = dict["italic"] as? Bool ?? false
        underline = dict["underline"] as? Bool ?? false
        strike = dict["strike"] as? Bool ?? false
        code = dict["code"] as? Bool ?? false
        bulletList = dict["bulletList"] as? Bool ?? false
        orderedList = dict["orderedList"] as? Bool ?? false
        taskList = dict["taskList"] as? Bool ?? false
        blockquote = dict["blockquote"] as? Bool ?? false
        codeBlock = dict["codeBlock"] as? Bool ?? false
        link = dict["link"] as? Bool ?? false
        inTable = dict["inTable"] as? Bool ?? false
    }
}

/// Shared offline bundle cache for all macOS Scratchpad TipTap editors.
/// Avoids repeated disk reads across multiple mounted Scratchpad cards.
@MainActor
private enum ScratchpadRichWebViewPool {
    static let messageHandlerName = "summonScratchpad"

    static let cachedHTML: String = {
        if let url = Bundle.main.url(forResource: "scratchpad-editor", withExtension: "html"),
           let html = try? String(contentsOf: url, encoding: .utf8) {
            return html
        }
        return """
        <!doctype html><html><body style="font-family:-apple-system,sans-serif;padding:10px;opacity:0.7;">
        Scratchpad editor bundle unavailable. Switch to Raw Markdown (M↓) to edit.
        </body></html>
        """
    }()
}

/// Weak proxy breaking `WKUserContentController`'s strong retain on its message handler.
private final class WeakScratchpadMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?

    init(target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

/// Command bridge allowing SwiftUI toolbars and popovers to drive the mounted TipTap instance.
@MainActor
final class ScratchpadWebEditorController {
    fileprivate weak var webView: ScratchpadRichWebView?
    fileprivate var isEditorReady: Bool = false

    func runCommand(_ command: String) {
        guard let json = Self.jsonLiteral(command) else { return }
        if let webView {
            webView.window?.makeFirstResponder(webView)
            webView.evaluateJavaScript("window.summonScratchpad?.runCommand(\(json));", completionHandler: nil)
        }
    }

    func applyLink(url: String, fallbackLabel: String? = nil) {
        guard let urlJson = Self.jsonLiteral(url) else { return }
        let labelJson = fallbackLabel.flatMap(Self.jsonLiteral) ?? "undefined"
        if let webView {
            webView.window?.makeFirstResponder(webView)
            webView.evaluateJavaScript("window.summonScratchpad?.applyLink(\(urlJson), \(labelJson));", completionHandler: nil)
        }
    }

    func requestLinkSelection(completion: @escaping @MainActor (_ selectedText: String, _ existingHref: String) -> Void) {
        webView?.evaluateJavaScript("window.summonScratchpad?.getSelectionForLink();") { result, _ in
            let dict = result as? [String: Any]
            let text = dict?["text"] as? String ?? ""
            let href = dict?["href"] as? String ?? ""
            Task { @MainActor in
                completion(text, href)
            }
        }
    }

    /// Synchronously flushes any pending JS debounce inside TipTap and returns the authoritative Markdown string.
    func flushAndGetMarkdown(fallback: String, completion: @escaping @MainActor (String) -> Void) {
        guard let webView, isEditorReady else {
            completion(fallback)
            return
        }
        webView.evaluateJavaScript("window.summonScratchpad?.flushNow();") { result, _ in
            let md = (result as? String) ?? fallback
            Task { @MainActor in
                completion(md)
            }
        }
    }

    func pastePlainText(_ text: String) {
        guard !text.isEmpty, let json = Self.jsonLiteral(text) else { return }
        webView?.evaluateJavaScript("window.summonScratchpad?.pastePlainText(\(json));", completionHandler: nil)
    }

    func focusEnd() {
        webView?.window?.makeFirstResponder(webView)
        webView?.evaluateJavaScript("window.summonScratchpad?.focusEnd();", completionHandler: nil)
    }

    func blur() {
        webView?.evaluateJavaScript("window.summonScratchpad?.blur();", completionHandler: nil)
    }

    static func jsonLiteral(_ value: Any) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed]),
              var str = String(data: data, encoding: .utf8) else {
            return nil
        }
        // Escape Unicode line/paragraph separators that are valid JSON but invalid in JS string literals
        str = str.replacingOccurrences(of: "\u{2028}", with: "\\u2028")
        str = str.replacingOccurrences(of: "\u{2029}", with: "\\u2029")
        return str
    }
}

/// Public-API `WKWebView` subclass tailored for Summon's non-activating HUD panel and Pinned cards:
/// - Single-click immediately activates the card and places the caret (zero double-click)
/// - Routes standard macOS Command editing & rich-formatting shortcuts cleanly without a menu bar
/// - Exposes an explicit check for innermost-first `Escape` handling in `OverlayWindowController`
final class ScratchpadRichWebView: WKWebView {
    var onInteractionStart: (() -> Void)?
    var onCommandKShortcut: (() -> Void)?
    var onRunFormatCommand: ((String) -> Void)?
    var onPastePlainTextShortcut: ((String) -> Void)?
    var isNoteLocked: Bool = false

    /// Returns `true` when `responder` is a `ScratchpadRichWebView` or one of its internal WebKit child views.
    static func isFirstResponderInsideScratchpadWebView(_ responder: NSResponder?) -> Bool {
        if responder is ScratchpadRichWebView { return true }
        guard let view = responder as? NSView else { return false }
        var cursor: NSView? = view
        while let current = cursor {
            if current is ScratchpadRichWebView { return true }
            cursor = current.superview
        }
        return false
    }

    override func mouseDown(with event: NSEvent) {
        onInteractionStart?()
        super.mouseDown(with: event)
    }

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        // Strip WebKit browser navigation items (`Reload` would blank a loadHTMLString editor to about:blank).
        let blockedIdentifiers: Set<String> = [
            "WKMenuItemIdentifierReload",
            "WKMenuItemIdentifierGoBack",
            "WKMenuItemIdentifierGoForward",
            "WKMenuItemIdentifierOpenLinkInNewWindow",
            "WKMenuItemIdentifierDownloadLinkedFile",
            "WKMenuItemIdentifierInspectElement",
        ]
        menu.items.removeAll { item in
            if let rawId = item.identifier?.rawValue, blockedIdentifiers.contains(rawId) {
                return true
            }
            return item.title == "Reload" || item.title == "Inspect Element"
        }
        // Collapse leading, trailing, or consecutive separators left behind after stripping items
        while let first = menu.items.first, first.isSeparatorItem { menu.removeItem(first) }
        while let last = menu.items.last, last.isSeparatorItem { menu.removeItem(last) }
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        // Reject file-URL drops so WebKit never shows a misleading drop cursor or attempts file navigation
        if sender.draggingPasteboard.types?.contains(.fileURL) == true {
            return []
        }
        return super.draggingEntered(sender)
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        if sender.draggingPasteboard.types?.contains(.fileURL) == true {
            return false
        }
        return super.performDragOperation(sender)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard Self.isFirstResponderInsideScratchpadWebView(window?.firstResponder) else {
            return super.performKeyEquivalent(with: event)
        }
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""

        // Standard clipboard & selection shortcuts work reliably even inside `.nonactivatingPanel`
        if mods == [.command] {
            switch key {
            case "c":
                return NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: self)
            case "a":
                return NSApp.sendAction(#selector(NSResponder.selectAll(_:)), to: nil, from: self)
            case "x":
                guard !isNoteLocked else { return true }
                return NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: self)
            case "v":
                guard !isNoteLocked else { return true }
                return NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: self)
            case "z":
                guard !isNoteLocked else { return true }
                onRunFormatCommand?("undo")
                return true
            case "b":
                guard !isNoteLocked else { return true }
                onRunFormatCommand?("bold")
                return true
            case "i":
                guard !isNoteLocked else { return true }
                onRunFormatCommand?("italic")
                return true
            case "u":
                guard !isNoteLocked else { return true }
                onRunFormatCommand?("underline")
                return true
            case "e":
                guard !isNoteLocked else { return true }
                onRunFormatCommand?("code")
                return true
            case "k":
                guard !isNoteLocked else { return true }
                onCommandKShortcut?()
                return true
            default:
                break
            }
        }

        if mods == [.command, .shift] {
            switch key {
            case "z":
                guard !isNoteLocked else { return true }
                onRunFormatCommand?("redo")
                return true
            case "x":
                guard !isNoteLocked else { return true }
                onRunFormatCommand?("strike")
                return true
            case "7":
                guard !isNoteLocked else { return true }
                onRunFormatCommand?("orderedList")
                return true
            case "8":
                guard !isNoteLocked else { return true }
                onRunFormatCommand?("bulletList")
                return true
            case "9":
                guard !isNoteLocked else { return true }
                onRunFormatCommand?("taskList")
                return true
            case "d":
                guard !isNoteLocked else { return true }
                onRunFormatCommand?("timestamp")
                return true
            case "v":
                guard !isNoteLocked else { return true }
                if let plain = NSPasteboard.general.string(forType: .string) {
                    onPastePlainTextShortcut?(plain)
                }
                return true
            default:
                break
            }
        }

        if mods == [.command, .option, .shift] && key == "v" {
            guard !isNoteLocked else { return true }
            if let plain = NSPasteboard.general.string(forType: .string) {
                onPastePlainTextShortcut?(plain)
            }
            return true
        }

        return super.performKeyEquivalent(with: event)
    }
}

/// SwiftUI wrapper hosting Summon's offline Notion-like TipTap rich editor (`scratchpad-editor.html`).
/// Uses 100% public WebKit APIs (`underPageBackgroundColor` matched to card color — zero private KVC)
/// so both Mac App Store (`Summon`) and Direct (`SummonDirect`) editions stay sandbox-clean.
struct ScratchpadRichWebViewRepresentable: NSViewRepresentable {
    let markdown: String
    let isLocked: Bool
    /// When `true` (Raw Markdown mode active), keeps the `WKWebView` warm underneath without re-parsing on every raw keystroke.
    let isSuspended: Bool
    let backgroundHex: String
    let foregroundHex: String
    let accentHex: String
    let accentTextHex: String
    let isDark: Bool
    let fontSize: CGFloat
    let autoFocusOnMount: Bool
    let controller: ScratchpadWebEditorController
    let onMarkdownChanged: (String) -> Void
    let onFocusChanged: (Bool) -> Void
    let onActiveFormattingChanged: (ScratchpadActiveFormatting) -> Void
    let onOpenLinkPopover: (_ selectedText: String, _ existingHref: String) -> Void
    let onCopyCodeBlock: (String) -> Void
    let onInteractionStart: () -> Void
    let onEscapeReleaseFocus: () -> Void
    var onPainted: () -> Void = {}
    var onAutoFocusApplied: () -> Void = {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    private func makeInitialHydrationScript() -> WKUserScript? {
        let payload: [String: Any] = [
            "markdown": markdown,
            "isLocked": isLocked,
            "bgHex": backgroundHex,
            "fgHex": foregroundHex,
            "accentHex": accentHex,
            "accentTextHex": accentTextHex,
            "isDark": isDark,
            "fontSize": fontSize,
            "autoFocus": autoFocusOnMount,
        ]
        guard let json = ScratchpadWebEditorController.jsonLiteral(payload) else { return nil }
        let safeBg = ScratchpadWebEditorController.jsonLiteral(backgroundHex) ?? "\"transparent\""
        let safeFg = ScratchpadWebEditorController.jsonLiteral(foregroundHex) ?? "\"inherit\""
        let source = """
        window.__summonScratchpadInitial = \(json);
        (function() {
          try {
            var s = document.createElement('style');
            s.textContent = 'html,body{background:' + \(safeBg) + ' !important;color:' + \(safeFg) + ' !important;}';
            (document.head || document.documentElement).appendChild(s);
          } catch (e) {}
        })();
        """
        return WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
    }

    func makeNSView(context: Context) -> ScratchpadRichWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let weakHandler = WeakScratchpadMessageHandler(target: context.coordinator)
        config.userContentController.add(weakHandler, name: ScratchpadRichWebViewPool.messageHandlerName)
        if let initScript = makeInitialHydrationScript() {
            config.userContentController.addUserScript(initScript)
            context.coordinator.recordInitialPushedSignature(from: self)
        }

        let webView = ScratchpadRichWebView(frame: NSRect(x: 0, y: 0, width: 280, height: 180), configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsMagnification = false
        webView.underPageBackgroundColor = NSColor(ColorPalette.color(fromHex: backgroundHex))
        webView.isNoteLocked = isLocked
        webView.alphaValue = 0

        webView.onInteractionStart = { [weak coord = context.coordinator] in
            coord?.parent.onInteractionStart()
        }
        webView.onRunFormatCommand = { [weak coord = context.coordinator] cmd in
            coord?.parent.controller.runCommand(cmd)
        }
        webView.onCommandKShortcut = { [weak coord = context.coordinator] in
            guard let coord else { return }
            coord.parent.controller.requestLinkSelection { text, href in
                coord.parent.onOpenLinkPopover(text, href)
            }
        }
        webView.onPastePlainTextShortcut = { [weak coord = context.coordinator] plain in
            coord?.parent.controller.pastePlainText(plain)
        }

        context.coordinator.webView = webView
        controller.webView = webView
        webView.loadHTMLString(ScratchpadRichWebViewPool.cachedHTML, baseURL: nil)
        return webView
    }

    func updateNSView(_ webView: ScratchpadRichWebView, context: Context) {
        context.coordinator.parent = self
        controller.webView = webView
        webView.isNoteLocked = isLocked
        if context.coordinator.lastBackgroundHex != backgroundHex {
            context.coordinator.lastBackgroundHex = backgroundHex
            webView.underPageBackgroundColor = NSColor(ColorPalette.color(fromHex: backgroundHex))
        }
        if context.coordinator.isReady && !isSuspended {
            context.coordinator.pushStateToJS(autoFocus: false)
        }
    }

    static func dismantleNSView(_ webView: ScratchpadRichWebView, coordinator: Coordinator) {
        coordinator.revealFallbackTask?.cancel()
        coordinator.revealFallbackTask = nil
        webView.navigationDelegate = nil
        webView.onInteractionStart = nil
        webView.onRunFormatCommand = nil
        webView.onCommandKShortcut = nil
        webView.onPastePlainTextShortcut = nil
        if coordinator.parent.controller.webView === webView {
            coordinator.parent.controller.webView = nil
            coordinator.parent.controller.isEditorReady = false
        }

        let tearDown: @MainActor () -> Void = {
            webView.stopLoading()
            webView.configuration.userContentController.removeScriptMessageHandler(
                forName: ScratchpadRichWebViewPool.messageHandlerName
            )
        }

        if coordinator.isReady && !coordinator.parent.isLocked {
            let onChanged = coordinator.parent.onMarkdownChanged
            let fallback = coordinator.parent.markdown
            webView.evaluateJavaScript("window.summonScratchpad?.flushNow();") { result, _ in
                Task { @MainActor in
                    if let md = result as? String, md != fallback {
                        onChanged(md)
                    }
                    tearDown()
                }
            }
        } else {
            tearDown()
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var parent: ScratchpadRichWebViewRepresentable
        weak var webView: ScratchpadRichWebView?
        var isReady: Bool = false
        var hasPainted: Bool = false
        var lastBackgroundHex: String
        var revealFallbackTask: Task<Void, Never>?
        private var lastPushedSignature: StateSignature?

        private struct StateSignature: Equatable {
            let markdown: String
            let isLocked: Bool
            let backgroundHex: String
            let foregroundHex: String
            let accentHex: String
            let accentTextHex: String
            let isDark: Bool
            let fontSize: CGFloat
        }

        init(parent: ScratchpadRichWebViewRepresentable) {
            self.parent = parent
            self.lastBackgroundHex = parent.backgroundHex
        }

        func recordInitialPushedSignature(from rep: ScratchpadRichWebViewRepresentable) {
            lastPushedSignature = StateSignature(
                markdown: rep.markdown,
                isLocked: rep.isLocked,
                backgroundHex: rep.backgroundHex,
                foregroundHex: rep.foregroundHex,
                accentHex: rep.accentHex,
                accentTextHex: rep.accentTextHex,
                isDark: rep.isDark,
                fontSize: rep.fontSize
            )
        }

        private func revealWebViewIfNeeded() {
            revealFallbackTask?.cancel()
            revealFallbackTask = nil
            guard !hasPainted else { return }
            hasPainted = true
            if let webView {
                webView.alphaValue = 1
                if parent.autoFocusOnMount && !parent.isLocked {
                    webView.window?.makeFirstResponder(webView)
                    parent.onAutoFocusApplied()
                }
            }
            parent.onPainted()
        }

        func pushStateToJS(autoFocus: Bool) {
            guard isReady, let webView else { return }
            let sig = StateSignature(
                markdown: parent.markdown,
                isLocked: parent.isLocked,
                backgroundHex: parent.backgroundHex,
                foregroundHex: parent.foregroundHex,
                accentHex: parent.accentHex,
                accentTextHex: parent.accentTextHex,
                isDark: parent.isDark,
                fontSize: parent.fontSize
            )
            if !autoFocus && sig == lastPushedSignature {
                return
            }
            lastPushedSignature = sig
            let payload: [String: Any] = [
                "markdown": parent.markdown,
                "isLocked": parent.isLocked,
                "bgHex": parent.backgroundHex,
                "fgHex": parent.foregroundHex,
                "accentHex": parent.accentHex,
                "accentTextHex": parent.accentTextHex,
                "isDark": parent.isDark,
                "fontSize": parent.fontSize,
                "autoFocus": autoFocus,
            ]
            guard let json = ScratchpadWebEditorController.jsonLiteral(payload) else { return }
            webView.evaluateJavaScript("window.summonScratchpad?.initOrUpdate(\(json));", completionHandler: nil)
        }

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard let dict = message.body as? [String: Any],
                  let type = dict["type"] as? String else { return }
            handleMessage(type: type, dict: dict)
        }

        private func handleMessage(type: String, dict: [String: Any]) {
            switch type {
            case "ready":
                isReady = true
                parent.controller.isEditorReady = true
                // Push any state diff that occurred while WebKit was loading, or force autofocus if requested.
                pushStateToJS(autoFocus: parent.autoFocusOnMount)
                // Wait for the double-rAF `painted` callback so TipTap's styled DOM is composited before revealing.
                // Safety fallback ensures the editor is never stuck hidden if a custom bundle omits `painted`.
                if !hasPainted && revealFallbackTask == nil {
                    revealFallbackTask = Task { @MainActor [weak self] in
                        try? await Task.sleep(nanoseconds: 250_000_000)
                        guard !Task.isCancelled else { return }
                        self?.revealWebViewIfNeeded()
                    }
                }

            case "painted":
                revealWebViewIfNeeded()

            case "change":
                guard let md = dict["markdown"] as? String else { return }
                // Update lastPushedSignature markdown so our own edit doesn't bounce back as an external update
                lastPushedSignature = StateSignature(
                    markdown: md,
                    isLocked: parent.isLocked,
                    backgroundHex: parent.backgroundHex,
                    foregroundHex: parent.foregroundHex,
                    accentHex: parent.accentHex,
                    accentTextHex: parent.accentTextHex,
                    isDark: parent.isDark,
                    fontSize: parent.fontSize
                )
                parent.onMarkdownChanged(md)

            case "focus":
                let focused = dict["focused"] as? Bool ?? false
                parent.onFocusChanged(focused)

            case "selection":
                if let activeDict = dict["active"] as? [String: Any] {
                    parent.onActiveFormattingChanged(ScratchpadActiveFormatting(from: activeDict))
                }

            case "openLinkPopover":
                let selectedText = dict["selectedText"] as? String ?? ""
                let existingHref = dict["existingHref"] as? String ?? ""
                parent.onOpenLinkPopover(selectedText, existingHref)

            case "openExternalLink":
                if let href = dict["href"] as? String,
                   let url = URL(string: href),
                   let scheme = url.scheme?.lowercased(),
                   (scheme == "http" || scheme == "https" || scheme == "mailto") {
                    NSWorkspace.shared.open(url)
                }

            case "copy":
                if let text = dict["text"] as? String {
                    parent.onCopyCodeBlock(text)
                }

            case "escape":
                if let panel = webView?.window as? OverlayPanel {
                    panel.resetFocusToCanvasSink()
                } else if let window = webView?.window {
                    window.makeFirstResponder(nil)
                }
                parent.onEscapeReleaseFocus()

            default:
                break
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            let url = navigationAction.request.url
            let navType = navigationAction.navigationType
            // Allow only initial local HTML document load (`about:blank`)
            if navType == .other, (url == nil || url?.absoluteString == "about:blank") {
                decisionHandler(.allow)
                return
            }
            if let url,
               let scheme = url.scheme?.lowercased(),
               (scheme == "http" || scheme == "https" || scheme == "mailto") {
                NSWorkspace.shared.open(url)
            }
            decisionHandler(.cancel)
        }
    }
}

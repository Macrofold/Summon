import SwiftUI
import AppKit
import ImageIO
import UniformTypeIdentifiers

// MARK: - Lightweight Chat Content & Entity Parser (Pure & Unit-Testable)

public struct AIChatExtractedLink: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { urlString }
    public let label: String
    public let urlString: String

    public init(label: String, urlString: String) {
        self.label = label
        self.urlString = urlString
    }
}

public struct AIChatExtractedFile: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { "\(resolvedPath):\(lineNumber ?? 0)" }
    public let displayName: String
    public let rawPath: String
    public let resolvedPath: String
    public let lineNumber: Int?
    public let isImage: Bool

    public init(
        displayName: String,
        rawPath: String,
        resolvedPath: String,
        lineNumber: Int? = nil,
        isImage: Bool = false
    ) {
        self.displayName = displayName
        self.rawPath = rawPath
        self.resolvedPath = resolvedPath
        self.lineNumber = lineNumber
        self.isImage = isImage
    }
}

public struct AIChatExtractedImage: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { target }
    public let altText: String
    public let target: String
    public let isRemoteURL: Bool

    public init(altText: String, target: String, isRemoteURL: Bool) {
        self.altText = altText
        self.target = target
        self.isRemoteURL = isRemoteURL
    }
}

public enum AIChatMarkdownBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case codeBlock(language: String, code: String)
    case blockquote(text: String)
    case horizontalRule
    case image(AIChatExtractedImage)
    case table(headers: [String], rows: [[String]])
    case bulletList(items: [String])
    case orderedList(items: [(number: Int, text: String)])
    case taskList(items: [(checked: Bool, text: String)])
    case paragraph(text: String)

    public static func == (lhs: AIChatMarkdownBlock, rhs: AIChatMarkdownBlock) -> Bool {
        switch (lhs, rhs) {
        case (.heading(let a, let b), .heading(let c, let d)): return a == c && b == d
        case (.codeBlock(let a, let b), .codeBlock(let c, let d)): return a == c && b == d
        case (.blockquote(let a), .blockquote(let b)): return a == b
        case (.horizontalRule, .horizontalRule): return true
        case (.image(let a), .image(let b)): return a == b
        case (.table(let a, let b), .table(let c, let d)): return a == c && b == d
        case (.bulletList(let a), .bulletList(let b)): return a == b
        case (.orderedList(let a), .orderedList(let b)):
            return a.count == b.count && zip(a, b).allSatisfy { $0.number == $1.number && $0.text == $1.text }
        case (.taskList(let a), .taskList(let b)):
            return a.count == b.count && zip(a, b).allSatisfy { $0.checked == $1.checked && $0.text == $1.text }
        case (.paragraph(let a), .paragraph(let b)): return a == b
        default: return false
        }
    }
}

public struct AIParsedChatMessageContent: Sendable {
    public let blocks: [AIChatMarkdownBlock]
    public let links: [AIChatExtractedLink]
    public let files: [AIChatExtractedFile]
    public let inlineImages: [AIChatExtractedImage]
}

/// Pure, fast parser extracting structured Markdown blocks, hyperlinks, file references, and inline images
/// from AI chat turns without touching a WebView or main-thread disk I/O.
public enum AIMessageContentParser {
    public static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "webp", "gif", "heic", "tiff", "bmp"]
    private static let knownCodeOrDocExtensions: Set<String> = [
        "swift", "ts", "tsx", "js", "jsx", "mjs", "cjs", "py", "rs", "go", "java", "kt", "c", "cc", "cpp", "h", "hpp",
        "m", "mm", "rb", "php", "sh", "zsh", "bash", "json", "yml", "yaml", "toml", "xml", "html", "css", "scss",
        "md", "txt", "sql", "csv", "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "zip", "tar", "gz", "log",
        "env", "plist", "entitlements", "pbxproj", "xcodeproj", "png", "jpg", "jpeg", "webp", "gif", "heic", "svg"
    ]

    public static func parse(
        markdown: String,
        attachedFilePaths: [String] = [],
        toolCalls: [AIToolTraceItem] = [],
        workingDirectory: String = "",
        includeBlocks: Bool = true
    ) -> AIParsedChatMessageContent {
        let blocks = includeBlocks ? parseBlocks(markdown, workingDirectory: workingDirectory) : []
        let links = extractLinks(from: markdown)
        let inlineImages = extractInlineImages(from: blocks, attachedFilePaths: attachedFilePaths, workingDirectory: workingDirectory)
        let files = extractFiles(
            from: markdown,
            attachedFilePaths: attachedFilePaths,
            toolCalls: toolCalls,
            workingDirectory: workingDirectory
        )
        return AIParsedChatMessageContent(blocks: blocks, links: links, files: files, inlineImages: inlineImages)
    }

    public static func resolveFilePath(_ raw: String, workingDirectory: String) -> String {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("file://"), let url = URL(string: cleaned), url.isFileURL {
            return url.path
        }
        if cleaned.hasPrefix("~") {
            return (cleaned as NSString).expandingTildeInPath
        }
        if cleaned.hasPrefix("/") {
            return cleaned
        }
        if !workingDirectory.isEmpty {
            let base = (workingDirectory as NSString).expandingTildeInPath
            return (base as NSString).appendingPathComponent(cleaned)
        }
        return cleaned
    }

    public static func isImagePath(_ path: String) -> Bool {
        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
        return imageExtensions.contains(ext)
    }

    // MARK: - Block Parser

    public static func parseBlocks(_ raw: String, workingDirectory: String = "") -> [AIChatMarkdownBlock] {
        guard !raw.isEmpty else { return [] }
        let lines = raw.components(separatedBy: .newlines)
        var blocks: [AIChatMarkdownBlock] = []
        var i = 0

        func splitTableRow(_ line: String) -> [String] {
            var t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("|") { t.removeFirst() }
            if t.hasSuffix("|") { t.removeLast() }
            return t.split(separator: "|", omittingEmptySubsequences: false)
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

        func parseOrdered(_ trimmed: String) -> (Int, String)? {
            let digits = trimmed.prefix(while: \.isNumber)
            guard !digits.isEmpty, let num = Int(digits) else { return nil }
            let rest = trimmed.dropFirst(digits.count)
            guard rest.hasPrefix(". ") else { return nil }
            return (num, String(rest.dropFirst(2)))
        }

        func parseTask(_ trimmed: String) -> (Bool, String)? {
            if trimmed.hasPrefix("- [ ] ") || trimmed.hasPrefix("* [ ] ") {
                return (false, String(trimmed.dropFirst(6)))
            }
            if trimmed.hasPrefix("- [x] ") || trimmed.hasPrefix("- [X] ") || trimmed.hasPrefix("* [x] ") || trimmed.hasPrefix("* [X] ") {
                return (true, String(trimmed.dropFirst(6)))
            }
            return nil
        }

        func parseStandaloneMarkdownImage(_ trimmed: String) -> AIChatExtractedImage? {
            guard trimmed.hasPrefix("!["), trimmed.hasSuffix(")"),
                  let mid = trimmed.range(of: "](") else { return nil }
            let alt = String(trimmed[trimmed.index(trimmed.startIndex, offsetBy: 2)..<mid.lowerBound])
            let rawTarget = String(trimmed[mid.upperBound..<trimmed.index(before: trimmed.endIndex)])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawTarget.isEmpty else { return nil }
            let lower = rawTarget.lowercased()
            if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
                return AIChatExtractedImage(altText: alt, target: rawTarget, isRemoteURL: true)
            }
            let resolved = resolveFilePath(rawTarget, workingDirectory: workingDirectory)
            return AIChatExtractedImage(altText: alt, target: resolved, isRemoteURL: false)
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

            // Horizontal rule
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                blocks.append(.horizontalRule)
                i += 1
                continue
            }

            // Standalone Markdown image
            if let img = parseStandaloneMarkdownImage(trimmed) {
                blocks.append(.image(img))
                i += 1
                continue
            }

            // Heading (# - ####)
            if trimmed.hasPrefix("#") {
                let hashes = trimmed.prefix { $0 == "#" }.count
                if hashes >= 1 && hashes <= 4 && trimmed.dropFirst(hashes).first == " " {
                    blocks.append(.heading(level: hashes, text: String(trimmed.dropFirst(hashes + 1))))
                    i += 1
                    continue
                }
            }

            // Blockquote
            if trimmed.hasPrefix("> ") || trimmed == ">" {
                var quoteLines: [String] = []
                while i < lines.count {
                    let lt = lines[i].trimmingCharacters(in: .whitespaces)
                    if lt.hasPrefix("> ") {
                        quoteLines.append(String(lt.dropFirst(2)))
                        i += 1
                    } else if lt == ">" {
                        quoteLines.append("")
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.blockquote(text: quoteLines.joined(separator: "\n")))
                continue
            }

            // Markdown table
            if trimmed.contains("|"), i + 1 < lines.count, isTableDivider(lines[i + 1]) {
                let headers = splitTableRow(trimmed)
                i += 2
                var rows: [[String]] = []
                while i < lines.count {
                    let rt = lines[i].trimmingCharacters(in: .whitespaces)
                    if rt.isEmpty || !rt.contains("|") { break }
                    rows.append(splitTableRow(rt))
                    i += 1
                }
                blocks.append(.table(headers: headers, rows: rows))
                continue
            }

            // Task checkbox list
            if parseTask(trimmed) != nil {
                var items: [(checked: Bool, text: String)] = []
                while i < lines.count {
                    let lt = lines[i].trimmingCharacters(in: .whitespaces)
                    if let parsed = parseTask(lt) {
                        items.append(parsed)
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.taskList(items: items))
                continue
            }

            // Ordered list
            if parseOrdered(trimmed) != nil {
                var items: [(number: Int, text: String)] = []
                while i < lines.count {
                    let lt = lines[i].trimmingCharacters(in: .whitespaces)
                    if let parsed = parseOrdered(lt) {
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
                    if parseTask(lt) != nil { break }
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
                if nt.isEmpty || nt.hasPrefix("```") || nt.hasPrefix("# ") || nt.hasPrefix("## ")
                    || nt.hasPrefix("### ") || nt.hasPrefix("#### ")
                    || nt.hasPrefix("- ") || nt.hasPrefix("* ") || nt.hasPrefix("> ")
                    || nt == "---" || nt == "***" || nt == "___"
                    || parseStandaloneMarkdownImage(nt) != nil
                    || parseOrdered(nt) != nil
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

    // MARK: - Pre-compiled Entity Extractor Regexes (Zero Per-Render Compilation)

    private static let markdownLinkRegex = try! NSRegularExpression(pattern: #"(?<!!)\[([^\]]+)\]\((https?://[^\s\)]+)\)"#)
    private static let bareURLRegex = try! NSRegularExpression(pattern: #"https?://[^\s\)\]\}\>\"'`]+"#)
    private static let fileLinkRegex = try! NSRegularExpression(pattern: #"file:///[^\s\)\]\>\"'`]+"#)
    private static let inlineBacktickPathRegex = try! NSRegularExpression(pattern: #"`([^`\n]{3,240})`"#)
    private static let absoluteMacPathRegex = try! NSRegularExpression(pattern: #"(?:(?<=^)|(?<=[\s(\[]))((?:/(?:Users|Applications|tmp|var|opt|Library)|~)/[^\s\)\]\}\>\"'`,;]+)"#)

    // MARK: - Entity Extractors (Hyperlinks, Local Files, Inline Images)

    public static func extractLinks(from markdown: String) -> [AIChatExtractedLink] {
        guard !markdown.isEmpty else { return [] }
        var seen = Set<String>()
        var results: [AIChatExtractedLink] = []

        // 1. Markdown links: [label](https://...) (skip image syntax ![alt](...))
        let ns = markdown as NSString
        let fullRange = NSRange(location: 0, length: ns.length)
        for m in markdownLinkRegex.matches(in: markdown, range: fullRange) where m.numberOfRanges >= 3 {
            let label = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            let url = cleanTrailingURLPunctuation(ns.substring(with: m.range(at: 2)))
            if !url.isEmpty && seen.insert(url).inserted {
                results.append(AIChatExtractedLink(label: label.isEmpty ? friendlyHostLabel(url) : label, urlString: url))
            }
        }

        // 2. Bare http(s) URLs
        for m in bareURLRegex.matches(in: markdown, range: fullRange) {
            let url = cleanTrailingURLPunctuation(ns.substring(with: m.range))
            if !url.isEmpty && seen.insert(url).inserted {
                results.append(AIChatExtractedLink(label: friendlyHostLabel(url), urlString: url))
            }
        }

        return Array(results.prefix(12))
    }

    public static func extractFiles(
        from markdown: String,
        attachedFilePaths: [String],
        toolCalls: [AIToolTraceItem],
        workingDirectory: String
    ) -> [AIChatExtractedFile] {
        var seen = Set<String>()
        var results: [AIChatExtractedFile] = []

        func addCandidate(_ rawToken: String, requireSlashOrKnownExt: Bool) {
            let trimmed = rawToken.trimmingCharacters(in: CharacterSet(charactersIn: " \t\n\r`\"'()[]{}<>.,;"))
            guard !trimmed.isEmpty,
                  !trimmed.hasPrefix("http://"),
                  !trimmed.hasPrefix("https://"),
                  !trimmed.contains("://") || trimmed.hasPrefix("file://") else { return }

            var pathPart = trimmed
            var lineNum: Int? = nil
            // Support `path/to/File.swift:42` or `path/to/File.swift#L42`
            if let hashRange = pathPart.range(of: "#L") {
                let suffix = pathPart[hashRange.upperBound...]
                let digits = suffix.prefix(while: \.isNumber)
                if let n = Int(digits) { lineNum = n }
                pathPart = String(pathPart[..<hashRange.lowerBound])
            } else if let colonIdx = pathPart.lastIndex(of: ":"), !pathPart.hasPrefix("file://") {
                let after = pathPart[pathPart.index(after: colonIdx)...]
                if !after.isEmpty, after.allSatisfy(\.isNumber), let n = Int(after) {
                    lineNum = n
                    pathPart = String(pathPart[..<colonIdx])
                }
            }

            let ext = URL(fileURLWithPath: pathPart).pathExtension.lowercased()
            let hasPathSeparator = pathPart.contains("/")
            if requireSlashOrKnownExt {
                let looksLikePath = pathPart.hasPrefix("/") || pathPart.hasPrefix("~/") || pathPart.hasPrefix("file://")
                    || (hasPathSeparator && knownCodeOrDocExtensions.contains(ext))
                guard looksLikePath else { return }
            }

            let resolved = resolveFilePath(pathPart, workingDirectory: workingDirectory)
            guard !resolved.isEmpty, resolved != "/" else { return }
            let dedupKey = "\(resolved):\(lineNum ?? 0)"
            guard seen.insert(dedupKey).inserted else { return }

            let baseName = URL(fileURLWithPath: resolved).lastPathComponent
            let display = lineNum.map { "\(baseName):\($0)" } ?? baseName
            results.append(AIChatExtractedFile(
                displayName: display.isEmpty ? resolved : display,
                rawPath: pathPart,
                resolvedPath: resolved,
                lineNumber: lineNum,
                isImage: isImagePath(resolved)
            ))
        }

        // 1. Explicit user-attached files
        for path in attachedFilePaths {
            addCandidate(path, requireSlashOrKnownExt: false)
        }

        // 2. File paths from tool calls (Read, Edit, Write, File Edit)
        for tool in toolCalls {
            let lowerName = tool.name.lowercased()
            if lowerName.contains("read") || lowerName.contains("edit") || lowerName.contains("write") || lowerName.contains("file") {
                addCandidate(tool.summary, requireSlashOrKnownExt: true)
            }
        }

        let ns = markdown as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        // 3. Markdown `file://` links: [label](file:///...)
        for m in fileLinkRegex.matches(in: markdown, range: fullRange) {
            addCandidate(ns.substring(with: m.range), requireSlashOrKnownExt: false)
        }

        // 4. Inline backtick file paths (`Summon/Views/OverlayRootView.swift:42` or `/Users/.../file.png`)
        for m in inlineBacktickPathRegex.matches(in: markdown, range: fullRange) where m.numberOfRanges >= 2 {
            let token = ns.substring(with: m.range(at: 1))
            if !token.contains(" ") {
                addCandidate(token, requireSlashOrKnownExt: true)
            }
        }

        // 5. Explicit absolute macOS paths in prose (/Users/..., /Applications/..., /tmp/..., ~/...)
        for m in absoluteMacPathRegex.matches(in: markdown, range: fullRange) where m.numberOfRanges >= 2 {
            addCandidate(ns.substring(with: m.range(at: 1)), requireSlashOrKnownExt: false)
        }

        return Array(results.prefix(16))
    }

    private static func extractInlineImages(
        from blocks: [AIChatMarkdownBlock],
        attachedFilePaths: [String],
        workingDirectory: String
    ) -> [AIChatExtractedImage] {
        var seen = Set<String>()
        var images: [AIChatExtractedImage] = []
        for b in blocks {
            if case .image(let img) = b, seen.insert(img.target).inserted {
                images.append(img)
            }
        }
        for path in attachedFilePaths {
            let resolved = resolveFilePath(path, workingDirectory: workingDirectory)
            if isImagePath(resolved), seen.insert(resolved).inserted {
                let name = URL(fileURLWithPath: resolved).lastPathComponent
                images.append(AIChatExtractedImage(altText: name, target: resolved, isRemoteURL: false))
            }
        }
        return Array(images.prefix(8))
    }

    private static func cleanTrailingURLPunctuation(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = s.last, ".,;:!?".contains(last) {
            s.removeLast()
        }
        return s
    }

    private static func friendlyHostLabel(_ urlString: String) -> String {
        guard let url = URL(string: urlString), let host = url.host else { return urlString }
        let cleanHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let path = url.path
        if path.isEmpty || path == "/" {
            return cleanHost
        }
        let shortPath = path.count > 26 ? String(path.prefix(24)) + "…" : path
        return "\(cleanHost)\(shortPath)"
    }
}

// MARK: - Off-Main-Actor Chat Image Thumbnail Loader (Never Blocks @MainActor!)

private final class AIChatImageThumbnailCache: @unchecked Sendable {
    static let shared = AIChatImageThumbnailCache()
    private let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 48
        c.totalCostLimit = 24 * 1024 * 1024
        return c
    }()
    private let queue = DispatchQueue(label: "com.summon.aichat.image-loader", qos: .userInitiated, attributes: .concurrent)

    func cachedImage(for target: String) -> NSImage? {
        cache.object(forKey: target as NSString)
    }

    func loadThumbnailAsync(target: String, isRemoteURL: Bool, maxPixelSize: Int = 560, completion: @escaping @MainActor (NSImage?) -> Void) {
        if let hit = cache.object(forKey: target as NSString) {
            Task { @MainActor in completion(hit) }
            return
        }
        if isRemoteURL {
            guard let url = URL(string: target), let scheme = url.scheme?.lowercased(),
                  scheme == "https" || scheme == "http" else {
                Task { @MainActor in completion(nil) }
                return
            }
            Task.detached(priority: .userInitiated) { [weak self] in
                var req = URLRequest(url: url)
                req.timeoutInterval = 8
                guard let (data, resp) = try? await URLSession.shared.data(for: req),
                      let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                      data.count <= 10 * 1024 * 1024,
                      let img = Self.decodeSafeThumbnail(data: data, maxPixelSize: maxPixelSize) else {
                    await MainActor.run { completion(nil) }
                    return
                }
                self?.cache.setObject(img, forKey: target as NSString)
                await MainActor.run { completion(img) }
            }
            return
        }

        queue.async { [weak self] in
            let url = URL(fileURLWithPath: target)
            guard let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
                  data.count <= 25 * 1024 * 1024,
                  let img = Self.decodeSafeThumbnail(data: data, maxPixelSize: maxPixelSize) else {
                Task { @MainActor in completion(nil) }
                return
            }
            self?.cache.setObject(img, forKey: target as NSString)
            Task { @MainActor in completion(img) }
        }
    }

    private static func decodeSafeThumbnail(data: Data, maxPixelSize: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [
            kCGImageSourceShouldCache: false,
            kCGImageSourceShouldAllowFloat: false
        ] as CFDictionary) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}

// MARK: - Rich, Lightweight Native Chat Message Row (Claude Code / Codex Parity)

struct AIChatMessageRowView: View {
    let message: AITaskMessage
    let providerId: String
    let providerDisplayName: String
    let workingDirectory: String
    let isLatestMessage: Bool
    let runStatus: AITaskExecutionStatus
    let statusSubtitle: String
    let onCopyText: (String, String) -> Void
    var onPasteIntoApp: ((String) -> Void)? = nil
    var onSaveAsSnippet: ((String) -> Void)? = nil
    var onSaveAsScratchpad: ((String) -> Void)? = nil
    var onCreateChecklist: ((String) -> Void)? = nil

    @State private var isHoveringMessage = false
    @Environment(\.resolvedTheme) private var theme

    private var isUser: Bool { message.role == "user" }
    private var isActivelyStreaming: Bool {
        !isUser && isLatestMessage && (runStatus == .running || runStatus == .needsInput)
    }

    var body: some View {
        // Avoid running 5 regexes + block parsing on `@MainActor` on every streaming token delta.
        // Assistant messages render via `SummonMarkdownView` (no need for `blocks`), and chip extraction runs once idle.
        let parsed: AIParsedChatMessageContent = {
            if isActivelyStreaming {
                return AIParsedChatMessageContent(blocks: [], links: [], files: [], inlineImages: [])
            }
            return AIMessageContentParser.parse(
                markdown: message.markdown,
                attachedFilePaths: message.attachedFilePaths,
                toolCalls: message.toolCalls,
                workingDirectory: workingDirectory,
                includeBlocks: isUser
            )
        }()

        if isUser {
            userMessageView(parsed: parsed)
        } else {
            assistantMessageView(parsed: parsed)
        }
    }

    @ViewBuilder
    private func userMessageView(parsed: AIParsedChatMessageContent) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text("You")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.accent)
                Spacer()
                if isHoveringMessage && !message.markdown.isEmpty {
                    Button {
                        onCopyText(message.markdown, "Copied message")
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !message.markdown.isEmpty {
                AIRichMarkdownBodyView(
                    blocks: parsed.blocks,
                    workingDirectory: workingDirectory,
                    onCopyText: onCopyText
                )
            }

            if !parsed.inlineImages.isEmpty {
                inlineImagesStrip(parsed.inlineImages)
            }

            let nonImageFiles = parsed.files.filter { !$0.isImage }
            if !nonImageFiles.isEmpty || !parsed.links.isEmpty {
                attachmentsAndLinksStrip(files: nonImageFiles, links: parsed.links)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme.subtleFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(theme.iconAccent.opacity(theme.isDark ? 0.35 : 0.28), lineWidth: 1)
        )
        .onHover { isHoveringMessage = $0 }
    }

    @ViewBuilder
    private func assistantMessageView(parsed: AIParsedChatMessageContent) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            // Subtle assistant header with brand logo + instant hover copy
            HStack(spacing: 6) {
                PlatformBrandLogoView(providerId: providerId, size: 15)
                Text(providerDisplayName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)

                if isActivelyStreaming && message.markdown.isEmpty {
                    Text("· \(statusSubtitle.isEmpty ? "Working…" : statusSubtitle)")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textTertiary)
                        .lineLimit(1)
                }

                Spacer()

                if !message.markdown.isEmpty {
                    HStack(spacing: 4) {
                        if !isActivelyStreaming, let onPasteIntoApp {
                            Button {
                                onPasteIntoApp(message.markdown)
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "arrow.uturn.left")
                                        .font(.system(size: 9.5, weight: .semibold))
                                    Text("Paste")
                                        .font(.system(size: 10.5, weight: .medium))
                                }
                                .foregroundStyle(theme.iconAccent)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(theme.subtleFill.opacity(isHoveringMessage ? 0.95 : 0.55)))
                            }
                            .buttonStyle(.plain)
                            .summonTooltip("Paste directly into your previous app")
                        }

                        if !isActivelyStreaming, let onSaveAsSnippet {
                            Button {
                                onSaveAsSnippet(message.markdown)
                            } label: {
                                Image(systemName: "doc.badge.plus")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(theme.textSecondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(Capsule().fill(theme.subtleFill.opacity(isHoveringMessage ? 0.9 : 0.45)))
                            }
                            .buttonStyle(.plain)
                            .summonTooltip("Save answer as reusable Snippet card")
                        }

                        if !isActivelyStreaming, let onSaveAsScratchpad {
                            Button {
                                onSaveAsScratchpad(message.markdown)
                            } label: {
                                Image(systemName: "note.text.badge.plus")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(theme.textSecondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(Capsule().fill(theme.subtleFill.opacity(isHoveringMessage ? 0.9 : 0.45)))
                            }
                            .buttonStyle(.plain)
                            .summonTooltip("Save answer as Scratchpad card")
                        }

                        if !isActivelyStreaming, let onCreateChecklist {
                            Button {
                                onCreateChecklist(message.markdown)
                            } label: {
                                Image(systemName: "checklist")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(theme.textSecondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(Capsule().fill(theme.subtleFill.opacity(isHoveringMessage ? 0.9 : 0.45)))
                            }
                            .buttonStyle(.plain)
                            .summonTooltip("Turn steps/bullets into a Checklist card")
                        }

                        Button {
                            onCopyText(message.markdown, "Copied answer")
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 10))
                                Text("Copy")
                                    .font(.system(size: 10.5, weight: .medium))
                            }
                            .foregroundStyle(theme.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(theme.subtleFill.opacity(isHoveringMessage ? 0.9 : 0.45)))
                        }
                        .buttonStyle(.plain)
                        .summonTooltip("Copy Markdown answer")
                    }
                }
            }

            // 1. Collapsible Thinking / Reasoning block
            if !message.thinkingText.isEmpty {
                AIThinkingBlockView(
                    thinkingText: message.thinkingText,
                    durationSeconds: message.thinkingDurationSeconds,
                    isStreaming: isActivelyStreaming && !message.isThinkingComplete,
                    onCopyText: onCopyText
                )
            }

            // 2. Compact Collapsible Tool Calls / Activity steps
            if !message.toolCalls.isEmpty {
                AIToolActivitySectionView(
                    toolCalls: message.toolCalls,
                    workingDirectory: workingDirectory,
                    isMessageActive: isActivelyStreaming,
                    onCopyText: onCopyText
                )
            }

            // 3. Rich GitHub-Flavored Markdown Answer (`MarkdownUI`) + local inline images
            if !message.markdown.isEmpty {
                SummonMarkdownView(
                    markdown: message.markdown,
                    foregroundColor: theme.textPrimary,
                    accentColor: theme.iconAccent,
                    fontSize: 12.8,
                    showCodeBlockHeaders: true
                )
                let localImages = parsed.inlineImages.filter { !$0.isRemoteURL }
                if !localImages.isEmpty {
                    inlineImagesStrip(localImages)
                }
            } else if isActivelyStreaming && message.thinkingText.isEmpty && message.toolCalls.isEmpty {
                HStack(spacing: 7) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(statusSubtitle.isEmpty ? "Thinking…" : statusSubtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                }
                .padding(.vertical, 2)
            }

            // 4. Detected Files, Attachments & Clickable / Right-Clickable Hyperlink Chips
            let nonBlockImageFiles = parsed.files.filter { file in
                !parsed.blocks.contains { block in
                    if case .image(let img) = block { return img.target == file.resolvedPath }
                    return false
                }
            }
            if !nonBlockImageFiles.isEmpty || !parsed.links.isEmpty {
                attachmentsAndLinksStrip(files: nonBlockImageFiles, links: parsed.links)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(theme.subtleFill.opacity(theme.isDark ? 0.48 : 0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(theme.border.opacity(0.45), lineWidth: 0.7)
        )
        .onHover { isHoveringMessage = $0 }
    }

    @ViewBuilder
    private func inlineImagesStrip(_ images: [AIChatExtractedImage]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(images) { img in
                    AIInlineImageCardView(image: img, onCopyText: onCopyText)
                }
            }
        }
    }

    @ViewBuilder
    private func attachmentsAndLinksStrip(files: [AIChatExtractedFile], links: [AIChatExtractedLink]) -> some View {
        FlowWrapLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(files) { file in
                AIFileChipView(file: file, onCopyText: onCopyText)
            }
            ForEach(links) { link in
                AIHyperlinkChipView(link: link, onCopyText: onCopyText)
            }
        }
        .padding(.top, 2)
    }
}

// MARK: - Collapsible Thinking / Reasoning Block

private struct AIThinkingBlockView: View {
    let thinkingText: String
    let durationSeconds: Double?
    let isStreaming: Bool
    let onCopyText: (String, String) -> Void

    @State private var isExpanded: Bool = false
    @Environment(\.resolvedTheme) private var theme

    private var headerLabel: String {
        if isStreaming {
            return "Thinking…"
        }
        if let secs = durationSeconds, secs >= 0.2 {
            return String(format: "Thought for %.1fs", secs)
        }
        return "Thought process"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                isExpanded.toggle()
            } label: {
                HStack(spacing: 6) {
                    if isStreaming {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "brain.head.profile")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(theme.accent.opacity(0.85))
                    }

                    Text(headerLabel)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)

                    if !isExpanded {
                        let preview = thinkingText
                            .replacingOccurrences(of: "\n", with: " ")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        if !preview.isEmpty {
                            Text("— \(preview)")
                                .font(.system(size: 11))
                                .foregroundStyle(theme.textTertiary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }

                    Spacer(minLength: 4)

                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(theme.textTertiary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider().opacity(0.3)
                ScrollView {
                    Text(thinkingText)
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.textSecondary)
                        .lineSpacing(2.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                }
                .frame(maxHeight: 210)
                .contextMenu {
                    Button {
                        onCopyText(thinkingText, "Copied thinking trace")
                    } label: {
                        Label("Copy Thinking", systemImage: "doc.on.doc")
                    }
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(theme.isDark ? 0.05 : 0.035))
        )
        .overlay(alignment: .leading) {
            Capsule()
                .fill(theme.accent.opacity(isStreaming ? 0.78 : 0.36))
                .frame(width: 2.5)
                .padding(.vertical, 4)
                .padding(.leading, 1)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(theme.border.opacity(0.45), lineWidth: 0.7)
        )
    }
}

// MARK: - Compact Collapsible Tool Call Activity Section

private struct AIToolActivitySectionView: View {
    let toolCalls: [AIToolTraceItem]
    let workingDirectory: String
    let isMessageActive: Bool
    let onCopyText: (String, String) -> Void

    @State private var isGroupExpanded: Bool = false
    @Environment(\.resolvedTheme) private var theme

    private var shouldFoldGroup: Bool {
        toolCalls.count > 3 && !isMessageActive
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if shouldFoldGroup {
                Button {
                    isGroupExpanded.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "wrench.and.screwdriver")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                        let errCount = toolCalls.filter(\.isError).count
                        Text(errCount > 0
                             ? "Used \(toolCalls.count) tools (\(errCount) error\(errCount == 1 ? "" : "s"))"
                             : "Used \(toolCalls.count) tools")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                        Spacer()
                        Image(systemName: isGroupExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(theme.textTertiary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(theme.isDark ? 0.05 : 0.035))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(theme.border.opacity(0.45), lineWidth: 0.7)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if !shouldFoldGroup || isGroupExpanded {
                ForEach(toolCalls) { tool in
                    AIToolCallRowView(
                        tool: tool,
                        workingDirectory: workingDirectory,
                        onCopyText: onCopyText
                    )
                }
            }
        }
    }
}

private struct AIToolCallRowView: View {
    let tool: AIToolTraceItem
    let workingDirectory: String
    let onCopyText: (String, String) -> Void

    @State private var isExpanded: Bool = false
    @Environment(\.resolvedTheme) private var theme

    private var toolIcon: String {
        let lower = tool.name.lowercased()
        if lower.contains("bash") || lower.contains("shell") || lower.contains("terminal") { return "terminal" }
        if lower.contains("read") || lower.contains("view") { return "doc.text" }
        if lower.contains("edit") || lower.contains("write") || lower.contains("patch") { return "pencil.line" }
        if lower.contains("grep") || lower.contains("glob") || lower.contains("search") || lower.contains("find") { return "magnifyingglass" }
        if lower.contains("web") || lower.contains("fetch") { return "globe" }
        return "wrench"
    }

    var body: some View {
        let hasOutput = !tool.outputPreview.isEmpty
        VStack(alignment: .leading, spacing: 0) {
            Button {
                if hasOutput { isExpanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: toolIcon)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(theme.accent.opacity(0.88))
                        .frame(width: 14)

                    Text(tool.name)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)

                    if !tool.summary.isEmpty {
                        Text(tool.summary)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: 4)

                    if !tool.isFinished {
                        ProgressView().controlSize(.mini)
                    } else if tool.isError {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.red)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.green)
                    }

                    if hasOutput {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(theme.textTertiary)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded && hasOutput {
                Divider().opacity(0.3)
                ScrollView {
                    Text(tool.outputPreview)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                }
                .frame(maxHeight: 150)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                .fill(Color.primary.opacity(theme.isDark ? 0.045 : 0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                .strokeBorder(tool.isError ? Color.red.opacity(0.35) : theme.border.opacity(0.42), lineWidth: 0.7)
        )
        .contextMenu {
            if !tool.summary.isEmpty {
                Button("Copy Command / Input") {
                    onCopyText(tool.summary, "Copied tool input")
                }
            }
            if hasOutput {
                Button("Copy Output") {
                    onCopyText(tool.outputPreview, "Copied tool output")
                }
            }
        }
    }
}

// MARK: - Rich Lightweight Markdown Renderer with Code Copy, Tables, Blockquotes & Inline Images

struct AIRichMarkdownBodyView: View {
    let blocks: [AIChatMarkdownBlock]
    let workingDirectory: String
    let onCopyText: (String, String) -> Void

    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .heading(let level, let text):
                    let size: CGFloat = level == 1 ? 16 : (level == 2 ? 14.5 : (level == 3 ? 13.5 : 12.8))
                    inlineMarkdownText(text)
                        .font(.system(size: size, weight: .bold, design: theme.traits.titleFont.swiftUIDesign))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.top, level <= 2 ? 4 : 2)
                        .textSelection(.enabled)

                case .codeBlock(let language, let code):
                    AICodeBlockView(language: language, code: code, onCopyText: onCopyText)

                case .blockquote(let text):
                    HStack(alignment: .top, spacing: 8) {
                        Capsule()
                            .fill(theme.accent.opacity(0.55))
                            .frame(width: 2.5)
                        inlineMarkdownText(text)
                            .font(.system(size: 12.5))
                            .foregroundStyle(theme.textSecondary)
                            .lineSpacing(2.5)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 3)

                case .horizontalRule:
                    Divider().opacity(0.45).padding(.vertical, 2)

                case .image(let img):
                    AIInlineImageCardView(image: img, onCopyText: onCopyText)

                case .table(let headers, let rows):
                    ScrollView(.horizontal, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 0) {
                                ForEach(Array(headers.enumerated()), id: \.offset) { _, h in
                                    Text(h)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(theme.textPrimary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .frame(minWidth: 72, alignment: .leading)
                                }
                            }
                            .background(Color.primary.opacity(0.06))
                            Divider().opacity(0.35)
                            ForEach(Array(rows.enumerated()), id: \.offset) { rIdx, row in
                                HStack(spacing: 0) {
                                    ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                                        inlineMarkdownText(cell)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(theme.textPrimary)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4.5)
                                            .frame(minWidth: 72, alignment: .leading)
                                    }
                                }
                                .background(rIdx % 2 == 1 ? Color.primary.opacity(0.025) : Color.clear)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(theme.border.opacity(0.5), lineWidth: 0.75)
                        )
                    }

                case .bulletList(let items):
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .top, spacing: 7) {
                                Text("•")
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundStyle(theme.textSecondary)
                                inlineMarkdownText(item)
                                    .font(.system(size: 13))
                                    .foregroundStyle(theme.textPrimary)
                                    .lineSpacing(2.5)
                                    .textSelection(.enabled)
                            }
                        }
                    }

                case .orderedList(let items):
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .top, spacing: 6) {
                                Text("\(item.number).")
                                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(theme.textSecondary)
                                    .frame(minWidth: 18, alignment: .trailing)
                                inlineMarkdownText(item.text)
                                    .font(.system(size: 13))
                                    .foregroundStyle(theme.textPrimary)
                                    .lineSpacing(2.5)
                                    .textSelection(.enabled)
                            }
                        }
                    }

                case .taskList(let items):
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: item.checked ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 12))
                                    .foregroundStyle(item.checked ? theme.accent : theme.textSecondary)
                                    .padding(.top, 2)
                                inlineMarkdownText(item.text)
                                    .font(.system(size: 13))
                                    .foregroundStyle(item.checked ? theme.textSecondary : theme.textPrimary)
                                    .strikethrough(item.checked)
                                    .lineSpacing(2.5)
                                    .textSelection(.enabled)
                            }
                        }
                    }

                case .paragraph(let text):
                    inlineMarkdownText(text)
                        .font(.system(size: 13))
                        .foregroundStyle(theme.textPrimary)
                        .lineSpacing(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private func inlineMarkdownText(_ raw: String) -> Text {
        if let attr = try? AttributedString(markdown: raw, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            return Text(attr)
        }
        return Text(raw)
    }
}

// MARK: - Fenced Code Block with Language Header & 1-Click Copy

private struct AICodeBlockView: View {
    let language: String
    let code: String
    let onCopyText: (String, String) -> Void

    @State private var didCopy = false
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(language.isEmpty ? "code" : language.lowercased())
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                Button {
                    onCopyText(code, "Copied code")
                    didCopy = true
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 1_400_000_000)
                        didCopy = false
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10, weight: .semibold))
                        Text(didCopy ? "Copied" : "Copy")
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(didCopy ? Color.green : theme.textSecondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(theme.isDark ? 0.30 : 0.06))

            Divider().opacity(0.25)

            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                    .lineSpacing(2.5)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.black.opacity(theme.isDark ? 0.34 : 0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(theme.border.opacity(0.5), lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// MARK: - Inline Image Preview (Click to Open + Right-Click Copy / Reveal / Open)

private struct AIInlineImageCardView: View {
    let image: AIChatExtractedImage
    let onCopyText: (String, String) -> Void

    @State private var loadedImage: NSImage? = nil
    @State private var loadFailed: Bool = false
    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        Button {
            openImage()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                if let nsImage = loadedImage {
                    Image(nsImage: nsImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: 320, maxHeight: 200)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else if loadFailed {
                    HStack(spacing: 6) {
                        Image(systemName: "photo")
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textSecondary)
                        Text(image.altText.isEmpty ? URL(fileURLWithPath: image.target).lastPathComponent : image.altText)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                } else {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text("Loading image…")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                }

                if loadedImage != nil && !image.altText.isEmpty {
                    Text(image.altText)
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textTertiary)
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                }
            }
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(theme.subtleFill.opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(theme.border.opacity(0.55), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .summonTooltip("Click to open image", subtitle: "Right-click to copy or reveal in Finder")
        .contextMenu {
            Button("Open Image") { openImage() }
            if !image.isRemoteURL {
                Button("Reveal in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: image.target)])
                }
            }
            if let nsImage = loadedImage {
                Button("Copy Image") {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.writeObjects([nsImage])
                    onCopyText("", "Copied image")
                }
            }
            Button(image.isRemoteURL ? "Copy Image URL" : "Copy File Path") {
                onCopyText(image.target, image.isRemoteURL ? "Copied image URL" : "Copied file path")
            }
        }
        .onAppear {
            if let hit = AIChatImageThumbnailCache.shared.cachedImage(for: image.target) {
                loadedImage = hit
            } else {
                AIChatImageThumbnailCache.shared.loadThumbnailAsync(target: image.target, isRemoteURL: image.isRemoteURL) { img in
                    if let img {
                        loadedImage = img
                    } else {
                        loadFailed = true
                    }
                }
            }
        }
    }

    private func openImage() {
        if image.isRemoteURL, let url = URL(string: image.target) {
            NSWorkspace.shared.open(url)
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: image.target))
        }
    }
}

// MARK: - Interactive File Attachment & Hyperlink Chips (Click to Open + Right-Click Context Menu)

private struct AIFileChipView: View {
    let file: AIChatExtractedFile
    let onCopyText: (String, String) -> Void

    @Environment(\.resolvedTheme) private var theme

    private var symbolName: String {
        if file.isImage { return "photo" }
        let ext = URL(fileURLWithPath: file.resolvedPath).pathExtension.lowercased()
        switch ext {
        case "swift", "ts", "tsx", "js", "jsx", "py", "rs", "go", "json", "yml", "yaml":
            return "doc.text"
        case "md", "txt", "pdf":
            return "doc.richtext"
        case "zip", "tar", "gz":
            return "archivebox"
        default:
            return "paperclip"
        }
    }

    var body: some View {
        Button {
            openFile()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: symbolName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.accent)
                Text(file.displayName)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(theme.subtleFill.opacity(0.9))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(theme.border.opacity(0.65), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .summonTooltip("Open \(file.displayName)", subtitle: file.resolvedPath)
        .contextMenu {
            Button("Open File") { openFile() }
            Button("Reveal in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: file.resolvedPath)])
            }
            Divider()
            Button("Copy Full Path") {
                onCopyText(file.resolvedPath, "Copied file path")
            }
            Button("Copy Filename") {
                onCopyText(file.displayName, "Copied filename")
            }
        }
    }

    private func openFile() {
        let url = URL(fileURLWithPath: file.resolvedPath)
        if FileManager.default.fileExists(atPath: file.resolvedPath) {
            NSWorkspace.shared.open(url)
        } else {
            // Fall back to revealing parent folder if the exact file hasn't been created yet
            let parent = url.deletingLastPathComponent()
            if FileManager.default.fileExists(atPath: parent.path) {
                NSWorkspace.shared.open(parent)
            }
        }
    }
}

private struct AIHyperlinkChipView: View {
    let link: AIChatExtractedLink
    let onCopyText: (String, String) -> Void

    @Environment(\.resolvedTheme) private var theme

    var body: some View {
        Button {
            if let url = URL(string: link.urlString) {
                NSWorkspace.shared.open(url)
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "link")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(theme.accent)
                Text(link.label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.accent)
                    .lineLimit(1)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(theme.accent.opacity(0.72))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(theme.accent.opacity(theme.isDark ? 0.14 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(theme.accent.opacity(0.28), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .summonTooltip("Open link", subtitle: link.urlString)
        .contextMenu {
            Button("Open Link") {
                if let url = URL(string: link.urlString) {
                    NSWorkspace.shared.open(url)
                }
            }
            Button("Copy Link") {
                onCopyText(link.urlString, "Copied link")
            }
        }
    }
}

// MARK: - Lightweight Wrapping Flow Layout for File & Link Chips

struct FlowWrapLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 500
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxW {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + horizontalSpacing
            maxUsedWidth = max(maxUsedWidth, x - horizontalSpacing)
        }
        return CGSize(width: maxUsedWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + horizontalSpacing
        }
    }
}

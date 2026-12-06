import Foundation
import AppKit
import ImageIO
import CryptoKit
import UniformTypeIdentifiers

public enum ImageImportError: Equatable, Sendable, LocalizedError {
    case fileTooLarge(maxMegabytes: Int)
    case unreadableFile
    case unsupportedFormat
    case imageDimensionsTooLarge(width: Int, height: Int)
    case decodingFailed
    case persistenceFailed(String)

    public var errorDescription: String? {
        switch self {
        case .fileTooLarge(let maxMB):
            return "Image exceeds the \(maxMB) MB size limit."
        case .unreadableFile:
            return "The selected file could not be read as a regular image file."
        case .unsupportedFormat:
            return "Unsupported image format. Choose a PNG, JPEG, HEIC, WebP, TIFF, or GIF still image."
        case .imageDimensionsTooLarge(let w, let h):
            return "Image dimensions (\(w) × \(h)) exceed safe decoding limits."
        case .decodingFailed:
            return "The image could not be decoded. The file may be corrupted."
        case .persistenceFailed(let detail):
            return "Could not save the imported image: \(detail)"
        }
    }
}

/// Hardened local label-image asset manager (§6.5, §13.2, §14.2, A39):
/// - Validates file size, regular file status, still-image UTType, and pixel-bomb bounds BEFORE decoding.
/// - Re-encodes to sanitized sRGB PNG (strips EXIF/GPS/XMP metadata while preserving alpha transparency).
/// - Deduplicates via SHA-256 content addressing with strict hex-ID path validation.
/// - Serves bounded thumbnail caches so 3,000+ cards never cause unbounded memory use.
/// - Never touched during text copying.
public final class ImageAssetStore: @unchecked Sendable {
    public static let maxInputBytes = 25 * 1024 * 1024 // 25 MB
    public static let maxVaultFileBytes = 25 * 1024 * 1024 // 25 MB per Managed Vault file
    public static let maxVaultBoardBytes = 100 * 1024 * 1024 // 100 MB per File Board
    public static let maxSourceDimension = 16_384
    public static let maxSourcePixels = 64_000_000
    public static let maxStoredPixelDimension = 1024

    public static let allowedImageUTTypes: Set<UTType> = {
        var types: Set<UTType> = [.png, .jpeg, .tiff, .gif, .bmp, .heic, .heif, .webP]
        if let icns = UTType("com.apple.icns") { types.insert(icns) }
        return types
    }()

    public let assetsDirectory: URL
    public let vaultDirectory: URL
    private let fileManager = FileManager.default
    private let thumbnailCache: NSCache<NSString, NSImage>
    private let lock = NSLock()
    /// Dedicated off-main-actor concurrent queue for ImageIO thumbnail decoding so SwiftUI `body` never blocks on disk I/O.
    private let decodeQueue = DispatchQueue(label: "com.summon.image.decode", qos: .userInitiated, attributes: .concurrent)
    private var inFlightDecodeCallbacks: [String: [@Sendable () -> Void]] = [:]
    private var failedDecodeKeys: Set<String> = []

    public init(baseDirectory: URL) {
        self.assetsDirectory = baseDirectory.appendingPathComponent("assets", isDirectory: true)
        self.vaultDirectory = baseDirectory.appendingPathComponent("vault", isDirectory: true)
        self.thumbnailCache = NSCache<NSString, NSImage>()
        self.thumbnailCache.countLimit = 256
        self.thumbnailCache.totalCostLimit = 48 * 1024 * 1024 // 48 MB cap
        try? ensureAssetsDirectory()
    }

    public static func isValidAssetId(_ id: String) -> Bool {
        guard id.count == 64 else { return false }
        for scalar in id.unicodeScalars {
            let v = scalar.value
            let isDigit = (v >= 48 && v <= 57) // 0-9
            let isLowerHex = (v >= 97 && v <= 102) // a-f
            if !isDigit && !isLowerHex {
                return false
            }
        }
        return true
    }

    public func assetURL(for assetId: String) -> URL? {
        guard Self.isValidAssetId(assetId) else { return nil }
        return assetsDirectory.appendingPathComponent("\(assetId).png", isDirectory: false)
    }

    public func assetExists(_ assetId: String) -> Bool {
        guard let url = assetURL(for: assetId) else { return false }
        return fileManager.fileExists(atPath: url.path)
    }

    /// Safely imports a still image from an external file URL into the app's owned local store.
    public func importImage(from url: URL) throws -> String {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess { url.stopAccessingSecurityScopedResource() }
        }

        let resolved = url.resolvingSymlinksInPath()
        let values = try? resolved.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values?.isRegularFile == true else {
            throw ImageImportError.unreadableFile
        }
        if let fileSize = values?.fileSize, fileSize > Self.maxInputBytes {
            throw ImageImportError.fileTooLarge(maxMegabytes: Self.maxInputBytes / (1024 * 1024))
        }

        guard let data = try? Data(contentsOf: resolved, options: [.mappedIfSafe]) else {
            throw ImageImportError.unreadableFile
        }
        return try importImage(data: data)
    }

    /// Safely validates, decodes, sanitizes (metadata-stripped PNG), deduplicates, and persists image bytes.
    public func importImage(data: Data) throws -> String {
        guard !data.isEmpty else {
            throw ImageImportError.unreadableFile
        }
        guard data.count <= Self.maxInputBytes else {
            throw ImageImportError.fileTooLarge(maxMegabytes: Self.maxInputBytes / (1024 * 1024))
        }

        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
            kCGImageSourceShouldAllowFloat: false
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            throw ImageImportError.decodingFailed
        }

        // Strict still-image format verification (rejects PDF, SVG, arbitrary non-image payloads)
        guard let typeIdentifier = CGImageSourceGetType(source) as String?,
              let utType = UTType(typeIdentifier),
              Self.allowedImageUTTypes.contains(where: { utType.conforms(to: $0) }) else {
            throw ImageImportError.unsupportedFormat
        }

        guard CGImageSourceGetCount(source) > 0 else {
            throw ImageImportError.decodingFailed
        }

        // Pixel-bomb protection: fail closed if image dimensions cannot be read before allocating pixel buffers
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            throw ImageImportError.decodingFailed
        }
        let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        if w <= 0 || h <= 0 {
            throw ImageImportError.decodingFailed
        }
        if w > Self.maxSourceDimension || h > Self.maxSourceDimension || Int64(w) * Int64(h) > Int64(Self.maxSourcePixels) {
            throw ImageImportError.imageDimensionsTooLarge(width: w, height: h)
        }

        // Decode bounded thumbnail with orientation applied and float decoding disabled
        let decodeOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.maxStoredPixelDimension,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceShouldAllowFloat: false
        ]

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, decodeOptions as CFDictionary) else {
            throw ImageImportError.decodingFailed
        }

        // Re-encode to sanitized PNG (preserves alpha transparency, strips EXIF/GPS/XMP/comment chunks)
        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData as CFMutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw ImageImportError.decodingFailed
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw ImageImportError.decodingFailed
        }

        let sanitizedPNG = mutableData as Data
        let digest = SHA256.hash(data: sanitizedPNG)
        let assetId = digest.map { String(format: "%02x", $0) }.joined()

        guard let destURL = assetURL(for: assetId) else {
            throw ImageImportError.persistenceFailed("Invalid asset identifier.")
        }

        do {
            try ensureAssetsDirectory()
            if !fileManager.fileExists(atPath: destURL.path) {
                try atomicWritePrivate(data: sanitizedPNG, to: destURL)
            }
            clearFailedKeys(for: assetId)
            return assetId
        } catch {
            throw ImageImportError.persistenceFailed(error.localizedDescription)
        }
    }

    /// Stores a cloud-downloaded PNG asset under its exact content-addressed `expectedAssetId`
    /// without re-encoding (avoiding cross-OS/cross-macOS zlib hash drift), while still enforcing
    /// size cap, exact SHA-256 verification, still-image UTType check, and pixel-bomb dimension bounds.
    public func storeDownloadedAsset(data: Data, expectedAssetId: String) throws {
        let normalizedId = expectedAssetId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.isValidAssetId(normalizedId) else {
            throw ImageImportError.persistenceFailed("Invalid asset identifier.")
        }
        guard !data.isEmpty else {
            throw ImageImportError.unreadableFile
        }
        guard data.count <= 5 * 1024 * 1024 else {
            throw ImageImportError.fileTooLarge(maxMegabytes: 5)
        }

        let actualDigest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard actualDigest == normalizedId else {
            throw ImageImportError.decodingFailed
        }

        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
            kCGImageSourceShouldAllowFloat: false
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary),
              let typeIdentifier = CGImageSourceGetType(source) as String?,
              let utType = UTType(typeIdentifier),
              Self.allowedImageUTTypes.contains(where: { utType.conforms(to: $0) }),
              CGImageSourceGetCount(source) > 0 else {
            throw ImageImportError.unsupportedFormat
        }

        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            throw ImageImportError.decodingFailed
        }
        let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        if w <= 0 || h <= 0 {
            throw ImageImportError.decodingFailed
        }
        if w > Self.maxSourceDimension || h > Self.maxSourceDimension || Int64(w) * Int64(h) > Int64(Self.maxSourcePixels) {
            throw ImageImportError.imageDimensionsTooLarge(width: w, height: h)
        }

        guard let destURL = assetURL(for: normalizedId) else {
            throw ImageImportError.persistenceFailed("Invalid asset identifier.")
        }
        try ensureAssetsDirectory()
        if !fileManager.fileExists(atPath: destURL.path) {
            try atomicWritePrivate(data: data, to: destURL)
        }
        clearFailedKeys(for: normalizedId)
    }

    /// Imports an image explicitly from pasteboard when user invokes Paste Image in Appearance (§6.5).
    public func importImage(from pasteboard: NSPasteboard) throws -> String {
        // Prefer PNG or TIFF raw image data on pasteboard
        for type in [NSPasteboard.PasteboardType.png, .tiff] {
            if let data = pasteboard.data(forType: type) {
                return try importImage(data: data)
            }
        }
        // Fallback: file URL pasted into the label-image field
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [
            .urlReadingFileURLsOnly: true
        ]) as? [URL], let first = urls.first {
            return try importImage(from: first)
        }
        throw ImageImportError.unsupportedFormat
    }

    private static func bucketedPixelSize(_ maxPixelSize: Int) -> Int {
        if maxPixelSize <= 64 { return 64 }
        if maxPixelSize <= 256 { return 256 }
        return 512
    }

    /// Pure O(1) memory-only thumbnail lookup — guaranteed zero disk or ImageIO work on `@MainActor`.
    public func cachedThumbnail(for assetId: String, maxPixelSize: Int = 512) -> NSImage? {
        guard Self.isValidAssetId(assetId) else { return nil }
        let bucket = Self.bucketedPixelSize(maxPixelSize)
        let cacheKey = "\(assetId)_\(bucket)" as NSString
        lock.lock()
        defer { lock.unlock() }
        return thumbnailCache.object(forKey: cacheKey)
    }

    /// Returns `true` only after an off-main-actor decode attempt for this asset failed (or the asset ID is malformed),
    /// preventing false "missing image" flashes during async decoding while doing zero disk I/O on `@MainActor`.
    public func isThumbnailKnownMissingOrUnreadable(for assetId: String, maxPixelSize: Int = 256) -> Bool {
        guard Self.isValidAssetId(assetId) else { return true }
        let bucket = Self.bucketedPixelSize(maxPixelSize)
        let keyString = "\(assetId)_\(bucket)"
        lock.lock()
        defer { lock.unlock() }
        return failedDecodeKeys.contains(keyString)
    }

    /// UI-safe thumbnail accessor: returns the cached `NSImage` immediately on cache hit, or schedules
    /// off-main-actor `ImageIO` decoding on `decodeQueue` and invokes `onLoaded` once ready — never stalling `@MainActor`!
    public func cachedThumbnailOrLoadAsync(
        for assetId: String,
        maxPixelSize: Int = 512,
        onLoaded: @escaping @Sendable () -> Void
    ) -> NSImage? {
        guard Self.isValidAssetId(assetId),
              let url = assetURL(for: assetId) else {
            return nil
        }
        let bucket = Self.bucketedPixelSize(maxPixelSize)
        let keyString = "\(assetId)_\(bucket)"
        let cacheKey = keyString as NSString

        lock.lock()
        if let cached = thumbnailCache.object(forKey: cacheKey) {
            lock.unlock()
            return cached
        }
        if failedDecodeKeys.contains(keyString) {
            lock.unlock()
            return nil
        }
        let shouldDispatch: Bool
        if var existing = inFlightDecodeCallbacks[keyString] {
            existing.append(onLoaded)
            inFlightDecodeCallbacks[keyString] = existing
            shouldDispatch = false
        } else {
            inFlightDecodeCallbacks[keyString] = [onLoaded]
            shouldDispatch = true
        }
        lock.unlock()

        if shouldDispatch {
            decodeQueue.async { [weak self] in
                guard let self else { return }
                let decoded = self.decodeThumbnailFromDisk(url: url, bucket: bucket)
                self.lock.lock()
                if let decoded {
                    self.thumbnailCache.setObject(decoded.image, forKey: keyString as NSString, cost: decoded.cost)
                    self.failedDecodeKeys.remove(keyString)
                } else {
                    self.failedDecodeKeys.insert(keyString)
                }
                let callbacks = self.inFlightDecodeCallbacks.removeValue(forKey: keyString) ?? []
                self.lock.unlock()
                for cb in callbacks {
                    cb()
                }
            }
        }
        return nil
    }

    /// Pre-warms thumbnails for a batch of asset IDs strictly off `@MainActor` (e.g. on boot or profile switch).
    public func preloadThumbnailsAsync(
        assetIds: [String],
        maxPixelSize: Int = 512,
        onBatchLoaded: @escaping @Sendable () -> Void
    ) {
        let uniqueIds = Array(Set(assetIds.filter(Self.isValidAssetId)))
        guard !uniqueIds.isEmpty else { return }
        let bucket = Self.bucketedPixelSize(maxPixelSize)
        decodeQueue.async { [weak self] in
            guard let self else { return }
            var loadedAny = false
            for assetId in uniqueIds {
                guard let url = self.assetURL(for: assetId) else { continue }
                let keyString = "\(assetId)_\(bucket)"
                let cacheKey = keyString as NSString
                self.lock.lock()
                let alreadyCached = (self.thumbnailCache.object(forKey: cacheKey) != nil)
                self.lock.unlock()
                if alreadyCached { continue }
                if let decoded = self.decodeThumbnailFromDisk(url: url, bucket: bucket) {
                    self.lock.lock()
                    self.thumbnailCache.setObject(decoded.image, forKey: cacheKey, cost: decoded.cost)
                    self.lock.unlock()
                    loadedAny = true
                }
            }
            if loadedAny {
                onBatchLoaded()
            }
        }
    }

    /// Loads a bounded thumbnail synchronously (used by unit tests and off-main-actor workers).
    /// UI views should prefer `cachedThumbnailOrLoadAsync(for:maxPixelSize:onLoaded:)` so `@MainActor` never blocks on disk I/O.
    public func thumbnail(for assetId: String, maxPixelSize: Int = 512) -> NSImage? {
        guard Self.isValidAssetId(assetId),
              let url = assetURL(for: assetId) else {
            return nil
        }

        let bucket = Self.bucketedPixelSize(maxPixelSize)
        let cacheKey = "\(assetId)_\(bucket)" as NSString
        lock.lock()
        if let cached = thumbnailCache.object(forKey: cacheKey) {
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let decoded = decodeThumbnailFromDisk(url: url, bucket: bucket) else {
            return nil
        }

        lock.lock()
        thumbnailCache.setObject(decoded.image, forKey: cacheKey, cost: decoded.cost)
        lock.unlock()
        return decoded.image
    }

    private func decodeThumbnailFromDisk(url: URL, bucket: Int) -> (image: NSImage, cost: Int)? {
        guard let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
              let source = CGImageSourceCreateWithData(data as CFData, [
                kCGImageSourceShouldCache: false,
                kCGImageSourceShouldAllowFloat: false
              ] as CFDictionary) else {
            return nil
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: bucket,
            kCGImageSourceShouldCacheImmediately: true
        ]

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        let cost = cgImage.bytesPerRow * cgImage.height
        return (image, cost)
    }

    // MARK: - Managed Vault Storage (`vault/<sha256>.<ext>` for File Board Cards)

    public static func sanitizeVaultExtension(_ raw: String?) -> String {
        guard let raw else { return "bin" }
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .unicodeScalars
            .filter { ($0.value >= 97 && $0.value <= 122) || ($0.value >= 48 && $0.value <= 57) }
        let str = String(String.UnicodeScalarView(cleaned))
        guard !str.isEmpty, str.count <= 16 else { return "bin" }
        return str
    }

    /// Stages a Managed Vault file under its human-readable `displayName` inside a per-drag temporary directory
    /// (hardlink first, copy fallback) so outward OS drags to Finder/Slack/Mail never expose raw `<sha256>.<ext>` filenames.
    public func stageFileForOutwardDrag(sourceURL: URL, displayName: String, batchDirectory: URL? = nil) -> URL {
        let rawName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let sanitizedBase = rawName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\0", with: "")
        let finalName: String
        if sanitizedBase.isEmpty || sanitizedBase == "." || sanitizedBase == ".." {
            finalName = sourceURL.lastPathComponent
        } else if !sourceURL.pathExtension.isEmpty,
                  URL(fileURLWithPath: sanitizedBase).pathExtension.isEmpty {
            finalName = "\(sanitizedBase).\(sourceURL.pathExtension)"
        } else {
            finalName = sanitizedBase
        }

        let dir = batchDirectory ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("SummonDrag-\(UUID().uuidString)", isDirectory: true)
        do {
            try fileManager.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            var dest = dir.appendingPathComponent(finalName, isDirectory: false)
            if fileManager.fileExists(atPath: dest.path) {
                let stem = dest.deletingPathExtension().lastPathComponent
                let ext = dest.pathExtension
                var idx = 2
                while fileManager.fileExists(atPath: dest.path) {
                    let candidate = ext.isEmpty ? "\(stem) (\(idx))" : "\(stem) (\(idx)).\(ext)"
                    dest = dir.appendingPathComponent(candidate, isDirectory: false)
                    idx += 1
                }
            }
            do {
                try fileManager.linkItem(at: sourceURL, to: dest)
            } catch {
                try fileManager.copyItem(at: sourceURL, to: dest)
            }
            return dest
        } catch {
            return sourceURL
        }
    }

    public func vaultAssetURL(for sha256: String, fileExtension: String) -> URL? {
        let normalized = sha256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.isValidAssetId(normalized) else { return nil }
        let ext = Self.sanitizeVaultExtension(fileExtension)
        return vaultDirectory.appendingPathComponent("\(normalized).\(ext)", isDirectory: false)
    }

    public func findVaultAssetURL(for sha256: String, preferredExtension: String? = nil) -> URL? {
        let normalized = sha256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.isValidAssetId(normalized) else { return nil }
        if let preferredExtension,
           let direct = vaultAssetURL(for: normalized, fileExtension: preferredExtension),
           fileManager.fileExists(atPath: direct.path) {
            return direct
        }
        guard let entries = try? fileManager.contentsOfDirectory(
            at: vaultDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        return entries.first { $0.deletingPathExtension().lastPathComponent == normalized }
    }

    public func importVaultFile(from url: URL) throws -> (sha256: String, byteSize: Int64, fileExtension: String, uti: String?) {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess { url.stopAccessingSecurityScopedResource() }
        }
        let resolved = url.resolvingSymlinksInPath()
        let values = try? resolved.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentTypeKey])
        guard values?.isRegularFile == true else {
            throw ImageImportError.unreadableFile
        }
        if let fileSize = values?.fileSize, fileSize > Self.maxVaultFileBytes {
            throw ImageImportError.fileTooLarge(maxMegabytes: Self.maxVaultFileBytes / (1024 * 1024))
        }
        guard let data = try? Data(contentsOf: resolved, options: [.mappedIfSafe]) else {
            throw ImageImportError.unreadableFile
        }
        let ext = Self.sanitizeVaultExtension(resolved.pathExtension)
        let sha256 = try importVaultFile(data: data, fileExtension: ext)
        return (sha256, Int64(data.count), ext, values?.contentType?.identifier)
    }

    public func importVaultFile(data: Data, fileExtension: String) throws -> String {
        guard !data.isEmpty else {
            throw ImageImportError.unreadableFile
        }
        guard data.count <= Self.maxVaultFileBytes else {
            throw ImageImportError.fileTooLarge(maxMegabytes: Self.maxVaultFileBytes / (1024 * 1024))
        }
        let sha256 = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let ext = Self.sanitizeVaultExtension(fileExtension)
        guard let destURL = vaultAssetURL(for: sha256, fileExtension: ext) else {
            throw ImageImportError.persistenceFailed("Invalid vault asset identifier.")
        }
        do {
            try ensureVaultDirectory()
            if !fileManager.fileExists(atPath: destURL.path) {
                try atomicWritePrivate(data: data, to: destURL, in: vaultDirectory)
            }
            return sha256
        } catch {
            throw ImageImportError.persistenceFailed(error.localizedDescription)
        }
    }

    public func storeDownloadedVaultAsset(data: Data, expectedSha256: String, fileExtension: String) throws {
        let normalized = expectedSha256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.isValidAssetId(normalized) else {
            throw ImageImportError.persistenceFailed("Invalid vault asset identifier.")
        }
        guard !data.isEmpty, data.count <= Self.maxVaultFileBytes else {
            throw ImageImportError.fileTooLarge(maxMegabytes: Self.maxVaultFileBytes / (1024 * 1024))
        }
        let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard actual == normalized else {
            throw ImageImportError.decodingFailed
        }
        let ext = Self.sanitizeVaultExtension(fileExtension)
        guard let destURL = vaultAssetURL(for: normalized, fileExtension: ext) else {
            throw ImageImportError.persistenceFailed("Invalid vault asset identifier.")
        }
        try ensureVaultDirectory()
        if !fileManager.fileExists(atPath: destURL.path) {
            try atomicWritePrivate(data: data, to: destURL, in: vaultDirectory)
        }
    }

    /// Removes owned image and vault asset files no longer referenced by ANY surviving card, revision,
    /// trash snapshot, or pending outbox mutation across ALL profiles (§13.2, A40, EXP00).
    public func pruneUnusedAssets(keeping referencedAssetIds: Set<String>) {
        if let entries = try? fileManager.contentsOfDirectory(
            at: assetsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) {
            for url in entries where url.pathExtension.lowercased() == "png" {
                let assetId = url.deletingPathExtension().lastPathComponent
                guard Self.isValidAssetId(assetId) else { continue }
                if !referencedAssetIds.contains(assetId) {
                    try? fileManager.removeItem(at: url)
                    evictFromCache(assetId: assetId)
                }
            }
        }

        if let vaultEntries = try? fileManager.contentsOfDirectory(
            at: vaultDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) {
            for url in vaultEntries {
                let assetId = url.deletingPathExtension().lastPathComponent
                guard Self.isValidAssetId(assetId) else { continue }
                if !referencedAssetIds.contains(assetId) {
                    try? fileManager.removeItem(at: url)
                }
            }
        }
    }

    public func evictFromCache(assetId: String) {
        lock.lock()
        for bucket in [64, 256, 512] {
            let key = "\(assetId)_\(bucket)"
            thumbnailCache.removeObject(forKey: key as NSString)
            failedDecodeKeys.remove(key)
        }
        lock.unlock()
    }

    private func clearFailedKeys(for assetId: String) {
        lock.lock()
        for bucket in [64, 256, 512] {
            failedDecodeKeys.remove("\(assetId)_\(bucket)")
        }
        lock.unlock()
    }

    private func ensureAssetsDirectory() throws {
        if !fileManager.fileExists(atPath: assetsDirectory.path) {
            try fileManager.createDirectory(
                at: assetsDirectory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        }
    }

    private func ensureVaultDirectory() throws {
        if !fileManager.fileExists(atPath: vaultDirectory.path) {
            try fileManager.createDirectory(
                at: vaultDirectory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        }
    }

    private func atomicWritePrivate(data: Data, to destinationURL: URL, in stagingDirectory: URL? = nil) throws {
        let dir = stagingDirectory ?? assetsDirectory
        let tempURL = dir.appendingPathComponent(".asset.\(UUID().uuidString).tmp")
        defer {
            if fileManager.fileExists(atPath: tempURL.path) {
                try? fileManager.removeItem(at: tempURL)
            }
        }
        fileManager.createFile(
            atPath: tempURL.path,
            contents: data,
            attributes: [.posixPermissions: 0o600]
        )
        let handle = try FileHandle(forWritingTo: tempURL)
        try handle.synchronize()
        try handle.close()
        _ = try fileManager.replaceItemAt(destinationURL, withItemAt: tempURL, backupItemName: nil, options: .usingNewMetadataOnly)
    }
}

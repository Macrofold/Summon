import Foundation
import AppKit
import CryptoKit

/// Authenticated internal clipboard payload so internal cut/paste within the same profile preserves
/// live references while defending against cross-profile leakage or external pasteboard spoofing (§7.3, A35).
public struct InternalSnippetFragment: Codable, Equatable, Sendable {
    public let version: Int
    public let profileId: UUID
    public let segments: [ContentSegment]

    public init(version: Int = 1, profileId: UUID, segments: [ContentSegment]) {
        self.version = version
        self.profileId = profileId
        self.segments = ContentSegment.normalized(segments)
    }
}

private struct SignedInternalFragmentEnvelope: Codable {
    let payloadBase64: String
    let macHex: String
}

public protocol ClipboardPublishing: Sendable {
    @MainActor func publishPlainText(_ text: String) -> Bool
    @MainActor func publishEditorSelection(plainText: String, internalFragment: InternalSnippetFragment) -> Bool
    @MainActor func readInternalFragment() -> InternalSnippetFragment?
    @MainActor func readPlainText() -> String?
}

@MainActor
public final class SystemClipboardService: ClipboardPublishing {
    public static let internalPasteboardType = NSPasteboard.PasteboardType("com.summon.internal-fragment.v1")

    /// Per-process ephemeral 256-bit HMAC key so external apps cannot forge internal reference payloads.
    private let sessionKey: SymmetricKey
    private let pasteboard: NSPasteboard

    /// Test hook to simulate macOS pasteboard publication failure (A43).
    public var simulatePublicationFailure: Bool = false

    public init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
        self.sessionKey = SymmetricKey(size: .bits256)
    }

    public func publishPlainText(_ text: String) -> Bool {
        if simulatePublicationFailure {
            return false
        }
        guard text.data(using: .utf8) != nil else {
            return false
        }
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }

    public func publishEditorSelection(plainText: String, internalFragment: InternalSnippetFragment) -> Bool {
        if simulatePublicationFailure {
            return false
        }
        guard plainText.data(using: .utf8) != nil else {
            return false
        }
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        var wroteString = item.setString(plainText, forType: .string)
        if let signedData = encodeSignedFragment(internalFragment) {
            _ = item.setData(signedData, forType: Self.internalPasteboardType)
        }
        if !wroteString {
            wroteString = pasteboard.setString(plainText, forType: .string)
            return wroteString
        }
        return pasteboard.writeObjects([item])
    }

    public func readInternalFragment() -> InternalSnippetFragment? {
        guard let data = pasteboard.data(forType: Self.internalPasteboardType) else {
            return nil
        }
        return decodeVerifiedFragment(from: data)
    }

    public func readPlainText() -> String? {
        pasteboard.string(forType: .string)
    }

    // MARK: - HMAC Integrity

    public func encodeSignedFragment(_ fragment: InternalSnippetFragment) -> Data? {
        guard let payloadData = try? JSONEncoder().encode(fragment) else { return nil }
        let mac = HMAC<SHA256>.authenticationCode(for: payloadData, using: sessionKey)
        let macHex = mac.map { String(format: "%02x", $0) }.joined()
        let envelope = SignedInternalFragmentEnvelope(
            payloadBase64: payloadData.base64EncodedString(),
            macHex: macHex
        )
        return try? JSONEncoder().encode(envelope)
    }

    public func decodeVerifiedFragment(from data: Data) -> InternalSnippetFragment? {
        guard let envelope = try? JSONDecoder().decode(SignedInternalFragmentEnvelope.self, from: data),
              let payloadData = Data(base64Encoded: envelope.payloadBase64),
              let macBytes = Data(hexString: envelope.macHex) else {
            return nil
        }
        guard HMAC<SHA256>.isValidAuthenticationCode(macBytes, authenticating: payloadData, using: sessionKey) else {
            return nil
        }
        guard let fragment = try? JSONDecoder().decode(InternalSnippetFragment.self, from: payloadData),
              fragment.version == 1 else {
            return nil
        }
        return fragment
    }
}

private extension Data {
    init?(hexString: String) {
        let len = hexString.count
        guard len % 2 == 0, len > 0 else { return nil }
        var bytes = [UInt8]()
        bytes.reserveCapacity(len / 2)
        var index = hexString.startIndex
        for _ in 0..<(len / 2) {
            let nextIndex = hexString.index(index, offsetBy: 2)
            guard let byte = UInt8(hexString[index..<nextIndex], radix: 16) else { return nil }
            bytes.append(byte)
            index = nextIndex
        }
        self.init(bytes)
    }
}

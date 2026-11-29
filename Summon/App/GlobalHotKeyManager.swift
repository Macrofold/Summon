import Foundation
import AppKit
import Carbon
import Observation

public enum HotKeyRegistrationStatus: Equatable, Sendable {
    case unregistered
    case registered(GlobalShortcut)
    case failed(shortcut: GlobalShortcut, osStatus: OSStatus, explanation: String)

    public var isRegistered: Bool {
        if case .registered = self { return true }
        return false
    }

    public var message: String {
        switch self {
        case .unregistered:
            return "No global shortcut registered."
        case .registered(let shortcut):
            return "Active: \(KeyCodeTranslator.displayString(for: shortcut))"
        case .failed(_, _, let explanation):
            return explanation
        }
    }
}

/// Mac App Store & App Sandbox compatible global shortcut manager using Carbon `RegisterEventHotKey` (§4.1).
/// Requires zero Accessibility or Input Monitoring permissions.
@MainActor
@Observable
public final class GlobalHotKeyManager {
    public private(set) var status: HotKeyRegistrationStatus = .unregistered
    public private(set) var conflictAdvisory: String?

    @ObservationIgnored nonisolated(unsafe) private var hotKeyRef: EventHotKeyRef?
    @ObservationIgnored nonisolated(unsafe) private var eventHandlerRef: EventHandlerRef?
    @ObservationIgnored private var onTrigger: (() -> Void)?

    /// Weak reference holder bridging the `@convention(c)` Carbon event callback safely to `@MainActor`.
    private static weak var activeInstance: GlobalHotKeyManager?

    public init() {
        Self.activeInstance = self
    }

    deinit {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }

    public func register(shortcut: GlobalShortcut, onTrigger: @escaping () -> Void) {
        self.onTrigger = onTrigger
        Self.activeInstance = self

        unregisterCurrentHotKey()
        installHandlerIfNeeded()

        conflictAdvisory = Self.systemConflictAdvisory(for: shortcut)

        var hotKeyID = EventHotKeyID()
        hotKeyID.signature = OSType(0x53554D4E) // 'SUMN'
        hotKeyID.id = 1

        var ref: EventHotKeyRef?
        let osStatus = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )

        if osStatus == noErr, let ref {
            self.hotKeyRef = ref
            self.status = .registered(shortcut)
        } else {
            self.hotKeyRef = nil
            let explanation = Self.failureExplanation(for: shortcut, osStatus: osStatus)
            self.status = .failed(shortcut: shortcut, osStatus: osStatus, explanation: explanation)
        }
    }

    public func unregisterCurrentHotKey() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        status = .unregistered
    }

    private func installHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        var handlerRef: EventHandlerRef?
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, _ -> OSStatus in
                Task { @MainActor in
                    GlobalHotKeyManager.activeInstance?.handleCarbonHotKeyPressed()
                }
                return noErr
            },
            1,
            &eventType,
            nil,
            &handlerRef
        )
        if status == noErr {
            self.eventHandlerRef = handlerRef
        }
    }

    private func handleCarbonHotKeyPressed() {
        onTrigger?()
    }

    /// Provides honest, non-intrusive guidance about well-known macOS system shortcuts without altering system settings (§4.1).
    public static func systemConflictAdvisory(for shortcut: GlobalShortcut) -> String? {
        if shortcut.isDefaultControlSpace {
            return "macOS can use Control–Space to switch input sources (System Settings → Keyboard → Keyboard Shortcuts → Input Sources). If Control–Space switches your keyboard layout instead of opening the canvas, pick another shortcut here or adjust that macOS setting."
        }
        if shortcut.isCommandSpace {
            return "Command–Space is typically reserved by macOS for Spotlight Search. Choose another shortcut if Spotlight intercepts it."
        }
        return nil
    }

    private static func failureExplanation(for shortcut: GlobalShortcut, osStatus: OSStatus) -> String {
        let label = KeyCodeTranslator.displayString(for: shortcut)
        if shortcut.isDefaultControlSpace {
            return "Could not register \(label) (error \(osStatus)). macOS may already assign Control–Space to Input Source switching in System Settings → Keyboard → Keyboard Shortcuts. Choose a different shortcut or free it in System Settings."
        }
        if shortcut.isCommandSpace {
            return "Could not register \(label) (error \(osStatus)). Command–Space is usually reserved by macOS Spotlight. Choose another shortcut."
        }
        return "Could not register \(label) (error \(osStatus)). Another system shortcut or application may already claim it. Please record a different shortcut."
    }
}

// MARK: - Key Code Translation & Formatting

public enum KeyCodeTranslator {
    public static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var mask: UInt32 = 0
        if flags.contains(.control) { mask |= GlobalShortcut.controlMask }
        if flags.contains(.option)  { mask |= GlobalShortcut.optionMask }
        if flags.contains(.shift)   { mask |= GlobalShortcut.shiftMask }
        if flags.contains(.command) { mask |= GlobalShortcut.commandMask }
        return mask
    }

    public static func displayString(for shortcut: GlobalShortcut) -> String {
        var result = ""
        if shortcut.hasControl { result += "⌃" }
        if shortcut.hasOption  { result += "⌥" }
        if shortcut.hasShift   { result += "⇧" }
        if shortcut.hasCommand { result += "⌘" }
        result += keyName(for: CGKeyCode(shortcut.keyCode))
        return result
    }

    public static func accessibleDescription(for shortcut: GlobalShortcut) -> String {
        var parts: [String] = []
        if shortcut.hasControl { parts.append("Control") }
        if shortcut.hasOption  { parts.append("Option") }
        if shortcut.hasShift   { parts.append("Shift") }
        if shortcut.hasCommand { parts.append("Command") }
        parts.append(keyName(for: CGKeyCode(shortcut.keyCode)))
        return parts.joined(separator: " ")
    }

    public static func keyName(for keyCode: CGKeyCode) -> String {
        switch keyCode {
        case 49: return "Space"
        case 36: return "Return"
        case 76: return "Enter"
        case 48: return "Tab"
        case 51: return "Delete"
        case 117: return "Forward Delete"
        case 53: return "Escape"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        case 115: return "Home"
        case 119: return "End"
        case 116: return "Page Up"
        case 121: return "Page Down"
        case 122: return "F1"
        case 120: return "F2"
        case 99:  return "F3"
        case 118: return "F4"
        case 96:  return "F5"
        case 97:  return "F6"
        case 98:  return "F7"
        case 100: return "F8"
        case 101: return "F9"
        case 109: return "F10"
        case 103: return "F11"
        case 111: return "F12"
        default:
            let translated = translateUsingActiveLayout(keyCode: keyCode)
            if !translated.isEmpty {
                return translated.uppercased()
            }
            return "Key \(keyCode)"
        }
    }

    private static func translateUsingActiveLayout(keyCode: CGKeyCode) -> String {
        guard let inputSource = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let rawPtr = TISGetInputSourceProperty(inputSource, kTISPropertyUnicodeKeyLayoutData) else {
            return ""
        }
        let layoutData = unsafeBitCast(rawPtr, to: CFData.self)
        guard let bytePtr = CFDataGetBytePtr(layoutData) else { return "" }

        var deadKeyState: UInt32 = 0
        var actualLength = 0
        var chars = [UniChar](repeating: 0, count: 4)

        let status = bytePtr.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { layoutPtr in
            UCKeyTranslate(
                layoutPtr,
                keyCode,
                UInt16(kUCKeyActionDown),
                0,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState,
                chars.count,
                &actualLength,
                &chars
            )
        }

        guard status == noErr, actualLength > 0 else { return "" }
        return String(utf16CodeUnits: chars, count: actualLength)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

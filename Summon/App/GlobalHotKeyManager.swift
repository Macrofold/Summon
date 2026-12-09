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

/// Mac App Store & App Sandbox compatible global shortcut manager using Carbon `RegisterEventHotKey` (§4.1, `EXP08a`).
/// Registers BOTH `kEventHotKeyPressed` and `kEventHotKeyReleased` with duplicate-press suppression and a
/// `200 ms` missed-release watchdog so `550 ms` Hold-to-Peek works with zero Accessibility/Input Monitoring permissions.
@MainActor
@Observable
public final class GlobalHotKeyManager {
    public private(set) var status: HotKeyRegistrationStatus = .unregistered
    public private(set) var conflictAdvisory: String?
    public private(set) var peekStatus: HotKeyRegistrationStatus = .unregistered

    @ObservationIgnored nonisolated(unsafe) private var mainHotKeyRef: EventHotKeyRef?
    @ObservationIgnored nonisolated(unsafe) private var peekHotKeyRef: EventHotKeyRef?
    @ObservationIgnored nonisolated(unsafe) private var eventHandlerRef: EventHandlerRef?

    @ObservationIgnored private var mainShortcut: GlobalShortcut?
    @ObservationIgnored private var peekShortcut: GlobalShortcut?

    @ObservationIgnored private var onMainPressed: (() -> Void)?
    @ObservationIgnored private var onMainReleased: (() -> Void)?
    @ObservationIgnored private var onPeekPressed: (() -> Void)?
    @ObservationIgnored private var onPeekReleased: (() -> Void)?

    @ObservationIgnored private var isMainHotKeyDown = false
    @ObservationIgnored private var isPeekHotKeyDown = false
    @ObservationIgnored private var isSuspendedForRecording = false
    @ObservationIgnored private var releaseWatchdogTask: Task<Void, Never>?
    @ObservationIgnored private var releaseWatchdogGeneration: UInt64 = 0

    private static let hotKeySignature = OSType(0x53554D4E) // 'SUMN'
    private static let mainHotKeyId: UInt32 = 1
    private static let peekHotKeyId: UInt32 = 2

    /// Weak reference holder bridging the `@convention(c)` Carbon event callback safely to `@MainActor`.
    private static weak var activeInstance: GlobalHotKeyManager?

    public init() {
        Self.activeInstance = self
    }

    deinit {
        if let ref = mainHotKeyRef {
            UnregisterEventHotKey(ref)
        }
        if let ref = peekHotKeyRef {
            UnregisterEventHotKey(ref)
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }

    /// Backwards-compatible registration overload (press-only).
    public func register(shortcut: GlobalShortcut, onTrigger: @escaping () -> Void) {
        register(shortcut: shortcut, onPressed: onTrigger, onReleased: nil)
    }

    /// Registers the primary global hotkey with both press and release callbacks (`EXP08a` Hold-to-Peek).
    public func register(
        shortcut: GlobalShortcut,
        onPressed: @escaping () -> Void,
        onReleased: (() -> Void)?
    ) {
        self.onMainPressed = onPressed
        self.onMainReleased = onReleased
        self.mainShortcut = shortcut
        Self.activeInstance = self

        unregisterMainHotKey()
        installHandlerIfNeeded()

        conflictAdvisory = Self.systemConflictAdvisory(for: shortcut)

        let hotKeyID = EventHotKeyID(signature: Self.hotKeySignature, id: Self.mainHotKeyId)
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
            self.mainHotKeyRef = ref
            self.status = .registered(shortcut)
        } else {
            self.mainHotKeyRef = nil
            let explanation = Self.failureExplanation(for: shortcut, osStatus: osStatus)
            self.status = .failed(shortcut: shortcut, osStatus: osStatus, explanation: explanation)
        }
    }

    /// Registers an optional dedicated Hold-to-Peek hotkey (0 ms immediate Peek on press, hide on release).
    public func registerDedicatedPeek(
        shortcut: GlobalShortcut?,
        onPressed: @escaping () -> Void,
        onReleased: @escaping () -> Void
    ) {
        self.onPeekPressed = onPressed
        self.onPeekReleased = onReleased
        self.peekShortcut = shortcut
        Self.activeInstance = self

        unregisterPeekHotKey()
        guard let shortcut else { return }
        installHandlerIfNeeded()

        let hotKeyID = EventHotKeyID(signature: Self.hotKeySignature, id: Self.peekHotKeyId)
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
            self.peekHotKeyRef = ref
            self.peekStatus = .registered(shortcut)
        } else {
            self.peekHotKeyRef = nil
            self.peekStatus = .failed(
                shortcut: shortcut,
                osStatus: osStatus,
                explanation: Self.failureExplanation(for: shortcut, osStatus: osStatus)
            )
        }
    }

    public func unregisterDedicatedPeek() {
        unregisterPeekHotKey()
    }

    public func unregisterCurrentHotKey() {
        isSuspendedForRecording = false
        unregisterMainHotKey()
        unregisterPeekHotKey()
        releaseWatchdogTask?.cancel()
        releaseWatchdogTask = nil
    }

    /// Temporarily unregisters active Carbon hotkeys while the Shortcut Recorder listens for a new keystroke
    /// so pressing the current shortcut does not summon the overlay and steal focus mid-recording.
    public func suspendForRecording() {
        guard !isSuspendedForRecording else { return }
        isSuspendedForRecording = true
        if let ref = mainHotKeyRef {
            UnregisterEventHotKey(ref)
            mainHotKeyRef = nil
        }
        if let ref = peekHotKeyRef {
            UnregisterEventHotKey(ref)
            peekHotKeyRef = nil
        }
        isMainHotKeyDown = false
        isPeekHotKeyDown = false
        releaseWatchdogTask?.cancel()
        releaseWatchdogTask = nil
    }

    /// Re-registers the previously active Carbon hotkeys when the Shortcut Recorder finishes or cancels.
    public func resumeAfterRecording() {
        guard isSuspendedForRecording else { return }
        isSuspendedForRecording = false
        if let shortcut = mainShortcut, let onPressed = onMainPressed {
            register(shortcut: shortcut, onPressed: onPressed, onReleased: onMainReleased)
        }
        if let peek = peekShortcut, let onPressed = onPeekPressed, let onReleased = onPeekReleased {
            registerDedicatedPeek(shortcut: peek, onPressed: onPressed, onReleased: onReleased)
        }
    }

    private func unregisterMainHotKey() {
        if let ref = mainHotKeyRef {
            UnregisterEventHotKey(ref)
            mainHotKeyRef = nil
        }
        isMainHotKeyDown = false
        status = .unregistered
    }

    private func unregisterPeekHotKey() {
        if let ref = peekHotKeyRef {
            UnregisterEventHotKey(ref)
            peekHotKeyRef = nil
        }
        isPeekHotKeyDown = false
        peekStatus = .unregistered
    }

    private func installHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }

        var eventTypes = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]

        var handlerRef: EventHandlerRef?
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, eventRef, _ -> OSStatus in
                guard let eventRef else { return noErr }
                let kind = GetEventKind(eventRef)
                var hotKeyID = EventHotKeyID()
                let paramErr = GetEventParameter(
                    eventRef,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                let resolvedId = (paramErr == noErr) ? hotKeyID.id : GlobalHotKeyManager.mainHotKeyId
                Task { @MainActor in
                    if kind == UInt32(kEventHotKeyPressed) {
                        GlobalHotKeyManager.activeInstance?.handleCarbonHotKeyPressed(id: resolvedId)
                    } else if kind == UInt32(kEventHotKeyReleased) {
                        GlobalHotKeyManager.activeInstance?.handleCarbonHotKeyReleased(id: resolvedId)
                    }
                }
                return noErr
            },
            eventTypes.count,
            &eventTypes,
            nil,
            &handlerRef
        )
        if status == noErr {
            self.eventHandlerRef = handlerRef
        }
    }

    private func handleCarbonHotKeyPressed(id: UInt32) {
        if id == Self.peekHotKeyId {
            guard !isPeekHotKeyDown else { return } // suppress OS key-repeat
            isPeekHotKeyDown = true
            startReleaseWatchdogIfNeeded()
            onPeekPressed?()
        } else {
            guard !isMainHotKeyDown else { return } // suppress OS key-repeat
            isMainHotKeyDown = true
            startReleaseWatchdogIfNeeded()
            onMainPressed?()
        }
    }

    private func handleCarbonHotKeyReleased(id: UInt32) {
        if id == Self.peekHotKeyId {
            guard isPeekHotKeyDown else { return }
            isPeekHotKeyDown = false
            stopReleaseWatchdogIfIdle()
            onPeekReleased?()
        } else {
            guard isMainHotKeyDown else { return }
            isMainHotKeyDown = false
            stopReleaseWatchdogIfIdle()
            onMainReleased?()
        }
    }

    /// 200 ms watchdog synthesizing release if macOS drops `kEventHotKeyReleased` across a Space transition.
    private func startReleaseWatchdogIfNeeded() {
        guard releaseWatchdogTask == nil else { return }
        releaseWatchdogGeneration &+= 1
        let gen = releaseWatchdogGeneration
        releaseWatchdogTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard !Task.isCancelled, let self else { break }
                if !self.isMainHotKeyDown && !self.isPeekHotKeyDown {
                    break
                }
                if self.isMainHotKeyDown, let sc = self.mainShortcut, !Self.isShortcutPhysicallyHeld(sc) {
                    self.handleCarbonHotKeyReleased(id: Self.mainHotKeyId)
                }
                if self.isPeekHotKeyDown, let sc = self.peekShortcut, !Self.isShortcutPhysicallyHeld(sc) {
                    self.handleCarbonHotKeyReleased(id: Self.peekHotKeyId)
                }
            }
            if let self, self.releaseWatchdogGeneration == gen {
                self.releaseWatchdogTask = nil
            }
        }
    }

    private func stopReleaseWatchdogIfIdle() {
        if !isMainHotKeyDown && !isPeekHotKeyDown {
            releaseWatchdogTask?.cancel()
            releaseWatchdogTask = nil
        }
    }

    private static func isShortcutPhysicallyHeld(_ shortcut: GlobalShortcut) -> Bool {
        let keyDown = CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(shortcut.keyCode))
        if keyDown { return true }
        let mods = NSEvent.modifierFlags
        let carbon = KeyCodeTranslator.carbonModifiers(from: mods)
        // Stay held as long as required modifier keys remain physically depressed (supports releasing Space before Ctrl)
        return shortcut.carbonModifiers != 0 && (carbon & shortcut.carbonModifiers) == shortcut.carbonModifiers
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
        var parts: [String] = []
        if shortcut.carbonModifiers & GlobalShortcut.controlMask != 0 { parts.append("⌃") }
        if shortcut.carbonModifiers & GlobalShortcut.optionMask  != 0 { parts.append("⌥") }
        if shortcut.carbonModifiers & GlobalShortcut.shiftMask   != 0 { parts.append("⇧") }
        if shortcut.carbonModifiers & GlobalShortcut.commandMask != 0 { parts.append("⌘") }
        parts.append(keyName(for: shortcut.keyCode))
        return parts.joined()
    }

    public static func accessibleDescription(for shortcut: GlobalShortcut) -> String {
        var parts: [String] = []
        if shortcut.carbonModifiers & GlobalShortcut.controlMask != 0 { parts.append("Control") }
        if shortcut.carbonModifiers & GlobalShortcut.optionMask  != 0 { parts.append("Option") }
        if shortcut.carbonModifiers & GlobalShortcut.shiftMask   != 0 { parts.append("Shift") }
        if shortcut.carbonModifiers & GlobalShortcut.commandMask != 0 { parts.append("Command") }
        parts.append(keyName(for: shortcut.keyCode))
        return parts.joined(separator: " ")
    }

    public static func keyName(for keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_Space: return "Space"
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Delete: return "⌫"
        case kVK_Escape: return "⎋"
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_ANSI_Grave: return "`"
        case kVK_ANSI_Minus: return "-"
        case kVK_ANSI_Equal: return "="
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Backslash: return "\\"
        case kVK_ANSI_Semicolon: return ";"
        case kVK_ANSI_Quote: return "'"
        case kVK_ANSI_Comma: return ","
        case kVK_ANSI_Period: return "."
        case kVK_ANSI_Slash: return "/"
        case kVK_F1: return "F1"
        case kVK_F2: return "F2"
        case kVK_F3: return "F3"
        case kVK_F4: return "F4"
        case kVK_F5: return "F5"
        case kVK_F6: return "F6"
        case kVK_F7: return "F7"
        case kVK_F8: return "F8"
        case kVK_F9: return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        default: return "Key\(keyCode)"
        }
    }
}

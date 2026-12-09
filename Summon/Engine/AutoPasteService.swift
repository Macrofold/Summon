import Foundation
import AppKit
#if DIRECT_DISTRIBUTION
import ApplicationServices
import Carbon
#endif

/// Handles optional automatic pasting (⌘V) into the previously active app after copying a snippet.
///
/// Architecture note:
/// - In the **Mac App Store** target (`Summon`, App-Sandboxed), `DIRECT_DISTRIBUTION` is NOT defined,
///   so zero Accessibility or CGEvent injection code is compiled into the App Store binary.
/// - In the **Direct / Local** target (`SummonDirect`, non-sandboxed), `DIRECT_DISTRIBUTION` enables
///   native Accessibility-backed `⌘V` synthesis via `.cghidEventTap` after restoring focus to the target application.
@MainActor
public enum AutoPasteService {
    public static var isSupportedInBuild: Bool {
        #if DIRECT_DISTRIBUTION
        return true
        #else
        return false
        #endif
    }

    public static var hasAccessibilityPermission: Bool {
        #if DIRECT_DISTRIBUTION
        // Use AXIsProcessTrusted() directly; CGPreflightPostEventAccess() checks Input Monitoring
        // and frequently returns false even when Accessibility is granted on macOS 15 Sequoia.
        return AXIsProcessTrusted()
        #else
        return false
        #endif
    }

    /// True ONLY when this build supports Auto-Paste (`SummonDirect`) AND macOS Accessibility
    /// permission is currently granted. Checking this never triggers an OS permission prompt.
    public static var canAutoPasteNow: Bool {
        isSupportedInBuild && hasAccessibilityPermission
    }

    /// True ONLY when Auto-Paste is supported, turned on in Settings, AND Accessibility permission
    /// is currently granted. Never prompts for Accessibility.
    public static func isAutoPasteActive(settingEnabled: Bool) -> Bool {
        canAutoPasteNow && settingEnabled
    }

    /// Triggers macOS's native Accessibility permission dialog and optionally opens Privacy & Security → Accessibility.
    /// Call ONLY from explicit user-initiated setup buttons (Settings, HUD pill, Onboarding) — never implicitly on copy.
    public static func requestAccessibilityPermission(openSystemSettings: Bool = true) {
        #if DIRECT_DISTRIBUTION
        let promptKey = "AXTrustedCheckOptionPrompt" as CFString
        let options = [promptKey: kCFBooleanTrue!] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)

        if openSystemSettings,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }

    /// Waits briefly for `targetApp` to reclaim key focus after overlay dismissal, then synthesizes `⌘V`
    /// so the copied plain text lands directly in whatever text input has cursor focus underneath.
    public static func pasteIntoPreviousApp(_ targetApp: NSRunningApplication?) {
        #if DIRECT_DISTRIBUTION
        guard hasAccessibilityPermission else { return }
        let targetPid = targetApp?.processIdentifier

        Task { @MainActor in
            // Wait up to 260 ms for the previous app to be frontmost; abort safely if another app took focus.
            if let targetPid {
                let deadline = ContinuousClock.now + .milliseconds(260)
                while NSWorkspace.shared.frontmostApplication?.processIdentifier != targetPid,
                      ContinuousClock.now < deadline {
                    try? await Task.sleep(nanoseconds: 15_000_000)
                }
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == targetPid else {
                    return
                }
            }
            // Wait for WindowServer to transfer key-window focus back from our non-activating NSPanel
            // into the underlying AppKit / Electron / Chromium text input before synthesizing ⌘V.
            try? await Task.sleep(nanoseconds: 120_000_000)
            if let targetPid,
               NSWorkspace.shared.frontmostApplication?.processIdentifier != targetPid {
                return
            }
            await postCommandV()
        }
        #endif
    }

    #if DIRECT_DISTRIBUTION
    private static func postCommandV() async {
        let keyCode = virtualKeyCodeForV()
        let cmdKeyCode: CGKeyCode = 55 // kVK_Command

        // Include Left-Command device flag (0x000008 = NX_DEVICELCMDKEYMASK) required by Chromium/Electron & AppKit apps
        let cmdFlag = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x000008)

        let source = CGEventSource(stateID: .hidSystemState) ?? CGEventSource(stateID: .combinedSessionState)
        source?.setLocalEventsFilterDuringSuppressionState(
            [.permitLocalMouseEvents, .permitSystemDefinedEvents],
            state: .eventSuppressionStateSuppressionInterval
        )

        guard let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: cmdKeyCode, keyDown: true),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false),
              let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: cmdKeyCode, keyDown: false) else {
            return
        }

        cmdDown.flags = cmdFlag
        keyDown.flags = cmdFlag
        keyUp.flags = cmdFlag
        cmdUp.flags = []

        cmdDown.post(tap: .cghidEventTap)
        try? await Task.sleep(nanoseconds: 8_000_000)
        keyDown.post(tap: .cghidEventTap)
        try? await Task.sleep(nanoseconds: 14_000_000)
        keyUp.post(tap: .cghidEventTap)
        try? await Task.sleep(nanoseconds: 8_000_000)
        cmdUp.post(tap: .cghidEventTap)
    }

    /// Resolves the physical virtual keycode for `'v'` on the active keyboard layout (supports QWERTY, Dvorak, Colemak, AZERTY).
    private static func virtualKeyCodeForV() -> CGKeyCode {
        let qwertyV: CGKeyCode = 9 // kVK_ANSI_V
        guard let inputSource = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let rawPtr = TISGetInputSourceProperty(inputSource, kTISPropertyUnicodeKeyLayoutData) else {
            return qwertyV
        }
        let layoutData = unsafeBitCast(rawPtr, to: CFData.self)
        guard let bytePtr = CFDataGetBytePtr(layoutData) else { return qwertyV }

        if translate(keyCode: qwertyV, layoutBytes: bytePtr) == "v" {
            return qwertyV
        }

        for code: UInt16 in 0..<50 {
            if translate(keyCode: code, layoutBytes: bytePtr) == "v" {
                return code
            }
        }
        return qwertyV
    }

    private static func translate(keyCode: CGKeyCode, layoutBytes: UnsafePointer<UInt8>) -> String {
        var deadKeyState: UInt32 = 0
        var actualLength = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let status = layoutBytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { layoutPtr in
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
        return String(utf16CodeUnits: chars, count: actualLength).lowercased()
    }
    #endif
}

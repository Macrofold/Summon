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
///   native Accessibility-backed `⌘V` synthesis via `.cgSessionEventTap` after restoring focus to the target application.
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

    /// Triggers macOS's native Accessibility permission dialog and opens Privacy & Security → Accessibility.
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

    /// Waits briefly for `targetApp` to become frontmost after overlay dismissal, then synthesizes `⌘V`
    /// so the copied plain text lands directly in whatever text input has cursor focus underneath.
    public static func pasteIntoPreviousApp(_ targetApp: NSRunningApplication?) {
        #if DIRECT_DISTRIBUTION
        guard hasAccessibilityPermission else { return }
        let targetPid = targetApp?.processIdentifier

        Task { @MainActor in
            // Wait up to 240 ms for the previous app to finish reactivating after overlay dismissal
            if let targetPid {
                let deadline = ContinuousClock.now + .milliseconds(240)
                while NSWorkspace.shared.frontmostApplication?.processIdentifier != targetPid,
                      ContinuousClock.now < deadline {
                    try? await Task.sleep(nanoseconds: 15_000_000)
                }
            }
            // Brief settle so AppKit, Electron (Antigravity/VS Code/Slack), and Chrome text inputs accept ⌘V reliably
            try? await Task.sleep(nanoseconds: 70_000_000)
            await postCommandV()
        }
        #endif
    }

    #if DIRECT_DISTRIBUTION
    private static func postCommandV() async {
        let keyCode = virtualKeyCodeForV()

        // Include Left-Command device flag (0x000008 = NX_DEVICELCMDKEYMASK) required by Chromium/Electron & AppKit apps
        let cmdFlag = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x000008)

        let source = CGEventSource(stateID: .combinedSessionState)
        source?.setLocalEventsFilterDuringSuppressionState(
            [.permitLocalMouseEvents, .permitSystemDefinedEvents],
            state: .eventSuppressionStateSuppressionInterval
        )

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return
        }

        keyDown.flags = cmdFlag
        keyUp.flags = cmdFlag

        keyDown.post(tap: .cgSessionEventTap)
        try? await Task.sleep(nanoseconds: 12_000_000)
        keyUp.post(tap: .cgSessionEventTap)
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

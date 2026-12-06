# Project Plan: Unified Local Storage Across Mac App Store & Direct Builds (macOS App Group)

| Status | Current progress | Last updated |
| --- | --- | --- |
| In progress | Implementation, Release `-O` unit tests, automated App Store pre-flight and live unsigned Direct lock checks are complete; live signed cross-app verification (`STO02`) remains open pending an Apple Developer `TEAM_ID`. | 2026-12-04 00:56 EST |

- **Owner:** Engineering
- **Applies To:** `Summon` (Mac App Store, App-Sandboxed) & `SummonDirect` (Direct / Auto-Paste, Non-Sandboxed)
- **Target Release:** v1.0 (Pre-Submission)

## Maintained records

- Implementation & verification tracker: [Storage & Unification Tracker](../maintainers/storage-and-unification.md) (`STO01` complete; `STO02` open)
- Canonical behavior spec: [Local Storage & Unification](../features/storage/local-storage-and-unification.md)
- Revisitable policy: [`RP01` — Single-file JSON vs. SQLite WAL](../maintainers/revisitable-policies.md#rp01--single-file-atomic-json-storejson-vs-sqlite-wal)

---

## 1. Problem Statement & Goal

Today, `Summon` ships as two targets from the same codebase (`project.yml`):

| Target | Bundle ID | App Sandbox | Current `store.json` Location |
| --- | --- | --- | --- |
| `Summon` (Mac App Store) | `com.summon.app` | **ON** (`true`) | `~/Library/Containers/com.summon.app/Data/Library/Application Support/Summon/` |
| `SummonDirect` (Direct / Auto-Paste) | `com.summon.direct` | **OFF** (`false`) | `~/Library/Application Support/Summon/` |

Because macOS redirects `FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)` inside the sandbox container for `Summon` while keeping it uncontainerized for `SummonDirect`, **a user who switches between the Mac App Store build and the Direct build loses visibility of their profiles, cards, and label images.**

### Goal
Unify storage so **both signed builds automatically read and write the exact same local directory**:

```text
~/Library/Group Containers/<TEAM_ID>.com.summon.shared/Summon/
├── store.json
├── store.json.bak
├── .summon.lock
└── assets/
    └── <sha256>.png
```

### Non-Goals (Explicitly Out of Scope for This Project)
- **Do NOT replace `store.json` with SQLite yet.** Single-file atomic JSON with off-main-thread serial writes is already fast (`< 1 ms` for typical workspaces, tested at 3,000 cards) and keeps v1.0 simple. See [Section 9](#9-future-phase-2-evolving-beyond-storejson) for when to migrate to SQLite WAL later.
- **Do NOT add CloudKit / iCloud sync in this task.** This plan is strictly local, zero-network unification on a single Mac.
- **Do NOT break unsigned local/CI builds (`CODE_SIGN_IDENTITY="-"`).** Unsigned dev builds and `SummonTests` must keep working seamlessly by falling back cleanly to `Application Support/Summon/`.

---

## 2. Architecture Overview

```mermaid
flowchart TD
    A["App Launch (Summon or SummonDirect)"] --> B["StorageLocationResolver.resolveBaseDirectory()"]
    B --> C{"Info.plist SummonAppGroupIdentifier\nhas 10-char Apple Team ID prefix\nAND containerURL is writable?"}
    C -- "Yes (Signed Apple Dev / MAS / Dev ID)" --> D["~/Library/Group Containers/&lt;TEAM_ID&gt;.com.summon.shared/Summon/"]
    C -- "No (Unsigned ad-hoc local / CI)" --> E["Fallback: Application Support/Summon/"]
    D --> F{"store.json missing in App Group\nAND legacy store.json exists?"}
    F -- "Yes" --> G["One-time atomic copy:\nassets/ + store.json.bak + store.json\n+ write .migrated marker in legacy dir"]
    F -- "No" --> H["Proceed with existing store"]
    G --> H
    E --> H
    H --> I["SingleInstanceLock.acquire(in: baseDirectory)"]
    I -- "Locked by other Summon build" --> J["Show friendly alert & quit cleanly\n(prevents dual-write corruption)"]
    I -- "Lock acquired" --> K["CanvasStorePersistence(baseDirectory:)\n+ ImageAssetStore(baseDirectory:)"]
```

### Why This Works Automatically for Images Too
In `Summon/Persistence/CanvasStore.swift` (around line 172), `ImageAssetStore` already derives its directory from `persistence.baseDirectory`:
```swift
self.imageStore = imageStore ?? ImageAssetStore(baseDirectory: persistence.baseDirectory)
```
Therefore, unifying `CanvasStorePersistence.baseDirectory` automatically unifies `store.json`, `store.json.bak`, AND `assets/*.png` in one place.

---

## 3. Crucial macOS App Group Rules (Read Before Coding!)

macOS App Groups behave differently from iOS App Groups. Read these four rules carefully to avoid common pitfalls:

1. **Naming format on macOS:** App Group IDs **must** start with your 10-character Apple Developer Team ID followed by a dot:
   - Correct: `ABCDE12345.com.summon.shared`
   - In Xcode / `.entitlements` / `Info.plist`: `$(TeamIdentifierPrefix)com.summon.shared`
   - **GOTCHA:** `$(TeamIdentifierPrefix)` **already includes the trailing dot** (`ABCDE12345.`). Do **NOT** write `$(TeamIdentifierPrefix).com.summon.shared` (that produces a broken double dot `..`!).
   - **GOTCHA:** Do **NOT** use the iOS-style `group.com.summon.shared` prefix without `$(TeamIdentifierPrefix)` on macOS—sandboxed macOS apps reject non-TeamID-prefixed group containers.
2. **No Apple Developer Portal registration needed for macOS:** Unlike iOS, macOS validates App Groups dynamically at runtime by verifying that the cryptographic Team ID in the binary's code signature matches the prefix of the requested App Group entitlement. Both `Summon` and `SummonDirect` just need to be signed by the **same Apple Developer Team**.
3. **Always write-probe `containerURL`:** On macOS, `FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:)` can sometimes return a non-nil `URL` even if entitlements or signatures are invalid—only to fail when you try to write! Always verify the directory can actually be created/written before trusting it.
4. **Unsigned ad-hoc builds (`CODE_SIGN_IDENTITY="-"`):** Ad-hoc builds have an empty `$(TeamIdentifierPrefix)`. If `com.apple.security.application-groups` is embedded with an un-prefixed string (`com.summon.shared`) in a sandboxed ad-hoc build, macOS may deny container access or reject the signature. We solve this cleanly by keeping separate unsigned-preflight vs signed entitlements (see Step 1 & Step 3 below).

---

## 4. Prerequisites (Before Final Signed Testing)

1. Enroll in the **Apple Developer Program** and sign in under **Xcode → Settings → Accounts**.
2. Find your 10-character **Team ID** at https://developer.apple.com/account → **Membership details** (e.g., `ABCDE12345`).
3. Confirm `xcodegen` is installed (`xcodegen --version`).

*(Note: All unit tests and code changes in Steps 1–7 can be written and tested **before** you have a Team ID; only the final live signed cross-app test in Section 7.2 requires a real Team ID.)*

---

## 5. Step-by-Step Implementation Plan

### Step 1 — Add Shared App Group Entitlements (Signed + Unsigned-Safe)

Create/update the entitlement files under `Summon/Resources/`:

1. **Keep existing unsigned-safe files OR split cleanly for CI/preflight:**
   The cleanest zero-friction setup for `project.yml` + CLI scripts:
   - Keep `Summon/Resources/Summon.entitlements` (signed Mac App Store — **includes App Group**):
     ```xml
     <?xml version="1.0" encoding="UTF-8"?>
     <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
     <plist version="1.0">
     <dict>
     	<key>com.apple.security.app-sandbox</key>
     	<true/>
     	<key>com.apple.security.application-groups</key>
     	<array>
     		<string>$(TeamIdentifierPrefix)com.summon.shared</string>
     	</array>
     	<key>com.apple.security.files.user-selected.read-only</key>
     	<true/>
     	<key>com.apple.security.network.client</key>
     	<true/>
     </dict>
     </plist>
     ```
   - Update `Summon/Resources/SummonDirect.entitlements` (signed Direct / Developer ID — **includes the EXACT same App Group**):
     ```xml
     <?xml version="1.0" encoding="UTF-8"?>
     <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
     <plist version="1.0">
     <dict>
     	<key>com.apple.security.app-sandbox</key>
     	<false/>
     	<key>com.apple.security.application-groups</key>
     	<array>
     		<string>$(TeamIdentifierPrefix)com.summon.shared</string>
     	</array>
     </dict>
     </plist>
     ```
   - Create two tiny unsigned-CI fallback entitlements files so `CODE_SIGN_IDENTITY="-"` preflight scripts (`scripts/verify_app_store_ready.sh` and `scripts/build_direct.sh`) never embed an invalid empty-prefix App Group entitlement when no `DEVELOPMENT_TEAM` is supplied:
     - `Summon/Resources/Summon.unsigned.entitlements` (exact copy of current `Summon.entitlements` *without* `com.apple.security.application-groups`).
     - `Summon/Resources/SummonDirect.unsigned.entitlements` (exact copy of current `SummonDirect.entitlements` *without* `com.apple.security.application-groups`).

2. **Exclude the new `.entitlements` files from `sources:` in `project.yml`:**
   In `project.yml`, under BOTH `targets.Summon.sources.excludes` and `targets.SummonDirect.sources.excludes`, add:
   ```yaml
   - "Resources/Summon.unsigned.entitlements"
   - "Resources/SummonDirect.unsigned.entitlements"
   ```
   *(XcodeGen otherwise copies `.entitlements` files into the app bundle's `Resources/` folder if not excluded.)*

---

### Step 2 — Expose the Expanded App Group ID in `Info.plist`

Edit `Summon/Resources/Info.plist` and add the following key inside the root `<dict>`:

```xml
	<key>SummonAppGroupIdentifier</key>
	<string>$(TeamIdentifierPrefix)com.summon.shared</string>
```

**Why:** Instead of hardcoding a Team ID in Swift source code, Xcode automatically expands `$(TeamIdentifierPrefix)` at build time:
- Signed with Team `ABCDE12345` → `"ABCDE12345.com.summon.shared"`
- Unsigned local build → `"com.summon.shared"` (detected as un-prefixed at runtime → safe fallback).

---

### Step 3 — Create `Summon/Persistence/StorageLocationResolver.swift`

Create a new file `Summon/Persistence/StorageLocationResolver.swift`. This isolates **all** directory selection, writability probing, and crash-safe one-time legacy migration into a small, 100% unit-testable module (with dependency-injected `FileManager`, `Bundle`, and path overrides so tests never touch the real `~/Library`).

```swift
import Foundation

public enum StorageBackingKind: Equatable, Sendable {
    case sharedAppGroup(groupId: String)
    case localApplicationSupport
    case customDirectory

    public var displayName: String {
        switch self {
        case .sharedAppGroup:
            return "Shared App Group (Unified)"
        case .localApplicationSupport:
            return "Local App Container"
        case .customDirectory:
            return "Custom Directory"
        }
    }
}

public struct ResolvedStorageLocation: Equatable, Sendable {
    public let baseDirectory: URL
    public let backingKind: StorageBackingKind
    public let migratedFromLegacyPath: String?
}

/// Resolves the canonical local storage directory for Summon (both Mac App Store and Direct builds).
///
/// Resolution order:
/// 1. Explicit `overrideDirectory` (used by unit tests).
/// 2. Signed macOS App Group container (`~/Library/Group Containers/<TEAM_ID>.com.summon.shared/Summon/`),
///    verified to have a valid 10-character Apple Team ID prefix AND verified writable.
/// 3. Fallback to `Application Support/Summon/` (unsigned local dev builds / CI).
///
/// When resolving into a fresh App Group container for the first time, performs a safe one-time copy
/// of any existing legacy `store.json`, `store.json.bak`, and `assets/` from `Application Support/Summon/`
/// without deleting the legacy directory (leaving a `.migrated-to-app-group` marker for safety).
public enum StorageLocationResolver {
    public static let appGroupInfoPlistKey = "SummonAppGroupIdentifier"
    public static let subdirectoryName = "Summon"
    public static let migrationMarkerFilename = ".migrated-to-app-group"

    /// Validates that a macOS App Group identifier begins with a real 10-char uppercase alphanumeric Team ID + `.`.
    public static func isValidMacOSAppGroupIdentifier(_ candidate: String?) -> Bool {
        guard let candidate, !candidate.isEmpty else { return false }
        let parts = candidate.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        let teamPrefix = parts[0]
        let groupSuffix = parts[1]
        guard teamPrefix.count == 10, !groupSuffix.isEmpty else { return false }
        return teamPrefix.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 48 && scalar.value <= 57) // 0-9
                || (scalar.value >= 65 && scalar.value <= 90) // A-Z
        }
    }

    /// Resolves storage directory and runs one-time migration from legacy Application Support if applicable.
    public static func resolve(
        overrideDirectory: URL? = nil,
        bundle: Bundle = .main,
        fileManager: FileManager = .default,
        containerURLProvider: ((String) -> URL?)? = nil,
        legacyDirectoryOverride: URL? = nil
    ) -> ResolvedStorageLocation {
        if let overrideDirectory {
            return ResolvedStorageLocation(
                baseDirectory: overrideDirectory,
                backingKind: .customDirectory,
                migratedFromLegacyPath: nil
            )
        }

        let legacyDir = legacyDirectoryOverride ?? defaultApplicationSupportDirectory(using: fileManager)
        let configuredGroupId = bundle.object(forInfoDictionaryKey: appGroupInfoPlistKey) as? String

        if isValidMacOSAppGroupIdentifier(configuredGroupId),
           let groupId = configuredGroupId {
            let provider = containerURLProvider ?? { id in
                fileManager.containerURL(forSecurityApplicationGroupIdentifier: id)
            }
            if let groupRoot = provider(groupId) {
                let sharedBase = groupRoot.appendingPathComponent(subdirectoryName, isDirectory: true)
                if isDirectoryWritable(sharedBase, using: fileManager) {
                    let migratedSource = migrateLegacyDataIfNeeded(
                        from: legacyDir,
                        to: sharedBase,
                        using: fileManager
                    )
                    return ResolvedStorageLocation(
                        baseDirectory: sharedBase,
                        backingKind: .sharedAppGroup(groupId: groupId),
                        migratedFromLegacyPath: migratedSource
                    )
                }
            }
        }

        return ResolvedStorageLocation(
            baseDirectory: legacyDir,
            backingKind: .localApplicationSupport,
            migratedFromLegacyPath: nil
        )
    }

    public static func defaultApplicationSupportDirectory(using fm: FileManager = .default) -> URL {
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return appSupport.appendingPathComponent(subdirectoryName, isDirectory: true)
    }

    /// Ensures `directory` exists (with 0700 perms) and verifies write access with an atomic probe file.
    private static func isDirectoryWritable(_ directory: URL, using fm: FileManager) -> Bool {
        do {
            if !fm.fileExists(atPath: directory.path) {
                try fm.createDirectory(
                    at: directory,
                    withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
            }
            let probe = directory.appendingPathComponent(".write-probe-\(UUID().uuidString)")
            guard fm.createFile(atPath: probe.path, contents: Data(), attributes: [.posixPermissions: 0o600]) else {
                return false
            }
            try? fm.removeItem(at: probe)
            return true
        } catch {
            return false
        }
    }

    /// Crash-safe one-time migration from `legacyDir` into `destinationDir`.
    /// Runs ONLY when `destinationDir/store.json` does not exist yet and `legacyDir/store.json` does exist.
    /// Copies assets first, then backup, then atomically commits `store.json`, leaving the legacy folder intact.
    @discardableResult
    public static func migrateLegacyDataIfNeeded(
        from legacyDir: URL,
        to destinationDir: URL,
        using fm: FileManager = .default
    ) -> String? {
        let legacyResolved = legacyDir.standardizedFileURL.resolvingSymlinksInPath()
        let destResolved = destinationDir.standardizedFileURL.resolvingSymlinksInPath()
        guard legacyResolved != destResolved else { return nil }

        let destStore = destinationDir.appendingPathComponent("store.json", isDirectory: false)
        let legacyStore = legacyDir.appendingPathComponent("store.json", isDirectory: false)
        let markerFile = legacyDir.appendingPathComponent(migrationMarkerFilename, isDirectory: false)

        // Never overwrite an already-populated shared store; never re-run if already migrated.
        guard !fm.fileExists(atPath: destStore.path),
              fm.fileExists(atPath: legacyStore.path),
              !fm.fileExists(atPath: markerFile.path) else {
            return nil
        }

        // Verify the legacy store is readable & decodable before copying it over
        guard let storeData = try? Data(contentsOf: legacyStore),
              !storeData.isEmpty else {
            return nil
        }

        do {
            try fm.createDirectory(
                at: destinationDir,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )

            // 1. Copy SHA-256 label image assets first so cards never reference missing images
            let legacyAssets = legacyDir.appendingPathComponent("assets", isDirectory: true)
            let destAssets = destinationDir.appendingPathComponent("assets", isDirectory: true)
            if fm.fileExists(atPath: legacyAssets.path) {
                try fm.createDirectory(
                    at: destAssets,
                    withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
                let files = try fm.contentsOfDirectory(
                    at: legacyAssets,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles]
                )
                for file in files {
                    let target = destAssets.appendingPathComponent(file.lastPathComponent, isDirectory: false)
                    if !fm.fileExists(atPath: target.path) {
                        try fm.copyItem(at: file, to: target)
                        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
                    }
                }
            }

            // 2. Copy backup file if present
            let legacyBackup = legacyDir.appendingPathComponent("store.json.bak", isDirectory: false)
            let destBackup = destinationDir.appendingPathComponent("store.json.bak", isDirectory: false)
            if fm.fileExists(atPath: legacyBackup.path), !fm.fileExists(atPath: destBackup.path) {
                try? fm.copyItem(at: legacyBackup, to: destBackup)
                try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destBackup.path)
            }

            // 3. Atomically write store.json (temp -> fsync -> replaceItemAt) so a crash mid-migration never leaves partial JSON
            let tempStore = destinationDir.appendingPathComponent(".migrate.\(UUID().uuidString).tmp", isDirectory: false)
            defer {
                if fm.fileExists(atPath: tempStore.path) {
                    try? fm.removeItem(at: tempStore)
                }
            }
            guard fm.createFile(atPath: tempStore.path, contents: storeData, attributes: [.posixPermissions: 0o600]) else {
                return nil
            }
            let handle = try FileHandle(forWritingTo: tempStore)
            try handle.synchronize()
            try handle.close()

            _ = try fm.replaceItemAt(
                destStore,
                withItemAt: tempStore,
                backupItemName: nil,
                options: .usingNewMetadataOnly
            )
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destStore.path)

            // 4. Drop non-destructive marker in legacy directory so rollback remains possible
            let markerBody = Data("Migrated to \(destinationDir.path) at \(ISO8601DateFormatter().string(from: Date()))\n".utf8)
            fm.createFile(atPath: markerFile.path, contents: markerBody, attributes: [.posixPermissions: 0o600])

            return legacyDir.path
        } catch {
            return nil
        }
    }
}
```

---

### Step 4 — Create `Summon/Persistence/SingleInstanceLock.swift` (Prevents Dual-App Corruption!)

Because `Summon.app` and `Summon Direct.app` have **different Bundle IDs**, macOS allows a user to accidentally launch **both** at the same time. Once both share the same `store.json`, simultaneous writes from two processes would cause last-writer-wins data loss (and global hotkey conflicts).

Create `Summon/Persistence/SingleInstanceLock.swift` using a non-blocking POSIX `flock(fd, LOCK_EX | LOCK_NB)` on `<baseDirectory>/.summon.lock`. Because the OS kernel automatically releases `flock` if a process crashes (`SIGKILL` / power loss), it can **never** leave a stale lock file behind!

```swift
import Foundation
import Darwin

/// Process-level advisory file lock preventing `Summon` (App Store) and `Summon Direct`
/// from simultaneously mutating the same unified `store.json`.
///
/// Uses kernel-managed POSIX `flock(LOCK_EX | LOCK_NB)`, which is automatically released
/// by macOS even if the owning process terminates abnormally.
public final class SingleInstanceLock: @unchecked Sendable {
    public let lockFileURL: URL
    private var fileDescriptor: Int32 = -1

    public init(baseDirectory: URL) {
        self.lockFileURL = baseDirectory.appendingPathComponent(".summon.lock", isDirectory: false)
    }

    deinit {
        release()
    }

    /// Attempts to acquire the exclusive non-blocking lock.
    /// Returns `true` if acquired (safe to proceed), or `false` if another live Summon instance holds it.
    public func tryAcquire() -> Bool {
        guard fileDescriptor < 0 else { return true }

        let fm = FileManager.default
        let dir = lockFileURL.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(
                at: dir,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        }

        let fd = open(lockFileURL.path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard fd >= 0 else {
            // If we cannot open the lock file at all, fail open rather than blocking launch
            // (persistence errors will be surfaced normally by CanvasStorePersistence).
            return true
        }

        if flock(fd, LOCK_EX | LOCK_NB) == 0 {
            self.fileDescriptor = fd
            // Record current PID for debugging convenience
            ftruncate(fd, 0)
            let pidString = "\(ProcessInfo.processInfo.processIdentifier)\n"
            _ = pidString.withCString { ptr in
                write(fd, ptr, strlen(ptr))
            }
            return true
        } else {
            close(fd)
            return false
        }
    }

    public func release() {
        guard fileDescriptor >= 0 else { return }
        flock(fileDescriptor, LOCK_UN)
        close(fileDescriptor)
        fileDescriptor = -1
    }
}
```

---

### Step 5 — Wire `StorageLocationResolver`, `NSFileCoordinator`, and `SingleInstanceLock` into the App

1. **Update `Summon/Persistence/CanvasStorePersistence.swift`:**
   - Add `public let storageLocation: ResolvedStorageLocation` property.
   - Replace lines 31–41 (`init(baseDirectory:)`) with:
     ```swift
     public init(baseDirectory: URL? = nil) {
         let resolved = StorageLocationResolver.resolve(overrideDirectory: baseDirectory)
         self.storageLocation = resolved
         self.baseDirectory = resolved.baseDirectory
         self.storeFileURL = self.baseDirectory.appendingPathComponent("store.json", isDirectory: false)
         self.backupFileURL = self.baseDirectory.appendingPathComponent("store.json.bak", isDirectory: false)
     }
     ```
   - *(Recommended hardening)* Wrap file reads in `decodeSnapshot(from:)` and atomic writes in `performAtomicWrite(_:)` with `NSFileCoordinator(filePresenter: nil)` (`.reading` / `.forReplacing`) so any future App Group extension or widget never sees a half-replaced file.

2. **Update `Summon/App/SummonApp.swift` (`applicationDidFinishLaunching`):**
   - Add `private var instanceLock: SingleInstanceLock?` property on `AppDelegate`.
   - Right after `guard !isRunningUnitTests else { return }`, resolve persistence and acquire the lock **before** constructing `CanvasStore`:
     ```swift
     let persistence = CanvasStorePersistence()
     let lock = SingleInstanceLock(baseDirectory: persistence.baseDirectory)
     guard lock.tryAcquire() else {
         NSApp.activate(ignoringOtherApps: true)
         let alert = NSAlert()
         alert.alertStyle = .informational
         alert.messageText = "Summon is already running"
         alert.informativeText = "Another copy of Summon (for example, the App Store or Direct edition) is currently open and using the same workspace. Quit the other copy first to prevent conflicting edits."
         alert.addButton(withTitle: "Quit")
         alert.runModal()
         NSApp.terminate(nil)
         return
     }
     self.instanceLock = lock

     let store = CanvasStore(persistence: persistence)
     ```
   - In `applicationWillTerminate(_:)`, release the lock after flushing pending writes:
     ```swift
     _ = store?.flushPendingSave()
     instanceLock?.release()
     ```

3. **Update `Summon/Views/SettingsView.swift` (Privacy & Storage Tab):**
   Add two helpful read-only rows inside `privacyTab` so users and QA can verify at a glance which storage mode is active:
   - `LabeledContent("Storage Mode")` → `Text(store.persistence.storageLocation.backingKind.displayName)`
   - `LabeledContent("Workspace Folder")` → compact truncated path + **"Reveal in Finder"** button (`NSWorkspace.shared.activateFileViewerSelecting([store.persistence.storeFileURL])`)!

---

### Step 6 — Update Build & Verification Scripts

1. **`scripts/verify_app_store_ready.sh`:**
   - Because this script builds with unsigned ad-hoc signing (`CODE_SIGN_IDENTITY="-"`), pass the target-scoped unsigned fallback build setting (`SUMMON_ENTITLEMENTS_FILE`, wired to `CODE_SIGN_ENTITLEMENTS: "$(SUMMON_ENTITLEMENTS_FILE)"` on `Summon` and `SummonDirect` in `project.yml` so overrides never leak into SwiftPM dependency targets like `SwiftTerm`):
     ```bash
     SUMMON_ENTITLEMENTS_FILE=Summon/Resources/Summon.unsigned.entitlements
     ```
   - Add an explicit audit check verifying that `Summon/Resources/Summon.entitlements` AND `Summon/Resources/SummonDirect.entitlements` declare the **identical** `com.apple.security.application-groups` entry (`$(TeamIdentifierPrefix)com.summon.shared`) and that `Info.plist` contains `SummonAppGroupIdentifier`!

2. **`scripts/build_direct.sh`:**
   - Support an optional `--team-id <TEAM_ID>` flag!
   - When `--team-id` is **omitted** (unsigned local dev build): pass `CODE_SIGN_IDENTITY="-" SUMMON_ENTITLEMENTS_FILE=Summon/Resources/SummonDirect.unsigned.entitlements`.
   - When `--team-id <TEAM_ID>` is **provided** (signed Developer ID / unified App Group build): sign with `DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Automatic` using `SUMMON_ENTITLEMENTS_FILE=Summon/Resources/SummonDirect.entitlements` (which activates the shared App Group!).

3. **`scripts/release_app_store.sh`:**
   - Already passes `DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Automatic`, so `Summon/Resources/Summon.entitlements` will automatically expand `$(TeamIdentifierPrefix)com.summon.shared` to `<TEAM_ID>.com.summon.shared`!
   - Add a post-archive assertion verifying the archived binary's embedded entitlements actually contain `${TEAM_ID}.com.summon.shared`:
     ```bash
     codesign -d --entitlements :- "$ARCHIVE_PATH/Products/Applications/Summon.app" 2>&1 | grep -q "${TEAM_ID}.com.summon.shared"
     ```

4. **Update `APP_STORE_SUBMISSION.md`:**
   - Add `com.apple.security.application-groups` (`$(TeamIdentifierPrefix)com.summon.shared`) to the Minimal Entitlements audit row in Section 1.

5. **Regenerate the Xcode project:**
   ```bash
   xcodegen generate
   ```
   *(Required whenever adding new Swift files like `StorageLocationResolver.swift` and `SingleInstanceLock.swift` or modifying `project.yml`!)*

---

## 6. Automated Unit Tests to Add (`SummonTests/PersistenceAndSecurityTests.swift`)

Add the following unit tests to `SummonTests/PersistenceAndSecurityTests.swift` so every single branch is verified without needing a live Apple Developer certificate:

1. **`testAppGroupIdentifierValidation`**
   - `"ABCDE12345.com.summon.shared"` → `true`
   - `"1234567890.com.summon.shared"` → `true`
   - `"com.summon.shared"` (empty prefix from unsigned build) → `false`
   - `".com.summon.shared"` → `false`
   - `"ABC.com.summon.shared"` (prefix != 10 chars) → `false`
   - `"abcde12345.com.summon.shared"` (lowercase) → `false`
   - `nil` / `""` → `false`

2. **`testResolverFallsBackToLocalWhenUnsignedOrUnwritable`**
   - Inject a mock `containerURLProvider` returning `nil` → asserts `backingKind == .localApplicationSupport`.
   - Inject a mock `containerURLProvider` pointing to a read-only (`0500`) directory → asserts write-probe fails and falls back cleanly to `.localApplicationSupport`.

3. **`testOneTimeLegacyMigrationCopiesStoreBackupAndAssetsWithoutDataLoss`**
   - Populate `tempDir/legacy/` with `store.json` (containing 2 cards + image asset ID), `store.json.bak`, and `assets/<sha256>.png`.
   - Call `StorageLocationResolver.resolve(...)` with a mock valid 10-char group ID (`"ABCDE12345.com.summon.shared"`) pointing to `tempDir/groupRoot/`.
   - Assert:
     - `backingKind == .sharedAppGroup(groupId: "ABCDE12345.com.summon.shared")`
     - `migratedFromLegacyPath == legacyDir.path`
     - `groupRoot/Summon/store.json`, `store.json.bak`, and `assets/<sha256>.png` all exist with `0600` permissions and decode cleanly.
     - `legacy/.migrated-to-app-group` exists AND original `legacy/store.json` is still intact (non-destructive rollback safety).
   - Call `resolve(...)` a **second** time after mutating `groupRoot/Summon/store.json`:
     - Assert `migratedFromLegacyPath == nil` and the new edits in `groupRoot/Summon/store.json` are **NOT** overwritten by the legacy file!

4. **`testSingleInstanceLockBlocksSecondConcurrentHolderAndReleasesCleanly`**
   - Create `lock1 = SingleInstanceLock(baseDirectory: tempDir)` and `lock2 = SingleInstanceLock(baseDirectory: tempDir)`.
   - `XCTAssertTrue(lock1.tryAcquire())`
   - `XCTAssertFalse(lock2.tryAcquire())` (second concurrent holder rejected!)
   - `lock1.release()`
   - `XCTAssertTrue(lock2.tryAcquire())` (succeeds cleanly once first holder exits!)
   - `lock2.release()`

---

## 7. Verification Checklist (Definition of Done)

### 7.1 Automated Verification (No Apple Developer Account Needed)
Run in terminal from repo root:
```bash
xcodegen generate
./scripts/verify_app_store_ready.sh
./scripts/build_direct.sh
```
Verify (verified November 28, 2026 under [`STO01`](../maintainers/storage-and-unification.md#sto01--unified-macos-app-group-storage-implementation)):
- [x] Zero Swift 6 strict-concurrency warnings or compiler errors in **both** `Summon` and `SummonDirect` schemes.
- [x] All unit tests pass in Release `-O` (48/48 passing, including all 4 new tests in `PersistenceAndSecurityTests`).
- [x] Both unsigned local bundles launch cleanly without crashing, create `.summon.lock` cleanly (`0600`), and fall back to `Local App Container` in **Settings → Privacy & Storage**.

### 7.2 Live Signed End-to-End Verification (Requires Apple Developer `TEAM_ID`)
Run with your real 10-character Team ID:
```bash
# Build signed Mac App Store & Direct bundles with the same Team ID
xcodebuild -project Summon.xcodeproj -scheme Summon -configuration Release \
  DEVELOPMENT_TEAM="<TEAM_ID>" CODE_SIGN_STYLE=Automatic build
./scripts/build_direct.sh --team-id "<TEAM_ID>"
```
Verify every single item:
- [ ] **Entitlements check (both binaries):**
  ```bash
  codesign -d --entitlements :- "<path-to-Summon.app>" | grep "<TEAM_ID>.com.summon.shared"
  codesign -d --entitlements :- "build/Summon Direct.app" | grep "<TEAM_ID>.com.summon.shared"
  ```
- [ ] **Info.plist check (both binaries):**
  ```bash
  /usr/libexec/PlistBuddy -c 'Print :SummonAppGroupIdentifier' "<path-to-Summon.app>/Contents/Info.plist"
  # Expected: <TEAM_ID>.com.summon.shared  (single dot — NOT double dot!)
  ```
- [ ] **Legacy migration check:** Launch signed `Summon.app` on a Mac with an existing `store.json` → confirm cards & label images appear immediately, **Settings → Privacy & Storage** displays **Shared App Group (Unified)**, and `~/Library/Group Containers/<TEAM_ID>.com.summon.shared/Summon/store.json` exists with `0600` permissions.
- [ ] **Cross-build unification check:**
  1. In signed `Summon.app`, create a card titled `"App Group Test"` with an imported PNG label image → Quit `Summon.app`.
  2. Launch signed `Summon Direct.app` → confirm `"App Group Test"` AND its image appear immediately.
  3. Edit the card in `Summon Direct.app` → Quit `Summon Direct.app`.
  4. Relaunch signed `Summon.app` → confirm the edit persisted seamlessly.
- [ ] **Dual-launch guard check:** With `Summon Direct.app` still running, try launching `Summon.app` → confirm the friendly `"Summon is already running"` alert appears and `Summon.app` exits cleanly without modifying `store.json`.
- [ ] **App Store Connect validation:** Run **Xcode → Product → Archive → Validate App** on `Summon` and confirm zero entitlement or provisioning errors.

---

## 8. Common Pitfalls & Troubleshooting

| Symptom | Likely Cause | Fix |
| --- | --- | --- |
| `Invalid Code Signing Entitlements` during archive | Wrote `$(TeamIdentifierPrefix).com.summon.shared` with an extra dot | Remove the extra dot: `$(TeamIdentifierPrefix)com.summon.shared` |
| App launches into `Local App Container` even when signed | `SummonAppGroupIdentifier` missing from `Info.plist`, or `DEVELOPMENT_TEAM` not set on target | Check `PlistBuddy -c 'Print :SummonAppGroupIdentifier'` on the built `.app`; verify Team is selected in Xcode Signing & Capabilities |
| Ad-hoc `./scripts/verify_app_store_ready.sh` fails at `[5/6]` launch smoke test (`SIGKILL`) | Unsigned build embedded `com.apple.security.application-groups` without a Team ID | Ensure unsigned CLI scripts pass `SUMMON_ENTITLEMENTS_FILE=Summon/Resources/Summon.unsigned.entitlements` (never top-level `CODE_SIGN_ENTITLEMENTS=`, which propagates to SwiftPM targets like `SwiftTerm`) |
| `xcodebuild` says `Cannot find 'StorageLocationResolver' in scope` | Added new `.swift` files without regenerating `.xcodeproj` | Run `xcodegen generate` |
| New card created in `Summon` doesn't appear in `Summon Direct` | One of the two targets was built unsigned or with a different Team ID | Run `codesign -dvv` on both `.app` bundles and verify `TeamIdentifier=` is identical |

---

## 9. Future Phase 2: Evolving Beyond `store.json`

Keep `store.json` for v1.0. Revisit migrating `CanvasStorePersistence` to **SQLite (WAL mode)** via Apple's built-in `libsqlite3` (or `GRDB.swift`) **only when one of these triggers occurs**:

1. **Multi-process live concurrency:** You add a macOS WidgetKit desktop widget, Shortcuts App Intent extension, or iPad companion that reads/writes cards *while* Summon is running.
2. **Multi-device Cloud Sync & Version History (see [Sync Feature Suite](../features/sync/README.md)):** Personal Cloud Sync (incremental per-entity deltas, durable offline outbox, workspace/widget sync toggles, and local revision caches) is the primary planned trigger for SQLite (WAL) over monolithic JSON. Alongside the shared App Group container (`$(TeamIdentifierPrefix)com.summon.shared`), adding a matching shared Keychain Access Group (`$(AppIdentifierPrefix)com.summon.shared`) enables signed `Summon` and `Summon Direct` to share a single authenticated Sync session seamlessly (see [Sync Auth & AWS Hosting Research](../research/sync-auth-and-aws-hosting.md)).
3. **Scale > 10,000 cards or multi-MB histories:** SQLite enables O(1) single-row writes (dragging a card updates 1 row instead of re-encoding the whole file) plus built-in `FTS5` search.

Because `CanvasStore` talks to disk strictly through `CanvasStorePersistence` (`loadSnapshot()`, `saveSnapshot()`, `saveSnapshotAsync()`), swapping JSON for SQLite later will stay completely contained inside `Summon/Persistence/`.

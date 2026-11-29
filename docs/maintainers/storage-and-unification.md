# Storage, Unification & Import/Export Tracker (`STO`)

- **Canonical Specs:** [Local Storage & Unification](../features/storage/local-storage-and-unification.md) · [JSON Import & Export](../features/storage/json-import-export.md)
- **Active Project Plans:** [Unified Storage App Group Plan](../projects/unified-storage-app-group-plan.md) (`STO01`–`STO02`) · [Portable Storage & `.summon.json` Design](../projects/portable-storage-and-json-io-design.md) (`STO03`–`STO04`)
- **Revisitable Policy:** [`RP01`](revisitable-policies.md#rp01--single-file-atomic-json-storejson-vs-sqlite-wal)

## Current Progress

`STO01` (unified macOS App Group storage) and **both macOS & Windows implementations of `STO03` + `STO04`** (dual-file `store.json` + `local.json` split with independent dirty flags, `Card.terminalShell`, `TerminalPathNormalizer`, per-device Terminal folder override UI, off-main-actor `.summon.json` export/import, 3-mode Import Preview modal, Mac App Store `files.user-selected.read-write` entitlement upgrade, and `shared/test-fixtures/` golden corpus verified by both macOS XCTest 57/57 Release `-O` and Windows Vitest 21/21) are implemented and automated-verified. Remaining open gates are signed cross-app App Group verification (`STO02`) and human/hardware checks on signed `NSSavePanel` + live Mac ↔ Windows PC file transfer.

## Tasks & Verification Gates

### `STO01` — Unified macOS App Group Storage Implementation
- [x] **Completed November 28, 2026 (automated & unsigned verification).**
  - Added `$(TeamIdentifierPrefix)com.summon.shared` App Group to `Summon.entitlements`, `SummonDirect.entitlements` and `Info.plist` (`SummonAppGroupIdentifier`), plus unsigned fallback entitlements wired via target-scoped `SUMMON_ENTITLEMENTS_FILE` in `project.yml` (avoiding SwiftPM propagation into `SwiftTerm`).
  - Implemented `StorageLocationResolver.swift` (10-char Team ID validation, atomic write-probe, unsigned fallback to `Application Support/Summon/`, crash-safe non-destructive one-time legacy migration) and `SingleInstanceLock.swift` (POSIX `flock(LOCK_EX | LOCK_NB)` on `.summon.lock`).
  - Wired `NSFileCoordinator` in `CanvasStorePersistence.swift`, startup lock guard + alert in `SummonApp.swift`, and **Storage Mode** + **Workspace Folder** ("Reveal in Finder") in `SettingsView.swift`.
  - Updated `scripts/verify_app_store_ready.sh`, `scripts/build_direct.sh` (`--team-id`), `scripts/release_app_store.sh` and `APP_STORE_SUBMISSION.md`.
  - **Evidence:** `./scripts/verify_app_store_ready.sh` passed all 6 stages (48/48 Release `-O` unit tests including 4 new storage/lock tests in `PersistenceAndSecurityTests`, Universal `Summon.app` archive, App Group consistency audit, live sandboxed launch); `./scripts/build_direct.sh` succeeded; 0 Swift 6 warnings across both schemes; live `/Applications/Summon Direct.app` verified creating `0600` `.summon.lock` with matching PID.

### `STO02` — Live Signed Cross-App App Group Verification
- [ ] **Open — Blocked on Apple Developer `TEAM_ID` (human/account-gated).** Complete Section 7.2 of [unified-storage-app-group-plan.md](../projects/unified-storage-app-group-plan.md#72-live-signed-end-to-end-verification-requires-apple-developer-team_id):
  - [ ] Build signed `Summon` and `SummonDirect` with identical 10-char `TEAM_ID` (`xcodebuild ... DEVELOPMENT_TEAM="<TEAM_ID>"` and `./scripts/build_direct.sh --team-id "<TEAM_ID>"`).
  - [ ] Verify `codesign -d --entitlements :-` and `PlistBuddy :SummonAppGroupIdentifier` resolve to single-dot `<TEAM_ID>.com.summon.shared` in both `.app` bundles.
  - [ ] Verify one-time legacy migration from `~/Library/Application Support/Summon/` into `~/Library/Group Containers/<TEAM_ID>.com.summon.shared/Summon/` (`0600` permissions, intact legacy backup + `.migrated-to-app-group` marker, Settings displays **Shared App Group (Unified)**).
  - [ ] Verify cross-build continuity: create card + PNG label in signed `Summon.app` → quit → launch signed `Summon Direct.app` → verify card & image load → edit → quit → relaunch `Summon.app` → verify edit persisted.
  - [ ] Verify dual-launch guard: with `Summon Direct.app` running, launch signed `Summon.app` and confirm `"Summon is already running"` dialog appears and exits cleanly without touching `store.json`.
  - [ ] Validate archived `Summon` in Xcode Organizer with zero entitlement/provisioning errors.
  - **Completion boundary:** Once `STO02` passes, mark [unified-storage-app-group-plan.md](../projects/unified-storage-app-group-plan.md) `Completed` and file it under `docs/projects/completed/2026/`.

### `STO03` — Three-Tier Portable / Per-Device Override / Local Split & `~/` Normalization
- [x] **Completed November 28, 2026 (macOS & Windows automated verification).** ([portable-storage-and-json-io-design.md](../projects/portable-storage-and-json-io-design.md#3-data-contracts-11-swift--typescript-schemas))
  - [x] Added `PortableSettings`, `PortableStoreSnapshot`, `LocalDeviceSettings`, `CardLocalOverride`, `ShortcutsByOS`, `SummonJSONCoding` (whole/fractional ISO-8601 date decoder), and shared `writeAtomicJSON(_:to:keepBackup:)` in `Models.swift` & `CanvasStorePersistence.swift`, wired to independent portable/local generation dirty flags in `CanvasStore.swift` (and copied `local.json` in `StorageLocationResolver.swift`).
  - [x] Implemented non-destructive legacy `store.json` → `local.json` first-run seeding, silent recovery of unreadable `local.json`, and orphan override pruning on card/profile delete.
  - [x] Added additive optional `Card.terminalShell: String?` and pure `TerminalPathNormalizer.swift` (`~/` home folding/expansion, WSL `/mnt/<drive>/` translation, per-device override precedence, Windows-only shell advisory).
  - [x] Added per-device Terminal folder override pill (`Change…` / `Reset`), amber missing-path fallback banner (`Choose local folder…`), and Windows-only shell info notice in `CardEditorView.swift` & `DedicatedCardView.swift`, plus unit tests in `PortableStorageAndExchangeTests.swift` (verified 57/57 Release `-O` tests, 3,000-card profile switch `3.43 ms / 30.63 ms`, 0 Swift 6 warnings across both schemes, live `/Applications/Summon Direct.app` PID `82569` verified with `0600` `local.json` and untouched `store.json`).
  - [x] Implemented matching TypeScript `storePersistence.ts` (`store.json` + `.bak` & `local.json` with independent dirty flags, legacy seeding, unknown-field passthrough) & `terminalPathNormalizer.ts` in `windows/` (`WIN01`, verified via Vitest `persistenceAndExchange.test.ts` & `sharedCore.test.ts`).

### `STO04` — `.summon.json` & Asset-Bundle Export / Import
- [ ] **In progress — macOS & Windows implementation + automated cross-OS fixture verification complete November 28, 2026; signed `NSSavePanel` & live Mac ↔ Windows PC human checks open.** ([portable-storage-and-json-io-design.md](../projects/portable-storage-and-json-io-design.md#5-summonjson-export--import-service-workspaceexchangeservice))
  - [x] Implemented off-main-actor `WorkspaceExchangeService.swift` (`exportVersion: 1`, Full Workspace + Single Profile scopes, deduplicated Base64 PNG `embeddedAssets` + text-only toggle, Sanitize for Sharing options, raw `store.json` recovery import, 3-stage inspect → preview → atomic commit with `store.pre-import.bak`, UUID/`@` remapping, pixel-bomb PNG staging via `ImageAssetStore.importImage(data:)`, and `" (Imported)"` profile/custom-theme collision suffixes) plus `WorkspaceExchangeViews.swift`, `SettingsView.swift`, `ProfileManagementSheet.swift`, and `OverlayWindowController.swift` (`NSSavePanel` guard).
  - [x] Upgraded Mac App Store sandbox entitlement from `files.user-selected.read-only` to `files.user-selected.read-write` in `Summon.entitlements` and `Summon.unsigned.entitlements`, and reconciled `scripts/verify_app_store_ready.sh`, `APP_STORE_SUBMISSION.md`, `AppStore/Metadata/review_notes.txt`, and `README.md`.
  - [x] Added `shared/test-fixtures/` cross-OS golden JSON corpus (`mac-workspace-v1.summon.json`, `windows-workspace-v1.summon.json`, `legacy-mac-store-v1.json`, and 4 `invalid-payloads/` fixtures) verified by `PortableStorageAndExchangeTests.swift`.
  - [x] Implemented matching TypeScript `workspaceExchange.ts`, `imageAssetStore.ts`, `WorkspaceController.commitValidatedImport`, and shared `ExchangeModals.tsx` in `windows/` (`WIN01`), verified against all 7 `shared/test-fixtures/` vectors via Vitest.
  - [ ] **Human / Hardware-Gated Checks:** Verify `NSSavePanel` / `NSOpenPanel` `.summon.json` export/import inside the signed sandboxed Mac App Store Release build (`STO02` / `REL02`), and perform a live Mac ↔ Windows PC round-trip transfer.

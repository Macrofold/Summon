# Technical Design: Three-Tier Portable Storage & `.summon.json` Import / Export

| Status | Current progress | Last updated |
| --- | --- | --- |
| In progress | Both macOS (`Summon/`, 57/57 Release `-O` tests, 0 Swift 6 warnings) and Windows (`windows/`, 21/21 Vitest tests) implementations of `STO03` + `STO04` and all 7 `shared/test-fixtures/` golden vectors are verified; signed `NSSavePanel` and live Mac ↔ Windows PC human checks remain open. | 2026-11-28 |

## Maintained records

- Implementation & TODOs: [Storage & Unification Tracker](../maintainers/storage-and-unification.md) (`STO03`, `STO04`)
- Canonical Specs: [Local Storage & Unification](../features/storage/local-storage-and-unification.md) · [JSON Import & Export](../features/storage/json-import-export.md)
- Related Plans: [Unified Local Storage (macOS App Group)](unified-storage-app-group-plan.md) · [Windows Direct Parity Technical Design](windows-direct-parity-design.md)
- Revisitable Policy: [`RP01`](../maintainers/revisitable-policies.md#rp01--single-file-atomic-json-storejson-vs-sqlite-wal)

---

## 1. Objective & Architectural Fit

This design specifies the concrete schemas, file boundaries, migration rules, service APIs, and test plans for **`STO03` (Three-Tier Portable / Per-Device Override / Local Split & `~/` Normalization)** and **`STO04` (`.summon.json` Export & Import)** across both **macOS (`Summon/`)** and **Windows (`windows/`)**.

### Why This Design Fits Summon's Big Picture
1. **Builds directly on `STO01` without a premature SQLite rewrite (`RP01`):** Keeps single-file atomic JSON (`store.json`) for portable workspace state and adds a small sibling **`local.json`** for strictly machine-local settings and per-device overrides—preserving `< 1 ms` typical writes, `< 30 ms` 3,000-card profile switches, and zero new dependencies.
2. **Improves performance on local-only mutations:** Today, changing `lastSelectedProfileId` (profile switch), toggling `showInDock`, or editing a blank-title draft forces re-encoding the entire `store.json`. Splitting `local.json` with independent dirty flags means local-only changes write a `< 1 KB` file instead of serializing 3,000 cards.
3. **100% backward compatible with existing real user data:** Existing `store.json` files decode without data loss and seed `local.json` automatically on first run; both files decode unknown fields tolerantly so macOS and Windows phased builds never strip each other's metadata.
4. **Forward-compatible with Personal Cloud Sync (`SYN02`–`SYN04`):** Uses the exact 3-tier classification in [Personal Cloud Sync §2](../features/sync/personal-cloud-sync.md#2-generalized-data-scope-matrix-what-syncs-vs-what-stays-local) and defines one canonical `.summon.json` envelope shared by macOS, Windows, and the future Web Account Portal.

---

## 2. On-Disk File Layout & Ownership

Both macOS (inside the unified App Group container or unsigned fallback from `StorageLocationResolver`) and Windows (`%LOCALAPPDATA%\Summon\`) maintain the exact same file layout:

```text
<baseDirectory>/
├── store.json                  # Portable workspace snapshot (Tier 1 + canonical Tier 2 defaults)
├── store.json.bak              # Last known-good backup of store.json
├── local.json                  # Machine-local settings, per-device overrides & drafts (Tier 2 overrides + Tier 3; atomic write, no .bak needed)
├── .summon.lock                # macOS dual-edition single-instance lock (Windows uses Electron's kernel single-instance lock)
└── assets/
    └── <64-char-sha256>.png    # Sanitized, deduplicated sRGB PNG label images
```

Both `store.json` and `local.json` share **one** generic atomic persistence helper (`writeAtomicJSON(_:to:keepBackup:)` on macOS; `writeAtomicJson(path, value, { keepBackup })` on Windows) so crash-safe temp → flush → rename logic is never duplicated (`keepBackup: true` for `store.json`, `keepBackup: false` for the `< 1 KB` regenerable `local.json`). If `local.json` is missing or unreadable on startup, Summon silently restores defaults without triggering a workspace recovery banner.

### Important macOS Dual-Edition Detail
On signed macOS builds (`Summon` + `SummonDirect`), `local.json` lives inside the **same unified App Group directory** as `store.json`. This is intentional: both editions run on the **same physical Mac**, so switching between `Summon` and `SummonDirect` shares the same Mac global shortcut, Mac local terminal path overrides, and last-selected profile—while `Summon` (App Store) simply ignores Direct-only fields (`autoPasteEnabled`) at runtime without deleting them.

### Mac App Store Entitlement Update (`STO04` Requirement)
- **Critical catch:** Currently `Summon/Resources/Summon.entitlements` (and `Summon.unsigned.entitlements`) only declares `com.apple.security.files.user-selected.read-only = true`. Writing user-selected `.summon.json` export files via `NSSavePanel` inside the Mac App Store sandbox requires **`com.apple.security.files.user-selected.read-write = true`** (replacing `read-only`, since `read-write` subsumes `read-only` for user-selected files via `NSOpenPanel`/`NSSavePanel`).
- **Required doc reconciliation when implementing `STO04`:** Update `Summon/Resources/Summon.entitlements`, `Summon/Resources/Summon.unsigned.entitlements`, `scripts/verify_app_store_ready.sh`, `APP_STORE_SUBMISSION.md`, and `AppStore/Metadata/review_notes.txt` in the same change.

---

## 3. Data Contracts (1:1 Swift & TypeScript Schemas)

### 3.1 Cross-OS Wire-Format Invariants (Critical Swift ↔ TypeScript Rules)
To guarantee 100% lossless round-trips between Swift `Codable` and TypeScript `JSON.parse`/`JSON.stringify`, both clients MUST obey these exact wire rules:

| Wire Detail | Canonical Format | Why It Matters |
| --- | --- | --- |
| **Timestamps (`Date`)** | Whole-second UTC ISO-8601 (`"2026-11-28T19:00:00Z"`) | JS `Date.toISOString()` emits `.123Z` fractional seconds, which throws in Swift's default `.iso8601` decoder! **Both sides protect against this:** Windows strips milliseconds when encoding (`date.toISOString().replace(/\.\d{3}Z$/, 'Z')`), AND macOS uses a custom ISO-8601 `dateDecodingStrategy` accepting both whole-second and fractional-second timestamps. |
| **UUID Strings** | Canonical **UPPERCASE** RFC 4122 (`"550E8400-..."`) | Swift `UUID.uuidString` emits uppercase while JS `crypto.randomUUID()` emits lowercase, and JS object keys (`cardsById[id]`) are case-sensitive. Normalize newly generated and imported UUIDs to uppercase on Windows (`crypto.randomUUID().toUpperCase()`). |
| **`ContentSegment` Shape** | `{ "type": "text", "text": "..." }` or `{ "type": "reference", "reference": { "occurrenceId": "<UUID>", "targetCardId": "<UUID>" } }` | Notice the nested `"reference"` object matching `Models.swift` verbatim (never flatten `occurrenceId`/`targetCardId` to the top level). |
| **Coordinates (`StoredRect`)** | `{ "x", "y", "width", "height" }` in top-left-origin DIP/points relative to active display `workArea` | Identical across macOS `GeometryAdapter.swift` and Electron DIP bounds (`Card.defaultSize = 240×144`, `minimumSize = 64×48`, `defaultBrowserExpandedSize = 860×620`, `minimumBrowserExpandedSize = 440×340`, `defaultMasterListSize = 320×520`, `minimumMasterListSize = 260×200`). |
| **Exact `Card` & `Profile` Keys** | `Card`: `id`, `profileId`, `cardType` (`snippet`\|`terminal`\|`browser`), `title`, `cardDescription`, `segments`, `labelMode` (`text`\|`icon`\|`image`), `showTitleOnCard`, `symbolName`, `imageAssetId`, `terminalDirectory`, `terminalCommand`, `terminalShell`, `showMiniTerminalOnCard`, `browserURL`, `browserExpandedFrame`, `backgroundColorHex`, `foregroundColorHex`, `colorPresetId`, `isDedicatedVisible`, `hasBeenDisplayedOnCanvas`, `frame`, `zIndex`, `createdAt`, `updatedAt`. `Profile`: `id`, `name`, `createdAt`, `creationOrder`, `masterListFrame`, `masterListScrollOffset`. | Prevents field-name drift (e.g., `showMiniTerminalOnCard` vs `terminalShowMiniPreview`, `cardDescription` vs `description`). |
| **Legacy `BackdropBlurStyle` Aliases** | Decode `"frostedGlass"` → `"clearFrost"`, `"liquidGlass"` → `"appleVibrancy"`, `"cinemaGlass"` → `"cinemaBokeh"` (unknown → `"clearFrost"`). | Matches `BackdropBlurStyle.init(from:)` in `Models.swift` so older macOS stores decode identically on Windows. |

### 3.2 Additive Portable Field on `Card` (Schema Version Stays `1`)
Add one optional portable property to `Card` (`Summon/Models/Models.swift` and `windows/src/shared/types.ts`):

| Field | Type | Default | Semantics |
| --- | --- | --- | --- |
| `terminalShell` | `String?` (`string \| null`) | `nil` / `null` | Portable shell hint: `null` or `"default"` (use machine default), `"powershell"`, `"windows-powershell"`, `"wsl"`, `"wsl:<distroName>"`, `"git-bash"`, `"cmd"`, `"zsh"`, `"bash"`, `"fish"`. Decoded via `decodeIfPresent` so existing `store.json` files decode cleanly with zero migration break. |

### 3.3 Portable Appearance Settings (`PortableSettings` inside `store.json`)
`store.json` continues storing portable visual & workspace preferences under `settings` (same 14 JSON keys as today):
- `appearancePreference`, `themeId`, `surfaceEffect`, `backdropTintLight`, `backdropTintDark`, `backdropBlurStyle`, `backdropBlurIntensity`, `runningGlowColorHex`, `themeOverrides`, `customThemes`, `hasUnsavedThemeEdits`, `recentCardTypes`, `readingTextScale`, `editorFrame`.

### 3.4 Machine-Local Store (`LocalDeviceSettings` in `local.json`)

```json
{
  "schemaVersion": 1,
  "shortcutsByOS": {
    "macos": { "keyCode": 49, "carbonModifiers": 4096 },
    "windows": { "accelerator": "Control+Space" }
  },
  "launchAtLogin": false,
  "showInDockOrTaskbar": false,
  "autoPasteEnabled": true,
  "defaultTerminalShell": null,
  "terminalCtrlCCopiesWhenSelected": true,
  "lastSelectedProfileId": "550E8400-E29B-41D4-A716-446655440000",
  "cardLocalOverrides": {
    "660E8400-E29B-41D4-A716-446655440001": {
      "terminalDirectoryOverride": "D:\\work\\api",
      "terminalShellOverride": "wsl:Ubuntu"
    }
  },
  "drafts": []
}
```

#### Backward-Compatible First-Run Seeding (`store.json` → `local.json`)
When `CanvasStorePersistence.loadAll()` runs on an existing macOS installation where `store.json` exists and `local.json` does **not** exist yet:
1. Decode `store.json` tolerantly (reading legacy `settings.shortcut`, `settings.launchAtLogin`, `settings.showInDock`, `settings.autoPasteEnabled`, `settings.lastSelectedProfileId`, and top-level `drafts`).
2. Construct `LocalDeviceSettings` seeded with those exact legacy values.
3. Persist `local.json` atomically (`0600` temp → `fsync` → `NSFileCoordinator` replace).
4. Keep `store.json` untouched on load; on subsequent `store.json` writes, omit strictly local keys (`launchAtLogin`, `showInDock`, `autoPasteEnabled`, `shortcut`, `drafts`) from new writes OR keep them cleanly excluded from `.summon.json` exports. *(Recommendation: omit Tier-3 fields from newly written `store.json` only after `local.json` is durably written, while keeping `AppSettings.init(from:)` decoding them via `decodeIfPresent` indefinitely so rolling back an older binary never loses portable cards.)*

#### Orphan Override Cleanup
Whenever a card or profile is deleted (or `replaceWorkspace` import runs), prune any keys in `local.cardLocalOverrides` and `local.drafts` whose `cardId` no longer exists in `cardsById`.

### 3.5 Unknown-Field Preservation Rule
On Windows Phase W1 (or any older client reading a newer `store.json` / `.summon.json` with `schemaVersion == 1` and extra fields such as future widget properties or Phase W2 theme keys):
- **TypeScript (`windows/`):** Preserve unknown properties on `Card`, `Profile`, `CustomTheme`, and `PortableSettings` via shallow passthrough (`{ ...rawRecord, ...updatedFields }`) when saving back to disk.
- **Swift (`Summon/`):** Continue using `decodeIfPresent` with safe defaults on all optional/additive fields, and validate `schemaVersion <= currentSchemaVersion` on import.

---

## 4. Terminal Path Normalization & Resolution (`TerminalPathNormalizer`)

Implemented as a 100% pure, zero-I/O helper module in BOTH `Summon/Engine/TerminalPathNormalizer.swift` and `windows/src/shared/terminalPathNormalizer.ts`:

### 4.1 Normalization on Save (`normalizeForStorage`)
Given user-entered `rawPath`, `homeDirectory`, and `platform`:
1. Trim surrounding whitespace. If empty, return `""`.
2. If already `~` or starts with `~/` or `~\`: normalize all `\` to `/` and trim trailing `/` (unless bare `~`), returning `~/...`.
3. Compare `rawPath` against `homeDirectory` (case-insensitive on Windows, case-sensitive on macOS; normalizing separator differences):
   - Exact match → return `"~"`.
   - Prefix match followed by `/` or `\` → return `"~/" + relativePathWithForwardSlashes`.
4. Otherwise (outside home directory, e.g., `/opt/repos/app` or `D:\work\app`): return `rawPath` verbatim without mangling!

### 4.2 Effective Resolution Order at Runtime (`resolveEffectiveTerminalConfig`)
For any Terminal card `card` on the current device:
1. **Effective Working Directory:**
   - First check `local.cardLocalOverrides[card.id]?.terminalDirectoryOverride` (if non-empty).
   - Else use `card.terminalDirectory`.
   - Expand leading `~` / `~/` to the current OS `homeDirectory` using native separators (`/` on macOS, `\` on Windows).
   - Probe directory existence (`isDirectory`):
     - If it exists → `{ effectivePath, isFallbackToHome: false, hasLocalOverride }`.
     - If non-empty and missing on disk → `{ effectivePath: homeDirectory, isFallbackToHome: true, missingConfiguredPath: rawEffective, hasLocalOverride }`.
     - The Card Editor binds `isFallbackToHome` directly to the amber indicator (`"Path not found on this device — using Home folder"`) + 1-click **"Choose local folder…"** button saving `terminalDirectoryOverride`!
2. **Effective Shell:**
   - Check `local.cardLocalOverrides[card.id]?.terminalShellOverride` → else `card.terminalShell` → else `local.defaultTerminalShell` → else OS default (`$SHELL` on macOS; `pwsh.exe` → `powershell.exe` on Windows).
   - If the resolved shell is not installed on the current OS, fall back to OS default and expose `shellFallbackNotice` to the Card Editor.

### 4.3 WSL Path Translation (Windows Only)
When running inside a `wsl` / `wsl:<distro>` shell:
- If `effectivePath` matches Windows drive syntax `^([A-Za-z]):[\\/](.*)$` → convert to `/mnt/<driveLower>/<restWithForwardSlashes>` (e.g., `C:\Users\alex\repo` → `/mnt/c/Users/alex/repo`).
- If `effectivePath` already starts with `/` or `~` → pass straight through to WSL untouched.

---

## 5. `.summon.json` Export & Import Service (`WorkspaceExchangeService`)

Owned by `Summon/Persistence/WorkspaceExchangeService.swift` (macOS) and `windows/src/main/persistence/workspaceExchange.ts` (Windows), sharing the exact same JSON envelope and validation rules.

### 5.1 Canonical Envelope Format (`exportVersion: 1`)
```json
{
  "format": "summon-export",
  "exportVersion": 1,
  "schemaVersion": 1,
  "exportScope": "workspace",
  "exportedAt": "2026-11-28T19:00:00Z",
  "sourcePlatform": "macos",
  "sanitized": false,
  "profiles": [ /* Profile[] */ ],
  "cards": [ /* Card[] */ ],
  "appearance": { /* PortableSettings (optional for single-profile) */ },
  "customThemes": [ /* CustomTheme[] */ ],
  "embeddedAssets": {
    "<64-char-lowercase-sha256>": "<standard-base64-encoded-png>"
  }
}
```

### 5.2 Export Pipeline (Off-Main-Thread)
**Inputs:** `scope: .workspace | .profile(profileId)`, `options: { sanitizeForSharing: Bool, clearTerminalCommands: Bool, clearPrivateBrowserURLs: Bool, omitImages: Bool }`.
1. Snapshot scoped `profiles`, `cards`, `appearance`, and `customThemes` synchronously on the state actor (`< 1 ms`).
2. Dispatch heavy work off the UI thread (serial background queue / worker):
   - If `options.sanitizeForSharing == true`:
     - Set `card.terminalDirectory = ""` on all `.terminal` cards.
     - If `clearTerminalCommands`, set `card.terminalCommand = ""`.
     - If `clearPrivateBrowserURLs`, clear `card.browserURL` whenever host is `localhost`, `127.0.0.1`, `[::1]`, `*.local`, or RFC 1918 private IP (`10.*`, `192.168.*`, `172.16-31.*`).
   - Unless `options.omitImages == true`: collect unique valid `imageAssetId`s across scoped cards, read `assets/<id>.png`, Base64-encode into `embeddedAssets[id]`.
   - Pretty-print UTF-8 JSON (`[.prettyPrinted, .sortedKeys]` / `JSON.stringify(..., null, 2)` for clean Git diffs) with ISO-8601 timestamps.
3. Present native Save dialog (`NSSavePanel` activated with `.modalPanel` on macOS; `dialog.showSaveDialog` on Windows) defaulting to `Summon-Workspace-YYYY-MM-DD.summon.json` (or `Summon-<ProfileName>-YYYY-MM-DD.summon.json`).
4. Write atomically (temp → flush → rename).

### 5.3 Import Pipeline (Strict 3-Stage Non-Destructive Flow)

#### Stage 1 — Inspect & Validate (Off-Main-Thread; Zero Live State Mutation)
1. **File Size Guard:** Reject files `> 100 MB` before reading into memory (`"Import file exceeds the 100 MB safety limit."`).
2. **Format Auto-Detection:**
   - If JSON contains `"format": "summon-export"`: validate `exportVersion == 1` and `schemaVersion <= currentSchemaVersion` (reject future versions cleanly).
   - Else if JSON decodes as a raw `CanvasStoreSnapshot` (`schemaVersion`, `profiles`, `cards`): wrap transparently as a recovery `workspace` import with `embeddedAssets: {}`.
   - Else fail cleanly with `"Selected file is not a valid Summon export."`.
3. **Structural & Reference Audit:**
   - Filter out orphan cards whose `profileId` does not exist in imported `profiles`.
   - Run `ReferenceGraph` validation across imported cards per profile to count any dangling references, cross-profile references, or cycles (reported honestly in the preview; cyclic imports are flagged clearly).
   - Validate `embeddedAssets` keys against `isValidAssetId` (strict 64-char lowercase hex) and record count of valid vs. skipped entries.
   - Detect cross-OS advisories: count Terminal cards whose `terminalDirectory` does not exist on the current OS, and Terminal cards whose `terminalShell` is unavailable on the current OS.
4. Return an immutable `ImportPreviewSummary` + `ValidatedImportPayload` to the UI.

#### Stage 2 — Interactive Import Preview Modal
Displays:
- Scope (`Full Workspace` or `Single Profile: "<name>"`), `exportedAt`, `sourcePlatform`.
- Counts: `N` profiles, `S` snippets, `T` terminals, `B` browsers, `I` label images, `C` custom themes.
- Cross-OS advisories & skipped-asset warnings (if any).
- **Mode Radio Picker:**
  - `importAsNewProfiles` *(Default — always available)*
  - `addIntoActiveProfile` *(Available when `profiles.count == 1`)*
  - `replaceWorkspace` *(Available when `exportScope == "workspace"`; shows destructive warning naming current profile & card counts)*
- Checkboxes: **Import Custom Themes into My Themes** (default ON when `customThemes` non-empty) and **Apply Imported Active Theme** (default OFF for additive modes; ON for Replace Workspace).

#### Stage 3 — Atomic Commit (Inside `CanvasStore`)
1. **Sanitize & Persist Embedded Images First (Off-Main-Thread):**
   - For each `(assetId, base64)` in `embeddedAssets`: decode Base64 (`≤ 25 MB`), pass directly through `ImageAssetStore.importImage(data:)` (a new in-memory overload sharing the exact same header-dimension + pixel-bomb + still-image + sRGB PNG pipeline as `importImage(from:)`, avoiding temporary files). Record `assetIdRemap[oldId] = newSha256` so cards never point to broken IDs if PNG re-encoding changes the hash. Increment `skippedImages` on any invalid entry without aborting text import.
2. **Execute Chosen Mode:**
   - **Mode 1 (`importAsNewProfiles`):**
     - Allocate fresh uppercase UUIDs: `profileIdMap[oldP.id] = UUID()` and `cardIdMap[oldC.id] = UUID()`.
     - Disambiguate colliding profile names case-insensitively (`"Work"` → `"Work (Imported)"`, `"Work (Imported 2)"`).
     - Rewrite every imported card: new `id`, remapped `profileId`, remapped `imageAssetId`, and every `.reference(ref)` becomes `.reference(CardReference(occurrenceId: UUID(), targetCardId: cardIdMap[ref.targetCardId] ?? ref.targetCardId))`.
     - Merge selected `customThemes` with fresh IDs (`custom-<UUID>`) and `" (Imported)"` suffix on case-insensitive name collision.
     - Append to store, rebuild derived indexes, switch active profile to first imported profile, and persist asynchronously.
   - **Mode 2 (`addIntoActiveProfile`):**
     - Same fresh card UUID + `@` reference remapping into `activeProfileId`, shifting `zIndex` above `activeMaxZIndex`. Zero mutation of existing cards!
   - **Mode 3 (`replaceWorkspace`):**
     - Write a single pre-import recovery backup `store.pre-import.bak` (overwriting any previous pre-import backup so disk backups never accumulate unboundedly; if backup fails, abort replace!).
     - Terminate all live Terminal sessions and close all live Browser sessions cleanly.
     - Replace `profiles`, `cardsById`, and portable `settings` (applying `assetIdRemap`); **preserve `LocalDeviceSettings` (`local.json`) untouched** except pruning stale `cardLocalOverrides`/`drafts` and resetting `lastSelectedProfileId` to the imported workspace's oldest profile.
     - Prune unreferenced `assets/*.png`, rebuild all derived indexes, persist immediately.

---

## 6. Upstream Callers, Downstream Effects & Performance Analysis

| Component / Caller | Impact of `STO03` + `STO04` | Performance / Regression Guard |
| --- | --- | --- |
| `CanvasStore.init` | Loads both `store.json` + `local.json` (seeding `local.json` if missing). | Single extra `< 1 KB` JSON read at startup (`< 0.2 ms`). |
| `CanvasStore.switchProfile` | Updates `local.lastSelectedProfileId` (marks `localDirty`, NOT `storeDirty`!). | **Faster than before:** avoids rewriting 3,000-card `store.json` just to remember active profile! |
| `CanvasStore.activateCard` (Terminal) | Calls `TerminalPathNormalizer.resolveEffectiveTerminalConfig(...)` before `runConfiguredCommandIfIdle`. | O(1) dictionary lookup + 1 stat check (`< 0.05 ms`). Preserves always-`cd` guarantee! |
| `CardEditorView` (Terminal section) | Shows subtle amber missing-path indicator + `"Choose local folder…"` override button when `isFallbackToHome == true`. | Reuses existing `presentDirectoryChooser()` (`NSApp.activate` + `.modalPanel`)—never grayed out. |
| `SettingsView` (`Privacy & Storage` tab) | Adds **Export Workspace…** and **Import…** buttons + preview modal sheet. | Encoding/decoding runs off `@MainActor`; zero UI hitch even with 100 label images. |
| `Summon.entitlements` (App Store) | Upgrades `files.user-selected.read-only` → `files.user-selected.read-write`. | Preserves 100% App Sandbox, Hardened Runtime, zero private APIs, zero Accessibility/CGEvent symbols. |

---

## 7. Cross-OS Shared Golden Test Fixtures (`shared/test-fixtures/`)

Create a lightweight repository folder `shared/test-fixtures/` consumed by **both** macOS `SummonTests` (`XCTest`) and Windows `windows/` (`vitest`) so Mac ↔ Windows wire compatibility is proven automatically on every test run:

1. `mac-workspace-v1.summon.json` — 2 profiles, 6 cards (Snippet `@` DAG with 3-level nesting + `@@` literal, Terminal with `~/Projects/app` & absolute `/opt/work/app`, Browser with `localhost:3000`), 1 custom theme, 1 embedded 16×16 valid PNG asset.
2. `windows-workspace-v1.summon.json` — 1 profile, Terminal with `C:\Users\alex\app` + `wsl:Ubuntu`, Browser, Snippet referencing another Snippet, 1 custom theme.
3. `legacy-mac-store-v1.json` — Pre-split macOS `store.json` verifying zero-loss seeding into `local.json` and raw recovery import.
4. `invalid-payloads/` — `oversized-meta.json`, `future-schema-99.summon.json`, `cyclic-refs.summon.json`, `bad-asset-id.summon.json`, `fake-png-asset.summon.json`.

---

## 8. Step-by-Step Implementation & Verification Plan

### Staged Build Order (macOS `Summon/`)
1. **Stage A (`STO03` Core):** Add `Card.terminalShell`, `LocalDeviceSettings`, `TerminalPathNormalizer`, dual-file dirty-flag atomic writer in `CanvasStorePersistence`, legacy first-run seeding, and Terminal card effective-path/missing-path UI in `CardEditorView`.
2. **Stage B (`STO04` Exchange):** Add `WorkspaceExchangeService`, upgrade `files.user-selected.read-write` in App Store entitlements + audit scripts, add Export/Import UI in `SettingsView` & `ProfileManagementSheet`, and add `shared/test-fixtures/`.
3. **Stage C (Verification):** Regenerate `Summon.xcodeproj` (`xcodegen generate`), run automated suite + Release benchmarks + App Store pre-flight.

### Agent-Verifiable Automated Checks
- [x] Unit tests for `TerminalPathNormalizer` (macOS `/Users/...`, Windows `C:\Users\...`, `~/` round-trips, WSL `/mnt/c/...`, non-home paths preserved verbatim).
- [x] Unit tests for `local.json` legacy seeding from `legacy-mac-store-v1.json`, dirty-flag isolation (profile switch writes `local.json` without rewriting `store.json`), fractional- vs. whole-second ISO-8601 date decoding, `store.json.bak` recovery, and orphan override pruning.
- [x] Unit tests for `.summon.json` export (`Sanitize for Sharing` strips paths/commands/localhost URLs; never exports Tier-3 settings), import validation (rejects `> 100 MB`, future schema, bad hex IDs, fake PNGs), and all 3 import modes (verifying `@` reference UUID remapping, name collision suffixes, custom theme `" (Imported)"` suffix, and pre-import `.bak` creation on Replace).
- [x] Cross-OS golden fixture tests: macOS decodes `windows-workspace-v1.summon.json` cleanly (**done**) and Windows decodes `mac-workspace-v1.summon.json` plus all 7 fixtures in `shared/test-fixtures/` cleanly (**done**).
- [x] `./scripts/verify_app_store_ready.sh` passes 100% (57/57 Release `-O` unit + 3,000-card benchmark tests + sandboxed launch smoke test) and `./scripts/build_direct.sh` builds Universal `Summon Direct.app` with 0 Swift 6 warnings across both schemes.

### Human / Hardware-Gated Checks
- [ ] Export a real multi-profile macOS workspace (with custom label images and custom themes) from signed/live macOS Summon → transfer `.summon.json` to Windows PC → import on Windows Phase W1 and verify visual & functional fidelity.
- [ ] Confirm `NSSavePanel` export inside the signed Mac App Store sandboxed build (`STO02` / `REL02`).

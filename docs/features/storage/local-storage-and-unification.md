# Feature Spec: Local Storage, Same-Machine Unification & Data Boundaries

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Unified `summon.sqlite` WAL storage + `assets/` + Managed `vault/` + legacy `store.json` one-time migration implemented & automated-verified across macOS and Windows)*
- **Last Updated:** `2026-12-04 00:56 EST`
- **Related Specs:** [JSON Import & Export](./json-import-export.md), [Personal Cloud Sync](../sync/personal-cloud-sync.md), [Windows Platform Parity](../platform/windows-platform-parity.md), [Terminal Cards](../cards/terminal-cards.md)

## Maintained records

- Implementation & TODOs: [Storage & Unification Tracker](../../maintainers/storage-and-unification.md) (`STO01`–`STO04`)
- Technical Designs: [Unified Storage App Group Plan](../../projects/unified-storage-app-group-plan.md) (`STO01`–`STO02`) · [Portable Storage & `.summon.json` Design](../../projects/portable-storage-and-json-io-design.md) (`STO03`–`STO04`)

---

## 1. Purpose & Motivation

Summon is **100% local-first**. Users trust Summon with hundreds or thousands of curated prompts, terminal workflows, and browser cards—often switching between editions on a single Mac (App Store vs. Direct) and using Summon across both macOS and Windows.

This specification guarantees four outcomes:
1. **Zero Data Silos on One Machine:** Signed macOS App Store and Direct builds read and write the exact same local workspace automatically; Windows uses a single unified local workspace folder.
2. **Zero Corruption:** Crash-safe atomic saves, automatic backup recovery, and single-instance locking prevent crashes or accidental dual-launches from damaging user data.
3. **Consistent Cross-OS Data Boundaries:** Clearly distinguishes **Portable Workspace Data**, **Portable Data with Per-Device Overrides**, and **Strictly Local Data**—aligned 1:1 with [Personal Cloud Sync](../sync/personal-cloud-sync.md) and [JSON Import & Export](./json-import-export.md).
4. **Honest Storage Transparency:** Users can inspect their active storage mode, storage health, and reveal their local workspace folder in Finder / File Explorer with one click.

*(Note: Automatic multi-computer synchronization is handled by [Personal Cloud Sync](../sync/personal-cloud-sync.md) rather than third-party folder-sync watchers on the live store file; manual cross-machine transfer is handled by [JSON Import & Export](./json-import-export.md).)*

---

## 2. Canonical Local Storage Locations & Same-Machine Unification

### 2.1 Storage Location Resolution

| Platform / Build | Canonical Local Workspace Location | Unification Behavior |
| --- | --- | --- |
| **macOS — Signed App Store & Signed Direct Builds** | Shared macOS App Group container (see [`unified-storage-app-group-plan.md`](../../projects/unified-storage-app-group-plan.md)) | Both signed builds share the exact same profiles, cards, label images, backup file, and single-instance lock seamlessly. |
| **macOS — Unsigned Local / CI Dev Builds** | Standard user Application Support (`~/Library/Application Support/Summon/`) | Falls back cleanly whenever no signing Team ID is present or the shared container is unwritable—never breaking local dev or test builds. |
| **Windows — Direct Edition** | User local application data (`%LOCALAPPDATA%\Summon\`) | Single unified local workspace directory across all installs and updates for that Windows user account. |

### 2.2 Non-Destructive One-Time Legacy Migration (macOS App Group Upgrade)
When a signed macOS build first resolves to a fresh, empty shared App Group container while a valid legacy workspace already exists in local Application Support:
1. Copies sanitized label image assets first (so cards never reference missing images).
2. Copies the backup file if present.
3. Atomically writes and flushes the workspace store into the shared container.
4. Marks the legacy folder as migrated while **leaving legacy files intact** for safe rollback.
5. **Idempotency Guard:** Never overwrites an already-populated shared workspace and never re-runs migration once completed.

### 2.3 Storage Visibility in Settings (`Privacy & Storage`)
Displays honest, read-only diagnostics:
- **Storage Mode:** e.g., `Shared App Group (Unified)` or `Local App Folder`.
- **Workspace Folder:** Compact path + **`Reveal in Finder`** (macOS) / **`Open in Explorer`** (Windows).
- **Storage Health:** `All changes saved locally` (green) or actionable error message with **`Retry`** if persistence failed.

---

## 3. Single-Instance Guard & Crash-Safe Durability

### 3.1 Single-Instance Workspace Lock
- Prevents two live Summon processes on the **same machine** (such as macOS App Store + macOS Direct, or launching Summon twice on Windows) from concurrently mutating the same workspace or fighting over the same global shortcut.
- Uses an OS kernel-managed exclusive lock that **releases automatically** if a process crashes or power is lost (never leaving a permanently stuck lock file).
- **Behavior When Another Instance Is Already Running:**
  - *macOS dual-edition collision (App Store vs. Direct):* Shows a friendly alert (`"Summon is already running"`) asking the user to quit the other edition first, then exits cleanly without modifying workspace data.
  - *Windows relaunch of the same installation:* Brings up / summons the already-running Summon overlay immediately instead of starting a second process. (If two distinct builds collide on the same workspace directory and cannot hand off, shows the same `"Summon is already running"` guard and exits cleanly.)

### 3.2 Atomic Writes, Background Saves & Backup Recovery
- **Non-Blocking Autosave:** Routine edits (typing, dragging, resizing, toggling visibility, profile switches) snapshot coherent state in memory and persist asynchronously on a serial background writer so UI interactions never stall.
- **Crash-Safe WAL Storage & Atomic JSON Compatibility:** Primary live storage uses **`summon.sqlite`** (SQLite WAL mode, `synchronous = NORMAL`, `foreign_keys = ON`, `0600` owner-private permissions, `PRAGMA quick_check(1)` corruption quarantine, and `VACUUM INTO` pre-import backups) alongside `assets/<sha256>.png` and Managed `vault/<sha256>.<ext>` files. Legacy `store.json` + `local.json` workspaces import non-destructively once on first launch; `.summon.json` exports and legacy JSON writes use temp-file + `fsync` + atomic replace.
- **Automatic Backup Recovery on Startup:**
  - If the primary store is damaged or unreadable on launch, Summon automatically recovers from the backup store, preserves the damaged file aside for inspection, and displays a clear banner: `"Recovered workspace from backup after detecting a damaged store file."`
  - Only if both primary and backup are missing or unreadable does Summon start a fresh `"Personal"` profile and inform the user explicitly.
- **Honest Failure Reporting:** If a disk write fails (disk full, permission error), Summon keeps all edits in memory, shows **`Unsaved — Retry`** in the editor and HUD, and never claims changes are saved until disk persistence succeeds.
- **Synchronous Quit Flush:** Orderly Quit flushes all pending background writes synchronously before releasing the single-instance lock.

---

## 4. Three-Tier Data Classification (Aligned With Cloud Sync & JSON Portability)

Every piece of persisted Summon state falls cleanly into one of three behavioral tiers, matching [Personal Cloud Sync §2](../sync/personal-cloud-sync.md#2-generalized-data-scope-matrix-what-syncs-vs-what-stays-local) identically:

| Tier | Properties Included | Portability & Cross-OS Behavior |
| --- | --- | --- |
| **1. Portable Workspace Data** | Profiles (`id`, `name`, `createdAt`, `creationOrder`, `masterListFrame`, `masterListScrollOffset`, canonical cross-OS app-binding hints); **Spatial Zones** *(Target: id, profileId, label, tint, independent `expandedFrame` & `collapsedFrame`, zIndex, `isMinimized`)*; Cards across all 12 types (common metadata, Snippet segments & `@` references + `{{...}}` tags + saved **Presets** + token budget, Terminal command & mini-terminal toggle, Browser home URL & `browserExpandedFrame`, Checklist items & `@` links, Rich-Markdown Scratchpad body & `isLocked`, Reference Color Palette or Image, Launcher URL/Shortcut/Preset, Macro steps, Timer mode/durations/chime, File Board items & Managed Vault SHA-256 assets, AI Task prompt/Presets/branch/worktree/permission/notification settings & non-secret provider/model ID, AI Quick Chat agent/model/worktree settings & `quickChatExpandedFrame`); Sanitized label & reference PNGs; Saved Custom Themes (`My Themes`); Card Editor preferred size & recent card-type order. *(Core active visual preferences also travel in `.summon.json` exports and sync across computers via an opt-in Settings toggle.)* | Moves cleanly across macOS and Windows via JSON Export/Import (and Cloud Sync). Display frames clamp non-destructively to the target screen. Unknown future fields are preserved tolerantly rather than stripped. |
| **2. Portable With Per-Device Override** | **Terminal, AI Task & AI Quick Chat Working Directories** and **File Board Live Shortcuts** (auto-normalized relative to `~/` when inside the user's home folder; support explicit per-device local path overrides for Mac ↔ Windows path differences); **Terminal / CLI Agent Shell Selection** & **Cross-OS Launcher Overrides** (per-card shell/WSL override or Apple Shortcut Windows-fallback override); **Profile App-Binding OS IDs** (macOS bundle IDs stay scoped to macOS; Windows `.exe` names stay scoped to Windows); **Active Selected Profile** (tracked independently per device after initial load); **Global Summon Shortcut** (synced per OS family so macOS `⌃Space` and Windows `Ctrl+Space` never overwrite each other, with conflict advisory and per-device override). | Preserves canonical intent across machines while ensuring local OS/filesystem differences work seamlessly without fighting over edits. |
| **3. Strictly Local (Never Exported or Synced)** | **BYOK AI API Keys** (OS Keychain / Windows Credential Manager only), CLI Agent local login sessions & custom binary paths, local Ollama/LM Studio URLs & tokens, active Git worktree directories, and AI Task/Quick Chat conversation & thinking transcripts; macOS security-scoped file bookmarks for File Board live shortcuts; per-card `"Last Used"` values & per-tag recent input history; active Tear-Off Pinned window frames/opacity/click-through & Hold-to-Peek settings; live ticking Timer & Stopwatch runtime state; OS startup & chrome preferences (`Launch at Login`, `Show in Dock` / `Show in Taskbar`, `Auto-Paste` toggle & OS Accessibility status); Embedded browser cookies, sign-in sessions, history & cache; Live terminal processes, scrollback & environment variables; Single-instance runtime lock; Recoverable unfinished blank-title drafts. | Stays strictly private and local to the current machine for security, privacy, and OS correctness. |

---

## 5. Concrete Examples & Edge Cases

- **Example 1 (Switching Between Mac App Store & Mac Direct):** User creates 40 cards in signed `Summon.app` (App Store), quits it, and launches signed `Summon Direct.app`. All 40 cards, themes, and label images appear immediately from the unified App Group container. Accidentally launching both simultaneously displays `"Summon is already running"` on the second app and exits cleanly.
- **Example 2 (Cross-OS Path Portability):** On macOS, user configures a Terminal card with `/Users/alex/Projects/api`. Summon normalizes it to `~/Projects/api`. When imported onto Windows, if `C:\Users\alex\Projects\api` exists, it resolves automatically with zero edits; if the repo lives on `D:\work\api` instead, Alex sets a device-local override to `D:\work\api` without altering the portable card definition.
- **Example 3 (Crash Mid-Save):** Power cuts out mid-write. Because saves write to a flushed temp file and atomically replace only after preserving a backup, either the full new store or the intact previous backup loads cleanly on restart.

---

## 6. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-LSU-01` | Automatic `~/` normalization for home-directory Terminal paths (aligned with [`SYNC-OQ-09`](../sync/README.md)) | Resolved | Normalize home-directory paths to `~/` automatically on save and expand at runtime, while still supporting an explicit per-device override path. |

## Maintained records

- Implementation & verification tracker: [Storage & Unification Tracker](../../maintainers/storage-and-unification.md) (`STO01–STO04`)
- Active technical plans: [Unified Storage App Group Plan](../../projects/unified-storage-app-group-plan.md) · [Portable Storage & `.summon.json` Design](../../projects/portable-storage-and-json-io-design.md) · [Personal Cloud Sync & Unified SQLite WAL Design](../../projects/personal-cloud-sync-design.md) *(v1.5 `summon.sqlite` target replacing `store.json` + `local.json`)*
- Revisitable policy: [`RP01` — Single-file JSON vs. SQLite WAL](../../maintainers/revisitable-policies.md#rp01--single-file-atomic-json-storejson-vs-sqlite-wal)

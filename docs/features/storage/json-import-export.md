# Feature Spec: Portable JSON Import & Export

- **Applies To:** macOS (App Store & Direct), Windows (Direct — Phase W1)
- **Status:** Canonical Specification
- **Related Specs:** [Local Storage & Unification](./local-storage-and-unification.md), [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Snippet Cards & Composition](../cards/snippet-cards-and-composition.md), [Terminal Cards](../cards/terminal-cards.md), [Themes & Theme Studio](../appearance/themes-and-theme-studio.md)

## Maintained records

- Implementation & TODOs: [Storage & Unification Tracker](../../maintainers/storage-and-unification.md) (`STO04`)
- Technical Design: [Portable Storage & `.summon.json` Design](../../projects/portable-storage-and-json-io-design.md)

---

## 1. Purpose & Motivation

Users need a fast, zero-cloud, human-inspectable way to:
1. **Move workspaces effortlessly between macOS and Windows** (export from Mac, import onto Windows PC in two clicks).
2. **Back up or version-control** prompts, profiles, and custom themes in Git or external drives.
3. **Share curated boards** (a single profile or full workspace) without leaking browser cookies, local directory paths, or machine-specific settings.

---

## 2. Export Scopes & Single Canonical Format

Accessible from **Settings → Privacy & Storage → Import & Export** and from **Profile Management** (`Export Profile…`).

### 2.1 Export Scopes
1. **Full Workspace Export:** Exports all Profiles, all Cards across every profile, referenced label images, portable visual preferences, and all saved **My Themes** (`customThemes`).
2. **Single Profile Export:** Exports one selected Profile, all Cards belonging exclusively to that profile (self-contained by design, since `@` references never cross profiles), referenced label images for those cards, and optionally the active custom theme if currently using one from **My Themes**.

### 2.2 Canonical Portable Format (`.summon.json`)
Summon uses **one self-contained, versioned, pretty-printed UTF-8 JSON format** (`.summon.json`) for both personal backups and Mac ↔ Windows transfers:
- **Self-Contained Label Images:** Referenced sanitized PNG label images (`≤ 1024 px` each) are embedded inline as a deduplicated SHA-256 → Base64 map (`embeddedAssets`) so transferring a board with custom card images is always a **single file** with zero archive/unzip edge cases. An optional **"Omit label images (text-only JSON)"** checkbox is available for ultra-clean Git diffs.
- **Raw Store Recovery Support:** Import also accepts a raw local `store.json` backup directly so users can recover an un-exported backup file without manual conversion.
- *(Note: A future compressed `.canvaspack` archive format for large community template galleries—see [`PRODUCT_IDEAS.md`](../../../PRODUCT_IDEAS.md) §5.1—can wrap this exact JSON envelope without changing any field semantics.)*

### 2.3 Canonical Envelope Structure
```json
{
  "format": "summon-export",
  "exportVersion": 1,
  "schemaVersion": 1,
  "exportScope": "workspace | profile",
  "exportedAt": "2026-11-28T16:00:00Z",
  "sourcePlatform": "macos | windows",
  "sanitized": false,
  "profiles": [ /* Portable Profile records */ ],
  "cards": [ /* Portable Card records (Snippet, Terminal, Browser) */ ],
  "appearance": { /* Optional portable visual preferences & active themeId */ },
  "customThemes": [ /* Portable CustomTheme records ("My Themes") */ ],
  "embeddedAssets": {
    /* Optional map of "<64-char-sha256>": "<base64 PNG>" */
  }
}
```

### 2.4 Privacy Exclusions & "Sanitize for Sharing"
- **ALWAYS Excluded (Never Exported):**
  - Strictly local machine settings (global OS shortcut keycodes, Hold-to-Peek threshold/hotkey, Launch at Login, Show in Dock/Taskbar, Auto-Paste setting, device-local terminal/agent/launcher/file-board path overrides, active Tear-Off Pin geometry).
  - **BYOK AI Provider API Keys, CLI Agent subscription sessions/paths, local Ollama/LM Studio URLs, active Git worktree directories, and AI Task / Quick Chat run transcripts.**
  - Per-card `"Last Used"` values, per-tag recent input history, and macOS security-scoped file bookmarks.
  - Live ticking Timer/Stopwatch runtime state.
  - Embedded browser cookies, sign-in sessions, browsing history, and cache.
  - Live terminal scrollback, environment variables, and running process state.
  - Unfinished blank-title drafts.
  - **Proposed integration recipes** also exclude device credentials and private destinations, fetched provider content, selected outputs, drafts, receipts and live refresh consent in every export. A portable card can retain eligible non-secret configuration, and the receiver explicitly binds its target. Sanitize for Sharing removes private targeting details by default. [Integration data and transfer rules](../integrations/connections-and-data.md#what-travels-with-a-card)
- **Optional Export Asset Controls:**
  - **"Omit label & reference images (text-only JSON)"** checkbox for ultra-clean Git diffs.
  - **"Omit managed File Board files"** checkbox (auto-defaulted ON when managed File Board payloads exceed `10 MB` so exports stay compact and within the `100 MB` import cap).
- **Optional `"Sanitize for Sharing"` Toggle** *(Default: OFF for Full Workspace migration/backup; recommended when sharing community Starter Boards per [Onboarding & Starter Boards](../workspace/onboarding-and-starter-boards.md))*:
  - Clears `terminalDirectory` / `workingDirectory` on Terminal, AI Task, and AI Quick Chat cards, local file paths on Launcher `open_target` cards, and live `shortcut` paths on File Board cards so local filesystem paths are never exposed.
  - Optional sub-checkboxes to also clear `terminalCommand`, strip saved placeholder **Presets**, and replace private/localhost `browserURL` / `launcher` URL entries (`localhost`, `127.0.0.1`, private IPs).
  - Marks `"sanitized": true` in the export envelope.

---

## 3. Import Workflow, Validation & Conflict Resolution

### 3.1 Pre-Import Validation (Before Any Live Mutation)
User clicks **`Import…`** in Settings → Privacy & Storage and selects a `.summon.json` (or raw `store.json`) file:
1. Validates file size bounds (`≤ 100 MB` total `.summon.json` payload), UTF-8 JSON structure, `format`, and `schemaVersion` (rejects unsupported future major schema versions with: `"This file was created by a newer version of Summon. Update Summon to import it."`).
2. Passes every embedded image in `embeddedAssets` through Summon's full **Image Sanitization Pipeline** (`≤ 25 MB`, `≤ 16,384 px`, `≤ 64 MP`, still-image check, metadata-stripped sRGB PNG re-encoding, SHA-256 verification). Invalid images are skipped cleanly with a warning count rather than failing text import.
3. Validates profile ownership and `@` reference integrity (detecting dangling targets, cross-profile links, or cycles and reporting them honestly before committing).

### 3.2 Interactive Import Preview Modal
Before altering any live data, Summon shows a concise **Import Preview**:
- **Summary:** Scope (`Full Workspace` or `Single Profile: "Work"`), export timestamp, source OS (`macOS` / `Windows`), Profile count, Card counts by type (`Snippets`, `Terminals`, `Browsers`), Label Image count, and Custom Theme count.
- **Cross-OS Compatibility Advisories (Non-Blocking):** e.g., `"3 Terminal cards reference macOS paths — you can assign Windows folders locally after import."`
- **Import Mode Selector** (see §3.3) + checkboxes for **Import Custom Themes into My Themes** *(default ON if present)* and **Apply Imported Active Theme** *(default OFF for additive imports; ON for Replace Workspace)*.

### 3.3 Three Clean Import Modes

| Mode | Available For | Exact Behavioral Contract |
| --- | --- | --- |
| **1. Import as New Profile(s) *(Default & Safest)*** | Workspace & Single Profile | Creates new Profile(s) without touching any existing profile or card. Generates fresh UUIDs for imported profiles and cards while **atomically remapping every `@` reference `targetCardId`** so all internal links stay 100% intact. Colliding profile names receive a clean suffix (`"Work (Imported)"`, `"Work (Imported 2)"`). Imported Custom Themes with colliding names receive `" (Imported)"`. Switches to the first imported profile. |
| **2. Add into Active Profile** | Single Profile | Appends all imported cards into the currently active profile using fresh remapped UUIDs (preserving internal `@` references among imported cards) without overwriting or conflicting with existing cards. |
| **3. Replace Entire Workspace *(Destructive)*** | Full Workspace | Requires explicit confirmation naming the current profile & card counts (`"Replace all 3 existing profiles and 48 cards?"`). Automatically saves a local recovery backup first, cleanly terminates running Terminal/Browser sessions, replaces all profiles, cards, and portable appearance preferences, prunes unreferenced image assets, and **preserves strictly local machine settings** (hotkey, startup, Dock/Taskbar, Auto-Paste, default shell). |

---

## 4. Cross-OS Portability Rules (macOS ↔ Windows)

| Field | Cross-OS Import Behavior |
| --- | --- |
| **Snippet Content & `@` References** | Lossless verbatim UTF-8 transfer (`\n` preserved; never silently rewritten). |
| **Canvas & Window Frames** | Imported verbatim as logical coordinates; clamped non-destructively to fit the destination monitor without overwriting stored frames. |
| **Label Images** | Lossless transfer via `embeddedAssets`; deduplicated locally by SHA-256 hash. |
| **Card Icons (`symbolName`)** | Resolved via the cross-OS semantic icon catalog; unavailable OS-specific symbols fall back cleanly while preserving the original stored `symbolName` for lossless round-trips. |
| **Terminal Working Directories** | `~/`-normalized paths resolve automatically under the destination OS home folder; non-existent paths fall back to Home at execution time with a subtle editor indicator allowing a per-device local override. |
| **Terminal Shell Preference** | Shells unavailable on the destination OS (e.g., `WSL` on macOS) fall back cleanly to the destination machine's Global Default Shell with an inline editor notice. |
| **Browser Home URLs** | Ordinary Home URLs are portable. Browser cookies remain strictly local (user signs in fresh on the new machine). Proposed integration recipes keep private or access-granting destinations on the originating device under §2.4. |
| **Themes & Custom Themes** | 100% portable; unrecognized future theme/blur fields are preserved intact on disk. |
| **Global Shortcut, Startup & Auto-Paste** | Ignored on import (preserved locally per machine). |

---

## 5. Concrete Examples & Edge Cases

- **Example 1 (Mac → Windows Full Transfer):** User exports `summon-mac.summon.json` on macOS (3 profiles, 65 cards, 8 embedded label PNGs, 2 custom themes), copies the single file to Windows, clicks **Import…**, reviews the preview, and picks **Replace Entire Workspace** (or **Import as New Profiles**). Everything lands intact on Windows while Windows keeps `Ctrl+Space` and PowerShell defaults.
- **Example 2 (Duplicating a Profile via Self-Import):** User exports `"Engineering"` (where Card A references Card B) and imports it back on the same machine via **Import as New Profile**. Summon creates `"Engineering (Imported)"` with brand-new remapped UUIDs for A' → B'—completely independent of the original profile.
- **Example 3 (Raw `store.json` Recovery):** User imports an old raw `store.json` backup from disk; Summon recognizes the raw snapshot format, imports all profiles and cards cleanly, and notes any missing image files without failing.

---

## 6. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-05` | Default state of `"Sanitize for Sharing"` toggle on Export | Resolved | Default **OFF** for Full Workspace exports (personal backup / Mac↔Windows transfer) and prominently toggleable on all exports. |
| `OQ-JIE-01` | Maximum `.summon.json` file size limit during import validation | Resolved | Enforce `≤ 100 MB` total JSON file cap and `≤ 25 MB` per decoded embedded image. |

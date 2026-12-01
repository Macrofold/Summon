# Feature Spec: File & Asset Drop Shelf Cards (Spatial Staging & AI Context Packs)

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Target Specification *(Proposed — not yet implemented; see [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** **Pro** *(with non-destructive downgrade guarantees; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Composable Card Outputs & Token Metrics](../composition/composable-outputs-and-token-metrics.md), [AI Transform Cards](./ai-transform-cards.md), [Local Storage & Unification](../storage/local-storage-and-unification.md), [JSON Import & Export](../storage/json-import-export.md), [Personal Cloud Sync](../sync/personal-cloud-sync.md)

## Maintained records

- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP06`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) (`OQ-CARD-*`)

---

## 1. Purpose & Motivation

Both target audiences constantly juggle recurring files and assets across apps:
- **Visual Thinkers, Designers, Founders & Knowledge Workers** repeatedly reach for the exact same SVG/PNG logos, headshots, PDF pitch decks, invoice templates, screenshots, and signature files—hunting through Finder or File Explorer every time they compose an email, Slack message, or Figma board.
- **AI Developers & Builders** repeatedly feed the same handful of local source files, architecture docs, or schema files (`Models.swift`, `schema.sql`, `README.md`) into Claude, ChatGPT, or Codex—manually opening files, selecting all, copying, and pasting filenames over and over.

A **File & Asset Drop Shelf Card** (`cardType = shelf`) solves both workflows in one clean spatial primitive:
1. **Spatial Drag-In / Drag-Out Shelf:** Drop files onto the card; press `⌃Space` over Mail, Slack, Figma, Keynote, or Claude; drag files straight out into the target app!
2. **AI Context Pack Composition:** Any plain-text / source-code files placed on a shelf can be checked/unchecked and embedded via `@MyDropShelf` inside any Snippet or AI Transform prompt—automatically emitting cleanly fenced Markdown blocks with filenames and a **live total token estimate**!

---

## 2. Two Storage Modes (Honest Local & Sandbox Design)

Because files can range from a 50 KB brand logo (meant to travel with your workspace) to a live 500-line source file edited in your local Git repo (meant to always reflect the latest saved edit on disk), every item added to a Drop Shelf operates in one of **two explicit, clearly badged modes** (card-level default selectable in the Card Editor, overrideable per item):

| Item Mode | How It Works | Best For | macOS App Store Sandbox Behavior | Sync & `.summon.json` Behavior |
| --- | --- | --- | --- | --- |
| **1. Managed Vault Copy (`managed` — Default for Media/Brand Assets)** | Copies the dropped file into Summon's local content-addressed vault (`assets/shelf/<sha256>.<ext>`, max **`25 MB` per file**, **`100 MB` per shelf**). Always available even if the original Desktop/Downloads file is moved or deleted! | Logos, PNG/SVG assets, PDF decks, invoice templates, screenshots, portable prompt reference docs. | **100% Sandbox Safe** (user drag-and-drop or file picker grants explicit one-time read access to copy into Summon's own container). | **Portable!** Travels cleanly in Personal Cloud Sync (subject to account storage quota) and `.summon.json` exports (optional `"Omit shelf files"` toggle on export). |
| **2. Live File Reference (`reference` — Default when `"AI Context Mode"` is enabled)** | Links directly to the live file path on disk (auto-normalized to `~/` when under the user's home directory). Reading or dragging always serves the **latest saved version** of the file from disk! | Active source code files (`Models.swift`, `api.ts`), local logs, Markdown docs edited in an IDE. | Uses macOS **security-scoped bookmarks** granted when the user drops or picks the file via the native picker—100% App Store sandbox compliant! If the file moves or permission expires, shows a clear amber `"Relink…"` badge on that item (never crashes or silently fakes content). | **Portable Path With Per-Device Override** (exact same model as Terminal working directories: `~/` paths resolve across macOS/Windows automatically; non-existent paths show `"File not found on this device — Relink…"` without overwriting the portable path!). |

---

## 3. On-Canvas & Drag-and-Drop UX

### 3.1 Dropping Files Onto a Shelf Card
- **Drag-to-Drop:** Dragging one or more files from Finder / File Explorer / browser / screenshot preview onto a Drop Shelf card illuminates the card border with a crisp accent drop ring (`"Drop 3 files to add"`). Releasing adds all dropped items immediately.
- **Paste & Picker Alternatives (Full Keyboard & Sandbox Accessibility):**
  - Clicking **`+ Add Files…`** on the card (or in the Card Editor) opens the native OS multi-file picker cleanly in front of the floating overlay.
  - Pressing `⌘V` / `Ctrl+V` while a Drop Shelf card is focused adds copied files or clipboard images (saving pasted screenshots automatically as timestamped PNGs, e.g., `Screenshot 2026-12-01 14.20.png`!).
- **Folder Drops:**
  - In **Asset Shelf** mode: keeps the folder reference as a draggable folder shortcut (or expands immediate files if the user picks `"Add files inside folder"`).
  - In **AI Context Mode**: prompts a quick safe preview (`"Add 12 text files from src/models/? (Skips binaries, .git, node_modules)"`) capped at `50` files per drop so accidentally dropping an entire repository never hangs Summon!

### 3.2 Dragging Files Out to External Apps
- **Drag Individual Item Out:** Grabbing any item row/thumbnail inside the Drop Shelf card and dragging it outward begins a standard OS native file drag!
  - As soon as the pointer drags past the shelf card's edge toward the underlying app (or the user holds the drag briefly / moves toward the destination window), Summon smoothly **fades out the overlay** while keeping the OS file drag alive so the user can drop the file straight into Mail, Slack, Discord, Figma, Keynote, Finder, or a browser upload box!
- **Drag All Checked / Selected Items Out:** A compact **`Drag All (4)`** handle in the shelf header lets the user drag every checked item out in one multi-file OS drag gesture.
- **Quick Per-Item Actions (Hover / Context Menu):**
  - **Quick Preview** (Spacebar / Quick Look on macOS; clean image/text preview popover on Windows),
  - **Copy File** (`⌘C`/`Ctrl+C` copies the file to OS clipboard for pasting into Slack/Mail/Finder; or **"Copy Text"** for text files),
  - **Reveal in Finder / Open in Explorer**,
  - **Remove from Shelf** (removes item from card; deletes unreferenced managed vault blob automatically—**never** deletes the user's original file on disk!).

### 3.3 Canvas Presentation
- **Standard / Larger Card (`≥ 180 × 120` pt):**
  - **Header Strip (~28 pt):** Top-left Shelf badge (`tray.and.arrow.down` / `folder-down`), card title, item count pill (`4 files` or `4 files · ~2,840 tokens` in AI Context mode), optional **`Drag All`** handle, and top-right hover **Pin (`📌`)** & **Edit (`✎`)** buttons.
  - **Item List / Thumbnail Grid:** Switchable between **Compact List** (icon/thumbnail + filename + size/token badge + optional checkbox) and **Visual Grid** (larger image/PDF thumbnails for Brand & Asset Kits!).
- **Compact Card (`< 180 × 120` pt):** Header + stacked file count badge (`4 files`); clicking opens the Card Editor (or copies AI Context text if configured).

---

## 4. AI Context Pack Mode (Composable `@` Output for Developers)

When **"AI Context Mode"** is toggled ON on a Drop Shelf card (or whenever any Snippet / AI Transform card references `@MyDropShelf`):
1. **Per-File Include Checkboxes:** Every text-readable file on the shelf shows a live checkbox (default ON for text/code files; disabled with `"Binary — skipped in text"` label for images/PDFs/archives) plus its individual estimated token count (e.g., `Models.swift · ~640 tok`).
2. **Live Total Token Badge:** The shelf header displays the live sum of all checked text files (`3/4 files · ~2,150 tokens`).
3. **Structured Emitted Output:** When referenced via `@MyDropShelf` (or when clicking **Copy Context Pack** on the shelf):
   - Emits each checked text file in list order formatted cleanly:
     ````markdown
     ### Models.swift
     ```swift
     // exact UTF-8 contents of Models.swift
     ```
     ````
   - Language tag after ```` ``` ```` is inferred automatically from file extension (`.swift`, `.ts`, `.tsx`, `.py`, `.rs`, `.go`, `.sql`, `.json`, `.md`, `.yaml`, etc.).
4. **Safety & Freshness Guards:**
   - **Live Disk Re-Read:** For `reference` items, always reads the latest saved file from disk at resolution time (so edits just saved in Cursor/Xcode are included immediately!).
   - **Binary & Encoding Guard:** Detects binary/non-UTF-8 files before reading and skips them safely with a clear notice rather than dumping garbage bytes into a prompt.
   - **Size Ceiling:** Default **`2 MB`** total UTF-8 cap per shelf text composition (configurable up to `10 MB`, still bounded by Summon's `50 MB` global cap); warns clearly if a single huge log file exceeds the cap rather than stalling.
   - **Missing File Guard:** If a checked `reference` file no longer exists on disk, resolution does **not** silently omit it—it surfaces an explicit error banner naming the missing file (`"Cannot resolve ‘Context Shelf’: ‘schema.sql’ was not found on disk. Relink or uncheck it."`).

---

## 5. Data Classification, Sync & Export

- **Portable Workspace Data:** Card metadata, view style (List/Grid), AI Context Mode toggle, ordered item metadata (names, modes, checked states, SHA-256 content hashes for `managed` items), and managed vault files (up to per-file `25 MB` / per-shelf `100 MB` caps, subject to account `2 GB` Cloud Sync soft quota).
- **Portable With Per-Device Override:** `reference` item file paths (auto-normalized to `~/` when under Home; macOS security-scoped bookmark data is strictly machine-local and never synced!).
- **`.summon.json` Export Safeguards:**
  - Export dialog displays total embedded Drop Shelf asset size and offers an **"Omit managed shelf files (keep filenames/paths only)"** checkbox (default ON when total shelf assets exceed `10 MB`, keeping `.summon.json` files lean and well within the `100 MB` import cap!).
  - **"Sanitize for Sharing"** clears all local `reference` file paths so private filesystem structures are never leaked in shared boards.

---

## 6. Concrete Worked Examples & Edge Cases

- **Example 1 (Designer Brand Kit Drop Shelf):** Designer drops `logo-light.svg`, `logo-dark.svg`, `headshot.png`, and `Brand_Deck_2026.pdf` onto a `"Brand Kit"` Drop Shelf card in Visual Grid mode (`managed` copies). While writing an email in Mail or replying in Slack, they press `⌃Space`, grab `logo-dark.svg` directly from the card, and drag it into the email—Summon fades out mid-drag and the logo attaches seamlessly.
- **Example 2 (AI Engineer Live Code Context Pack):** Developer creates a `"Core Files"` shelf in AI Context Mode (`reference` mode) containing `Store.swift`, `Models.swift`, and `Resolver.swift`. Their `@ArchitectPrompt` Snippet embeds `[Ref: @CoreFiles]`. After editing `Models.swift` in Xcode, they press `⌃Space`, uncheck `Resolver.swift` (irrelevant to this task), see the header update to `2 files · ~1,890 tokens`, and click `@ArchitectPrompt` → fresh contents of both files auto-paste cleanly into Claude!
- **Example 3 (Original File Deleted After Dropping in Managed Mode):** User drags `invoice-template.pdf` from Downloads onto a `managed` Drop Shelf, then empties their Downloads folder. The Drop Shelf still holds its clean vault copy and drags out reliably forever.
- **Example 4 (Mac App Store Sandbox Permission Refresh):** User imports a `.summon.json` containing `reference` file `~/Projects/app/schema.sql` onto macOS App Store edition. Because the sandbox requires explicit user consent before reading external paths, the item displays an honest amber `"Grant Access…"` button; clicking once selects the file/folder via the native picker and grants a persistent security-scoped bookmark!

---

## 7. Open Questions & Needs-Design Items

| ID | Topic | Status | Recommended Default / Notes |
| --- | --- | --- | --- |
| `OQ-CARD-08` | Drag-out overlay fade timing so macOS and Windows native drag sessions never cancel when the overlay hides | Needs technical design | Verify native OS drag-session behavior on macOS and Windows when making the overlay visually transparent / non-activating during an active outward drag so files always drop reliably into the underlying application. |
| `OQ-CARD-09` | Default per-file and per-shelf size caps for Managed Vault items (`25 MB` / `100 MB`) | Open | Keep `25 MB` per file and `100 MB` per shelf (fits comfortably within the `2 GB` Personal Cloud Sync quota and `100 MB` `.summon.json` cap while covering PDFs, logos, screenshots, and source files). |

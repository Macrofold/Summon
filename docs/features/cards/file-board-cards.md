# Feature Spec: File Board Cards (`file_board` — Cross-Space File, Screenshot & Asset Staging)

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS, Windows, and Cloud Sync backend; physical cross-Space/Explorer drag-out verification tracked in [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** **All Tiers (Included in Summon Free)** *(within Free's `1` workspace / `15` active card capacity; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md), [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md), [Local Storage & Unification](../storage/local-storage-and-unification.md), [JSON Import & Export](../storage/json-import-export.md), [Personal Cloud Sync](../sync/personal-cloud-sync.md)
- **Related Research:** [Community Workflow Research §3.2 (Cross-Space File & Screenshot Staging)](../../research/desktop-agent-and-hud-workflows.md#32-finding-6--cross-space-multi-file--screenshot-staging-rmacapps-dropover--yoink-patterns)

## Maintained records

- Technical Design: [Wave 3: Workbench Cards, Spatial Zones & Billing Design](../../projects/workbench-cards-and-wave3-design.md)
- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP06`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) *(`OQ-CARD-08`–`09` resolved)*

---

## 1. Purpose & Motivation

Dragging files across full-screen macOS Spaces, maximized Windows desktops, or buried Finder/Explorer windows is awkward—and hunting through Downloads or nested folders every day for the same company logo, headshot, PDF deck, or invoice template wastes constant small bursts of attention.

**File Board Cards (`cardType = file_board`)** give every Summon profile a persistent, visual staging board for files, screenshots, images, documents, and folders:
1. **Temporary Cross-App / Cross-Space Batch Staging:** Collect 4 screenshots, PDFs, or images from different apps onto a File Board (even **Pinned** to the corner of your screen!), switch to Mail, Slack, Keynote, or Figma, and drag one—or **`Drag All`**—straight into your destination window!
2. **Permanent Brand & Document Kits:** Keep recurring SVG/PNG logos, transparent headshots, pitch decks, and contract templates organized spatially per profile, always one `⌃Space` / `Ctrl+Space` away.

---

## 2. Two Explicit Storage Modes (Vault Copy vs. Live Local Shortcut)

Every File Board sets a default storage mode in its Card Editor (overrideable per item, clearly badged):

| Item Mode | How It Works | Best For | macOS App Store Sandbox Behavior | Sync & `.summon.json` Behavior |
| --- | --- | --- | --- | --- |
| **1. Managed Vault Copy (`managed` — Default)** | Copies the dropped/pasted file into Summon's local content-addressed vault (`≤ 25 MB` per file, `≤ 100 MB` per File Board). Stays available even if the original file in Downloads/Desktop is later moved or deleted! | Brand logos (SVG/PNG), headshots, screenshots, PDF pitch decks, reusable document templates. | **100% Sandbox Safe** (user drag-in, paste, or file picker grants explicit read access to copy into Summon's own container). | **Portable!** Syncs lazily via Personal Cloud Sync (within the `2 GB` account soft quota) and embeds optionally in `.summon.json` exports. |
| **2. Live Local Shortcut (`shortcut`)** | Stores a pointer to the file or folder in place on disk (auto-normalized to `~/` when under the user's home folder) without duplicating disk space. | Large videos, `.zip` archives, active project folders, or live Keynote/PSD files edited in place. | Uses macOS **security-scoped bookmarks** created on drop/pick—100% App Store compliant! Shows a calm `"Relink…"` button if moved or on a new machine before access is granted. | **Portable Path With Per-Device Override** (`~/` paths resolve across macOS/Windows automatically; missing paths show `"Not on this device — Relink…"` without overwriting the synced path). |

---

## 3. Adding, Inspecting & Dragging Files Out

### 3.1 Adding Items to a File Board
1. **Drag & Drop In:** Dragging one or more files or folders from Finder, File Explorer, a web browser, or macOS's floating screenshot thumbnail onto a File Board highlights the card with an accent drop ring (`"Drop 4 items"`).
   - *(Optional Tear-Off Pin Synergy)*: Pinning a File Board (`📌`) keeps it floating above full-screen apps so you can drag items from Space 1 → onto the pinned File Board → switch to Space 2 → drag them right off!
2. **Direct Clipboard Paste (`⌘V` / `Ctrl+V`):** Focusing a File Board and pressing Paste adds:
   - Copied files from Finder / File Explorer,
   - **Clipboard screenshots/images** (saved automatically into the Managed Vault as clean timestamped PNGs, e.g., `Screenshot 2026-12-02 18.25.png`), or
   - **Web URLs** (saved as a draggable `.webloc` / `.url` link tile with page domain label!).
3. **Native Picker Button (`+ Add…`):** Opens the OS multi-file/folder picker cleanly in front of the Summon overlay.

### 3.2 Dragging Items Out Into Any App
- **Single-Item Drag Out:** Dragging any tile or row inside the File Board starts a native OS file drag!
  - As soon as the pointer drags past the File Board's outer edge toward the underlying app, Summon smoothly **fades the overlay out** while keeping the OS file drag active—dropping cleanly into Mail, Slack, Discord, Figma, Keynote, Finder/Explorer, or browser upload zones!
- **Batch Drag Out (`Drag All` / Multi-Select):**
  - `⌘+Click` / `Ctrl+Click` or `Shift+Click` selects multiple items on the board, OR grab the header's **`Drag All (N)`** pill to drag every item on the File Board out in one multi-file OS drag!
- **Per-Item Quick Actions (Hover / Context Menu / Keyboard):**
  - **`Space` (Quick Preview):** Native Quick Look preview on macOS; clean image/PDF/text preview popover on Windows.
  - **`Double-Click` / `Enter`:** Opens the file or folder in its default OS application (and dismisses Summon cleanly).
  - **`⌘C` / `Ctrl+C`:** Copies the file(s) to the OS clipboard ready to paste into Slack, Mail, or Finder/Explorer.
  - **`Reveal in Finder` / `Open in Explorer`**.
  - **`Remove from Board`** (`Delete` / `Backspace` — removes the item from the File Board and prunes unreferenced Managed Vault copies; **never** deletes the user's original file on disk!) + **`Clear Board`** (with `5`-second inline **`Undo`**).

### 3.3 Canvas Presentation
- **View Toggle in Card Header:** Switchable in 1 click between **Visual Grid** (crisp image/PDF/icon thumbnails—ideal for Brand Kits & screenshots) and **Compact List** (icon + filename + file size).
- **Compact Fallback (`< 170 × 110` pt):** Renders header + item count pill (`6 items`); clicking opens the File Board in the Card Editor / expanded popover.

---

## 4. Data Classification, Sync & Export

- **Portable Workspace Data:** Board metadata, Grid/List view mode, storage mode default, ordered item entries, and Managed Vault SHA-256 blobs (`≤ 25 MB`/file, `≤ 100 MB`/board).
- **Portable With Per-Device Override:** `shortcut` file/folder paths (`~/` normalized).
- **Strictly Local:** macOS security-scoped bookmark blobs and multi-select UI state.
- **`.summon.json` Export Controls:** Includes an **"Omit managed File Board files"** checkbox (auto-defaulted ON when managed board files exceed `10 MB`) and strips local `shortcut` paths when **"Sanitize for Sharing"** is enabled.

---

## 5. Concrete Worked Examples & Edge Cases

- **Example 1 (Cross-Space Screenshot & PDF Gathering):** User pins an `"Inbox Staging"` File Board card (`📌`), takes 3 screenshots from Chrome on Desktop 1 (`⌃⇧⌘4` → pastes with `⌘V` onto the File Board), drags a PDF from Finder on Desktop 2 onto it, switches to Gmail on Desktop 3, grabs **`Drag All (4)`**, and drops all 4 attachments into their email at once—then clicks **`Clear Board`**.
- **Example 2 (Permanent Founder Brand Board):** Founder keeps `logo-dark.svg`, `logo-light.png`, `headshot.jpg`, and `Pitch_Deck.pdf` on a `"Brand Assets"` File Board in Visual Grid mode (`managed` copies). Even after emptying their Downloads folder months later, every asset drags cleanly into Slack, Notion, or podcast guest forms anytime.
- **Example 3 (Oversized File Dropped in Managed Mode):** User drops a `400 MB` video file onto a `managed` File Board. Instead of failing with a dead error, Summon explains `"Files over 25 MB can't be copied into the Vault"` and offers a 1-click **`Add as Local Shortcut Instead`** button!

---

## 6. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-CARD-08` | Outward native drag-session handoff while fading the Summon overlay on macOS & Windows | **Resolved** | Keep overlay window ordered in while animating `alpha = 0` + click-through until `draggingSession(_:endedAt:)` / drag completion fires, verified on Windows via `EXP-W3-FILE-DRAG` ([Wave 3 Design §5.2](../../projects/workbench-cards-and-wave3-design.md#52-outward-os-drag-session-continuity-while-fading-overlay-oq-card-08-resolved--exp-w3-file-drag)). |
| `OQ-CARD-09` | Default `25 MB` per-file / `100 MB` per-board Managed Vault limits | **Resolved** | Confirmed (`≤ 25 MB`/file, `≤ 100 MB`/board) reusing content-addressed SHA-256 `assets/` sync with 1-click fallback to `Live Local Shortcut` ([Wave 3 Design §5.1](../../projects/workbench-cards-and-wave3-design.md#51-payload-vault-asset-gc-guard--security-scoped-bookmarks-oq-card-09-resolved)). |

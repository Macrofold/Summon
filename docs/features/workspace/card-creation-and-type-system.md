# Feature Spec: Generalized Card Creation, Type System & Visual Labels

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(All 10 active MVP card types implemented & automated-verified across macOS and Windows; 2 card types (`reference`, `timer`) remain **Deferred Post-MVP** — see [MVP Rollout Plan](../../roadmap/mvp.md))*
- **Last Updated:** `2026-12-07`
- **Related Specs:** [Spatial Canvas & Layout](./spatial-canvas-and-layout.md), [Generalized Composition Engine](../composition/README.md), [AI & Agent Suite](../ai/README.md), [Card-Type Specs](../cards/README.md), [Themes & Theme Studio](../appearance/themes-and-theme-studio.md), [JSON Import & Export](../storage/json-import-export.md), [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md)

---

## 1. Purpose & Motivation

Summon is designed as an extensible **composable card platform** rather than a single-purpose clipboard box. Built on the **12 immutable card types in the MVP design** (10 active and two deferred), the card creation, identity, labeling, `@` composition, Tear-Off Pinning, and visual badge systems are generalized so every card plugs seamlessly into the same creation flow, canvas chrome, sync engine, and `.summon.json` persistence contract.

---

## 2. Generalized Immutable Card Type System

### 2.1 Core & Expanded Card Types
Every card has an **immutable `cardType`** selected at creation time:

| Type ID | Display Name | Top-Left Badge Icon (macOS SF / Win Lucide) | Availability | Primary Activation Action | Running-State Eligible | Default Title |
| --- | --- | --- | --- | --- | --- | --- |
| `snippet` | **Snippet** | `doc.on.doc` / `copy` | All Tiers | Resolves `@` references & inline `{{...}}` tags and copies (or auto-pastes) plain text | No | `Untitled Snippet` |
| `terminal` | **Terminal** | `terminal` / `terminal` | All Tiers *(Direct/Win)* | Runs configured `cd <dir> && <cmd>` (evaluating `{{...}}`) when idle (no-op if any process is running) | **Yes** — detects any live child/foreground process | `Terminal Action` |
| `browser` | **Browser** | `globe` / `globe` | All Tiers | Expands into saved browser window size & loads configured Home URL (or restores live session) | **Yes** — active whenever web session is alive (expanded or minimized) | `Web Page` |
| `checklist` | **Checklist** | `checklist` / `list-checks` | All Tiers | Toggles checkboxes inline on canvas; header click opens editor or copies checked `@` clause output | No | `Checklist` |
| `scratchpad` | **Scratchpad** | `note.text` / `sticky-note` | All Tiers | Rich-Markdown editor inline on canvas (with 1-click Read-Only Cheat Sheet Lock `🔒`) | No | `Scratchpad` |
| `reference` *(Post-MVP)* | **Reference** | `swatchpalette` / `palette` | Post-MVP | Deferred post-MVP: clickable **Color Swatch Palette** or **Zoomable Reference Image** | No | `Reference` |
| `launcher` | **Launcher** | `bolt.fill` / `zap` | All Tiers | Launches parameterized URL/deep link, runs Apple Shortcut (macOS), opens app/folder, or runs preset | No | `Launcher` |
| `macro` | **Macro** | `square.stack.3d.up` / `layers` | All Tiers | Runs an ordered multi-step sequence of existing cards with unified up-front input prompting | **Yes** — active while macro steps or delays execute | `Macro` |
| `timer` *(Post-MVP)* | **Focus Timer** | `timer` / `timer` | Post-MVP | Deferred post-MVP: starts/pauses Pomodoro, countdown, or stopwatch inline on canvas | **Yes** — active while timer is ticking | `Focus Timer` |
| `file_board` | **File Board** | `tray.and.arrow.down` / `folder-down` | All Tiers | Drag/paste files, screenshots, logos, and PDFs onto the board and drag them out across Spaces/apps | No | `File Board` |
| `ai_task` | **AI Task** | `sparkles` / `wand-sparkles` | All Tiers | Runs 1-click or input-driven AI/Agent task (subscription CLI agent + worktree, API key, Ollama, or Apple Intelligence) with UI-fied result & chat | **Yes** — pulses while running; **Amber** when waiting for input/approval | `AI Task` |
| `ai_chat` | **AI Quick Chat** | `bubble.left.and.terminal` / `message-square-code` | All Tiers, subject to route and edition | Opens a native chat on macOS for eligible model routes, or a Direct-edition CLI conversation on supported platforms | **Yes** — active while session is alive; **Amber** when waiting for input | `AI Quick Chat` |

**Proposed Integration card type.** A native Integration card holds one configured service view, form or control. Its face exposes the selected target and the recipe’s primary action. Inspecting it opens details. The [integration catalog](../integrations/README.md) also offers recipes that create an existing Browser, Launcher, AI Task or eligible AI Quick Chat card. The recipe shows the resulting type before creation, and the immutability contract below applies to it.

### 2.2 Immutability Contract
- **Locked After Creation:** Once a card is created with a `cardType`, its type **cannot be changed**.
- **Clear Communication:**
  - The New Card Type Picker footer states: **`"Card type is permanent"`**.
  - Inside the Card Editor header, the card's type is shown as a read-only pill badge with tooltip `"Card type is locked after creation"`.
- **Rationale:** Each card type has fundamentally different lifecycle semantics (e.g., snippet `@` reference targets, running OS PTY processes, persistent browser sessions). Immutability eliminates broken references, orphaned processes, and ambiguous state migrations.

---

## 3. New Card Type Picker Modal

Triggered whenever the user clicks **`+ New`** (from the Master List or HUD).

### 3.1 Layout & Ordering
- Compact floating modal centered over the overlay showing:
  - Header: **`New Card`** + subtitle `"Choose a card type for <Active Profile Name>"`.
  - **Typeahead Search Input:** Focused immediately on open (`"Filter…"`), matching against each type's display name, subtitle, and rich search keywords (e.g., typing `"shell"`, `"zsh"`, `"pwsh"`, `"npm"` matches **Terminal**; `"url"`, `"chrome"`, `"localhost"` matches **Browser**; `"prompt"`, `"copy"`, `"text"` matches **Snippet**; `"todo"`, `"toggle"`, `"pre-flight"` matches **Checklist**; `"note"`, `"markdown"`, `"cheat"` matches **Scratchpad**; `"palette"`, `"swatch"`, `"diagram"` matches **Reference**; `"shortcut"`, `"link"`, `"open"` matches **Launcher**; `"sequence"`, `"workflow"`, `"stream deck"` matches **Macro**; `"pomodoro"`, `"countdown"` matches **Focus Timer**; `"file"`, `"drop"`, `"screenshot"`, `"brand"` matches **File Board**; `"agent"`, `"claude"`, `"codex"`, `"worktree"`, `"rewrite"` matches **AI Task** & **AI Quick Chat**).
  - **Fixed Deterministic 3-Column Compact Grid (Preserving Spatial Muscle Memory):**
    - Types remain in a fixed, predictable 3-column layout grouped across three intuitive sections: **Compose & Notes** (`Snippet`, `Checklist`, `Scratchpad`), **Run & Stage** (`Terminal`, `Browser`, `Launcher`, `Macro`, `File Board`), and **AI & Agents** (`AI Task`, `AI Quick Chat`). Tiles NEVER silently reorder based on recency; instead, recently used types display an in-place **`Recent`** badge.
    - Compact tiles display icon + title cleanly; hovering any tile immediately (`0 ms`) displays a rich styled hover popover card with its full description.
    - All active MVP card types are unlocked on **Summon Free** up to `1` Workspace and `15` active Cards; clicking `+ New` when already at `15` active cards on Free opens the calm `$29` `Summon Pro` upgrade sheet (see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md)).
  - **Empty Search State:** If the filter matches zero card types, displays `"No card types match ‘<query>’"` cleanly without collapsing modal height.

**Proposed library entry.** **Browse Card Library** opens recipes for local cards and integrations, reusable layouts and Starter Boards. In the picker, show matching shipped recipes after matching card types, preserving the core grid order and quick-capture shortcuts. Show the empty search state only if both groups are empty. Choosing a recipe opens its preview. [Card Library](../integrations/role-library.md) · [Integration setup](../integrations/card-behavior.md#create-a-card)

### 3.2 Keyboard & Mouse Interaction (Zero-Friction 1-Click Creation)
- `←` / `→` (and `↑` / `↓`) cycles through visible card type options cleanly (wrapping around).
- Hovering a card highlights it and updates selection seamlessly.
- `Enter` (or clicking a type card):
  - **Zero-Config Quick-Capture Cards (`Scratchpad`, `Checklist`, `File Board`):** Create **immediately in 1 click** directly onto the canvas (with optional blank title and universal hover-pen inline renaming on the card) without gating behind a setup modal!
  - **Configured Cards (`Snippet`, `Terminal`, `Browser`, `Launcher`, `Macro`, `AI Task`, `AI Quick Chat`):** Proceed to quick inline configuration / Shared Card Editor (with `"Title (optional)"` on step 2 where defaults apply) so the user can configure content, command, URL, or provider immediately.
- `Esc` (or clicking the modal scrim / `×`) cancels creation cleanly without creating an orphan card.

---

## 4. Top-Left Card Type Badge & Configurable Running Glow

Every card on the canvas displays its **Card Type Corner Badge** in the top-left corner (`5–8` pt inset):
- **Idle State:** Crisp, subtle type icon tinted harmonically with the card's foreground color so it signals card type at a glance without overpowering the title or hero visual.
- **Active / Running State (Terminal, Browser, Focus Timer, Macro, AI Task, and AI Quick Chat cards):**
  - The top-left type icon transitions to the user's configured **Running Glow Color** (default `#3B82F6` soft electric blue) and emits a **soft, smooth pulsating glow** (gentle breathing radius/opacity loop; **Amber** attention state when an `AI Task` or `AI Quick Chat` pauses waiting for user approval/input).
  - Under OS **Reduce Motion**, the glow renders as a crisp, steady static halo (zero pulsing animation).
  - The glow color is customizable in **Theme Studio → Card Surface & Glow** via 6 curated presets (`#3B82F6` Blue, `#06B6D4` Cyan, `#10B981` Emerald, `#8B5CF6` Violet, `#F43F5E` Rose, `#F59E0B` Amber) or any custom hex color from the color picker, and is saved per custom theme as well.

---

## 5. Card Visual Labels (`Text`, `Icon`, `Image`) & Cross-OS Icon Portability

Every card (regardless of `cardType`) shares the same Appearance section inside the Card Editor:

### 5.1 Label Modes
1. **Text Only (`text`):** Shows the card's title cleanly centered on the tile.
2. **Icon (`icon`):**
   - Searchable, categorized icon picker popover across 9 categories (**Writing, Code, Research, Planning, People, Personal, Communication, Media, Tools** — 126 curated icons) with a toggle for **"Show title on card"** (default `true`; turning `false` turns the icon into a large hero visual).
   - **Cross-OS Icon Resolution (macOS SF Symbols ↔ Windows Lucide Icons):**
     - **Canonical Identifier:** Existing curated catalog keys (e.g., `doc.text`, `terminal`, `globe`, `sparkles`, `arrow.triangle.branch`, `ladybug`, `dice`, `lock.shield`) serve as the **stable cross-OS icon ID** stored in workspaces, exports, and Cloud Sync—requiring zero migration of existing macOS cards.
     - **macOS Rendering:** Resolves directly to native **SF Symbols** (runtime OS-availability filtered so symbols introduced in newer macOS versions never render blank on older releases).
     - **Windows Rendering:** Maps every curated catalog key and UI badge 1:1 to a crisp uniform-stroke **Lucide** vector icon (MIT-licensed). Core badges and representative mappings:

       | Canonical ID | Role / Category | macOS (SF Symbol) | Windows (Lucide) |
       | --- | --- | --- | --- |
       | `doc.on.doc` | Snippet Card Badge | `doc.on.doc` | `copy` |
       | `terminal` | Terminal Card Badge / Code | `terminal` | `terminal` |
       | `globe` | Browser Card Badge / Research | `globe` | `globe` |
       | `doc.text` | Default Icon / Writing | `doc.text` | `file-text` |
       | `chevron.left.forwardslash.chevron.right` | Code | `chevron.left.forwardslash.chevron.right` | `code-2` |
       | `arrow.triangle.branch` / `arrow.triangle.pull` | Git Branch / PR | `arrow.triangle.branch` / `arrow.triangle.pull` | `git-branch` / `git-pull-request` |
       | `ladybug` / `lock.shield` / `bolt` | Bug / Security / Performance | `ladybug` / `lock.shield` / `bolt` | `bug` / `shield-check` / `zap` |
       | `sparkles` / `lightbulb` / `brain` | Polish / Idea / Thinking | `sparkles` / `lightbulb` / `brain` | `sparkles` / `lightbulb` / `brain` |
       | `checklist` / `target` / `dice` | Checklist / Goal / RPG Dice | `checklist` / `target` / `dice` | `list-checks` / `target` / `dices` |

     - **Unknown / Unavailable Icon Fallback:** If a card carries an icon identifier unavailable on the current OS or OS version, Summon NEVER renders an empty broken box—it falls back gracefully to the card type's default icon (or shows the card title cleanly) while **preserving the original stored `symbolName` untouched** so re-opening the workspace on the originating OS restores the exact original symbol.
3. **Image (`image`):**
   - User picks a still image file via the native OS file picker (which MUST always activate cleanly in front of the floating overlay—never grayed out or hidden behind it).
   - Optional **"Show title on card"** toggle (default `true`; turning `false` turns the image into a full hero visual).
   - **Strict Security & Sanitization Pipeline (Both macOS & Windows):**
     - **Allowed Formats:** Still raster images only (`PNG`, `JPEG`, `WebP`, `TIFF`, `GIF`, `BMP`, `HEIC`/`HEIF`, `ICNS`/`ICO`). Rejects `SVG`, `PDF`, executables, and non-image files with a clear inline error banner.
     - **Pre-Decode Bounds:** Rejects files larger than **25 MB**, or images whose dimensions exceed **16,384 px** on any edge or **64,000,000 total pixels** (pixel-bomb protection before allocating pixel buffers).
     - **Sanitization & Normalization:** Decodes with EXIF orientation applied, downsamples proportionally to a maximum dimension of **1,024 px**, and re-encodes to clean sRGB **PNG** (preserving alpha transparency while stripping all EXIF/GPS/XMP/comment metadata).
     - **Content-Addressed Deduplication:** Stored locally as `assets/<sha256-hex>.png` (`64` lowercase hex characters). Deleting the last card referencing an asset automatically prunes the unreferenced PNG file.
     - **Zero Copy Overhead:** Label images are purely visual and are NEVER touched when copying snippet text.

### 5.2 Adaptive Light/Dark Card Colors & Contrast
- **11 Curated Adaptive Card Color Presets** (`Theme Default` + `Porcelain`, `Slate`, `Mist`, `Sage`, `Sand`, `Peach`, `Rose`, `Lavender`, `Midnight`, `Forest`): each preset pairs validated WCAG AA Light Mode colors (`backgroundColorHex` / `foregroundColorHex`) with paired Dark Mode colors (`darkBackgroundColorHex` / `darkForegroundColorHex`), adapting automatically when switching Light ↔ Dark appearance. Newly created cards remember and reuse the user's last edited card color.
- **Independent Light & Dark Customization:** Per-mode swatches + native OS Color Picker, plus automatic derived dark fallback for legacy single-mode cards.
- **Honest Contrast Feedback:** Displays a live WCAG 2.1 contrast warning badge whenever active-mode foreground/background contrast drops below `4.5:1`.

---

## 6. Shared Card Editor Lifecycle

All card types share one movable, 8-edge-resizable **Shared Card Editor** (`default 520 × 610`, `min 420 × 440`, opening contextually adjacent to the edited card on macOS—left/right/above/below with a clean gap—and freely draggable):
- **Header:** Optional **Back** button (when navigated via an inline `@` chip or backlink), `"Edit Card"`, immutable Card Type pill, honest persistence indicator (`Saved` / `Saving…` / `Unsaved — Retry`), quick primary action button (`Copy` / `Run` / `Open Browser`), and Close (`×`).
- **Common Top Fields:** **Title** (optional for `Scratchpad`, `Checklist`, and `File Board`; non-empty required for referenceable/action cards where clearing it stores a recoverable `CardDraft` without corrupting the last valid stored title), plus optional **Description**. Every card title can also be edited inline directly on the canvas or pinned card via its hover-revealed pencil icon.
- **Type-Specific Configuration Section:**
  - `snippet`: Rich `@` composable editor, `{{variable}}` autocomplete & toggle, live Token/Word/Char footer counter, and live **Used by** backlinks.
  - `terminal`: Working directory + Choose… folder picker, Windows/per-card Shell selector, Command on Card Click (with `{{variable}}` support), Show interactive terminal on canvas card toggle, full embedded live terminal toolbar + PTY view, and live **Used by** backlinks.
  - `browser`: Home URL field (with `{{variable}}` support), session status, Open/Minimize/Close controls, Open in System Browser (`↗`), remember-window-size reset, and live **Used by** backlinks.
  - `checklist`: Reorderable checklist item builder, per-item `@` card linking & default-checked toggle, separator/Markdown options, quick Copy/Reset bar, and live **Used by** backlinks.
  - `scratchpad`: Rich-Markdown editor + formatting toolbar, Read-Only Lock toggle, Word/Char/Token footer, Copy All/Clear controls, and live **Used by** backlinks.
  - `reference`: Sub-mode switcher (`Color Palette` / `Reference Image`), swatch builder + bulk CSS/Tailwind importer or sanitized image slot, and live **Used by** backlinks.
  - `launcher`: Launcher kind picker (`URL / Deep Link`, `Apple Shortcut`, `Open App/File/Folder`, `Workspace Preset`), target/input fields with `{{...}}` support, confirmation & dismiss toggles, and live **Used by** backlinks.
  - `macro`: Reorderable step builder (`@` card steps + Delay/Pin/Switch Profile), error policy (`Stop on error` vs `Continue`), dismiss setting, and live **Used by** backlinks.
  - `timer`: Mode switcher (`Pomodoro` / `Countdown` / `Stopwatch`), duration/cycle controls, chime & completion-action settings, and live **Used by** backlinks.
  - `file_board`: Visual Grid/List toggle, Managed Vault vs. Live Local Shortcut default, item list with Quick Preview/Relink/Clear controls.
  - `ai_task`: Unified Model/Agent picker (`Settings → AI & Agents`), composable prompt editor (`@` refs + `{{...}}` tags + Presets), CLI Agent folder/branch/isolated-worktree/permission controls, notification & delivery settings, and live **Used by** backlinks.
  - `ai_chat`: CLI Agent & Model picker, Working Folder + optional isolated-worktree toggle, optional kickoff prompt, and notification toggle.
- **Collapsible Appearance Section:** Label mode (`Text` / `Icon` / `Image`), Show Title toggle, live mini-card preview, Color Presets, custom swatches/pickers, Dedicated Canvas Visibility toggle, and **Delete Card** button. Defaults collapsed on Terminal and Browser cards (keeping live terminal and URL controls above the fold) and accessible below the body on Snippet cards.
- **Debounced Non-Blocking Autosave:** Edits autosave automatically (~250 ms debounce) without blocking typing; closing the editor or quitting flushes immediately.

---

## 7. Concrete Examples & Edge Cases

- **Example 1 (Typeahead Card Creation):** User presses `⌃Space`, clicks `+ New`, types `term`, and presses `Enter`. The picker filters to **Terminal** immediately, creates `"Terminal Action"` on the canvas, marks `Terminal` as `Recent` in its existing slot, and opens the Card Editor ready for directory and command input.
- **Example 2 (Cross-OS Icon Round-Trip):** User creates a card on macOS using a macOS-specific SF Symbol not in the shared Windows icon pack, then exports and imports the workspace onto Windows. On Windows, the card cleanly falls back to a crisp default icon (no broken box), and the original `symbolName` remains intact in the card data if exported back to macOS.
- **Example 3 (Blank Title Recovery):** User opens a card titled `"PR Review"`, accidentally clears the entire Title field, and presses `Esc` or quits Summon. The canonical card title remains `"PR Review"` (so backlinks and `@` chips never show blank labels), while the unfinished empty draft is tracked cleanly; reopening the editor lets the user fix or keep `"PR Review"`.
- **Example 4 (Invalid Image Upload):** User attempts to pick a 40 MB PSD or an SVG file as a card label image. Summon rejects it before decoding and shows an inline error message in the Appearance section without crashing or corrupting the card.

---

## 8. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-CCT-01` | Default Appearance section expansion state in Card Editor | Resolved | Defaults collapsed on Terminal and Browser cards (prioritizing live terminal/URL controls above the fold) and accessible below the body on Snippet cards. |

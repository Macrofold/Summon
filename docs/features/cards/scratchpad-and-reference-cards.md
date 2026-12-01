# Feature Spec: Scratchpad Cards & Glanceable Reference Cards

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Target Specification *(Proposed — not yet implemented; see [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** `Scratchpad` cards and `Reference` cards (`Markdown` & `Image` sub-modes) are **Basic (Free)**; `Reference` **Color Swatch Palette** mode and referencing `@Scratchpad` / `@Reference` inside parent prompts are **Pro** *(see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md), [Composable Card Outputs & Token Metrics](../composition/composable-outputs-and-token-metrics.md), [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md), [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md)

## Maintained records

- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP03`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) (`OQ-CARD-*`)

---

## 1. Purpose & Motivation

Summon intentionally keeps **Snippet cards** header-only so copy buttons stay crisp and clutter-free. However, both AI developers and visual knowledge workers also need two complementary on-canvas text/visual primitives whose content is meant to be **typed into** or **read at a glance** directly on the spatial board:

1. **Scratchpad Card (`scratchpad`):** Zero-friction live editable brain-dump surface. Press `⌃Space`, click directly into the card, type a fleeting thought, debugging clue, or call note, press `Esc`—back in your app in 3 seconds without ever launching Notes or Obsidian.
2. **Reference / Cheat Sheet Card (`reference`):** Read-optimized visual reference surface displayed cleanly right on the canvas (Markdown tables, keyboard shortcut cheat sheets, interactive 1-click Color Swatch palettes, or zoomable reference diagrams/images)—designed to shine with **Hold-to-Peek** and **Tear-Off Pinning**.

---

## 2. Scratchpad Cards (`cardType = scratchpad`)

### 2.1 Core On-Canvas Behavior
- **Always Directly Editable (When Card Size `≥ 160 × 100` pt):**
  - **Header Strip (~26 pt):** Top-left Scratchpad badge (`note.text` / `sticky-note`), card title, subtle live `Save` status dot when dirty, and top-right hover controls: **Copy All (`⧉`)**, **Clear (`⌫`)**, **Pin (`📌`)**, and **Edit (`✎`)**.
  - Dragging the header strip moves the card; dragging any of the 8 outer edges resizes it smoothly.
  - **Editable Body Surface:** Clicking anywhere inside the body places the text caret immediately so the user can type, paste, select, and scroll plain text or lightweight Markdown directly on the canvas—**without** opening the modal Card Editor and **without** dismissing Summon!
  - **Compact Fallback (`< 160 × 100` pt):** Displays header + muted 2-line preview; clicking opens the Shared Card Editor focused in the Scratchpad text area.
- **Autosave & Undo:**
  - Debounced non-blocking autosave (~250 ms) with immediate synchronous flush on overlay dismiss, profile switch, or app quit.
  - Full standard undo/redo (`⌘Z` / `⇧⌘Z` on macOS; `Ctrl+Z` / `Ctrl+Y` on Windows).
- **Safe 1-Click Clear:**
  - Clicking **Clear (`⌫`)** empties the Scratchpad text and immediately shows a `5`-second inline undo bar inside the card (`"Scratchpad cleared — Undo"`) AND records a pre-clear Version History snapshot if the card had non-empty text, so accidental clears are always recoverable!
- **Copy All (`⧉`) & Master List Activation:**
  - Clicking **Copy All** (or clicking the Scratchpad row in the Master List) copies the Scratchpad's full text to the clipboard (respecting Auto-Paste settings, or `⌥+Click`/`Alt+Click` copy-only). If empty, shows `"‘<Title>’ is empty"`.
- **Keyboard & Escape Layering:**
  - While typing inside an on-canvas Scratchpad, `Enter`, `Space`, and typing NEVER trigger canvas shortcuts or Quick-Jump.
  - Pressing **`Esc`** while focused inside a Scratchpad commits edits and **releases text focus back to the canvas** (pressing `Esc` a second time dismisses the Summon overlay; pressing the global summon hotkey `⌃Space` / `Ctrl+Space` flushes edits and dismisses immediately in one stroke!).
- **Optional Timestamp Insert Shortcut:** `⌘⇧D` (macOS) / `Ctrl+Shift+D` (Windows) inserts a clean local timestamp header (e.g., `## 14:20 — `) at the caret for quick running daily logs.

### 2.2 Composable `@` Output
- Referencing `@DailyScratchpad` inside a Snippet or AI Transform card embeds the Scratchpad's live text verbatim (e.g., building `@EndOfDayStandup` or `@AskClaudeWithNotes` automatically from notes jotted all day).

---

## 3. Glanceable Reference / Cheat Sheet Cards (`cardType = reference`)

Reference cards are **read-first, non-editing** surfaces on the canvas (all content authoring happens calmly inside the Shared Card Editor so users never accidentally scramble a cheat sheet while clicking or peeking!).

Every Reference card chooses one of **three visual content sub-modes** (switchable in the Card Editor):

### 3.1 Sub-Mode A: Formatted Markdown & Tables (`markdown` — Default)
- Renders clean, theme-harmonious **GitHub-Flavored Markdown** directly inside the card tile:
  - Headings (`#`, `##`, `###`), bold/italic/strikethrough, inline `code`, syntax-tinted fenced code blocks (with a hover 1-click **Copy Block** button on each code block!), bullet/numbered lists, blockquotes, horizontal rules, and crisp **compact tables** (ideal for keyboard shortcut maps like Vim, Blender, Figma, SQL, or RPG stat blocks).
  - Clicking a standard `https://` / `http://` link inside a Reference card opens it in the user's default system browser.
  - Scrollable vertically when content exceeds the card frame; respects **Reading Text Scale** and WCAG 2.1 AA contrast across all 18 themes.
  - **Primary Click Behavior:** Clicking the header or Master List row opens the card in an expanded **Reader Popover** (or copies raw Markdown if `"Copy Markdown on header click"` is toggled ON).

### 3.2 Sub-Mode B: Interactive Color Swatch Palette (`palette` — Pro)
Designed specifically for designers, front-end engineers, and brand/content creators:
- Stores an ordered list of named color swatches: `name` (e.g., `"Brand Indigo"`), `hex` (e.g., `"#4F46E5"`), and optional `token` (e.g., `"bg-indigo-600"` or `"--color-accent"`).
- **Canvas Presentation:**
  - Displays crisp rounded color tiles arranged responsively in a clean grid (auto-fitting tile width as the user resizes the card!), showing swatch color, optional name, and hex code—with automatic WCAG-legible light/dark label contrast on top of each swatch.
- **1-Click Swatch Copy:**
  - Clicking **any individual swatch** immediately copies its color value in the card's active copy format (**Hex `#4F46E5`**, **RGB `rgb(79, 70, 229)`**, **HSL**, or **Custom Token `bg-indigo-600`**), flashes a brief `✓ #4F46E5` pill directly on that swatch, and respects Auto-Paste (`⌥+Click`/`Alt+Click` copies without Auto-Paste, and user can toggle `"Keep overlay open after swatch copy"` for rapid multi-color sampling!).
- **Quick Format Switcher:** Compact pill in the card header (`HEX` / `RGB` / `HSL` / `TOKEN`) lets the user switch output format in 1 click without opening the editor.

### 3.3 Sub-Mode C: Zoomable Reference Image (`image`)
Designed for architecture diagrams, keyboard layout graphics, UI mockups, camera framing charts, and tabletop maps:
- Uses Summon's exact **Image Sanitization Pipeline** (still raster formats only, `≤ 25 MB`, `≤ 16,384 px`, `≤ 64 MP`, EXIF stripped, deduplicated SHA-256 PNG storage—with higher detail ceiling `≤ 2,048 px` max dimension specifically for Reference Image cards so fine text in diagrams stays sharp!).
- **Canvas Presentation:** Displays the crisp aspect-fit image edge-to-edge inside the card frame with an optional subtle caption bar.
- **Interactive Inspection:** Double-clicking the image (or clicking the hover **Zoom (`🔍`)** button) opens a clean floating **Lightbox Viewer** supporting scroll/pinch zoom (`50%`–`400%`), pan, and 1-click **Copy Image to Clipboard** (`Esc` closes the lightbox without dismissing Summon).

---

## 4. Card Editor Capabilities

- **Scratchpad Editor:** Larger resizable writing surface, live Word / Character / Token footer counter, **Copy All**, **Clear**, live **"Used by"** backlinks, and collapsible Appearance section.
- **Reference Card Editor:**
  - Sub-mode segmented picker (`Markdown` / `Color Palette` / `Reference Image`).
  - *Markdown:* Split or toggleable **Write / Preview** editor with Markdown formatting helper bar (Heading, Bold, Code, Table template) and live Word/Token count.
  - *Color Palette:* Add/reorder/delete swatches, native OS color picker + hex paste, **Bulk Import Swatches** (paste CSS variables, Tailwind tokens, or newline-separated hex codes to populate a full palette in 1 click!), and default copy format selector.
  - *Reference Image:* Native file picker / paste-image-from-clipboard (`⌘V`/`Ctrl+V`) / drag-and-drop image slot + optional caption and Alt Text for accessibility.
  - Live **"Used by"** backlinks and collapsible Appearance section.

---

## 5. Data Classification, Sync & Export

- **Portable Workspace Data:**
  - Scratchpad text content (synced and exported in `.summon.json`—users who want a private scratchpad toggle `Sync OFF` on that single card per [Personal Cloud Sync §3](../sync/personal-cloud-sync.md#3-granular-sync-controls-workspace-level--widget-level-toggles)!).
  - Reference card sub-mode, Markdown body, Color Swatch entries & copy format, Reference Image caption/alt-text, and sanitized SHA-256 PNG asset (embedded in `.summon.json` and synced lazily via the cloud asset store).
- **Strictly Local:** Unsaved transient scroll position inside long Markdown cards and lightbox zoom state.

---

## 6. Concrete Worked Examples & Edge Cases

- **Example 1 (3-Second Scratchpad Capture During a Call):** User is on a video call, presses `⌃Space`, clicks into their `"Meeting Scratchpad"` card, types `"Ask Dana about Q2 budget by Fri"`, and presses `⌃Space` to hide Summon. Later, clicking their `"@FollowUpEmail"` Snippet (which embeds `@MeetingScratchpad`) automatically includes all notes captured during the call!
- **Example 2 (Hold-to-Peek Vim/Git Cheat Sheet):** Developer builds a Markdown Reference card with a clean 2-column table of `git rebase` and `tmux` bindings. Whenever they forget a binding, they hold the **Peek** hotkey for 0.8 seconds, read the table directly on the translucent card, and release—zero clicks, zero focus loss.
- **Example 3 (Designer Brand Kit Color Palette):** Designer creates a Color Palette Reference card with 8 brand colors + Tailwind tokens. While working in Figma or VS Code, they summon Summon, click `"Surface Slate"`, and `#1E293B` pastes directly into their CSS—or toggle the header pill to `TOKEN` and click again to paste `bg-slate-800`.
- **Example 4 (Pasting a Screenshot Into a Reference Image Card):** User takes a screenshot of an API sequence diagram (`⌃⇧⌘4` on macOS / `Win+Shift+S` on Windows), creates a Reference card in Image mode, and presses `⌘V`/`Ctrl+V` inside the editor → Summon sanitizes, saves, and displays the crisp diagram on the canvas ready for Tear-Off Pinning.

---

## 7. Open Questions & Needs-Design Items

| ID | Topic | Status | Recommended Default / Notes |
| --- | --- | --- | --- |
| `OQ-CARD-03` | Maximum sanitized image dimension for Reference Image cards vs. regular Card Label images (`1,024 px`) | Open | Allow up to **`2,048 px`** longest edge (still strictly `≤ 25 MB` raw input, `≤ 64 MP` pre-decode, EXIF-stripped PNG) for Reference Image cards so dense shortcut charts and diagrams remain sharp on Retina/4K displays. |
| `OQ-CARD-04` | Behavior of `"Keep overlay open after swatch copy"` default on Color Palette Reference cards | Open | Default **OFF** (matches Snippet copy-and-auto-paste muscle memory); toggleable ON per palette card for rapid multi-swatch sampling. |

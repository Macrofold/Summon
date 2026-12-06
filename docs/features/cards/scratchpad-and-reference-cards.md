# Feature Spec: Rich-Markdown Scratchpad Cards & Visual Reference Cards

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(`Scratchpad` (§2) implemented & automated-verified across macOS and Windows (`EXP03`); `Reference` (§3, `Color Swatch Palette` & `Zoomable Image`) is **Deferred Post-MVP** — see [MVP Rollout Plan](../../roadmap/mvp.md) & [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Last Updated:** `2026-12-06 01:22 EST`
- **Tier:** `Scratchpad` cards (including Read-Only Cheat Sheet Lock) and `Reference` (`Reference Image` mode) are **Basic (Free)**; `Reference` **`Color Swatch Palette`** mode and referencing `@Scratchpad` inside parent prompts are **Pro** *(see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md), [Composable Card Outputs & Token Metrics](../composition/composable-outputs-and-token-metrics.md), [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md), [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md)
- **Related Research:** [Community Workflow Research §3.1 (Single Rich-Markdown Scratchpad vs. Split Note Types)](../../research/desktop-agent-and-hud-workflows.md#31-finding-5--one-fast-rich-markdown-scratchpad-beats-split-note-vs-cheat-sheet-types)

## Maintained records

- Technical Design: [Wave 3: Workbench Cards, Spatial Zones & Billing Design](../../projects/workbench-cards-and-wave3-design.md) *(`Scratchpad` `EXP03`; `Reference` deferred post-MVP)*
- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP03`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) *(`OQ-CARD-03`–`04` deferred post-MVP with `Reference`)*

---

## 1. Purpose & Clear Role Separation

Summon intentionally keeps **Snippet cards** header-only so copy buttons stay crisp. For content meant to be **written, formatted, or visually inspected right on the canvas**, Summon separates **rich text/Markdown notes** cleanly from **visual media references** so users never hesitate over which card type to pick:

| Card Type | Role on the Board | When to Pick It |
| --- | --- | --- |
| **1. Scratchpad (`scratchpad`)** | **All rich-text & Markdown notes, lists, tables, and text cheat sheets.** Directly editable inline on the canvas with rich formatting buttons, plus a 1-click **Read-Only Lock (`🔒`)** when you want an accident-proof cheat sheet! | Quick call notes, daily brain dumps, bulleted/numbered agendas, Vim/Git/SQL shortcut tables, meeting talking points. |
| **2. Reference (`reference`)** | **Non-note visual reference media:** interactive **Color Swatch Palettes** and **Zoomable Reference Images** (diagrams, wireframes, charts, maps). | Brand color tokens for 1-click `#HEX`/`RGB`/CSS copy; architecture diagrams, UI mockups, or maps for Hold-to-Peek and Pinning. |

---

## 2. Rich-Markdown Scratchpad Cards (`cardType = scratchpad`)

> **Community Workflow Grounding ([Research §3.1](../../research/desktop-agent-and-hud-workflows.md#31-finding-5--one-fast-rich-markdown-scratchpad-beats-split-note-vs-cheat-sheet-types)):** High-engagement `r/macapps` floating-note workflows consistently favor a single fast, rich-Markdown note surface (with both formatting buttons and live Markdown typing shortcuts) plus a simple lock toggle over maintaining separate "note" and "Markdown reference" card types.

### 2.1 Feature-Complete Notion-Like Direct Rich-Markdown Editing (Inline on Canvas & Pinned Cards)
Underneath, every Scratchpad stores clean, portable **GitHub-Flavored Markdown** (`ScratchpadPayload.markdown`), while editing directly as live Notion-like rich text powered by our shared **TipTap (ProseMirror)** editor on both macOS (self-contained offline `WKWebView` bundle) and Windows (Electron React). Clicking once anywhere inside an unlocked Scratchpad places your cursor immediately—zero double-click to edit, zero preview-vs-edit swap, and zero raw `**` or `# ` syntax clutter in Rich Text mode. Clicking the **`M↓` (Raw Markdown)** button on the card bar switches cleanly to a monospace raw Markdown source view whenever you want to inspect or edit raw syntax directly:

- **Rich Formatting Supported Out of the Box:**
  - **Bold** (`⌘B` / `Ctrl+B` or `**text**`) and **Italics** (`⌘I` / `Ctrl+I` or `*text*`),
  - **Strikethrough** (`⇧⌘X` / `Ctrl+Shift+X` or `~~text~~`) and **Underline** (`⌘U` / `Ctrl+U`),
  - **Headings** (`H1`–`H4` via toolbar or `# `, `## `, `### `, `#### `),
  - **Bullet Lists** (`⇧⌘8` / `Ctrl+Shift+8` or `- ` / `* `) and **Numbered Lists** (`⇧⌘7` / `Ctrl+Shift+7` or `1. `) with automatic continuation on `Enter`, clean list exit on second `Enter` on an empty bullet, and multi-level indent/outdent via **`Tab` / `Shift+Tab`**,
  - **Inline Checkboxes** (`⇧⌘9` / `Ctrl+Shift+9`, `[ ] ` / `[] `, or `- [ ] `) clickable directly inside the note,
  - **Inline `Code`** (`⌘E` / `Ctrl+E` or `` `code` ``) and **Fenced Code Blocks** (` ```lang `) with a subtle hover **1-click Copy** button on every code block,
  - **Blockquotes** (`> `), **Horizontal Dividers** (`---`), and **Editable Tables** (click any cell to edit, `Tab` / `Shift+Tab` between cells, plus contextual `+Row` / `+Col` / `✕Tbl` buttons when inside a table),
  - **Clickable Hyperlinks** (`⌘K` / `Ctrl+K` while focused inside an unlocked Scratchpad opens the inline URL bar—taking precedence over [Overlay Quick-Jump](../workspace/context-switching-zones-and-quick-jump.md#41-trigger--scope)—plus auto-linked `https://` URLs; `⌘+Click` / `Ctrl+Click` opens links while unlocked, single-click opens links when **Locked**!).
- **Clean Contextual Rich-Text Toolbar:**
  - **Calm When Idle:** When a Scratchpad card is not focused for typing, formatting buttons stay tucked away so the canvas remains serene.
  - **Instant Toolbar on Focus:** Focusing inside an unlocked Scratchpad reveals a compact single-row formatting bar right below the card's action row with live active-style highlights:
    **`H1` `H2` `H3` · `B` `I` `U` `S` · `•` `1.` `☑` · `<>` `Code` `Quote` `Link` `Table`** (plus `+Row` / `+Col` / `✕Tbl` when inside a table, with instant tooltips and shortcut hints).
  - **Smart Paste:** Pasting rich HTML from web pages, Docs, Notion, or Slack—or plain-text Markdown from AI chats/GitHub—converts cleanly to live rich blocks; **`⇧⌥⌘V` / `⇧⌘V` (macOS) / `Ctrl+Shift+V` (Windows)** pastes unformatted plain text.

### 2.2 1-Click Read-Only Lock (`🔒` Cheat Sheet Mode)
- Every Scratchpad header includes a subtle **Lock (`🔓` / `🔒`)** toggle button (persisted per card):
  - **Unlocked (`🔓` — Default):** Clicking inside the card places the cursor immediately for zero-friction typing and formatting.
  - **Locked (`🔒` — Read-Only Cheat Sheet Mode):**
    - Disables text editing and hides the formatting bar so clicking, scrolling, **Hold-to-Peeking**, or **Tear-Off Pinning** never accidentally types stray characters into a carefully formatted Vim/Git shortcut table or call script!
    - Single-clicking links opens them directly, and hovering any fenced code block still offers 1-click **Copy Block**.
    - Clicking `🔒` unlocks immediately whenever you want to update the cheat sheet.

### 2.3 Canvas Lifecycle, Safe Clear & Composable `@` Output
- **Canvas Geometry & 1-Click Creation:** Instantiates directly onto the canvas in 1 click with an optional title (editable inline via hover-pen). Directly readable/editable inline whenever sized `≥ 160 × 100` pt (shrinking smaller collapses cleanly to a compact header + 2-line preview). Dragging the top header strip moves the card; dragging any of the 8 outer edges resizes it.
- **Header Actions:** **Lock (`🔒`)**, **Copy All (`⧉` with animated checkmark feedback)**, **Raw / Rich Markdown toggle**, **Pin (`📌`)**, and **Edit (`✎`)**—with zero permanent toolbar clutter on idle cards or pinned windows.
- **Timestamp Shortcut:** `⌘⇧D` (macOS) / `Ctrl+Shift+D` (Windows) inserts a clean timestamp heading (`### 18:20 — `) for running daily logs.
- **Escape Layering:** Pressing `Esc` while typing inside an on-canvas Scratchpad flushes edits and releases text focus back to the canvas (`Esc` a second time—or pressing `⌃Space` / `Ctrl+Space` once—hides Summon immediately).
- **Composable `@` Output (One-Way Outbound Only):** Referencing `@WorkScratchpad` inside any Snippet or **AI Task** embeds its clean Markdown text verbatim, while Scratchpad itself intentionally stays a pure rich-Markdown editor without embedding nested `@Card` reference chips inside its body.

---

## 3. Visual Reference Cards (`cardType = reference` — Deferred Post-MVP)

Reference cards are dedicated exclusively to **visual, non-note reference media** across two sub-modes (selectable in the Shared Card Editor):

### 3.1 Sub-Mode A: Interactive Color Swatch Palette (`palette` — Pro)
Built for designers, front-end engineers, and brand/content creators:
- Stores an ordered list of named swatches: `name` (e.g., `"Brand Indigo"`), `hex` (`"#4F46E5"`), and optional `token` (`"bg-indigo-600"` or `"--color-accent"`).
- **Responsive Swatch Grid:** Renders crisp color tiles adapting smoothly to card width/height, with WCAG-legible light/dark labels on each swatch.
- **1-Click Copy + Format Pill (`HEX` / `RGB` / `HSL` / `TOKEN`):**
  - Clicking **any individual swatch** copies its color value in the active format, flashes `✓ #4F46E5` on that tile, and respects Auto-Paste (`⌥+Click` / `Alt+Click` copies without Auto-Paste; optional per-card toggle `"Keep overlay open after swatch copy"` for multi-color sampling).
- **Bulk Import in Editor:** Paste CSS custom properties, Tailwind config snippets, or hex lists to populate an entire palette in 1 click!

### 3.2 Sub-Mode B: Zoomable Reference Image (`image` — Basic)
Built for architecture diagrams, UI mockups, keyboard layout graphics, camera framing guides, and tabletop maps:
- Validated through Summon's **Image Sanitization Pipeline** (still raster images only, `≤ 25 MB` input, `≤ 16,384 px`, `≤ 64 MP`, EXIF stripped, SHA-256 deduplicated PNG—downsampled gently to **`≤ 2,048 px`** max dimension so fine diagram labels stay razor-sharp on Retina/4K displays!).
- Supports native file picker, drag-and-drop, or **`⌘V` / `Ctrl+V` clipboard screenshot paste** inside the Card Editor, plus optional caption and accessibility Alt Text.
- **Interactive Lightbox Zoom:** Double-clicking the image (or clicking hover **Zoom `🔍`**) opens a floating Lightbox supporting scroll/pinch zoom (`50%`–`400%`), pan, and 1-click **Copy Image to Clipboard** (`Esc` closes Lightbox without dismissing Summon).

---

## 4. Data Classification, Sync & Export

- **Portable Workspace Data (Synced & Exported):** Scratchpad Markdown body & `isLocked` state; Reference sub-mode (`palette` / `image`), swatch list & copy format, image caption/alt-text, and sanitized SHA-256 PNG asset. *(Users wanting a strictly single-machine scratchpad toggle `Sync OFF` on that card per [Personal Cloud Sync §3](../sync/personal-cloud-sync.md#3-granular-sync-controls-workspace-level--widget-level-toggles).)*
- **Strictly Local:** Transient scroll offset and Lightbox zoom level.

---

## 5. Concrete Worked Examples & Edge Cases

- **Example 1 (Mid-Call Rich Scratchpad → End-of-Day Update):** During a client call, user presses `⌃Space`, clicks into `"Call Notes"` Scratchpad, clicks **`• List`** (or types `- `), jots three bolded action items, and closes Summon. At 5 PM, clicking their `"Send Recap"` Snippet (which embeds `@CallNotes`) copies the cleanly formatted Markdown bullets automatically!
- **Example 2 (Locked Shortcut Cheat Sheet + Hold-to-Peek):** Developer formats a 2-column Markdown shortcut table inside a Scratchpad titled `"Git & Tmux Keys"` and clicks **`🔒 Lock`**. Holding `⌃Space` (`550 ms`) flashes the clean table over their terminal with zero risk of accidental edits.
- **Example 3 (Brand Palette Sampling Over Figma / VS Code):** Front-end engineer summons `"Design Kit"`, flips the Palette card pill to `TOKEN`, and clicks `"Surface Slate"` → `bg-slate-800` auto-pastes straight into their JSX class string.

---

## 6. Open Questions & Needs-Design Items

| ID | Topic | Status | Recommended Default / Notes |
| --- | --- | --- | --- |
| `OQ-CARD-03` | `2,048 px` max sanitized dimension for Reference Image cards (vs. `1,024 px` small card-header label images) | Open | Keep `2,048 px` so dense diagrams and shortcut charts remain sharp when zoomed or pinned on Retina/4K monitors. |
| `OQ-CARD-04` | `"Keep overlay open after swatch copy"` default on Color Palette Reference cards | Open | Default **OFF** (matches Snippet copy-and-dismiss); toggleable ON per palette card for rapid multi-swatch sampling. |

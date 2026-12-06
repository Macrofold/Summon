# Feature Spec: Interactive Checklist Cards & Conditional `@` Clause Builders

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS, Windows, and Cloud Sync backend; interactive desktop sign-off tracked in [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Last Updated:** `2026-12-04 00:56 EST`
- **Tier:** Standalone Checklist cards are **Basic (Free)**; linking items to `@` clauses and referencing `@Checklist` inside Snippet / AI Task cards are **Pro** *(see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md), [Composable Card Outputs & Token Metrics](../composition/composable-outputs-and-token-metrics.md), [Dynamic Variables & Live System Tokens](../composition/dynamic-variables-and-tokens.md), [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md)

## Maintained records

- Technical Design: [Wave 3: Workbench Cards, Spatial Zones & Billing Design](../../projects/workbench-cards-and-wave3-design.md)
- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP02`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) *(`OQ-CARD-01`–`02` resolved)*

---

## 1. Purpose & Motivation

Checklist cards solve two high-frequency workflows across both AI developers and visual knowledge workers with one dead-simple spatial primitive:

1. **Repeatable Interactive Checklists:** Daily Top-3 Focus lists (solving "out of sight = out of mind" for visual thinkers), Deploy Pre-Flights, PR Verification Lists, Podcast/Stream Checks, and Meeting Prep—always one shortcut away, with a 1-click **Reset All** for repeatable routines.
2. **Live Conditional Prompt & Template Control Boards (Composable Differentiator):** Instead of maintaining 16 variations of a master prompt or client email, a user builds **one** Checklist card where each item links to a reusable `@` Snippet clause (e.g., `[x] Security Audit → @SecurityClause`, `[x] Perf Check → @PerfClause`, `[ ] DB Migration → @MigrationClause`). Checking or unchecking boxes directly on the canvas dynamically rewires every parent card referencing `@MyChecklist` in real time!

---

## 2. Card Structure & Data Model Behavior

Every Checklist card (`cardType = checklist`) holds:
- **Standard Card Metadata:** Title, optional description, visual label mode (`Text` / `Icon` / `Image`), color preset/custom colors, canvas frame (`x, y, width, height, zIndex`), and Master List visibility.
- **Ordered List of Checklist Items (`items`):** Each item has:
  - Stable unique `itemId`,
  - `checked` boolean (`true` / `false`),
  - `label` text (human-readable label displayed beside the checkbox; required non-empty unless backed by a linked card, in which case it defaults cleanly to the linked card's live title!),
  - Optional `linkedCardId` (a live `@` reference to another composable card within the **same profile**, e.g., a `Snippet`, `Scratchpad`, or `Reference` card—subject to Summon's standard cycle-prevention and deletion-guard rules),
  - Optional `defaultChecked` state (remembered when clicking **Reset**, default `false`; lets a user mark standard baseline clauses that reset to ON while optional clauses reset to OFF!).
- **Display Mode on Canvas:**
  - **Expanded Inline Checklist *(Default when card size is `≥ 170 × 110` logical pt)*:** Shows the interactive checklist directly on the canvas tile.
  - **Compact Header-Only Summary *(Automatically when shrunk below `170 × 110` pt, OR when the user toggles `"Compact header-only on canvas"` ON)*:** Shows the card header, progress pill (e.g., `2/5`), and top-left Checklist badge; clicking opens the card in the editor (or copies checked output if configured).
- **Primary Click Action (on Header / Master List Row):** Configurable per card:
  - `Open Checklist Editor` *(Default for standalone checklists with no linked cards)*, or
  - `Copy Checked Output` *(Default when at least one item links to a `@` card, or user-selected)* — resolves checked items (and any `{{variables}}` inside checked linked clauses!) and copies/auto-pastes identically to a Snippet card.

---

## 3. On-Canvas Interactive UX

### 3.1 Canvas Tile Layout (Inline Mode)
- **Top Header Strip (~28 pt):**
  - Top-left Checklist type badge (`checklist` / `list-checks`),
  - Card title + live progress pill (`3/5` or subtle checkmark badge when `5/5` complete),
  - Hover actions (top-right): **Reset (`↺`)**, **Pin (`📌`)**, and **Edit (`✎`)**.
  - Dragging the header strip repositions the card (with `Shift`-to-grid snapping); dragging any of the 8 outer card edges resizes it smoothly.
- **Interactive Item List (Main Card Body):**
  - Renders checkboxes cleanly with theme-driven accent color, readable typography (respecting Reading Text Scale), and smooth internal vertical scrolling when items exceed tile height.
  - **Single Click on Any Checkbox Row:** Toggles `checked` immediately (`< 16 ms` response), saves asynchronously in the background, and does **NOT** dismiss the Summon overlay (so the user can check 3 boxes in a row effortlessly!).
  - **Linked `@` Clause Indicator:** Items linked to a `@Card` display a subtle inline link glyph (`@`) beside the label. Hovering a linked item highlights the linked card on the canvas with Summon's ambient target glow (if visible on canvas); `Option+Click` / `Alt+Click` on the link glyph opens the linked card in the Card Editor.
  - **Optional Quick-Add Row (`+ Add item…`):** Subtle muted input at the bottom of the list (visible when `"Allow inline quick-add"` is ON, default ON) so users can jot a new task straight on the canvas and press `Enter` without opening the Card Editor!
- **One-Click Reset (`↺`):**
  - Resets every item to its `defaultChecked` state (or all unchecked if no defaults are customized).
  - Shows a brief non-blocking inline undo bar on the card (`"Checklist reset — Undo"`) so an accidental Reset click never loses progress.
- **Zero-Friction Creation & Optional Title:** Creating a Checklist instantiates directly on the canvas with an optional title (editable inline via hover-pen or inside the Card Editor).
- **Completion State:**
  - When all items are checked (`N/N`), the progress pill gently shifts to the theme's accent color with a crisp checkmark—calm and rewarding without disruptive confetti or popups.

### 3.2 Keyboard Interaction
- Focusing a Checklist card and pressing `Enter` focuses the first item (or triggers Copy Checked Output if in Copy mode); `↑` / `↓` navigates items; `Space` toggles the focused checkbox; `Esc` releases focus back to the canvas layer before dismissing the overlay on the next `Esc`.

---

## 4. Card Editor Capabilities

Inside the Shared Card Editor for a Checklist card:
- **Item List Builder:**
  - Add new item (`Enter` appends the next row cleanly), edit text inline, drag handle to reorder items (plus keyboard reorder `⌥↑`/`⌥↓` on macOS, `Alt+↑`/`Alt+↓` on Windows), toggle per-item **Default Checked on Reset**, and delete item.
  - **Link to `@` Card:** Typing `@` in an item's link field (or clicking the item's `@ Link` button) opens Summon's standard 3-tier `@` Mention Picker to attach any eligible same-profile card.
  - **Clear Linked Card:** Unlinking converts the item back to a plain text item cleanly while keeping its label.
- **Output Formatting Options (When Composed or Copied):**
  - Separator between emitted items: `Double Newline` *(default when linking `@` cards)*, `Single Newline`, or `Markdown Bullets (- ...)`.
  - Toggle: `"Include unchecked items as Markdown [ ]"` *(default OFF; useful when copying a status checklist into a GitHub PR description!)*.
- **Quick Actions Toolbar:** **Copy Checked Output**, **Reset to Defaults**, **Uncheck All**, **Check All**.
- **Live "Used by" Backlinks:** Lists every parent Snippet, AI Task, or Macro currently referencing this Checklist card, enforcing Summon's Reference-Safe Deletion Guard.

---

## 5. Composable `@` Output & Variable Rules

When a parent Snippet or AI Task card embeds `@MyChecklist`:
1. Evaluates items strictly in their current list order.
2. **Checked Plain-Text Item:** Emits its literal `label` text (evaluating any `{{variables}}` or system tokens inside it).
3. **Checked Linked Item (`linkedCardId`):** Recursively resolves the linked card's output (and collects any interactive `{{placeholders}}` from that linked card into the parent's unified Inline Merge-Tag Filler!).
4. **Unchecked Item:** Omitted completely (zero blank lines, and any `{{variables}}` inside an unchecked linked card are **NOT** prompted!).
5. **All Items Unchecked:** Emits `""` cleanly—if a parent card has other surrounding text, that text resolves normally without extra empty separators; if the entire resolved parent output is empty, Summon displays the standard `"‘<Title>’ has no text to copy"` banner.
6. **Target Card Set to `Local Only` Under Sync:** Follows the exact same cross-boundary sync rule as [Personal Cloud Sync §4](../sync/personal-cloud-sync.md#4-composable--references-across-sync-boundaries)—shows `Local on [Device Name]` and preserves `linkedCardId` untouched.

---

## 6. Data Classification, Sync & Export

- **Portable Workspace Data (Synced & Exported in `.summon.json`):** Full ordered `items` array (labels, `checked` states, `defaultChecked` flags, `linkedCardId` remapped cleanly on additive import), display mode, primary click action, and output separator preferences.
- **Conflict Resolution Under Personal Cloud Sync:** Concurrent check/uncheck of *different* items on two computers merges cleanly at the item level! Concurrent edits to the *same* item follow latest-timestamp + Conflict Backup in Version History.

---

## 7. Concrete Worked Examples & Edge Cases

- **Example 1 (AI Code Review Control Board):**
  - Developer creates a Checklist card `"Review Focus"` with 4 items linked to Snippet cards:
    - `[x] Correctness & Edge Cases` → `@CorrectnessRules`
    - `[x] Security & Injection` → `@SecurityRules`
    - `[ ] SQL Migration Safety` → `@MigrationRules` *(contains `{{db_engine=Postgres}}`)*
    - `[ ] Performance Hot Paths` → `@PerfRules`
  - Parent Snippet `"@PRReview"` embeds `"Review this PR:\n\n"` + `[Ref: @ReviewFocus]` + `"\n\nDiff:\n{{clipboard}}"`.
  - Clicking `@PRReview` copies ONLY Correctness + Security rules plus clipboard diff—and never asks for `db_engine`. When reviewing a database migration PR, the developer checks `[x] SQL Migration Safety` on the canvas, clicks `@PRReview`, gets prompted for `db_engine`, and pastes the tailored review prompt in 2 seconds!
- **Example 2 (ADHD / Visual Thinker Daily Top 3 + Tear-Off Pin):**
  - User creates a Checklist `"Today's Top 3"` with 3 tasks, clicks **Pin (`📌`)** on the card, and floats it gently at 75% opacity in the top-right corner of their screen. Checking off item 2 directly on the pinned card syncs live to the main canvas and persists immediately.
- **Example 3 (Copying a PR Pre-Flight Checklist to GitHub):**
  - Developer turns ON `"Include unchecked items as Markdown [ ]"` on their `"PR Checklist"` card and clicks **Copy Checked Output** → copies `- [x] Unit tests passing\n- [x] Docs updated\n- [ ] Migration tested` straight into a GitHub PR body.
- **Example 4 (Deleting a Snippet Referenced by a Checklist Item):**
  - Attempting to delete `@SecurityRules` is blocked by the Reference-Safe Deletion Guard, listing `"Review Focus (Checklist)"` with a clickable link to unlink it first.

---

## 8. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-CARD-01` | Maximum items per Checklist card | **Resolved** | `200`-item cap per card, virtualized via `LazyVStack` / `@tanstack/react-virtual` above `40` items ([Wave 3 Design §3](../../projects/workbench-cards-and-wave3-design.md#3-interactive-checklist-cards--conditional--clauses-exp02--checklistpayload--resolves-oq-card-01--oq-card-02)). |
| `OQ-CARD-02` | Coalescing rapid on-canvas checkbox toggles in Version History | **Resolved** | Coalesced under Summon's `10-minute` same-card `auto` revision window in `VersionHistoryRecorder`, with per-item LWW sync merge ([Wave 3 Design §3](../../projects/workbench-cards-and-wave3-design.md#3-interactive-checklist-cards--conditional--clauses-exp02--checklistpayload--resolves-oq-card-01--oq-card-02)). |

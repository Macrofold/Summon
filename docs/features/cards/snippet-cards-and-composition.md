# Feature Spec: Snippet Cards, Live `@` Composition, Backlinks & Auto-Paste

- **Applies To:** macOS (App Store & Direct), Windows (Direct — Phase W1)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows, including `@` composition, Auto-Paste, dynamic `{{variables}}`, cross-type `@` outputs, and live Token metrics — see [`composition/`](../composition/README.md))*
- **Related Specs:** [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Dynamic Variables & Live System Tokens](../composition/dynamic-variables-and-tokens.md), [Composable Card Outputs & Token Metrics](../composition/composable-outputs-and-token-metrics.md), [Profiles & Master List](../workspace/profiles-and-master-list.md), [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md), [Windows Platform Parity](../platform/windows-platform-parity.md)

---

## 1. Purpose & Motivation

Snippet cards turn repetitive prompts, code templates, checklists, and replies into **composable building blocks**. Instead of duplicating the same system instructions or policy paragraph across 20 prompts, a user writes it once in `@ReviewRules` and embeds live references to `@ReviewRules` anywhere inside the same profile. Updating `@ReviewRules` updates every parent card instantaneously.

---

## 2. Composable Content Model

- A Snippet card's body is an ordered sequence of **segments**, each being either:
  1. **Literal Text (`text`):** Arbitrary UTF-8 multiline text (normalized by coalescing adjacent text runs and stripping empty runs without altering whitespace or newlines).
  2. **Live Card Reference (`reference`):** A unique occurrence referencing a target Snippet card (`targetCardId`) within the **same profile**.
- **Reference Scope Rules:**
  - A card MAY reference another card multiple times (each occurrence has its own `occurrenceId`).
  - A card MAY reference cards across arbitrary nesting depths (A → B → C → D …) with **no artificial depth limit**.
  - **Self-references** (`A → A`), **circular references** (`A → B → A` or transitive `A → B → C → A`), and **cross-profile references** are strictly disallowed.
  - **Eligible `@` Reference Targets:** Snippet cards reference other `snippet` cards, and under the generalized [Composable Card Outputs](../composition/composable-outputs-and-token-metrics.md) specification (unlocked across all tiers including Summon Free), Snippet cards may also embed live references to **`checklist`** (checked clauses), **`scratchpad`** (rich-Markdown notes), **`terminal`** (last `N` ANSI-stripped lines, Direct/Windows), and **`ai_task`** (most recent final answer) cards within the same profile—using the exact same cycle checks, backlinks, and deletion guards!
- **Dynamic Placeholders, Presets & Resolved Metrics *(All Tiers)*:**
  - Literal text segments may contain `{{placeholder}}` merge tags, saved **Presets**, **Last Used** recall, and live system tokens (`{{clipboard}}`, `{{date:...}}`, `{{select:...}}`, `{{toggle:...}}`, etc.), deduplicated across the full `@` reference graph and filled inline inside the rendered sentence via the **Inline Merge-Tag Filler** per [Dynamic Variables & Live System Tokens](../composition/dynamic-variables-and-tokens.md).
  - The Shared Card Editor footer displays live resolved **Word & Character** counts and **Estimated AI Token** counts with per-child breakdown & optional budget warning across all tiers per [Composable Card Outputs & Token Metrics §4](../composition/composable-outputs-and-token-metrics.md#4-live-resolved-token-word--character-counter).

---

## 3. Inline `@` Mention Picker & 3-Tier Search Contract

### 3.1 Triggering & Escaping `@`
- **Opening the Picker:** Typing `@` inside the Snippet Card Editor body opens a floating **Mention Picker** anchored directly near the text caret (automatically flipping above/left when near editor or screen edges).
- **Live Filtering:** Characters typed immediately after `@` become the live search query without committing literal `@query` until dismissed.
- **`@@` Literal Escape:** Typing a second `@` immediately after `@` (i.e., `@@`) closes the picker cleanly and inserts a single literal `@` character (essential for emails like `alex@company.com`, decorators like `@MainActor`, or handles like `@username`).
- **Dismissing Without Inserting:** Pressing `Esc`, moving the caret outside the `@query` span, or clicking outside closes the picker and leaves whatever literal text was typed intact.

### 3.2 Strict 3-Tier Field-Priority Search
Used identically by BOTH the **`@` Mention Picker** and the **Master List search bar**:

- **Matching Rules:** Case-insensitive and diacritic-insensitive substring matching (e.g., searching `cafe` matches `Café`, and highlights the exact substring `Café` in the original text).
- **Empty Query:** Lists all eligible cards in the active profile sorted alphabetically by **case-insensitive canonical title**, with a stable UUID tie-breaker.
- **Non-Empty Query — Strict Tier Precedence (each card appears at most once, in its highest matching tier):**
  1. **Tier 1 — Full Canonical Title:** Matches anywhere in `card.title` (the full title, NOT the 32-grapheme truncated display title).
  2. **Tier 2 — Optional Description:** Matches anywhere in `card.cardDescription` (excluding cards already matched in Tier 1).
  3. **Tier 3 — Own Literal Content:** Matches inside the card's own literal text segments (excluding cards already matched in Tiers 1–2).
     - **Hard Reference Boundary Rule:** Embedded `@` references are **strict search boundaries**. Searching never expands referenced children's content and NEVER bridges text before a chip with text after a chip (e.g., `"foo" + [Ref] + "bar"` does NOT match `"foobar"`).
- **Intra-Tier Ranking:** Within each tier:
  1. **Prefix matches** (start of title / start of description / start of a content line) rank strictly ahead of non-prefix substring matches.
  2. Ties break by case-insensitive canonical title, then stable UUID.
- **Result Excerpt Highlighting:**
  - Tier 1 highlights the exact matched character range inside the title.
  - Tiers 2 & 3 display a centered single-line excerpt (`≤ 92` characters, padded with leading/trailing `…` ellipses when trimmed) guaranteeing the matched substring is fully visible and accurately highlighted in the original un-folded text.
- **Cycle / Self-Reference Visibility:** In the `@` Mention Picker, the current card and any ancestor card that would create a cycle still appear (so the user understands why they can't be picked) but are **disabled** with an explicit inline reason (`"Cannot reference itself"` or `"Would create a circular reference"`). Selecting a disabled row is prevented.

---

## 4. Inline Atomic Reference Chips & Back-Stack Navigation

When a card is chosen from the `@` Mention Picker, the `@query` span is replaced with an **atomic inline reference chip**:
- **Visual Presentation:** Compact pill embedded inline in the text flow displaying the target card's current **title** (live-updating automatically if the target card is renamed!) and a subtle **subtitle/tooltip** showing the target's description (or title fallback if description is empty).
- **Atomic Editing Semantics:**
  - Left/right arrow keys step across the entire chip as a single unit.
  - `Backspace` / `Delete` removes the entire chip cleanly as one atomic operation (undoable via `⌘Z` / `Ctrl+Z`).
  - Typing adjacent to a chip inserts literal text cleanly before or after it without corrupting the chip.
- **Direct Child Editing + Back Stack:**
  - Clicking the **Edit (`✎`)** control on an inline reference chip pushes the current card (along with the user's exact **caret/selection position**) onto the editor's **Back stack** and opens the referenced child card inside the same Shared Card Editor.
  - Clicking **Back (`← Back`)** in the editor header pops the stack, returning to the parent card with the caret restored to the exact position where the user left off.
  - Hovering an inline chip (or its backlink row) highlights the target card on the canvas with the soft ambient target glow if visible.

---

## 5. Derived Live Backlinks ("Used by") & Deletion Guard

### 5.1 Live "Used by" Section
Inside the Card Editor for any Snippet card, a derived **Used by** section lists every distinct direct parent card in the same profile that currently references this card:
- Shows each parent's title and exact **occurrence badge** when referenced more than once (e.g., `2×`).
- Sorted by case-insensitive title + stable ID.
- **Live Updates:** Adding or removing an `@` reference in any parent card immediately updates the child's backlinks.
- **Interactive:** Hovering a parent row highlights that parent card on the canvas; clicking a parent row pushes the current card onto the Back stack and navigates directly to edit that parent card.

### 5.2 Reference-Safe Deletion Guard
- **If a card has NO direct parents:** Clicking **Delete Card** shows a standard confirmation modal (`"Delete ‘<Title>’? This cannot be undone."`). Confirming removes the card, updates caches, and prunes any now-unreferenced label image asset.
- **If a card HAS one or more direct parents:** Deletion is **strictly blocked**. Summon presents a **Cannot Delete Card** modal listing every blocking parent card (and occurrence count) with direct clickable links to open each parent card in the editor so the user can remove the references first. Summon NEVER silently leaves dangling broken references behind.

---

## 6. Recursive Verbatim Resolution & Whole-Card Copy / Auto-Paste

### 6.1 Recursive Expansion Rules
When a Snippet card is copied (via clicking the dedicated canvas card, clicking its Master List row, pressing `Enter`/`Space` on a focused card, or clicking **Copy** in the Card Editor):
1. Summon snapshots the active profile's cards coherently in memory (and triggers a non-blocking background save if dirty) so concurrent edits never produce torn output.
2. Expands segments strictly in left-to-right, depth-first order:
   - Literal text segments append verbatim (preserving all spaces, tabs, blank lines, and Unicode).
   - Reference segments recursively expand the target card's segments in place with **zero extra whitespace, separators, or formatting injected**.
   - An existing empty referenced child card cleanly contributes the empty string `""`.
3. **Explicit Error Guards (Never Silent Failure):**
   - **Empty Resolved Output:** If the entire resolved string has zero characters, copy is aborted without overwriting the clipboard, and a non-blocking banner reports: `"‘<Title>’ has no text to copy."`
   - **Missing Target / Cross-Profile / Circular Reference:** Aborts cleanly without modifying the clipboard and displays an explicit error banner naming the broken card or full cycle chain (`A → B → A`).
   - **Output Size Safety Limit (`50 MB` UTF-8):** Defends against exponential DAG ("billion laughs") memory exhaustion; aborts cleanly and reports `"Resolved text exceeds the 50 MB safety limit. Reduce nested repetitions and try again."`
   - **Clipboard Write Failure:** If the OS clipboard rejects publication, Summon keeps the overlay open and surfaces an error banner so the user knows nothing was copied.
   - **Cancellation & Context Guard:** Switching profiles, hiding the overlay, or initiating another copy immediately cancels any in-flight resolution; a stale completed copy MUST NEVER overwrite the clipboard or dismiss a newly switched profile/invocation.

### 6.2 Copy Feedback & Auto-Paste Lifecycle
1. On successful clipboard write:
   - The card displays a crisp centered **`✓ Copied`** confirmation pill.
   - Summon fades out smoothly (`75 ms` when Auto-Paste is active; `125 ms` for copy-only; `0 ms` under Reduce Motion) and restores focus to the previously active application.
2. **Auto-Paste Behavior:**
   - **macOS App Store Edition:** Always copy-only (user presses `⌘V` manually).
   - **macOS Direct Edition:** When **Settings → General → Auto-Paste** is ON and macOS Accessibility permission is granted, dispatches `⌘V` into the restored app. If Accessibility permission is missing, Summon copies cleanly without triggering macOS's Accessibility permission prompt; Accessibility setup is strictly opt-in via the amber **Enable Auto-Paste** pill in the overlay HUD or **Settings → General → Auto-Paste**.
   - **Windows Direct Edition:** When **Settings → General → Auto-Paste** is ON (default), dispatches `Ctrl+V` into the restored window. If the target window is running elevated as Administrator (UIPI restriction), still copies cleanly, restores focus, and shows the non-activating elevated-window fallback toast.
   - **Copy Without Auto-Paste Modifier:** Holding `Option` while clicking a Snippet card on macOS (or `Alt+Click` on Windows) copies the resolved text to the clipboard and dismisses normally **without** dispatching Auto-Paste—useful when preparing a snippet before navigating to a target field.

---

## 7. Editor Selection Copy / Cut / Paste (Internal Authenticated Fragments)

Inside the Card Editor's Snippet body:
- **Selected-Text Copy (`⌘C` macOS / `Ctrl+C` Windows):**
  - Resolves the selected slice (expanding any selected `@` reference chips into verbatim plain text for external apps) AND attaches a **session-authenticated internal fragment** preserving the exact segment structure.
  - **Does NOT dismiss the overlay** (unlike clicking a card to copy).
- **Standard Paste (`⌘V` macOS / `Ctrl+V` Windows) inside the Card Editor:**
  - If the clipboard contains a valid, tamper-verified internal fragment from the **same profile** (and every referenced card still exists and passes cycle/self-reference validation for the destination card), Summon pastes the **live `@` reference chips intact**!
  - If the fragment belongs to a **different profile**, fails validation (e.g., would create a cycle in the destination card), or comes from an external app / prior app process, Summon automatically falls back to pasting **clean plain text** (and shows a subtle inline notice if live references were flattened to prevent a cycle or cross-profile link).
- **Paste as Plain Text (`⇧⌥⌘V` macOS / `Ctrl+Shift+V` Windows):** Always strips internal reference chips and pastes strictly the resolved plain text.

---

## 8. Concrete Examples & Edge Cases

- **Example 1 (Verbatim Multi-Level Composition):**
  - `@Persona` = `"You are a staff engineer."`
  - `@Rules` = `"Be concise.\nUse bullet points."`
  - `@CodeReview` = `[Ref: @Persona]` + `"\n\n"` + `[Ref: @Rules]` + `"\n\nReview this diff:"`
  - Clicking `@CodeReview` copies/auto-pastes:
    ```text
    You are a staff engineer.

    Be concise.
    Use bullet points.

    Review this diff:
    ```
- **Example 2 (Cycle Prevention):** `@A` embeds `@B`, and `@B` embeds `@C`. Inside `@C`'s editor, typing `@A` shows `@A` disabled with `"Would create a circular reference"`. If the user copies a selection containing `[Ref: @A]` from `@D` and presses `Ctrl+V` inside `@C`, Summon rejects the live reference (preventing `C → A → B → C`) and pastes `@A`'s resolved plain text instead.
- **Example 3 (Exponential DAG Explosion Guard):** Card `L1` contains 10 KB of text; `L2` references `L1` 10 times; `L3` references `L2` 10 times; … `L6` would expand to 10 GB. Clicking `L6` halts cleanly at the `50 MB` safety ceiling in milliseconds with an explicit error banner instead of freezing or crashing Summon.
- **Example 4 (Copying Email Address with `@@`):** Typing `Send updates to ops@@acme.com` inside the editor produces literal `Send updates to ops@acme.com` without inserting a reference chip.

---

## 9. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-SCC-01` | Modifier-click to copy without Auto-Paste | Resolved | `Option+Click` (macOS) / `Alt+Click` (Windows) copies resolved snippet text to the clipboard without dispatching Auto-Paste. |

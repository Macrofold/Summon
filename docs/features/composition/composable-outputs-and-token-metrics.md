# Feature Spec: Composable Card Outputs (`@` Graph) & Live Token Metrics

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Target Specification *(Proposed — not yet implemented; see [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** Snippet-to-Snippet `@` composition & basic char/word counts are **Basic (Free)**; cross-type composable outputs (`Checklist`, `Terminal` output, `File Drop Shelf` context pack, `AI Transform` chaining) and AI Token Budget badges are **Pro** *(see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Dynamic Variables & Live System Tokens](./dynamic-variables-and-tokens.md), [Snippet Cards & Composition](../cards/snippet-cards-and-composition.md), [Checklist Cards](../cards/checklist-cards.md), [Scratchpad & Reference Cards](../cards/scratchpad-and-reference-cards.md), [Terminal Cards](../cards/terminal-cards.md), [File Drop Shelf Cards](../cards/file-drop-shelf-cards.md), [AI Transform Cards](../cards/ai-transform-cards.md), [Timer Cards](../cards/timer-cards.md)

## Maintained records

- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP01`, `EXP09`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) (`OQ-COMP-*`)

---

## 1. Purpose & Motivation

In Summon v1.0, only `Snippet` cards can be embedded via `@` references. Expanding Summon for AI developers and visual knowledge workers unlocks massive power when **every content-producing card type participates in the exact same `@` reference graph**:

- Embed a live **Checklist** card inside a prompt so checking or unchecking boxes dynamically adds or removes prompt clauses.
- Embed a live **Scratchpad** card inside `@DailyStandup` so notes jotted throughout the day automatically populate your end-of-day summary.
- Embed a live **Terminal** card (`@TestRunner`) inside `@DebugFailure` so clicking one card copies your debugging prompt plus the last 60 lines of test failure output.
- Embed a **File Drop Shelf** card (`@ContextFiles`) inside `@AskClaude` so checked source files bundle automatically as cleanly formatted Markdown code blocks—complete with a live **Token Counter** showing whether the prompt fits the target LLM's context window!

---

## 2. Generalized `@` Reference Output Matrix

Every card type explicitly declares whether it can be targeted by `@` inside text-composing cards (**Snippets** and **AI Transform** prompt templates), and exactly what plain UTF-8 text it emits when resolved:

| Card Type | Valid `@` Text Target? | Exact Emitted Output When Referenced | Reference Options (Click Chip to Configure) | Platform / Edition Notes |
| --- | --- | --- | --- | --- |
| **`snippet`** | **Yes** | Recursively expanded literal text + child references (verbatim). | None (always verbatim). | All platforms & editions. |
| **`checklist`** | **Yes** | Emits all **currently checked** items in order. If a checked item links to a `@Card`, emits that linked card's resolved output; otherwise emits the item's text. Unchecked items are omitted cleanly (zero stray blank lines). | Separator style: `Double Newline` *(default for linked clauses)*, `Single Newline`, or `Markdown Bullets (- ...)`. | All platforms & editions. |
| **`scratchpad`** | **Yes** | Current live text content of the Scratchpad card verbatim. Empty scratchpad emits `""`. | None. | All platforms & editions. |
| **`reference`** | **Yes** *(Markdown & Color Palette sub-modes; Image-only emits caption/title or `""`)* | For Markdown mode: raw Markdown text verbatim. For Color Palette mode: newline-separated `Name: #HEX` list. | None. | All platforms & editions. |
| **`terminal`** | **Yes** *(Direct macOS & Windows; unavailable on Mac App Store)* | Last **`N`** lines of **ANSI-stripped** live terminal scrollback from the card's active session (default `N = 50`, configurable `10`–`500` lines), trimmed of trailing blank prompt padding. | Line count (`20` / `50` / `100` / `200` / custom `1–500`), optional `Wrap in code fence (```)` toggle *(default ON)*. | On Mac App Store edition (or if the terminal session has never been started / has zero output), emits a clear non-blocking resolution notice rather than silently copying empty context (configurable `"Allow empty"` toggle per reference chip). |
| **`shelf`** *(File Drop Shelf)* | **Yes** *(when holding included text/code files)* | Concatenates all **checked/included text-readable files** on the shelf in order, each formatted with a clean header (`### relative/or/filename.ext`) and fenced code block matching its file extension. Binary files (PNG, PDF, ZIP) are automatically skipped with a count note in the editor. | Include mode (`Checked files only` vs `All text files`), max total size guard (default `2 MB` text cap per shelf reference). | All platforms & editions (reads managed vault copies or readable local file references). |
| **`ai_transform`** | **Yes** | Emits the card's **most recent generated output text** verbatim (enabling multi-step prompt chaining: `@SummarizeTranscript` → `@DraftSlackUpdate`!). | Optional `"If no result yet, prompt to run first"` toggle. | All platforms & editions. |
| **`timer`** | **Yes** | Emits a concise formatted status string (e.g., `24:15 elapsed` or `12:40 remaining (Work)`), useful for time-logged standups or client notes. | Format: `Elapsed`, `Remaining`, or `Summary`. | All platforms & editions. |
| **`browser`** | **Yes** *(URL only)* | Emits the card's **live current URL** if a session is active (expanded or minimized), or its configured **Home URL** if closed. | Format: `Raw URL` *(default)* or `Markdown Link ([Title](URL))`. | All platforms & editions. Never scrapes page DOM silently. |
| **`action`** / **`macro`** | **No** *(not text targets)* | Action and Macro cards execute workflows rather than producing text. They appear in **Macro Stack** step pickers, not Snippet text `@` pickers. | N/A | All platforms & editions. |

---

## 3. Graph Safety, Backlinks & Deletion Protection (Unchanged Core Guarantees)

Extending `@` targets preserves **every** existing safety invariant from [Snippet Cards & Composition](../cards/snippet-cards-and-composition.md):

1. **Profile Isolation:** `@` references remain strictly within a single Profile / Workspace.
2. **Cycle Prevention Across Mixed Types:** Cycle detection walks through **all** referencing card types (`Snippet → Checklist → Snippet`, `AI Transform → Snippet → AI Transform`, etc.) and blocks any self-reference or transitive cycle with the exact cycle path (`A → B → C → A`).
3. **Live "Used by" Backlinks Everywhere:** Every targetable card (`Snippet`, `Checklist`, `Scratchpad`, `Reference`, `Terminal`, `Browser`, `Drop Shelf`, `Timer`, `AI Transform`) displays a live **"Used by"** section in its Card Editor whenever one or more cards reference it (including parent Macro Stacks!).
4. **Reference-Safe Deletion Guard:** Deleting any card currently referenced by a Snippet, Checklist item, AI Transform, or Macro Stack is strictly blocked with the **Cannot Delete Card** modal listing every blocking parent and clickable links to edit them first.
5. **Chip Configuration Popover:** Clicking the body of a configurable reference chip (such as `@TestRunner · last 50 lines` or `@ReviewChecklist · bullets`) opens a compact inline popover to tweak its reference options (e.g., line count or separator) without leaving the editor, while clicking its `✎` button navigates to edit the target card via the standard Back stack.
6. **50 MB Output Ceiling:** All composed outputs combined still enforce Summon's `50 MB` UTF-8 safety limit.

---

## 4. Live Resolved Token, Word & Character Counter

AI developers constantly balance prompt richness against LLM context limits and cost; writers and marketers track character/word limits for social posts, commit messages, and emails.

### 4.1 What Is Measured
- Calculated on the **fully resolved composed output** (expanding all referenced `@` Snippets, checked Checklist clauses, Scratchpads, Terminal output snapshots, and included File Drop Shelf text files; unresolved interactive `{{variables}}` count their placeholder or default value and display a `~` approximate indicator).
- Reports three clean metrics:
  1. **Estimated Tokens** (e.g., `~1,420 tokens`) — fast local heuristic tokenizer calibrated for modern BPE LLMs (English prose + code-aware punctuation/symbol adjustment, accurate within ~5–10% of GPT/Claude/Gemini tokenizers with zero network calls and `< 2 ms` latency).
  2. **Words** (e.g., `980 words`).
  3. **Characters** (e.g., `5,840 chars`).

### 4.2 Where Metrics Appear
1. **Shared Card Editor Footer** *(Snippet, Scratchpad, Reference [Markdown], File Drop Shelf [Context mode], and AI Transform cards)*:
   - Compact muted footer strip: `~1,420 tokens · 980 words · 5,840 chars`.
   - Clicking the counter opens a tiny **Breakdown Popover** showing the per-child contribution (e.g., `Own text: ~210 tokens`, `@CodingRules: ~480 tokens`, `@ContextFiles (4 files): ~730 tokens`) so developers can immediately spot which referenced card is bloating their prompt!
2. **Optional Token Budget Warning (Per Card):**
   - Users may optionally set a target budget on a card (e.g., `4k`, `8k`, `32k`, `128k`, or custom character cap such as `280 chars` for a social post).
   - When resolved output exceeds the chosen budget, the footer counter tints softly amber (`~8,410 / 8,000 tokens`)—purely informational, never blocking copy or edit.
3. **Fill-In Popover Preview:** Updates live as the user types variable values.
4. **Hover Description Popover (Optional Setting):** Users can toggle `"Show token/char count on Snippet hover"` in **Settings → General** (default: OFF to keep the canvas serene).

### 4.3 Performance Invariant
- Token and character counting MUST run debounced/asynchronously off the typing hot path (`≤ 2 ms` for typical prompts; bounded background work for multi-megabyte compositions) and MUST NEVER delay overlay summon (`< 150 ms`) or keystroke latency.

---

## 5. Concrete Worked Examples & Edge Cases

- **Example 1 (One-Click AI Debugging Prompt With Live Terminal Output + Source Files):**
  - `@FixFailure` (Snippet) contains:
    - `"Investigate why tests failed.\n\n### Recent Test Output\n"` + `[Ref: @PytestTerminal (last 60 lines, fenced)]` + `"\n\n### Relevant Files\n"` + `[Ref: @AuthDropShelf (checked files)]` + `"\n\n### Notes\n"` + `[Ref: @DebugScratchpad]`
  - Editor footer shows `~3,850 tokens` (clicking reveals `@AuthDropShelf` = `2,900`, `@PytestTerminal` = `720`, `@DebugScratchpad` = `140`, own text = `90`).
  - Developer runs `pytest` in `@PytestTerminal`, sees a red failure, presses `⌃Space`, clicks `@FixFailure` → full composed debugging context auto-pastes straight into Claude Code!
- **Example 2 (Dynamic Proposal / Email Builder via Checklist + Variables):**
  - `@ClientFollowUp` embeds `[Ref: @ScopeChecklist (double newline)]` + `"\n\nNext steps by {{date:+3 business days | MMM D}}."`
  - Inside `@ScopeChecklist`, `[x] Pricing Breakdown` links to `@PricingSnippet` (which contains `{{Estimate}}`), `[x] Security FAQ` links to `@SecuritySnippet`, and `[ ] Enterprise SLA` is unchecked.
  - Clicking `@ClientFollowUp` prompts ONLY for `Estimate` and produces a clean, gap-free email omitting the Enterprise SLA.
- **Example 3 (Mac App Store User Imports a Direct-Edition Prompt Referencing a Terminal Card):**
  - The `@PytestTerminal` chip remains intact in `@FixFailure` (never stripped!) and displays an honest badge: `Terminal output requires Direct edition`. Clicking `@FixFailure` warns the user instead of silently omitting the terminal output—unless the user checks `"Skip unavailable terminal output"` on that chip.
- **Example 4 (Empty Terminal Output):**
  - `@PytestTerminal` was never started yet. Clicking `@FixFailure` shows a non-blocking banner: `"‘PytestTerminal’ has no terminal output yet — run it first or allow empty output in chip settings."`

---

## 6. Open Questions & Needs-Design Items

| ID | Topic | Status | Recommended Default / Notes |
| --- | --- | --- | --- |
| `OQ-COMP-03` | Exact local token estimation algorithm vs. model-specific tokenizer tables | Open | Use a fast, zero-dependency local BPE-calibrated heuristic (distinguishing prose vs. code symbols, ~5–10% accuracy) labeled honestly with `~` (`~1,420 tokens`) so app bundle size stays tiny and offline performance stays instant. |
| `OQ-COMP-04` | Handling ANSI escape sequences & interactive TUI frames (like `vim` or `claude`) when composing `@TerminalCard` output | Open | Strip all ANSI color/cursor control sequences and blank trailing lines; pull from the clean rendered line buffer rather than raw PTY control bytes so TUI output stays legible. |

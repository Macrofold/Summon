# Feature Spec: Composable Card Outputs (`@` Graph) & Live Token Metrics

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Target Specification *(Proposed — not yet implemented; see [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** Snippet-to-Snippet `@` composition & basic char/word counts are **Basic (Free)**; cross-type composable outputs (`Checklist`, `Scratchpad`, `Reference` Color Palettes, `Terminal` output, `Timer`, `Browser` URL, `AI Task` chaining) and AI Token Budget badges are **Pro** *(see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Dynamic Variables & Live System Tokens](./dynamic-variables-and-tokens.md), [AI Task Cards](../ai/ai-task-cards.md), [Snippet Cards & Composition](../cards/snippet-cards-and-composition.md), [Checklist Cards](../cards/checklist-cards.md), [Scratchpad & Reference Cards](../cards/scratchpad-and-reference-cards.md), [Terminal Cards](../cards/terminal-cards.md), [Timer Cards](../cards/timer-cards.md)

## Maintained records

- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP01`, `EXP09`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) (`OQ-COMP-*`)

---

## 1. Purpose & Motivation

In Summon v1.0, only `Snippet` cards can be embedded via `@` references. Expanding Summon unlocks seamless composition when **every text-producing card type participates in the exact same `@` reference graph**:

- Embed a live **Checklist** card inside a prompt or **AI Task** so checking or unchecking boxes dynamically adds or removes clauses.
- Embed a live rich-Markdown **Scratchpad** card inside `@DailyStandup` so notes jotted throughout the day automatically populate your end-of-day summary.
- Embed a live **Terminal** card (`@TestRunner`) inside a Snippet or **AI Task** so clicking one card includes the last `N` lines of test failure output.
- Chain an **AI Task** card's output (`@SummarizeUnreadEmails`) into a downstream Snippet or second **AI Task** (`@DraftMorningPlan`).

*(Note: **File Board** cards are intentionally excluded from `@` text copy-paste composition—modern CLI coding agents in **AI Task** and **AI Quick Chat** cards read repository files directly in their working folder/worktree rather than requiring manual file copy-pasting; see [Community Workflow Research §2.4](../../research/desktop-agent-and-hud-workflows.md#24-finding-4--why-developers-dont-manually-drag-code-files-into-prompts-anymore).)*

---

## 2. Generalized `@` Reference Output Matrix

Every card type explicitly declares whether it can be targeted by `@` inside text-composing cards (**Snippets** and **AI Task** prompt templates), and what UTF-8 text it emits when resolved:

| Card Type | Valid `@` Text Target? | Exact Emitted Output When Referenced | Reference Options (Click Chip to Configure) | Platform / Edition Notes |
| --- | --- | --- | --- | --- |
| **`snippet`** | **Yes** | Recursively expanded literal text + child references (verbatim). | None (always verbatim). | All platforms & editions. |
| **`checklist`** | **Yes** | Emits all **currently checked** items in order. If a checked item links to a `@Card`, emits that linked card's resolved output; otherwise emits the item's text. Unchecked items are omitted cleanly (zero stray blank lines). | Separator style: `Double Newline` *(default for linked clauses)*, `Single Newline`, or `Markdown Bullets (- ...)`. | All platforms & editions. |
| **`scratchpad`** | **Yes** | Current live Markdown content of the Scratchpad card verbatim (whether unlocked or locked in Read-Only mode). Empty scratchpad emits `""`. | None. | All platforms & editions. |
| **`reference`** | **Yes** *(Color Palette mode only)* | Emits newline-separated `Name: #HEX` (or active token format) list for Color Swatch Palettes. *(Reference Image mode is purely visual and is not a text `@` target.)* | Format: `Name + Value` *(default)* or `Values Only`. | All platforms & editions. |
| **`terminal`** | **Yes** *(Direct macOS & Windows; unavailable on Mac App Store)* | Last **`N`** lines of **ANSI-stripped** live terminal scrollback from the card's active session (default `N = 50`, configurable `10`–`500` lines), trimmed of trailing blank prompt padding. | Line count (`20` / `50` / `100` / `200` / custom `1–500`), optional `Wrap in code fence (```)` toggle *(default ON)*. | On Mac App Store edition (or if the terminal session has never started / has zero output), surfaces an honest resolution notice unless `"Allow empty"` is toggled ON on that chip. |
| **`ai_task`** | **Yes** | Emits the card's **most recent completed final answer** (clean Markdown text) verbatim—enabling multi-step chaining (`@CheckUnreadEmails` → `@MorningBriefing`). | Optional `"Run automatically first if no result exists"` toggle when triggered inside a Macro. | All platforms & editions. |
| **`timer`** | **Yes** | Emits a concise formatted status string (e.g., `24:15 elapsed` or `2/4 Pomodoros completed (50m logged)`), useful for time-logged standups or client notes. | Format: `Elapsed`, `Remaining`, or `Summary`. | All platforms & editions. |
| **`browser`** | **Yes** *(URL only)* | Emits the card's **live current URL** if a session is active (expanded or minimized), or its configured **Home URL** if closed. | Format: `Raw URL` *(default)* or `Markdown Link ([Title](URL))`. | All platforms & editions. Never scrapes page DOM silently. |
| **`launcher`** / **`macro`** / **`file_board`** / **`ai_chat`** | **No** *(not text targets)* | Interactive workflow/staging cards rather than text blocks. (`Launcher`, `AI Task`, `Terminal`, `Browser`, `Snippet`, `Checklist`, and `Timer` cards can all be invoked as steps inside a **Macro**!) | N/A | All platforms & editions. |

---

## 3. Graph Safety, Backlinks & Deletion Protection (Unchanged Core Guarantees)

1. **Profile Isolation:** `@` references remain strictly within a single Profile / Workspace.
2. **Cycle Prevention Across Mixed Types:** Cycle detection walks through **all** referencing card types (`Snippet ↔ Checklist`, `AI Task ↔ Snippet`, `Macro ↔ Macro`, etc.) and blocks any self-reference or transitive cycle with the exact cycle path (`A → B → C → A`).
3. **Live "Used by" Backlinks Everywhere:** Every targetable card displays a live **"Used by"** section in its Card Editor whenever one or more cards (including parent **Macros**!) reference it.
4. **Reference-Safe Deletion Guard:** Deleting any card currently referenced by another card or **Macro** is strictly blocked with the **Cannot Delete Card** modal listing every blocking parent and clickable links to edit them first.
5. **Chip Configuration Popover:** Clicking the body of a configurable reference chip (such as `@TestRunner · last 50 lines` or `@ReviewChecklist · bullets`) opens a compact inline popover to adjust options without leaving the editor; clicking `✎` opens the target card via the Back stack.
6. **50 MB Output Ceiling:** All composed text outputs enforce Summon's `50 MB` UTF-8 safety limit.

---

## 4. Live Resolved Token, Word & Character Counter

### 4.1 What Is Measured
- Calculated on the **fully resolved composed output** (expanding all referenced `@` cards; unresolved interactive `{{placeholders}}` count their default/current value and display a `~` approximate indicator).
- Reports three metrics in the Card Editor footer (`Snippet`, `Scratchpad`, and `AI Task` prompt editors):
  1. **Estimated Tokens** (`~1,420 tokens` — fast local BPE-calibrated heuristic, `< 2 ms`, zero network calls),
  2. **Words** (`980 words`),
  3. **Characters** (`5,840 chars`).
- Clicking the footer counter opens a compact **Breakdown Popover** showing the per-child contribution (`Own text: ~210 tok`, `@CodingRules: ~480 tok`, `@TestRunner: ~730 tok`).
- Optional per-card **Token / Character Budget Warning** tints the counter softly amber when exceeded (`~8,410 / 8,000 tokens`) without blocking copy or execution.

---

## 5. Concrete Worked Examples & Edge Cases

- **Example 1 (Daily Standup From Scratchpad + Timer):**
  - `@DailyStandup` Snippet embeds `"### Progress ({{date}})\n"` + `[Ref: @WorkScratchpad]` + `"\n\nFocus logged: "` + `[Ref: @PomodoroTimer (Summary)]`. Clicking `@DailyStandup` at 5 PM copies the day's rich Markdown notes + logged Pomodoro time in 1 click!
- **Example 2 (Chaining Two AI Tasks in a Macro):**
  - Step 1 runs `@SummarizeGitLog` (`AI Task`); Step 2 copies `@ReleaseAnnouncement` (`Snippet` embedding `@SummarizeGitLog` + `{{Product Version}}`). Running the **Macro** asks for `Product Version` once up front, runs `@SummarizeGitLog`, and copies the finished announcement!
- **Example 3 (Mac App Store User Imports a Prompt Referencing a Terminal Card):**
  - The `@TestRunner` chip stays intact (never stripped!) with an honest badge (`Terminal output requires Direct edition`) and warns cleanly unless `"Allow empty"` is enabled on that chip.

---

## 6. Open Questions & Needs-Design Items

| ID | Topic | Status | Recommended Default / Notes |
| --- | --- | --- | --- |
| `OQ-COMP-03` | Local heuristic token estimator vs. bundled model-specific tokenizer tables | Open | Use a fast, zero-dependency local BPE-calibrated heuristic (~5–10% accuracy) labeled with `~` (`~1,420 tokens`) so bundle size stays tiny and offline speed stays instant. |
| `OQ-COMP-04` | Stripping ANSI escape codes & TUI redraws when composing `@TerminalCard` output | Open | Pull from the clean rendered line buffer with ANSI sequences and blank trailing lines stripped. |

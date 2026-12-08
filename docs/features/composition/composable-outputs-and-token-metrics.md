# Feature Spec: Composable Card Outputs (`@` Graph) & Live Token Metrics

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows; interactive desktop sign-off tracked in [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** **All Tiers (Included in Summon Free)** — every `@` composable output type and live token/word/character counter is unlocked in `Summon Free` inside its `1` Workspace and `15` active Cards *(see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Dynamic Variables & Live System Tokens](./dynamic-variables-and-tokens.md), [AI Task Cards](../ai/ai-task-cards.md), [Snippet Cards & Composition](../cards/snippet-cards-and-composition.md), [Checklist Cards](../cards/checklist-cards.md), [Scratchpad & Reference Cards](../cards/scratchpad-and-reference-cards.md), [Terminal Cards](../cards/terminal-cards.md)

## Maintained records

- Technical Design: [Wave 1 Design](../../projects/composable-foundation-and-wave1-design.md) · [Wave 2 Design (`TokenEstimator` & `@Terminal` Output)](../../projects/ai-agents-and-wave2-design.md)
- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP01`, `EXP09`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) *(all `OQ-COMP-*` resolved)*

---

## 1. Purpose & Motivation

In Summon v1.0, only `Snippet` cards can be embedded via `@` references. Expanding Summon unlocks seamless composition when **every text-producing card type participates in the exact same `@` reference graph**:

- Embed a live **Checklist** card inside a prompt or **AI Task** so checking or unchecking boxes dynamically adds or removes clauses.
- Embed a live rich-Markdown **Scratchpad** card inside `@DailyStandup` so notes jotted throughout the day automatically populate your end-of-day summary.
- Embed a live **Terminal** card (`@TestRunner`) inside a Snippet or **AI Task** so clicking one card includes the last `N` lines of test failure output.
- Chain an **AI Task** card's output (`@SummarizeUnreadEmails`) into a downstream Snippet or second **AI Task** (`@DraftMorningPlan`).

---

## 2. Generalized `@` Reference Output Matrix

Only **text-producing card types** appear in the `@` Mention Picker inside Snippet and AI Task editors (keeping the picker fast, clean, and free of non-text utility tiles):

| Card Type | Valid `@` Text Target? | Exact Emitted Output When Referenced | Reference Options (Click Chip to Configure) | Platform / Edition Notes |
| --- | --- | --- | --- | --- |
| **`snippet`** | **Yes** | Recursively expanded literal text + child references (verbatim). | None (always verbatim). | All platforms & editions. |
| **`checklist`** | **Yes** | Emits all **currently checked** items in order. If a checked item links to a `@Card`, emits that linked card's resolved output; otherwise emits the item's text. Unchecked items are omitted cleanly (zero stray blank lines). | Separator style: `Double Newline` *(default for linked clauses)*, `Single Newline`, or `Markdown Bullets (- ...)`. | All platforms & editions. |
| **`scratchpad`** | **Yes** | Current live Markdown content of the Scratchpad card verbatim (whether unlocked or locked in Read-Only mode). Empty scratchpad emits `""`. | None. | All platforms & editions. |
| **`terminal`** | **Yes** *(Direct macOS & Windows; unavailable on Mac App Store)* | Last **`N`** lines of **ANSI-stripped** live terminal scrollback from the card's active session (default `N = 50`, configurable `10`–`500` lines), trimmed of trailing blank prompt padding. | Line count (`20` / `50` / `100` / `200` / custom `1–500`), optional `Wrap in code fence (```)` toggle *(default ON)*. | On Mac App Store edition (or if the terminal session has never started / has zero output), surfaces an honest resolution notice unless `"Allow empty"` is toggled ON on that chip. |
| **`ai_task`** | **Yes** | Emits the card's **most recent completed final answer** (clean Markdown text) verbatim—enabling multi-step chaining (`@CheckUnreadEmails` → `@MorningBriefing`). | Optional `"Run automatically first if no result exists"` toggle when triggered inside a Macro. | All platforms & editions. |
| **Native Integration** *(proposed)* | Yes when the selected recipe declares eligible text fields. | The single snapshot the user chose with **Use as output** on this device. New rows never replace it. Loss of access, deletion or expiry invalidates it. Resolving the chip reads only local state. | An unavailable snapshot requires selection unless **Allow empty** is enabled for that chip. | [Output selection, expiry and disclosure](../integrations/composition-and-actions.md#select-an-output) |
| **`browser`** / **`reference`** / **`timer`** / **`launcher`** / **`macro`** / **`file_board`** / **`ai_chat`** | **No** *(not prose `@` targets)* | Interactive, visual, or staging cards rather than prose building blocks. *(All card types remain selectable as workflow steps inside a **Macro**!)* | N/A | All platforms & editions. |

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

- **Example 1 (Daily Standup From Scratchpad + Checklist):**
  - `@DailyStandup` Snippet embeds `"### Progress ({{date}})\n"` + `[Ref: @WorkScratchpad]` + `"\n\n### Completed\n"` + `[Ref: @SprintChecklist (bullets)]`. Clicking `@DailyStandup` at 5 PM copies the day's rich Markdown notes + checked items in 1 click!
- **Example 2 (Chaining Two AI Tasks in a Macro):**
  - Step 1 runs `@SummarizeGitLog` (`AI Task`); Step 2 copies `@ReleaseAnnouncement` (`Snippet` embedding `@SummarizeGitLog` + `{{Product Version}}`). Running the **Macro** asks for `Product Version` once up front, runs `@SummarizeGitLog`, and copies the finished announcement!
- **Example 3 (Mac App Store User Imports a Prompt Referencing a Terminal Card):**
  - The `@TestRunner` chip stays intact (never stripped!) with an honest badge (`Terminal output requires Direct edition`) and warns cleanly unless `"Allow empty"` is enabled on that chip.

---

## 6. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-COMP-03` | Local heuristic token estimator vs. bundled model-specific tokenizer tables | **Resolved** | Zero-dependency `< 1 ms` `TokenEstimator` (`~` prefix, verified via `EXP-COMP-TOKEN-SPEED` in [Wave 2 Design §7](../../projects/ai-agents-and-wave2-design.md#7--1-ms-token-estimator--terminal-output-stripper-exp09--oq-comp-03--oq-comp-04-resolved)). |
| `OQ-COMP-04` | Stripping ANSI escape codes & TUI redraws when composing `@TerminalCard` output | **Resolved** | Extract clean parsed lines directly from `SwiftTerm` / `xterm.js` line buffers with trailing blank prompt lines trimmed ([Wave 2 Design §7](../../projects/ai-agents-and-wave2-design.md#7--1-ms-token-estimator--terminal-output-stripper-exp09--oq-comp-03--oq-comp-04-resolved)). |

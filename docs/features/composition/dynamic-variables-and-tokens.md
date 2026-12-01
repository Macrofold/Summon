# Feature Spec: Dynamic Fill-In Variables & Live System Tokens

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Target Specification *(Proposed — not yet implemented; see [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** Pro *(with non-destructive downgrade guarantees; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Composable Card Outputs & Token Metrics](./composable-outputs-and-token-metrics.md), [Snippet Cards & Composition](../cards/snippet-cards-and-composition.md), [Terminal Cards](../cards/terminal-cards.md), [Browser Cards](../cards/browser-cards.md), [Action & Macro Cards](../cards/action-and-macro-cards.md), [AI Transform Cards](../cards/ai-transform-cards.md), [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md)

## Maintained records

- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP01`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) (`OQ-COMP-*`)

---

## 1. Purpose & Motivation

Static templates break the instant a single name, branch, ticket ID, date, or tone changes. Users end up maintaining ten near-duplicate prompts, commands, or URLs—or pasting a template and manually hunting through it to replace placeholders.

Summon solves this with one **generalized variable and live token language** (`{{...}}`) that works identically inside:
- **Snippet cards** (including deeply nested `@` reference graphs),
- **Terminal card commands** (e.g., `git checkout -b {{branch}}`),
- **Browser card Home URLs** and **Action card URLs / deep links** (e.g., `https://linear.app/team/issue/{{clipboard}}`), and
- **AI Transform card prompt templates**.

When a user triggers any card containing unresolved interactive variables, Summon opens a fast, keyboard-driven **Inline Fill-In Popover** right beside the card—letting the user tab through inputs, press `Enter`, and land back in their work in under two seconds.

---

## 2. Generalized Token Syntax & Types

Every token is delimited by double curly braces `{{ ... }}`. Leading and trailing whitespace immediately inside the braces is ignored (`{{ name }}` and `{{name}}` are equivalent).

### 2.1 Escaping Literal Braces
Because developers frequently write code templates containing double braces (Jinja, Handlebars, Go templates, Vue, Mustache, JSON-in-Swift):
- Prefixing with a backslash (`\{{name}}`) renders literal `{{name}}` and is **never** prompted or evaluated as a Summon token.
- Escaping applies only to `\{{`; any other backslash sequence (such as `\n` or Windows file paths `C:\Users\alex`) is preserved completely verbatim.
- Inside an editor, Summon optionally lets a card toggle **"Disable variables on this card"** (default: enabled for Pro users; off when explicitly toggled for raw Handlebars/Jinja code snippets) so pasting a 200-line Jinja template requires zero manual escaping.

### 2.2 Interactive User-Input Variables (Prompted on Activation)

| Syntax | Control Type | Meaning & Rules | Example |
| --- | --- | --- | --- |
| `{{field_name}}` | Single-line text input | Prompts for a short text value. `field_name` is displayed cleanly as a human label (`pr_number` → `Pr Number`, or exact text if already capitalized like `Client Name`). | `Review PR #{{PR Number}}` |
| `{{field_name=default value}}` | Single-line text input (pre-filled) | Pre-fills the input with `default value` (selected for 1-keystroke overwrite). Submitting without editing uses the default. | `Target branch: {{Branch=main}}` |
| `{{multiline: Field Name}}` or `{{multiline: Field Name=default}}` | Multi-line text area | Renders a compact scrollable multi-line text area (3–5 visible lines) for pasting logs, stack traces, or bullet lists. `⌘Enter` / `Ctrl+Enter` submits from inside a multi-line field (`Enter` inserts a newline). | `Error trace:\n{{multiline: Stack Trace}}` |
| `{{select: Label \| Opt 1, Opt 2, Opt 3}}` | Dropdown / segmented picker | Presents explicit choices; first option is selected by default unless an option is prefixed with `*` (e.g., `*Balanced`). Supports keyboard arrow/typeahead selection. | `Tone: {{select: Tone \| Direct, *Warm, Executive}}` |
| `{{toggle: Label \| Text when enabled}}` | Checkbox toggle | Defaults to **OFF** (emits empty string `""`), or defaults to **ON** when written `{{toggle+: Label \| Text when enabled}}`. When ON, emits the text after `\|` (which may itself contain literal newlines or escaped pipes `\|`). | `{{toggle+: Include Tests \| Write unit tests covering edge cases.}}` |
| `{{optional: Field Name}}` | Optional single-line input | Explicitly allows blank submission (required inputs highlight gently if empty when `Enter` is pressed unless marked optional or given a default—see §4.2). | `CC: {{optional: Stakeholder}}` |

### 2.3 Automatic Live System Tokens (Zero Prompting Required)
System tokens resolve automatically at activation time without opening the Fill-In Popover (unless the card also contains interactive variables):

| Syntax | Resolved Output | Edge Cases & Fallback Rules |
| --- | --- | --- |
| `{{clipboard}}` | Current plain-text contents of the OS clipboard at the instant the user activates the card. | If the clipboard is empty or holds non-text data (such as an image or file reference), resolves to empty string `""` **and** displays a non-blocking warning inside the Fill-In Popover (or aborts with a clear banner `"Clipboard has no text for {{clipboard}}"` if clipboard-only with no other output; never crashes). |
| `{{date}}` | Today's local date in ISO format (`YYYY-MM-DD`, e.g., `2026-12-01`). | Uses the user's current local timezone. |
| `{{date:FORMAT}}` | Current local date formatted using standard tokens (`YYYY`, `YY`, `MMMM`, `MMM`, `MM`, `M`, `DDDD`, `DDD`, `DD`, `D`, `dddd`, `ddd`). | Examples: `{{date:MMM D, YYYY}}` → `Dec 1, 2026`; `{{date:dddd}}` → `Tuesday`. Unrecognized format text passes through safely. |
| `{{date:+N days}}`, `{{date:-N days}}`, `{{date:+N business days}}`, `{{date:+N weeks}}` (combinable with format via `\|`: `{{date:+3 business days \| MMM D}}`) | Relative local date offset. Business days skip Saturday and Sunday. | Example: on Friday Dec 4, `{{date:+2 business days}}` → `2026-12-08` (Tuesday). Invalid offset syntax leaves literal token intact and shows an inline editor hint. |
| `{{time}}` / `{{time:HH:mm}}` / `{{time:h:mm a}}` | Current local time (`HH:mm` 24-hour default, or custom 12h/24h format with optional seconds). | Example: `{{time:h:mm a}}` → `1:15 PM`. |
| `{{datetime}}` | Local ISO-8601 date and time (`2026-12-01 13:15`). | — |
| `{{active_app}}` | Localized display name of the external application that was active immediately before Summon was summoned (e.g., `Cursor`, `Xcode`, `Figma`, `Google Chrome`). | Resolves to `""` if no prior external app was recorded. Requires **zero** extra OS permissions on macOS or Windows. |
| `{{active_window_title}}` | Title of the frontmost external window immediately prior to Summon (when obtainable by the OS). | On macOS App Store edition (where reading other apps' window titles is sandbox-restricted), cleanly degrades to `{{active_app}}` or `""` with a transparent inline note in the editor variable helper—never prompts for forbidden permissions. |
| `{{profile}}` | Name of the currently active Summon Profile / Workspace (e.g., `Engineering`). | Always available. |
| `{{card_title}}` | Canonical title of the root card being activated. | Always available. |
| `{{uuid}}` | Freshly generated lowercase RFC-4122 UUID v4 (each occurrence generates a fresh unique UUID). | Useful for mock payloads, test fixtures, and request correlation IDs. |

### 2.4 Nesting & Composition Semantics
- **System tokens inside defaults:** A variable default MAY reference a system token, e.g., `{{Release Date={{date:+7 days}}}}` or `{{Ticket={{clipboard}}}}`. The Fill-In Popover pre-populates with the evaluated live value (e.g., `ENG-482` from clipboard) so the user can accept it with a single `Enter` or type an override!
- **No recursive evaluation of user-entered text (Injection Guard):** Once the user enters a value (or `{{clipboard}}` is read), Summon **NEVER** re-parses the user's input or clipboard contents for `{{...}}` tokens or `@` references. If the user's clipboard contains `Hello {{secret}}`, `{{clipboard}}` substitutes literally as `Hello {{secret}}` with zero double-evaluation.

---

## 3. Graph-Wide Variable Discovery & Deduplication (`@` DAG Rules)

When a root card references other cards via `@` (for example, `@MasterPRReview` embeds `@Role` + `@LanguageRules` + `@ReviewChecklist`):

1. **Deterministic Traversal Order:** Summon walks the entire reachable `@` graph in **left-to-right, depth-first order** (including only **checked** items/clauses from referenced [Checklist Cards](../cards/checklist-cards.md)!) to discover every interactive variable.
2. **Case-Insensitive Name Deduplication:**
   - Variables sharing the same normalized key (case-insensitive, trimmed, e.g., `{{language}}` in `@Role` and `{{Language}}` in `@LanguageRules`) collapse into **one single input field** in the Fill-In Popover!
   - Entering `"Swift"` once substitutes `"Swift"` into **every** matching occurrence across the root card and all referenced child cards.
3. **Conflicting Definitions for the Same Variable Key:**
   - If `@CardA` defines `{{Tone}}` (plain text) and `@CardB` defines `{{select: Tone | Direct, Warm}}`, the **more specific definition** (`select` / `toggle` / `multiline` / explicit default) wins when building the popover control, preserving the first-seen display order.
   - If two `select` definitions with the same key list different option sets, their options are unioned in order of first appearance (deduplicated) so neither card loses a valid choice.
4. **Inactive Conditional Clauses Are Skipped:**
   - If `@ReviewChecklist` links an **unchecked** item to `@MigrationClause` (which contains `{{db_engine}}`), Summon does **NOT** prompt the user for `db_engine` because `@MigrationClause` is excluded from the current output. Checking that item immediately includes `db_engine` on next activation!

---

## 4. Inline Fill-In Popover UX

### 4.1 Appearance & Placement
- When the user activates a card containing one or more interactive variables:
  - Summon opens a compact, theme-matched **Fill-In Popover** anchored directly next to the clicked card (or centered over the canvas if activated from Master List / Quick-Jump), automatically clamping inside usable screen bounds.
  - **Header:** Card icon + canonical title, plus a subtle **"Copy Raw"** overflow action (for inspecting/copying the unexpanded template when needed).
  - **Fields List:** Ordered in first-appearance order across the composed graph; scrolls cleanly if a card has more than 6 fields (max popover height `440` logical pt).
  - **Live Mini-Preview Toggle (Optional Collapsible Footer):** Shows a live 2–3 line preview of the resolved text (or exact Terminal command / URL) + updated **Token / Char count** as the user types.
  - **Primary Action Button:** Contextual to the card type:
    - Snippet card: **`Copy`** (or **`Paste`** when Auto-Paste is active; `⌥+Enter` / `Alt+Enter` copies without Auto-Paste!)
    - Terminal card: **`Run Command`**
    - Browser card: **`Open Page`**
    - Action card: **`Run Action`**
    - AI Transform card: **`Run Transform`**

### 4.2 Keyboard Ergonomics & Validation
- First input field receives focus immediately on open (`< 30 ms` render).
- `Tab` / `Shift+Tab` moves sequentially across all inputs, dropdowns, and toggles.
- `Enter` submits from any single-line field, dropdown, or toggle (`⌘Enter` / `Ctrl+Enter` submits from inside a `multiline` field).
- `Esc` closes the Fill-In Popover cleanly without copying/running anything and keeps the Summon overlay open (priority above Card Editor and Canvas in [Overlay Lifecycle §4.1](../platform/overlay-lifecycle-and-focus.md#41-innermost-first-escape-hierarchy)).
- **Required vs. Blank Validation:**
  - Standard `{{name}}` fields highlight softly and focus the first empty field if the user presses `Enter` with an empty required value—**with a gentle inline hint**: `"Press Enter again to leave blank"` (second `Enter` submits with `""` so Summon never traps a user who genuinely wants a blank field!).
  - `{{optional: name}}` and fields with explicit `=default` never warn on submission.

### 4.3 Recent-Value Memory (Smart Recall)
- Per-card (strictly **machine-local**—never synced or exported so sensitive client names or PR numbers stay private), Summon remembers the **last 5 values** entered for each variable key on that card.
- Pressing `↓` inside an empty input (or clicking its subtle history chevron) shows the recent values for 1-click recall, plus an optional per-card toggle **"Remember last values as default"** (default: OFF so each fill starts fresh unless the user wants sticky values during a sprint).

---

## 5. Cross-Card Usage Rules

| Card Type | Where `{{...}}` Is Evaluated | Special Safety Rules |
| --- | --- | --- |
| **Snippet** | Root body + all recursively referenced `@` cards | Respects the `50 MB` resolved output ceiling. Substituted text is never re-parsed. |
| **Terminal** | `Command on Card Click` (`terminalCommand`) | Values containing shell metacharacters (`;`, `&&`, `\|`, `` ` ``, `$()`) trigger a clear inline warning badge in the Fill-In Popover (`"Contains shell control characters"`) and optionally offer a `{{shellquote: arg}}` modifier that automatically quotes the value safely for the card's active shell (`zsh`/`bash`/`PowerShell`/`cmd`)! |
| **Browser** | `Home URL` (`browserURL`) | Values substituted into query parameters or path segments are automatically URL-percent-encoded when using `{{urlencode: Query}}` (and standard spaces are encoded safely in URLs automatically). |
| **Action** | Target URL / Deep Link or Apple Shortcut input text | Automatically encodes URL components for URL actions; passes raw resolved text as Shortcut input for Apple Shortcuts. |
| **AI Transform** | System instruction / prompt template | Combines seamlessly with `{{clipboard}}`, `@` references, and attached File Drop Shelf context. |
| **Macro Stack** | Deduplicated across **all steps** in the Macro Stack! | If Step 1 (`@CreateBranchTerminal`) and Step 2 (`@OpenPRBrowser`) both reference `{{branch}}`, running the Macro prompts for `branch` **once up front** before Step 1 starts, then feeds that single value into every step! |

---

## 6. Editor Authoring Assistance

Inside the Shared Card Editor (for any variable-capable card):
- Typing `{{` opens a lightweight, non-blocking **Variable & Token Autocomplete Popover** offering:
  - Quick inserts for all Live System Tokens (`{{clipboard}}`, `{{date}}`, `{{time}}`, `{{active_app}}`, etc.) with live evaluated preview right next to each row (e.g., `{{date}} → 2026-12-01`).
  - Quick templates for Interactive Controls (`Text Input`, `Default Value`, `Multi-line`, `Dropdown Select`, `Toggle Clause`, `Shell-Quoted Input`).
  - Any variable names **already declared** in this card or its referenced `@` children (making exact key reuse effortless!).
- Valid `{{...}}` tokens receive subtle accent pill/syntax tinting inside the editor so they stand out cleanly from prose without disrupting copy/paste or plain-text editing.
- Malformed unclosed tokens (e.g., `{{client_name` without closing `}}`) are never silently dropped—they render as literal text and show a subtle non-blocking hint in the editor footer.

---

## 7. Data Classification & Portability

- **Portable (`.summon.json` & Cloud Sync):** All `{{...}}` token text inside card payloads and the per-card `"Disable variables"` boolean travel losslessly as plain UTF-8 text.
- **Strictly Local (Never Synced or Exported):** Per-card recent variable values and sticky last-used input history (prevents leaking sensitive client names, tickets, or credentials).

---

## 8. Concrete Worked Examples & Edge Cases

- **Example 1 (AI Code Review Across Referenced Cards):**
  - `@Persona` = `"You are a senior {{Language=TypeScript}} engineer."`
  - `@Style` = `"Focus on {{select: Focus | *Correctness, Security, Performance}} in {{Language}}."`
  - `@ReviewPR` = `[Ref: @Persona]\n[Ref: @Style]\n\nDiff:\n{{clipboard}}`
  - User copies a git diff, presses `⌃Space`, clicks `@ReviewPR`.
  - Popover asks for **only 2 fields** (`Language` pre-filled with `TypeScript`, and `Focus` defaulting to `Correctness`)—`{{clipboard}}` resolves automatically without prompting.
  - User presses `Enter` → Summon copies/auto-pastes the complete composed prompt into Claude/Cursor and fades out in 75 ms.
- **Example 2 (Parameterized Terminal Command):**
  - Terminal card command: `git checkout -b {{Branch}} && git push -u origin {{Branch}}`.
  - User clicks card → popover asks once for `Branch` → user types `feat/drop-shelf` + `Enter` → terminal runs `cd '~/Projects/summon' && git checkout -b feat/drop-shelf && git push -u origin feat/drop-shelf`.
- **Example 3 (1-Click Jira/Linear Ticket Launcher):**
  - Action or Browser card URL: `https://linear.app/acme/issue/{{Ticket={{clipboard}}}}`.
  - User highlights `ENG-412`, presses `⌘C`, presses `⌃Space`, clicks **Open Ticket**. Popover pre-fills `ENG-412`; pressing `Enter` opens `https://linear.app/acme/issue/ENG-412` (or if written directly as `https://linear.app/acme/issue/{{clipboard}}`, opens immediately with **zero** popover!).
- **Example 4 (Writing a Jinja Template Without Triggering Variables):**
  - User creates a Snippet card containing `<h1>{{ user.name }}</h1>` and turns on **"Disable variables on this card"** (or writes `\{{ user.name }}`). Clicking the card copies `<h1>{{ user.name }}</h1>` immediately with no popover.
- **Example 5 (Clipboard Contains Curly Braces):**
  - Clipboard holds `{"msg": "{{date}}"}`. Card body is `Explain this JSON:\n{{clipboard}}`.
  - Resolved output is literally `Explain this JSON:\n{"msg": "{{date}}"}`—the `{{date}}` inside the clipboard is **never** evaluated.

---

## 9. Open Questions & Needs-Design Items

| ID | Topic | Status | Recommended Default / Notes |
| --- | --- | --- | --- |
| `OQ-COMP-01` | Variable prompt behavior when a Pro user downgrades to Basic on an *existing* card containing `{{variables}}` | Open | Follow Summon's non-destructive downgrade rule: existing cards keep resolving their variables cleanly, while authoring *new* variable-enabled templates or opening the variable autocomplete helper displays a calm Pro badge. (See [Open-Core Tiers](../distribution/open-core-tiers-and-entitlements.md).) |
| `OQ-COMP-02` | Maximum distinct interactive fields prompted in one Fill-In Popover | Open | Soft cap at `50` distinct fields per activation (prevents pathological templates from freezing popover layout; reports a clear inline error if exceeded). |

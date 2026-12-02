# Feature Spec: Dynamic Placeholders (`{{...}}`), Inline Merge-Tag Filler, Presets & Live System Tokens

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Target Specification *(Proposed — not yet implemented; see [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** **Pro** *(with non-destructive downgrade guarantees; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Composable Card Outputs & Token Metrics](./composable-outputs-and-token-metrics.md), [AI Task Cards](../ai/ai-task-cards.md), [Snippet Cards & Composition](../cards/snippet-cards-and-composition.md), [Terminal Cards](../cards/terminal-cards.md), [Browser Cards](../cards/browser-cards.md), [Launcher & Macro Cards](../cards/launcher-and-macro-cards.md), [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md)
- **Related Research:** [Community Workflow Research §3.3 (Inline Merge-Tag Pills & Presets)](../../research/desktop-agent-and-hud-workflows.md#33-finding-7--inline-mad-libs-tag-pills--preset-switching-over-detached-forms)

## Maintained records

- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP01`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) (`OQ-COMP-*`)

---

## 1. Purpose & Motivation

Static templates break the instant a client name, branch, ticket ID, pasted paragraph, date, or tone changes. At the same time, conventional "form above a separate preview box" dialogs feel clunky, hide surrounding sentence grammar, and become tedious when a card has 10–20 variables that mostly fall into 4 or 5 recurring configurations.

Summon solves this with one **generalized placeholder and input language (`{{...}}`)** shared across:
- **Snippet cards** (including deeply nested `@` reference graphs),
- **AI Task cards** (letting any saved prompt or agent workflow accept pasted text, dropdown options, or parameters right before running!),
- **Terminal card commands** (e.g., `git checkout -b {{Branch}}`),
- **Browser card Home URLs** and **Launcher card URLs / deep links / Shortcuts** (e.g., `https://linear.app/team/issue/{{clipboard}}`), and
- **Macro cards** (prompting once up front across all steps in the macro).

> **Community Workflow Grounding ([Research §3.3](../../research/desktop-agent-and-hud-workflows.md#33-finding-7--inline-mad-libs-tag-pills--preset-switching-over-detached-forms)):** Across modern power-user tools (Linear templates, Craft/Coda interactive docs, Raycast Snippets), users strongly prefer editing tag-like pills **directly inline inside the rendered sentence** rather than filling out a detached form above a duplicate preview—and rely heavily on **Named Presets** plus **Last Used** values for high-variable templates.

---

## 2. Generalized Placeholder Syntax & Tag Types

Every placeholder is delimited by double curly braces `{{ ... }}`. Leading and trailing whitespace immediately inside the braces is ignored (`{{ name }}` and `{{name}}` are equivalent).

### 2.1 Escaping Literal Braces
Because developers frequently write code or templates containing double braces (Jinja, Handlebars, Go templates, Vue, Mustache):
- Prefixing with a backslash (`\{{name}}`) renders literal `{{name}}` and is **never** evaluated as a Summon placeholder.
- Escaping applies only to `\{{`; any other backslash sequence (`\n`, Windows paths `C:\Users\alex`) is preserved verbatim.
- Inside the Card Editor, any card can also toggle **"Disable placeholders on this card"** ON so pasting a 200-line Jinja/Handlebars template requires zero manual escaping.

### 2.2 Interactive Merge-Tag Placeholders (Embedded Inline on Activation)

| Syntax | Inline Control Rendered Inside the Text | Behavior & Rules | Example |
| --- | --- | --- | --- |
| `{{Field Name}}` | **Inline Editable Text Tag** | Renders an auto-sizing tag pill inline in the sentence (placeholder label shown subtly until typed). Typing updates all tags sharing the same key simultaneously. | `Hi {{Client Name}},` |
| `{{Field Name=default value}}` | **Inline Editable Text Tag (Pre-Filled)** | Pre-fills the inline tag with `default value` so pressing `Enter` immediately uses it, or typing overwrites it in place. | `Target branch: {{Branch=main}}` |
| `{{multiline: Field Name}}` or `{{multiline: Field Name=default}}` | **Inline Expandable Multi-Line Block Tag** | Renders a clean inline multi-line paste/text block right where the text sits in the prompt (ideal for pasting an email, paragraph, diff, or error log into an **AI Task** or **Snippet**!). `Enter` inserts a newline inside the block; `⌘Enter` / `Ctrl+Enter` submits the card. | `Rewrite clearly:\n{{multiline: Text to Rewrite}}` |
| `{{select: Label \| Opt 1, *Opt 2, Opt 3}}` | **Inline Dropdown Tag (`Opt 2 ▾`)** | Renders the currently selected option as a sleek tag pill inline in the sentence (first option default unless prefixed with `*`). Clicking or pressing `Space`/`↓` while focused opens a menu anchored directly below the tag! | `in a {{select: Tone \| Direct, *Warm, Executive}} tone` |
| `{{toggle: Label \| Clause text}}` / `{{toggle+: Label \| Clause text}}` | **Inline Toggle Clause Tag** | `toggle` defaults **OFF**; `toggle+` defaults **ON**. Renders the actual `Clause text` inline as a clickable tag—active and clear when ON, dimmed with subtle strikethrough when OFF so the user sees right in the paragraph whether that sentence will be included or omitted! | `{{toggle+: Unit Tests \| Write unit tests covering failure cases.}}` |
| `{{optional: Field Name}}` | **Inline Optional Text Tag** | Explicitly permits empty submission with zero empty-field warning (omits cleanly as `""` when left blank). | `CC: {{optional: Reviewer}}` |

### 2.3 Automatic Live System Tokens (Zero Typing Required)
System tokens resolve automatically at activation time. If a card contains *only* automatic system tokens (and zero interactive placeholders), **no filler panel opens at all**—the card executes immediately in 1 click! When shown alongside interactive tags inside the Inline Merge-Tag Filler, system tokens appear inline as subtle read-only resolved tags:

| Syntax | Resolved Output | Long-Content & Fallback Behavior |
| --- | --- | --- |
| `{{clipboard}}` | Current plain-text contents of the OS clipboard at activation time. | Short single-line clipboard text (`≤ 80` chars, e.g., `ENG-482`) displays verbatim inline; multi-line or long clipboard text (`> 80` chars, e.g., a 60-line diff) renders as a compact **expandable inline chip** (`Clipboard · 60 lines ▾` — click to expand/inspect full text) so surrounding interactive tags stay cleanly visible on screen! Empty/non-text clipboard warns clearly if required. |
| `{{date}}` | Today's local date (`YYYY-MM-DD`, e.g., `2026-12-02`). | Local timezone. |
| `{{date:FORMAT}}` | Formatted local date (`YYYY`, `YY`, `MMMM`, `MMM`, `MM`, `M`, `DD`, `D`, `dddd`, `ddd`). | Example: `{{date:MMM D, YYYY}}` → `Dec 2, 2026`. |
| `{{date:+N days}}`, `{{date:-N days}}`, `{{date:+N business days}}`, `{{date:+N weeks}}` *(optional `\| FORMAT`)* | Relative local date offset (`business days` skips Saturday & Sunday). | Example: `{{date:+3 business days \| MMM D}}` → `Dec 7`. |
| `{{time}}` / `{{time:HH:mm}}` / `{{time:h:mm a}}` | Current local time (`24h` default or custom format). | Example: `{{time:h:mm a}}` → `6:15 PM`. |
| `{{datetime}}` | Local date and time (`2026-12-02 18:15`). | — |
| `{{active_app}}` | Display name of the external app active immediately before Summon opened (e.g., `Cursor`, `Figma`, `Mail`). | Requires zero extra OS permissions on macOS or Windows. |
| `{{active_window_title}}` | Frontmost external window title when obtainable by the OS. | Cleanly falls back to `{{active_app}}` or `""` inside the Mac App Store sandbox with an honest helper note in the editor. |
| `{{profile}}` / `{{card_title}}` | Active Summon Profile name / root Card title. | Always available. |
| `{{uuid}}` | Fresh lowercase UUID v4 per occurrence. | Useful for test payloads and request IDs. |

### 2.4 Nesting & Injection Safety
- **System tokens inside defaults:** An interactive tag default MAY use a system token, e.g., `{{Ticket={{clipboard}}}}` or `{{Target Date={{date:+7 days}}}}`—pre-filling the inline tag with the live value so pressing `Enter` accepts it immediately or typing overrides it!
- **Never re-parse user input or clipboard text:** Substituted values from `{{clipboard}}` or user typing are **NEVER** recursively scanned for `{{...}}` or `@` references (`{"x": "{{date}}"}` on the clipboard stays literal `{"x": "{{date}}"}`).

---

## 3. Inline Merge-Tag Filler UX (Single Unified Surface)

**Strict UX Invariant:** Summon MUST **NEVER** present a detached form stacked above a separate duplicate preview panel. Instead, clicking any card with interactive placeholders opens a single, serene **Inline Merge-Tag Filler** floating beside the card (or centered over the canvas):

1. **Top Header Bar:**
   - Card icon + canonical title,
   - **Preset Picker Dropdown** (`Preset: [Default ▾]` — shown automatically whenever saved Presets exist or via a subtle `+ Save Preset` button; see §4),
   - **`Remember last used`** quick toggle (see §4.2), and
   - Live resolved **Token / Character pill** (`~64 tok`).
2. **Main Body — Live Rendered Text With Embedded Tag Controls:**
   - Displays the **exact composed prose/command/URL** directly at comfortable reading line-height, with interactive tag pills (`Text`, `Multi-line`, `Select ▾`, `Toggle Clause`) and resolved auto-chips (`Date`, `Clipboard`) sitting **inline right where they belong in the sentence**.
   - **Live Multi-Occurrence Sync:** If `{{Language}}` appears 4 times across a composed prompt (including inside `@` child snippets!), all 4 inline `[Swift]` tags stay linked live—editing any one of the 4 updates the other 3 instantaneously in place!
   - **Long Composed Context Collapsing:** If a prompt embeds large static `@` blocks above or below the editable tags, static multi-paragraph runs without placeholders can optionally fold with a subtle `Show 28 unchanged lines ▾` toggle when total height exceeds the viewport—guaranteeing every interactive tag is immediately visible without hunting!
3. **Keyboard-First Navigation:**
   - Opening the Inline Merge-Tag Filler automatically focuses the **first interactive tag**.
   - `Tab` / `Shift+Tab` jumps cleanly from one interactive tag to the next across the text (skipping identical mirror occurrences that already share the same key unless clicked directly, so you never have to type `"Swift"` twice!).
   - Inside an inline `Select ▾` tag: `Space`, `↑`, `↓`, or typeahead picks an option; `Enter` confirms the option (and pressing `Enter` when the menu is closed submits the whole card).
   - Inside an inline `Toggle` tag: `Space` toggles included vs. excluded; `Enter` submits the card.
   - Inside a single-line `Text` tag: `↓` opens the last 5 local values for that tag; `Enter` submits the whole card (`⌥+Enter` / `Alt+Enter` copies without Auto-Paste on Snippets).
   - Inside a `multiline` block tag: `Enter` adds a line break; **`⌘Enter` (macOS) / `Ctrl+Enter` (Windows)** submits the card.
   - `Esc` closes an open dropdown menu first, then closes the Inline Merge-Tag Filler without executing anything.
4. **Empty Required Tag Handling:**
   - Pressing `Enter` while a required non-optional tag is still blank smoothly focuses and highlights that inline tag with a calm footer hint: `"Press Enter again to leave empty"` (pressing `Enter` a second time submits cleanly with `""`—never trapping the user).
5. **Contextual Primary Button (Bottom-Right Footer):**
   - **Snippet:** `Paste ↵` (when Auto-Paste is ON) or `Copy ↵`
   - **AI Task:** `Run Task ↵`
   - **Terminal:** `Run Command ↵`
   - **Browser / Launcher:** `Open ↵` / `Launch ↵`
   - **Macro:** `Run Macro ↵`

---

## 4. Saved Presets ("Named Versions") & "Last Used" Values

### 4.1 Named Presets (Solving the 20-Variable Card Problem)
A power user often has one master template or **AI Task** card containing 10–25 placeholders (environment, region, tone, audience, flags, branch, reviewer, etc.) where 90% of daily usage falls into **3 to 6 recurring combinations**:

- **Saving a Preset:** After setting inline tags to a useful combination (either inside the Inline Merge-Tag Filler or inside the Card Editor), clicking **`Preset ▾ → + Save current values as Preset…`** prompts for a short name (e.g., `"Startup Pitch"`, `"Enterprise Security"`, `"Staging Deploy"`, `"Quick Triage"`) and saves the complete map of `{ placeholderKey → value }` on that card.
- **1-Click Preset Switching:** Selecting a Preset from the **`Preset: [...] ▾`** dropdown in the Filler header **instantly populates all matching inline tags across the entire card** (and across all its `@` referenced child cards!). Any placeholder added to the card *after* a preset was created gracefully falls back to its inline default until updated.
- **Fine-Tuning After Selecting a Preset:** Picking `"Enterprise Security"` fills all 20 tags immediately—and the user can still click or `Tab` to a single tag (like `[Client Name]`) to customize just that one value before pressing `Enter`!
- **Default Preset Selection:** Any saved Preset (or **`Last Used Values`**) can be marked as the card's **Default** (`★ Default`), so opening the card pre-loads that exact version automatically every time!
- **Managing Presets:** Rename, Update with current values, Set/Clear Default, Reorder, or Delete directly from the Preset dropdown or Card Editor.

### 4.2 "Last Used" Recall (Per-Card & Per-Tag)
1. **Per-Card `"Remember last used"` Toggle:**
   - Available right in the Filler header and Card Editor (default **OFF** for one-off cards, **ON** whenever toggled by the user).
   - When **ON**, Summon automatically pre-fills every inline tag with the exact values submitted on the previous run of that card—ideal when running the same prompt, command, or AI Task repeatedly during a sprint!
2. **`"Last Used Values"` Entry in the Preset Dropdown:**
   - Even when `"Remember last used"` is OFF (or when a named Preset is set as Default), **`↺ Last Used Values`** is always selectable in 1 click inside the Preset menu whenever the card has been run at least once on this computer!
3. **Per-Tag Recent History (`↓`):**
   - Pressing `↓` inside an inline text tag shows a compact menu of the last **5 distinct values** entered for that specific tag on this computer.

---

## 5. Graph-Wide Discovery & Cross-Card Usage Rules

1. **Deduplication Across `@` Graphs & Macros:**
   - Summon walks reachable `@` child cards (skipping **unchecked** items on referenced [Checklist Cards](../cards/checklist-cards.md)!)—or all steps in a **Macro**—in left-to-right depth-first order.
   - Matching placeholder keys (case-insensitive, trimmed) merge into **one shared value** across the entire run. If one card defines `{{Tone}}` and another defines `{{select: Tone | Direct, Warm}}`, the richer control type (`select` / `toggle` / `multiline`) wins.
2. **Card-Specific Safety Modifiers:**
   - **Terminal commands:** Values containing shell control characters (`;`, `&&`, `|`, `` ` ``, `$()`) show a clear warning badge on that inline tag, and `{{shellquote: Arg}}` automatically quotes values safely for the card's active shell (`zsh`/`bash`/`PowerShell`/`cmd`).
   - **Browser & Launcher URLs:** `{{urlencode: Query}}` (and spaces inside URL query/path tags) URL-encode safely.

---

## 6. Editor Authoring UX

Inside the Shared Card Editor (for Snippets, AI Tasks, Terminals, Browsers, and Launchers):
- Typing `{{` opens a compact **Placeholder Autocomplete Menu** near the caret offering live-previewed system tokens (`{{date}} → 2026-12-02`, `{{clipboard}}`), interactive tag templates (`Text`, `Multi-line Input`, `Dropdown Select`, `Toggle Clause`), and keys already present in `@` child cards.
- Valid `{{...}}` placeholders render as clean, atomic syntax-tinted inline pills inside the editor (clicking a pill in the editor lets you edit its label, default value, or dropdown options cleanly without wrestling raw pipe syntax!).

---

## 7. Data Classification, Sync & Export

- **Portable Workspace Data (Synced & Exported in `.summon.json`):** Placeholder definitions in card templates, `"Disable placeholders"` flag, **Saved Named Presets** (`presets` list + `defaultPresetId`, with an optional checkbox in `"Sanitize for Sharing"` to strip saved Presets if they contain client-specific values!).
- **Strictly Machine-Local (Never Synced or Exported):** `"Last Used"` values and per-tag 5-item recent input history (protects private pasted text, client names, and local arguments).

---

## 8. Concrete Worked Examples & Edge Cases

- **Example 1 (20-Variable Master Card With 5 Saved Presets):**
  - A solutions engineer has an `"Environment & Demo Setup"` card with 18 placeholders (cloud region, tier, compliance flags, auth mode, sample dataset, etc.) and saves 5 Presets: `US FinTech`, `EU Healthcare (GDPR)`, `Startup Sandbox`, `Internal QA`, and `Minimal`.
  - Clicking the card opens the Inline Merge-Tag Filler → picks `EU Healthcare (GDPR)` from the top **Preset** dropdown (all 18 inline tags update in place in `< 16 ms`), edits just the `[Prospect Name]` tag inline, and hits `Enter`!
- **Example 2 (AI Task With Pasted Text Input):**
  - User creates an **AI Task** card `"Translate & Adapt Tone"` with prompt: `"Translate into {{select: Language | *Japanese, Spanish, German}} using a {{select: Register | Casual, *Polite Business, Formal}} register:\n\n{{multiline: Source Text}}"`
  - Clicking the card opens the Inline Merge-Tag Filler showing that exact sentence with `[Japanese ▾]`, `[Polite Business ▾]`, and an inline multi-line box right below. User pastes text into `[Source Text]`, presses `⌘Enter` (`Ctrl+Enter` on Windows) → the AI Task starts running immediately!
- **Example 3 (Long Clipboard Diff Doesn't Push Tags Off Screen):**
  - Developer copies a 180-line git diff and clicks a Snippet `"PR Review"` containing `{{Focus}}` at the top and `{{clipboard}}` at the bottom. Inside the Inline Filler, `{{clipboard}}` renders neatly as `[Clipboard · 180 lines ▾]` (expandable on click), keeping the entire sentence and `[Focus]` tag crisp and compact—while pressing `Enter` copies all 180 lines verbatim!

---

## 9. Open Questions & Needs-Design Items

| ID | Topic | Status | Recommended Default / Notes |
| --- | --- | --- | --- |
| `OQ-COMP-01` | Existing `{{placeholder}}` cards & saved Presets after Pro → Basic downgrade | Open | Non-destructive downgrade: existing cards and their already-saved Presets continue resolving cleanly; authoring *new* placeholders or saving *new* Presets badges calmly as Pro. |
| `OQ-COMP-02` | Maximum distinct interactive placeholders & saved Presets per card | Open | Soft cap at `50` distinct interactive keys per run and `25` saved Presets per card so inline rendering stays instantaneous. |

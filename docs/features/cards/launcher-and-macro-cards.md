# Feature Spec: Launcher Cards & Composable Macro Cards

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows; interactive desktop sign-off tracked in [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** **All Tiers (Included in Summon Free)** *(within Free's `1` workspace / `15` active card capacity; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Dynamic Placeholders, Inline Merge-Tag Filler & Presets](../composition/dynamic-variables-and-tokens.md), [AI Task Cards](../ai/ai-task-cards.md), [Terminal Cards](./terminal-cards.md), [Browser Cards](./browser-cards.md), [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md), [JSON Import & Export](../storage/json-import-export.md)

## Maintained records

- Technical Design: [Wave 3: Workbench Cards, Spatial Zones & Billing Design](../../projects/workbench-cards-and-wave3-design.md)
- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP04`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) *(`OQ-CARD-05`–`06` resolved)*

---

## 1. Purpose & Motivation

Hardware macro pads cost \$150–\$250, stay stuck on one desk, and separate actions from your prompts, terminals, and AI agents. Adding **Launcher Cards** and **Macro Cards** turns any Summon profile into a **zero-hardware, theme-matched software action deck**—100% compliant with Mac App Store sandbox rules on macOS and fully native on Windows:

- **Launcher Card (`cardType = launcher`):** A single tactile button on your board (created via **`+ New` → Launcher**) that opens a parameterized URL/deep link, runs a macOS **Apple Shortcut**, opens an app/file/folder, or triggers a built-in workspace action.
- **Macro Card (`cardType = macro`):** A card you create yourself (via **`+ New` → Macro**) and name whatever you want (e.g., `"Start Morning Work"` or `"Prep for Zoom Call"`) that automatically runs an **ordered list of your existing cards** one after another when clicked!

---

## 2. Launcher Cards (`cardType = launcher`)

### 2.1 Supported Launcher Kinds & Platform Matrix

| Launcher Kind | What Clicking the Card Does | macOS App Store | macOS Direct | Windows Direct |
| --- | --- | --- | --- | --- |
| **1. URL / App Deep Link (`url`)** | Resolves any `{{placeholders}}` / `{{clipboard}}` (opening the Inline Merge-Tag Filler if interactive tags exist, or firing immediately if none!) and opens the URL or app deep link (`https://`, `mailto:`, `vscode://`, `cursor://`, `obsidian://`, `figma://`, `slack://`, `linear://`, `raycast://`, `notion://`, `shortcuts://`) via the OS default handler. | **Full** | **Full** | **Full** |
| **2. Apple Shortcut (`apple_shortcut`)** | Runs a named macOS Shortcut from Apple's Shortcuts app, optionally passing resolved text input (supporting `{{clipboard}}`, `{{placeholders}}`, or a referenced `@Card`). 100% App-Sandbox safe. | **Full** | **Full** | **Cross-OS Graceful Fallback** (preserves config intact; shows `"Apple Shortcut (macOS only)"` notice with optional Windows-local launcher override!) |
| **3. Open App, File or Folder (`open_target`)** | Launches a chosen application or opens a local folder/document in Finder, File Explorer, or its default app. | **User-Chosen Safe Launch** | **Full** | **Full** |
| **4. Built-In Workspace Preset (`system_preset`)** | Zero-setup helpers: `Switch to Profile…` (acts as a visual portal button to another board!), `Unpin All Pinned Cards`, `Clear Clipboard`, `Copy Current Date/Time`. | **Full** | **Full** | **Full** |

### 2.2 Safety, Confirmation & Dismissal Behavior
- **Optional `"Confirm before launching"` Toggle (Per Card):** Default **OFF** for fast 1-click buttons; toggle **ON** for consequential actions (e.g., `"Open Production Console"` or `"Start Live Stream"`), prompting a compact `Enter` / `Esc` confirmation popover.
- **Post-Launch Overlay Behavior:** `Dismiss Summon after launching` *(Default ON for URL / App / Shortcut launchers)* vs. `Keep Summon open` *(Default ON for Profile Portal / utility presets)*.
- **Feedback:** Brief `✓ Launched` pill on success, or an explicit inline error banner if no OS handler exists for the scheme or the named Apple Shortcut is missing.

---

## 3. Composable Macro Cards (`cardType = macro`)

### 3.1 How Users Create & Run a Macro (Zero Typed Commands)
1. **Creation:** Click **`+ New` → Macro** and give the card a plain-English title (e.g., `"Start Dev Environment"`, `"Morning Briefing"`, `"Prep for Client Call"`).
2. **Building Steps in the Card Editor:** Click **`+ Add Step`** to pick existing cards from the **same profile** (searchable dropdown picker) or add built-in flow steps (`Wait / Delay`, `Pin / Unpin Card`, `Switch Profile`), dragging steps to reorder them anytime. All steps are saved directly inside that Macro card.
3. **Invocation:** Summon the overlay (`⌃Space` / `Ctrl+Space`) and **click the Macro card on your board** (or trigger it from the Master List or `⌘K` / `Ctrl+K` Quick-Jump).

### 3.2 Supported Step Types Inside a Macro

| Step Type | What It Does When Reached | Completion & Concurrency Options |
| --- | --- | --- |
| **Run Launcher Card (`@LauncherCard`)** | Fires the target Launcher card (URL, Apple Shortcut, Open App/Folder, etc.). | Advances once OS handoff succeeds. |
| **Run AI Task Card (`@AITaskCard`)** | Triggers the target [AI Task](../ai/ai-task-cards.md) card! | Configurable per step: **`Wait for completion`** *(default when a later step references `@ThisAITask`!)* vs. **`Start in background & continue`** *(lets one Macro kick off 3 parallel background `AI Task` cards in one click!)*. |
| **Run Terminal Card (`@TerminalCard`)** | Runs `cd <dir> && <cmd>` on the target Terminal card (`Skip safely if already running` [default ON] vs. `Restart & run`). | Fires command and advances immediately while keeping long-lived servers alive! *(Skipped with an honest notice on Mac App Store edition.)* |
| **Open / Minimize / Close Browser (`@BrowserCard`)** | Expands the Browser card to its Home URL, minimizes it, or closes it. | Instant on state change. |
| **Open AI Quick Chat (`@AIQuickChatCard`)** | Expands the target [AI Quick Chat](../ai/ai-quick-chat-cards.md) floating terminal window. | Instant *(Direct/Windows)*. |
| **Copy / Auto-Paste Snippet (`@SnippetCard`)** | Resolves and copies (or auto-pastes if it is the final step and Auto-Paste is ON) the Snippet card. | Advances once clipboard write succeeds. |
| **Reset Checklist (`@ChecklistCard`)** | Resets the target Checklist card to its default checked states. | Instant. |
| **Control Timer (`@TimerCard`)** *(Post-MVP)* | Starts, pauses, or resets the target Focus Timer card *(when `timer` ships post-MVP)*. | Instant. |
| **Pin / Unpin Any Card (`@AnyCard`)** | Pins the target card independently onto the desktop (e.g., pinning talking points + a timer when starting a meeting!), or unpins it. | Instant. |
| **Wait / Delay (`delay`)** | Pauses `0.5 s` to `30 s` (e.g., wait `2 s` for a dev server Terminal step to listen before opening a `localhost` Browser step). | Cancellable via **Stop** / `Esc`. |
| **Switch Profile (`profile_switch`)** | Switches Summon to another Profile as the final step. | Instant. |
| **Native Integration operation** *(proposed)* | Run one named operation declared by a same-Profile card, such as **Refresh**, **Prepare draft** or an explicitly approved **Submit**. | Wait for the acknowledgement defined for that operation. An OS handoff confirms only that the OS accepted the request to open the destination. A dependent step waits for its required result. [Inputs, approval and uncertain outcomes](../integrations/composition-and-actions.md#inputs-macros-and-compound-actions) |
| **Nested Macro (`@OtherMacroCard`)** | Runs another Macro in the same profile (strictly cycle-checked: `Macro A → Macro B → Macro A` is disallowed!). | Executes nested steps inline. |

### 3.3 Unified Up-Front Input Prompting, Live Progress & Error Policy
- **One Single Input Panel Across All Steps:** Before Step 1 starts, Summon collects and deduplicates every interactive `{{placeholder}}` across all steps in the Macro. If any exist, Summon opens **one** [Inline Merge-Tag Filler](../composition/dynamic-variables-and-tokens.md#3-inline-merge-tag-filler-ux-single-unified-surface) up front and feeds those answers into every step!
- **Live Running Glow & Step Progress Pill:** While executing, the Macro card's top-left badge (`square.stack.3d.up` / `layers`) pulses with the user's **Running Glow Color** and displays a live progress pill (`✓ Step 1: API Server` → `● Step 2: Wait 2s…` → `○ Step 3: Localhost`) with a 1-click **`Stop`** button. Clicking a running Macro card focuses its progress pill rather than launching a duplicate parallel run.
- **Error Policy (Per Macro):** `Stop on first error` *(Default)* vs. `Continue on error` (summarizing any skipped/failed step clearly at completion).
- **Reference Safety:** Every card referenced by a Macro displays that Macro in its **"Used by"** backlinks and is protected by Summon's **Reference-Safe Deletion Guard**.

---

## 4. Data Classification, Sync & Export

- **Portable Workspace Data:** Launcher kind, URL/Shortcut/preset templates, saved Presets, Macro step list, error policy, and post-run dismiss preferences.
- **Portable With Per-Device Override:** Local `open_target` paths (`~/` normalized) and Windows local overrides for macOS Apple Shortcut Launcher cards.
- **Sanitize for Sharing:** Clears local file/app paths and optional localhost/private URLs.

---

## 5. Concrete Worked Examples & Edge Cases

- **Example 1 (1-Click `"Morning Triage"` Agent Macro):**
  - User creates a Macro card `"Morning Triage"` with 3 steps: (1) Start `@CheckUnreadEmails` (`AI Task`, background), (2) Start `@SummarizeOvernightPRs` (`AI Task`, background), (3) Pin `@TodaysTop3` (`Checklist`). One click kicks off both subscription agents in the background and floats today's checklist on the desktop!
- **Example 2 (Developer `"Start Full Stack"` Macro):**
  - Steps: (1) Run `@BackendServer` (`Terminal`), (2) Wait `2 s`, (3) Open `@LocalhostWeb` (`Browser`), (4) Open `@RepoQuickChat` (`AI Quick Chat`). If `@BackendServer` is already running from earlier, Step 1 safely leaves it untouched and jumps straight to the preview and chat!
- **Example 3 (`"Start Client Call"` Macro):**
  - Steps: (1) Run Launcher `"Focus: Meetings"` (Apple Shortcut), (2) Run Launcher `"Client Zoom Room"` (`url`), (3) Pin `"Call Agenda"` (`Scratchpad`, locked).

---

## 6. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-CARD-05` | Maximum expanded step count (`25`) per Macro execution | **Resolved** | Static preflight enforces `≤ 25` flattened steps + cycle detection before Step 1 starts ([Wave 3 Design §6.2](../../projects/workbench-cards-and-wave3-design.md#62-macropayload--macroexecutionengine-oq-card-05-resolved)). |
| `OQ-CARD-06` | Sandboxed Apple Shortcuts invocation & text-input passing on macOS 14–26 | **Resolved** | `SummonDirect` runs `/usr/bin/shortcuts run` over `stdin` silently in background; sandboxed `Summon` uses `shortcuts://run-shortcut?name=...&input=text&text=...` via `NSWorkspace` ([Wave 3 Design §6.1](../../projects/workbench-cards-and-wave3-design.md#61-launcherpayload--execution-oq-card-06-resolved)). |

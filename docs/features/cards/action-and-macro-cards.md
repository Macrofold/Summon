# Feature Spec: Action Launcher Cards & Composable Macro Stacks

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Target Specification *(Proposed — not yet implemented; see [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** **Pro** *(with non-destructive downgrade guarantees; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Dynamic Variables & Live System Tokens](../composition/dynamic-variables-and-tokens.md), [Terminal Cards](./terminal-cards.md), [Browser Cards](./browser-cards.md), [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md), [JSON Import & Export](../storage/json-import-export.md)

## Maintained records

- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP04`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) (`OQ-CARD-*`)

---

## 1. Purpose & Motivation

Hardware macro pads (like Elgato Stream Deck) cost \$150–\$250, stay anchored to one desk, and offer rigid icon grids. Summon already lives one hotkey away over every application on laptops and desktops alike. Adding **Action Launcher Cards** and **Composable Macro Stacks** turns any Summon profile into a **zero-hardware, theme-matched software Stream Deck**—100% compliant with Mac App Store sandbox rules on macOS and fully native on Windows:

- **Action Launcher Card (`action`):** A single tactile spatial button that opens a parameterized URL/deep link, runs an **Apple Shortcut** (macOS), or launches an application / script / URI (Windows).
- **Macro Stack Card (`macro`):** A composable multi-step workflow built by chaining references to existing cards on the board (`@StartBackendTerminal` → `@OpenLocalhostBrowser` → `@PinChecklist` → `@RunFocusShortcut`)—reusing the exact same visual mental model as `@` Snippet composition!

---

## 2. Action Launcher Cards (`cardType = action`)

### 2.1 Supported Action Kinds & Platform Matrix

| Action Kind | Behavior | macOS App Store | macOS Direct | Windows Direct |
| --- | --- | --- | --- | --- |
| **1. URL / App Deep Link (`url`)** | Evaluates any `{{variables}}` / `{{clipboard}}` tokens and opens the resulting URL or custom URI scheme (`https://`, `mailto:`, `vscode://`, `cursor://`, `obsidian://`, `figma://`, `slack://`, `linear://`, `raycast://`, `notion://`, `shortcuts://`) via the host OS default handler. | **Full** | **Full** | **Full** |
| **2. Apple Shortcut (`apple_shortcut`)** | Runs a named macOS Shortcut from Apple's Shortcuts app, optionally passing resolved text input (supporting `{{clipboard}}`, `{{variables}}`, or a referenced `@Card`!). 100% App-Sandbox safe via Apple's official Shortcuts launch interface. | **Full** | **Full** | **Cross-OS Graceful Fallback** (preserves config intact; shows `"Apple Shortcut (macOS only)"` notice with optional Windows-local command/URI override!) |
| **3. Open App or File/Folder (`open_target`)** | Launches a chosen application or opens a specific local folder/document in Finder / File Explorer / default app. | **User-Chosen Safe Launch** (via standard user-selected target / URL launch; no arbitrary hidden process spawning) | **Full** | **Full** |
| **4. Quick System Action (`system_preset`)** | Curated built-in safe helpers requiring zero external setup: `Open Summon Profile…` (jump straight to another Profile as a visual portal tile!), `Unpin All Pinned Cards`, `Clear Clipboard`, `Copy Current Date/Time`. | **Full** | **Full** | **Full** |

### 2.2 Safety, Confirmation & Dismissal Behavior
- **URL Scheme Safety Guard:**
  - Blocks empty or malformed URLs with a clear inline error banner (`"Invalid URL — check Action settings"`).
  - Never executes arbitrary local binaries through a disguised URL card on macOS App Store.
- **Optional "Confirm Before Running" Toggle (Per Card):**
  - Default **OFF** for routine launchers (instant 1-click flow).
  - Users can toggle **ON** for consequential actions (e.g., `"Flush Staging Cache"`, `"Email All Clients"`, `"Start Live Stream"`), displaying a compact 1-keystroke confirmation popover (`Enter` to run, `Esc` to cancel) before firing.
- **Post-Action Overlay Behavior (Configurable Per Card):**
  - `Dismiss Summon after running` *(Default ON for URL / Open App / Shortcut launchers)* — fades out cleanly (`125 ms`) so the launched app or browser takes focus naturally.
  - `Keep Summon open` *(Default ON for Profile Portal / utility presets, optional for any Action)* — useful when clicking several launch buttons in sequence.
- **Visual Feedback on Trigger:**
  - Brief accent checkmark pulse (`✓ Launched`) on the card tile on success, or an explicit inline error banner if the OS reports no handler for the URI scheme or the named Apple Shortcut does not exist.

---

## 3. Composable Macro Stack Cards (`cardType = macro`)

### 3.1 Building a Macro Stack
A Macro Stack (`cardType = macro`) is an **ordered sequence of steps** authored inside the Shared Card Editor. Each step either references an existing card in the **same profile** (via Summon's standard `@` search picker!) or adds a lightweight built-in flow step:

| Step Type | What It Does When Executed | Wait / Completion Semantics |
| --- | --- | --- |
| **Run Action Card (`@ActionCard`)** | Triggers the target Action card (URL, Apple Shortcut, Open Target, etc.). | Completes once OS handoff succeeds. |
| **Run Terminal Card (`@TerminalCard`)** | Starts/runs the target Terminal card's configured `cd <dir> && <cmd>` (respects idle-only guard by default; optional per-step toggle `"Skip if already running"` [default ON] vs. `"Restart & run"`). | Fires command and advances immediately (or waits for optional delay), leaving long-running servers running! *(Skipped cleanly with an honest notice on Mac App Store edition.)* |
| **Open / Minimize / Close Browser Card (`@BrowserCard`)** | Expands the Browser card to its Home URL (or minimizes/closes it). | Completes on state transition. |
| **Copy / Auto-Paste Snippet (`@SnippetCard`)** | Resolves and copies (or auto-pastes if this is the final step and Auto-Paste is enabled) the Snippet card. | Completes once clipboard write succeeds. |
| **Checklist Action (`@ChecklistCard`)** | Resets the checklist to its defaults (e.g., resetting a pre-flight checklist at the start of a routine!). | Instant. |
| **Timer Action (`@TimerCard`)** | Starts, pauses, or resets the target Focus Timer card (e.g., starting a 25-minute sprint automatically!). | Instant. |
| **Pin / Unpin Any Card (`@AnyCard`)** | Tears off and pins the target card onto the desktop (e.g., pinning `@CallTalkingPoints` + `@MeetingTimer` during `@StartMeeting`!), or unpins it. | Instant. |
| **Run AI Transform (`@AITransformCard`)** | Executes the target AI Transform card and waits for its response before moving to the next step (enabling multi-step AI chains!). | Awaits completion or cancellation (`Esc` / Stop button). |
| **Switch Profile (`profile_switch`)** | Switches Summon to another named Profile as the final step. | Instant. |
| **Wait / Delay (`delay`)** | Pauses `0.5 s` to `30 s` between steps (e.g., wait 2 seconds for `@DevServerTerminal` to boot before expanding `@LocalhostBrowser`!). | Cancellable via Stop / `Esc`. |
| **Nested Macro Stack (`@OtherMacroCard`)** | Invokes another Macro Stack in the same profile (strictly cycle-checked: `Macro A → Macro B → Macro A` is disallowed!). | Executes nested steps inline. |

### 3.2 Unified Variable Prompting (Zero Repeated Popups)
- Before Step 1 begins, Summon scans **all steps** in the Macro Stack (including nested Macros and referenced Snippets/Terminals/Actions/Browsers) and deduplicates every interactive `{{variable}}` across the entire stack.
- If any interactive variables exist, Summon shows **one single Fill-In Popover** up front, then feeds the entered values seamlessly into every step!

### 3.3 Live Execution Feedback, Running Glow & Error Policy
- **Running State:** While a Macro Stack is executing (e.g., across delays or AI steps), its top-left Macro badge pulses with the user's configured **Running Glow Color** and clicking the card again does **not** launch a duplicate parallel run (instead focuses the live progress pill with a **Stop** button).
- **Compact Step Progress Pill:** Appears neatly on/above the card showing step-by-step live status (`✓ Step 1: Start API` → `● Step 2: Wait 2s…` → `○ Step 3: Open Localhost`) with a 1-click **Cancel** button.
- **Error Handling Policy (Per Macro Card):**
  - `Stop on first error` *(Default — safest)*: Halts remaining steps immediately and shows exactly which step failed and why.
  - `Continue on error`: Logs the failed step in the summary pill (`"4 of 5 steps completed — 1 skipped/failed"`) and runs remaining steps.
- **Post-Macro Overlay Dismissal:** Configurable per Macro (`Dismiss after completion` vs. `Keep Summon open`; defaults to `Keep Summon open` if any step opens a Browser card or focuses a Terminal, and `Dismiss` if the final step is Copy/Auto-Paste or launching an external app).
- **Reference Safety:** Every card targeted by a Macro step displays that Macro in its **"Used by"** backlinks and is protected by Summon's **Reference-Safe Deletion Guard**!

---

## 4. Data Classification, Sync & Export

- **Portable Workspace Data:** Action kind, URL/deep-link template, Apple Shortcut name & input template, Macro step sequence & error/dismissal settings.
- **Portable With Per-Device Override:** Local file/app targets (`open_target`, normalized to `~/` when under Home) and cross-OS fallback overrides (e.g., an Apple Shortcut Action card on macOS can hold a Windows-local launcher override on a user's Windows PC without clobbering the macOS Shortcut name!).
- **Sanitize for Sharing (`.summon.json`):** Optional sanitize checkbox clears local app/file paths and private/localhost action URLs while preserving public template URLs and Macro structure.

---

## 5. Concrete Worked Examples & Edge Cases

- **Example 1 (Developer `@StartProject` Macro Stack):**
  - Steps: (1) Run `@ApiTerminal` (`npm run dev`), (2) Run `@WebTerminal` (`vite`), (3) Delay `2 s`, (4) Expand `@LocalhostBrowser` (`http://localhost:5173`), (5) Pin `@SprintChecklist`.
  - One click boots the full stack, waits cleanly, opens the preview, and floats the sprint checklist. Clicking it again later while both terminals are already running skips already-running terminals safely and opens the preview immediately!
- **Example 2 (Mac App Store Knowledge Worker `@GoIntoMeeting` Macro Stack):**
  - 100% App Store sandbox safe! Steps: (1) Run Apple Shortcut `"Toggle Focus: Meetings"`, (2) Open Action `@ZoomRoomURL`, (3) Pin Reference card `@CallTalkingPoints` at 80% opacity, (4) Start Timer card `@CallStopwatch`.
- **Example 3 (1-Click Contextual Deep Link With `{{clipboard}}`):**
  - Action card `"Search GitHub Issues"`: URL `https://github.com/Macrofold/Summon/issues?q={{urlencode:{{clipboard}}}}`. Highlight an error string in Xcode → `⌘C` → `⌃Space` → click card → default browser opens straight to matching GitHub issues.
- **Example 4 (Cross-OS Macro Imported to Mac App Store Edition):**
  - A Macro Stack containing a Terminal step is run on the Mac App Store edition. The Terminal step reports `"Skipped: Terminal execution requires Summon Direct"` clearly in the progress pill while non-terminal steps (Browser, Action, Pin) can continue if `Continue on error` is set (or halt cleanly if `Stop on first error` is set).

---

## 6. Open Questions & Needs-Design Items

| ID | Topic | Status | Recommended Default / Notes |
| --- | --- | --- | --- |
| `OQ-CARD-05` | Maximum step count and nesting depth for Macro Stacks | Open | Cap at `25` total expanded steps per Macro execution (plus hard cycle prevention) so accidental massive chains cannot overwhelm the OS. |
| `OQ-CARD-06` | Sandboxed Apple Shortcuts invocation & text-input passing on macOS 14–26 | Needs technical design | Verify exact App-Sandbox-compliant Shortcut launching (zero private APIs, zero extra entitlements) and smooth text-input/return behavior during technical design. |

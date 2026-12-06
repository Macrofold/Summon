# Feature Spec: AI Quick Chat Cards (`ai_chat` — Instant Self-Contained Agent Sessions)

- **Applies To:** macOS (App Store & Direct — unified clean chat UI via BYOK/Ollama/Apple Intelligence on App Store + CLI coding agents on Direct), Windows Direct Edition
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows; live multi-CLI & interactive desktop sign-off tracked in [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Last Updated:** `2026-12-06`
- **Tier:** **All Tiers (Included in Summon Free)** *(within Free's `1` workspace / `15` active card capacity; local CLI coding agents require Direct editions; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [AI Models & Agent Settings](./ai-models-and-agent-settings.md), [AI Task Cards](./ai-task-cards.md), [Terminal Cards](../cards/terminal-cards.md), [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md), [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md)
- **Related Research:** [Community Workflow Research §2.3 (Quick-Entry Floating Agent Sessions)](../../research/desktop-agent-and-hud-workflows.md#23-finding-3--structured-clean-output-first-raw-terminal-always-one-click-away)

## Maintained records

- Technical Design: [Wave 2: Unified AI & Subscription Agents Design](../../projects/ai-agents-and-wave2-design.md)
- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP07`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) *(all `OQ-AI-*` resolved)*

---

## 1. Purpose & Motivation

While **AI Task** cards run predefined repeatable prompts, users also constantly want to **summon an interactive agent (`Claude Code`, `Codex`, etc.) in 1 second to ask an ad-hoc question**—*"Why is port 5432 in use?"*, *"How does auth middleware work in this repo?"*, *"Help me brainstorm this schema"*—without leaving their current full-screen app, hunting for a terminal tab, manually `cd`-ing, and typing `claude --model ...`.

**AI Quick Chat Cards (`cardType = ai_chat`)** act like a reusable 1-click portal: click the card on your Summon board, and a **sizable, 8-edge-resizable floating chat window** opens immediately with your chosen provider/model (unified native chat UI with Markdown rendering, attachments, slash commands, `@files`, dictation, provider brand logo, and Developer Mode Raw Log on macOS; interactive CLI terminal window with provider brand logo on Windows)!

---

## 2. Card Configuration Properties

Each `AI Quick Chat` card configures:
1. **Agent & Model (`agentProvider` / `modelId`):** Chosen from the unified CLI Agent list in [Settings → AI & Agents](./ai-models-and-agent-settings.md) (e.g., `Claude Code · Default`, `Claude Code · Opus`, `Codex · Default`, `Gemini CLI`).
2. **Working Folder (`workingDirectory`):**
   - Defaults to the user's **Home folder (`~`)** for general quick questions, or points to a specific **Project / Repo Folder** (`~/` normalized with optional per-device local override) for repo-aware quick pairing!
3. **Optional Git Worktree Isolation (`worktreeMode`):**
   - `Off` *(Default — fast instant launch directly in Working Folder)*, or
   - `Isolated Git Worktree` *(creates a clean disposable worktree off a chosen base branch + optional `.env` copy whenever a fresh session starts, so ad-hoc experiments never touch your main checkout!)*.
4. **Optional Initial Kickoff Prompt (`initialPrompt`):** Optional opening context or slash command passed when a brand-new session boots (leave blank for a clean blank agent prompt ready for typing).
5. **Desktop Notifications (`notifyOnIdlePrompt`):** Optional toggle (default **ON**) that sends a desktop notification if the session finishes a long turn or pauses waiting for approval while the window is minimized or Summon is hidden!

---

## 3. Three-State Floating Window Lifecycle

`AI Quick Chat` follows the exact same intuitive 3-state spatial window model as [Browser Cards](../cards/browser-cards.md#2-three-state-lifecycle):

| State | Canvas Appearance | Agent Session Alive? | Top-Left Badge State | Clicking the Card Does… |
| --- | --- | --- | --- | --- |
| **1. Closed (Idle)** | Compact header-only canvas card (`bubble.left.and.terminal` / `message-square-code` icon) | **No** | Idle | Boots a fresh interactive agent session inside the remembered floating window size & focuses input immediately! |
| **2. Expanded (Active)** | Sizable, movable, 8-edge-resizable floating agent terminal window (`default 780 × 560` pt, `min 460 × 340` pt) | **Yes** | Pulsing glow while working; Amber if waiting for approval | User is already typing directly into the interactive agent terminal. |
| **3. Minimized (Running in Background)** | Compact header-only canvas card | **Yes** (preserves exact live agent TUI, conversation context, and scrollback!) | **Pulsing** (or **Amber** if waiting for input!) | Re-expands instantaneously (`< 50 ms`) to the remembered window size with the live session intact! |

### Window Chrome & Controls (Top Bar of Expanded Quick Chat Window)
- **Left Controls:**
  - **End & Clean Up (`×`):** Ends the agent process cleanly (and prompts the dirty-worktree safety check if an isolated worktree has uncommitted/unmerged edits before removing the worktree!) and collapses back to the idle header card.
  - **Minimize (`–`):** Collapses back to the compact canvas card while keeping the live agent session running in the background.
- **Center Identity Strip (Draggable Header):**
  - Card Title + **Agent/Model Pill** (`Claude Code · Sonnet` — clickable when starting a **New Session** to switch models on the fly!) + subtle **Folder / Worktree Badge** (`~/Projects/summon` or `⎇ summon/chat-1804`).
- **Right Controls:**
  - **`↻ New Session`:** Terminates the current chat (checking dirty worktree safety if applicable) and immediately starts a fresh blank agent session right inside the open window!
  - **`📌 Pin Window` ([Tear-Off Pinning](../workspace/tear-off-pinning-and-hold-to-peek.md)):** Detaches this Quick Chat window so it stays floating on your desktop alongside your IDE or browser **even after you dismiss the main Summon overlay**!
  - **`✎` Edit Card Settings:** Opens the Shared Card Editor to adjust folder, default model, or card appearance.

---

## 4. Keyboard & Terminal Ergonomics

Because `AI Quick Chat` starts through Summon's high-contrast, TrueColor interactive terminal engine ([Terminal Cards §5.3–§5.4](../cards/terminal-cards.md#53-full-keyboard-passthrough)):
- **Immediate Focus:** Expanding the card places keyboard focus straight inside the agent's input prompt so you can start typing your question immediately with zero extra clicks.
- **Full Agent TUI Shortcut Passthrough:** Every native CLI agent shortcut works cleanly without Summon intercepting it:
  - `Esc` (and double-`Esc` rewind/interrupt inside Claude Code/Codex), `Shift+Tab` (permission mode cycling), `Ctrl+C`, `Ctrl+R`, `@` file mentions inside the CLI, arrow keys, multiline `Shift+Enter` / `⌥+Enter`, and bracketed paste (`⌘V` / `Ctrl+Shift+V`).
- **Dismissing Without Killing Your Chat:** Clicking the **`–` Minimize** button or clicking empty Summon backdrop outside the window hides/minimizes cleanly while keeping your live agent session running in the background!

---

## 5. Data Classification, Sync & Export

- **Portable Workspace Data (Synced & Exported):** Card title, description, non-secret `agentProvider` & `modelId`, canonical `~/` normalized `workingDirectory`, `worktreeMode`, `initialPrompt`, notification preference, and remembered `quickChatExpandedFrame` (`x, y, width, height`).
- **Strictly Machine-Local (Never Synced or Exported):** Live running PTY process, scrollback/session state, per-device folder/WSL overrides, and active temporary Git worktree directory.

---

## 6. Concrete Worked Examples & Edge Cases

- **Example 1 (2-Second General Question From Anywhere):** User keeps an `"Ask Claude Code"` `AI Quick Chat` card in the top-left of their board (Folder = `~`, Model = `Claude Code · Sonnet`). While reading an article in Safari, they press `⌃Space`, click `"Ask Claude Code"`, type *"Check what process is listening on port 3000 and explain why"*, get the answer in the floating `780 × 560` terminal, and click **`×`** when done.
- **Example 2 (Pinned Side-by-Side Repo Pairing):** Developer clicks their `"Summon Repo Chat"` `AI Quick Chat` card, clicks **`📌 Pin Window`** in its top bar, and presses `⌃Space` to hide the rest of the Summon canvas. The self-contained Claude Code / Codex window stays floating neatly on the right side of their monitor while they edit code on the left—and clicking **`×`** later cleans up the session in one click.
- **Example 3 (Minimized Session Alerts When Waiting on Permission):** Developer asks a complex refactoring question in `"Ask Codex"`, clicks **`–` Minimize**, and goes back to Slack. When Codex pauses asking to run tests, the card badge turns **Amber** and sends a desktop notification; clicking it re-expands the exact live terminal ready to press `y`!

---

## 7. Open Questions & Needs-Design Items

| ID | Topic | Status | Recommended Default / Notes |
| --- | --- | --- | --- |
| `OQ-AI-06` | Clean native chat UI vs. raw terminal for `AI Quick Chat` | Resolved | macOS unifies `ai_chat` and `ai_task` into the clean native `AITaskResultWindowView` (supporting CLI harnesses, BYOK API keys, Ollama, and Apple Intelligence, with Developer Mode Raw Log); Windows hosts the interactive PTY `AIQuickChatWindow` with provider brand badges. |

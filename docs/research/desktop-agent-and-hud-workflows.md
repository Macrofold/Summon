# Research: High-Engagement Community Workflows for Desktop Agents, Floating HUDs & Spatial Utilities

- **Status:** Reference Research (Informs Target Feature Specifications in [`docs/features/`](../features/README.md))
- **Sources Analyzed:** High-engagement threads and posts across **Hacker News**, **Reddit** (`r/ClaudeAI`, `r/ClaudeCode`, `r/macapps`, `r/raycastapp`), and **X (`x.com`)** (2025–2026)
- **Related Specs:** [AI & Agent Suite](../features/ai/README.md), [Dynamic Variables & Live System Tokens](../features/composition/dynamic-variables-and-tokens.md), [Scratchpad & Reference Cards](../features/cards/scratchpad-and-reference-cards.md), [File Board Cards](../features/cards/file-board-cards.md), [Launcher & Macro Cards](../features/cards/launcher-and-macro-cards.md), [Tear-Off Pinning & Hold-to-Peek](../features/workspace/tear-off-pinning-and-hold-to-peek.md), [Context Switching, Zones & Quick-Jump](../features/workspace/context-switching-zones-and-quick-jump.md)

---

## 1. Purpose & Selection Criteria

To ground Summon's expanded specifications in **real daily-driver habits rather than contrived workflows**, this document synthesizes recurring, high-engagement patterns across Hacker News front-page threads, heavily upvoted `r/ClaudeAI` and `r/macapps` discussions, and high-engagement developer workflow posts on X. Low-engagement one-off posts were filtered out in favor of recurring community pain points, workarounds that hundreds of users independently built scripts for, and proven daily behaviors.

---

## 2. CLI Coding Agents & Subscription Harnesses (`HN`, `r/ClaudeAI`, `X`)

### 2.1 Finding 1 — The "Silent Permission / Input Stall" Is the #1 Background Agent Complaint
- **Observed Behavior:** Across heavily commented Hacker News and `r/ClaudeAI` threads on running **Claude Code** and **Codex** asynchronously, the single most common frustration is starting a task, switching back to an editor or browser, and discovering 15–30 minutes later that the agent paused 10 seconds into the run waiting for a shell/file permission prompt or a clarifying question. Developers routinely share custom notification hooks, `tmux` silence monitors, terminal-bell scripts, and menu-bar watchers just to solve this gap.
- **Design Impact in Summon ([AI Task Cards](../features/ai/ai-task-cards.md)):**
  1. **Distinct `"Needs Input / Approval"` State:** Agent cards MUST visually and behaviorally separate `Running` (pulsing progress glow) from **`Needs Input / Approval`** (distinct amber badge + optional immediate desktop notification) and `Completed` (unread result indicator + optional completion notification).
  2. **Per-Card Permission / Autonomy Policy:** Configuring an `AI Task` card explicitly includes choosing an execution permission level (from interactive approval to auto-edit or trusted autonomous execution inside an isolated worktree) so routine one-click tasks don't stall immediately on predictable prompts.

### 2.2 Finding 2 — Parallel Git Worktree Isolation & Two Common Worktree Traps
- **Observed Behavior:** High-engagement HN, `r/ClaudeAI`, and X posts converge strongly on **Git worktrees** as the standard way to run multiple agent tasks on the same repository without branch-switching friction or clobbering uncommitted editor work. However, two recurring pain points surface repeatedly:
  1. **Missing untracked `.env` files in fresh worktrees:** Because `git worktree` only checks out tracked files, local `.env` / `.env.local` files are missing in the new worktree, causing builds and tests to fail immediately unless copied over (whilst avoiding committing secrets!).
  2. **Accidental loss of uncommitted or unmerged agent edits during cleanup:** Users cleaning up temporary worktrees accidentally delete uncommitted changes or unmerged branches when no dirty-state guard exists.
- **Design Impact in Summon ([AI Task Cards](../features/ai/ai-task-cards.md) & [AI Quick Chat Cards](../features/ai/ai-quick-chat-cards.md)):**
  1. Optional **"Copy untracked `.env*` files from base repo"** toggle on worktree-enabled cards (copying locally on disk without ever staging or syncing secrets).
  2. **Mandatory Dirty/Unmerged Worktree Guard on Clean Up:** Clicking **Clean Up** inspects the worktree first; if uncommitted changes or unmerged commits exist, Summon prompts explicitly (`Discard & Delete Worktree`, `Keep Branch & Remove Worktree Folder`, or `Cancel`) instead of silently destroying work.

### 2.3 Finding 3 — Structured Clean Output First, Raw Terminal Always One Click Away
- **Observed Behavior:** Developers running repeatable agent prompts (PR triage, release notes, bug investigation, inbox/issue checks) dislike staring at noisy raw TUI repaint scrollback for finished results, yet strongly distrust "black-box" wrappers that hide what commands ran when something goes sideways. Meanwhile, for quick ad-hoc questions, users love an instant hotkey-summoned floating terminal session (comparable to double-option quick-entry overlays, but backed by their full local CLI agent subscription and repo access).
- **Design Impact in Summon ([AI Task Cards](../features/ai/ai-task-cards.md) & [AI Quick Chat Cards](../features/ai/ai-quick-chat-cards.md)):**
  1. **`AI Task`** cards present a **clean formatted Markdown answer** on inspect, with collapsible **Thinking & Tool Activity** steps, inline **Continue Chat** session resumption, AND a 1-click **Raw Terminal** toggle.
  2. **`AI Quick Chat`** cards provide a dedicated 1-click resizable floating terminal session for ad-hoc interactive pairing without pre-writing a task template.

### 2.4 Finding 4 — Why Developers Don't Manually Drag Code Files Into Prompts Anymore
- **Observed Behavior:** Earlier web-chat workflows required manually copying and pasting multiple source files into a browser prompt box. With modern CLI coding harnesses (`Claude Code`, `Codex`) that natively read, grep, and edit repository files directly inside a project folder or worktree, developers simply point the agent at the project folder and describe the goal.
- **Design Impact in Summon ([File Board Cards](../features/cards/file-board-cards.md)):**
  - Removed manual "code-file copy-paste context packing" from **File Board** so File Board focuses purely on real cross-app visual/document file staging, while code tasks run naturally through repo-aware **AI Task** and **AI Quick Chat** cards.

---

## 3. Floating Scratchpads, Inline Merge Tags & File Staging (`r/macapps`, `HN`, `X`)

### 3.1 Finding 5 — One Fast Rich-Markdown Scratchpad Beats Split "Note vs. Cheat Sheet" Types
- **Observed Behavior:** In high-upvote `r/macapps` discussions around floating note utilities (such as Raycast Floating Notes, Scratchpad, Tot, and Itsypad), users consistently want **one** immediate floating note surface that supports both **live rich-text formatting** (bold, italics, bullet/numbered lists, headings, code blocks, links) and clean Markdown underneath—used interchangeably for mid-call brain dumps, daily checklists, and pinned reference notes.
- **Design Impact in Summon ([Scratchpad & Reference Cards](../features/cards/scratchpad-and-reference-cards.md)):**
  - Upgraded **Scratchpad** into a full rich-Markdown editor (with formatting toolbar buttons + Markdown shortcuts) and added a 1-click **Read-Only Lock (`🔒`)** toggle for accident-proof cheat sheets, keeping **Reference** strictly for visual **Color Swatch Palettes** and **Zoomable Images**.

### 3.2 Finding 6 — Cross-Space Multi-File & Screenshot Staging (`r/macapps` Dropover / Yoink Patterns)
- **Observed Behavior:** The highest-praised daily use case for floating file shelves on `r/macapps` is **bridging full-screen Spaces and cluttered windows**: collecting a batch of screenshots, PDFs, images, or web links from 2–3 different apps onto one floating shelf, switching to Mail, Slack, Keynote, or Figma, and dragging the entire batch out at once—without fighting macOS Space transitions mid-drag.
- **Design Impact in Summon ([File Board Cards](../features/cards/file-board-cards.md)):**
  - **File Board** prioritizes multi-item drag-in, direct `⌘V` / `Ctrl+V` screenshot & file pasting, visual thumbnail grids, and a 1-click **`Drag All`** batch handle that fades the Summon overlay smoothly once an outward drag leaves the card.

### 3.3 Finding 7 — Inline "Mad Libs" Tag Pills & Preset Switching Over Detached Forms
- **Observed Behavior:** Across modern power-user tools (Linear templates, Craft/Coda interactive docs, Raycast Snippets), users strongly prefer editing placeholder tags **inline inside the actual sentence** so surrounding context and grammar stay visible—and power users with complex templates want saved **Named Presets** plus **Last Used** recall rather than re-filling 10–20 fields on repeat runs.
- **Design Impact in Summon ([Dynamic Variables & Live System Tokens](../features/composition/dynamic-variables-and-tokens.md)):**
  - Replaced detached form-above-preview popovers with a single **Inline Merge-Tag Filler** containing embedded text/dropdown/toggle pills, a top **Preset Switcher** dropdown, and per-card **Remember Last Used** support.

### 3.4 Finding 8 — Hold-to-Peek Threshold Ergonomics on Shared Hotkeys
- **Observed Behavior:** In push-to-talk and hold-to-peek desktop utilities discussed on HN and `r/macapps`, hold thresholds around `250–300 ms` on a dual-purpose toggle shortcut cause frequent accidental dismissals during unhurried two-modifier taps, whereas **`500–600 ms` (`0.55 s`)** cleanly separates intentional taps from hold-to-peek glances.
- **Design Impact in Summon ([Tear-Off Pinning & Hold-to-Peek](../features/workspace/tear-off-pinning-and-hold-to-peek.md)):**
  - Defaulted press-and-hold Peek on `Ctrl+Space` to **`550 ms` (`0.55 s`)** (user-adjustable in Settings) with an immediate visual `"Peeking — release to close"` indicator at the threshold.

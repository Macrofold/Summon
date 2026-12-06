# Feature Spec: AI Task Cards (`ai_task` — One-Click Agent Workflows & Generalized Input Transforms)

- **Applies To:** macOS (App Store & Direct), Windows (Direct) *(CLI Agent harnesses & Git worktrees require macOS Direct or Windows Direct; API Key, Local Model, and On-Device Apple Intelligence tasks work across all editions including Mac App Store)*
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows; live multi-CLI & interactive desktop sign-off tracked in [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Last Updated:** `2026-12-06`
- **Tier:** **All Tiers (Included in Summon Free)** *(within Free's `1` workspace / `15` active card capacity; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [AI Models & Agent Settings](./ai-models-and-agent-settings.md), [AI Quick Chat Cards](./ai-quick-chat-cards.md), [Dynamic Placeholders, Inline Merge-Tag Filler & Presets](../composition/dynamic-variables-and-tokens.md), [Composable Card Outputs & Token Metrics](../composition/composable-outputs-and-token-metrics.md), [Launcher & Macro Cards](../cards/launcher-and-macro-cards.md), [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md)
- **Related Research:** [Community Workflow Research §2.1–§2.3 (Permission Stalls, Worktree Isolation & Structured Output)](../../research/desktop-agent-and-hud-workflows.md#2-cli-coding-agents--subscription-harnesses-hn-rclaudeai-x)

## Maintained records

- Technical Design: [Wave 2: Unified AI & Subscription Agents Design](../../projects/ai-agents-and-wave2-design.md)
- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP07`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) *(all `OQ-AI-*` resolved)*

---

## 1. Purpose & Motivation

Users constantly repeat high-value AI and agent tasks that shouldn't require manually opening a terminal, `cd`-ing into a repo, creating a Git worktree, re-typing a prompt, and babysitting a spinner—or opening a browser chat tab just to rewrite a paragraph:
- *"Check my unread emails and summarize anything urgent"*
- *"Audit uncommitted changes on this repo for security & concurrency bugs"*
- *"Spin up a fresh worktree off `main` and fix Jira ticket `{{Ticket}}`"*
- *"Rewrite `{{multiline: Draft Text}}` in a `{{select: Tone | Direct, Warm, Executive}}` tone"*

**AI Task Cards (`cardType = ai_task`)** unify **background/autonomous CLI agent runs** and **input-driven text transforms** into one coherent, generalized card primitive:
1. Pick **any** configured agent or model from [Settings → AI & Agents](./ai-models-and-agent-settings.md) (Claude Code subscription, Codex subscription, API key, Ollama, or Apple Intelligence).
2. Write your prompt using `@` card references and `{{...}}` inline merge-tag inputs.
3. Click the card (or trigger it inside a **Macro**): provide inputs if prompted (or run immediately in 1 click if none!), let it run quietly in the background with a clear spinning/status indicator and optional **desktop notifications**, then click the card to read the **cleaned-up, UI-fied result**, expand thinking/tool steps, **continue the chat**, or **clean up the session & Git worktree** in one click!

---

## 2. Card Configuration Properties

Inside the Shared Card Editor for an `AI Task` card:

### 2.1 Core Prompt & Model Setup (All Providers)
1. **Model / Agent Picker:** Unified dropdown from [Settings → AI & Agents](./ai-models-and-agent-settings.md#42-unified-model--agent-picker-contract-everywhere-in-summon) (e.g., `Claude Code · Opus`, `Codex · Default`, `Apple Intelligence`, `Ollama · qwen2.5-coder`, `Claude Sonnet (API)`).
2. **Task Prompt (`promptSegments`):**
   - Full composable editor supporting `@` references (`Snippet`, `Checklist`, `Scratchpad`, `Terminal` recent output, upstream `AI Task` output) AND `{{...}}` **inline merge-tag inputs** (`{{Text}}`, `{{multiline: Pasted Input}}`, `{{select: ...}}`, `{{toggle: ...}}`, `{{clipboard}}`, `{{date}}`), plus **Saved Presets** and **Remember Last Used**!
3. **Optional System / Role Instructions:** Collapsible instructions applied on every run.
4. **Completion & Notification Options:**
   - **Desktop Notifications (`notifyMode`):**
     - `Off` *(default for fast `< 3 s` text rewrites)*,
     - **`When Finished or Needs Input`** *(default whenever a CLI Agent is selected!)*, or
     - `Only When Needs Input / Approval`.
   - **Post-Run Delivery (`deliveryMode`):**
     - **`Save & Show in Card` *(Default)*:** Captures and UI-fies the result inside the card so you can inspect it whenever ready (without interrupting your current app!).
     - **`Open Result Window Immediately`:** Keeps/opens the clean Result & Chat window live while streaming.
     - **`Auto-Copy / Auto-Paste Final Answer`:** Ideal for fast clipboard rewrites (*"Fix Grammar"*, *"Translate"*): copies (and auto-pastes if enabled, provided the user hasn't switched apps mid-run!) as soon as the run completes.

### 2.2 Workspace, Branch & Git Worktree Settings (Shown When a CLI Agent Is Selected)
> **Community Workflow Grounding ([Research §2.1 & §2.2](../../research/desktop-agent-and-hud-workflows.md#21-finding-1--the-silent-permission--input-stall-is-the-1-background-agent-complaint)):** Directly addresses the top two community pain points from Hacker News, `r/ClaudeAI`, and X: parallel branch collisions/`.env` setup and silent background permission stalls.

When the selected provider is a **Subscription CLI Agent** (`Claude Code`, `Codex`, etc.):
1. **Project Folder (`workingDirectory`):**
   - Folder picker + path input (`~/` normalized for cross-machine portability, with optional per-device local override—identical to [Terminal Cards](../cards/terminal-cards.md#2-configuration-properties)). Defaults to the user's Home directory for general desktop/MCP tasks (like *"Check unread emails"*).
2. **Git Isolation Mode (`worktreeMode` — enabled automatically when Project Folder is a Git repository):**
   - **`Run in Project Folder Directly` *(Default for read-only inspections)*:** Runs in the folder's current branch/checkout without creating extra folders.
   - **`Create Isolated Git Worktree Per Run` *(Recommended for code-editing agents)*:**
     - **Starting / Base Branch (`baseBranch`):** `Current Checked-Out Branch`, `main` / `master` *(default)*, `origin/main`, or any custom branch name (supports `{{Branch}}` placeholder!).
     - **Branch Naming Pattern:** Clean auto-generated branch (e.g., `summon/<card-slug>-<short-timestamp>` or custom `feat/{{Ticket}}`) inside a dedicated managed worktree directory alongside/under Summon's worktrees folder so the user's primary IDE checkout is **never** touched or dirtied!
     - **Copy Untracked `.env*` Files Toggle** *(default ON when `.env*` exists in Project Folder)*: Copies local untracked `.env` / `.env.local` files into the new worktree locally on disk (never staged in Git!) so local dev builds and tests work immediately inside the isolated worktree.
     - **Optional Worktree Setup Command:** Optional one-line bootstrap command run once after worktree creation before the agent starts (e.g., `pnpm install --prefer-offline`).
3. **Agent Permission / Autonomy Mode (`permissionMode`):**
   - **`Interactive (Ask Before Edits / Commands)`:** Safe interactive mode; alerts the user immediately if approval is needed.
   - **`Auto-Edit Files (Ask for Shell Commands)`** *(Default for worktree runs)*.
   - **`Autonomous in Isolated Worktree / Trusted Tools`:** Allows the configured CLI agent to run non-destructively end-to-end without stalling on routine prompts—essential for background one-click tasks like *"Summarize unread emails"* or *"Fix failing unit tests in an isolated worktree"*.

---

## 3. Clicking the Card: Input Panel → Background Run → Result & Chat

### 3.1 Triggering a Run (When Card Is Idle or Ready for a Re-Run)
1. **If the prompt contains interactive `{{...}}` placeholders** (for example, `{{multiline: Text to Rewrite}}`, `{{Ticket ID}}`, or `{{select: Depth}}`):
   - Clicking the card opens Summon's **[Inline Merge-Tag Filler](../composition/dynamic-variables-and-tokens.md#3-inline-merge-tag-filler-ux-single-unified-surface)** right beside the card—displaying the rendered prompt with embedded tag pills, **Preset** dropdown, and **Last Used** values pre-populated.
   - User types/pastes inputs (or keeps the defaults) and clicks **`Run Task ↵`** (`⌘Enter` / `Ctrl+Enter` when inside a multi-line input).
2. **If the prompt has NO interactive placeholders** (e.g., `"Check my unread emails and summarize urgent ones"`, or uses automatic `{{clipboard}}` / `@` cards directly):
   - Clicking the card **starts the task immediately in 1 click**!
   - In `Save & Show in Card` background mode, you don't even have to stay in Summon—press `Esc` (or enable `"Hide Summon after starting"`) and keep working while the agent runs in the background!

### 3.2 Four Unmistakable Live Card States (Canvas & Master List)

| State | Visual Appearance on Canvas Card | Clicking the Card Does… | Optional Desktop Notification |
| --- | --- | --- | --- |
| **1. Idle (Fresh)** | Clean header-only card with top-left Sparkle/Agent badge (`sparkles`). | Starts task (or opens Inline Input Filler if inputs exist). | — |
| **2. Running** | Top-left badge **spins/pulses with the configured Running Glow Color** + subtle live status subtitle (`"Running…"` / `"Editing files…"`). | Opens the live **Task Result & Chat Window** showing live streaming progress (never accidentally spawns a duplicate second run!). | — |
| **3. Needs Input / Approval** | Top-left badge shifts to a **distinct steady/pulsing Amber Alert badge** + `"Needs approval"` / `"Waiting for reply"` pill! | Opens the **Task Result & Chat Window** focused directly on the pending approval prompt or question so the user can click **Approve / Deny** or type an answer in 2 seconds! | **Immediate OS notification:** `"‘<Card Title>’ needs your input"` (clicking opens Summon straight to that card!). |
| **4. Finished (or Failed)** | Crisp **accent unread dot / `✓ Ready` pill** on the card (or subtle red `Failed` pill on error), plus optional brief 1-line preview on hover. | Opens the **Task Result & Chat Window** displaying the cleaned-up result! *(A `↻ Run Again` button in the window or card hover lets you kick off a fresh run anytime.)* | **OS notification:** `"‘<Card Title>’ finished"` with 1-line summary preview (clicking opens the result!). |

---

## 4. Unified Native AI Chat & Task Result UI, Approvals & Cleanup

Clicking an `AI Task` or `AI Quick Chat` card opens Summon's unified, movable, 8-edge-resizable **Native AI Chat & Task Window** (`default 720 × 560` pt for tasks / `760 × 580` pt for chats, remembered per card, and **Tear-Off Pinnable** via `📌`!):

### 4.1 Clean UI-fied Output (Zero Raw Log Noise by Default)
- **Structured Conversation Timeline:** Renders clean, theme-matched GitHub-Flavored Markdown (`MarkdownUI` on macOS) with copyable code blocks, tables, blockquotes, clickable links, inline images, and file chips.
- **Collapsible Thinking & Tool Activity (`▾ Thought for 6s · Used 4 tools`):** Intermediate reasoning traces and tool calls stay neatly collapsed or grouped above the clean final answer; any unclosed tool spinners reconcile automatically on turn completion, error, or Stop.
- **Developer Mode–Gated `Raw Log` Toggle:** Raw JSON/CLI logs stay hidden by default for a clean everyday experience. Anyone can toggle **Developer Mode** in **Settings → General** to reveal the `Clean UI | Raw Log` toggle and raw approval request payloads.
- **Bottom FIFO Pending Approval Dock:** Tool-permission approval prompts (`control_request`) dock directly **above the chat input box** (never at the top of the window). Simultaneous parallel tool calls (such as multiple `WebSearch` requests) queue in strict **FIFO** order with a `"1 of N queued"` badge plus **Deny**, **Approve**, and **Approve All (N)** actions so earlier requests are never overwritten or stalled.

### 4.2 Native Composer, Provider Controls, Slash Commands, `@files` & Dictation
- **Full-Window Drag & Drop + Paperclip Attachments:** Drop files or screenshots anywhere on the window (or click the paperclip) to attach them to the next message.
- **Live Provider Controls Bar:** Switch **Agent / Model** (`Claude Code`, `OpenAI Codex`, `Gemini CLI`, `Grok CLI`, `Ollama`, `Apple Intelligence`, and BYOK API keys including `xAI Grok`), **Permission Mode** (`Ask`, `Auto-Edit`, `Auto`, `Plan`, `Bypass`), **Reasoning Effort** (`Auto`, `Low`, `Med`, `High`, `Max`), and **Working Folder** directly inside the window.
- **`/` Slash Commands & `@` Project Files:** Typing `/` discovers project-local and user-global commands/skills (`.claude/commands`, `.claude/skills`, `.agents/skills`, `.codex/skills`, `~/.grok/commands`), live session commands, and built-in commands (`/clear`, `/cost`, `/compact`, `/review`, `/plan`). Typing `@` fuzzy-searches workspace files off-main-actor.
- **Header Context, Brand Logos & Voice Input:** Header displays the **AI provider brand logo** (Claude, OpenAI/Codex, Gemini, Grok, OpenCode, Ollama, OpenRouter, Apple) alongside the provider/model name, the live **Git branch / worktree pill**, and **Context Window usage meter** (tokens + percentage). A strictly user-initiated **Mic button** supports on-device Apple Speech dictation into the composer on macOS (declared via `NSMicrophoneUsageDescription` + `NSSpeechRecognitionUsageDescription`).
- Sending a follow-up message **resumes the exact same live agent/model conversation** inside the same folder or isolated Git worktree.

### 4.3 Worktree Inspection & One-Click Clean Up / Reset
- When an `AI Task` created an isolated Git worktree, the window header displays a subtle **Worktree Pill** (`⎇ summon/fix-418 · 3 files changed`) with 1-click actions:
  - **`Open in Editor / Finder / Terminal`** (inspect or test the worktree directly in Cursor, VS Code, Xcode, Finder/Explorer, or Terminal).
- **Clicking `Clean Up` (Trash/Broom button in header or card menu):**
  1. Terminates any still-running background agent process cleanly.
  2. **If an isolated Git worktree was created:**
     - **Clean worktree (zero uncommitted edits AND zero unmerged commits):** Automatically removes the temporary worktree directory, prunes the temporary branch, and resets the card cleanly back to `Idle`!
     - **Dirty or unmerged worktree (Safety Guard):** Prompts clearly before deleting anything:
       > `"Worktree ‘summon/fix-418’ has 3 modified files / 1 unmerged commit."`
       > - **`Keep Branch & Remove Worktree Folder`** *(commits/preserves branch if committed; disabled if uncommitted changes exist until chosen)*
       > - **`Discard Changes & Delete Worktree`** *(destructive)*
       > - **`Cancel`**
  3. Resets the card back to its clean `Idle` state ready for the next 1-click run!

---

## 5. Triggering Inside a Macro & Composable `@` Chaining

- **Inside a `Macro` Card:** Any `AI Task` can be added as a step in a [Macro](../cards/launcher-and-macro-cards.md#3-composable-macro-cards-cardtype--macro) (`Wait for completion` [default when downstream steps reference `@ThisAITask`] vs. `Start in background & continue`—so a `"Morning Kickoff"` Macro can kick off 3 background `AI Task` cards in parallel worktrees with a single click!).
- **Referenced via `@AITaskCard`:** Emits the card's latest clean Markdown final answer into any downstream Snippet or `AI Task`.

---

## 6. Data Classification, Sync & Export

- **Portable Workspace Data (Synced & Exported):** Title, description, non-secret provider/model ID, composable prompt segments (`@` refs + `{{...}}` placeholders + saved **Presets**), system instructions, notification/delivery preferences, canonical `~/` normalized `workingDirectory`, `baseBranch`, `worktreeMode`, `.env` copy toggle, and `permissionMode`. *(Under `"Sanitize for Sharing"`, local `workingDirectory` paths and user Presets can be stripped cleanly.)*
- **Strictly Machine-Local (Never Synced or Exported):** Active/recent run conversation history, thinking/tool logs, raw terminal scrollback, active Git worktree filesystem path, `"Last Used"` input values, and OS notification state.

---

## 7. Concrete Worked Examples & Edge Cases

- **Example 1 (1-Click Background Inbox / Triage Workflow):**
  - User creates an `AI Task` card titled **"Check Unread Emails"** using their `Claude Code` subscription (connected to their Gmail tool/CLI), Prompt = `"Check my unread emails from the last 24 hours. Group urgent items requiring a reply at the top with 1-sentence summaries."`, Notifications = `When Finished or Needs Input`.
  - User presses `⌃Space`, clicks **"Check Unread Emails"**, and presses `Esc` to keep working. Card spins quietly in the background; 18 seconds later a macOS notification chimes: `"‘Check Unread Emails’ finished"`. Clicking the notification opens the clean formatted summary card—where the user types `"Draft a short reply to #1 saying Tuesday at 2 PM works"` right in the follow-up bar!
- **Example 2 (Parallel Isolated Worktree Bug Fix With Input Tag):**
  - Developer creates an `AI Task` card **"Fix Linear Bug in Worktree"**: Agent = `Codex`, Folder = `~/Projects/webapp`, Isolation = `Create Isolated Git Worktree` off `main` (copy `.env` = ON), Prompt = `"Investigate and fix {{Ticket ID={{clipboard}}}}: {{multiline: Extra Context}}. Run unit tests before finishing."`
  - Developer copies `ENG-512`, clicks the card, sees `[ENG-512]` pre-filled inline in the Merge-Tag Filler, adds one line of context, and hits `⌘Enter`. Codex spins up an isolated worktree without touching the developer's active branch in Cursor! When finished, the developer reviews the summary, merges/pushes the branch, and clicks **`Clean Up`** to delete the temporary worktree in 1 click.
- **Example 3 (Fast Input-Driven Text Transform — Mac App Store Safe):**
  - Writer on the Mac App Store creates an `AI Task` card **"Polish Paragraph"** using `Apple Intelligence` (or their Anthropic API key), Delivery = `Auto-Copy / Auto-Paste`, Prompt = `"Tighten this text in a {{select: Style | *Clear & Natural, Concise Executive, Friendly}} style. Return only the revised text:\n\n{{multiline: Draft={{clipboard}}}}"`.
  - Clicking the card opens the Inline Merge-Tag Filler pre-filled with their clipboard text; pressing `⌘Enter` rewrites and copies/pastes it in ~1 second!
- **Example 4 (Agent Pauses Waiting for Permission):**
  - A background `AI Task` tries to run a network command under `Auto-Edit Files (Ask for Shell)`. Within 0.5 seconds of pausing, Summon switches the card's badge to **Amber (`Needs approval`)** and fires a desktop notification so the user never wastes 20 minutes thinking it's still working.

---

## 8. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-AI-03` | Structured stream parsing vs. PTY fallback across CLI agent versions (`Claude Code`, `Codex`, custom CLIs) | **Resolved** | Bidirectional NDJSON (`claude --input-format stream-json --output-format stream-json` with `control_request`/`control_response` & `--resume`) and JSONL (`codex exec --json` + `resume`), plus `CustomPTYAdapter` fallback ([Wave 2 Design §4](../../projects/ai-agents-and-wave2-design.md#4-verified-cli-harness-stream-adapters-oq-ai-03-resolved)). |
| `OQ-AI-04` | Default disk location for Summon-managed temporary Git worktrees | **Resolved** | Managed inside Summon's local app support `worktrees/` directory with a global **Active Worktrees** cleanup list in `Settings → AI & Agents` ([Wave 2 Design §5](../../projects/ai-agents-and-wave2-design.md#5-isolated-git-worktree-lifecycle-gitworktreemanager--oq-ai-04-resolved)). |
| `OQ-AI-05` | Aborting `Auto-Paste` if the user switched applications while an `AI Task` was running | **Resolved** | Record originating external PID / HWND at task start; strictly abort synthetic paste and copy to clipboard with a non-activating toast if the foreground window changed ([Wave 2 Design §6](../../projects/ai-agents-and-wave2-design.md#6-notifications-auto-paste-guard-oq-ai-05--ai-quick-chat-oq-ai-06)). |

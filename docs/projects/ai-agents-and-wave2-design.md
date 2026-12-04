# Technical Design: Wave 2 Unified AI & Subscription Agents (`Settings → AI & Agents`, `AI Task`, `AI Quick Chat` & Token Metrics)

| Status | Current progress | Last updated |
| --- | --- | --- |
| In progress | Wave 2 (`EXP09`, `EXP07`) implementation and automated tests are complete across macOS (App Store + Direct) and Windows (`TokenEstimator`, `@Terminal`/`@AITask` outputs, `AIAgentRegistry`, `GitWorktreeManager`, NDJSON/JSONL/SSE stream adapters, `AITaskResultWindow`, `AIQuickChatWindow`); live multi-CLI and interactive desktop visual checks remain open. | 2026-12-04 00:56 EST |

## Maintained records

- **MVP Rollout Sequence:** [MVP Rollout & Launch Plan (`docs/roadmap/mvp.md`)](../roadmap/mvp.md) *(Wave 2)*
- **Implementation & TODOs:** [Open-Source & Expansion Tracker](../maintainers/open-source-and-v2-expansion.md) (`EXP07`, `EXP09`)
- **Companion Wave Designs:** [Wave 1: Shared Schema & Flow Multipliers](composable-foundation-and-wave1-design.md) · [Wave 3: Workbench Cards, Zones & Billing](workbench-cards-and-wave3-design.md)
- **Canonical Feature Specs:** [AI Suite Index](../features/ai/README.md) · [AI Models & Agent Settings](../features/ai/ai-models-and-agent-settings.md) · [AI Task Cards](../features/ai/ai-task-cards.md) · [AI Quick Chat Cards](../features/ai/ai-quick-chat-cards.md) · [Composable Card Outputs & Token Metrics](../features/composition/composable-outputs-and-token-metrics.md)
- **Supporting Research:** [Community Workflow Research §2](../research/desktop-agent-and-hud-workflows.md#2-cli-coding-agents--subscription-harnesses-hn-rclaudeai-x)

---

## 1. Architectural Overview & Dual-Edition Guardrails

Wave 2 delivers Summon's flagship AI Developer experience without middleman API markups or fragile terminal screen-scraping:

1. **Compile-Time Dual-Edition Isolation (`#if DIRECT_DISTRIBUTION`):**
   - Spawning local CLI processes (`claude`, `codex`, `gemini`, `git worktree`) and interactive PTY windows (`AI Quick Chat`) is compiled **strictly inside `#if DIRECT_DISTRIBUTION`** on macOS (`SummonDirect`) and on Windows Direct (`windows/`).
   - Inside the sandboxed `Summon` target (kept green for `./scripts/verify_app_store_ready.sh`), CLI Agent providers and `AI Quick Chat` creation are cleanly omitted at compile time while `AI Task` cards run seamlessly via **BYOK HTTPS APIs**, **localhost Ollama/LM Studio**, and **On-Device Apple Intelligence (`FoundationModels`)**.
2. **Structured JSONL Event Streams First, Raw Terminal Always Available (`OQ-AI-03` Resolved):**
   - Both **Claude Code** and **OpenAI Codex CLI** natively support machine-readable NDJSON/JSONL streaming and session-ID resumption! Using their structured stream protocols gives Summon **instant, zero-regex detection of `Needs Input / Approval`**, crisp collapsible *Thinking & Tool Activity* blocks, clean Markdown final answers, and multi-turn `Continue Chat`—while keeping a 1-click **Raw Terminal / Log** toggle and a generic PTY fallback adapter for arbitrary custom CLIs.
3. **Zero Secret Leakage Into SQLite or Sync:**
   - Cards store only non-secret strings (`providerId: "agent:claude-code"`, `modelId: "claude-sonnet-4-5"`). BYOK API keys live exclusively in macOS Keychain (`KeychainSessionStore` pattern) and Windows DPAPI (`electron.safeStorage`), and CLI subscription tokens remain managed natively by each CLI tool on disk/Keychain.

---

## 2. Canonical Card Payloads & Module Layout (`Summon/` & `windows/`)

### 2.1 Exact `type_payload_json` Schemas (`AITaskPayload` & `AIChatPayload`)
Shared 1:1 across `Summon/Models/Models.swift`, `windows/src/shared/types.ts`, `.summon.json`, and Cloud Sync:

```typescript
export interface AITaskPayload {
  providerId: string;               // e.g. "agent:claude-code" | "agent:codex" | "ollama:local" | "byok:anthropic" | "apple:foundation"
  modelId: string;                  // e.g. "default" | "opus" | "claude-sonnet-4-5" | "qwen2.5-coder"
  promptSegments: ContentSegment[]; // Supports @ references + {{...}} placeholders
  systemInstructions: string;       // Optional collapsible role instructions (default "")
  rememberLastUsedInputs: boolean;  // Default false
  notifyMode: 'off' | 'finished_or_input' | 'input_only';
  deliveryMode: 'save_in_card' | 'open_window_live' | 'auto_copy_paste';
  workingDirectory: string;         // ~/ normalized (default "~")
  worktreeMode: 'direct' | 'isolated_worktree';
  baseBranch: string;               // e.g. "main" | "current" | "origin/main" | "{{Branch}}"
  branchPattern: string;            // Default "summon/{slug}-{ts}"
  copyUntrackedEnv: boolean;        // Default true
  setupCommand: string;             // Optional post-worktree bootstrap command (default "")
  permissionMode: 'interactive' | 'auto_edit' | 'autonomous_in_worktree';
  expandedFrame: StoredRect | null; // Default 680 x 540
}

export interface AIChatPayload {
  providerId: string;               // e.g. "agent:claude-code" | "agent:codex" | "agent:gemini"
  modelId: string;                  // Default "default"
  workingDirectory: string;         // ~/ normalized (default "~")
  worktreeMode: 'off' | 'isolated_worktree';
  baseBranch: string;               // Default "main"
  copyUntrackedEnv: boolean;        // Default true
  initialPrompt: string;            // Optional kickoff prompt/slash command (default "")
  notifyOnIdlePrompt: boolean;      // Default true
  expandedFrame: StoredRect | null; // Default 780 x 560
}
```

### 2.2 Source File Layout
```text
Summon/
├── Engine/AI/
│   ├── AIAgentRegistry.swift           # Off-main-actor CLI discovery, BYOK Keychain, Ollama probe, FoundationModels check
│   ├── AgentHarnessAdapter.swift       # Protocol + ClaudeCodeStreamAdapter, CodexStreamAdapter, CustomPTYAdapter (#if DIRECT_DISTRIBUTION)
│   ├── DirectLLMStreamClient.swift     # URLSession.bytes SSE client (Anthropic, OpenAI, Gemini, Ollama) + Apple FoundationModels
│   ├── GitWorktreeManager.swift        # Isolated worktrees (~/.summon/worktrees/), .env* copy, dirty check & pruning (#if DIRECT_DISTRIBUTION)
│   ├── AITaskSessionManager.swift      # @MainActor live state per AI Task card, OS notifications, follow-up turns & cleanup
│   ├── AIQuickChatManager.swift        # Reuses TerminalSession inside movable/8-edge-resizable floating Quick Chat panel (#if DIRECT_DISTRIBUTION)
│   └── TokenEstimator.swift            # Zero-dependency < 1 ms BPE-calibrated heuristic token/word/char counter
└── Views/AI/
    ├── AISettingsTabView.swift         # Settings -> AI & Agents unified setup & "Manage Active Worktrees" list
    ├── AITaskResultWindowView.swift    # Movable/resizable UI-fied Markdown timeline, collapsible tool trace, Approval bar, Reply input & Raw toggle
    └── AIQuickChatWindowView.swift     # Self-contained resizable floating CLI agent terminal window (Minimize, Pin, New Session, Clean Up)

windows/src/
├── main/ai/
│   ├── aiAgentRegistry.ts              # Native Windows + WSL distro CLI probe, safeStorage BYOK keys, Ollama probe
│   ├── agentHarnessAdapters.ts         # ChildProcess JSONL adapters (Claude Code, Codex) + node-pty fallback (native & wsl.exe -d <distro>)
│   ├── directLlmClient.ts              # Node fetch SSE streaming client (Anthropic, OpenAI, Gemini, Ollama/LM Studio)
│   ├── gitWorktreeManager.ts           # %LOCALAPPDATA%\Summon\worktrees\ lifecycle, .env* copy & dirty-worktree guard
│   └── aiTaskManager.ts                # Per-card task state machine, Electron Notification dispatch & IPC delta streaming
├── shared/
│   └── tokenEstimator.ts               # Exact mirror of TokenEstimator.swift
└── renderer/overlay/ai/
    ├── AITaskResultWindow.tsx
    └── AIQuickChatWindow.tsx
```

---

## 3. Central `AIAgentRegistry` & Provider Discovery (`OQ-AI-01` & `OQ-AI-02` Resolved)

### 3.1 Login-Shell `PATH` & WSL CLI Discovery (Off-Main-Actor)
GUI apps on macOS launch with a minimal `/usr/bin:/bin` `PATH` that misses `~/.local/bin`, `/opt/homebrew/bin`, `~/.nvm`, and `~/.bun/bin`.
- **macOS (`SummonDirect`):** Resolve the user's login shell `PATH` **once** asynchronously on startup via `/bin/zsh -l -c 'printf "%s" "$PATH"'` (`2 s` timeout, cached in `AIAgentRegistry`), then check executable presence (`FileManager.isExecutableFile`) and version/auth status off `@MainActor`.
- **Windows:** Check both native Windows `PATH` (`where.exe claude`, `where.exe codex`, `where.exe gemini`) AND installed WSL distros (`wsl.exe -l -q` → `wsl.exe -d <distro> -- bash -lc "command -v claude codex gemini"`), surfacing WSL agents automatically as e.g. `Claude Code (WSL: Ubuntu)`.
- **Sign-In Check & 1-Click Login:**
  - Probe lightweight non-billing status commands (`claude auth status` / credential file existence check, `codex login status`) with a `1.5 s` timeout.
  - Clicking **`Sign In…`** opens a compact floating `TerminalSession` window running `claude login` or `codex login` and refreshes `AIAgentRegistry` automatically when the process exits `0`.
- **Custom CLI Agent Profiles (`OQ-AI-01` Resolved):**
  - Stored locally in `local_device_state` (`custom_cli_agents_json`, never synced): `{ id, name, executable, interactiveArgs: string[], headlessTemplateArgs: string[] }`, supporting tools like `aider`, `goose`, `opencode`, or internal company CLIs via `CustomPTYAdapter`.

### 3.2 On-Device Apple Intelligence (`OQ-AI-02` Resolved)
Isolate behind compile-time and runtime guards in `DirectLLMStreamClient.swift`:
```swift
#if canImport(FoundationModels)
if #available(macOS 26.0, *) {
    switch SystemLanguageModel.default.availability {
    case .available: return .ready
    case .unavailable(.appleIntelligenceNotEnabled): return .unavailable("Enable Apple Intelligence in macOS System Settings.")
    case .unavailable(.modelNotReady): return .unavailable("Apple Intelligence model is still downloading.")
    case .unavailable(.deviceNotEligible): return .hidden // Intel Macs -> omit cleanly
    @unknown default: return .unavailable("On-device model currently unavailable.")
    }
}
#endif
```
On macOS 14–15, Intel Macs, and Windows, On-Device Apple Intelligence is hidden cleanly (and if a synced card selected `apple:foundation`, shows an inline fallback banner to pick another configured model without overwriting the card's stored `providerId`).

---

## 4. Verified CLI Harness Stream Adapters (`OQ-AI-03` Resolved)

### 4.1 Canonical Normalized Stream Events
All four execution backends (`ClaudeCodeStreamAdapter`, `CodexStreamAdapter`, `CustomPTYAdapter`, `DirectLLMStreamClient`) emit one unified `AIStreamEvent` enum to `AITaskSessionManager`:
- `.sessionStarted(sessionId: String)`
- `.thinkingDelta(String)`
- `.toolCallStarted(id: String, name: String, summary: String)` / `.toolCallFinished(id: String, outputPreview: String, isError: Bool)`
- `.assistantTextDelta(String)`
- `.permissionRequested(requestId: String, toolName: String, details: String)` → **Immediately flips card state to `.needsInput` (Amber glow + OS notification)!**
- `.turnCompleted(finalMarkdown: String)` / `.turnFailed(errorMessage: String)`

### 4.2 Claude Code Bidirectional NDJSON Adapter (`claude`)
- **Command Invoked:**
  ```bash
  claude --input-format stream-json \
         --output-format stream-json \
         --verbose \
         [--model <modelAlias>] \
         --permission-mode <default | acceptEdits | bypassPermissions> \
         [--resume <sessionId>]
  ```
- **Initial & Follow-Up Prompt Delivery (`stdin` NDJSON):**
  Write a single newline-terminated user message frame to `stdin` and flush:
  ```json
  {"type":"user","message":{"role":"user","content":[{"type":"text","text":"<resolved prompt>"}]}}
  ```
- **Permission Stall Handling (`Needs Input / Approval`):**
  When Claude emits `{"type":"control_request","request_id":"req_...","request":{"subtype":"can_use_tool","tool_name":"Bash","input":{"command":"..."}}}` on `stdout`:
  1. `AITaskSessionManager` sets `cardState = .needsInput(PendingApproval(...))` and fires an immediate OS notification (`"‘<Title>’ needs approval to run Bash"`).
  2. Clicking **Approve** or **Deny** in `AITaskResultWindowView` writes directly to `stdin`:
     ```json
     {"type":"control_response","response":{"subtype":"success","request_id":"req_...","decision":{"behavior":"allow"}}}
     ```
     and flips `cardState` straight back to `.running`!
- **Multi-Turn Follow-Up Chat:** Either keeps the bidirectional `stream-json` subprocess warm while the Result Window is open, or re-invokes with `--resume <session_id>` if the process exited cleanly between turns!

### 4.3 OpenAI Codex CLI JSONL Adapter (`codex`)
- **Command Invoked (Turn 1):**
  ```bash
  codex exec --json \
             --sandbox <read-only | workspace-write | danger-full-access> \
             [-m <model>] \
             -C <workingDirOrWorktree> \
             "<resolved prompt>"
  ```
  - Captures `thread_id` from the initial `{"type":"thread.started","thread_id":"..."}` JSONL line.
  - Maps `item.started` / `item.completed` (`reasoning`, `command_execution`, `file_change`, `agent_message`) directly into Summon's collapsible *Thinking & Tool Activity* pills and final Markdown bubble!
  - Maps Summon's `permissionMode`:
    - `Autonomous in Isolated Worktree` → `--full-auto` (`--sandbox workspace-write` inside the isolated worktree)
    - `Read-Only / Plan` → `--sandbox read-only`
    - `Interactive (Ask Before Commands)` → spawns `codex` inside a managed PTY (`SwiftTerm` / `node-pty`) with prompt-pause detection so interactive `y/n` approvals surface `Needs Input` cleanly!
- **Multi-Turn Follow-Up Chat (Turn 2+):**
  ```bash
  codex exec resume <thread_id> --json "<follow-up message>"
  ```

### 4.4 Raw Terminal / Log View Toggle
Every CLI run records raw lines into a bounded ring buffer (`max 4,000 lines` / `1 MB` per task in RAM) or attaches the live `TerminalSession` view when running in interactive PTY mode—so toggling **`Raw Terminal`** in the Result Window header is instantaneous (`0 ms`).

---

## 5. Isolated Git Worktree Lifecycle (`GitWorktreeManager` — `OQ-AI-04` Resolved)

1. **Managed Storage Path (`OQ-AI-04` Resolved):**
   - macOS: `~/Library/Application Support/SummonDirect/worktrees/<repoSlug>-<cardShortId>-<runShortId>/` (or `~/.summon/worktrees/` symlinked/configurable in Settings).
   - Windows: `%LOCALAPPDATA%\Summon\worktrees\<repoSlug>-<cardShortId>-<runShortId>\`.
   - Keeping worktrees inside Summon's local folder prevents cluttering the user's `~/Projects/` parent directory and lets **`Settings → AI & Agents → Active Worktrees`** list total disk usage and clean up any orphaned worktrees in 1 click!
2. **Creation Steps (Off-Main-Actor, Before Spawning Agent):**
   1. Validate repo root: `git -C <projectDir> rev-parse --show-toplevel`.
   2. Create branch & worktree atomically: `git -C <repoRoot> worktree add -b summon/<cardSlug>-<ts> <worktreePath> <baseBranch>`.
   3. **Untracked `.env*` Copy (When Enabled):** Enumerate top-level files in `<repoRoot>` matching `^\.env(\.[A-Za-z0-9._-]+)?$` that are untracked/gitignored (`git check-ignore` / `git ls-files --error-unmatch`); copy to `<worktreePath>/` with `0600` file permissions without `git add`.
   4. Run optional `setupCommand` (`zsh -lc` / `pwsh -Command`) before starting the agent.
3. **Mandatory Dirty / Unmerged Guard on `Clean Up`:**
   - Run `git -C <worktreePath> status --porcelain` (`dirtyFiles`) AND `git -C <worktreePath> log <baseBranch>..HEAD --oneline` (`unmergedCommits`).
   - If `dirtyFiles.isEmpty && unmergedCommits.isEmpty`: run `git -C <repoRoot> worktree remove <worktreePath>` + `git -C <repoRoot> branch -d <branchName>` immediately.
   - Otherwise: present the 3-choice confirmation modal (`Keep Branch & Remove Worktree Folder` [when `dirtyFiles.isEmpty`], `Discard Changes & Delete Worktree` [`--force` + `-D`], or `Cancel`).

---

## 6. Notifications, Auto-Paste Guard (`OQ-AI-05`) & `AI Quick Chat` (`OQ-AI-06`)

1. **Desktop Notifications:**
   - macOS: `UNUserNotificationCenter.current()` (request authorization lazily the first time a user enables notifications on an `AI Task` or `AI Quick Chat` card; clicking the notification calls `OverlayWindowController.showOverlayAndInspectAITask(cardId:)`).
   - Windows: Electron `new Notification({ title, body }).on('click', ...)` bringing up the overlay focused on that card's Result Window.
2. **Strict App-Switch Auto-Paste Abort (`OQ-AI-05` Resolved):**
   - When an `AI Task` starts with `deliveryMode == .autoPaste`, record `originatingExternalPid` (macOS `NSWorkspace.shared.frontmostApplication?.processIdentifier`) or `originatingHwnd` (Windows `getForegroundWindow()`).
   - When the task finishes, compare against the *current* frontmost external app/HWND. If the user switched windows while the task ran, **abort `CGEvent` / `SendInput` paste**, write the result to the clipboard, and display a non-activating toast (`"‘<Title>’ copied to clipboard (active window changed)"`).
3. **`AI Quick Chat` (`ai_chat` — `OQ-AI-06` Resolved) & Anti-Regression Guards:**
   - Reuses `TerminalSession` (`LocalProcessTerminalView` on macOS Direct; `node-pty` + `xterm.js` on Windows) inside a dedicated floating `ExpandedQuickChatCardView` (`default 780 × 560` pt, `min 460 × 340` pt, persisted in `AIChatPayload.expandedFrame`).
   - Spawns the interactive CLI binary directly (`claude --model <m>` or `codex -m <m>`) in `workingDirectory` (or fresh isolated worktree if enabled), passing all TUI keys (`Esc`, `Shift+Tab`, `@file`, `/slash` commands) 100% natively.
   - **Process-Group Cleanup:** Spawn CLI subprocesses in their own process group (`setpgid` + `kill(-pgid, SIGTERM)` on macOS; `taskkill /T /F /PID` on Windows) so `Clean Up` and app quit leave **zero** orphaned subshells or MCP child servers.
   - **SwiftTerm & `WebContentsView` Guards:** Never reassign `terminalView.font` when resizing/pinning an active `AI Quick Chat` (avoiding `resetFont()` PTY soft-resets), and register `AITaskResultWindow` / `AIQuickChatWindow` with `browserManager`'s `WebContentsView` occlusion handler on Windows.

---

## 7. `< 1 ms` Token Estimator & `@Terminal` Output Stripper (`EXP09` — `OQ-COMP-03` & `OQ-COMP-04` Resolved)

1. **Zero-Dependency `TokenEstimator` (`OQ-COMP-03` Resolved):**
   - Avoid bundling a `4 MB` BPE vocabulary file into Summon! Compute words, characters, and `~tokens` in a single `O(N)` UTF-8 pass off-main-thread (debounced `120 ms` while typing):
     - Count ASCII word runs (`ceil(len / 4.0)`), code punctuation/operators (`0.65` token each), digits (`ceil(len / 3.0)`), and non-ASCII/CJK scalars (`1.5` tokens per CJK ideograph / emoji). Empirically stays within `~5–8%` of `o200k_base` / Claude tokenizers in `< 0.4 ms` for a `100 KB` prompt!
     - Prefix display with `~` (`~1,420 tokens · 980 words`) and compute per-child `@Card` breakdown on popover open.
2. **ANSI-Stripped `@TerminalCard` Output (`OQ-COMP-04` Resolved):**
   - Extract the last `N` (`default 50`, `max 500`) non-empty scrollback lines directly from `SwiftTerm`'s `Terminal` character buffer (`terminalView.getTerminal().getScrollInvariantLine(...)`—which is **already** ANSI-parsed into clean characters!) on macOS, and from `xterm`'s `buffer.active.getLine(i)?.translateToString(true)` on Windows (with a regex CSI/OSC fallback stripper for headless buffers), trimming trailing blank prompt lines and wrapping in triple backticks when `wrapInCodeFence == true`.

---

## 8. Required Isolated Experiments (Measure Before & After)

| Experiment ID | Hypothesis & Risk Being Tested | Isolated Setup & Pass Criteria |
| --- | --- | --- |
| **`EXP-AI-STREAM-ADAPTER`** | Bidirectional NDJSON (`claude --input-format stream-json --output-format stream-json`) and JSONL (`codex exec --json` + `resume`) reliably surface `Needs Input` approvals and multi-turn follow-ups without zombie processes. | Run automated & live harness tests against `claude` and `codex`: verify (1) `control_request` flips state to `.needsInput` in `< 100 ms`, (2) `control_response` resumes run cleanly, (3) `Clean Up` kills entire process group (`kill(-pgid, SIGTERM)`) leaving `0` orphan processes. |
| **`EXP-AI-WORKTREE-PERF`** | Creating a Git worktree + copying `.env*` on a medium-large repo (`5,000+` files) runs off `@MainActor` with `0 ms` UI hitching. | Measure main-thread frame drops while clicking an `AI Task` with `worktreeMode = isolated`; verify `0` dropped frames on overlay drag/fade and dirty-worktree guard catches both unstaged edits and unmerged commits. |
| **`EXP-COMP-TOKEN-SPEED`** | `TokenEstimator` on a `250 KB` nested `@` prompt runs in `< 2 ms` in Release (`-O`) without slowing typing in `CardEditorView`. | Add benchmark to `PerformanceBenchmarkTests.swift` and `windows/tests/benchmarks/`; require `< 2 ms` p95 and `±10%` calibration against reference English + TypeScript/Swift code samples. |

---

## 9. Step-by-Step Implementation Order (Junior-Dev Execution Checklist)

1. **Step 1 — `TokenEstimator` & `@Terminal` Output (`EXP09`):** Implement `TokenEstimator.swift` + `tokenEstimator.ts`, wire footer badge + per-child breakdown popover into `CardEditorView` / `CardEditorModal.tsx`, and wire `TerminalSession` clean-line extraction into `ReferenceResolver`. Run `EXP-COMP-TOKEN-SPEED`.
2. **Step 2 — `AIAgentRegistry` & `Settings → AI & Agents` (`EXP07a`):** Implement login-shell `PATH` + WSL discovery, Keychain/`safeStorage` BYOK storage, localhost Ollama probe, `#if canImport(FoundationModels)` check, 1-click `Sign In…` terminal helper, and `AISettingsTabView`.
3. **Step 3 — `GitWorktreeManager` (`EXP07b`):** Implement worktree creation, `.env*` `0600` copy, dirty/unmerged inspection, safe 3-option `Clean Up`, and Settings active-worktrees list. Run `EXP-AI-WORKTREE-PERF`.
4. **Step 4 — Stream Adapters & `AI Task` Cards (`EXP07c`):** Implement `ClaudeCodeStreamAdapter`, `CodexStreamAdapter`, `CustomPTYAdapter`, and `DirectLLMStreamClient`, wire `AITaskSessionManager` (4 badge states, OS notifications, app-switch Auto-Paste abort, `@AITask` output caching), and build `AITaskResultWindowView` / `AITaskResultWindow.tsx`. Run `EXP-AI-STREAM-ADAPTER`.
5. **Step 5 — `AI Quick Chat` Cards (`EXP07d`):** Build `AIQuickChatManager` + `AIQuickChatWindowView` / `AIQuickChatWindow.tsx` reusing `TerminalSession` with Minimize, Tear-Off Pinning, New Session, and dirty-worktree Clean Up. Verify `./scripts/verify_app_store_ready.sh` and `./scripts/build_direct.sh` both pass cleanly.

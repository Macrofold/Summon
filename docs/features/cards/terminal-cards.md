# Feature Spec: Terminal Cards (Interactive Embedded PTY & Per-Card Shell)

- **Applies To:** macOS Direct Edition, Windows Direct Edition (Phase W1) *(macOS App Store Edition displays an honest informational notice explaining that live local shells require the Direct edition)*
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS Direct and Windows, including PTY, shell selector, mini-terminal, parameterized `{{vars}}`, `@Terminal` output composition, and Tear-Off Pinning; physical desktop sign-off open)*
- **Related Specs:** [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md), [Dynamic Variables & Live System Tokens](../composition/dynamic-variables-and-tokens.md), [Composable Card Outputs & Token Metrics](../composition/composable-outputs-and-token-metrics.md), [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md), [Launcher & Macro Cards](./launcher-and-macro-cards.md), [AI Quick Chat Cards](../ai/ai-quick-chat-cards.md), [Windows Platform Parity](../platform/windows-platform-parity.md), [Local Storage & Unification](../storage/local-storage-and-unification.md)

---

## 1. Purpose & Motivation

Developers and power users constantly run long-lived local servers (`npm run dev`, `python -m jupyter`, Docker Compose), interactive AI CLI tools (`claude`, `codex`), and repeatable project commands (`git status`, test suites). Terminal cards embed a **real, persistent, interactive terminal** directly inside Summon so users can launch, monitor, and type into live terminal sessions with one hotkey—without hunting across 10 buried terminal windows.

---

## 2. Configuration Properties

Each Terminal card configures:
1. **Working Directory (`terminalDirectory`):**
   - Editable path text field + native **`Choose…`** directory picker button.
   - The native directory picker MUST always activate cleanly in front of the floating overlay (never appearing grayed out or trapped behind the overlay).
   - Supports tilde expansion (`~` → user's home directory on both macOS and Windows) and automatically normalizes paths inside the user's home folder to `~/` on save (e.g., `/Users/alex/Projects/app` or `C:\Users\alex\Projects\app` → `~/Projects/app`, aligned with [`SYNC-OQ-09`](../sync/README.md)). Defaults execution to the user's home directory when left empty or when the configured path does not exist on the current machine.
   - **Missing-Path Indicator & Machine-Local Override:** Because absolute or non-home paths may differ between macOS and Windows (e.g., `/opt/work/app` vs. `D:\work\app`), whenever a Terminal card's configured path does not exist on the current device, the Card Editor displays a subtle amber indicator (`"Path not found on this device — using Home folder"`) with a 1-click **"Choose local folder…"** action that stores a per-device override without mutating the portable card definition (see [Local Storage & Unification](../storage/local-storage-and-unification.md)).
2. **Shell Selection (`terminalShell` — Generalized Cross-OS, First-Class on Windows):**
   - **Global Default Shell (Settings → General → Terminal):** Configures the default shell used by all Terminal cards set to **`Default`**.
     - *macOS default:* User's configured login shell (e.g., `/bin/zsh -l`).
     - *Windows default:* **PowerShell 7 (`pwsh`)** if installed, otherwise **Windows PowerShell (`powershell.exe`)**.
   - **Per-Card Shell Override:** Inside the Terminal card editor, the user may leave Shell on **`Default (Use Settings)`** or explicitly pick a shell for that card:
     - **On Windows:**
       - `Default (Use Settings)`
       - `PowerShell` (PowerShell 7 `pwsh` if installed, else Windows PowerShell)
       - `Windows PowerShell` (explicit built-in `powershell.exe`)
       - `WSL` (default installed WSL distribution, or any specific installed distro detected on the PC such as `WSL: Ubuntu`, `WSL: Debian`)
       - `Git Bash` (detected from standard Git for Windows installation if available)
       - `Command Prompt (cmd)`
     - **On macOS:**
       - `Default (User Login Shell)` (e.g., `zsh`, `bash`, `fish`)
       - Optional explicit shell selector (`zsh`, `bash`, `fish` if installed)
   - Changing a card's shell option offers an immediate **"Restart shell to apply"** prompt/action (never silently killing an active running server mid-edit!).
   - **Unavailable Shell Fallback:** If a card's explicitly chosen shell is unavailable on the current machine (e.g., Git Bash or a specific WSL distro was uninstalled, or a Windows card was imported onto macOS), Summon falls back cleanly to the machine's **Global Default Shell** and shows a subtle non-blocking notice in the Card Editor (`"<Shell> not found on this device — using <Default Shell>"`).
3. **Command on Card Click (`terminalCommand`):**
   - Arbitrary command string executed when the user triggers the card while idle (e.g., `npm run dev`, `git status`, `claude`, `python3 -m http.server 8000`).
   - **Dynamic Placeholders *(Target — Pro)*:** May include `{{placeholders}}`, `{{clipboard}}`, and `{{shellquote: arg}}` tags filled inline via the **Inline Merge-Tag Filler** right before command execution (see [Dynamic Variables & Live System Tokens §5](../composition/dynamic-variables-and-tokens.md#5-graph-wide-discovery--cross-card-usage-rules)).
4. **Show Interactive Terminal on Canvas Card (`showMiniTerminalOnCard`):**
   - Toggle (default `false`). When `true`, embeds the live interactive terminal directly on the main canvas card tile (whenever the card is at least `150 × 100` logical points).
   - **Tear-Off Pinning & `@` Output Composition *(Target — Pro)*:** Any Terminal card can be detached and pinned independently onto the desktop without restarting its live PTY session ([Tear-Off Pinning](../workspace/tear-off-pinning-and-hold-to-peek.md#33-card-type-behavior-when-pinned)), and referenced via `@TerminalCard` inside Snippet or AI Task cards to pull the last `N` ANSI-stripped lines of live output ([Composable Card Outputs §2](../composition/composable-outputs-and-token-metrics.md#2-generalized--reference-output-matrix)).

---

## 3. Core Execution Rules

### 3.1 Always `cd` First + Idle-Only Trigger
When the user clicks a Terminal card (or its header strip when the mini-terminal is visible, or the **Run** button in the Card Editor, or presses `Enter` on a focused card):
1. **Start Shell Lazily If Needed:** If the card's persistent terminal session has not been started yet, Summon boots the configured shell PTY cleanly in the resolved working directory.
2. **Synchronous Running-Process Check (Idempotent No-Op Guard):**
   - Summon checks **right now** whether ANY process is currently running inside the card's terminal (see §4).
   - **If ANY process is running:** Clicking the card **safely does nothing**—it NEVER interrupts the active process and NEVER dumps duplicate commands into a running `claude` session or dev server!
3. **Always Change Directory First When Idle:**
   - Even if the user manually `cd`'d elsewhere inside the interactive shell earlier, clicking the card ALWAYS changes directory into the card's configured `Working Directory` first before executing `Command on Card Click` (so the command reliably runs in the intended folder!).
   - **Shell-Appropriate Quoting & Directory Command:**
     - *Unix-style shells (`zsh`, `bash`, `Git Bash`, `WSL`):* Safely single-quoted `cd '<dir>' && <cmd>` (escaping embedded single quotes).
     - *WSL with a Windows drive path (e.g., `C:\Users\me\repo`):* Automatically converts Windows drive paths to their WSL mount path (`/mnt/c/Users/me/repo`) before running `cd '/mnt/c/Users/me/repo' && <cmd>`. If the path is already a Linux/WSL path (e.g., `~/projects/app` or `/home/me/app`), passes it directly without mangling.
     - *PowerShell (`pwsh` / `powershell.exe`):* Uses PowerShell-safe quoting and chaining (`Set-Location -LiteralPath '<dir>'; if ($?) { <cmd> }`) so spaces, brackets, and non-zero `cd` failures behave identically to `&&`.
     - *Command Prompt (`cmd`):* Uses `cd /d "<dir>" && <cmd>` (the `/d` flag ensures cross-drive switches like `C:` → `D:` actually change drives!).
   - If `Working Directory` is set and `Command on Card Click` is empty, clicking the card runs just the directory change.
   - If `Working Directory` is empty and `Command on Card Click` is set, clicking the card runs `<cmd>` in the shell's current directory.

### 3.2 Persistent Session Lifetime
- A Terminal card's PTY session **stays alive** when:
  - Closing the Card Editor,
  - Hiding and re-summoning the overlay,
  - Switching to another Profile and switching back,
  - Resizing the card or toggling `Show interactive terminal on canvas card`.
- A Terminal card's PTY session is **terminated cleanly** (signaling the full child process group/job tree so dev servers do not leak as zombie processes) when:
  - The user clicks **Restart Shell** in the editor toolbar,
  - The user deletes the card (or deletes its Profile), or
  - The user quits Summon.

---

## 4. Real OS-Level Running Process Detection

Summon MUST detect running processes at the **operating system process-table / PTY level**—NOT by tracking a fragile UI flag set when the user clicked the card!

### Required Behavior
- **Detects Manual Commands Too:** If the user never clicks the card, opens the embedded terminal, and manually types `npm run dev`, `python3 -m http.server`, `tail -f app.log`, `vim`, or `claude`, Summon MUST detect within `≤ 500 ms` that a process is running.
- **Detects Background / Descendant Child Processes:** Covers both foreground commands attached to the PTY AND spawned child/background server processes (e.g., `npm` spawning `node` / `vite`, or `python` spawning a notebook server).
- **Clears Automatically On Exit:** The moment the process exits naturally or is terminated with `Ctrl+C`, Summon detects idle state within `≤ 500 ms`.
- **Visual Indicators Driven by Live Running State:**
  1. **Top-Left Card Type Badge:** Pulses with the user's configured **Running Glow Color** (both on the canvas card and in the Master List row).
  2. **Running Process Name Pill:** Displays the detected active process name (e.g., `node`, `python3`, `claude`) in the mini-terminal card header and in the Card Editor terminal status bar (`Running: node` vs `Interactive Terminal (idle)`).
  3. **Terminal Viewport Accent Border:** Subtly illuminates the terminal container border with the running glow color while active.
  4. **Editor `Run` Button:** Automatically disables while a process is running to prevent accidental double-launches.

---

## 5. Interactive Embedded Terminal UX (Card Editor & Canvas Card)

### 5.1 Live Interactive Terminal Directly on the Main Canvas Card
When **"Show interactive terminal on canvas card"** is ON (and the card is at least `150 × 100` logical points):
- **Header Strip (Top ~26 pt):** Displays the top-left glowing Terminal badge, card title, optional running process pill (`node`), and hover Edit (`✎`) button.
  - Clicking the header strip runs the configured command if idle.
  - Dragging the header strip repositions the card on the canvas (with `Shift`-to-grid snapping).
- **Interactive Terminal Viewport (Main Card Body):**
  - Hosts the **real, live interactive terminal** directly inside the card—NOT a read-only plain-text dump.
  - Clicking anywhere inside the terminal viewport focuses the PTY directly so the user can type commands, press `Enter`, `Space`, `Tab`, arrows, `Ctrl+C`, `Esc`, select text, copy/paste, and scroll scrollback history without triggering card activation or dismissing Summon!
  - Dragging any of the card's 8 outer edges/corners resizes the card smoothly and updates the terminal's columns and rows in real time.

### 5.2 Seamless Editor ↔ Canvas Card Handoff
- Opening the Card Editor for a Terminal card transfers the **exact same live terminal session** into the editor's larger interactive viewport (`min height 240–300 pt`) **without restarting the shell or losing a single line of scrollback**.
- While the Card Editor is open for that card, the canvas card behind it displays a clean, **syntax-colored, word-wrapped live snapshot** labeled `"Live terminal open in editor"`.
- Closing the Card Editor seamlessly hands the live interactive terminal back to the canvas card.

### 5.3 Full Keyboard Passthrough
Whenever keyboard focus is inside an embedded terminal (on the canvas card OR in the Card Editor):
- **ALL terminal control keys pass directly to the PTY:** `Ctrl+C`, `Ctrl+D`, `Ctrl+Z`, `Ctrl+L`, `Ctrl+R`, `Esc`, `Tab`, `Enter`, `Space`, Home/End, PageUp/PageDown, and Arrow keys.
- **Copy & Paste Inside the Terminal:**
  - *macOS:* `⌘C` copies selected terminal text, `⌘V` pastes into the terminal (bracketed paste respected), and `Ctrl+C` always sends `SIGINT`.
  - *Windows:* `Ctrl+Shift+C` copies selected text, `Ctrl+Shift+V` (and right-click paste) pastes into the terminal, and `Ctrl+C` sends `SIGINT` whenever no text is selected (with an optional setting to copy when text is selected, matching Windows Terminal).
- `Esc` NEVER closes the Card Editor or dismisses Summon while the terminal is focused.
- `Enter` and `Space` NEVER trigger card activation while the terminal is focused.
- Clicking outside the terminal (e.g., on the card header, another field, or the canvas backdrop) cleanly releases terminal focus.

### 5.4 Syntax Highlighting, Padding & Exact Column Wrapping
- **Rich ANSI Color Support:** Full 16-color, 256-color, and 24-bit TrueColor rendering with a high-contrast curated dark terminal palette (Tokyo Night / One Dark Pro-inspired colors against a deep slate surface) and standard color environment variables enabled so `git`, `zsh`, `PowerShell`, `ls`, `pytest`, `npm`, and `claude` render vibrant syntax highlighting automatically.
- **Exact Frame-Driven Wrapping (Zero Clipping):**
  - Terminal view lays out its exact inner padded bounds **before** launching the shell so column/row geometry (`cols × rows`) is accurate on frame 1—never truncating prompts with `…` or wrapping off the right edge behind the scrollbar.
  - Resizing the card, resizing the editor, or moving between card and editor immediately notifies the PTY of the new exact column/row count (accounting for scrollbar width) so shells and TUIs reflow cleanly without resetting active terminal modes.
  - Generous inner padding (`~8 × 6` pt on card, `~10 × 8` pt in editor) and a dark-themed translucent overlay scrollbar ensure text never collides with borders or light-mode scrollbar tracks.

### 5.5 Editor Terminal Toolbar
Above the embedded terminal inside the Card Editor:
- Live status dot + status label (`Interactive Terminal (idle)` or `Running: <processName>`).
- **`▶ Run`:** Runs configured `cd <dir> && <cmd>` (disabled when already running or when command is empty).
- **`■ ^C`:** Sends interrupt (`SIGINT` / `Ctrl+C`) directly into the PTY.
- **`Clear`:** Clears the terminal viewport (`Ctrl+L` / shell clear).
- **`Restart`:** Cleanly terminates the current shell tree and starts a fresh shell in the configured Working Directory.

---

## 6. Concrete Examples & Edge Cases

- **Example 1 (Dev Server + Manual Interaction):** User creates a Terminal card titled `"Web App"` on Windows with Shell = `PowerShell`, Working Directory = `C:\Users\alex\app`, Command = `npm run dev`, and Mini-Terminal ON. User clicks the card header → terminal runs `Set-Location -LiteralPath 'C:\Users\alex\app'; if ($?) { npm run dev }`. `node` starts; the top-left Terminal badge begins glowing blue and the header shows `node`. Clicking the header again does nothing. User clicks inside the mini-terminal, presses `Ctrl+C` → server stops → glow turns off within 0.5 s.
- **Example 2 (Running Claude Code Inside WSL on Windows):** User creates a Terminal card on Windows with Shell = `WSL: Ubuntu`, Working Directory = `C:\Users\alex\repo` (or `~/repo`), Command = `claude`. Clicking the card launches WSL, translates `C:\Users\alex\repo` → `/mnt/c/Users/alex/repo`, and launches `claude`. User interacts directly inside the card or expands into the Card Editor (`Esc`, arrows, `Ctrl+C` all work inside Claude Code!).
- **Example 3 (macOS Card Imported Onto Windows):** A Terminal card exported from macOS has `terminalDirectory = "/Users/alex/Documents/OpenLegend"` and `terminalCommand = "git status"`. On Windows, `/Users/alex/...` does not exist locally. Summon preserves the original portable path, shows a subtle amber notice in the Card Editor (`"Path not found on this PC — using Home folder"`), and lets the user set a Windows-local directory override (`C:\Users\alex\OpenLegend`) without breaking the macOS copy.
- **Example 4 (User Manually `cd`'s Elsewhere):** User types `cd /tmp` inside the terminal, then later clicks the Terminal card header. Because clicking always runs `cd` first, the command runs reliably inside the configured Working Directory rather than `/tmp`.

---

## 7. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-03` | Inline warning badge when an imported Terminal card's working directory does not exist on the current OS | Resolved | Show a subtle amber indicator next to Working Directory in the Card Editor (`"Path not found on this device — using Home folder"`) with a 1-click **"Choose local folder…"** local override action. |
| `OQ-TC-01` | Executing macOS shell commands on Windows PowerShell/CMD | Resolved | **Always execute verbatim.** Never silently rewrite user commands; users needing Unix-style shell commands on Windows pick `WSL` or `Git Bash` via the per-card Shell selector. |
| `OQ-TC-02` | Terminal surface color scheme in Light Mode | Resolved | Always use the high-contrast dark terminal surface by default for optimal ANSI legibility across Light and Dark themes (optional Light terminal theme deferred). |

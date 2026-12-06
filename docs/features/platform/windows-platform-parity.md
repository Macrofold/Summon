# Feature Spec: Windows Platform Parity & OS Behaviors

- **Applies To:** Windows 10 (1809+) & Windows 11 (Direct Edition)
- **Status:** Canonical Specification
- **Related Specs:** [Overlay Lifecycle & Focus](./overlay-lifecycle-and-focus.md), [Terminal Cards](../cards/terminal-cards.md), [Browser Cards](../cards/browser-cards.md), [Snippet Cards & Composition](../cards/snippet-cards-and-composition.md), [Local Storage & Unification](../storage/local-storage-and-unification.md), [JSON Import & Export](../storage/json-import-export.md)

## Maintained records

- Implementation & TODOs: [Windows Parity Tracker](../../maintainers/windows-parity.md) (`WIN01`–`WIN03`) · [Appearance Tracker](../../maintainers/appearance-and-themes.md) (`THM04`)
- Technical Design: [Windows Direct Edition Technical Design](../../projects/windows-direct-parity-design.md) · [Portable Storage & `.summon.json` Design](../../projects/portable-storage-and-json-io-design.md)

---

## 1. Purpose & Motivation

Summon on Windows is a **first-class daily-driver companion** to Summon on macOS, delivering **full 1:1 product parity**—spatial canvas, composable Snippet cards with Auto-Paste, interactive Terminal cards with Windows shell support, persistent-cookie Browser cards, 27 dual-mode themes (9 Lumen + 18 Classic) + Theme Studio, and portable JSON workspaces—while behaving like a native, idiomatic Windows utility rather than an awkward macOS port.

---

## 2. Distribution Model (Direct-Only)

- **Single Full-Capability Edition:** Unlike macOS (which maintains both a sandboxed Mac App Store build and an unsandboxed Direct build), Windows ships exclusively as a **Direct (unsandboxed) edition**.
- **Consequences for User Behavior:**
  - **Auto-Paste (`Ctrl+V`)** is available and enabled by default out of the box—no separate edition download and no macOS-style Accessibility permission toggle required.
  - **Live Embedded Interactive Terminals** are always available out of the box—never gated by a sandbox warning.
  - **Embedded Persistent-Cookie Browsers** are always available out of the box.
  - **Startup & Tray:** Standard Windows user-level installation (no Admin privileges required to install or run).

---

## 3. Keyboard Shortcuts & Modifier Mapping

All in-app keyboard shortcuts follow native Windows conventions (`Ctrl` instead of `⌘`, `Alt` instead of `⌥`, `Enter` instead of `Return`) and display Windows keycap labels (`Ctrl`, `Alt`, `Shift`, `Win`, `Enter`, `Esc`) throughout every tooltip, footer hint, and Settings panel.

| Action | macOS Shortcut | Windows Shortcut |
| --- | --- | --- |
| Summon / Hide Overlay (default) | `⌃Space` | `Ctrl+Space` *(configurable in Settings; auto-detects IME/app conflicts with 1-click alternates `Alt+Space`, `Ctrl+Alt+Space`, `Ctrl+Shift+Space`)* |
| Auto-Paste into Previous App | `⌘V` | `Ctrl+V` |
| Copy Selected Text in Editor (keeps overlay open) | `⌘C` | `Ctrl+C` |
| Cut Selected Text in Editor | `⌘X` | `Ctrl+X` |
| Paste in Editor (preserves same-profile live references) | `⌘V` | `Ctrl+V` |
| Paste as Plain Text in Editor | `⇧⌥⌘V` | `Ctrl+Shift+V` |
| Undo / Redo in Editor | `⌘Z` / `⇧⌘Z` | `Ctrl+Z` / `Ctrl+Y` (and `Ctrl+Shift+Z`) |
| Select All | `⌘A` | `Ctrl+A` |
| Find in Embedded Browser Page | `⌘F` | `Ctrl+F` |
| Reload Embedded Browser Page | `⌘R` | `Ctrl+R` / `F5` |
| Zoom In / Out / Reset in Browser | `⌘+` / `⌘-` / `⌘0` | `Ctrl++` / `Ctrl+-` / `Ctrl+0` |
| Interrupt Active Terminal Process | `Ctrl+C` (inside terminal) | `Ctrl+C` (inside terminal) |
| Copy / Paste Inside Embedded Terminal | `⌘C` / `⌘V` | `Ctrl+Shift+C` / `Ctrl+Shift+V` (and `Ctrl+C` copies only when text is selected, otherwise sends `SIGINT`!) |
| Grid Snap While Dragging / Resizing | Hold `Shift` | Hold `Shift` |
| Overlay Quick-Jump Command Palette *(Target)* | `⌘K` | `Ctrl+K` |
| Quick Profile Switch (`1`–`9` / Prev / Next) *(Target)* | `⌘1`–`⌘9`, `⌘[` / `⌘]` | `Ctrl+1`–`Ctrl+9`, `Ctrl+[` / `Ctrl+]` |
| Copy Snippet Without Auto-Paste | `⌥+Click` / `⌥+Enter` | `Alt+Click` / `Alt+Enter` |
| Insert Timestamp Header in Scratchpad *(Target)* | `⌘⇧D` | `Ctrl+Shift+D` |
| Temporarily Unlock Click-Through Pinned Card *(Target)* | Hold `Option` | Hold `Alt` |
| Close / Dismiss Innermost Layer | `Esc` | `Esc` |

> **Critical Windows Terminal Copy/Paste Rule:** Inside an interactive Terminal card on Windows, `Ctrl+C` **MUST send `SIGINT`** (interrupt running command) whenever there is no active text selection in the terminal. `Ctrl+Shift+C` always copies selected terminal text, and `Ctrl+Shift+V` (plus right-click paste) pastes into the terminal. If text *is* selected inside the terminal, an optional Settings toggle (default: **Ctrl+C copies when text is selected, otherwise sends interrupt**, matching Windows Terminal) makes both muscle memories work effortlessly.

---

## 4. Windows Overlay, Multi-Monitor, DPI & Virtual Desktop Behavior

### 4.1 Multi-Monitor & Per-Monitor DPI Scaling
- Windows setups frequently mix displays with different scaling factors (e.g., a 150% laptop screen next to a 100% 1440p monitor or 200% 4K monitor).
- **Logical Coordinate Consistency:** All canvas card coordinates, minimum sizes (`64 × 48` logical px), 16-unit Shift-to-grid steps, and typography render in **DPI-independent logical pixels (DIPs)** so a `240 × 144` card looks physically proportional regardless of whether Monitor 1 is 100% and Monitor 2 is 175%.
- **Usable Work Area:** On summon, the overlay fills the exact usable work area of the monitor containing the cursor—respecting Windows Taskbar placement (bottom, top, left, or right, and auto-hide Taskbar mode).
- **Non-Destructive Clamping:** Cards placed on a larger monitor adapt non-destructively when summoned on a smaller monitor (identical to [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md)), never overwriting stored coordinates.

### 4.2 Virtual Desktops & Full-Screen Applications
- **Windows Virtual Desktops (`Win+Ctrl+Left/Right`):** Summon appears on whichever Virtual Desktop is currently active without pulling the user back to an earlier desktop.
- **Borderless Full-Screen Apps & Maximized Windows:** Summon floats cleanly above maximized browsers, IDEs, terminals, and borderless full-screen games/video calls.
- **Exclusive Full-Screen DirectX/Vulkan Games (Edge Case):** If the foreground app holds exclusive full-screen mode where Windows prevents overlays from drawing above it, Summon gracefully avoids crashing or hanging—either appearing cleanly if the OS composites it, or remaining safely dismissible via `Esc`/hotkey.

### 4.3 System Tray, Taskbar & Alt-Tab
- By default, Summon lives in the **Windows System Tray** (notification area) and is **hidden from `Alt+Tab` and the Taskbar** while running in the background.
- Left-click on the tray icon toggles the overlay; right-click opens the tray menu (**Show/Hide Canvas**, **Profiles**, **Settings…**, **Show in Taskbar**, **Quit**).
- Enabling **"Show app icon in Taskbar"** in Settings pins Summon visibly to the Taskbar while running.

---

## 5. Windows Auto-Paste & Elevated Window (UAC / UIPI) Handling

### 5.1 Standard Auto-Paste Flow
1. User clicks a Snippet card (or presses `Enter` on a focused card).
2. Summon resolves the card's full text, writes it to the Windows clipboard, flashes the brief **"Copied"** badge, fades out (75 ms), restores foreground focus to the previously active window, and dispatches `Ctrl+V` when **Auto-Paste** is enabled in Settings.
3. Works seamlessly across VS Code, Windows Terminal, PowerShell, Chrome, Edge, Slack, Notion, Claude/Codex apps, Word, and Notepad.

### 5.2 Elevated Target Application Fallback UX (Windows UIPI)
- **Context:** Windows User Interface Privilege Isolation (UIPI) blocks a standard (non-Administrator) app from injecting keystrokes (`Ctrl+V`) into a window running as **Administrator** (e.g., an elevated PowerShell or Registry Editor window).
- **Required Behavior & Fallback Toast UX (Never Fail Silently):**
  1. Summon **always** writes the resolved text to the Windows clipboard first (clipboard reads are permitted across elevation boundaries).
  2. The clicked card shows its standard brief `✓ Copied` feedback, the overlay fades out (`75 ms`, or `0 ms` under Reduce Motion), and Summon restores foreground focus to the elevated window.
  3. When Summon detects the target window runs at a higher privilege level (or synthetic paste is blocked), it skips retrying synthetic keystrokes and displays a **slim, floating, non-activating, click-through pill toast** anchored near the bottom-center of the active monitor (`48` logical px above the Taskbar) for **`2.5 seconds`** before fading out smoothly:
     - **Visual:** Theme-matched compact frosted pill with a subtle clipboard + shield icon.
     - **Primary line:** **`Copied — press Ctrl+V to paste`**
     - **Secondary caption:** **`Target window is running as Administrator`**
  4. The toast MUST NEVER steal focus from the elevated window, MUST NOT trigger a Windows system notification chime/Action Center entry, and MUST NOT prompt the user to elevate Summon as Administrator (running Summon elevated breaks drag-and-drop from normal apps and causes UAC prompts at login).

### 5.3 Windows Clipboard History Interaction
- When copying **final resolved snippet text**, writing standard plain text to the Windows clipboard works normally with user apps.
- Internal rich-reference copy/paste inside the Card Editor uses a private authenticated clipboard format alongside plain text so pasting into external apps always pastes clean plain text, while pasting inside the same Summon profile preserves live `@` reference chips (identical to macOS).

---

## 6. Windows Integration With Terminal, Browser, Appearance & Cloud Sync

- **Terminal Cards on Windows:** Supports a **Per-Card Shell Selector** (`Default`, `PowerShell`, `Windows PowerShell`, `WSL (Default Distro)` plus dynamically enumerated installed WSL distributions such as `WSL: Ubuntu` / `WSL: Debian`, `Git Bash`, `Command Prompt`) with a global default in Settings, full native interactive terminal emulation, OS-level child process tree detection, and shell-appropriate directory changing (`cd`) before running configured commands. Full rules are specified in [Terminal Cards](../cards/terminal-cards.md).
- **Browser Cards on Windows:** Uses a modern Chromium-compatible embedded browser engine with persistent cookies/sign-in state across launches, linked auth popups (for Google/SSO sign-in), identical toolbar and `•••` menu controls, and native default-browser handoff (`↗`). Full rules are specified in [Browser Cards](../cards/browser-cards.md).
- **Backdrop Blur & Surface Materials on Windows:** Supports all 27 themes (9 Lumen + 18 Classic), all 8 physical surface materials (including Clean Flat + GPU cursor-follow sheen on gradient/glass finishes), and all 6 backdrop blur styles (see [Themes & Theme Studio §5.3](../appearance/themes-and-theme-studio.md)), respecting Windows **Settings → Accessibility → Visual effects → Transparency effects** and **Animation effects**.
- **Personal Cloud Sync & Accounts Compatibility ([`docs/features/sync/`](../sync/README.md)):**
  When [Personal Cloud Sync](../sync/personal-cloud-sync.md) and [Accounts & Authentication](../sync/accounts-and-authentication.md) are active on Windows (Phase W3):
  1. **Cross-OS Sign-In Parity (Email/Password, Google, AND Sign in with Apple):** Users who created their Summon account on macOS with **Sign in with Apple** (including **Hide My Email**) MUST be able to sign into the exact same account on Windows. Both **Continue with Google** and **Sign in with Apple** open the user's **system default web browser** (never an embedded in-app browser webview) and return securely to Summon Windows upon completion.
  2. **Secure Local Session Storage & Device Identity:** Sync session tokens are stored strictly in Windows' encrypted per-user credential storage (never plaintext JSON). Signed-In Devices lists the Windows machine with its Windows computer name (e.g., `"Alex's PC"`), edition (`Summon Windows`), OS version (e.g., `Windows 11`), and a **`This PC`** badge (OS-neutral device naming across macOS and Windows).
  3. **Per-OS Shortcut & Local Terminal Overrides:** Syncing between macOS and Windows keeps global summon shortcuts scoped per-OS family (with conflict advisory and per-device override) and preserves per-device Terminal working-directory and shell overrides cleanly—never overwriting a Windows PC's `D:\repo` or `WSL: Ubuntu` override when syncing a card edited on macOS or restoring a Version History snapshot.
  4. **Unified Export Format With Web Account Portal:** Account data exports downloaded from the Web Account Portal use the exact same portable `.summon.json` schema specified in [JSON Import & Export](../storage/json-import-export.md).

---

## 7. Resolved Design Decisions

*(For Windows rollout phasing W1–W3, see [Master Feature Index §4](../README.md#4-windows-rollout-phases-11-target-parity).)*

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-WIN-01` | Dynamic WSL distribution detection in the Windows per-card shell picker | Resolved | Enumerate installed WSL distros on demand when opening the shell selector, listing `"WSL (Default Distro)"` as the top WSL option so cards remain resilient if a distro is renamed. |
| `OQ-WIN-02` | Opt-in portable / zero-install mode (storing app data beside the executable) | Resolved | Supported as an opt-in Phase W3 feature; Phase W1 uses `%LOCALAPPDATA%\Summon\`. |

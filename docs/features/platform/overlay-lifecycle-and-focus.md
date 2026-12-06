# Feature Spec: Overlay Lifecycle, Global Summon & Focus Management

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows; live physical desktop focus checks tracked in [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Last Updated:** `2026-12-04 00:56 EST`
- **Related Specs:** [Windows Platform Parity](./windows-platform-parity.md), [Accessibility & Performance](./accessibility-and-performance.md), [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md), [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md), [Context Switching, Zones & Quick-Jump](../workspace/context-switching-zones-and-quick-jump.md), [Dynamic Variables & Live System Tokens](../composition/dynamic-variables-and-tokens.md), [Card-Type Specs](../cards/README.md)

---

## 1. Purpose & Motivation

Summon exists to eliminate context-switching friction. Users must be able to summon their spatial workbench over *any* active application (an IDE, AI coding assistant, terminal, browser, or full-screen app), perform an action in under two seconds, and land directly back where their cursor was—without Space-switching, window-shuffling, or hunting through Alt-Tab/Command-Tab.

---

## 2. Summoning the Overlay

### 2.1 Trigger Methods
The user can summon or dismiss Summon via any of three entry points:
1. **Global Keyboard Shortcut:** Pressing the configured global hotkey toggles the overlay (shows it if hidden; hides it and restores previous app focus if visible).
2. **Menu Bar (macOS) / System Tray (Windows) Icon:**
   - Primary click (or clicking **"Show Canvas"** in the tray/menu bar menu) toggles the overlay immediately.
   - Menu items include: **Show / Hide Canvas** (with active shortcut hint), **Switch Profile** submenu, **Pinned Cards** submenu *(unpin individual cards / **Unpin All**)*, **Settings…**, **Show App in Dock / Taskbar** toggle, and **Quit Summon**.
3. **App Relaunch / Dock / Taskbar Activation:** Launching Summon manually while it is already running (e.g., via Spotlight, Windows Start Menu, or clicking its Dock/Taskbar icon) summons the overlay immediately instead of appearing to "do nothing."
4. **Hold-to-Peek Ghost Mode *(Target — Pro, Enabled by Default at `550 ms`)*:** Holding `⌃Space` / `Ctrl+Space` for `≥ 550 ms` (or holding a dedicated Peek shortcut) transitions the overlay into Peek Mode without stealing focus from the active app and hides automatically on key release (taps `< 550 ms` stay open normally; see [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md)).

### 2.2 Global Shortcut Configuration & Conflict Handling
- **Default Shortcut:** `Control+Space` (`⌃Space` on macOS, `Ctrl+Space` on Windows). *(See Open Question `OQ-01` in [Windows Platform Parity](./windows-platform-parity.md).)*
- **Custom Recording:** In **Settings → Shortcut**, the user can record any valid shortcut combination containing at least one modifier key plus a non-modifier trigger key, plus click **Reset to Default**.
- **Validation & Conflict Advisories:**
  - Single bare keys without modifiers (e.g., `A`, `Space`, `Escape`) MUST be rejected during recording with clear feedback.
  - If the OS refuses to register the shortcut because another application or OS binding already claims it, Settings displays an inline warning banner explaining the conflict and keeps the previous working shortcut active (or shows an explicit unregistered state if none could be registered).
  - Known common system conflicts (e.g., macOS Input Source switching on `⌃Space` or Spotlight on `⌘Space`; Windows IME switching on `Ctrl+Space` or PowerToys Run on `Alt+Space`) display a non-blocking informational advisory explaining how to resolve or pick an alternate shortcut.
- **Zero Extra Permissions for Summon:** Global shortcut registration MUST NOT require elevated privileges or macOS Accessibility permissions.

### 2.3 Display & Space Selection on Summon
- **Pointer-Display Targeting:** When summoned, the overlay opens exclusively on the **display currently containing the mouse cursor**.
- **Display Lock Per Invocation:** For the duration of a single visible invocation, the overlay stays anchored to that display's usable work area (excluding the macOS menu bar / Dock or Windows Taskbar). It does NOT jump to another monitor if the user moves the pointer across monitors while the overlay is open.
- **Overlays Everything Without Context Disruption:**
  - Appears above standard windows, always-on-top utility windows, and full-screen applications (macOS full-screen Spaces & Stage Manager; Windows borderless full-screen windows and virtual desktops).
  - Summoning MUST NOT switch macOS Spaces or Windows Virtual Desktops.
  - On first launch or manual launch, the overlay opens visibly so the user immediately sees Summon (never silently disappearing behind a crowded notch or hidden tray). On an empty first-run canvas, Summon displays a calm, dismissible onboarding hint showing the active summon shortcut (e.g., `"Press Ctrl+Space anytime to summon"`) until dismissed or the first card is created.

### 2.4 Transition Timing & Initial Focus
- **Instant Show & Dismiss (`0 ms`, zero fade) with Launch Pre-Warming:** Opening and closing the overlay are instantaneous (`0 ms`, no alpha fade-in or fade-out frames) to eliminate full-screen WindowServer behind-window blur compositing lag and deliver `< 150 ms` perceived responsiveness. On macOS, the hidden `OverlayPanel` and root SwiftUI hierarchy are pre-warmed at launch (`prewarmOverlayPanel`) so even the very first hotkey summon after login avoids cold window creation.
- **No Stray Initial Focus (Passive Focus Sink):** When the overlay first opens, initial first responder binds to a passive focus sink (with automatic key-view loop disabled) so no canvas card or hover popover ever auto-selects or flashes on reveal. Pressing `Tab` or clicking any card/window begins clean focus tracking; pressing `⌘W` / `Ctrl+W` closes only the focused window or modal.

---

## 3. Overlay Chrome (Movable Top Control Bar & Cards Dropdown)

When the overlay is open, a compact floating **Control Bar** sits centered at the top of the canvas by default (draggable anywhere via its left grip handle with persistent saved position; double-clicking the grip resets to top-center) and provides:
- **Active Profile Switcher** (click profile name/pill to switch profiles or open Manage Profiles).
- **Cards Dropdown (`Master List`):** Attached dropdown button on the top Control Bar (macOS) / movable Master List panel (Windows) revealing the searchable virtualized list of all cards in the active profile without taking up permanent canvas space; clicking a card row does not auto-close the dropdown.
- **Shortcut / Escape Hint** (subtle reminder of summon shortcut and `Esc`).
- **Quick Theme Studio Trigger** (displays current theme name + active surface effect; opens the compact Theme Studio popover).
- **Settings Button** (opens the dedicated Settings window).
- **Status Pills (Conditional):**
  - On macOS Direct edition when Auto-Paste is enabled without Accessibility permission: an amber **"Enable Auto-Paste"** action pill.
  - Persistence warning pill if saving to disk failed (with 1-click Retry).
- **Overflow Menu (`•••`):** Quick toggles (e.g., Show in Dock / Taskbar, Settings, Quit).
- **Instant Custom Tooltips (`0 ms`):** Controls across the bar and modals display custom styled tooltips instantaneously on hover (no 1-second OS native tooltip delay).

---

## 4. Dismissal & Focus Restoration Rules

### 4.1 Innermost-First `Escape` Hierarchy
Pressing `Escape` dismisses **only the innermost active layer**—never abruptly discarding an open modal or editor when the user meant to close a popover.

**Exception — Embedded Terminal Focus:** When keyboard focus is inside an active **Terminal** view (either inside the Card Editor or inside an interactive mini-terminal on a canvas card), `Escape` is passed **directly to the terminal PTY** (essential for Vim, Claude Code, TUI menus, and shell vi-mode) and does **NOT** dismiss the editor or overlay.

Otherwise, `Escape` evaluates strictly in the following order (stopping at the first active layer):

| Priority | Active Layer | Result of Pressing `Escape` |
| --- | --- | --- |
| 1 | Native OS modal dialog (Folder Picker, File Picker, Print Dialog, System Color Picker) | Handled natively by the OS dialog; Summon ignores `Escape`. |
| 2 | Active IME text composition (e.g., Japanese/Chinese/Korean candidate window) | Handled by the IME; Summon ignores `Escape`. |
| 3 | `@` Mention Picker or `{{` Variable Autocomplete inside Card Editor | Closes inline picker; keeps Card Editor open and retains typed text. |
| 4 | Icon Picker popover | Closes Icon Picker; keeps Card Editor open. |
| 5 | Inline Merge-Tag Filler Popover *(Target)* | Cancels/closes filler popover; keeps overlay open. |
| 6 | Overlay Quick-Jump (`⌘K` / `Ctrl+K`) or Reference Image Lightbox *(Target)* | Closes Quick-Jump or Lightbox; keeps overlay open. |
| 7 | Theme Studio quick-switcher popover | Closes Theme Studio popover; keeps overlay open. |
| 8 | New Card Type Picker modal or Onboarding Welcome Card | Closes modal; cancels creation; keeps overlay open. |
| 9 | Card Deletion Blocked / Card Deletion / Worktree Cleanup Confirmation modal | Closes modal; cancels destructive action; keeps overlay open. |
| 10 | New Profile / Manage Profiles modal or Profile Switcher popover | Closes modal/popover; keeps overlay open. |
| 11 | Shared Card Editor or AI Task Result & Chat Window *(when not inside raw terminal)* | Flushes pending edits and closes window; keeps overlay open *(background AI Task runs continue safely)*. |
| 12 | Any Expanded Browser Card or AI Quick Chat Window *(when focus is outside terminal)* | **Minimizes** the top-most expanded Browser or AI Quick Chat window (keeping its live session running in the background); keeps overlay open. |
| 13 | Active inline editing inside an on-canvas Scratchpad or Checklist quick-add *(Target)* | Flushes edits and releases inline text focus back to the canvas; keeps overlay open so the next `Escape` dismisses. |
| 14 | Overlay Canvas (no sub-layer open) | Hides the overlay and restores focus to the previously active application *(never unpins independent Tear-Off Pinned cards)*. |

### 4.2 Backdrop Click Dismissal
- Clicking empty backdrop space (outside any card, panel, editor, browser window, or modal) hides the overlay and restores focus to the previously active application.
- If a transient popover/modal is open (e.g., Card Type Picker, Theme Studio popover), clicking its modal scrim dismisses that modal first without dismissing the entire overlay.

### 4.3 Deliberate App-Switch Dismissal (Never Steal Focus Back)
- **Scenario:** The user opens Summon over VS Code, then deliberately clicks a Slack window on another monitor or uses `⌘Tab` / `Alt+Tab` to switch to Chrome.
- **Required Behavior:**
  - Summon detects that another application intentionally became active (after a **300 ms** summon grace period to avoid race conditions while opening).
  - Summon flushes pending edits, cancels any in-flight copy-and-dismiss operation, and **hides cleanly WITHOUT restoring focus to the old app (VS Code)**. The user stays in Chrome/Slack.
- **Exception — Summon's Own Auxiliary Windows:** Opening Summon's own Settings window, native Folder/File Picker, native Print dialog, or native Color Picker MUST NOT falsely trigger app-switch dismissal.

### 4.4 Previous Application Focus Restoration
- Immediately before showing the overlay, Summon records the currently active external application (ignoring Summon itself).
- Whenever Summon hides due to:
  - Pressing the global shortcut toggle,
  - Pressing `Escape` at the top canvas level,
  - Clicking empty backdrop space, or
  - Completing a Snippet card copy (and optional Auto-Paste),
  Summon restores focus to that recorded application—**unless** that application has terminated in the meantime or the user explicitly switched to a different application.
- **Race Guard:** If the user rapidly re-summons Summon while an Auto-Paste handoff is pending, the invocation token increments so the stale focus restoration and queued Auto-Paste cancel cleanly and Summon stays open.

---

## 5. Background Presence, Dock/Taskbar & Startup

### 5.1 Background / Tray Mode
- **Default Behavior:** Summon runs primarily as a lightweight background utility accessed via the macOS Menu Bar or Windows System Tray so it does not clutter `⌘Tab` / `Alt+Tab` or the Dock/Taskbar.
- **Optional Dock / Taskbar Visibility (`Show App in Dock` / `Show App in Taskbar`):**
  - Configurable in **Settings → General**, in the Menu Bar / System Tray menu, and in the overlay top HUD `•••` menu.
  - Particularly valuable on macOS devices with display notches where menu bar icons may be hidden, or for Windows users who prefer pinning Summon to the Taskbar.
  - **Machine-Local Preference:** This toggle is stored per machine (not overwritten when syncing or importing workspaces across devices).

### 5.2 Launch at Login
- Configurable toggle in **Settings → General** (`Launch Summon at login`).
- Displays honest live status feedback (e.g., enabled, disabled, or requires user approval in OS startup settings if restricted by system policy).
- If enabling or disabling fails due to OS policy, Summon surfaces an actionable inline error message and does not falsely flip the toggle.
- **Machine-Local Preference:** Stored locally per machine.

### 5.3 Orderly Quit & Running Session Cleanup
- On Quit:
  1. Synchronously flushes any pending unsaved workspace edits to disk (guaranteeing zero silent data loss).
  2. Gracefully terminates live embedded Terminal shell process trees and closes live Browser sessions.
  3. Releases the single-instance workspace lock cleanly.

---

## 6. Concrete Examples & Edge Cases

- **Example 1 (Multi-Monitor Summon):** User is typing in Cursor on Monitor 2 (right display), moves mouse onto Monitor 1 (left display), and presses `⌃Space`. Summon opens instantaneously covering Monitor 1's usable work area. User clicks a Snippet card → Summon copies text, hides instantaneously (`0 ms`), verifies Cursor is frontmost on Monitor 2, and auto-pastes into Cursor's active input.
- **Example 2 (Nested `Escape`):** User opens Card Editor → types `@` to open the Mention Picker → presses `Escape` (Mention Picker closes; Card Editor remains open with `@` intact) → presses `Escape` again (Card Editor saves & closes; Canvas stays open) → presses `Escape` a third time (Canvas hides; focus returns to previous app).
- **Example 3 (`Escape` Inside Vim in Terminal Card):** User has a Terminal card with mini-terminal visible on the canvas, clicks inside the terminal, runs `vim notes.md`, enters Insert mode, and presses `Escape`. Vim exits Insert mode; Summon does **not** close. User clicks empty canvas backdrop (or clicks out of the terminal and presses `Escape`) to hide Summon—the `vim` session stays alive in the background.
- **Example 4 (Rapid Toggle During Auto-Paste):** User clicks a Snippet card (triggering instant hide + Auto-Paste), immediately realizes they wanted a second card and presses `⌃Space` 40 ms later. The pending Auto-Paste and previous-app focus restore are cancelled; Summon remains open cleanly.
- **Example 5 (Settings Window Open):** User opens **Settings** from the overlay HUD pill. The Settings window opens cleanly above the overlay and receives keyboard input (e.g., recording a new shortcut or typing a custom theme name) without Summon hiding itself.

---

## 7. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-OLF-01` | Expanded Browser card behavior on profile switch | Resolved | Automatically minimize when switching profiles while keeping its live session running in the background; switching back shows the pulsing running badge for instant re-expansion. |
| `OQ-OLF-02` | First-launch shortcut onboarding hint | Resolved | Display a calm, dismissible shortcut hint in the empty first-run canvas state until dismissed or the first card is created. |

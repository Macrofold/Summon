# Feature Spec: Hold-to-Peek Ghost Mode & Individual Card Tear-Off Pinning

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows; physical desktop focus & elevated-app click-through verification tracked in [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** **Pro** *(with non-destructive downgrade guarantees; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md), [Spatial Canvas & Layout](./spatial-canvas-and-layout.md), [Themes & Theme Studio](../appearance/themes-and-theme-studio.md), [Accessibility & Performance](../platform/accessibility-and-performance.md), [Timer Cards](../cards/timer-cards.md), [Scratchpad & Reference Cards](../cards/scratchpad-and-reference-cards.md), [AI Task Cards](../ai/ai-task-cards.md), [AI Quick Chat Cards](../ai/ai-quick-chat-cards.md), [Terminal Cards](../cards/terminal-cards.md), [Browser Cards](../cards/browser-cards.md)
- **Related Research:** [Community Workflow Research §3.4 (`550 ms` Hold-to-Peek Ergonomics)](../../research/desktop-agent-and-hud-workflows.md#34-finding-8--hold-to-peek-threshold-ergonomics-on-shared-hotkeys)

## Maintained records

- Technical Design: [Wave 1: Shared Polymorphic Schema & Flow Multipliers](../../projects/composable-foundation-and-wave1-design.md)
- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP08a`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) *(`OQ-FLOW-01`–`02` resolved)*

---

## 1. Purpose & Motivation

Two lightweight interaction modes dramatically multiply the daily value of every card on a Summon board without adding visual clutter:

1. **Hold-to-Peek Ghost Mode:** Sometimes you don't want to click anything—you just want a 0.5-second glance at a Vim/Git cheat sheet, your Top-3 Checklist, a Focus Timer, or whether your dev-server Terminal badge is still pulsing green/blue. Holding a shortcut flashes the canvas instantly and releasing vanishes it with zero clicks and zero focus disruption.
2. **Individual Card Tear-Off Pinning:** Sometimes you want **one specific card**—a Pomodoro timer, Zoom call talking points, a live mini-Terminal watching test logs, a localhost preview Browser, a Color Palette, or a Checklist—to stay floating above your workspace while the rest of the canvas disappears out of the way.

Both capabilities are **100% Mac App Store sandbox safe** and work identically across macOS (App Store & Direct) and Windows Direct.

---

## 2. Hold-to-Peek Ghost Mode

### 2.1 Trigger Modes (Enabled by Default on `⌃Space` / `Ctrl+Space`, Configurable in Settings → Shortcut)
> **Ergonomic Grounding ([Research §3.4](../../research/desktop-agent-and-hud-workflows.md#34-finding-8--hold-to-peek-threshold-ergonomics-on-shared-hotkeys)):** Unhurried normal two-key taps (`Ctrl+Space`) frequently last `200–320 ms`, making a `300 ms` threshold prone to accidental dismissal. A **`550 ms` (`0.55 s`)** threshold cleanly separates normal tap-to-open invocations from intentional hold-to-peek glances.

1. **Press-and-Hold on Main Summon Shortcut *(Enabled by Default)*:**
   - When the Summon overlay is **closed**, pressing `⌃Space` (macOS) / `Ctrl+Space` (Windows) reveals the overlay immediately (`< 150 ms`) without stealing focus from the active app while OS key-repeat events on the held shortcut are ignored:
     - **Normal Tap (`< 550 ms`):** Releasing within `550 ms` keeps the overlay open as a normal interactive Summon session.
     - **Intentional Hold (`≥ 550 ms`):** Continuing to hold past **`550 ms`** transitions the visible overlay into **Peek Mode** (showing a calm `"Peeking · release to hide"` pill in the top HUD right at the `550 ms` mark); releasing the keys hides the overlay immediately.
   - **Pressing Shortcut While Already Open:** Pressing `⌃Space` / `Ctrl+Space` while the Summon overlay is already open dismisses the overlay immediately on key-down without entering Peek Mode.
   - **Settings Controls:** Users can adjust the hold threshold (`350 ms`–`1,000 ms`, default `550 ms`) or toggle `"Hold summon shortcut to peek"` OFF if they want tap-only behavior.
2. **Optional Dedicated Peek Shortcut:** Users may also record a separate dedicated global Peek hotkey (e.g., `⌥Space` on macOS / `Alt+Space` on Windows) that enters Peek Mode instantaneously (`0 ms` threshold) on key-down and hides on key-up.

### 2.2 Exact Behavioral Contract While Peeking
- **Zero Focus Theft:** Hold-to-Peek MUST **never** steal keyboard focus from the underlying application! If the user is typing in VS Code, Cursor, Zoom, or Figma and holds the Peek shortcut for 1 second, releasing returns them instantaneously to the exact cursor caret with zero flash or focus-bounce.
- **Speed & Visual Clarity:**
  - Opens in `< 100 ms` (`0 ms` under Reduce Motion) on the monitor containing the cursor, using a crisp restrained fade (`90 ms` in / `90 ms` out).
  - Applies the user's active profile (including [Context-Aware Auto-Profile Switching](./context-switching-zones-and-quick-jump.md#2-context-aware-auto-profile-switching) so holding Peek over Figma flashes your Figma shortcut cheat sheet automatically!).
  - Displays a tiny calm pill in the top HUD: **`Peeking · release to hide`** (and hides interactive popovers/modals cleanly).
- **Optional "Lock Open While Peeking" Escape Hatch:** If the user realizes mid-peek that they *do* want to click a card or edit something, clicking any card (or pressing `Tab`) seamlessly promotes the Peek session into a normal interactive Summon session so releasing the keys does **not** close Summon mid-click!
- **Key-Release Safety:** If OS focus changes unexpectedly or a key-up event is missed, pressing `Esc` or tapping the normal Summon hotkey cleans up immediately—Summon can never get stuck in Peek mode.

---

## 3. Individual Card Tear-Off Pinning

### 3.1 How a User Pins or Unpins a Card
Any single card on the canvas can be pinned independently onto the desktop via:
- Clicking the subtle **Pin (`📌`)** button revealed on hover in the top-right corner of the card tile (beside Edit `✎`),
- Clicking **Pin Card** in the Master List row context menu, Quick-Jump (`⌘K`/`Ctrl+K`), or Shared Card Editor header, OR
- Running a **Pin / Unpin Card** step inside a [Macro](../cards/launcher-and-macro-cards.md#32-supported-step-types-inside-a-macro).

Clicking **Unpin** (on the pinned card's hover chrome, on the main canvas card, in the Menu Bar / System Tray **"Pinned Cards"** submenu, or via **"Unpin All"**) returns the card seamlessly to canvas-only mode without deleting or altering it.

### 3.2 Pinned Floating Window Behavior
When Card `X` is pinned:
1. **Independent Always-On-Top Floating Panel:**
   - Card `X` renders in its own borderless, theme-harmonious floating window staying above standard windows, full-screen Spaces (macOS `.canJoinAllSpaces` / `.fullScreenAuxiliary`), and Windows Virtual Desktops—**even after the Summon overlay hides!**
   - **Overlay Sync:** When the user pins a card while the overlay is open, Summon optionally keeps the overlay open (or offers a subtle `"Hide canvas"` action) so the user can pin 1 or 2 cards cleanly; the original card slot on the main canvas displays a calm **`Pinned`** indicator badge (clicking it focuses/highlights the live pinned window or unpins it—never rendering confusing duplicate interactive controls simultaneously!).
2. **Independent Pinned Geometry:**
   - A pinned card starts at its canvas position and size (or its remembered `pinnedFrame` if previously pinned, clamped non-destructively to the active monitor's usable bounds).
   - Dragging its header strip moves it anywhere on any display; dragging any of its 8 outer edges/corners resizes it freely (`Shift`-to-grid optional).
   - Moving or resizing a pinned card updates `pinnedFrame` **without corrupting** its tidy layout position on the main canvas!
3. **Per-Pinned-Card Hover Controls (Serene When Untouched):**
   - When the mouse is *not* over a pinned card, chrome stays ultra-clean (zero cluttered title bars!).
   - Hovering the top edge reveals a compact floating control strip:
     - **Opacity Slider (`30%`–`100%`, default `95%`):** Dial a talking-points cheat sheet or timer down to subtle semi-transparent glass over a Zoom call or IDE! *(Under OS Reduce Transparency, enforces a legible minimum floor of `85%` opacity.)*
     - **Click-Through Ghost Lock (`👻` / Lock icon):** Makes the pinned card **completely click-through** so pointer clicks pass straight into the app underneath (ideal for a reference diagram, timer, or script overlaid over a canvas/editor!).
       - **Un-locking Click-Through:** Holding **`Option` (macOS) / `Alt` (Windows)** while hovering over a click-through pinned card temporarily restores pointer interaction so the user can turn Click-Through OFF, adjust opacity, move, or unpin it—and every click-through card is ALSO always controllable from the Menu Bar / System Tray **"Pinned Cards"** menu (`Unlock Click-Through` / `Unpin`) so no card can ever become unreachable!
     - **Unpin (`×` / Filled Pin icon):** Closes the pinned floating window cleanly.
4. **Live Bidirectional State Sync:**
   - Checking a box on a pinned **Checklist**, typing in a pinned **Scratchpad**, starting/pausing a pinned **Focus Timer**, interacting with a pinned **Terminal** or **Browser**, or clicking a pinned **Snippet** or **Color Swatch** updates Summon's canonical workspace state instantaneously (saving asynchronously and syncing via Personal Cloud Sync identically to canvas edits!).
   - If the user deletes a pinned card (or deletes its Profile), its pinned window closes cleanly immediately.

### 3.3 Card-Type Behavior When Pinned

| Card Type | Pinned Window Behavior |
| --- | --- |
| **Scratchpad** | Rich-Markdown note (live editable when unlocked; accident-proof cheat sheet when `🔒` Locked)—ideal over Zoom, Figma, or IDEs. |
| **Reference** | Clickable **Color Swatch Palette** or aspect-fit **Zoomable Reference Image**. |
| **Focus Timer** | Live ticking countdown/Pomodoro/stopwatch with inline Start/Pause/Reset. |
| **Checklist** | Live interactive checkboxes + 1-click Reset. |
| **Snippet** | Compact clickable floating button (clicking copies/auto-pastes without summoning the full canvas!). |
| **Terminal** *(Direct / Windows)* | Hosts the exact live interactive PTY terminal seamlessly (no shell restart or scrollback loss!)—click inside to type, drag edges to resize. |
| **Browser** *(Direct / App Store)* | Floats the live expanded browser window with compact toolbar & persistent cookies. |
| **File Board** | Floating persistent staging board across Spaces/apps—drag files or screenshots in and out without even pressing `⌃Space`! |
| **AI Task** | Floats either the compact status/run button OR the expanded **Task Result & Chat Window** alongside your work. |
| **AI Quick Chat** *(Direct / Windows)* | Floats the self-contained resizable interactive agent terminal window side-by-side with your IDE or browser! |
| **Launcher / Macro** | Compact tactile 1-click floating button (triggering Inline Merge-Tag Fillers anchored cleanly beside the pinned card if needed). |

### 3.4 Multi-Pin Cap & Profile Rules
- Users may pin up to **`6` cards simultaneously** across any profiles (prevents accidentally spawning dozens of always-on-top windows; attempting a 7th shows a calm notice `"Maximum 6 pinned cards reached — unpin one first"`).
- **Pins Persist Across Profile Switches:** Pinning `@CallTalkingPoints` from your `"Meetings"` profile and switching Summon to `"Engineering"` keeps `@CallTalkingPoints` floating smoothly.
- **Session Lifetime on App Quit:** Configurable in **Settings → General**: `"Restore pinned cards on relaunch"` (default **ON** for Scratchpad/Reference/Checklist/File Board/Snippet pins; running Terminals/AI Sessions/Timers follow their normal relaunch rules).
- **Escape Key Isolation:** Pressing `Esc` in your IDE or browser NEVER accidentally unpins a Tear-Off Pinned card! (Only explicit Unpin, Menu Bar → Unpin All, or deleting the card unpins it.)

---

## 4. Data Classification, Sync & Export

- **Strictly Machine-Local (Never Synced or Exported):** Currently active pinned window state (`isPinned`), `pinnedFrame`, per-pinned-card opacity, Click-Through Ghost Lock state, and Hold-to-Peek hotkey settings (pinned desktop geometry is tightly coupled to the current monitor setup and task in progress).

---

## 5. Concrete Worked Examples & Edge Cases

- **Example 1 (Zoom Call Teleprompter Without Looking Away From Camera):** User places a Reference card `"Demo Talking Points"` right below their MacBook webcam, clicks **Pin (`📌`)**, lowers opacity to `70%`, and toggles **Click-Through** ON. During the screen share/call, they read naturally near the lens while clicking Zoom controls cleanly behind it. After the call, they hold `Option`, hover the card, and click **Unpin**.
- **Example 2 (`550 ms` Cheat Sheet Peek Over Blender/Vim):** User is editing code in Neovim, forgets a split-pane command, holds `⌃Space` for slightly over half a second to flash their locked `"Vim Cheat Sheet"` Scratchpad card, reads `Ctrl+w v`, and releases `⌃Space`—their Neovim cursor never even blinked.
- **Example 3 (Pinned Live Dev Server Log + File Board):** Developer pins their `"API Logs"` Terminal card in the bottom-right of Monitor 2 while coding on Monitor 1—zero terminal-window hunting and zero restart when unpinning later.
- **Example 4 (OS Reduce Transparency Enabled):** User has a pinned card set to `50%` opacity and turns on macOS/Windows Reduce Transparency. Summon immediately lifts the pinned card's surface opacity to a legible opaque minimum (`≥ 85%`) so text never becomes unreadable over cluttered backgrounds.

---

## 6. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-FLOW-01` | Exact modifier-hold detection to unlock a Click-Through pinned card across macOS and Windows | **Resolved** | macOS uses `NSEvent` `.flagsChanged`/`.mouseMoved` monitors toggling `panel.ignoresMouseEvents` while `Option` is held over the panel; Windows uses Win32 `WS_EX_TRANSPARENT` + `GetAsyncKeyState(VK_MENU)` via `koffi` (bypassing UIPI `setIgnoreMouseEvents` limits), backed by the Menu Bar / Tray `Pinned Cards` menu ([Wave 1 Design §5](../../projects/composable-foundation-and-wave1-design.md#5-individual-card-tear-off-pinning-exp08a--resolves-oq-flow-01--oq-flow-02)). |
| `OQ-FLOW-02` | Screen-sharing privacy option for Pinned Cards (`"Hide pinned cards from screen capture/sharing"`) | **Resolved** | Included per pinned card via `NSWindow.SharingType.none` (macOS) and `BrowserWindow.setContentProtection(true)` / `WDA_EXCLUDEFROMCAPTURE` (Windows) ([Wave 1 Design §5](../../projects/composable-foundation-and-wave1-design.md#5-individual-card-tear-off-pinning-exp08a--resolves-oq-flow-01--oq-flow-02)). |

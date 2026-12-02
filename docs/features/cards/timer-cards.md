# Feature Spec: Focus Timer, Pomodoro & Stopwatch Cards

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Target Specification *(Proposed — not yet implemented; see [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** **Pro** *(with non-destructive downgrade guarantees; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md), [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md), [Launcher & Macro Cards](./launcher-and-macro-cards.md), [Composable Card Outputs & Token Metrics](../composition/composable-outputs-and-token-metrics.md)

## Maintained records

- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP05`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) (`OQ-CARD-*`)

---

## 1. Purpose & Motivation

Knowledge workers, visual/ADHD thinkers, writers, consultants, and developers frequently run focus sprints (Pomodoro), time-boxed debugging sessions, meeting countdowns, or billable-work stopwatches. Dedicated timer apps either live buried behind other windows or clutter the menu bar with ungrouped numbers.

A **Focus Timer Card** (`cardType = timer`) sits naturally on any Summon profile—showing live remaining/elapsed time on a calm theme-matched dial or bar, staying active silently across overlay dismissals and profile switches, and pairing seamlessly with **Tear-Off Pinning** so a subtle floating timer can ride unobtrusively above your work while you focus.

---

## 2. Timer Modes & Configuration

Every Timer card supports three explicit modes (selectable in the Shared Card Editor):

| Mode | Configuration Fields | Primary Behavior |
| --- | --- | --- |
| **1. Pomodoro (`pomodoro` — Default)** | Work duration (`25 min` default, `1–120 min`), Short Break (`5 min`, `1–60 min`), Long Break (`15 min`, `1–60 min`), Cycles before Long Break (`4` default, `1–10`), `Auto-advance breaks` toggle *(default OFF — waits calmly for click to start next phase)*. | Tracks current phase (`Work`, `Short Break`, `Long Break`) and completed cycle count (`Cycle 2 of 4`), advancing cleanly through sessions. |
| **2. Countdown (`countdown`)** | Target duration (`hours : minutes : seconds`, e.g., `15:00` or `01:00:00`), optional `Repeat automatically` toggle *(default OFF)*. | Counts down smoothly to `00:00` and signals completion. |
| **3. Stopwatch (`stopwatch`)** | Optional `Target Goal` duration (for gentle progress ring fill, optional). | Counts upward from `00:00` with Pause/Resume and Reset—ideal for client billing, meetings, or tracking deep-work blocks. |

### Optional Completion Actions
Configured per Timer card (all opt-in, default calm and non-intrusive):
- **Subtle Sound Chime:** Built-in gentle tonal chime (`Off`, `Soft Bell` [default], `Warm Wood`, `Subtle Pulse`) respecting OS silent / Do Not Disturb preferences.
- **Non-Activating Completion Banner:** Slim theme-matched floating pill (`"Focus Sprint complete — Start 5m Break"`) anchored briefly at the bottom-center of the active display without stealing keyboard focus from the user's current app!
- **Optional Chained Action on Complete:** Optionally reference a same-profile `@LauncherCard` or `@MacroCard` (e.g., triggering an Apple Shortcut to turn off Focus mode when a sprint finishes).

---

## 3. On-Canvas & Pinned Interaction

### 3.1 Canvas Tile Presentation
- **Top-Left Badge:** Timer icon (`timer`), **pulsating softly with the user's configured Running Glow Color** whenever the timer is actively ticking (both on the canvas card and in its Master List row—steady halo under Reduce Motion).
- **Primary Visual Body (Adaptive to Card Size):**
  - *Compact Card (`< 160 × 100` pt):* Crisp tabular-numeral readout (`24:18`) + slim bottom accent progress bar; clicking the card toggles Start/Pause.
  - *Standard / Larger Card (`≥ 160 × 100` pt):* Card title, phase pill (`Work · 2/4`), crisp tabular-numeral countdown/elapsed display with subtle circular or horizontal progress indicator, and clean inline controls: **`Start / Pause`**, **`Reset`**, and (in Pomodoro mode) **`Skip Phase`**.
- **Top-Right Hover Controls:** **Pin (`📌`)** (1-click Tear-Off Pinning for floating focus sprints!) and **Edit (`✎`)**.
- **Click vs. Drag:** Clicking Start/Pause/Reset/Skip operates the timer immediately without dismissing Summon; dragging anywhere outside the inline buttons (or the header strip) repositions the card cleanly.

### 3.2 Background Persistence & Accuracy
- **Monotonic Wall-Clock Accuracy:** Running timers compute elapsed/remaining time from monotonic timestamps (never drifting across macOS/Windows system sleep or low-power mode!).
- **Survives Overlay Dismiss & Profile Switch:** Hiding Summon or switching to another Profile NEVER pauses a running timer. Switching back shows the exact live remaining time and pulsing badge immediately.
- **Behavior on App Quit & Relaunch:**
  - Running **Countdown / Pomodoro** timers pause cleanly on quit (or resume from elapsed wall-clock time if the user enables `"Keep timers running across relaunch"`—default: **pause cleanly on quit** so reopening Summon the next morning never fires stale overnight alarms!).
  - **Stopwatch** elapsed time is preserved locally across relaunch until explicitly Reset.

---

## 4. Composable `@` Output

Referencing `@WorkTimer` inside a Snippet or Scratchpad template emits a clean formatted string based on the chip's format option:
- **`Elapsed`:** e.g., `42m 15s` (or `00:42:15`)
- **`Remaining`:** e.g., `12:40 remaining`
- **`Summary`:** e.g., `Work Sprint — 2/4 Pomodoros completed (50m logged)`

Useful for end-of-day standups, client time logs, and session summaries!

---

## 5. Data Classification, Sync & Export

- **Portable Workspace Data (Synced & Exported):** Mode (`pomodoro` / `countdown` / `stopwatch`), configured durations, cycle count, sound chime choice, auto-advance preference, and optional completion action reference.
- **Strictly Local (Never Synced or Exported):** Live ticking state (`running` / `paused`), live remaining/elapsed seconds, and current session cycle counter (so starting a 25-minute timer on your laptop does not randomly start chiming on your unattended desktop Mac!).

---

## 6. Concrete Worked Examples & Edge Cases

- **Example 1 (ADHD / Visual Thinker Pinned Focus Sprint):** User summons Summon, starts their `"Deep Focus (25m)"` Pomodoro card, and clicks **Pin (`📌`)**. Summon hides; only the clean frosted timer card stays floating at 70% opacity in the corner of their screen. When `00:00` arrives, a gentle chime plays and the pinned card updates to `"Break Ready — 5:00"` with a 1-click **Start Break** button—never ripping focus away from what they are typing.
- **Example 2 (Developer Macro Integration):** `"Start Sprint"` Macro card runs `@ResetTop3Checklist` + starts `@DeepFocusTimer` + switches to `"Coding"` profile.
- **Example 3 (Laptop Sleeps Mid-Countdown):** User starts a 25-minute timer at 2:00 PM, closes their laptop lid at 2:10 PM, and reopens it at 2:40 PM. Summon detects that the timer expired while asleep, displays `"Sprint finished while away"` calmly on the card (without blaring a delayed chime if more than 2 minutes overdue), and lets the user start the next phase or reset.

---

## 7. Open Questions & Needs-Design Items

| ID | Topic | Status | Recommended Default / Notes |
| --- | --- | --- | --- |
| `OQ-CARD-07` | Optional subtle Menu Bar / System Tray countdown badge when a Timer card is actively running | Open | Off by default to keep the Menu Bar serene; add an opt-in Settings toggle `"Show active timer countdown in Menu Bar / Tray"` as polish if users request it. |

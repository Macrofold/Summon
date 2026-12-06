# Feature Spec: Accessibility, Responsiveness & Performance Budgets

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification
- **Last Updated:** `2026-12-04 00:56 EST`
- **Related Specs:** [Overlay Lifecycle & Focus](./overlay-lifecycle-and-focus.md), [Themes & Theme Studio](../appearance/themes-and-theme-studio.md), [Snippet Cards & Composition](../cards/snippet-cards-and-composition.md)

---

## 1. Purpose & Motivation

Summon is a high-frequency tool invoked dozens or hundreds of times per day. It must feel instantaneous even with thousands of cards, remain effortless to operate entirely from the keyboard, and honor every OS accessibility preference automatically on both macOS and Windows.

---

## 2. Accessibility Requirements

### 2.1 Full Keyboard-Only Operation
Every primary workflow MUST be operable without a mouse or trackpad:
- **Overlay Navigation:** `Tab` / `Shift+Tab` traverses interactive cards, Master List rows, editor controls, and HUD buttons in a logical, predictable order.
- **Card Activation:** Pressing `Enter` or `Space` on a focused card triggers its primary action (Copy/Auto-Paste for Snippet, Run command if idle for Terminal, Expand for Browser)—except when keyboard focus is inside an interactive embedded Terminal, where all keys pass through to the PTY.
- **Card Type Picker:** Opens with search input focused; `←`/`→`/`↑`/`↓` navigates options; `Enter` creates the highlighted card type; `Esc` cancels.
- **`@` Mention Picker:** Opens cleanly inline; `↑`/`↓` moves selection; `Enter` (or `Tab`) inserts the selected reference; `Esc` closes the picker without discarding text.
- **Profile Switcher & Master List:** Fully navigable via arrow keys, search typing, `Enter`, and `Esc`.

### 2.2 Screen Reader & Assistive Semantics
- Every canvas card exposes an accessible label combining its title, card type, running status (if Terminal/Browser is active), and description (if present), plus an explicit hint explaining what activating it does.
- Cards expose named accessibility actions matching their visual controls:
  - Primary action (`Copy card` / `Run terminal command` / `Open browser`),
  - `Edit card`,
  - `Hide dedicated card`,
  - `Open in default system browser` (for Browser cards).
- Hover descriptions also appear when a card receives keyboard focus so keyboard-only users can inspect card descriptions without hovering a pointer.
- Custom visual controls (e.g., color presets, theme tiles, surface effect pickers, icon picker cells, zoom controls) expose clear text names and selected state.

### 2.3 OS Visual Accessibility Preferences (Live Reactivity)
Summon MUST observe and adapt immediately (without requiring a restart) to:

| OS Setting | macOS Control | Windows Control | Required Summon Behavior |
| --- | --- | --- | --- |
| **Reduce Motion** | Accessibility → Display → Reduce motion | Accessibility → Visual effects → Animation effects (Off) | Overlay fade-in/out becomes instant (`0 ms`); drag/hover spring animations disabled; pulsating glow animation switches to a steady, calm static glow ring. |
| **Reduce Transparency** | Accessibility → Display → Reduce transparency | Accessibility → Visual effects → Transparency effects (Off) | Disables live desktop backdrop blur and translucent glass materials; renders solid high-legibility backdrop scrims and opaque panel surfaces; displays an informational notice in Theme Studio explaining why live blur is paused. |
| **Increase Contrast / High Contrast** | Accessibility → Display → Increase contrast | Accessibility → Contrast themes | Strengthens card/panel hairline borders, renders opaque high-contrast backgrounds, and emphasizes focus outlines on top of the active Summon theme; never drops below WCAG 2.1 AA contrast ratios. |
| **System Dark / Light Mode** | Appearance → Auto / Light / Dark | Personalization → Colors → Light / Dark | When Summon's Appearance Mode is set to **System**, Summon updates live immediately on OS theme change. |

### 2.4 Reading Text Scale
- Configurable in **Settings → General → Reading & Accessibility** with three presets:
  - **Standard** (`1.0×`)
  - **Large** (`1.18×`)
  - **Extra Large** (`1.36×`)
- Scales readable text across the Card Editor, Master List, `@` Mention Picker results, Hover Descriptions, and Settings **without altering saved card dimensions or spatial layout positions on the canvas**.

### 2.5 Color Contrast Guarantees
- All **27 built-in themes** (9 Lumen Design System themes + 18 Classic themes) MUST pass **WCAG 2.1 AA** contrast ratios (`≥ 4.5:1` for primary body text on panels/inputs, `≥ 3:1` for large text and UI boundaries) in **both Light and Dark modes**.
- All **10 curated card color presets** (`Porcelain` through `Forest`) pass WCAG AA text contrast between background and foreground colors.
- When a user selects custom card background/foreground hex colors whose contrast ratio falls below `4.5:1`, the Card Editor displays an honest, non-blocking **Low Contrast** indicator (showing the ratio) without preventing the user from choosing their preferred color.

---

## 3. Performance & Scale Budgets

All budgets apply to the **reference large-workspace benchmark**: **3,000 cards** in the active profile (with **150 visible dedicated cards** on the canvas, long multiline bodies, and multiple inactive profiles).

| Operation | Target Budget | Behavioral Requirement |
| --- | --- | --- |
| **Overlay Summon & Dismiss** | Instant (`0 ms` transition, `< 150 ms` end-to-end budget) | Instant reveal & dismiss (zero alpha fade frames, skipping 12+ full-screen WindowServer behind-window backdrop-blur compositing frames per toggle); heavy widgets (embedded browser views, inactive terminal shells) initialize lazily and NEVER block frame 1. Repeat opens on the same screen skip redundant full-tree redraws, and dismiss cleanup runs after `orderOut`. |
| **Card Hover, Action Overlay & Tooltips** | Instant (`0 ms`, zero fade) | Hover action overlays, instant custom tooltips, top card focus hairlines, and card description popovers appear and disappear instantaneously (`0 ms`) with no fade animations, and are strictly keyed by target ID so they never slide across neighbor cards or controls. |
| **Warm `@` Search Keystroke (3,000 cards)** | `< 100 ms` (stretch: `< 15 ms`) | Zero visible typing lag while filtering 3,000 cards by Title, Description, and Literal Content. |
| **Cold `@` Search (incl. index build, 3,000 cards)** | `< 150 ms` | First search after switching into a 3,000-card profile remains snappy. |
| **Profile Switch** | `< 200 ms` | Never blocks UI interaction on disk I/O; persistence flushes asynchronously and label-image thumbnails pre-warm off `@MainActor`. |
| **60/120 Hz Drag, Resize & Shift-Grid Guides** | Frame-rate smooth (`< 8 ms/frame`) | Moving or resizing one card, or toggling Shift-grid guides, MUST NOT cause unrelated canvas cards to visibly stutter or re-render sluggishly. |
| **Nested Reference Resolution (`> 1 MB` output)** | Non-blocking + cancellable | Runs without freezing the UI; protected by a **50 MB** expanded UTF-8 safety ceiling against exponential DAG explosions. |
| **Cards Dropdown & List Scrolling (3,000 rows)** | Virtualized, smooth scrolling | Only visible rows are rendered; search and filtering remain responsive across thousands of cards. |
| **Image Thumbnail Memory & Decoding** | Bounded cache + strictly off-main-actor | Imported label images are downsampled on import (`≤ 1024 px` max side) off `@MainActor`, pre-warmed asynchronously on boot/profile switch, and served from a bounded in-memory thumbnail cache (`≤ 48 MB` / `≤ 256` entries) via `cachedThumbnailOrLoadAsync` so UI rendering never touches disk or exhausts RAM. |

### 3.1 Strict UI-Thread vs. Background-Worker Isolation

The user-facing UI experience is Summon's #1 non-negotiable priority. Every feature across macOS and Windows MUST enforce a hard boundary between the **UI thread** (painting, hit-testing, input, and O(1) in-memory state reads) and **background workers** (all disk I/O, SQLite, image decoding, networking, subprocesses, and PTY streams):

| Subsystem | UI Thread (`@MainActor` / Renderer) | Dedicated Background Worker (macOS / Windows) |
| --- | --- | --- |
| **Workspace Persistence & SQLite** | Marks dirty flags and snapshots in-memory state only | `com.summon.sqlite.writer` serial GCD queue & `Task.detached` (macOS) / Electron Main Process `node:sqlite` (Windows) |
| **Image Imports & Thumbnail Decoding** | Memory-cache lookup (`cachedThumbnailOrLoadAsync`); zero `Data(contentsOf:)` or `ImageIO` in SwiftUI `body` | `com.summon.image.decode` concurrent queue, `AIChatImageThumbnailCache`, `Task.detached` imports (macOS) / Electron Main Process `imageAssetStore.ts` (Windows) |
| **AI CLI Harnesses & Direct LLM Streams** | Receives coalesced (`~25 ms`) state updates and paints pure SwiftUI/React views | Detached POSIX `Darwin.read` pipe threads (`ProcessGroupCLIRunner`) + `URLSession` (macOS) / Electron Main Process `child_process` + `fetch` (Windows) |
| **Git Worktrees & CLI Detection** | Displays progress badge and receives final branch/registry snapshot | `Task.detached` (`GitWorktreeManager`, `AIAgentRegistry`) (macOS) / Electron Main Process `execFile` (Windows) |
| **Embedded Terminals (PTY)** | Renders terminal buffer and forwards keystrokes | `SwiftTerm` background I/O threads (macOS Direct) / Electron Main Process `node-pty` (Windows) |
| **Cloud Sync & Workspace Export** | Reads sync status pill and displays errors/toasts | `SyncCoordinator` async background tasks & `URLSession` (macOS) / Electron Main Process `SyncCoordinator` (Windows) |
| **File Board Staging & Token Counting** | Updates card badges asynchronously when background work finishes | `Task.detached` (`FileBoardCardBodyView`, `TokenEstimator`) (macOS) / Electron Main Process + debounced IPC (Windows) |

Additional anti-regression invariants:
- **Bounded GPU & native view cost per card:** Repeated canvas cards and hover popovers MUST NOT allocate per-item live behind-window blur layers (`NSVisualEffectView`) or multiple per-edge native subviews; use hardware path shadows on simple background shapes and one unified perimeter resize view per resizable surface.
- **Zero-allocation UI hot paths:** Memoize repeated UI lookups (such as SF Symbol availability and hex color/luminance parsing) in bounded O(1) caches, pass per-item focus/copy booleans down from layer containers, and guard `@Observable` resets with equality checks so unchanged state never triggers redundant card re-evaluations.
- **Spatial stability:** Never silently reorder UI grids, lists, or controls based on recency without explicit user intent; use in-place indicators (such as a `"Recent"` badge) instead so spatial memory holds.

---

## 4. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-AP-01` | Windows High Contrast Mode treatment | Resolved | Automatically strengthen border weights, opaque backgrounds, and high-contrast focus outlines on top of the active Summon theme when Windows Contrast Themes are enabled. |

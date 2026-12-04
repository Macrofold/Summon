---
name: summon-performance
description: >-
  Read before planning, implementing or reviewing executable behavior or runtime data flow in
  Summon, including persistence, search, overlay rendering, blur/materials and scripts; exclude
  prose-only edits.
---

# Bound work and preserve Summon's instant feel

**Non-negotiable #1 priority: what the user sees and touches comes first.** Everything visible on screen—summoning/dismissing the overlay (`0 ms` instant open/close), hovering between cards (`0 ms`, zero fade), clicking actions, dragging/resizing (60/120 Hz), `@` search (`< 100 ms` across 3,000 cards), and profile switching (`< 200 ms`)—MUST feel instantaneous. Background work is fine only when it is strictly isolated off the UI thread and NEVER causes hitching, blur stalls, or redraw lag in the live interface.

## Strict UI-Thread vs. Background-Worker Architecture (Mandatory)

**Rule #1 of Summon engineering:** The UI thread (`@MainActor` on macOS, the Electron Renderer process on Windows) exists ONLY for layout, painting, input handling, and O(1) in-memory state reads/writes. **NEVER run blocking disk I/O, `fsync`, SQLite queries/checkpoints, image decode/re-encode, HTTP/crypto, Git subprocesses, CLI pipes, or PTY I/O on the UI thread.**

| Subsystem | macOS Execution Boundary | Windows Execution Boundary | UI-Thread Rule |
| --- | --- | --- | --- |
| **Workspace & Local Persistence (`store.json`, SQLite, revisions)** | Dedicated serial `com.summon.sqlite.writer` / background `Task.detached` | Electron Main Process (`node:sqlite` + atomic file writes) | Async-only during interactive use; synchronous flush reserved solely for orderly app termination (`applicationWillTerminate`). |
| **Label Images & AI Chat Thumbnails** | `ImageAssetStore` `com.summon.image.decode` concurrent queue + `AIChatImageThumbnailCache` + `Task.detached` for imports | Electron Main Process (`imageAssetStore.ts`) over async IPC | SwiftUI `body` / React render ONLY reads memory cache (`cachedThumbnailOrLoadAsync`) and triggers async off-thread decode on miss; pre-warm active profile on boot/profile switch. |
| **AI CLI Harnesses & Direct LLM Streaming** | Detached POSIX `Darwin.read` pipe threads (`ProcessGroupCLIRunner`) + `URLSession` async bytes; coalesced (`~25 ms`) state updates to `@MainActor` | Electron Main Process `child_process.spawn` + Node `fetch` streams over IPC | Never use `FileHandle.read(upToCount:)` on interactive stdout pipes (it blocks until the full byte count arrives or EOF); always use non-buffering chunk reads (`Darwin.read` / Node stream `data` events). |
| **Git Worktrees, CLI Discovery & `.summon.json` Export** | `Task.detached` (`GitWorktreeManager`, `AIAgentRegistry`, `WorkspaceExchangeViews`) | Electron Main Process (`execFile` / async `fs`) | Strictly off UI thread; publish final lightweight results back to UI state. |
| **Embedded Terminals (PTY)** | `SwiftTerm` background I/O threads (`#if DIRECT_DISTRIBUTION`) | Electron Main Process `node-pty` over IPC | Never block UI thread on PTY read/write or shell spawning. |
| **Cloud Sync (HTTP, TLS, Compression, Diffing)** | `SyncCoordinator` background async tasks + `URLSession` | Electron Main Process `SyncCoordinator` | Never blocks canvas interaction, profile switching, or overlay dismiss. |
| **File Board Staging & Token Estimation** | `Task.detached` (`FileBoardCardBodyView`, `TokenEstimator`) | Electron Main Process + debounced renderer work | Heavy file hashing, copying, and large-prompt analysis run off the critical typing/paint path. |

> Prefer native compiled Swift + off-thread actors/GCD on macOS (which already compiles via LLVM to native ARM64/x86_64 machine code with sub-millisecond search/resolution). Do not introduce Rust/C++ FFI bridges for UI lag—UI stalls come from main-thread I/O or GPU compositing work, not Swift compute speed; consider a shared Rust core only if a future CPU-heavy cross-platform workload (e.g., 50k+ semantic indexing or shared E2EE crypto) clearly justifies FFI complexity.

## Trace the full path before choosing an approach

Before implementing or reviewing runtime behavior, trace one complete operation from user trigger through `CanvasStore`, view invalidation, AppKit/CoreAnimation layers and disk/process I/O:

1. **Enforce the thread boundary above on every new feature and review.**
   - Before merging any code that reads files, calls `ImageIO`, runs `Process`, queries SQLite, or calls `NSFileCoordinator`, verify explicitly that it runs off `@MainActor` (or in Electron Main Process on Windows) and only hops back to the UI thread with minimal immutable view data.
2. **Isolate SwiftUI `@Observable` invalidation and keep hover/reveal feedback instant (`0 ms`).**
   - Keep high-frequency pointer/hover/focus/drag state isolated in dedicated subviews/layers (`OverlayRootView`, `TargetHighlightLayer`, `HoverDescriptionLayer`, `DedicatedCardView`). Pass per-item booleans (e.g., `isFocusedSurface`, `isJustCopied`) down from container layers instead of letting every card observe global `focusedSurface` directly.
   - Guard lifecycle/reset writes with equality checks (`if prop != next { prop = next }`) because `@Observable` notifies observers on every assignment even when values are unchanged.
   - Keep overlay open/close, hover overlays, card description popovers, and tooltips **instant (`0 ms`, zero fade)**—eliminating fade animations on Summon open/close skips 12+ full-screen WindowServer behind-window blur alpha-compositing frames per toggle. Always key hover popovers, tooltips, and highlights by target ID (`ForEach` / `.id`) so switching between adjacent cards or buttons never slides a shared element across neighbors.
   - Defer non-urgent dismissal cleanup/saves until after `orderOut` so closing finishes on frame 0.
3. **Eliminate per-card GPU blur passes, view bloat, and offscreen shadow rasterization.**
   - Never mount per-card `NSVisualEffectView` (or per-hover blur popovers) on repeated canvas items—use live behind-window blur only on the full-screen backdrop and coarse container surfaces (Spatial Zones, Cards Dropdown, Editor, HUD Bar).
   - Keep per-card AppKit views minimal (e.g., one unified `EdgeResizeOverlay` `NSView` per card rather than 8 separate edge views/gestures), and attach card shadows to simple rounded-rectangle background shapes so CoreAnimation uses hardware path shadows instead of offscreen alpha-blurring card text and terminals.
   - Pre-layout and flush transactions while hidden (`alphaValue = 0`) only on initial paint or screen/appearance change—skip redundant `panel.appearance`, `setFrame`, and full-tree `displayIfNeeded()` calls on repeat opens.
   - Update `CABackdropLayer` / `NSVisualEffectView` filter properties only when values actually change.
4. **Preserve O(1) and memoized lookup paths.**
   - Use `CanvasStore`'s existing `cardsById`, `cardIdsByProfile`, `backlinksByTarget` and lazily cached per-profile `searchIndexByProfile`. Memoize repeated UI lookups (such as `SymbolCatalog.isSymbolAvailable`, `ColorPalette` hex/luminance parsing, and `ImageAssetStore` bounded memory thumbnails) in O(1) caches so `body` never touches disk, allocates `NSImage`, or re-runs `pow()` gamma math per hover.
   - Maintain explicit safety bounds (such as `ReferenceResolver`'s 50 MB DAG-explosion budget and `ImageAssetStore`'s pixel-bomb cap) without adding speculative caches where none are needed.
5. **Measure before claiming speedups.**
   - Distinguish source reasoning from measured benchmarks. For changes affecting search, reference expansion or profile switching at scale, run `PerformanceBenchmarkTests` in Release (`-O`) and report actual numbers honestly alongside previous baselines.

See [Accessibility & Performance](../../../docs/features/platform/accessibility-and-performance.md#31-strict-ui-thread-vs-background-worker-isolation) for the canonical performance budgets and full thread-isolation specification. No benchmark run or optimization is required when a change clearly preserves existing performance budgets and review finds no concrete bottleneck.

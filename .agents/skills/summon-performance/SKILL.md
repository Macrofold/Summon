---
name: summon-performance
description: >-
  Read before planning, implementing or reviewing executable behavior or runtime data flow in
  Summon, including persistence, search, overlay rendering, blur/materials and scripts; exclude
  prose-only edits.
---

# Bound work and preserve Summon's instant feel

**Non-negotiable #1 priority: what the user sees and touches comes first.** Everything visible on screen—summoning/dismissing the overlay, hovering between cards, clicking actions, dragging/resizing, and typing—MUST feel instantaneous (`< 150 ms` summon, `0–60 ms` hover feedback, 60/120 Hz drag/resize, `< 100 ms` 3,000-card `@` search, `< 200 ms` profile switch). Background work is fine as long as it is strictly isolated off the UI thread and NEVER introduces hitching, blur stalls, or redraw lag into the live interface.

## Trace the full path before choosing an approach

Before implementing or reviewing runtime behavior, trace one complete operation from user trigger through `CanvasStore`, view invalidation, AppKit/CoreAnimation layers and disk/process I/O:

1. **Keep the UI thread (`@MainActor` / renderer) strictly for painting and input — offload everything else.**
   - Never run synchronous disk writes, `fsync`, SQLite checkpoints, image decoding/sanitization, Cloud Sync HTTP/crypto, Git worktree commands, AI streaming, or full-store JSON encoding on the UI thread during interactive use. Route persistence through `CanvasStorePersistence`'s serial writer queue, network/AI/worktree/PTY work through detached async tasks/actors/worker threads (and Electron main-process/worker threads on Windows), and reserve synchronous flush strictly for orderly Quit (`applicationWillTerminate`).
   - Prefer native compiled Swift + off-thread actors/GCD on macOS (which already compiles via LLVM to native ARM64/x86_64 machine code with sub-millisecond search/resolution). Do not introduce Rust/C++ FFI bridges for UI lag—UI stalls come from main-thread/GPU compositing work, not Swift compute speed; consider a shared Rust core only if a future CPU-heavy cross-platform workload (e.g., 50k+ semantic indexing or shared E2EE crypto) clearly justifies FFI complexity.
2. **Isolate SwiftUI `@Observable` invalidation and keep hover/click feedback instant (`0–60 ms`).**
   - Keep high-frequency pointer/hover/focus/drag state isolated in dedicated subviews/layers (`OverlayRootView`, `TargetHighlightLayer`, `HoverDescriptionLayer`, `DedicatedCardView`). Pass per-item booleans (e.g., `isFocusedSurface`, `isJustCopied`) down from container layers instead of letting every card observe global `focusedSurface` directly.
   - Guard lifecycle/reset writes with equality checks (`if prop != next { prop = next }`) because `@Observable` notifies observers on every assignment even when values are unchanged. Defer dismissal cleanup/saves until after fade-out finishes (`orderOut`) so closing never stutters on frame 0.
   - Keep hover overlays, tooltips, and action cues instant (`0–60 ms`); avoid card-wide `140 ms+` hover animations that drag behind the cursor. Always key hover popovers/highlights by target `card.id` (`ForEach`) with pure opacity transitions so switching between adjacent cards never slides a shared popover across neighbor cards.
3. **Eliminate per-card GPU blur passes, view bloat, and offscreen shadow rasterization.**
   - Never mount per-card `NSVisualEffectView` (or per-hover blur popovers) on repeated canvas items—use live behind-window blur only on the full-screen backdrop and coarse container surfaces (Spatial Zones, Master List, Editor, HUD Bar).
   - Keep per-card AppKit views minimal (e.g., one unified `EdgeResizeOverlay` `NSView` per card rather than 8 separate edge views/gestures), and attach card shadows to simple rounded-rectangle background shapes so CoreAnimation uses hardware path shadows instead of offscreen alpha-blurring card text and terminals.
   - Pre-layout and flush transactions while hidden (`alphaValue = 0`) only on initial paint or screen/appearance change—skip redundant `panel.appearance`, `setFrame`, and full-tree `displayIfNeeded()` calls on repeat opens.
   - Update `CABackdropLayer` / `NSVisualEffectView` filter properties only when values actually change.
4. **Preserve O(1) and memoized lookup paths.**
   - Use `CanvasStore`'s existing `cardsById`, `cardIdsByProfile`, `backlinksByTarget` and lazily cached per-profile `searchIndexByProfile`. Memoize repeated UI lookups (such as `SymbolCatalog.isSymbolAvailable` and `ColorPalette` hex/luminance parsing) in bounded O(1) caches so `body` never allocates `NSImage` or re-runs `pow()` gamma math per hover.
   - Maintain explicit safety bounds (such as `ReferenceResolver`'s 50 MB DAG-explosion budget and `ImageAssetStore`'s pixel-bomb cap) without adding speculative caches where none are needed.
5. **Measure before claiming speedups.**
   - Distinguish source reasoning from measured benchmarks. For changes affecting search, reference expansion or profile switching at scale, run `PerformanceBenchmarkTests` in Release (`-O`) and report actual numbers honestly alongside previous baselines.

No benchmark run or optimization is required when a change clearly preserves existing performance budgets and review finds no concrete bottleneck.

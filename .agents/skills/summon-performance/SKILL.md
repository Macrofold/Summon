---
name: summon-performance
description: >-
  Read before planning, implementing or reviewing executable behavior or runtime data flow in
  Summon, including persistence, search, overlay rendering, blur/materials and scripts; exclude
  prose-only edits.
---

# Bound work and preserve Summon's instant feel

Summon's core UX promise is **instant spatial flow**: `< 150 ms` summon-to-interactive latency, silky 60/120 Hz canvas drag/resize, `< 100 ms` 3,000-card `@` search, and `< 200 ms` profile switching without ever stalling the main thread.

## Trace the full path before choosing an approach

Before implementing or reviewing runtime behavior, trace one complete operation from user trigger through `CanvasStore`, view invalidation, AppKit/CoreAnimation layers and disk/process I/O:

1. **Keep the main actor free of blocking I/O and heavy scans.**
   - Never run synchronous disk writes, `fsync`, image decoding, or full-store JSON encoding on `@MainActor` during interactive editing, dragging, resizing or profile switching. Route persistence through `CanvasStorePersistence`'s serial writer queue and reserve synchronous flush strictly for orderly Quit (`applicationWillTerminate`).
2. **Isolate SwiftUI `@Observable` invalidation.**
   - Keep high-frequency pointer/hover/drag state isolated in dedicated subviews/layers (`OverlayRootView`, `TargetHighlightLayer`, `DedicatedCardView`) so moving the pointer or dragging one card does not re-evaluate 150 unrelated cards or re-layout the Master List.
3. **Avoid CoreAnimation / backdrop blur redraw storms and summon flashes.**
   - Pre-layout and flush transactions cleanly while hidden (`alphaValue = 0`) before fading in the overlay.
   - Update `CABackdropLayer` / `NSVisualEffectView` filter properties only when values actually change; avoid rebuilding view hierarchies or creating fresh blur sublayers on every slider tick or hover event.
4. **Preserve O(1) and cached lookup paths.**
   - Use `CanvasStore`'s existing `cardsById`, `cardIdsByProfile`, `backlinksByTarget` and lazily cached per-profile `searchIndexByProfile`. Avoid linear full-workspace scans inside SwiftUI `body` evaluations or keystroke handlers.
   - Maintain explicit safety bounds (such as `ReferenceResolver`'s 50 MB DAG-explosion budget and `ImageAssetStore`'s pixel-bomb cap) without adding speculative caches where none are needed.
5. **Measure before claiming speedups.**
   - Distinguish source reasoning from measured benchmarks. For changes affecting search, reference expansion or profile switching at scale, run `PerformanceBenchmarkTests` in Release (`-O`) and report actual numbers honestly alongside previous baselines.

No benchmark run or optimization is required when a change clearly preserves existing performance budgets and review finds no concrete bottleneck.

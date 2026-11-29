# Completed macOS v1.0 Foundation Records — 2026

This archive retains concise completion records for major macOS v1.0 capabilities delivered before and during November 2026. Active remaining work and release gates remain in [`docs/maintainers/README.md`](../../README.md).

## `FND01` — Core macOS Floating Spatial Canvas, TextKit 2 Editor & 18 Dual-Mode Themes
- [x] **Completed November 26, 2026.**
  - Delivered core borderless `.nonactivatingPanel` overlay across Spaces/full-screen apps, Carbon `RegisterEventHotKey` global shortcut, freeform 2D canvas with 8-edge resize and Shift-to-grid snapping, Profiles & Master List, TextKit 2 `@` inline reference cards with recursive verbatim expansion and backlinks, HMAC-signed internal clipboard, EXIF/pixel-bomb sanitized `ImageAssetStore`, 18 WCAG 2.1 AA dual-mode themes, and Release `-O` 3,000-card performance benchmarks (`< 11 ms` search, `< 30 ms` profile switch).
  - Canonical owners: [`docs/features/platform/`](../../../features/platform/README.md), [`docs/features/workspace/`](../../../features/workspace/README.md), [`docs/features/cards/snippet-cards-and-composition.md`](../../../features/cards/snippet-cards-and-composition.md).

## `FND02` — Dual Editions (`Summon` vs. `SummonDirect`), Interactive Mini-Terminal & Browser Cards
- [x] **Completed November 27, 2026.**
  - Separated sandboxed Mac App Store `Summon` (`com.summon.app`) from unsandboxed `SummonDirect` (`com.summon.direct`, `#if DIRECT_DISTRIBUTION`) with native Auto-Paste (`⌘V` via `CGEvent`), persistent-cookie `WKWebView` Browser cards (`com.apple.security.network.client`), and live interactive `SwiftTerm` PTY mini-terminals directly on canvas cards (16-color Tokyo Night ANSI palette, `CLICOLOR=1`, frame-driven `TIOCSWINSZ`, uniform 11.5 pt font avoiding `resetFont()` layout glitches, `.darkAqua` + `.overlay` scrollbars).
  - Canonical owners: [`docs/features/cards/terminal-cards.md`](../../../features/cards/terminal-cards.md), [`docs/features/cards/browser-cards.md`](../../../features/cards/browser-cards.md).

## `FND03` — Full Product & Codebase Rename to Summon
- [x] **Completed November 27, 2026.**
  - Renamed directories (`FloatingSnippetCanvas` → `Summon`, `FloatingSnippetCanvasTests` → `SummonTests`), `Summon.xcodeproj`, targets/schemes (`Summon`, `SummonDirect`, `SummonTests`), bundle IDs (`com.summon.app`, `com.summon.direct`, `com.summon.tests`), entitlements, `Info.plist`, clipboard types, hotkey signature (`'SUMN'`), storage folder (`~/Library/Application Support/Summon` with live user data migrated), scripts, App Store metadata and `/Applications/Summon Direct.app`, verifying zero leftover old-name references.

## Subsequent 2026 Deliveries (Tracked in Focused Subsystem Trackers)
- **`THM01` & `THM02` (November 28, 2026):** Optical frosted-glass backdrop blur, independent Light/Dark tint, open-flash fix, hover glow fix, shared Progressive-Disclosure Theme Studio (`My Themes`) and removal of hardcoded green `AccentColor` — recorded in [appearance-and-themes.md](../../appearance-and-themes.md).
- **`STO01` (November 28, 2026):** Unified macOS App Group local storage implementation, `SingleInstanceLock`, `NSFileCoordinator`, unsigned fallback and 4 new unit tests (`STO02` signed verification still open) — recorded in [storage-and-unification.md](../../storage-and-unification.md).

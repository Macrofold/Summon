# Appearance, Blur & Theme Studio Tracker (`THM`)

- **Canonical Spec:** [Themes & Theme Studio](../features/appearance/themes-and-theme-studio.md) · [Accessibility & Performance](../features/platform/accessibility-and-performance.md)
- **Revisitable Policy:** [`RP04`](revisitable-policies.md#rp04--direct-only-optical-cabackdroplayer-blur-vs-public-blur-apis)

## Current Progress

Core macOS appearance work (`THM01`, `THM02`, `THM05`) and Windows Phase W2 visual craft & Theme Studio implementation (`THM04` code & automated tests) are implemented and verified by automated checks (including 18-theme WCAG 2.1 AA Light/Dark contrast audits and 6-preset optical distinctness assertions). Open items are human visual polish sign-off (`THM03`) and physical Windows 10/11 hardware verification & `EXP-W2-BLUR` benchmarking (`THM04`).

## Tasks & Verification Gates

### `THM01` — Backdrop Blur, Independent Light/Dark Tint, Hover Glow & Theme Studio
- [x] **Completed November 28, 2026 (implementation & automated checks).**
  - Fixed Reduce Transparency opaque backdrop wall in `OverlayRootView.swift`; added independent Light (`20%` default) and Dark (`25%` default) tint sliders.
  - Added 6 backdrop blur styles (`None`, `Clear Frost`, `Vibrant Glass`, `Soft Mist`, `Cinema Bokeh`, `Etched Glass`) backed by `OpticalBackdropBlurNSView` (`CABackdropLayer` under `#if DIRECT_DISTRIBUTION`) and public `NSVisualEffectView` on Mac App Store.
  - Fixed summon-open tint flash in `OverlayWindowController.swift` via pre-layout + `CATransaction.flush()` at `alphaValue = 0.0`.
  - Fixed Master List card hover highlight (`TargetHighlightLayer` keyed per card ID, 120 ms opacity fade using `runningGlowColorHex`).
  - Built Progressive-Disclosure Theme Studio (`ThemeStudioView.swift`, `CustomTheme` / `ThemeOverrides` in `Models.swift`, `AppTheme.swift`, `CanvasStore.swift`) shared across Settings and the Floating HUD Popover (`Overview` → `Edit Theme` / `Change Theme` with `My Themes` vs. `Theme Library` and inline `ThemeNamePromptCard`).

### `THM02` — Remove Hardcoded Green Accent and Theme Focus/Selection Highlights
- [x] **Completed November 28, 2026 (verified live & via plist/tests).**
  - Removed hardcoded emerald-green `AccentColor.colorset` (`#10A37F`) and `ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME: AccentColor` from `project.yml` (verified `:NSAccentColorName` is absent from built `Info.plist` while `Assets.car` and `AppIcon.icns` build cleanly).
  - Styled modal text inputs (`ThemeNamePromptCard` in `ThemeStudioView.swift` and `ProfileManagementSheet.swift`) with themed focus borders/glows driven by `resolvedTheme.accent`.
  - Bound `ReferenceNSTextView` selection highlight (`selectedTextAttributes`) and live Accent Color updates in `ReferenceTextEditorView.swift` to the active theme's accent color.
  - **Evidence:** 48/48 `SummonTests` passed, 0 warnings, rebuilt & launched `/Applications/Summon Direct.app` (PID `22751`).

### `THM03` — Human Visual Polish Audit & Screenshot Refresh Check
- [ ] **Open — Human visual review.**
  - [ ] Visually verify all 6 optical blur styles, Light/Dark tint sliders, Theme Studio inline rename/save focus rings, Reduce Transparency, Reduce Motion and Increase Contrast over bright, dark and busy desktop apps on macOS (`APP_STORE_SUBMISSION.md` A42).
  - [ ] Decide whether to regenerate `AppStore/Screenshots/03_kyoto_washi_themes_gallery.png` (via `AppStoreScreenshotGeneratorTests`) so App Store listing screenshots showcase the new Theme Studio UI and updated backdrop styling.

### `THM05` — Cross-Platform Symmetrical Summon Micro-Fade (`40 ms`), Single-Pass Blur Compositing, Distinct Optical Presets & Universal Instant UI Hover Popovers
- [x] **Completed December 2, 2026 across both macOS & Windows (implementation & automated verification).**
  - Shortened summon show **and** hide transitions to a symmetrical **`40 ms` micro-fade** (`0 ms` under Reduce Motion) across both macOS (`OverlayWindowController.swift`, with mid-dismiss re-summon continuity, deferred auxiliary-window `windowDidResignKey` guard, and launch-time `prewarmOverlayPanel()` in `SummonApp.swift`) and Windows (`styles.css` `.overlay-root`), guarded unchanged `@Observable` transient resets, cached `activeBrowserCards`, and upgraded `commitCardMutation` in `CanvasStore.swift` to `O(log N)` binary searches.
  - Enabled single-pass backdrop blur compositing on both macOS (`\.hasActiveWindowBackdropBlur` in `AdaptiveSurface.swift` & `OverlayRootView.swift`) and Windows (`data-has-backdrop-blur` in `OverlayRoot.tsx` & `styles.css`), kept `AdaptiveGlassControlModifier` `content` identity invariant across blur/material transitions so anchored popovers never tear down when dragging Blur Strength to `0%`, and rendered the floating HUD Theme Studio (`OverlayThemeStudioPopoverLayer`) directly in-canvas rather than inside an AppKit `.semitransient` `NSPopover`.
  - Eliminated hidden-overlay CPU burn on both platforms: replaced continuous `.blur(radius:)` badge re-rasterization in `CardVisualComponents.swift` with a zero-filter GPU `RadialGradient` halo gated via short-circuit `isRunning && store.isOverlayVisible` in `DedicatedCardView.swift` (zero root `@Environment` propagation across idle cards on summon/dismiss), and paused `.live-status-dot` CSS keyframe animations when `.overlay-root:not(.is-visible)` on Windows.
  - Separated all 6 `BackdropBlurStyle` optical profiles 1:1 across macOS (`BackdropBlurOpticalSpec` in `AdaptiveSurface.swift`, fixing macOS 15 `CAChameleonLayer` `"desktop tint"` / dark HUD `fill` bleed and adding Retina 2x `etchedFrostGrain`) and Windows (`resolveBackdropBlurFilterSpec` in `windows/src/shared/themes.ts` + optical finishing layers in `OverlayRoot.tsx`).
  - Extracted a universal, domain-agnostic `InstantHoverPopoverOverlay` design-system primitive (`AdaptiveSurface.swift` — zero-scroll-churn `HoverAnchorTracker`, stationary-pointer mount handling, seamless open-base chevron caret, and `allowsHitTesting(false)`) and mirrored it in Windows (`StudioHoverPopoverCard` + 7-finish Preset-Sync in `windows/src/renderer/components/ThemeStudio.tsx`) across Overview spec pills, Backdrop Blur presets, Surface Effect chips, and Theme tiles.
  - **Evidence:** macOS `./scripts/verify_app_store_ready.sh` (`70/70` Release `-O` XCTests, `0` Swift 6 warnings, Universal `x86_64 + arm64` App Store archive, sandboxed smoke launch) & `./scripts/build_direct.sh` (`x86_64 + arm64` Direct archive, live `/Applications/Summon Direct.app` verified at `0.0%` idle CPU); Windows `npm --prefix windows run typecheck` (`0` errors), `npm --prefix windows test` (`37/37` Vitest tests), and `npm --prefix windows run build`.

### `THM04` — Windows Phase W2 Visual Craft & Theme Studio Parity
- [ ] **In progress — Implementation & automated checks complete December 2, 2026; physical Windows 10/11 `EXP-W2-BLUR` benchmark & visual audit open ([Windows Direct Parity Design](../projects/windows-direct-parity-design.md#phase-w2--full-visual-craft--theme-studio-parity-win02--thm04)).**
  - [x] Delivered all 18 dual-mode themes (with automated WCAG 2.1 AA contrast verification), all 7 Preset-Synced surface materials (`clearGlass` through `crtPhosphor` CSS/SVG treatments), shared 3-route `ThemeStudio.tsx` (`Overview` / `Edit Theme` / `Change Theme` + `My Themes` CRUD + instant `StudioHoverPopoverCard`) in Settings and Floating HUD Popover, `40 ms` summon micro-fade + single-pass blur compositing, configurable running-process glow color, Reading Text Scale, and Windows Reduce Transparency / High Contrast reactivity.
  - [x] Implemented isolated [`EXP-W2-BLUR`](../projects/windows-direct-parity-design.md#exp-w2-blur--windows-dynamic-behind-overlay-backdrop-blur-phase-w2) service (`backdropBlurService.ts` + `resolveBackdropBlurFilterSpec` + `OverlayRoot.tsx`) supporting `dwm-acrylic` and `snapshot-filter` across all 6 `BackdropBlurStyle` presets with Reduce Transparency fallback (unit-tested in `windows/tests/unit/syncAndSqlite.test.ts`).
  - [ ] **Human / Physical Windows Verification (`EXP-W2-BLUR` hardware A/B + visual audit):** Benchmark `dwm-acrylic` vs. `snapshot-filter` (`< 150 ms` p95 summon, `0 px` multi-DPI drift, zero focus-loss grey-out) and visually verify all 6 blur styles, 7 surface materials, Light/Dark tint sliders, Theme Studio focus borders, and Windows Transparency/Animation/High Contrast settings on physical Windows 10/11 hardware.

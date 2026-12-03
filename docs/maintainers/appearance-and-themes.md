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

### `THM05` — Summon Micro-Fade (`40 ms`), Single-Pass Blur Compositing, Distinct Optical Presets & Instant UI Hover Popovers
- [x] **Completed December 2, 2026 (implementation & automated verification).**
  - Shortened summon show transition in `OverlayWindowController.swift` from `140 ms` to a crisp **`40 ms` micro-fade** (`0 ms` under Reduce Motion), added launch-time hidden panel pre-warming (`prewarmOverlayPanel()` in `SummonApp.swift`), and guarded unchanged `@Observable` transient resets in `CanvasStore.swift`.
  - Enabled single-pass WindowServer backdrop blur compositing (`\.hasActiveWindowBackdropBlur` in `AdaptiveSurface.swift` & `OverlayRootView.swift`) so cards, Master List/Editor panels, and HUD pills skip spawning 30+ redundant per-view `NSVisualEffectView` (`CABackdropLayer`) instances whenever full-screen `BackdropBlurLayer` is active—while preserving per-surface frosted blur when Backdrop Blur is `None`.
  - Replaced continuous `.blur(radius:)` badge re-rasterization in `CardVisualComponents.swift` with a zero-filter GPU `RadialGradient` halo and paused `.repeatForever` animations while the overlay is hidden (`\.isSurfaceAnimationActive`) to eliminate background idle CPU burn.
  - Separated all 6 `BackdropBlurStyle` optical profiles (`BackdropBlurOpticalSpec` in `AdaptiveSurface.swift`), fixed macOS 15 `CAChameleonLayer` (`"desktop tint"`) / dark HUD `fill` bleed, and added a Retina 2x `etchedFrostGrain` micro-crystal texture.
  - Replaced the fixed bottom inspector bar and delayed macOS `.help()` tooltips in `ThemeStudioView.swift` & `ThemePickerView.swift` with an instant, non-blocking (`allowsHitTesting(false)`) UI-designed floating hover popover (`StyleHoverPopoverOverlay`) across Backdrop Blur presets, Surface Effect chips, and Theme tiles.
  - **Evidence:** `./scripts/verify_app_store_ready.sh` passed all 6 stages (`69/69` Release `-O` XCTests incl. `testBackdropBlurOpticalDistinctnessHoverDetailsAndSummonTiming`, `1,060` doc links verified, Universal `x86_64 + arm64` App Store archive, sandboxed smoke launch), `./scripts/build_direct.sh` succeeded (`x86_64 + arm64` Direct archive), `0` Swift 6 warnings across both schemes, and reinstalled `/Applications/Summon Direct.app` (PID `24988`, matching `.summon.lock`, measured `0.0%` idle CPU vs. `13.8%` previously).
  - **Note on Windows parity follow-up:** Aligning Windows `OverlayWindowController.ts` summon fade (`40 ms`) and `ThemeStudio.tsx` instant floating hover popovers can be folded into the open Windows Phase W2 polish pass (`THM04`).

### `THM04` — Windows Phase W2 Visual Craft & Theme Studio Parity
- [ ] **In progress — Implementation & automated checks complete November 30, 2026; physical Windows 10/11 `EXP-W2-BLUR` benchmark & visual audit open ([Windows Direct Parity Design](../projects/windows-direct-parity-design.md#phase-w2--full-visual-craft--theme-studio-parity-win02--thm04)).**
  - [x] Delivered all 18 dual-mode themes (with automated WCAG 2.1 AA contrast verification), all 7 surface materials (`clearGlass` through `crtPhosphor` CSS/SVG treatments), shared 3-route `ThemeStudio.tsx` (`Overview` / `Edit Theme` / `Change Theme` + `My Themes` CRUD) in Settings and Floating HUD Popover, configurable running-process glow color, Reading Text Scale, and Windows Reduce Transparency / High Contrast reactivity.
  - [x] Implemented isolated [`EXP-W2-BLUR`](../projects/windows-direct-parity-design.md#exp-w2-blur--windows-dynamic-behind-overlay-backdrop-blur-phase-w2) service (`backdropBlurService.ts` + `resolveBackdropBlurFilterSpec` + `OverlayRoot.tsx`) supporting `dwm-acrylic` and `snapshot-filter` across all 6 `BackdropBlurStyle` presets with Reduce Transparency fallback (unit-tested in `windows/tests/unit/syncAndSqlite.test.ts`).
  - [ ] **Human / Physical Windows Verification (`EXP-W2-BLUR` hardware A/B + visual audit):** Benchmark `dwm-acrylic` vs. `snapshot-filter` (`< 150 ms` p95 summon, `0 px` multi-DPI drift, zero focus-loss grey-out) and visually verify all 6 blur styles, 7 surface materials, Light/Dark tint sliders, Theme Studio focus borders, and Windows Transparency/Animation/High Contrast settings on physical Windows 10/11 hardware.

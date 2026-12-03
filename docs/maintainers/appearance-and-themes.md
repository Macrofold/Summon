# Appearance, Blur & Theme Studio Tracker (`THM`)

- **Canonical Spec:** [Themes & Theme Studio](../features/appearance/themes-and-theme-studio.md) · [Accessibility & Performance](../features/platform/accessibility-and-performance.md)
- **Revisitable Policy:** [`RP04`](revisitable-policies.md#rp04--direct-only-optical-cabackdroplayer-blur-vs-public-blur-apis)

## Current Progress

Core macOS appearance work (`THM01`, `THM02`) and Windows Phase W2 visual craft & Theme Studio implementation (`THM04` code & automated tests) are implemented and verified by automated checks (including 18-theme WCAG 2.1 AA Light/Dark contrast audits on both Swift and TypeScript). Open items are human visual polish sign-off (`THM03`) and physical Windows 10/11 hardware verification & `EXP-W2-BLUR` benchmarking (`THM04`).

## Tasks & Verification Gates

### `THM05` — Design Language and Marketing Research
- **Research complete — December 2, 2026; ten marketing-site alternatives implemented December 3, 2026.** The [design research archive](../../archive/research/design/README.md) contains 30 company/product-maker studies, 151 distinct sources, 69 attributed visual references, six visual directions, eight original teaching figures, and detailed foundations, spatial-interaction and marketing research. Existing appearance contracts and all 18 themes remain controlling.
- **Implementation evidence:** The [ten-site gallery](../../archive/research/design/marketing-sites/index.html) provides complete HTML/CSS/JavaScript alternatives, working product illustrations, and truthful source/build availability. [The collection guide](../../archive/research/design/marketing-sites/README.md) records direction hypotheses and verification limits.
- **Next decision:** Mike selects a shared visual direction and initial audience emphasis using the [implemented websites](../../archive/research/design/marketing-sites/index.html) and [research comparison](../../archive/research/design/04-design-directions.md); see [`OQ-VIS-01`](needs-design.md#visual-language-and-marketing-direction-oq-vis-01).
- **Proposed follow-through:** After selection, define the compact token/component kit and app/site examples described in the [blueprint](../../archive/research/design/05-design-system-blueprint.md), then evaluate them with the [validation tasks](../../archive/research/design/07-validation-and-adoption.md). Completion means an adopted direction, representative states across themes/platforms, and an implementation scope approved by Mike. These alternatives do not select the final brand, change runtime contracts, or remove existing human/hardware gates.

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

### `THM04` — Windows Phase W2 Visual Craft & Theme Studio Parity
- [ ] **In progress — Implementation & automated checks complete November 30, 2026; physical Windows 10/11 `EXP-W2-BLUR` benchmark & visual audit open ([Windows Direct Parity Design](../projects/windows-direct-parity-design.md#phase-w2--full-visual-craft--theme-studio-parity-win02--thm04)).**
  - [x] Delivered all 18 dual-mode themes (with automated WCAG 2.1 AA contrast verification), all 7 surface materials (`clearGlass` through `crtPhosphor` CSS/SVG treatments), shared 3-route `ThemeStudio.tsx` (`Overview` / `Edit Theme` / `Change Theme` + `My Themes` CRUD) in Settings and Floating HUD Popover, configurable running-process glow color, Reading Text Scale, and Windows Reduce Transparency / High Contrast reactivity.
  - [x] Implemented isolated [`EXP-W2-BLUR`](../projects/windows-direct-parity-design.md#exp-w2-blur--windows-dynamic-behind-overlay-backdrop-blur-phase-w2) service (`backdropBlurService.ts` + `resolveBackdropBlurFilterSpec` + `OverlayRoot.tsx`) supporting `dwm-acrylic` and `snapshot-filter` across all 6 `BackdropBlurStyle` presets with Reduce Transparency fallback (unit-tested in `windows/tests/unit/syncAndSqlite.test.ts`).
  - [ ] **Human / Physical Windows Verification (`EXP-W2-BLUR` hardware A/B + visual audit):** Benchmark `dwm-acrylic` vs. `snapshot-filter` (`< 150 ms` p95 summon, `0 px` multi-DPI drift, zero focus-loss grey-out) and visually verify all 6 blur styles, 7 surface materials, Light/Dark tint sliders, Theme Studio focus borders, and Windows Transparency/Animation/High Contrast settings on physical Windows 10/11 hardware.


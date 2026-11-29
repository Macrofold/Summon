# Appearance, Blur & Theme Studio Tracker (`THM`)

- **Canonical Spec:** [Themes & Theme Studio](../features/appearance/themes-and-theme-studio.md) · [Accessibility & Performance](../features/platform/accessibility-and-performance.md)
- **Revisitable Policy:** [`RP04`](revisitable-policies.md#rp04--direct-only-optical-cabackdroplayer-blur-vs-public-blur-apis)

## Current Progress

Core macOS appearance work (`THM01` and `THM02`) is implemented, verified by automated tests (including 18-theme WCAG 2.1 AA Light/Dark contrast checks), and running live in `/Applications/Summon Direct.app`. Open items are human visual polish sign-off (`THM03`) and future Windows Phase W2 parity (`THM04`).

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

### `THM04` — Windows Phase W2 Visual Craft & Theme Studio Parity
- [ ] **Not started — Technical design ready ([Windows Direct Parity Design](../projects/windows-direct-parity-design.md#phase-w2--full-visual-craft--theme-studio-parity-win02--thm04)); depends on `WIN01`.**
  - [ ] Deliver full 18 dual-mode themes (with automated WCAG 2.1 AA contrast verification), 7 surface materials, full Theme Studio (`My Themes`), configurable running-process glow color, Reading Text Scale and Windows accessibility overrides.
  - [ ] Execute isolated experiment [`EXP-W2-BLUR`](../projects/windows-direct-parity-design.md#exp-w2-blur--windows-dynamic-behind-overlay-backdrop-blur-phase-w2) (DWM Acrylic vs. one-shot summon-time monitor snapshot + GPU CSS `filter: blur()/saturate()`) with before/after benchmarks (`< 150 ms` p95 summon, `0 px` multi-DPI drift, zero focus-loss grey-out) before adopting behind-overlay optical blur for all 6 `BackdropBlurStyle` presets.
  - [ ] **Human / Physical Windows Verification:** Visually verify all 6 blur styles, Light/Dark tint sliders, Theme Studio focus borders, and Windows Transparency/Animation/High Contrast settings on physical Windows 10/11 hardware.

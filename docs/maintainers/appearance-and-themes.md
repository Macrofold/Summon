# Appearance, Blur & Theme Studio Tracker (`THM`)

- **Canonical Spec:** [Themes & Theme Studio](../features/appearance/themes-and-theme-studio.md) · [Accessibility & Performance](../features/platform/accessibility-and-performance.md)
- **Revisitable Policy:** [`RP04`](revisitable-policies.md#rp04--direct-only-optical-cabackdroplayer-blur-vs-public-blur-apis)

## Current Progress

Core macOS appearance work (`THM01`, `THM02`), the **Lumen Design System overhaul (`THM05`)** across macOS, Windows Electron, and the Web Account Portal (9 Lumen themes listed first + 18 Classic themes directly below, `Clean Flat` finish + GPU cursor-follow sheen on gradient/glass finishes, bundled SIL OFL 1.1 typography, and 8 paired role Starter Boards), and Windows Phase W2 (`THM04` code & automated tests) are implemented with automated WCAG 2.1 AA contrast checks across all 27 dual-mode themes (54 palettes). Open items are human visual polish sign-off (`THM03`, `THM05`) and physical Windows 10/11 hardware verification & `EXP-W2-BLUR` benchmarking (`THM04`).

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
- [ ] **In progress — Implementation & automated checks complete November 30, 2026; physical Windows 10/11 `EXP-W2-BLUR` benchmark & visual audit open ([Windows Direct Parity Design](../projects/windows-direct-parity-design.md#phase-w2--full-visual-craft--theme-studio-parity-win02--thm04)).**
  - [x] Delivered all 18 dual-mode themes (with automated WCAG 2.1 AA contrast verification), all 7 surface materials (`clearGlass` through `crtPhosphor` CSS/SVG treatments), shared 3-route `ThemeStudio.tsx` (`Overview` / `Edit Theme` / `Change Theme` + `My Themes` CRUD) in Settings and Floating HUD Popover, configurable running-process glow color, Reading Text Scale, and Windows Reduce Transparency / High Contrast reactivity.
  - [x] Implemented isolated [`EXP-W2-BLUR`](../projects/windows-direct-parity-design.md#exp-w2-blur--windows-dynamic-behind-overlay-backdrop-blur-phase-w2) service (`backdropBlurService.ts` + `resolveBackdropBlurFilterSpec` + `OverlayRoot.tsx`) supporting `dwm-acrylic` and `snapshot-filter` across all 6 `BackdropBlurStyle` presets with Reduce Transparency fallback (unit-tested in `windows/tests/unit/syncAndSqlite.test.ts`).
  - [ ] **Human / Physical Windows Verification (`EXP-W2-BLUR` hardware A/B + visual audit):** Benchmark `dwm-acrylic` vs. `snapshot-filter` (`< 150 ms` p95 summon, `0 px` multi-DPI drift, zero focus-loss grey-out) and visually verify all 6 blur styles, 8 surface materials, cursor-follow sheen feel, Light/Dark tint sliders, Theme Studio focus borders, and Windows Transparency/Animation/High Contrast settings on physical Windows 10/11 hardware.

### `THM05` — Lumen Design System Overhaul, Cursor-Follow Sheen & 8 Curated Role Starter Boards
- [ ] **In progress — Implementation & post-implementation engineering/UX hardening complete across macOS (`Summon/`), Windows (`windows/`), and Web Portal (`web/`) on `feat/lumen-design-system`; human visual polish sign-off and physical Windows verification open.**
  - [x] Bundled 13 SIL OFL 1.1 fonts (`Geist`, `Geist Mono`, `Space Grotesk`, `Fraunces`, `Nunito`, `JetBrains Mono`, `Unbounded`, `Syne`, `Instrument Sans`, `Newsreader`, `Crimson Pro`, `Cinzel`) locally across macOS, Windows, and Web with `FONT-LICENSES.txt` and `THIRD_PARTY_NOTICES.md`; added zero-I/O cold-launch fast path when `ATSApplicationFontsPath` has already loaded bundled fonts on macOS.
  - [x] Added 9 Lumen themes (`Lumen`, `Golden Hour`, `Gridline`, `Billboard`, `Gallery`, `Daylight`, `Quiet Page`, `Compass`, `Elemental`) listed first in Theme Studio with the 18 Classic themes preserved directly below (`27` total, all `54` Light/Dark palettes WCAG 2.1 AA `>= 4.5:1`), plus `Clean Flat` default finish and zero-re-render, zero-reflow GPU cursor-follow sheen on slow-gradient/glass card finishes (disabled during drag and under Reduce Motion / Reduce Transparency on both macOS and Windows).
  - [x] Updated all UI chrome across macOS, Windows, and Web (foil-key brand mark, Lumen HUD bar, structured card faces, Settings cards/segmented controls/dashed advanced wells, Theme Studio, editors, modals, elevated Dark-mode tooltips, Clean Flat Spatial Zones, and dark `#0E1116` terminals).
  - [x] Replaced the 5 legacy starter boards with 8 website-inspired role Starter Boards (`builder-command-center` through `gamer-quest-log`) across macOS & Windows with optional paired-theme application, and aligned all 10 newly created card types on Windows to `theme_default` matching macOS.
  - [x] **Scaling, Contrast & Modularity Hardening:** Eliminated 150-card observation/re-render fan-out on both macOS (`cardTitleRevision` + `profileNameRevision` non-observed lookup caches, bounded O(1) `SnippetPreviewCache`, direct payload props in inline card bodies) and Windows (narrow primitive referenced-title selectors above early return in `DedicatedCard.tsx` and `ChecklistCardBody.tsx`, eliminating a hidden Rules-of-Hooks hazard on visibility toggle); added universal WCAG `contrastingInkHex` / `cardEffectiveIconAccentSpec` fixing bright/custom-preset contrast on Macro step badges and Checklist checkmarks; tightened `usesThemeDefaultSurface` so custom hex card colors (`colorPresetId == nil`) keep their own surface chrome instead of leaking theme-default wells; extracted `resolveCardColorsForTheme` on Windows and `SummonLogoMark.tsx` on Web.
  - [ ] **Human Visual Sign-Off (macOS & Windows):** Visually inspect all 9 Lumen themes + Classic glass/sheen themes in Light and Dark modes (including custom-colored cards, Macro step circles, Checklist checkmarks, Dark-mode tooltips, and Reading Text Scale), verify GPU cursor-follow sheen smoothness over real desktop apps, verify Reduce Motion / Reduce Transparency degradation, and decide whether to refresh `AppStore/Screenshots/` to showcase the Lumen default canvas.
  - [ ] **Future Improvement (Deferred — Low Urgency):** On Windows `SpatialZonesLayer.tsx`, precompute zone member IDs in `useCanvasStore` (mirroring macOS `activeZoneMemberCardIdsByZoneId`) if boards scale to many concurrent Spatial Zones with frequent card edits, and optionally consolidate `ThemeStudio.tsx` repeated inline section-card style objects onto `.summon-section-card`.

# Feature Spec: Dual-Mode Themes, Surface Materiality, Backdrop Blur & Theme Studio

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows, including the 9 clean Lumen Design System themes listed first, 18 preserved Classic themes directly below, 8 physical surface finishes with GPU cursor-follow sheen on gradient/glass finishes, 11 paired Light/Dark adaptive card color presets, and 13 bundled SIL OFL 1.1 typography families — all 27 themes, Theme Studio, and backdrop blur are unlocked across all tiers including Summon Free; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Last Updated:** `2026-12-06`
- **Related Specs:** [Lumen Design System](./lumen-design-system.md), [Accessibility & Performance](../platform/accessibility-and-performance.md), [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md), [JSON Import & Export](../storage/json-import-export.md), [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md)

---

## 1. Purpose & Motivation

Because Summon floats over the user's entire workspace dozens of times a day, its aesthetic must feel **calm, tactile, legible over any underlying app**, and genuinely rewarding to summon. Switching themes in Summon changes not just hex colors, but **physical materiality, typography, corner geometry, lighting, and backdrop optics**—while keeping every surface strictly WCAG 2.1 AA legible in both Light and Dark modes.

---

## 2. Live Appearance Mode (`System` / `Light` / `Dark`) & Per-Profile Theme Scope

- **App-Wide Appearance Mode (`System` / `Light` / `Dark`):** Configurable in both **Settings → Themes & Appearance** and the **Overlay HUD Theme Popover**:
  1. **System *(Default)*:** Follows the host OS appearance (macOS Appearance / Windows Personalization Light/Dark) **live in real time** without restarting Summon.
  2. **Light:** Forces Light palettes across profiles regardless of OS setting.
  3. **Dark:** Forces Dark palettes across profiles regardless of OS setting.
  - Switching Appearance Mode immediately updates the overlay canvas, Master List, Card Editor, Expanded Browser chrome, HUD controls, popovers, and Settings window.
- **Per-Profile Themes (`ProfileThemeSettings`):** Theme selection and all Theme Studio customizations — active theme ID, surface finish (`surfaceEffect`), backdrop blur style & strength, Light/Dark backdrop tints, running/hover glow color, palette/corner-radius/font overrides, and unsaved edit state — are **scoped strictly to each Profile/Workspace**.
  - Changing a theme or editing Theme Studio settings affects **only that profile**, leaving every other profile untouched.
  - **Shared `My Themes` Library:** Saved custom themes (`customThemes`) stay shared across all profiles so any profile can apply them. Saving an in-place edit to a custom theme updates any sibling profile cleanly bound to that theme (without overwriting profiles that have unsaved edits), and deleting a custom theme safely reverts every profile referencing it back to its underlying `baseThemeId`.
  - **Pinned Cards:** Detached pinned cards always render using their own card's owning profile theme (even when another profile is active on the main overlay).
  - **Theme-Following Uncustomized Cards (`theme_default`):** Newly created cards across all 10 card types start on **`Theme Default` (`theme_default`)** with no static custom color stamped onto them. Changing a profile's theme (or editing its Panel Surface override in Theme Studio) automatically updates **every uncustomized card** in that profile in **both Light and Dark mode**, while cards given explicit custom colors or a named preset stay untouched. Selecting **`Default`** in Edit Card re-links any customized card back to its profile's theme.

---

## 3. Built-In Theme Library (27 Dual-Mode Curated Themes: 9 Lumen First + 18 Classic Below)

Every built-in theme defines **both a complete Light palette and a complete Dark palette** (all 54 palettes verified `≥ 4.5:1` WCAG 2.1 AA body-text contrast), plus its own signature surface material, bundled SIL OFL 1.1 display/body/mono typography, icon accent token (`iconAccentHex`), and corner geometry. All **27 built-in themes** and custom **Theme Studio (`My Themes`)** editing are 100% unlocked in **Summon Free** ([Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md)). In Theme Studio's **Theme Library → All** view, the **9 clean Lumen Design System themes** appear at the top with the **18 Classic themes** directly below them:

| Category | Built-In Themes |
| --- | --- |
| **Lumen Design System (9 — Top)** | **Lumen** *(Default)*, **Golden Hour**, **Gridline**, **Billboard**, **Gallery**, **Daylight**, **Quiet Page**, **Compass**, **Elemental** |
| **Editorial (Classic)** | **Studio**, **Braun Swiss**, **Kyoto Washi**, **Monograph** |
| **Classics (Classic)** | **Catppuccin**, **Rosé Pine**, **Nord**, **Tokyo Night**, **Kanagawa**, **Gruvbox**, **Solarized**, **Dracula** |
| **Nature (Classic)** | **Everforest**, **Ayu Mirage**, **Coastal Mist** |
| **Expressive (Classic)** | **Monokai Pro**, **Synthwave ’84**, **Amber Terminal** |

---

## 4. Physical Surface Materiality (8 Materials + Theme Auto & Cursor-Follow Sheen)

Each theme pairs with a signature physical surface material, which the user can also override independently (`Theme Auto` or any of the 8 explicit materials):

| Material | Visual Character | Cursor-Follow Sheen |
| --- | --- | --- |
| **Clean Flat** *(Lumen Default)* | Pure crisp Lumen surface with 1 px hairline border, quiet ink typography, and clean ambient shadow (zero glass tint). | No |
| **Clear Glass** | Ultra-translucent live frosted blur over the desktop with subtle slow gradient glaze and bright crystal specular rims. | Yes |
| **Frosted Glass** | Balanced translucent glass vibrancy with slow gradient overhead sheen, soft dual shadows, and crisp readability. | Yes |
| **Smoked Glass** | Deep smoked translucent glass with directional accent rim highlights and subtle atmospheric glow. | Yes |
| **Tactile Paper** | Warm matte archival cotton-paper grain with quiet hairline ink borders and warm tactile elevation. | No |
| **Machined Matte** | Anodized precision matte chassis with subtle metallic gradient and crisp machined top/bottom inner bevels. | Yes |
| **Prism Glass** | Smoked translucent glass framed by an iridescent gradient rim and spectral ambient bloom. | Yes |
| **CRT Phosphor** | Tactile hardware instrument surface with subtle horizontal micro-scanlines and phosphor edge luminescence. | No |

- **GPU Cursor-Follow Sheen:** On the five slow-gradient/glass surface finishes (`Clear Glass`, `Frosted Glass`, `Smoked Glass`, `Prism Glass`, and `Machined Matte`), hovering a card tracks the cursor with a subtle specular sheen driven entirely by GPU layers (`CALayer` `CAGradientLayer` on macOS, CSS custom properties + radial gradient `::after` on Windows) with **zero SwiftUI/React per-pixel re-renders**. The sheen disables automatically while dragging cards, under OS **Reduce Motion**, and under OS **Reduce Transparency**.
- When OS **Reduce Transparency** is enabled, translucent glass materials degrade gracefully to opaque high-legibility surfaces while retaining their borders, elevation, and color palettes.

---

## 5. Backdrop Blur & Independent Light/Dark Tint

The full-screen backdrop veil sitting behind the canvas cards separates underlying apps visually without hiding context unnecessarily:

### 5.1 Six Backdrop Blur Styles (`BackdropBlurStyle`)
| Style | Desired Visual Outcome |
| --- | --- |
| **None** *(Default)* | Crisp, unblurred desktop behind Summon with optional tint scrim only. |
| **Clear Frost** | Pure, tint-free optical frosted glass blur. |
| **Vibrant Glass** | Silky frosted glass with vivid desktop color vibrancy. |
| **Soft Mist** | Delicate low-radius photographic soft focus. |
| **Cinema Bokeh** | Wide, painterly blur melting background text cleanly into soft shapes. |
| **Etched Glass** | Frosted glass layered with subtle sandblasted grain texture. |

### 5.2 Blur Strength & Dual Tint Sliders
- **Blur Strength (`backdropBlurIntensity`):** Continuous `0%`–`100%` slider (default `50%`), hidden when Blur Style is `None`.
- **Backdrop Tint (Light Mode) (`backdropTintLight`):** Independent `0%`–`50%` opacity slider (default `20%`, model bounds `0%–60%`) controlling scrim dimming while in Light Mode.
- **Backdrop Tint (Dark Mode) (`backdropTintDark`):** Independent `0%`–`50%` opacity slider (default `25%`, model bounds `0%–60%`) controlling scrim dimming while in Dark Mode.
- **Accessibility Notice:** When OS Reduce Transparency is enabled, Theme Studio displays a clear inline informational note explaining that live desktop blur is currently disabled by OS accessibility settings.

### 5.3 Cross-Platform Visual Fidelity & Windows Acceptance Targets
To ensure Windows visual craft matches macOS smoothly without focus-loss grey-out artifacts (such as static wallpaper-only backdrops turning flat grey when an overlay loses focus):
- **Dynamic Behind-Overlay Backdrop:** Translucent presets on Windows blur the actual windows visible behind the Summon overlay (not merely a static wallpaper color) and maintain identical visual appearance regardless of window focus state.
- **Single-Pass Window Backdrop Compositing:** When full-screen Backdrop Blur is active (`style != None` and strength `≥ 1%`), canvas cards, Master List/Editor panels, and top-bar HUD pills composite translucent glass tints, refraction sheens, and specular rims directly over that single GPU backdrop blur pass rather than spawning redundant per-card behind-window blur layers—keeping summon-open latency crisp while letting the active Backdrop Blur style shine consistently across the workspace. When Backdrop Blur is set to `None` (and OS Reduce Transparency is off), glass-material cards and panels retain their own per-surface behind-window frosted blur.
- **Distinct Per-Preset Optical Targets (at default `50%` Blur Strength, scaling proportionally across `0%`–`100%`):**
  - **None:** `0 px` blur; Light/Dark tint veil only.
  - **Clear Frost:** Neutral frosted optical blur (`~14 px` effective radius at `50%`, up to `24 px` at `100%`), true-to-life saturation (`~1.04×`), zero color cast.
  - **Vibrant Glass:** Luminous frosted blur (`~18 px` at `50%`) with strong color vibrancy boost (`~1.9×` saturation at `50%`) and subtle specular glass sheen that stays vivid beneath the tint scrim.
  - **Soft Mist:** Delicate low-radius soft focus (`~5 px` at `50%`) with gentle desaturation (`~0.81×`) and an airy pearl/slate mist veil that preserves recognizable window structure underneath.
  - **Cinema Bokeh:** Wide, painterly optical blur (`~35 px` at `50%`, up to `56 px` at `100%`) with rich cinema color (`~1.36×`) and a subtle peripheral lens vignette melting desktop windows into calm color pools.
  - **Etched Glass:** Matte architectural sandblasted blur (`~15.5 px` at `50%`, `0.88×` muted saturation) layered with crisp Retina 2x micro-etch grain and a subtle frosted silica lift.
- **Consistent Material Rendering:** All 8 physical surface materials (`Clean Flat` plus `Clear Glass` through `CRT Phosphor`) preserve their exact borders, bevels, cursor-follow sheen, subtle paper grain, iridescent rim gradients, or scanlines across both macOS and Windows.

---

## 6. Running Process Glow & Target Highlight Color

- Configurable single **Glow & Highlight Color** (`runningGlowColorHex`, default `#3B82F6` blue) driving:
  - The soft pulsating glow on active **Terminal** and **Browser** top-left badges (canvas & Master List),
  - Active terminal border accent glow, and
  - The soft ambient glow highlight radiated around hovered/targeted canvas cards.
- Editable via 6 curated quick-swatches (`#3B82F6`, `#06B6D4`, `#10B981`, `#8B5CF6`, `#F43F5E`, `#F59E0B`) plus a full native color picker, with a live miniature animated Terminal badge preview directly beside the control.

---

## 7. Progressive-Disclosure Theme Studio (`Overview` / `Edit` / `Browse`)

Shared identically between **Settings → Themes & Appearance** (`860 × 720` default window, 3-column grid) and the **Overlay HUD Quick-Switcher Popover** (route-sized: `520`-pt Overview hugging its exact content height with no extra whitespace or scrollbar, `640`-pt Edit Theme, and `840 × 720` 3-column Theme Library browser) so users can preview changes live over their real desktop without cramping:

### 7.1 Route 1 — Overview Hub
- **Appearance Mode** quick toggle (`System` / `Light` / `Dark`) labeled as app-wide + live resolved caption (e.g., `"App-wide · Following macOS · Dark"` or `"App-wide · Following Windows · Light"`).
- **Profile Theme Header & Hero Active Theme Showcase Card:** Explicitly names the profile being styled (`THEME · <PROFILE NAME>`), with an inline profile switcher in full Settings whenever `profiles.count > 1`. Shows a live mini-canvas thumbnail, active theme name, status pill (`Built-in` / `Saved` / `Custom` / `Modified`), surface material & blur spec pills, glow & tint summary, plus primary actions:
  - **`Change Theme`** → enters Browse view.
  - **`Edit Theme`** → enters Edit view.
  - **`Save` / `Save Theme…`** (shown whenever unsaved edits exist).
- **My Themes Summary Card:** Shows count of user-saved custom themes (`"3 custom saved · 27 built-in"`) with 1-click jump to **My Themes** or **Theme Library**.

### 7.2 Route 2 — Edit Theme Panel
Ordered from most frequently tuned to advanced, updating the live overlay instantaneously:
1. **Sticky Header:** Back button, active theme title + `Custom`/`Modified`/`Saved` indicator, **`Revert`** (discards unsaved changes back to the base theme or saved custom theme), **`•••` menu** (for saved custom themes: `Save as Copy…`, `Rename…`, `Delete Theme`), and primary **`Save` / `Save Theme…`** button.
2. **Backdrop Blur & Tint:** 6 Blur Style buttons (with icons and instant unified hover tooltips describing each style's optical profile), Blur Strength slider, Light Tint slider, Dark Tint slider.
3. **Card Surface & Glow:** 8 Preset-Synced Surface Material chips (`Clean Flat` plus `Clear Glass` through `CRT Phosphor`, each surfacing an instant tooltip and cursor-follow sheen note on glass/gradient finishes) and Glow & Highlight swatches + color picker.
4. **Palette Colors (Independent Light / Dark Tabs):** Per-mode overrides with individual Reset buttons for:
   - **Accent Color** (buttons, active pills, selection indicators, modal text-input focus borders, and card-editor text selection highlights — native OS chrome outside themed surfaces respects the host OS System Accent Color with no hardcoded app-wide override)
   - **Panel Surface** (Master List, Card Editor, popovers)
   - **Backdrop Tint Color** (hue of the full-screen veil)
5. **Shape & Typography:**
   - **Corner Radius** slider (`3`–`22` pt, with Reset)
   - **Title Font** segmented picker (`System`, `Editorial` serif, `Rounded`, `Mono`)

### 7.3 Route 3 — Change Theme Browser (`My Themes` vs. `Theme Library`)
- Segmented filter switching between **My Themes** (user-created saved themes) and **Theme Library** (all 27 built-in themes filterable by category: `All` — grouped into **Lumen Design System · 9** on top and **Classic Themes · 18** directly below — plus `Lumen`, `Editorial`, `Classics`, `Nature`, `Expressive`), with instant wrapped hover tooltips (title, description, and subtle tags — no fixed bottom preview bar consuming vertical browsing space).
- Selecting any built-in or saved custom theme applies its full configuration cleanly and clears unsaved edit state.

### 7.4 Custom Themes Lifecycle ("My Themes")
- Editing any control while on a **built-in theme** marks `hasUnsavedThemeEdits = true` (`Custom` badge) without mutating the built-in preset. Clicking **Save Theme…** prompts for a name and saves a new `CustomTheme` snapshot (capturing `baseThemeId`, `surfaceEffect`, `backdropBlurStyle`, `backdropBlurIntensity`, `backdropTintLight`, `backdropTintDark`, `runningGlowColorHex`, and `overrides`) into **My Themes**.
- Editing while on a **saved Custom Theme** marks `Modified`; clicking **Save** updates that custom theme in place, while **`Save as Copy…`** forks it under a new name.
- Deleting the currently active custom theme safely falls back to its underlying built-in `baseThemeId`.
- All saved `CustomTheme` entries are **portable** and travel cleanly in JSON Exports/Imports between macOS and Windows!

---

## 8. Concrete Examples & Edge Cases

- **Example 1 (Live Preview Over Real Work):** User summons Summon over VS Code, clicks the theme pill in the top HUD, clicks **Edit Theme**, selects **Cinema Bokeh** at `70%` strength, and drags **Tint (Dark)** to `18%`. The desktop behind Summon updates smoothly in real time as they drag the slider, letting them dial in exact readability without closing the overlay.
- **Example 2 (Saving a Custom Theme & Exporting to Windows):** User starts from `Tokyo Night`, switches surface material to `Machined Matte`, sets glow color to `#10B981` emerald, sets Corner Radius to `10` pt, and saves it as `"Night Ops"` in **My Themes**. When exported to JSON and imported on Windows, `"Night Ops"` appears in **My Themes** with identical colors, radius, glow, and material settings.
- **Example 3 (Windows Phase W1 Fallback):** In Windows Phase W1 (before Phase W2's full Theme Studio), if a workspace exported from macOS references a custom theme or advanced blur style, Windows preserves the full theme metadata intact in `store.json` (never stripping it on save!) while rendering cleanly with Phase W1's supported Light/Dark palette and blur.

---

## 9. Open Questions

| ID | Topic | Status | Recommended Default |
| --- | --- | --- | --- |
| `OQ-TTS-01` | When importing a workspace that contains a `CustomTheme` whose name matches an existing local custom theme, should import rename the incoming theme (`"Night Ops (Imported)"`) or overwrite? | Resolved | Keep existing local custom theme untouched and rename incoming conflicting theme with `" (Imported)"` (unless the user explicitly selects **Replace Entire Workspace**). |

## Maintained records

- Implementation & verification tracker: [Appearance & Themes Tracker](../../maintainers/appearance-and-themes.md) (`THM01–THM04`)
- Revisitable policy: [`RP04` — Direct-only optical blur vs. public APIs](../../maintainers/revisitable-policies.md#rp04--direct-only-optical-cabackdroplayer-blur-vs-public-blur-apis)

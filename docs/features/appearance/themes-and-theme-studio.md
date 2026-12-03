# Feature Spec: Dual-Mode Themes, Surface Materiality, Backdrop Blur & Theme Studio

- **Applies To:** macOS (App Store & Direct), Windows (Direct — Phase W1 core Light/Dark + presets, Phase W2 full 18-theme Studio & blur parity)
- **Status:** Canonical Specification *(Core 18 themes, Theme Studio & blur implemented; Open-Core Basic 4-theme / Pro full-Studio entitlement gating is Target — see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Accessibility & Performance](../platform/accessibility-and-performance.md), [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md), [JSON Import & Export](../storage/json-import-export.md), [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md)

---

## 1. Purpose & Motivation

Because Summon floats over the user's entire workspace dozens of times a day, its aesthetic must feel **calm, tactile, legible over any underlying app**, and genuinely rewarding to summon. Switching themes in Summon changes not just hex colors, but **physical materiality, typography, corner geometry, lighting, and backdrop optics**—while keeping every surface strictly WCAG 2.1 AA legible in both Light and Dark modes.

---

## 2. Live Appearance Mode (`System` / `Light` / `Dark`)

- Three explicit modes configurable in both **Settings → Themes & Appearance** and the **Overlay HUD Theme Popover**:
  1. **System *(Default)*:** Follows the host OS appearance (macOS Appearance / Windows Personalization Light/Dark) **live in real time** without restarting Summon.
  2. **Light:** Forces the active theme's Light palette regardless of OS setting.
  3. **Dark:** Forces the active theme's Dark palette regardless of OS setting.
- Switching Appearance Mode immediately updates the overlay canvas, Master List, Card Editor, Expanded Browser chrome, HUD controls, popovers, and Settings window.

---

## 3. Built-In Theme Library (18 Dual-Mode Curated Themes)

Every built-in theme defines **both a complete Light palette and a complete Dark palette** (all verified `≥ 4.5:1` WCAG 2.1 AA body-text contrast), plus its own signature surface material, title typography style, and corner geometry. Under Summon's Open-Core tier model ([Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md)), **4 curated themes** (**`Studio`**, **`Tokyo Night`**, **`Kyoto Washi`**, and **`Catppuccin`**) are included in **Basic (Free)**, while all **18+ curated themes** and custom **Theme Studio (`My Themes`)** editing unlock with **Pro**; every canvas card, zone, pinned window, and popover inherits its surfaces, borders, focus rings, and WCAG AA contrast from the active resolved theme:

| Category | Built-In Themes |
| --- | --- |
| **Editorial** | **Studio** *(Default)*, **Braun Swiss**, **Kyoto Washi**, **Monograph** |
| **Classics** | **Catppuccin**, **Rosé Pine**, **Nord**, **Tokyo Night**, **Kanagawa**, **Gruvbox**, **Solarized**, **Dracula** |
| **Nature** | **Everforest**, **Ayu Mirage**, **Coastal Mist** |
| **Expressive** | **Monokai Pro**, **Synthwave ’84**, **Amber Terminal** |

---

## 4. Physical Surface Materiality (7 Materials + Theme Auto)

Each theme pairs with a signature physical surface material, which the user can also override independently (`Theme Auto` or any of the 7 explicit materials):

| Material | Visual Character |
| --- | --- |
| **Clear Glass** | Ultra-translucent live frosted blur over the desktop with bright crystal specular top rims and light color glaze. |
| **Frosted Glass** | Balanced translucent glass vibrancy with overhead sheen, soft dual shadows, and crisp readability. |
| **Smoked Glass** | Deep smoked translucent glass with directional accent rim highlights and subtle atmospheric glow. |
| **Tactile Paper** | Warm matte archival cotton-paper grain with quiet hairline ink borders and warm tactile elevation. |
| **Machined Matte** | Anodized precision matte chassis with crisp machined top/bottom inner bevels. |
| **Prism Glass** | Smoked translucent glass framed by an iridescent magenta-to-cyan gradient rim and neon ambient bloom. |
| **CRT Phosphor** | Tactile hardware instrument surface with subtle horizontal micro-scanlines and phosphor edge luminescence. |

- When OS **Reduce Transparency** is enabled, translucent glass materials degrade gracefully to opaque high-legibility surfaces while retaining their borders, elevation, and color palettes.

---

## 5. Backdrop Blur & Independent Light/Dark Tint

The full-screen backdrop veil sitting behind the canvas cards separates underlying apps visually without hiding context unnecessarily:

### 5.1 Six Backdrop Blur Styles (`BackdropBlurStyle`)
| Style | Desired Visual Outcome |
| --- | --- |
| **None** | Crisp, unblurred desktop behind Summon with optional tint scrim only. |
| **Clear Frost** *(Default)* | Pure, tint-free optical frosted glass blur. |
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
- **Consistent Material Rendering:** All 7 physical surface materials (`Clear Glass` through `CRT Phosphor`) preserve their exact borders, bevels, subtle paper grain, iridescent rim gradients, or scanlines across both macOS and Windows.

---

## 6. Running Process Glow & Target Highlight Color

- Configurable single **Glow & Highlight Color** (`runningGlowColorHex`, default `#3B82F6` blue) driving:
  - The soft pulsating glow on active **Terminal** and **Browser** top-left badges (canvas & Master List),
  - Active terminal border accent glow, and
  - The soft ambient glow highlight radiated around hovered/targeted canvas cards.
- Editable via 6 curated quick-swatches (`#3B82F6`, `#06B6D4`, `#10B981`, `#8B5CF6`, `#F43F5E`, `#F59E0B`) plus a full native color picker, with a live miniature animated Terminal badge preview directly beside the control.

---

## 7. Progressive-Disclosure Theme Studio (`Overview` / `Edit` / `Browse`)

Shared identically between **Settings → Themes & Appearance** (full size, 3-column grid) and the **Overlay HUD Quick-Switcher Popover** (compact `428`-pt width, 2-column grid) so users can preview changes live over their real desktop:

### 7.1 Route 1 — Overview Hub
- **Appearance Mode** quick toggle (`System` / `Light` / `Dark`) + live resolved caption (e.g., `"Following macOS · Dark"` or `"Following Windows · Light"`).
- **Hero Active Theme Showcase Card:** Live mini-canvas thumbnail, active theme name, status pill (`Built-in` / `Saved` / `Custom` / `Modified`), surface material & blur spec pills, glow & tint summary, plus primary actions:
  - **`Change Theme`** → enters Browse view.
  - **`Edit Theme`** → enters Edit view.
  - **`Save` / `Save Theme…`** (shown whenever unsaved edits exist).
- **My Themes Summary Card:** Shows count of user-saved custom themes (`"3 custom saved · 18 built-in"`) with 1-click jump to **My Themes** or **Theme Library**.

### 7.2 Route 2 — Edit Theme Panel
Ordered from most frequently tuned to advanced, updating the live overlay instantaneously:
1. **Sticky Header:** Back button, active theme title + `Custom`/`Modified`/`Saved` indicator, **`Revert`** (discards unsaved changes back to the base theme or saved custom theme), **`•••` menu** (for saved custom themes: `Save as Copy…`, `Rename…`, `Delete Theme`), and primary **`Save` / `Save Theme…`** button.
2. **Backdrop Blur & Tint:** 6 Blur Style buttons (with instant UI-designed floating hover popovers displaying each style's optical profile and characteristic tags), Blur Strength slider, Light Tint slider, Dark Tint slider.
3. **Card Surface & Glow:** 7 Preset-Synced Surface Material chips (`Clear Glass` through `CRT Phosphor`, each surfacing an instant UI-designed floating hover popover with description, active/default status, and tags) and Glow & Highlight swatches + color picker.
4. **Palette Colors (Independent Light / Dark Tabs):** Per-mode overrides with individual Reset buttons for:
   - **Accent Color** (buttons, active pills, selection indicators, modal text-input focus borders, and card-editor text selection highlights — native OS chrome outside themed surfaces respects the host OS System Accent Color with no hardcoded app-wide override)
   - **Panel Surface** (Master List, Card Editor, popovers)
   - **Backdrop Tint Color** (hue of the full-screen veil)
5. **Shape & Typography:**
   - **Corner Radius** slider (`4`–`22` pt, with Reset)
   - **Title Font** segmented picker (`System`, `Editorial` serif, `Rounded`, `Mono`)

### 7.3 Route 3 — Change Theme Browser (`My Themes` vs. `Theme Library`)
- Segmented filter switching between **My Themes** (user-created saved themes) and **Theme Library** (all 18 built-in themes filterable by category: `All`, `Editorial`, `Classics`, `Nature`, `Expressive`).
- Hovering any built-in or saved custom theme tile immediately opens an anchored, non-blocking UI hover popover card showing the theme's signature surface finish, active status, description, and characteristic tags (without 1-second OS tooltip delay or a fixed bottom bar).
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

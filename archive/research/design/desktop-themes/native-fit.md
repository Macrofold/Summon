# Translating the study into desktop themes

Summon already offers 27 paired Light/Dark themes and eight surface finishes. Lumen is the selected app and website identity. These studies explore optional desktop themes that could sit alongside it. The relevant comparison for a new preset is a familiar workspace in both modes, with the user's existing Cards and Zones in place. [Design decision][decision] · [Current catalog and finishes][catalog]

## What a native preset can express

A built-in `AppTheme` has two independent palettes (`light` and `dark`), one shared set of `traits`, and `cardPresets`. Each palette provides text tiers, panel/header/input surfaces, borders, accent and accent text, an optional icon accent, grid dots, backdrop, glass tint, glow and shadow opacity. The shared traits set the title and body fonts, title weight, material, panel/Card/control radii, border width and chrome preference. Changing geometry, font or material independently *by mode* would require a change to that model. [macOS model][macmodel] · [Windows model and field names][winmodel]

Theme Studio is a smaller authoring surface. A person can tune the accent, panel and backdrop colors separately in each mode, choose a finish and blur, adjust each mode’s backdrop tint, change the glow, and set Card roundness and one of four heading styles. A carefully matched body face or a custom edge treatment belongs in a built-in preset or renderer. Space Grotesk and Newsreader are already packaged in both apps. For Inter or Manrope, package and register the licensed desktop faces or fit and compare a bundled alternative such as Geist or Instrument Sans. Windows uses a shared monospace role. [Studio controls][studio] · [macOS fonts][fontsMac] · [Windows fonts][fontsWin] · [Windows role mapping][roles]

## Closest native starting points

| Study | Start from | What to carry into a desktop trial |
| --- | --- | --- |
| Prism | Synthwave ’84 with Prism Glass | Keep the native spectral rim and cursor-following reflection. Compare pearl and smoked violet against Synthwave’s saturated palette. Check the dark Windows reflection separately. |
| Silverline | Braun Swiss with Machined Matte | Retain bevels and a stable Card face. The housing grain and a glint restricted to the top lip would need renderer detailing. |
| Fieldnotes | Quiet Page typography and Kyoto Washi’s Tactile Paper | Try the title/body pairing first. Add the oxide spine and stacked leaf edges only if they still read clearly on compact Cards. |
| Workshop | Braun Swiss or Gruvbox with Machined Matte | Test industrial type and hierarchy on the same board as Silverline. Give fittings and alignment marks their own decoration layer. |
| Diazo | Gridline with Clean Flat | Reuse the Card geometry and distinct ink colors. The plotting lattice, registration corner and printer’s ticks extend the existing dot-grid vocabulary. |
| Kiln | Clean Flat or Tactile Paper | Start with broad radii and celadon/iron palettes. A glaze shoulder and clay foot need a small painted layer. |
| Darkroom | Lumen with Clean Flat | Start with square Cards on a matte tray. Paint the two photo corners as a separate layer and preserve any tint the user assigned to a Zone. |
| E-Paper | Quiet Page with Clean Flat | Reuse Newsreader for titles and prose. Try the reversed toolbar, two rule weights and underlined reference with a focused control and a failed save. |
| Keycap | Clean Flat with Space Grotesk | The named title face and paired Card presets fit the existing model. Draw the dish and skirt inside the saved Card bounds, clear of resize handles. |
| Deco | Quiet Page with Clean Flat | Compare bundled Newsreader with the taller Instrument Serif used here. Package the intended face for each platform if it wins. The stepped perimeter and inset brass rule need a custom shape. |
| Phosphor | Gridline or Amber Terminal | Try Gridline’s monospace titles with a static inner lip. Compare this treatment with the CRT Phosphor finish on Amber Terminal, which paints scanlines across the surface. |
| Pocket Arcade | Clean Flat with compact, nearly square Cards | Use existing weight and radius traits. Paint the corner notches, shell edge and speaker slots within a decorative layer that preserves the normal hit area. |
| Herbarium | Kyoto Washi with Tactile Paper | Map the bundled Newsreader Italic face to titles. Paint the retaining corners and botanical stamp separately, then test them on a custom-tinted Zone. |
| Patchbay | Braun Swiss or Gruvbox | Start with the matte fill and shared radii. Build the recessed bays and their labeled strips into each renderer. Preserve user-assigned Card colors and visible focus. |
| Sunday Comics | Quiet Page or Monograph | Use bundled Newsreader Italic for titles. The inked frame and clipped halftone need a decorative layer, with the focus ring clear of the printed edge. |
| Tidepool | Clean Flat with broad radii | Compare lagoon and deep-blue palettes at zero blur. An asymmetric shape and a diffuse edge need renderer work. Keep the fill opaque and respect the user’s effects settings. |

[Starter presets and material assignments][presets] · [Native accessibility settings and reading scale][access]

## Interaction and platform checks

The slight gleam that follows the mouse is a **cursor-following specular highlight**. On Prism Glass the highlight is iridescent. The native renderer applies the effect to the surface while the text and hit targets stay fixed. Five native finishes use pointer sheen. Dragging, Reduce Motion and Reduce Transparency suppress it. Perspective tilt is a separate effect. On macOS both appearances select `prismFoil`. In the Windows stylesheet the later dark-mode rule overrides the chromatic stop colors with a neutral gradient. Inspect that pair on hardware before promising matching dark finishes. [macOS material selection][macsheen] · [Windows gradient cascade][winsheen] · [Accessibility guards][catalog]

Review each candidate with an explicitly tinted Zone and a custom-colored Card, at large reading scale and over a busy desktop. Check keyboard focus on a Zone against engraved frames, printer’s marks or halftone shadows, then compare a running Terminal with an idle Card under the pointer. The focused Zone uses a dashed outline. Running activity and target emphasis have their own configurable glow. Keep those signals legible with decoration off. The maintainers still track human visual review and physical Windows verification. [Zone focus][zone] · [Activity and target glow][glow] · [Verification tracker][checks]

[decision]: https://github.com/Macrofold/Summon/blob/3b1dad9ee6b5354da14a2f1636093412f9540a13/docs/maintainers/appearance-and-themes.md#L12-L21
[catalog]: https://github.com/Macrofold/Summon/blob/3b1dad9ee6b5354da14a2f1636093412f9540a13/docs/features/appearance/themes-and-theme-studio.md#L26-L56
[macmodel]: https://github.com/Macrofold/Summon/blob/3b1dad9ee6b5354da14a2f1636093412f9540a13/Summon/Models/AppTheme.swift#L243-L379
[winmodel]: https://github.com/Macrofold/Summon/blob/3b1dad9ee6b5354da14a2f1636093412f9540a13/windows/src/shared/themes.ts#L37-L96
[studio]: https://github.com/Macrofold/Summon/blob/3b1dad9ee6b5354da14a2f1636093412f9540a13/docs/features/appearance/themes-and-theme-studio.md#L117-L139
[fontsMac]: https://github.com/Macrofold/Summon/tree/3b1dad9ee6b5354da14a2f1636093412f9540a13/Summon/Resources/Fonts
[fontsWin]: https://github.com/Macrofold/Summon/tree/3b1dad9ee6b5354da14a2f1636093412f9540a13/windows/src/renderer/assets/fonts
[roles]: https://github.com/Macrofold/Summon/blob/3b1dad9ee6b5354da14a2f1636093412f9540a13/windows/src/renderer/theme/ThemeProvider.tsx#L73-L86
[presets]: https://github.com/Macrofold/Summon/blob/3b1dad9ee6b5354da14a2f1636093412f9540a13/windows/src/shared/themes.ts#L424-L1449
[access]: https://github.com/Macrofold/Summon/blob/3b1dad9ee6b5354da14a2f1636093412f9540a13/docs/features/platform/accessibility-and-performance.md#L36-L56
[macsheen]: https://github.com/Macrofold/Summon/blob/3b1dad9ee6b5354da14a2f1636093412f9540a13/Summon/Views/AdaptiveSurface.swift#L1108-L1124
[winsheen]: https://github.com/Macrofold/Summon/blob/3b1dad9ee6b5354da14a2f1636093412f9540a13/windows/src/renderer/styles.css#L588-L636
[zone]: https://github.com/Macrofold/Summon/blob/3b1dad9ee6b5354da14a2f1636093412f9540a13/Summon/Views/Cards/SpatialZonesLayerView.swift#L63-L150
[glow]: https://github.com/Macrofold/Summon/blob/3b1dad9ee6b5354da14a2f1636093412f9540a13/docs/features/appearance/themes-and-theme-studio.md#L95-L101
[checks]: https://github.com/Macrofold/Summon/blob/3b1dad9ee6b5354da14a2f1636093412f9540a13/docs/maintainers/appearance-and-themes.md#L38-L60

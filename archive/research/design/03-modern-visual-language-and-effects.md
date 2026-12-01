# Modern visual language and effects

The useful question is not “Which effects are fashionable?” It is **which current techniques clarify Summon's structure and give it a memorable identity without slowing repeated work?** The company studies include current 2026 material alongside explicitly dated foundations. The following is a synthesis, not a prediction that every trend will last.

## What is changing, and what is durable

Recent references combine expressive materials, stronger typography, more considered density, and clearer state transitions. At the same time, detailed redesign accounts show refinements and reversals: an attractive floating panel can consume valuable space; an expressive control can need a quieter treatment; a translucent surface can need more opacity. Modern design is not a one-way progression toward more glass, fewer labels or larger radii.

The durable foundation is hierarchy, alignment, readable contrast, predictable controls and truthful state. A visual treatment succeeds when it strengthens that foundation. See the [platform](company-studies/01-platform-and-system-design.md), [productivity](company-studies/02-productivity-and-desktop-craft.md) and [brand](company-studies/03-brand-and-marketing-craft.md) studies for source-specific examples.

## Technique matrix

| Technique | What it can communicate | Useful Summon placement | Failure mode / fallback |
| --- | --- | --- | --- |
| Adaptive glass and translucency | A temporary layer above current work | Overlay chrome, a small picker, restrained background separation | Busy app content leaks through; use a stable opaque content plane and solid fallback. |
| Soft surface elevation | Which object is above another | Editor above cards, picker above editor | Too many shadows flatten the hierarchy; define a few levels. |
| Thin edge highlights | Material boundary on a subtle surface | Card rims and selected chrome | Hairlines disappear at low contrast; strengthen meaningful boundaries when needed. |
| Matte or paper-like surfaces | Ownership, calm, focused reading | Editorial themes and long text | Texture competes with text; keep it faint, static and optional. |
| Expressive type | Brand character and rhetorical emphasis | Website headlines, limited theme titles | Small serif/mono text becomes hard to scan; keep functional UI legible. |
| Variable typography | Optical adaptation and restrained transitions | Responsive website headline, carefully tuned size/weight | Weight changes shift layout or distract; use a stable fallback and reserved metrics. |
| Controlled color fields | Grouping, wayfinding, a memorable identity | Theme cards, selected brand moments, use-case sections | Color is mistaken for state or ownership; pair meaning with labels and icons. |
| Modular composition | The product's reusable pieces | A website demonstration of cards and references | A decorative mosaic obscures the user's task; give each module a purpose. |
| Spring or eased transitions | Continuity between before and after | A deliberate open/close or relocation preview | Bounce creates delay or misses the input target; shorten or remove it. |
| Matched-object transition | The same object moving between contexts | Card becoming its editor, theme preview becoming active | Geometry depends on unreliable measurements; a simple fade is safer. |
| Ambient gradient/light field | Atmosphere and differentiation | Website hero or optional expressive theme | Constant GPU work, muddy contrast, generic AI branding; use a static low-cost treatment. |
| Subtle grain | Reduces sterile flatness; supports a material metaphor | Marketing background or paper theme | Noise reduces clarity/compression quality; never put visible grain through small text. |
| Product-led motion demo | How a novel workflow works | Hero showing summon → use → return | Autoplay or scroll choreography hides meaning; provide a static summary and user controls. |
| Responsive/generative interface | Context-specific tools and outputs | Future result area inside a known card | Controls and spatial memory become unstable; keep user-owned structure fixed. |

## Materials: define roles before recipes

Use a small material hierarchy: desktop context; overlay veil; card/content plane; active editor; transient controls. Decide how each differs in opacity, border and elevation before choosing blur values. The visual test is whether the user can locate the active surface and read it under realistic backgrounds.

Apple's current guidance and Fluent's material distinctions are useful references, but their proprietary rendering is not a requirement to reproduce. Summon's App Store edition uses public platform mechanisms, while Direct has separately guarded capabilities. Windows has different rendering and hardware constraints. The shared contract should be the result—clarity, depth and stable state—not identical internal rendering code. [Existing appearance owner](../../../docs/features/appearance/themes-and-theme-studio.md) · [platform studies](company-studies/01-platform-and-system-design.md).

Do not make opaque text panels feel like inferior fallbacks. A well-proportioned matte surface can be the strongest default for reading-heavy work. Actual desktop content matters: black-on-glass that passes over a neutral wallpaper may fail over a bright document or high-frequency code.

## Typography: functional type and brand type have different jobs

The functional system needs recognizable letters, stable metrics, readable punctuation and clear hierarchy at compact sizes. Paths, commands, shortcuts and numbers may use a monospace role; body copy should not become monospace simply to signal “developer tool.” Website headlines can carry more character, including an editorial serif or a distinctive grotesk.

Prototype with available system or appropriately licensed fonts. Do not ship another company's custom typeface, copied wordmark or restricted font asset. The concept boards use generic font families to explore proportions; they are not final font selections. A font choice should be evaluated on real card titles, long descriptions, non-Latin text, numbers and truncation, not only the word “Summon.”

## Motion: task feedback, continuity and atmosphere

These are different roles and should have different budgets. Task feedback should be immediate. Continuity can be brief and interruptible. Atmosphere belongs mainly to marketing or a user-selected theme. Summon's existing approximately 120–150-ms transitions and under-150-ms interactive target are product constraints, not permission to stack several sequential animations. Under the existing Reduced Motion contract, the overlay transition becomes instant, drag/hover springs are disabled, and a pulsing indicator becomes a steady state. [UI rules](../../../.agents/rules/ui-ux.md) · [Accessibility contract](../../../docs/features/platform/accessibility-and-performance.md).

For a marketing demonstration, let the viewer start/replay the sequence, understand it without audio, and see the same meaning in a static storyboard. Avoid scroll hijacking, cursor-following effects that interfere with selection, and a page that remains blank until animation initializes.

## Density: spacious does not always mean usable

A homepage needs a strong reading rhythm. An editor needs an efficient text measure. A Master List needs scanable rows. A personal board needs meaningful clusters and room to move. Use these distinct density contexts rather than one universal padding value.

Do not auto-reflow the desktop canvas as if it were a responsive marketing grid. Preserve the user's saved map and provide explicit adaptation where necessary. Similarly, a mobile website should demonstrate the desktop product clearly rather than pretending the actual floating desktop workflow runs inside a phone screenshot.

## Trend filters

Before adopting an effect, ask:

1. What relationship or state does it make clearer?
2. Does it survive a dense board, long content and a busy desktop?
3. Can it degrade to an equally understandable static/opaque state?
4. Can it preserve interaction, focus and the existing performance budget?
5. Is it distinctive to Summon's promise, or only a familiar template?

The recommended default is disciplined material depth and typography, with expression concentrated in a few brand moments. Stronger atmosphere remains a valid candidate for testing; it should earn its place through the same tasks.

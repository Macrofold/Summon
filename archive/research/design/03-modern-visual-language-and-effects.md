# Modern visual language and effects

Research reviewed **2 December 2026**. The current references show several valid kinds of modernity: optical materials, highly tuned typography, expressive color and shape, editorial warmth, and dense professional interfaces with carefully reduced visual competition. They do not converge on one fashionable surface treatment.

For Summon, evaluate techniques by **what they communicate, how often they are encountered, and what survives when the effect is removed**. The [design foundations](09-design-foundations.md) explain hierarchy and perception; this chapter applies them to contemporary materials and motion. The company studies include current 2026 material alongside explicitly dated foundations.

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

This is a vocabulary for exploration, not a claim that every technique is newly invented or equally prevalent in 2026. The strongest contemporary pattern in these references is controlled contrast between quiet working structure and expressive moments. A practical sans serif can coexist with a distinctive display face; a nearly motionless daily workflow can coexist with an excellent product demonstration.

## Materials: define roles before recipes

Use a small material hierarchy: desktop context; overlay veil; card/content plane; active editor; transient controls. Decide how each differs in opacity, border and elevation before choosing blur values. The visual test is whether the user can locate the active surface and read it under realistic backgrounds.

Apple's current guidance and Fluent's material distinctions are useful references, but their proprietary rendering is not a requirement to reproduce. Summon's App Store edition uses public platform mechanisms, while Direct has separately guarded capabilities. Windows has different rendering and hardware constraints. The shared contract should be the result—clarity, depth and stable state—not identical internal rendering code. [Existing appearance owner](../../../docs/features/appearance/themes-and-theme-studio.md) · [platform studies](company-studies/01-platform-and-system-design.md).

Do not make opaque text panels feel like inferior fallbacks. A well-proportioned matte surface can be the strongest default for reading-heavy work. Actual desktop content matters: black-on-glass that passes over a neutral wallpaper may fail over a bright document or high-frequency code.

![Original material study showing stable content, transient chrome, and a readable solid alternative over a busy desktop](images/analysis/foundation-material-stack.svg)

*Original explanatory illustration. It compares roles and composition, not native blur algorithms or measured rendering quality. The same content should remain understandable when transparency is reduced.*

### Glass has several independent properties

Blur softens detail behind a surface. Tint changes its color. Opacity limits background influence. Refraction distorts what appears behind an edge. Highlights imply a light source. Shadows imply separation. Combining all of them at maximum strength does not automatically produce a coherent material.

A common failure is adding blur while retaining too much background contrast. Another is drawing a reflective edge around a Card whose title is barely readable. Apple's HIG positions Liquid Glass primarily in controls and navigation and recommends limited custom application. Fluent separately treats Acrylic as appropriate for transient surfaces and Mica as an opaque wallpaper-informed material. Neither implies that all Card content should be transparent. [Apple materials](https://developer.apple.com/design/human-interface-guidelines/materials.md) · [Fluent materials](https://fluent2.microsoft.design/material).

| Surface | Intended relationship | What must remain dependable |
| --- | --- | --- |
| Desktop context | Preserve awareness of the interrupted task | The user understands where Summon appeared |
| Workspace separation | Distinguish the temporary workbench | Avoid implying a blocking modal when the interaction is not one |
| Card content | Recognize and read a saved object | Title, primary action, type and state remain clear |
| Editor / embedded tool | Support sustained reading and interaction | Fine text, selection, caret and controls remain visible |
| Picker / toolbar | Explain a temporary choice or action layer | Boundaries, target identity and focus remain clear |

Test materials over a bright spreadsheet, dark terminal, text-heavy browser, high-contrast image and moving video. Include inactive and active states. Static swatches cannot establish the legibility of a changing composite. Inspect the opaque alternative as a designed state with its own border and elevation, rather than simply removing transparency and leaving a flat mass.

### Depth needs fewer levels than a showcase suggests

If every nested element has an outer shadow, inner shadow, glow and bright rim, the user cannot tell which object is active. Begin with a few meaningful levels, then tune their relative strength. In dark mode, a shadow against a very dark background may contribute little separation; surface value and border can do more work. Geist's material guidance similarly coordinates fill, stroke and shadow instead of relying on one effect. [Geist materials](https://vercel.com/geist/materials).

## Typography: functional type and brand type have different jobs

The functional system needs recognizable letters, stable metrics, readable punctuation and clear hierarchy at compact sizes. Paths, commands, shortcuts and numbers may use a monospace role; body copy should not become monospace simply to signal “developer tool.” Website headlines can carry more character, including an editorial serif or a distinctive grotesk.

Prototype with available system or appropriately licensed fonts. Do not ship another company's custom typeface, copied wordmark or restricted font asset. The concept boards use generic font families to explore proportions; they are not final font selections. A font choice should be evaluated on real card titles, long descriptions, non-Latin text, numbers and truncation, not only the word “Summon.”

### Precision is more useful than animated type

A family with text and display designs can retain its voice while changing fine detail for small or large use. Optical sizing changes letterform design; it is different from scaling the same drawing. W3C's CSS Fonts draft documents this behavior, and Inter's author describes its text/display variants. These sources explain a capability, not a requirement to animate type or adopt a particular family. [CSS Fonts 4](https://www.w3.org/TR/css-fonts-4/#font-optical-sizing-def) · [Inter](https://rsms.me/inter/).

For Summon, proof functional text before approving the headline. A high-contrast serif may give the website editorial character while a practical sans serif serves controls. The relationship can remain coherent through proportion, emphasis and tone. Carbon's type strategies explicitly allow productive and expressive moments to coexist according to the activity. [Carbon type strategies](https://www.carbondesignsystem.com/building-blocks/foundations/typography/style-strategies).

Avoid treating tight tracking, tiny uppercase labels and pale text as automatic signs of sophistication. They are treatments with costs. A variable font can help tune a stable role without turning every hover into a changing word width. The [font audition](09-design-foundations.md#4-choose-typography-by-role-then-by-personality) provides a concrete selection process.

## Color: more control does not require more saturation

Modern color tooling supports perceptually oriented ramps, wide-gamut colors and deliberate interpolation. Oklab/OKLCH can help tune lightness and chroma across a family, while interpolation space changes how a gradient's middle appears. CSS Color 4 is a current Candidate Recommendation Draft; it describes capabilities and algorithms, not identical rendering in every target. [CSS Color 4](https://www.w3.org/TR/css-color-4/).

The design question remains: should a color establish atmosphere, distinguish a category, signal a state, or invite action? A softly tinted neutral can give a theme character without coloring every control. A saturated accent can be effective because the surrounding field is restrained. A gradient may belong in the marketing stage while the product retains steady reading surfaces.

Create light and dark compositions deliberately. Preserve recognizable relationships without demanding that every token be a mathematical inversion. Review user-defined Card colors alongside focus, selection, running and error treatments. The [state examples](09-design-foundations.md#6-make-color-carry-a-deliberate-amount-of-meaning) explain why these meanings need independent cues. Perceptual color tools do not automatically produce accessible foreground/background pairs.

## Motion: task feedback, continuity and atmosphere

These are different roles and should have different budgets. Task feedback should be immediate. Continuity can be brief and interruptible. Atmosphere belongs mainly to marketing or a user-selected theme. Summon's existing approximately 120–150-ms transitions and under-150-ms interactive target are product constraints, not permission to stack several sequential animations. Under the existing Reduced Motion contract, the overlay transition becomes instant, drag/hover springs are disabled, and a pulsing indicator becomes a steady state. [UI rules](../../../.agents/rules/ui-ux.md) · [Accessibility contract](../../../docs/features/platform/accessibility-and-performance.md).

For a marketing demonstration, let the viewer start/replay the sequence, understand it without audio, and see the same meaning in a static storyboard. Avoid scroll hijacking, cursor-following effects that interfere with selection, and a page that remains blank until animation initializes.

Apple recommends purposeful, brief motion that can be interrupted and cautions against unnecessary animation in frequent interactions. Atlassian's current motion guidance also relates expression to frequency; its token rollout is marked Early Access. Both are useful design references, while Summon's existing contract remains the controlling constraint. [Apple motion](https://developer.apple.com/design/human-interface-guidelines/motion.md) · [Atlassian motion](https://atlassian.design/foundations/motion/).

### Specify the event, interruption and nonmoving equivalent

| Event | Proposed behavior to test | What must survive interruption or reduced motion |
| --- | --- | --- |
| Summon | Reveal a ready workspace with a coherent transition | Input is not gated by animation; the existing Reduced Motion path is instant |
| Hover / focus | Identify the exact target without moving its geometry | Stable immediate focus; no trailing glow suggesting another target |
| Copy | Confirm the completed clipboard action near its origin | Repeated activation remains usable; confirmation is understandable without movement |
| Open editor | Preserve the relationship with the originating Card | Escape or a new selection does not wait for a long morph |
| Save failure | Show the actual failure and available recovery | State remains available long enough to act; a vanished toast is insufficient |
| Live operation | Show current status and freshness | Steady cues remain; a pulse never substitutes for a readable state |
| Theme preview | Change appearance while layout stays stable | Rapid changes do not queue a backlog of transitions |
| Marketing demo | Explain a complete task | Play/pause/replay, no audio dependency and a static equivalent |

The transition duration and summon-to-interactive target describe different things. A short animation does not prove input is ready. Stacking several short sequential animations can still create a slow experience. Neither behavior was measured in this research.

### Springs, morphs and staged entrances

A spring can communicate direct response during manipulation, but overshoot is a poor fit for a target someone needs to click immediately. A matched-object transition can preserve origin, but a title and stable selected Card may convey the same relationship more efficiently. Staggered entrances can make an attractive hero sequence, yet reopening a familiar board should not require its Cards to perform a cascade.

One focal event is usually easier to follow than several unrelated effects. When an editor opens, its change should lead; neighboring Cards need not tilt, recolor and pulse. This is a proposed compositional rule for Summon, not a prohibition on expressive motion.

## Density: spacious does not always mean usable

A homepage needs a strong reading rhythm. An editor needs an efficient text measure. A Master List needs scanable rows. A personal board needs meaningful clusters and room to move. Use these distinct density contexts rather than one universal padding value.

Do not auto-reflow the desktop canvas as if it were a responsive marketing grid. Preserve the user's saved map and provide explicit adaptation where necessary. Similarly, a mobile website should demonstrate the desktop product clearly rather than pretending the actual floating desktop workflow runs inside a phone screenshot.

Modular “bento” compositions are useful when they make independent capabilities easy to understand. They become weak when each tile repeats vague praise or shows a cropped screen with no task. Summon's story needs sequence as well as modularity: the foreground app, invocation, a useful Card action and return to that app. A grid alone can suggest an ordinary dashboard.

## Expression that belongs to Summon

A useful visual motif can come from the product's behavior: a surface appearing at the right moment, reusable pieces joining into a larger result, a stable personal arrangement, or an interruption that resolves cleanly. Those territories can inform type, illustration and motion without requiring a literal magician's wand or a generic glowing orb.

A warm material direction could emphasize a personal working collection. A precise instrument direction could emphasize immediate control. A luminous direction could emphasize a temporary layer above the desktop. An editorial direction could emphasize thoughtful reusable knowledge. The [six directions](04-design-directions.md) explore these possibilities; none needs to use every technique here.

Use grain, halftone, dither and decorative motion where they carry that identity. A static grain can support a paper illustration; a deliberate halftone can make a diagram recognizably graphic; a shifting light field can stage a product demonstration. Keep operational content readable and retain an equally complete static presentation. These are art-direction options, not evidence that texture or shaders improve productivity.

## Trend filters

Before adopting an effect, ask:

1. What relationship or state does it make clearer?
2. Does it survive a dense board, long content and a busy desktop?
3. Can it degrade to an equally understandable static/opaque state?
4. Can it preserve interaction, focus and the existing performance budget?
5. Is it distinctive to Summon's promise, or only a familiar template?

The recommended default is disciplined material depth and typography, with expression concentrated in a few brand moments. Stronger atmosphere remains a valid candidate for testing; it should earn its place through the same tasks.

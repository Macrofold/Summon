# The craft beneath a good interface

Research reviewed **2 December 2026**. This chapter explains how to reason about visual design before choosing a style. The recommendations and worked examples are original synthesis for Summon. The cited systems describe established practice; where a research result is narrower than a general design claim, that limit is explicit.

A convincing interface makes its structure understandable before someone reads every word. Its typography, spacing, geometry, color and movement should agree about what belongs together, what matters now, and what can be acted on. A polished surface can be quiet, expressive, warm, technical or playful. These underlying relationships are what make those different styles usable.

## 1. Begin with a sequence of decisions

For each surface, write the questions the person needs answered, in order. A quick-use Card might need to answer: **Is this the item I want? What will it do? Did it work?** Its editor needs a different sequence: **Which item am I changing? What content will be used? What else depends on it? Is my change saved?** The homepage needs to establish the product, demonstrate its value, and make the next step clear.

This gives hierarchy a purpose. The card title deserves more emphasis than an infrequently used timestamp. A save failure deserves more emphasis than that same timestamp even if the timestamp appears higher in the data model. Importance can change with state; the layout should be prepared for that change.

Use a small number of emphasis levels. Size, weight, contrast, position, surrounding space and containment can all increase prominence. Applying all of them to every element makes hierarchy collapse. W3C's cognitive-accessibility guidance recommends clear regions and relationships; Fluent explains how alignment and proximity support those relationships. [Page structure](https://www.w3.org/WAI/WCAG2/supplemental/patterns/o2p03-page-structure/) · [Fluent layout](https://fluent2.microsoft.design/layout).

![Two original Summon editor studies compare competing emphasis with clear title, grouped content, and one primary action](images/analysis/foundation-hierarchy-and-spacing.svg)

*Original teaching figure. Both sides contain the same kind of information. The right side establishes identity, groups related content, and makes the action recognizable. Illustrative geometry and copy; not a screenshot or an adopted editor specification.*

**A practical method:** first arrange the content in plain black and white. Identify the primary reading path, related groups, and action hierarchy. Add color and material only after that structure works. Grayscale and a quick blurred view can expose competing emphasis, but neither proves accessibility or comprehension. Ask someone to locate the item and predict the action without an explanation.

**Counterpoint:** a dashboard can legitimately contain several equally important metrics; a personal board can contain many equally important Cards. In those cases, create a reliable local hierarchy within each object and clear group boundaries. Do not force one giant primary object into every screen.

## 2. Make grouping stronger than decoration

Visual grouping is often described through Gestalt principles. For Summon, the useful part is concrete:

| Cue | What people can infer | Summon use | Failure to watch for |
| --- | --- | --- | --- |
| Proximity | Nearby items belong together | Keep a title, description and state within the same recognizable Card | A status appears closer to the neighboring Card than to its owner |
| Similarity | Matching treatment suggests matching role | Make all reference pills recognizable as references | A decorative category badge looks actionable because it matches a button |
| Shared region | A boundary implies common scope | Keep editor controls within the editor they affect | Nested boxes imply more hierarchy than the task has |
| Alignment | Shared edges suggest a reading or comparison path | Align Master List titles and their supporting metadata | Every row has a different starting point, making scanning harder |
| Continuity | A visible path suggests a relationship | Briefly reveal source-to-output relationships during composition inspection | Permanent connector lines turn ordinary retrieval into a graph-reading task |
| Figure and background | Stronger separation identifies the active plane | Keep an active editor distinct from the board and desktop behind it | Glass blends all three into competing text layers |

These are useful design conventions, not equations that predict every person's attention. Carbon's current spacing guidance explicitly uses proximity and spacing patterns to communicate relationships; it does not prescribe a universal ratio that solves every layout. [Carbon spacing](https://www.carbondesignsystem.com/building-blocks/foundations/spacing/overview).

Before drawing another separator, try adjusting the relationship. A label should normally sit closer to its own field than to the preceding field. A group needs more space around it than between its tightly related elements. A toolbar can use a short gap between related actions and a larger gap between action groups. This produces structure without adding a new surface around every pair of controls.

On Summon's canvas, grouping has two owners. The system owns relationships inside a Card, picker or editor. The user owns where Cards sit and what their neighborhoods mean. A better internal spacing system should improve the former without automatically regularizing the latter. A deliberately uneven board can be a well-designed personal arrangement.

## 3. Treat space and density as task variables

Whitespace is useful when it separates decisions, frames important content or creates a readable rhythm. It becomes wasteful when it hides useful information, increases pointer travel, or forces unnecessary scrolling. Dense interfaces can be calm when rows, edges and emphasis are consistent. Sparse interfaces can be confusing when every isolated object competes equally.

Use three distinct measures when reviewing density:

- **Information density:** how much relevant content is visible.
- **Interaction density:** how many distinct controls and decisions compete in that area.
- **Visual density:** how much contrast, texture, outlining and movement the eye encounters.

A Master List can have high information density and low visual density. A three-card hero can have low information density and high visual density if all cards glow, tilt and animate. Removing useful rows is not necessarily the right way to make a screen feel calmer.

For Summon, keep the quick-use board recognizable, the editor readable, and the Master List efficient. The marketing page can use larger pauses between ideas. Carbon's productive/expressive type guidance is a useful precedent for changing scale according to the activity rather than according to whether something is technically an app or website. [Carbon type strategies](https://www.carbondesignsystem.com/building-blocks/foundations/typography/style-strategies).

![Original studies of quick use, dense retrieval, and marketing explain how one identity can use three different information densities](images/analysis/foundation-type-and-density.svg)

*Original teaching figure. A recognizable vocabulary can support a compact Card, several list rows, and an expressive headline. The illustrated sizes are compositional studies, not final native-point or CSS-pixel tokens.*

**Review exercise:** double the amount of realistic content, then increase text size. Note which relationships survive. The correct response may be wrapping a description, moving metadata, reducing columns, or offering an inspector. Shrinking all text and hiding half the content are weak default responses.

## 4. Choose typography by role, then by personality

Typography is simultaneously an information system and a voice. Separate those jobs while evaluating it.

**Functional type** must distinguish small letters, punctuation, paths, shortcuts and repeated row titles. **Reading type** must sustain longer passages with suitable line length and line spacing. **Display type** can carry a more distinctive silhouette and emotional tone. One family can cover all three if it has suitable designs; two coordinated families can also work. A third family needs a concrete job, such as code.

Apple's typography guidance favors legible weights, adapting layouts as text grows, and retaining hierarchy at larger sizes. It also treats platform sizes as contextual guidance. Its listed macOS default is not a reason to set the marketing site's body text to the same nominal number. [Apple typography](https://developer.apple.com/design/human-interface-guidelines/typography.md).

### A font audition that resembles the product

Test each candidate in the same small set of actual components:

| Sample | What to inspect |
| --- | --- |
| `Review prompt for customer-facing API changes` | Long-title wrapping, differentiation between title and description, useful truncation |
| `Il1 O0 rn m : ; / \\ @ { }` | Character distinction and punctuation; especially important for commands and references |
| `@ReviewRules + @DirectTone` | Whether a reference remains legible inside its pill and beside ordinary prose |
| `09:41`, `1,240`, `12.5%` | Numeric alignment, separators and stable width when values update |
| A real 200-word Snippet | Reading rhythm, line length, line spacing and punctuation |
| Several languages and emoji in one title | Glyph coverage, fallback behavior, baseline alignment and clipping |
| The same content in light/dark and at enlarged text size | Weight, perceived sharpness and layout resilience |

Judge candidates at actual display scale, not only zoomed into a design tool. A font's nominal size does not determine the visible size of its lowercase letters. Compare the resulting text, not merely equal numerical settings.

Inter is a useful functional reference because its author documents text/display optical sizes, punctuation alternates and tabular numerals. That makes it an option to evaluate, not an automatic brand recommendation. Summon's existing system font paths and account-portal type choices are the baseline to compare against. [Inter, author documentation](https://rsms.me/inter/) · [Existing blueprint](05-design-system-blueprint.md).

### The small decisions that change the result

- Use weight to separate a title from its description before increasing both dramatically in size. Avoid very light small text merely to make a UI feel expensive.
- Give paragraphs enough line spacing for the chosen face and script. Compact controls and long reading passages need different treatment.
- Align short labels to a consistent baseline. Centering their bounding boxes can produce a visibly uneven row.
- Use tabular numerals when changing numbers should retain alignment; ordinary prose need not inherit that treatment.
- Audit ellipses. A long file path may need its distinguishing end preserved, while a Card title may need wrapping. Truncation policy is part of the component, not a global aesthetic choice.
- Treat fallback fonts as part of the design. A missing font should not turn one button into two lines or conceal the action.

There is no universally fastest typeface for every reader. Adobe's research on short reading sessions found substantial differences between individuals' best-performing fonts; that result does not establish the best font for a desktop control or a marketing page. It supports testing with actual readers and preserving reading preferences. [Original research account](https://research.adobe.com/publication/towards-individuated-reading-experiences-different-fonts-increase-reading-speed-for-different-individuals/).

## 5. Use alignment and optical correction together

A grid removes arbitrary placement and makes repeated relationships easy to maintain. It should support the content, not turn every choice into a multiple of one number. The canvas's existing snap grid, the interior of a Card, and a responsive page grid serve different purposes.

Start with a few consistent edges: a Card's title and body, a list's text column, an editor's controls, a page's reading column. Reuse those alignments. Then inspect the apparent result. A triangular play symbol can look off-center inside a button despite having a mathematically centered bounding box. A light outline icon may need a different visible size from a solid icon to carry the same weight. Apple explicitly permits these optical corrections. [Apple icons](https://developer.apple.com/design/human-interface-guidelines/icons).

Use proportion to express relationships rather than to justify an arbitrary formula. A short action tile can be compact; an editor needs enough text measure to read and revise; a hero needs enough product area to explain the workflow. There is no evidence in this research that a golden ratio or a specific corner-radius ratio will make Summon more usable.

**Practical check:** view a toolbar beside its text at normal size, then in a dense screen. Compare stroke weight, visible center, cap height, spacing, and hit area separately. A tiny visible glyph can have a generous invisible target, provided adjacent targets do not overlap or produce ambiguous activation.

## 6. Make color carry a deliberate amount of meaning

Summon has at least four reasons to use color: brand identity, personal categorization, interaction state, and operational status. Those meanings can collide. If a user makes a Card red, the system cannot assume the whole Card's red surface means an error. If every hovered object glows in the brand accent, keyboard focus needs another recognizable expression.

Separate the questions:

| Question | Useful visual responsibility |
| --- | --- |
| What belongs to Summon's identity? | Mark, editorial palette, tone, recurring visual motif |
| What belongs to the user's workspace? | Chosen theme, label colors, images, spatial arrangement |
| Where am I interacting? | Focus outline, selection treatment, active field |
| What happened? | Labeled success, warning, running or failure status |

This division does not require four unrelated palettes. It requires the design to remain interpretable when colors coincide. Add shape, position, icon and text where the meaning matters. W3C's design guidance explicitly recommends avoiding color as the sole signal. [WAI design guidance](https://www.w3.org/WAI/tips/designing/).

![Original state specimens distinguish focus, selection, running, unsaved, local-only, and offline using multiple cues](images/analysis/foundation-state-semantics.svg)

*Original teaching figure. These are proposed visual encodings of distinct meanings, not a claim that every pictured state or component is implemented. Focus can coexist with selection; running can coexist with an error. The eventual component specification must handle combinations.*

Contrast is a relationship between a foreground and its actual background. Test text on its resolved surface, including translucency and images. A foreground token passing against an ideal solid swatch does not establish the same result over a photo or moving Browser content. Dark mode likewise needs its own hierarchy; reversing all values can leave borders too bright, colored surfaces too dominant, and selected states unclear. The existing [contrast principles](02-design-principles.md#10-treat-accessibility-and-input-behavior-as-core-craft) define the numerical guidance.

Perceptually oriented color spaces such as Oklab/OKLCH can help tune ramps and gradients. They do not automatically produce accessible pairs. The current CSS Color specification documents those spaces and gamut mapping; final rendering still needs checking in the supported environment. [CSS Color 4](https://www.w3.org/TR/css-color-4/).

## 7. Give icons a consistent grammar and understandable verbs

An interface icon is a compact cue, not a miniature illustration. Begin with the action's name, then select an appropriate symbol. A diagonal arrow might suggest opening somewhere else; it is a poor default for copying text. A spark can suggest enhancement without telling someone what will happen. Labels should resolve consequential ambiguity.

Keep stroke weight, corner character, detail level and perspective coherent. Adobe's Spectrum 2 guidance uses an outline vocabulary and simple metaphors; it is evidence for internal consistency, not evidence that all interfaces should switch to outline icons. [Spectrum icon fundamentals](https://spectrum.adobe.com/page/iconography/).

In Summon, use platform symbols where appropriate for familiar controls and a controlled shared metaphor across platforms. Card type, action and status are distinct concepts. A Terminal icon identifies the object; a Run control starts something; a Running label describes current state. One decorative glyph should not have to communicate all three.

The app icon and wordmark have different duties. They must be recognizable at the Dock/taskbar, in a download area and at small size. They can be more expressive than utility glyphs. Exploring those brand assets belongs with a selected direction; reusing another company's symbol or custom lettering would undermine a distinct identity.

## 8. Write the interface before polishing it

Words change layout and expectations. A generic “Continue” saves a small amount of space but may conceal whether the next step creates an account, starts a command or saves a copy. A concise specific verb often improves both the interaction and its visual hierarchy.

Use **action + object** when needed: “Copy resolved text,” “Open in browser,” “Restore this version.” Use local context to keep ordinary labels short: “Copy” is sufficient when its object is unmistakable. State messages should identify the relevant object and a useful next step. W3C's cognitive-accessibility guidance favors familiar vocabulary and explanations for new meanings. [Clear words](https://www.w3.org/WAI/WCAG2/supplemental/patterns/o3p01-clear-words/).

For Summon, make an unfamiliar concept concrete at first encounter: a reference reuses another Card's content; a Profile holds a workspace; a local-only item stays on this device under the actual supported contract. Avoid forcing “DAG,” “node,” or “spatial OS” into basic controls. Those terms can belong in technical explanation without becoming the user's entry requirement.

Design empty states as beginnings of tasks. A new workspace needs a useful starting action and enough context to understand it. A search with no results needs the query and an obvious way to change it. An unavailable capability needs an explanation of availability. Giving all three the same friendly illustration would conceal three different problems.

## 9. Make the visual system survive different people and content

Accessibility is not a separate aesthetic. It exposes whether the hierarchy is robust. A clear focus outline, readable secondary text, larger text layout and a solid material alternative are all opportunities to improve the ordinary product.

The web text-spacing criterion requires content to tolerate specified user overrides without losing content or functionality; it does **not** require those exact values as the default design. Use the real override test, including line height, paragraph spacing, letter spacing and word spacing. [WCAG text spacing](https://www.w3.org/WAI/WCAG22/Understanding/text-spacing.html).

Translation can substantially change both width and height, particularly for short labels. Treat example English copy as one content case. Test long words, taller scripts, mixed-direction content, dates, numbers and punctuation. W3C's internationalization guidance recommends flexible layouts and warns against fitting translated text tightly inside graphics. [Text size in translation](https://www.w3.org/International/articles/article-text-size.en.html).

Right-to-left adaptation needs semantic judgment. Controls that follow reading direction can mirror; user-owned canvas positions should not be casually inverted. Commands and paths need to remain correct when embedded in another script. Apple's RTL guidance distinguishes what should reverse from content that retains its direction. [Apple RTL](https://developer.apple.com/design/human-interface-guidelines/right-to-left.md). This is a design-review requirement for future supported locales, not a claim that all localization is already implemented.

Finally, a spatial interface needs a meaningful nonvisual structure. Titles, types, states and available actions must be represented beyond pixels; keyboard and assistive-technology navigation need an understandable sequence. The exact interaction model belongs in the existing accessibility and workspace owners. The visual research should supply the semantics those owners must preserve.

## 10. Review craft with a repeatable sequence

Use this sequence on a real screen, not an isolated component gallery:

1. **Read the task.** Identify the user's next decision and expected outcome.
2. **Remove the styling mentally.** Check grouping, action names and reading order.
3. **Inspect the type.** Read real titles, paragraphs, symbols, numbers and mixed-language content at actual scale.
4. **Inspect relationships.** Compare internal gaps, group gaps, edges and optical alignment.
5. **Inspect meaning.** Distinguish identity, category, interaction and operational state.
6. **Stress the design.** Add long content, density, large text, a busy desktop, dark mode and reduced effects.
7. **Use it repeatedly.** Check whether controls remain easy to locate and whether motion becomes tiring.

For Summon, the useful standard is a coherent, readable, identifiable system that stays dependable under real work. The [principles](02-design-principles.md) describe the intended behavior; [modern materials and effects](03-modern-visual-language-and-effects.md) describe the available expression; the [design-system blueprint](05-design-system-blueprint.md) explains how adopted decisions would connect to existing owners.

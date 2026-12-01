# Research method and cross-company findings

Research snapshot: **1 December 2026**. Recommendations below are synthesis for Summon; they are not claims that a particular visual style has been experimentally proven best.

## What “best design companies” means here

There is no objective league table that makes Apple, Linear or a small Mac-app studio universally best. A useful reference set contains companies with visible, inspectable design practice: public systems, detailed redesign accounts, carefully maintained applications, strong editorial identities, or unusually good solutions to a relevant interaction problem. Different strengths matter at different layers.

| Research group | Companies | Why this group matters |
| --- | --- | --- |
| Platforms and systems | Apple, Google, Microsoft, Adobe, IBM, Atlassian, Slack, Canva | Materials, accessibility, interaction states, semantic tokens, complex workflows, and adaptation across surfaces. |
| Productivity and desktop craft | Linear, Notion, Raycast, Cultured Code / Things, Craft, Shiny Frog / Bear, Doist / Todoist, Readdle / Spark | Frequent actions, keyboard use, hierarchy, calm density, editing, progressive disclosure and expert speed. |
| Brand and marketing craft | OpenAI, Anthropic, Squarespace, Figma, Framer, Webflow, Vercel, Dropbox | Product explanation, identity, typography, editorial systems, motion and the relationship between product and marketing. |

The company studies contain the actual sources, publication dates, images and adopt/adapt/avoid analysis. A polished homepage is not evidence of a polished app; a mature design system is not proof that every product using it is easy to use. Both distinctions matter when borrowing.

## Evidence method

1. **Inspect current primary sources.** Prioritize official product pages, design systems, release notes and designers' accounts of their own work. Use recent work where it changes the lesson; keep older foundational material explicitly dated.
2. **Separate source authority.** A normative standard specifies a requirement; a design-system guideline specifies its owner's practice; a company research report describes its study; a marketing page makes product claims. None is interchangeable with independent comparative evidence.
3. **Inspect images.** Save real source images, identify the actual visible subject, and distinguish application screenshot, marketing composite, brand specimen and explanatory comparison. A still image cannot demonstrate focus behavior, animation quality, input latency or accessibility.
4. **Translate into Summon decisions.** Explain which problem the pattern solves, where it belongs in Summon, the cost of adopting it, and what should not be copied.
5. **Use comparable concepts.** The six direction boards use the same content and core workflow. Differences in layout detail, typography, color and material are intentional; they do not imply different feature scope.

The reference corpus is broad enough to avoid a single-company imitation, but is not an exhaustive history of design. The date of a source is preserved in the source register. An undated current page is labeled current at retrieval, not called a new redesign.

## Finding 1: visual restraint is an allocation of attention

Linear's current refinement, Notion's spacing work, and Bear's editing emphasis all offer ways to reduce competition around content. That does not mean every control should be pale, hidden or tiny. The useful distinction is between low visual competition and low discoverability. The former helps a work surface; the latter makes it harder to operate. See [productivity studies](company-studies/02-productivity-and-desktop-craft.md).

**Summon application:** Give a card one obvious identity and primary action. Expose secondary utilities on focus/hover or in a consistent menu, while retaining accessible names and a visible path for newcomers. Keep the Master List effective when a board is unfamiliar or crowded. Do not treat an empty screenshot as the only valid definition of calm.

## Finding 2: modern materials have a role

Apple's materials guidance and Microsoft's Fluent system distinguish content from the controls and transient surfaces around it. The important lesson is the relationship between layers, not a particular blur radius. Clear type, controlled opacity and a stable content plane matter more than physically elaborate refraction. See [platform studies](company-studies/01-platform-and-system-design.md).

**Summon application:** The background veil communicates that the workspace is temporarily above the desktop. Card content must remain readable on top of any app. The toolbar or a transient picker can feel lighter than a text editor. A solid high-contrast fallback is a first-class state, not a broken version of the glass design.

## Finding 3: strong brands do not apply one density everywhere

Editorial brands can use large type, photography and generous pauses on a homepage while keeping account settings compact. Creative platforms can advertise through expressive color while making complex editing tools predictable. Figma's account of its UI3 refinement is particularly useful because it describes tradeoffs in floating chrome rather than presenting every fashionable treatment as an improvement. See [brand studies](company-studies/03-brand-and-marketing-craft.md).

**Summon application:** Use a family resemblance across the marketing site, account portal and desktop app: shared wordmark, tonal palette, icon character and a small motion vocabulary. Let each surface use the density appropriate to its task. Do not copy a homepage's spacious hero into the Master List.

## Finding 4: expert speed and first-use clarity need separate support

Raycast's keyboard-oriented design, Things' adaptive controls, and Todoist's quick-entry work are useful because they address interaction rather than decoration. A shortcut can speed a learned task, while visible actions help people learn it. Those are complementary paths. See [productivity studies](company-studies/02-productivity-and-desktop-craft.md).

**Summon application:** Keep direct spatial selection, keyboard navigation and search available. Show contextual shortcut hints next to real actions. A new user should succeed with one useful sample card before being asked to understand references, profiles or advanced tools.

## Finding 5: spatial memory is a design hypothesis to support and test

Microsoft Research's *Data Mountain* study found advantages for a particular spatial document-retrieval interface over the comparison used in that experiment. It is relevant historical evidence for the value of stable placement, not proof that spatial layouts always beat search or that Summon makes every user faster. Recognition-based UI guidance likewise supports visible cues without eliminating the value of recall for experts. [Data Mountain](https://www.microsoft.com/en-us/research/publication/data-mountain-using-spatial-memory-for-document-management/) · [Recognition and recall](https://www.nngroup.com/articles/recognition-and-recall/).

**Summon application:** Preserve intentional position, size and recognizable labels. Do not automatically reorder a personal board to make a marketing-perfect grid. Keep search for forgotten names, large collections and unfamiliar boards. Evaluate spatial selection after repeated use, not only in a first-time test.

## Finding 6: useful expressiveness has a limited vocabulary

Material's expressive work, Canva's editor, Dropbox's brand system and Framer's site craft show different ways to use shape, color and motion. The lesson is not that all four styles belong in one interface. Each coherent system assigns meaning to a small set of choices. See the platform and brand studies for the source-specific distinctions.

**Summon application:** Choose one default structural grammar, a few stable state signals, and a deliberate place for delight. User themes may alter tone and material without changing what “focused,” “running,” “unsaved” or “local-only” means.

## Finding 7: trust is visible in recovery and scope

For a local-first tool that already runs Terminal commands and may later add broader action chains and sharing, visual polish includes understandable consequences. The source systems repeatedly distinguish state, hierarchy and scope; Summon's own sync designs already make these operational concerns concrete. A quiet interface must still surface an unsaved edit or unresolved conflict. [Existing sync UI owner](../../../docs/projects/personal-cloud-sync-ui-design.md).

**Summon application:** Keep local-only, synced, shared, running and failed states distinguishable without permanent noise. Explain what an action touches before it can surprise the user. Retain undo/history where the existing product supports them; do not use calming language to conceal uncertainty.

## What the research does not establish

- It does not prove which six-direction candidate Mike will prefer or which will convert best.
- It does not validate market-size, pricing, time-saving or regulatory claims in the product-ideas document.
- It does not certify accessibility or speed from screenshots.
- It does not require adding every studied pattern, component or future widget.
- It does not replace accepted appearance, sync, platform or privacy contracts.

The practical result is a set of design principles, a shortlist of visual directions, and a concrete way to evaluate them. It is deliberately smaller than the combined feature set of the companies studied.

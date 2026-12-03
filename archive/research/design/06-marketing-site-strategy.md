# Marketing-site strategy and brand expression

**Design exploration · 2 December 2026.** The site should make an unfamiliar product immediately understandable, desirable, and easy to try. This is a proposed strategy for Summon's future marketing site; the existing [`web/`](../../../web/) is an account portal. Release availability, pricing, and final brand choices remain with their existing owners. [Repository context](00-repository-and-product-context.md) distinguishes current work from the longer-term [product vision](../../../PRODUCT_IDEAS.md).

## 1. Explain the useful moment before the category

Summon's strongest story is a short transition: a person is working, brings familiar tools above that work, uses one, and continues. The arrangement persists even though the interface disappears. That pairing—temporary presence, durable personal arrangement—is more specific than a promise to improve productivity.

The site must communicate three ideas in order:

1. **Immediate utility:** useful snippets and tools are close at hand while working in another app.
2. **Personal structure:** people arrange recognizable cards and return to the same places; the Master List supports search when they need it.
3. **Reusable composition:** a piece can be used by other pieces, so a workspace can become more useful without duplicating everything.

These are grounded in the existing [overlay](../../../docs/features/platform/overlay-lifecycle-and-focus.md), [workspace](../../../docs/features/workspace/README.md), and [Snippet](../../../docs/features/cards/snippet-cards-and-composition.md) contracts. Future widgets, automation and collaboration extend the idea. They do not need to fill the opening screen.

**Recommended positioning to test:** a personal workspace that appears above the app you are using. “Spatial workbench” is useful language after a demonstration. “Widget OS,” “DAG,” and “personal operating system” describe ambition or architecture, but ask a first-time visitor to do too much interpretation.

| Message level | Working copy | Job it does |
| --- | --- | --- |
| Short headline | **Your work, within reach.** | Creates a broad emotional promise. Requires a concrete subhead. |
| Concrete subhead | **Bring your snippets and tools above the app you're using. Arrange them your way, use what you need, and get back to work.** | Explains what appears, where it appears, and what happens next. |
| Composition section | **Keep the pieces. Reuse the work.** | Introduces the benefit of references before their mechanics. |
| Spatial section | **Put useful things where you know to find them.** | Explains user-owned arrangement without claiming universal retrieval superiority. |
| Closing invitation | **What would you keep within reach?** | Prompts a personal use case after the product has been explained. |

The copy is a testable proposal, not a settled slogan. Compare it with **“The workspace you bring to your work”** for clarity and **“Build a workspace from your best ideas”** for a composition-led audience. A visitor should not have to infer that Summon is a desktop app, that cards can be arranged freely, or that some cards perform actions.

## 2. Choose an initial use case without shrinking the ambition

The vision describes twelve audiences. A homepage cannot tell twelve equally detailed stories at once. Start with one concrete job that the available product supports, then show a small number of variations on the same idea. Audience selection is a positioning hypothesis, separate from visual preference.

| Initial emphasis | Strong demonstration | What it makes easy to understand | Risk to test |
| --- | --- | --- | --- |
| People composing recurring prompts and instructions | A review prompt contains reusable rules and a tone snippet | The combination of fast retrieval and composition | Looking like a prompt library with no broader utility |
| Developers and technical operators | A Snippet beside a Browser and a correctly labeled Terminal | A personal tool surface across existing apps | Making nontechnical visitors think the product is not for them |
| Writers, founders and people handling recurring communication | Reusable response pieces beside a research/reference card | Familiar everyday work and immediate usefulness | Looking like an ordinary notes app or text expander |
| Visual organizers and creative generalists | Several recognizable cards, different sizes and label styles, returning to the same positions | Ownership, personal expression, and recognition | Suggesting decorative organization without a clear action |

Start the research with the recurring-prompt example because it exposes existing composition. Include communication and technical variants to test whether the idea travels. This is a reasoned starting point, not evidence that one segment has greater willingness to pay. Do not use the illustrative pricing, time savings, or medical/compliance claims in `PRODUCT_IDEAS.md` as market evidence.

A useful interview question is “What would you put in this for a task you did yesterday?” It produces a more concrete signal than “Would you use a spatial productivity platform?” Keep roles and demographics secondary to the actual recurring task.

## 3. Learn the structure of strong sites, not just their palettes

The [brand and marketing studies](company-studies/03-brand-and-marketing-craft.md) examine ten current homepages alongside their companies' design accounts. Their useful differences are structural:

- OpenAI and Claude put product entry very early. That makes sense for a familiar service; a new desktop category needs more explanation before asking for setup.
- Framer and Linear organize proof around work progressing through a system. Summon can show a small complete job rather than enumerate features.
- Squarespace shows what customers can create. Summon's equivalent is an attractive, plausible workspace whose contents reveal a real use.
- Webflow lets different roles recognize their own problems. Summon can begin with a few useful examples and add audience pages when evidence supports them.
- Raycast places compatibility beside download. That matters for Summon's platform and edition choices.

These are observations of public pages, not conversion studies. Large companies have existing awareness, customer evidence, and product breadth that Summon should not simulate. A logo wall, enterprise navigation, or twelve-segment solution menu would create promises and maintenance work before they help a visitor.

## 4. Make the identity belong to the product

A color palette does not provide enough identity. Summon has three unusually useful sources of visual character: **an arrangement that stays familiar, a surface that arrives when called, and pieces that can be composed**. Build the brand around one of those relationships, with the others supporting it.

![Original brand-grammar study: stable arrangement, temporary layer, and reusable pieces as three sources of Summon identity.](images/concepts/marketing-brand-grammar.svg)

*Original conceptual diagram. These are visual motifs to explore, not logos, app screenshots, or proposed changes to card behavior.*

### Three plausible motifs

**Familiar arrangement.** Repeat a small asymmetrical group of differently sized planes across the website, launch artwork and help illustrations. Its recognizable proportions can survive a change of color or theme. Keep the group visibly purposeful: a large piece of text, a compact reference, a useful tool. Randomly floating rectangles would lose that meaning. This motif is especially compatible with Playful Modular.

**Temporary layer.** Use an open frame, a controlled veil, or a brief arrival-and-settle gesture to express that Summon joins the current context. The desktop remains legible as the place work continues. It suits Quiet Studio and Luminous Field. The risk is slipping into portals, halos and spectacle that imply magic rather than a dependable desktop tool.

**Reusable pieces.** Let a small labeled fragment recur within different larger compositions in diagrams, editorial layouts, and explanatory motion. It suits Editorial Workbench and a composition-led positioning. Avoid permanent node wires everywhere; a relationship can be explained once without turning the whole brand into a workflow editor.

These are alternatives to prototype, not ingredients to combine indiscriminately. The best candidate should remain recognizable as a monochrome thumbnail and understandable in a motionless illustration.

### What should stay consistent across app and site

Carry a small number of relationships across surfaces: the mark/wordmark, a type pairing, a characteristic composition, the shape of small utilities, the tone of instructions, and a purposeful motion rhythm. The app's theme system controls colors and materials; the marketing site can use one deliberate editorial presentation. Brand consistency does not require every user's workspace to use the website's accent.

Explore the identity at actual sizes: a menu-bar symbol, application icon, small favicon, wordmark in a narrow header, onboarding title, full-width hero, and monochrome documentation image. A delicate detail that works only on a giant hero is not a complete identity system. Resolve licensing and language coverage before choosing production fonts. The reference brands' fonts and artwork are study material, not Summon assets.

### Compare three genuine points of view

Prototype **A — Quiet Studio**, **B — Editorial Workbench**, and **D — Playful Modular** against identical content and tasks. A explores familiar native calm; B a thoughtful editorial voice; D constructive energy and ownership. Each must be readable, accessible, fast, and precise. Those requirements do not make neutral minimalism the automatic winner. Use C to challenge density, E to challenge reading comfort, and F to explore atmosphere. The [six directions](04-design-directions.md) own the full comparisons.

## 5. Demonstrate a complete loop with honest product evidence

The hero should contain one useful action in context. A full desktop frame establishes that Summon appears over other work; a readable detail makes the action clear. Use a normal application and neutral example data. Avoid a full-screen Summon window that makes the product look like another destination.

A proposed 12–18-second film has four beats. Timing here is editorial pacing, not a measured application response or an animation requirement.

| Beat | What the viewer sees | What the viewer learns | Capture discipline |
| --- | --- | --- | --- |
| 1 · Need | An unfinished review or reply in another app | There is a small recurring piece of work to do | Use an understandable task; avoid private content and a wall of code. |
| 2 · Arrival | The configured shortcut and a familiar arrangement above that app | Summon appears where work is happening | Keep surrounding context visible. Show real invocation and responsiveness without concealing latency. |
| 3 · Useful action | A clearly labeled Snippet is copied; the relevant text appears in the destination | A card performs an understandable action | Baseline footage can show copy followed by the user's paste. Demonstrate Auto-Paste separately with its Direct-edition conditions. |
| 4 · Continuation | The original task resumes, with the useful material in place | The interaction has a clear end and preserves context | Keep focus restoration and dismissal faithful to the captured build. |

Show one continuous successful path before adding another example. A composition film can then expose a rule snippet, the `@` reference inside a review prompt, and the resolved result. Preserve the distinction between source, reference and output. Updating a shared piece is useful proof; numbers such as “saves 10 hours” are not substitutes for it.

Give the film a meaningful poster, a visible play/pause control, captions for essential actions, and a text explanation. A person who never plays it should still understand the product. The opening poster can show the desktop and Summon together, with a short caption identifying the relationship. Marketing annotation should be visually distinct from app UI.

Use an optional second example for sustained work inside a Browser or Terminal. That explains why Summon sometimes remains open. Do not imply that every card immediately copies, runs, or dismisses the workspace.

## 6. Arrange the page as a sequence of decisions

A good sequence answers the next likely question while retaining a short path to download. It does not require visitors to finish a theatrical story before acting.

![Original desktop and mobile content architecture: headline and action, contextual proof, reusable composition, personal examples, trust, and a suitable next step.](images/concepts/marketing-responsive-story.svg)

*Original content wireframe, deliberately neutral. It defines reading order and image intent, not final typography, pixel dimensions, or release availability.*

| Section | Question to answer | Proof and proposed copy | Visual rhythm |
| --- | --- | --- | --- |
| Hero | What is this, and is it useful to me? | Concrete subhead, contextual demo, appropriate primary action | One dominant demonstration with breathing room; no competing announcement pile. |
| Familiar place | Why arrange cards? | Return to the same useful group; show Master List/search as a complement | A close detail beside concise explanation; stable card positions across the sequence. |
| Reuse and compose | Why is this more than saved text? | “Keep the pieces. Reuse the work.” Show one reference and its resolved output | A focused explanatory sequence with a clear reading order. |
| Useful in different work | Could it fit my day? | Three plausible profiles built from supported cards, with one task each | Comparable examples; the same frame and caption style allow meaningful comparison. |
| Make it yours | Can it feel comfortable and familiar? | A few themes shown with the same content | Controlled change in atmosphere; avoid presenting all themes as tiny indistinguishable thumbnails. |
| Trust and fit | What happens to my work? | Local storage, optional services, edition boundaries, and a plain link to detail | Quiet text and a simple diagram; no generic shield illustration claiming security. |
| Next step | What can I use today? | Verified requirements, edition choice, release state, and a working destination | A decisive action and enough context to choose correctly. |

Use variation in **scale and structure**, not a different visual trick in every section. A large product view, a tight text/image pair, a restrained comparison, and a quiet trust section can create rhythm. A card grid is appropriate for parallel use cases; a process deserves a sequence. Filling every section with equal-sized tiles hides those differences.

The navigation can begin with **Product, How it works, Download, Help**, plus a quieter **Account** link. Add Pricing when plans and purchase paths are approved. Deep pages should answer real recurring questions: platform/edition fit, privacy/data behavior, release notes, and setup. Avoid adopting the navigation size of a mature platform before Summon's content needs it.

## 7. Design the phone story separately

The marketing site must work on phones even when the product being marketed is a desktop app. Do not shrink a 1440-pixel desktop capture until the card labels become texture. Show enough of the desktop to establish context, then switch to a legible crop or a stacked sequence for the action and outcome.

The [Vercel homepage specimens](company-studies/03-brand-and-marketing-craft.md#7-vercel--semantic-precision-with-a-broader-expressive-range) provide a concrete reference: separate desktop and mobile artwork adjusts the framing of the same customer example. Responsive art direction changes the composition to preserve meaning; serving a smaller file alone does not accomplish that. The browser's [`picture` mechanism](https://web.dev/learn/images/prescriptive) can deliver those alternatives, while ordinary responsive image selection handles file size and resolution.

On a small screen:

- Keep the product explanation, primary action, and platform label together.
- Turn a three-part composition explanation into a vertical sequence with text outside the image.
- Keep visible controls for switching examples; do not require hover or a precise horizontal swipe.
- Let long headings wrap naturally. Never make tiny type the solution to a dramatic desktop line break.
- Preserve native scrolling and a predictable back action. Sticky navigation should earn its space and leave focused content visible.

For a mobile visitor, explain that this is a desktop app and offer a useful route to requirements or a copyable download-page link. An email reminder is an optional service to design deliberately, not a required signup gate or an assumption that the site already has email infrastructure.

## 8. Use motion and interactivity to increase understanding

Choose the least complex demonstration that explains the idea. Begin with an image and optional film. Add a small interactive example only when it reveals something the film does poorly—for example, changing a reusable rule and seeing two composed outputs update. Label it as an example with synthetic data. It should neither request clipboard access nor pretend to operate the visitor's desktop.

| Technique | Useful purpose for Summon | Boundary |
| --- | --- | --- |
| Brief material reveal | Establish a temporary layer above ongoing work | Keep content stable; avoid distortion through text or recurring entrance delays. |
| Reference highlight | Trace a reusable piece into a composed result | Preserve reading order and provide the same explanation without animation. |
| Theme comparison | Show personal expression within one structure | Use a small comparable set; no misleading changes to feature content. |
| Scroll-linked progression | Explain a multi-stage relationship when ordinary sections are insufficient | Retain normal scroll control and a static route; do not lock the page until an animation finishes. |
| Gradient, grain, shader or 3D accent | Establish a chosen brand mood in a contained area | Keep a meaningful poster/fallback and a clear main subject. The effect is optional to comprehension. |

Modern work from Figma, Squarespace and Dropbox demonstrates a broad expressive vocabulary, including typography, motion and playful imagery. It does not establish that every modern site needs every effect. Their [company studies](company-studies/03-brand-and-marketing-craft.md) separate documented intent from our design judgment. Make expressive moments a deliberate part of A, B or D, rather than adding a fashionable glow to an otherwise unrelated identity.

A looping hero needs actual user control. WCAG's [Pause, Stop, Hide](https://www.w3.org/WAI/WCAG22/Understanding/pause-stop-hide.html) criterion covers automatically starting movement lasting more than five seconds alongside other content, with an essential-activity exception; auto-updating information has its own condition. Merely pausing while a pointer hovers is insufficient. Separately, [Animation from Interactions](https://www.w3.org/WAI/WCAG22/Understanding/animation-from-interactions.html) is a **Level AAA** criterion. Respecting reduced-motion preferences is a sensible Summon design commitment without mislabeling that criterion as AA. Provide static or instant alternatives to nonessential travel, scaling, parallax and looping effects.

## 9. Make download and edition choice understandable

The primary action should accurately name its outcome: **Download for Mac**, **Compare editions**, or **See the preview**, depending on verified readiness. Pair it with the relevant system requirements. The current [Raycast page](https://www.raycast.com/) is a useful example of requirements adjacent to the download decision, rather than buried in support documentation.

Detected platform can suggest a starting choice, but preserve explicit access to all supported platforms. A Windows visitor may be researching for a Mac, and a phone visitor may intend to install later. Keep edition comparison brief and focused on user-visible consequences. A visitor should not need to understand distribution architecture to discover whether a Terminal example or Auto-Paste is available to them.

Show the version and release channel where they matter. Keep account sign-in visually separate from local installation. Link to the existing portal for account management, and avoid implying that an account is required for the local-first core. Do not add a newsletter popup, assistant widget or mandatory email step ahead of a visitor's chosen action merely because other sites use one.

## 10. Build credibility with evidence appropriate to the claim

Use real product behavior first, then carefully attributed customer evidence when it exists. A beautiful screenshot can prove an arrangement exists; it cannot prove time saved, reliability under every OS condition, or accessibility conformance.

| Proposed claim | Evidence required before publication |
| --- | --- |
| A capability is available | It works in the named downloadable build and edition; record the capture version. |
| Invocation is exceptionally fast | A defined measurement on representative hardware/builds; distinguish the repository target from a result. |
| Work stays local | Exact data flows: local core, Browser networking, optional sync, and any connected service. |
| A customer benefits | A real attributable experience with permission; no invented testimonials or borrowed customer logos. |
| A price or plan is offered | Approved commercial terms and a working purchase path. |
| A future workflow is possible | Explicitly labeled exploration, separated from the current product demonstration. |

Do not market “local-first” as “nothing ever uses the network.” Explain boundaries in ordinary language. Avoid compliance badges, absolute privacy promises or encryption language that the current contract and release evidence do not support. The [release](../../../docs/maintainers/app-store-release.md) and [sync](../../../docs/maintainers/personal-cloud-sync.md) owners retain those facts.

## 11. Give the voice precision and personality

Use concrete verbs and nouns before abstract claims. “Copy a composed review prompt” is clearer than “unlock your workflow.” “Change a rule once; reuse it in related prompts” explains composition without graph terminology. Describe the user's useful result, not the internal object model.

Keep the voice warm and capable. A playful brand can use vivid headlines while giving plain instructions. An editorial brand can sound thoughtful without becoming solemn. A technical brand can be exact without treating every user as an engineer. Reserve wit for low-risk moments; download requirements, data behavior and error recovery deserve direct language.

Do not infer that every visitor wants AI. Show reusable prompts where they are useful, alongside other supported work. The broader ambition is personal agency over tools and information. That gives the brand room to grow beyond today's feature set without claiming an unbuilt assistant.

## 12. Treat implementation quality as visible design

The following are proposed delivery constraints, not test results for a site built in this research:

- **Semantic content:** real headings, links and buttons; useful image alternatives; meaningful reading order; no essential promise embedded only in an image. Decorative imagery can have an empty alternative; explanatory imagery needs equivalent information.
- **Accessible operation:** target WCAG 2.2 AA with keyboard navigation, visible focus, contrast, text zoom/reflow, captions and non-hover interaction. Normal text generally needs [4.5:1 contrast; qualifying large text 3:1](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html). The [24 × 24 CSS-pixel AA target criterion](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html) includes exceptions; choose more comfortable targets where appropriate. [Sticky content must not hide focus](https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html).
- **Fast first meaning:** the headline, poster and primary action should work before optional animation loads. Use explicit image/video dimensions, appropriately sized assets and deferred secondary media. Avoid making a custom font or canvas render a prerequisite for understanding the page.
- **Measured loading and response:** use current [Core Web Vitals](https://web.dev/articles/vitals) good thresholds—LCP ≤2.5 seconds, INP ≤200 milliseconds, CLS ≤0.1—at the 75th percentile, assessed separately for mobile and desktop. Establish an actual media budget after measuring the proposed design.
- **Robust content:** meaningful page titles and link previews, stable section URLs, comprehensible missing-media states, and accurate update dates. These help people share and revisit the product, not just discover it once.

A polished site has no surprising layout jumps, clipped captions, silent downloads, dead end forms, or unreadable screenshots. These details are as much part of its character as its headline typeface.

## 13. Evaluate comprehension before optimizing clicks

Test one complete journey: identify what the product is, recognize a personal use, select an appropriate edition, find installation guidance, and complete a useful first action. Ask people to explain the product in their own words before giving them its terminology. Watch where they mistake the spatial board for a dashboard, a notes app, a clipboard history, or an AI chat window.

Compare A/B/D with the same hero content and functionality; then test different headline/use-case combinations separately. Otherwise a better story may be incorrectly attributed to a prettier theme. Include motion-disabled viewing and a phone-sized presentation in comprehension tests. Test the composition example with people who have never used `@` references.

Initial qualitative signals are correct understanding, a concrete personal use, confidence about data/platform fit, and successful first useful work. Downloads and video plays are intermediate signals. If later measurement is warranted, define consent and observation before collecting events; card content and clipboard text are unnecessary for this purpose. The existing local-first commitments remain controlling.

The next design output should be a small coherent set: one desktop homepage, its phone presentation, a truthful download decision, and one complete captured workflow in each shortlisted brand direction. That provides enough evidence to choose a language before building a large site or brand manual. [Validation and adoption](07-validation-and-adoption.md) owns the broader research method; [`THM06`](../../../docs/maintainers/appearance-and-themes.md#thm06--design-language-and-marketing-research) and [`OQ-VIS-01`](../../../docs/maintainers/needs-design.md#visual-language-and-marketing-direction-oq-vis-01) own the next decision.

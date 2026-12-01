# Marketing-site strategy

**Status: proposal for design exploration, 1 December 2026.** This document defines a product story and evaluation plan. It does not claim the site exists, approve release copy, set pricing, or establish availability. The repository’s existing [`web/`](../../../web/) is an account portal; a marketing site is a separate audience and content problem. Current behavior, implementation status, and remaining release verification are summarized in [Repository and product context](00-repository-and-product-context.md).

## 1. Position around the moment Summon improves

The recommended positioning is **a personal workspace that appears when you need it**. Lead with the transition between a person’s current task and their reusable working material. The strongest differentiator to demonstrate is the combination of quick access, familiar spatial placement, and useful card behavior. “Productivity platform” is too broad to explain that experience; a catalogue of future widgets would make the first use harder to understand.

Proposed headline: **“Your work, within reach.”** Proposed supporting copy: “Bring your snippets and tools above the app you’re using. Keep useful things where you know to find them, then get back to work.” These are starting points for comprehension testing, not finished brand copy. Pair the words with a real workflow so “workspace” cannot be mistaken for another full-screen dashboard. The [feature overview](../../../docs/features/README.md) and [overlay specification](../../../docs/features/platform/overlay-lifecycle-and-focus.md) ground this promise; the under-150-ms interaction target remains an engineering target until measured in the release build.

## 2. Start with an audience hypothesis

The initial hypothesis is people who repeatedly move reusable material between working contexts: developers, technical founders, researchers, support specialists, and operators. The shared need is recurring retrieval and composition. Do not assume they all want an elaborate automation system or already understand spatial interfaces.

Recruit across that range for short design reviews. Ask participants to explain what Summon does after seeing the hero, name something they would put in it, and distinguish it from a launcher, notes app, or clipboard history. Favor language that produces a concrete intended use. A technically precise site that only resonates with developers may be a deliberate launch choice, but it should be a choice supported by audience evidence.

## 3. Make the hero demonstrate a complete loop

Use one continuous capture of the actual downloadable edition, with readable content and the surrounding desktop visible. A proposed 12–18-second demonstration has four beats:

1. **Working context.** A person is drafting a response or working in an editor. Show the unfinished task long enough to make the need clear.
2. **Summon.** The configured shortcut brings a small, recognizable card arrangement above that app. Show the shortcut as a caption; do not imply one universal shortcut when it can be configured.
3. **Use.** Select a useful Snippet card. Show the resolved text being copied and, where supported and enabled, pasted into the destination. The edition and permission assumptions should be visible in the demo notes.
4. **Return.** Finish on the original task with the useful material in place. The disappearance and restored context are part of the product story.

The [Snippet contract](../../../docs/features/cards/snippet-cards-and-composition.md) specifies copy, optional Auto-Paste, and failure behavior; the [focus contract](../../../docs/features/platform/overlay-lifecycle-and-focus.md) specifies return behavior. Capture those actions faithfully. Avoid speed ramps that disguise latency, simulated success notifications, or an endless montage that never shows an outcome.

Offer a clear play/pause control, a static poster with the same meaning, and a short text transcript. An optional second demonstration can show longer interaction inside a Terminal or Browser card. Explain that sustained tool use is another mode; the opening example should remain easy to follow.

## 4. Build the information architecture around questions

Use a compact main navigation: **Product, How it works, Download, Help**, with **Account** as a secondary link into the existing portal. Add Pricing only when approved plans and purchase paths are real. Proposed supporting pages are an edition/platform comparison, privacy and data behavior, changelog, and help. These are content recommendations, not instructions to change existing routes.

| Homepage section | Visitor’s question | Proposed content and evidence |
| --- | --- | --- |
| Hero and demonstration | What is this, and when would I use it? | One sentence, one complete workflow, one primary action appropriate to release status. |
| Familiar places | Why use a canvas? | A modest arrangement of recognizable cards; show the same positions when Summon returns. Explain profiles and the searchable Master List as complementary ways to find work. |
| Reuse and compose | What makes this more than saved text? | A concrete `@` composition example: update shared review rules, then show the resolved output in a containing Snippet. Keep source, reference, and result distinguishable. |
| Tools in context | Can I do more here? | Snippet, Terminal, and Browser examples with the correct platform/edition labels. Explain one useful outcome per card type. |
| Make it familiar | Can it fit my way of working? | A few coherent themes and profile examples. Use the same content across themes so the choice remains about atmosphere and readability. |
| Trust and fit | What stays local, and what needs a service? | Plain language about local workspace storage, networked Browser content, optional account/cloud behavior, and export. Link to the full explanation. |
| Availability and next step | What can I install today? | Verified platform requirements, edition differences, version/release status, and the appropriate installer or preview action. |

Use progressive disclosure for detailed capability comparisons and technical explanations. NN/g’s [progressive-disclosure guidance](https://www.nngroup.com/articles/progressive-disclosure/) is a historical interaction principle, published in 2006; it supports the hierarchy, not a claim about contemporary visual fashion. Keep future live widgets, team boards, macros, and other [product ideas](../../../PRODUCT_IDEAS.md) in a clearly labeled exploration page if discussed at all.

## 5. Give the site personality while keeping the product recognizable

Start by testing **Quiet Studio** and **Editorial Workbench** as public-facing directions, with **Precision Instrument** as a more technical counterpoint. This is a recommendation to compare, not a final selection. The [six direction boards](04-design-directions.md) deliberately use comparable content to expose the aesthetic tradeoffs.

Use one memorable display treatment, a readable text face, a stable grid, and a small accent vocabulary. Let real product content provide much of the color. Squarespace’s [2026 Foundations refresh](https://newsroom.squarespace.com/blog/introducing-foundations-squarespaces-updated-brand-guidelines) is useful evidence for an editorial brand system; Vercel’s [2026 Geist Serif introduction](https://vercel.com/blog/introducing-geist-serif) demonstrates a new display voice alongside an established product family. Neither is a reason to copy their typefaces, page composition, or trade dress.

Keep the demonstrated app consistent with its chosen theme and real controls. Theme Studio should feel like personal expression within a recognizable product. Expressive site typography does not imply changing dense app labels to a display serif. The existing semantic theme and surface owners remain authoritative.

Motion should reveal a relationship: invocation above an app, a reference resolving, a profile changing, or a card returning to a familiar position. Avoid scroll hijacking, forced camera moves, pointer-following distractions, and decorative animation behind readable UI. Framer’s [reduced-motion guidance](https://www.framer.com/help/articles/reduced-motion-settings/) provides a current implementation reference for respecting user preferences. Every animated explanation needs an understandable static alternative.

## 6. Set measurable delivery constraints

Treat the following as proposed acceptance targets for the eventual site, not results achieved by this research:

- **Responsive comprehension:** test narrow phone, tablet, laptop, and large desktop widths. Recompose the demonstration into readable details or still sequences on phones; a desktop screenshot shrunk until its labels disappear is not an adequate mobile explanation. Keep the primary action and edition label adjacent.
- **Accessible reading and operation:** use semantic headings, real text, meaningful image alternatives, keyboard-operable controls, visible focus, and captions/transcripts. Target WCAG 2.2 AA. Text contrast should meet 4.5:1, or 3:1 for qualifying large text; [WCAG’s explanation](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) defines the exceptions. Adopt roughly 44-pixel controls where practical; the [AA target-size rule](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html) is 24 × 24 CSS pixels with specified exceptions, not a universal 44-pixel requirement. Sticky UI must not hide the focused control; see [Focus Not Obscured](https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html).
- **Performance:** target LCP ≤2.5 seconds, INP ≤200 milliseconds, and CLS ≤0.1 at the 75th percentile, assessed separately for mobile and desktop. These are the current [Core Web Vitals recommendations](https://web.dev/articles/vitals), from a page last updated in October 2024. Begin with a lightweight static poster, explicit media dimensions, responsive images, and deferred below-the-fold video. Choose a media budget after measuring the actual design; a decorative effect must justify its cost.

Use system fonts or properly licensed production font files. The reference collection is research material, not a shipping asset library.

## 7. Make promises match the release

Before publication, check every capability against the downloadable build and its focused release tracker. The [edition matrix](../../../docs/features/README.md) distinguishes macOS App Store, macOS Direct, and Windows Direct. A Terminal demonstration cannot silently stand for every edition. Record which capture belongs to which version; replace it when the relevant interaction changes.

“Local-first” must not become “nothing ever uses the network.” Browser content and connected services have their own data paths. Explain optional sync/account behavior from current specifications and verified service status. Avoid unverified encryption, compliance, “works everywhere,” or savings claims. Use customer quotes only with genuine evidence and permission. Publish no illustrative prices from the ideas file as an offer. If release readiness is unresolved, use truthful preview or update language with a working destination instead of a fictitious download or checkout.

## 8. Measure understanding and first useful work

Evaluate the site through a small sequence: correct understanding of the product, identification of a personal use, appropriate edition selection, successful installation, and completion of a first useful summon/use/return loop. Candidate activation measures are time to a useful first card, successful first copy or supported tool action, and a voluntary return on another working day. Define the observation method and consent before collecting product events; do not collect card content or clipboard text to measure activation.

Downloads and video plays are diagnostic signals, not the outcome. In early tests, compare how many people can explain the spatial benefit and accomplish their intended task without help. Use those findings to choose the hero example, page hierarchy, and visual direction before expanding the site into a larger content program.

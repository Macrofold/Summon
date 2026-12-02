# Platform and system design: eight company studies

Research reviewed **2026-12-02**. This is an evidence-based reference set for Summon's design exploration, not a ranking or an endorsement of every interface these companies ship. The companies were selected for public design systems, substantial desktop/productivity interfaces, documented design practice, or relevant recent redesigns. Source facts, visual observations, and proposed Summon applications are distinguished below. Applications are recommendations, not accepted product contracts.

“Current” means the public guidance or product presentation inspected on the review date. It does not mean every customer has the same rollout, that a promotional image is an unaltered live-app capture, or that a concept was implemented. Publication dates are stated where known; living guidelines are labeled as such. Images belong to their credited owners and are included as attributed research references, not cleared marketing assets.

## 1. Apple — contextual depth, readable content, platform familiarity

**Why study it.** Apple owns the operating-system conventions Summon must coexist with. Its public Human Interface Guidelines provide a stronger basis than copying a fashionable screenshot. Liquid Glass began with the June 2025 redesign, but the current macOS page describes **macOS 27 Golden Gate** and explicitly emphasizes improved contrast, more consistent refraction, uniform toolbars, and adjustable translucency. Studying only the launch treatment would miss that refinement. [A1], [A3], [A4]

![Apple macOS 27 Mail controls and content](../images/references/apple-macos27-materials.jpg)

*Apple, current macOS 27 marketing illustration, retrieved 2026-12-01. Notice the grouped controls, defined text region, and restrained separation of chrome from content. [A1]*

![Apple contextual actions beside selected image](../images/references/apple-macos27-contextual-overlay.jpg)

*Apple, current macOS 27 Visual Intelligence illustration. The actions sit beside the selected object and leave its context visible. This is a marketing illustration, not a Summon prototype. [A1]*

**Visual grammar.** The images combine neutral text, compact symbols, rounded control groups, generous optical alignment, and a hierarchy of translucent and more stable surfaces. In the marketing presentation, large illustrations explain one capability at a time; the product controls remain much smaller and denser. San Francisco and recognizable platform symbols contribute familiarity, but Summon should follow font licensing and platform availability rather than package Apple's identity as its own. [A1], [A4]

**Interaction and material lesson.** The current HIG treats Liquid Glass as a distinct control/navigation layer. It advises against putting it throughout the content layer and recommends sparing custom use. More opaque materials can protect fine text, while thinner ones retain awareness of what sits behind them. Regular and clear glass serve different contexts; a highly transparent surface is not a universally superior version. This matters for a HUD appearing over arbitrary code, web pages, or video. [A2]

**Summon application — proposed.** Adopt the continuity of a lightweight surface appearing above real work, precise hit areas, clear focus, and one calm transition. Adapt material by role: the workspace's controls can feel suspended, while a long Snippet, Terminal output, or Browser reading area must remain legible. A card's location and title should remain recognizable on every invocation. For the website, show a real application beneath Summon, then demonstrate summon → choose → return in one short sequence. That proves the spatial benefit more effectively than a floating abstract glass object.

**Tradeoff and avoidance.** Rich refraction can look impressive in a controlled composition yet compete with text in a daily tool. Apple's current direction supports readability and consistency as part of modernity. Do not turn every card into a refracting lens or import platform-specific behavior indiscriminately into Windows. Preserve the existing Summon distinction between Mac App Store and Direct capabilities; the research does not authorize a material implementation change.

[A1]: https://www.apple.com/os/macos/
[A2]: https://developer.apple.com/design/human-interface-guidelines/materials.md
[A3]: https://www.apple.com/newsroom/2026/06/apple-unveils-next-generation-of-apple-intelligence-siri-ai-and-more/
[A4]: https://www.apple.com/newsroom/2025/06/apple-introduces-a-delightful-and-elegant-new-software-design/

**Sources:** [A1 — current macOS presentation][A1]; [A2 — current Materials guideline][A2]; [A3 — June 2026 refinements][A3]; [A4 — June 9, 2025 origin][A4].

## 2. Google — expressive hierarchy that communicates priority

**Why study it.** Material is a public system with explicit components, foundations, and research. Google's 2026 design-award announcement reports recognition from Fast Company; the stronger practical reason for inclusion is its published account of how color, size, shape, and grouping affect use. Material 3 Expressive remains the named system on the current Material homepage, which also lists May 2026 updates. [G3], [G4]

![Material 3 Expressive component examples](../images/references/google-m3-expressive-components.jpg)

*Google Design, 2025 research illustrations: contrasting type, rounded containment, bright accents, and different forms for different functions. [G1]*

![Google expressive email concept](../images/references/google-expressive-email.jpg)

*Google Design, 2025 research concept, not a current Gmail screen. The “4x faster” badge refers to visually locating the Send control in Google's studied email task, not completing all email work four times faster. [G1]*

**Visual grammar.** The supplied research examples use deliberate contrasts: large expressive numerals beside compact supporting text; selected actions with conspicuous shape and color; soft containers that group related controls; and more than one corner treatment. Google's launch description adds dynamic color themes, emphasized typography, adaptive components, and spring-like movement. The result is not simply “make everything round.” Shape variation creates hierarchy because most elements remain quieter. [G1], [G2]

**Interaction lesson.** Google reports 46 studies and over 18,000 participants behind its exploration, covering preference and usability. These are publisher-reported results, and their tested interfaces and tasks differ from a floating desktop workspace. Treat them as evidence to investigate expressive hierarchy, not proof that a colorful Summon theme will improve productivity. The 2025 launch examples also use live status, compact controls, and background awareness to make information glanceable. [G1], [G2]

**Counterevidence that matters.** In the same account, a playlist replaced familiar rows with scattered album art: people found it modern, while usability suffered. Removing email-action labels also reduced usability. The lesson for a freeform tool is specific: personally meaningful placement, readable labels and a search/list route must preserve orientation. Attractive disorder is not equivalent to useful spatial organization. [G1]

**Summon application — proposed.** Adapt expressiveness to selective landmarks. A Profile may carry an identifiable accent, a primary action can have stronger containment, and a critical error needs a clearly different treatment. Keep ordinary card text calm. For future timers or checklist widgets, use size and form to make the state readable before the user reads every label. The marketing site can be bolder than the HUD: a small set of colorful, authentic workspaces can demonstrate personal ownership without promising a different interaction model for every theme.

**Tradeoff and avoidance.** Material's cited examples are largely phone/watch experiences. Their touch-target sizes, motion, and visual density cannot be copied directly into a desktop board with many cards. Avoid playful shape changes that move a familiar click target, celebratory motion on every copy, or a distinct color for every widget. The useful hypothesis is that selective contrast can make a calm interface easier to scan. Validate that on actual Summon tasks with dense boards and multiple themes.

[G1]: https://design.google/library/expressive-material-design-google-research
[G2]: https://blog.google/products-and-platforms/platforms/android/material-3-expressive-android-wearos-launch/
[G3]: https://m3.material.io/
[G4]: https://design.google/library/design-company-of-year-2026

**Sources:** [G1 — research account, 2025][G1]; [G2 — launch, May 13, 2025][G2]; [G3 — current Material page][G3] (search-indexed content; direct text extraction requires JavaScript); [G4 — 2026 award reported by Google][G4].

## 3. Microsoft — materials with explicit jobs and native adaptation

**Why study it.** Summon's Windows surface makes Fluent directly relevant. Its current public guidance separates material, typography, motion, and elevation into concrete reusable decisions. This is useful evidence for cross-platform design: consistency can be defined by purpose while rendering follows the environment. The references here are living Fluent 2 guidelines; they do not establish identical adoption across all Microsoft products. [M1], [M2]

![Fluent Acrylic popover example](../images/references/microsoft-fluent-acrylic.jpg)

*Microsoft Fluent 2: a translucent menu in front of an opaque window. This is a design-system illustration. [M1]*

![Fluent Mica light and dark panels](../images/references/microsoft-fluent-mica.jpg)

*Microsoft Fluent 2: empty dark and light Mica panels demonstrate wallpaper-informed opaque material, not a live transparent view through the panel. [M1]*

**Visual grammar.** Fluent defines solid, Acrylic, Mica, and Smoke as different tools. Acrylic suits transient surfaces such as menus and popovers. Mica is opaque, subtly tinted by desktop wallpaper in an active window. Smoke dims the area under a blocking modal. This vocabulary is more useful than one generic “glass” setting. Elevation adds hierarchy through a combination of sharper directional and softer ambient shadows. [M1], [M4]

**Typography and motion.** Segoe is Microsoft's signature typeface, while Fluent also allows native system fonts on other platforms. The type ramp assigns semantic roles, supporting dense labels and larger headings without arbitrary sizes. Motion guidance asks transitions to explain relationships, begin and end naturally, stay quick, and respect a no-motion experience. It specifically limits distraction outside the focused element. [M2], [M3]

**Summon application — proposed.** Define the semantic intent first: a transient picker, a durable reading surface, a modal decision, or a background workspace. Then allow each platform's material implementation to fulfill it. The same Card should have recognizable identity, hierarchy, selection, and focus on Mac and Windows without requiring identical optical rendering. Use consistent elevation order for canvas → editor → picker → blocking confirmation. A visible border or contrast change should still communicate that order when shadows or transparency are unavailable.

For marketing, borrow the explanatory clarity of the material diagrams: a comparison showing the workspace over light code, dark code, and a visually busy document can communicate quality without ornate copy. A short interaction demonstration should make the stable content and transient controls distinguishable.

**Tradeoff and avoidance.** Desktop effects depend on environment and implementation. A screenshot of Acrylic does not establish the performance or reliability of reproducing it in Electron or an arbitrary renderer. Do not promise native material parity from appearance alone, use dimming for a nonmodal HUD as though the underlying work were blocked, or apply elevated shadows to every nested element. The intended outcome is a legible hierarchy with graceful fallback, not maximum translucency.

[M1]: https://fluent2.microsoft.design/material
[M2]: https://fluent2.microsoft.design/typography/
[M3]: https://fluent2.microsoft.design/motion/
[M4]: https://fluent2.microsoft.design/elevation

**Sources:** [M1 — materials][M1]; [M2 — typography][M2]; [M3 — motion][M3]; [M4 — elevation][M4]. All are current living guidelines inspected 2026-12-01; publication dates were not shown.

## 4. Adobe — attention hierarchy for tools that grow in capability

**Why study it.** Adobe serves both frequent expert workflows and occasional creative tasks. Spectrum's current introduction identifies Spectrum 2 as its latest expression, spanning foundations and components across platforms. The original 2023 announcement explains the transition from very restrained utility toward a warmer, more adaptable system. That older article is historical rationale, not evidence that every concept pictured has shipped. [AD1], [AD4]

![Spectrum 2 component montage](../images/references/adobe-spectrum2-components.jpg)

*Adobe, December 12, 2023 introduction: an exploratory system montage, retained for its component relationships. Current guidance is cited separately. [AD4]*

![Spectrum typography roles in controls](../images/references/adobe-spectrum2-type-roles.jpg)

*Adobe's current typography guide: labels, input text, and toast actions use different semantic roles. [AD2]*

**Visual grammar.** The introductory montage mixes pale neutral working surfaces, clear selected states, rounded controls, and occasional saturated areas. Adobe's account says it reduced unnecessary highlight color in ordinary controls to strengthen attention hierarchy, separated navigation from content, and used elevation more deliberately. It also describes variants that follow platform conventions instead of forcing every environment into one appearance. [AD4]

Current typography guidance assigns distinct styles to headings, titles, body, details, components, and code. Weight and spacing are part of the hierarchy, not decorations. Longer reading uses more generous line height than compact controls, with additional accommodation for CJK text. Current motion guidance treats animation as purposeful feedback and allows microinteractions to carry personality; the page explicitly identifies Spectrum 2 motion and wayfinding guidance as still developing. These details matter more to a long-lived workbench than an isolated fashionable palette. [AD2], [AD3]

**Summon application — proposed.** Adopt an attention budget. In a board containing many personalized cards, the surrounding controls should not all demand attention. A title, `@` reference pill, running indicator, and unsaved error need distinguishable importance. Start with roles such as card title, reading body, utility label, metadata, and terminal code; reuse those roles across Mac, Windows, and account surfaces. Keep long Snippet text comfortable without inflating every toolbar.

Adapt the system to different workloads. An editor may need denser tools than a newly created workspace; a Browser card needs different internal behavior from a Snippet while sharing an outer frame and state language. For the website, show polished content examples and the actual working surface together. Brand expression can live in section art, typography, and transitions around an accurate product demonstration.

**Tradeoff and avoidance.** Adobe's scale justifies infrastructure Summon does not yet need. Do not copy hundreds of tokens, introduce density settings before a real need exists, or turn draft illustrations into requirements. The transferable lesson is a small consistent grammar that can expand: restrained ordinary controls, explicit state, platform-sensitive details, and richer expression where it helps orientation. Avoid the opposite extreme too—uniform pale gray can erase hierarchy and make an interface feel less understandable despite looking minimal.

[AD1]: https://spectrum.adobe.com/getting-started/introduction
[AD2]: https://spectrum.adobe.com/page/body
[AD3]: https://spectrum.adobe.com/foundations/behavior/motion
[AD4]: https://adobe.design/ideas/introducing-spectrum-2

**Sources:** [AD1 — current introduction][AD1]; [AD2 — current typography][AD2]; [AD3 — current motion][AD3]; [AD4 — December 12, 2023 rationale][AD4] (date confirmed in page metadata).

## 5. IBM — dependable semantic structure beneath the visual style

**Why study it.** Carbon is a useful counterweight to visually spectacular references. It publishes explicit rules for typography, color, layers, and reusable patterns in complex interfaces. Its inspected color and overview pages show September 2026 updates. The relevant excellence is systematic clarity and theme consistency, not a claim that an enterprise dashboard is the right visual identity for Summon. [I1], [I3]

![Carbon example dashboard in White](../images/references/ibm-carbon-light.jpg)

*IBM Carbon, current color guidance: example dashboard in the White theme. [I1]*

![Carbon example dashboard in Gray 90](../images/references/ibm-carbon-dark.jpg)

*The same example in Gray 90. The pair is included to compare hierarchy across modes; these are system examples, not claims about a particular current IBM product. [I1]*

**Visual grammar.** Neutral layers organize the interface; blue is reserved for primary actions, with other colors used intentionally. The sample dashboard relies on alignment, typography, surface values, and a limited amount of accent to separate navigation, metrics, and tabular work. Carbon's color model explicitly supports layers, with tokens that can describe either a specific layer or the current contextual layer. This helps a reusable component remain coherent in different containers and modes. [I1], [I4]

**Type and product/marketing distinction.** Carbon uses IBM Plex and distinguishes productive from expressive typography. Productive styles suit task-focused content; expressive styles permit larger editorial and marketing treatments. The identity can therefore remain coherent while hierarchy, density, and scale change according to purpose. Its overview distinguishes foundational tokens, components, and task patterns, rather than treating a component library alone as the whole experience. [I2], [I3]

**Summon application — proposed.** Adopt the semantic discipline underneath whichever visual direction wins. A foreground color should mean readable primary text; a selection treatment should mean selected; an elevated surface should retain its role across all themes. Do not let a new marketing palette leak into independent app hex values. For `@` references, specify the relationship between reference text, pill background, focus, and invalid state as a coherent unit. A custom theme should be able to recolor that unit without making it unrecognizable.

The website can use a larger, more expressive type scale while the app keeps compact task text. A typography specimen should therefore show both a landing-page headline and a dense Master List. A beautiful hero alone cannot validate the system's range.

**Tradeoff and avoidance.** Carbon's default visual density and squared-off structure can feel institutional when borrowed wholesale. Summon can retain warmer corners, personal themes, and tactile material while using Carbon's clarity internally. Avoid a generic enterprise dashboard composition, excessive separators, and importing a sprawling token taxonomy before the product needs it. Conversely, avoid making every custom theme an unrelated miniature design system. Consistent semantics make individuality sustainable.

[I1]: https://www.carbondesignsystem.com/building-blocks/foundations/color/overview
[I2]: https://www.carbondesignsystem.com/building-blocks/foundations/typography/overview
[I3]: https://www.carbondesignsystem.com/getting-started/designing/overview
[I4]: https://www.carbondesignsystem.com/building-blocks/foundations/color/guidelines

**Sources:** [I1 — color][I1], [I3 — overview][I3], and [I4 — layering][I4] show September 25, 2026 updates; [I2 — typography][I2] shows September 29, 2026.

## 6. Atlassian — modernizing dense work without abandoning usability

**Why study it.** Atlassian's public system exposes the details of a real product-suite refresh. The April 2025 announcement describes new fonts, more consistent line icons, and evolving components. Current typography guidance says its app suite has moved to Atlassian Sans and Mono, while marketing uses Charlie Sans. Current motion guidance includes explicit performance and accessibility rules. This combination makes it a useful study of product versus brand expression. [AT1], [AT2], [AT3]

![Jira visual refresh example](../images/references/atlassian-jira-refresh.jpg)

*Atlassian, April 22, 2025: Jira example from the refresh announcement. The article marked some updates as early access, so this is not evidence of universal deployment. [AT1]*

![Atlassian typography comparison](../images/references/atlassian-type-refresh.jpg)

*Atlassian's previous and refreshed typography compared. More explicit heading levels coexist with dense working text. [AT1]*

**Visual grammar.** The Jira reference uses quiet neutral rows, thin line icons, restrained labels, compact metadata, and a strongly organized sidebar. Individual issue states use accent treatments, but most information sits in a steady hierarchy. The typography refresh works with spacing and color tokens; its role is to make content easier to scan while giving the product a more distinct identity. The foundations catalog includes color, radius, border, elevation, and content guidance together, making writing part of interface quality. [AT1], [AT2], [AT4]

**Interaction lesson.** Current motion guidance distinguishes brief interaction feedback from larger transitions. It ties expression to frequency, recommends minimal motion for repeatedly used controls, and advises removing animation that delays the next task without communicating useful change. Reduced-motion behavior remains usable with transitions disabled. The page also identifies the motion-token rollout as Early Access; a documented design intent is not evidence of universal implementation. [AT3]

**Summon application — proposed.** Borrow the frequency-sensitive motion rule. Summon may be opened and dismissed many times each hour, so its entrance should become comfortable background behavior. Give a card hover one small cue; give successful copy a concise acknowledgment; reserve more elaborate movement for an optional first-run demonstration. An `@` picker needs legible rankings and distinguishable preview/selection states more than it needs a fancy animation.

For the marketing site, create a confident typographic scale that relates to the app without placing enormous headings inside the HUD. Use a real dense workspace in at least one demonstration so the design proves itself beyond a sparse three-card layout. Explain controls in familiar user language rather than mirroring internal graph terminology.

**Tradeoff and avoidance.** Atlassian products solve large-team coordination problems and carry information architecture Summon need not inherit. Do not add permanent sidebars, nested navigation, or administrative chrome just to appear capable. Modernization can come from sharper hierarchy, optical consistency, and quieter state transitions. It does not require rearranging established spatial positions or burdening a small utility with a suite-sized navigation model.

[AT1]: https://atlassian.design/whats-new/atlassian-ui-refresh-updates/
[AT2]: https://atlassian.design/foundations/typography/
[AT3]: https://atlassian.design/foundations/motion/
[AT4]: https://atlassian.design/resources/

**Sources:** [AT1 — April 22, 2025 refresh][AT1]; [AT2 — current typography][AT2]; [AT3 — current motion, Early Access][AT3]; [AT4 — current foundations][AT4].

## 7. Slack — familiar workflows, useful density, humane defaults

**Why study it.** Slack publishes design accounts that explain how a heavily used tool evolves after people develop habits. Its 2026 Activity account discusses consolidating scattered updates while preserving established workflows. Its separate accessibility essay explains why adding a preference is not always a sufficient solution. Those are particularly relevant to a product whose value depends on repeated, almost automatic interactions. [S1], [S2]

![Slack Activity design overview](../images/references/slack-activity-overview.jpg)

*Slack's 2026 Activity design account: a dense desktop view alongside a mobile view, with clear rows and a strong navigation frame. [S1]*

![Slack Activity saved views](../images/references/slack-activity-saved-views.jpg)

*Saved Views and filters in the same design account. The stable result structure remains visible while the selected scope changes. [S1]*

**Visual grammar.** The inspected desktop references show a strongly colored outer frame, pale content panels, compact text hierarchy, avatar and icon cues, and subdued row boundaries. Small colored chips communicate scope without making every message a large standalone card. Marketing and creative work have a broader palette of illustration, motion, and photography; Slack explicitly describes separate product and creative practices. The practical lesson is that a recognizable brand can surround dense, quiet working content. [S1], [S4]

**Interaction lesson.** Activity's case study describes consolidation, filtering, saved views, keyboard navigation, and bulk actions as a response to fragmented catch-up behavior. It also acknowledges that changing a familiar surface introduces transition friction. The accessibility essay argues for usable defaults and treats accommodations individually rather than bundling everyone into an assumed accessibility persona. Its keyboard examples show that a familiar shortcut can mean different things to different users. [S1], [S2]

One concrete learning pattern is especially useful: the preferences case asks about conflicting `Tab` expectations at the first relevant interaction. That lets people choose with the actual task in view, instead of discovering a buried setting or memorizing a preference during initial onboarding. Summon can use the same timing principle for an unfamiliar shortcut or optional behavior, without interrupting every invocation. [S2]

**Summon application — proposed.** Protect stable spatial positions and established copy/edit behavior during visual changes. Improve the clarity of what a Card does before inventing a new gesture. Keep keyboard paths visible enough to learn, and make Escape's layers predictable. A Profile switch should clearly communicate the new scope without making its cards feel randomly reorganized. If future collaboration arrives, presence and update indicators should identify relevant activity on the affected Card instead of covering the whole workspace in notification badges.

For marketing, demonstrate an interrupted real task that resumes cleanly. A lightweight story about opening Summon during writing, coding, or a call communicates the benefit more honestly than a vague “work hub” promise. Use warmth in examples and language, with restraint in the actual task surface.

**Tradeoff and avoidance.** Slack's feed-heavy interaction model is not Summon's spatial model. Do not add a catch-all activity feed simply because Slack benefits from one. Its iOS 26 glass work is also platform-specific; it does not establish a desktop redesign. Learn the deeper principle: update familiar workflows carefully, offer useful power progressively, and make the default usable before expecting users to configure their way out of friction. [S3]

[S1]: https://slack.design/articles/no-small-task-evolving-the-way-millions-catch-up-in-slack/
[S2]: https://slack.design/articles/should-we-make-it-a-preference-on-customization-defaults-and-accessibility/
[S3]: https://slack.com/blog/news/redesigning-slack-ios26
[S4]: https://slack.design/team/

**Sources:** [S1 — Activity case study, April 9, 2026][S1] (publication date in page metadata); [S2 — customization/accessibility essay, January 23, 2025; updated September 4, 2025][S2] (page metadata); [S3 — November 18, 2025 iOS update][S3]; [S4 — current design-team account][S4].

## 8. Canva — broad capability through contextual tools and approachable examples

**Why study it.** Canva is useful for Summon's ambition to expand from a few card types into a broader composable workspace. Its 2025 Visual Suite and Creative Operating System announcements present multiple formats through a connected environment. A November 2026 article adds a current interaction lesson: users can explicitly control generative-AI features. The relevant subject is coherent growth and understandable user choice, not reproducing Canva's entire platform. [C1], [C2], [C3]

![Canva Visual Suite launch composition](../images/references/canva-visual-suite.jpg)

*Canva, 2025 Visual Suite launch composition: content, format choices, and collaborator cursors. This is a marketing illustration, not a current live-app capture. [C1]*

![Canva contextual image editing tools](../images/references/canva-editor-tools-2026.jpg)

*Canva, November 2026 article illustration: a selected image, contextual tools, a floating toolbar, and a restrained surrounding workspace. [C3]*

**Visual grammar.** The references contrast neutral editing surfaces with colorful user content, recognizable tool icons, rounded panels, and violet selection/action cues. The launch composition is much more saturated and exuberant than the underlying editor. The earlier “glow up” account describes a lighter floating object panel and tools that respond to the selected element, while additional features remain available through secondary disclosure. This historical rationale is consistent with the inspected 2026 editor illustration, but it does not establish every detail of the current live UI. [C3], [C4]

**Interaction lesson.** Visual Suite and Creative OS make the continuity between formats part of the product story. The 2026 AI controls separately address generative features and AI-generated library content, showing that a broad capability can still have understandable user-level controls. Assistive editing remains available under the stated policy. This is a useful distinction for any future Summon feature that sends content to a model: the control must describe what changes, not merely say “AI enabled.” [C1], [C2], [C3]

**Summon application — proposed.** Keep a shared outer Card grammar as new types become possible: title, recognizable identity, primary action, state, and access to editing. Reveal type-specific controls only where they matter. A Snippet should not inherit Terminal controls; a future timer should not require an editor built for long prose. Good starter workspaces could teach composition through useful examples, but their scope belongs in a later product decision rather than this research.

For the website, lead with an appealing, understandable workspace built around a real job. Then show how a few familiar parts can be combined. Use images of genuine work rather than filling every section with abstract software shapes. Personal themes can signal creativity while the actual controls stay reliable.

**Tradeoff and avoidance.** Canva's breadth creates discovery and navigation demands that would overwhelm an ephemeral utility if copied wholesale. Avoid a crowded catalog on first invocation, a giant AI prompt box replacing established spatial access, and promotional effects inside frequently used controls. The useful balance is approachable entry, contextual depth, and a clear distinction between a person's content, the tool's controls, and the brand's presentation.

[C1]: https://www.canva.com/newsroom/news/canva-create-2025/
[C2]: https://www.canva.com/newsroom/news/creative-operating-system/
[C3]: https://www.canva.com/newsroom/news/ai-controls-canva/
[C4]: https://www.canva.com/newsroom/news/glow-up/

**Sources:** [C1 — 2025 Visual Suite launch][C1]; [C2 — 2025 Creative OS launch][C2]; [C3 — November 19, 2026 AI controls][C3] (date from Canva's newsroom listing); [C4 — historical editor-refresh rationale][C4].

## What transfers across these references

These are synthesis recommendations for exploration, not new Summon contracts:

1. **Separate content from controls.** Modern depth is most useful when it explains their relationship. Apple and Microsoft are especially clear about the jobs of different materials.
2. **Spend visual emphasis intentionally.** Google and Adobe show that expressiveness and calm can coexist when only a few elements carry strong contrast.
3. **Share semantics across platforms and themes.** Fluent and Carbon offer models for consistent roles without requiring identical rendering everywhere.
4. **Use different scales for marketing and repeated work.** IBM and Atlassian explicitly distinguish expressive brand typography from productive application typography.
5. **Match motion to frequency and consequence.** High-frequency controls should not demand a small performance every time they are used.
6. **Preserve learned spatial and keyboard behavior.** Slack's accounts make habit change an explicit design cost.
7. **Make breadth contextual.** Adobe and Canva demonstrate ways to grow capability while preserving a coherent working surface.
8. **Use current evidence without mistaking novelty for quality.** Apple's 2026 refinements, current living guidelines, and clearly labeled older concept images are more useful together than an undated moodboard of effects.

# Productivity and desktop craft

Research checked **December 2, 2026**; reference images retain their December 1 retrieval dates. This is a comparative study of eight companies, not an objective ranking. Companies were selected for unusually relevant shipped interaction patterns, public explanations of design decisions, or documented design recognition. References separate dated redesigns from undated product pages. Screenshots are official reference material; Raycast and Craft images are optimized WebP references with full composition preserved; they do not establish performance or usability results.

**How to read this:** “Observed” describes source evidence. “For Summon” is an interpretation or proposal, not an accepted product requirement. Summon's existing accessibility, focus, local-first, edition, theme, and responsiveness contracts remain controlling. Proposed future widgets are not assumed to exist today.

## 1. Linear — quiet structure for serious work

**Why study it.** Linear publishes unusually specific explanations of its interface decisions, including before-and-after comparisons and implementation tradeoffs. Its March 12, 2026 refresh is a better contemporary reference than the often-imitated purple-glow marketing style. The March 2024 redesign remains useful background, explicitly labeled as such. [L1] [L2] [L3]

**Observed visual grammar.** The 2026 changes deliberately lower the prominence of navigation, reduce decorative icon treatment, soften unnecessary separators, and consolidate where shared actions appear. The palette moves away from saturated cool gray toward a quieter gray. Small type, restrained iconography, compact rows, and careful alignment support information density. The distinction between navigation, view controls, and actual work matters more than ornamental depth. This is refinement of hierarchy rather than removal of functionality. [L1]

**Product versus marketing.** Linear's explanatory product imagery uses dark surfaces and closely packed controls; its editorial presentation gives those details room to breathe. A dramatic presentation image is useful for establishing quality, but the working UI derives clarity from repeated alignment and predictable control placement. The historical 2024 account also explains how the design foundation prepared the product for broader workflows. [L2]

**For Summon — adopt.** Keep the surrounding overlay chrome quieter than the cards the user summoned. Establish consistent positions for card identity, state, and actions across Snippet, Terminal, and Browser cards. The Master List can be dense without being noisy when names align, secondary information recedes, and one clear selection treatment is used. Use Theme Studio as the real-content environment for evaluating token changes instead of judging isolated palette swatches.

**Adapt.** A spatial workspace still needs card boundaries that remain legible over unpredictable desktop backgrounds. Linear's subdued dividers are evidence of hierarchy work, not permission to weaken contrast. Summon's active/focused card, running Terminal, and unsaved state need stronger signals than passive navigation. Size can communicate importance, but visual treatment must also communicate interaction state.

**Avoid.** Do not equate “Linear-like” with nearly black panels, tiny muted text, and violet gradients. Do not shrink every target to make a screenshot feel more sophisticated. Desktop density should be judged during repeated tasks, including large text, long titles, and keyboard navigation.

**Useful test.** Show a populated board for two seconds: can someone identify the current Profile, selected Card, and next action? Then check whether every faint element is intentionally secondary and still readable. This tests the proposed hierarchy; it does not assume Linear's own outcomes transfer to Summon.

![Linear's 2026 comparison shows reduced visual weight in the navigation sidebar.](../images/references/linear-2026-sidebar.webp)

*Linear, March 12, 2026: navigation before/after. The small labeled comparison is useful at full size.*

![Linear's 2026 comparison shows softer separators and quieter structural surfaces.](../images/references/linear-2026-surfaces.webp)

*Linear, March 12, 2026: surface separation before/after. Study hierarchy, not the exact gray values.*

**Sources:** [L1 — 2026 design account](https://linear.app/now/behind-the-latest-design-refresh) · [L2 — March 28, 2024 design account, historical foundation](https://linear.app/now/how-we-redesigned-the-linear-ui) · [L3 — 2026 UI refresh changelog](https://linear.app/changelog/2026-03-12-ui-refresh).

## 2. Notion — one understandable primitive, many useful arrangements

**Why study it.** Notion's relevance is composability: content blocks carry a consistent interaction model across many use cases. The March 18, 2026 page-design article makes a normally invisible design problem explicit: the spacing rules must work when users assemble unpredictable combinations of content. The official help explains the block model rather than requiring users to understand the underlying data structure. [N1] [N2]

**Observed visual grammar.** The current page study uses readable black text, a neutral page surface, clear headings, and restrained spacing. Its concrete contribution is contextual rhythm: neighboring list items group closely while paragraphs receive more breathing room. A single universal gap produced poor results for either lists or prose. The system therefore varies spacing according to the surrounding block types while preserving a consistent reading feel. [N1]

**Interaction language.** Blocks can be created through a visible control or slash command, rearranged, and converted to other types. This gives novices a direct route and experienced users a faster one. The current marketing site presents a broad knowledge-and-agent proposition, while the product explanation still begins with a comprehensible piece of content. The breadth of the platform and the simplicity of the local interaction are distinct design jobs. [N2] [N3]

**For Summon — adopt.** Teach one reusable Card model before introducing every future widget. A Card has an identity, a purpose, an action, and states the user can understand. Show `@` composition as a useful relationship between named pieces of content: a change to one source can improve several prompts. A small worked example communicates this better than leading with a graph or “DAG.”

**Adapt.** Summon is spatial, so it cannot inherit a document's vertical reading order. Use optional alignment, visible grouping, consistent internal card padding, and a reliable Master List to make freeform layout understandable. Context-sensitive spacing is especially relevant inside editors, menus, and future mixed-content cards; it should not automatically rearrange the user's canvas or erase remembered positions.

**Avoid.** Do not import an entire database-and-workspace administration model into the default overlay. Do not make a new user design a personal operating system before copying one useful snippet. A flexible primitive is valuable only if its simplest use is immediately evident.

**Marketing implication.** Demonstrate a small board becoming more useful through composition, then show a few distinct real scenarios. The site can convey broad ambition without displaying dozens of speculative widget types as available features. Every visual should clearly distinguish a current product example from a proposed future concept.

![Notion's annotated project kickoff page demonstrates consistent spacing among headings, paragraphs, and images.](../images/references/notion-2026-page-rhythm.webp)

*Notion, March 18, 2026: an annotated page illustrating rhythm across different content blocks.*

![Notion's page-spacing example keeps neighboring checklist rows compact while separating surrounding paragraphs.](../images/references/notion-2026-adjacent-spacing.webp)

*Notion, March 18, 2026: neighboring content determines useful spacing.*

**Sources:** [N1 — Updating the design of Notion pages, March 18, 2026](https://www.notion.com/blog/updating-the-design-of-notion-pages) · [N2 — What is a block?, current help](https://www.notion.com/help/what-is-a-block) · [N3 — Current marketing homepage](https://www.notion.com/).

## 3. Raycast — the closest interaction benchmark for summoning

**Why study it.** Raycast operates in the same demanding moment as Summon: appear above ongoing work, accept a fast decision, then get out of the way. Its May 14, 2026 launch and technical account document a cross-platform redesign. The launch was a public beta at that date; the current manual supplies a separate view of v2 behavior. Do not infer today's release channel from the launch announcement alone. [R1] [R2] [R3]

**Observed visual grammar.** The current reference images show a softly rounded floating panel, dark translucent material, restrained borders, aligned result rows, a clear search field, and a compact action footer. Compact mode reduces this further to a search strip. The manual describes adjustable result-grid density and native-feeling glass. This is a controlled surface with a distinct task hierarchy, rather than translucency applied indiscriminately. [R1, R3]

**Interaction craft.** Raycast's technical account treats flicker, popover behavior, keyboard input, hidden-window scheduling, and platform integration as part of whether an app feels right. Its manual exposes both search and direct commands. Those qualities matter more to Summon than the exact window color. The blog's implementation choices are evidence of one team's solution, not a recommendation to rewrite Summon's existing architecture. [R2] [R3]

**For Summon — adopt.** Make the first visible frame stable and actionable. Provide discoverable keyboard routes and consistent secondary actions. Preserve the distinction between navigation, entering text, and running a command. For a quick-copy workflow, the ideal design reduces the time spent inside Summon; it does not maximize engagement with the overlay.

**Adapt.** Raycast's search-first list and Summon's persistent spatial layout solve different retrieval needs. Summon should preserve user placement and visual recognition while offering the Master List and search when a board grows. A compact mode can be an exploration, but it should not become an excuse to hide the spatial value. A selected Card should have a predictable action, with secondary actions available without crowding every card face.

**Avoid.** Do not turn the whole desktop into thick, refractive glass. Do not use a long entrance sequence as proof of polish. Do not assume a screenshot demonstrates fast activation, focus restoration, or correct input-method behavior. Those require execution evidence on the supported platforms.

**Marketing implication.** The most persuasive hero demonstration is a complete short loop: working in another app, summon, choose, apply, return. A larger secondary scene can show browsing, composing, or interacting with a live tool. Let the viewer understand the time saved without relying on an unsupported productivity statistic.

![Raycast's 2026 launcher shows a floating dark panel with search, result rows, and a compact footer.](../images/references/raycast-2026-launcher.webp)

*Raycast, May 14, 2026 launch image: an operational hierarchy within a floating panel.*

![Raycast compact mode is a narrow floating search field over a desktop background.](../images/references/raycast-2026-compact.webp)

*Raycast v2 manual, retrieved December 1, 2026; publication date not stated.*

**Sources:** [R1 — The New Raycast, May 14, 2026](https://www.raycast.com/blog/the-new-raycast) · [R2 — Technical deep dive, May 14, 2026](https://www.raycast.com/blog/a-technical-deep-dive-into-the-new-raycast) · [R3 — New in Raycast v2, current manual](https://manual.raycast.com/new-in-v2).

## 4. Cultured Code / Things — native polish with a human scale

**Why study it.** Things is a focused desktop product with documented Apple Design Award recognition and unusually concrete interaction refinement. Current research includes its November 24, 2026 input-adaptive update. The September 15, 2025 OS26 article remains the source for the two visual references below; it is not presented as the latest release. [T1] [T2] [T3] [T4]

**Observed visual grammar.** The OS26 treatment pairs white, paper-like task surfaces with selective translucency, relaxed spacing, rounded corners, and small blue accents. Glass is concentrated in supporting surfaces and controls. The newer touch update describes larger menu spacing when invoked by touch, more usable targets, and explicit tap-to-select versus tap-to-open behavior. The lesson is that density can depend on the input method without changing the user's conceptual model. [T1] [T2]

**Interaction language.** Things' feature presentation starts with the task itself and keeps optional metadata secondary. Detail unfolds from the item, preserving context. Its marketing centers concrete screenshots and a narrow everyday promise rather than advertising a universal workspace. Design recognition is supporting selection evidence; it does not prove that every interaction fits Summon. [T3] [T4]

**For Summon — adopt.** Give small actions a complete, polished path: selection should be unambiguous, opening an editor should retain the card's identity, and returning should restore the person's place. Use consistent text baselines and a few repeatable internal spacing relationships. A new-card flow should make the title and immediate purpose obvious before advanced configuration appears.

**Adapt.** Summon's minimum-size cards and highly dense boards need their own density rules. Copying a spacious task manager verbatim would waste the canvas. Design comfortable default cards, then ensure compact cards still have understandable labels, focus, and hit regions. Keep touch adaptation a platform-specific consideration rather than assuming Summon's current supported hardware or input model has changed.

**Avoid.** Do not add new visible controls merely because the canvas can accommodate them. Do not animate detail expansion in a way that delays a shortcut-driven copy. Do not require a beautiful introductory setup ritual before delivering the basic utility.

**Marketing implication.** Show the same recognizable workspace at several scales: a compact daily board, an editor detail, and a broader work session. Use precise crops that let people judge the actual interface. A small number of beautifully resolved scenes will communicate care more effectively than a collage of many unrelated dashboard cards.

![Things on macOS shows a spacious task list, a project detail window, and a date popover.](../images/references/things-os26-mac.jpg)

*Cultured Code, September 15, 2025: OS26 visual foundation, not a claim of the latest 2026 release.*

![Things on iPad shows a list and project side by side with an open system menu.](../images/references/things-os26-ipad.jpg)

*Cultured Code, September 15, 2025: native windowing and menu integration.*

**Sources:** [T1 — Things for OS26, September 15, 2025](https://culturedcode.com/things/blog/2025/09/things-for-os-26/) · [T2 — Things for Touch Macs, November 24, 2026](https://culturedcode.com/things/blog/2026/11/things-for-touch-macs/) · [T3 — Features, current page with historical launch language](https://culturedcode.com/things/features/) · [T4 — Product and recognition](https://culturedcode.com/things/).

## 5. Craft — personal expression around a clear content surface

**Why study it.** Craft is relevant to a product that wants both daily utility and a sense of a personal place. Its September 15, 2026 update provides fresh evidence of how document style, window geometry, sidebars, and glass are coordinated; the September 2025 update explains the preceding approach. [C1] [C2]

**Observed visual grammar.** The 2026 images combine warm environmental color with a stable central document and visibly separate supporting controls. The update describes sidebars sitting on the window surface, interface elements picking up document styling, and corner geometry adapting when sidebars collapse. The enlarged toolbar photograph emphasizes refraction and rounded control groups. This is expressive material around content, with deliberate boundaries between the two. [C1]

**Interaction language.** The 2025 account emphasizes creation, selective use of glass, and previews in tag browsing. Its 2026 update also describes more consistent task selection, keyboard operations, and grouping of work. Visual freshness accompanies functional refinement. The marketing presentation is warmer and more atmospheric than the underlying document; the product still depends on readable text and consistent actions. [C1] [C2]

**For Summon — adopt.** Let a Profile feel personally owned through a coherent theme while preserving the same card meanings. Offer a strong default instead of making theme configuration mandatory. Use an active theme's accent for focus and selection; the app already has semantic theme owners, so an eventual design system should extend those owners rather than duplicate colors in isolated views.

**Adapt.** In Craft, one document can influence its surrounding window. Summon may show many independently colored cards over another app, so there is no single content color to inherit. Define which surface owns the surrounding material: the Profile theme, a neutral overlay treatment, or the active card. Prototype that rule over real desktop content before choosing it. This is a design decision to explore, not a new accepted contract.

**Avoid.** Do not combine every expressive feature at once: saturated backgrounds, lensing, shadows, animated borders, texture, and colorful card fills can destroy the hierarchy. Do not confuse the marketing close-up of a glass control with proof that the whole application should look that way. Do not rely on blur for legibility.

**Marketing implication.** Craft offers a useful model for showing warmth without losing software credibility. Summon could use warm, quiet backgrounds and a few carefully arranged real boards, then contrast these with close, legible explanations of composition. Give the atmosphere a supporting role and make the interaction easy to inspect.

![Craft's September 2026 image shows a Mac document and iPad collection with coordinated sidebars and window surfaces.](../images/references/craft-2026-document-and-sidebar.webp)

*Craft, September 15, 2026: document-first hierarchy with supporting surfaces.*

![Craft's September 2026 close-up shows a rounded translucent toolbar above document thumbnails.](../images/references/craft-2026-toolbar.webp)

*Craft, September 15, 2026: an expressive control treatment, shown at enlarged marketing scale.*

**Sources:** [C1 — Dark Mode and OS27 update, September 15, 2026](https://www.craft.do/blog/craft-update-3-6-5) · [C2 — Liquid Glass update, September 15, 2025](https://www.craft.do/blog/craft-update-3-2-6).

## 6. Shiny Frog / Bear — character, themes, and invisible editing craft

**Why study it.** Bear combines a personal visual identity with a serious writing surface. Its November 3, 2026 anniversary article explains design decisions, including rejected complexity and tiny editing refinements. The official product page documents Apple Design Award recognition; the theme documentation makes clear that its palette range is a curated system, including credited external inspirations. [B1] [B2] [B3] [B4]

**Observed visual grammar.** Current product imagery shows a differentiated tag sidebar, a note list, and a generous writing column. Red accents and small expressive details give the interface identity without placing a decorative layer over the text. Theme examples show that warmth or personality need not mean a single bright palette. The September 2025 update incorporated glass into supporting UI while retaining the writing-first organization. [B2] [B3] [B4]

**Interaction craft.** The 2026 principles article describes delaying a disruptive Markdown style change briefly while someone is still typing, and explains that a proposed fourth column was rejected. These examples make a valuable distinction: polish includes preventing a flicker and declining an attractive-looking addition. It is not a count of visible features. [B1]

**For Summon — adopt.** Preserve an effortless local starting point and let advanced power remain available below the surface. Treat editing stability as part of the visual system: reference pills, selection, autosave feedback, and IME composition must remain steady while someone works. A carefully chosen icon or tiny piece of friendly copy can add character without turning the overlay into entertainment.

**Adapt.** Bear's theme variety is particularly relevant because Summon already offers many Light/Dark themes. The durable identity should live in proportions, typography roles, focus treatment, motion restraint, and control behavior across those themes. Do not make the future brand dependent on one immutable accent that conflicts with the user's chosen appearance. Keep credits for any borrowed palette work distinct from ownership of Summon's interface.

**Avoid.** Do not add a persistent extra panel for every capability. Backlinks, information, and history may be useful but should earn their space in the current task. Do not use cozy styling as an excuse for weak contrast. Do not treat a theme collection as a substitute for coherent component states.

**Marketing implication.** Show personality in the framing, language, and selected board content. Then show the work clearly. An especially good Summon reference would be the same small workspace in two themes, demonstrating that readability and interaction survive the aesthetic change. Theme breadth should be presented as personal choice, not as many unrelated identities competing on the page.

![Bear's Mac interface separates tags, the note list, and the main writing surface.](../images/references/bear-current-editor.jpg)

*Shiny Frog / Bear product page, retrieved December 1, 2026; image publication date unstated.*

![Bear theme samples show English, Chinese, and Arabic writing on different colored surfaces.](../images/references/bear-current-themes.png)

*Shiny Frog / Bear: theme and script variety. This is a marketing composite, not a complete interaction screenshot.*

**Sources:** [B1 — Bear principles, November 3, 2026](https://blog.bear.app/2026/11/bear-turns-10-and-it-still-feels-like-day-one/) · [B2 — Current product page](https://bear.app/) · [B3 — Themes and credits](https://bear.app/faq/about-free-and-pro-themes-in-bear/) · [B4 — Glass update, September 17, 2025](https://blog.bear.app/2025/09/bear-is-now-com-paw-tible-with-new-oses-with-adapted-glassy-look/).

## 7. Doist / Todoist — capture first, organize when needed

**Why study it.** Todoist supplies a concrete 2026 example of progressive disclosure in a high-frequency action. Its August 20 changelog describes a cleaner Quick Add that reveals additional controls after typing begins. The same maintained changelog records recent keyboard-focus and screen-reader fixes, reminding us that polish includes error recovery and input behavior. [D1]

**Observed visual grammar.** The reference imagery uses neutral task-entry surfaces, dark text, a clear warm-red primary action, and compact metadata chips. The before-and-after Quick Add image makes the hierarchy explicit: the text entry comes first, while organization controls appear when relevant. The marketing site uses warmer illustration and broader space; the operational dialog remains focused on a single task. The product features page also demonstrates natural-language recurring dates. [D1] [D2] [D3]

**Interaction language.** A user can express a task directly, then inspect its interpreted schedule. The recognizable text remains central while structured details become visible. This reduces the need to choose every field before expressing intent, but it still needs an inspectable correction path. Product marketing promises clarity; the interaction examples show how the promise is made concrete. [D2] [D3]

**For Summon — adopt.** Make the shortest creation path small and useful. For a Snippet, start with the name and content, with secondary appearance and advanced composition choices available when needed. If future fill-in templates are built, show the resolved values before copying or executing consequential actions. Keep recognized tokens distinguishable from ordinary text and make correction straightforward.

**Adapt.** Progressive disclosure should reduce visual load without causing controls to jump underneath the pointer or remove a learned keyboard route. Summon is used over another active application, so moving a dialog, losing focus, or unexpectedly dismissing the overlay is more costly than in a standalone task manager. The design must specify both the calm initial state and the transition into detailed editing.

**Avoid.** Do not hide essential state behind hover alone. Do not use unlabeled colors as the only way to distinguish a deadline, a category, and an error. Do not infer an automatic understanding of arbitrary prompt syntax from Todoist's date parsing. Copy the interaction principle only where Summon's actual model can support it truthfully.

**Marketing implication.** Explain one action with a before-and-after sequence rather than listing every field. For example, show how a reusable source card changes the resolved content of another card. The site should make the transformation obvious and keep the result readable, including on narrow screens where a full desktop screenshot becomes too small.

![Todoist's August 2026 comparison shows a simpler empty Quick Add and additional controls appearing during entry.](../images/references/todoist-2026-quick-add.png)

*Doist, August 20, 2026: before/after Quick Add. The dated changelog was updated November 27, 2026.*

![Todoist's recurring task example shows a natural-language schedule with a visible interpreted date chip.](../images/references/todoist-2026-recurring-tasks.png)

*Doist product page, retrieved December 1, 2026; image publication date unstated.*

**Sources:** [D1 — 2026 changelog](https://www.todoist.com/help/todoist/product-updates/2026-changelog-HD3jJAtLd) · [D2 — Product features](https://www.todoist.com/features) · [D3 — Current homepage](https://www.todoist.com/).

## 8. Readdle / Spark — make priority and account context explicit

**Why study it.** Spark is useful for examining how dense, multi-account desktop work can remain readable. Its current desktop help documents layout and priority treatments; the April 27, 2026 Classic migration article explains alternative inbox views and preservation of existing preferences. The homepage offers another example of turning a broad feature set into a focused promise about attention. [S1] [S2] [S3]

**Observed visual grammar.** The reference images show white content surfaces, a compact dark navigation rail, a strong list/detail division, and restrained accent color. Priority content can receive a card treatment, while ordinary messages retain a more economical row pattern. The desktop update gives users control over preview lines and avatars and makes the chosen account explicit. This is structured density with selective emphasis, rather than a uniform grid of equally important cards. [S1]

**Interaction language.** The migration article treats continuity as part of design: users can retain familiar layout preferences while choosing a different inbox presentation. The current site groups its story around attention, time, context, and teamwork. Those groupings are stronger than a long undifferentiated menu of capabilities, although marketing claims should still be tested against actual product behavior. [S2] [S3]

**For Summon — adopt.** Make the current Profile unmistakable, especially when two Profiles contain similarly named cards. When sync and accounts are visible, distinguish the local workspace, the connected account, and the state of pending changes. Users should not have to infer scope from accent color. Keep ordinary information economical so that running, unsaved, failed, and unavailable states stand out when they matter.

**Adapt.** Summon's card size and placement are user-controlled. Do not introduce automatic priority sorting that silently moves their tools. Instead, use a small consistent state treatment and let the user decide spatial importance. A dense Master List and a spacious canvas can coexist as two useful views of the same content; they do not need identical item layouts.

**Avoid.** Do not make every card look urgent. Do not merge decorative hover glow with a running or error indicator. Do not apply a desktop inbox's permanently visible navigation structure to an ephemeral overlay without testing the lost space. Choice of view should solve an actual repeated task, not become another setup burden.

**Marketing implication.** Organize the story around a few jobs: recall reusable knowledge, compose material, and access small tools in context. Broader future ambitions can appear in clearly labeled concept material. A newcomer should understand the current benefit before encountering cloud accounts, billing, team administration, or a complete widget ecosystem.

![Spark shows an email list and reading pane, with collaboration comments visible beside the message.](../images/references/spark-current-priority-inbox.png)

*Readdle / Spark current product image, retrieved December 1, 2026; publication date unstated.*

![Spark's desktop migration image shows a compact navigation rail, inbox list, and large reading pane.](../images/references/spark-2026-inbox-choices.webp)

*Readdle, April 27, 2026: a concrete layout from its Classic migration article.*

**Sources:** [S1 — Desktop 3.27.5 design changes, current help](https://sparkmailapp.com/help/tips-tricks/whats-new-in-spark-desktop-3275) · [S2 — Spark versus Classic, April 27, 2026](https://sparkmailapp.com/blog/spark-vs-spark-classic) · [S3 — Current homepage](https://sparkmailapp.com/).

## What this group contributes to Summon

| Design question | Most useful references | Practical direction to explore |
| --- | --- | --- |
| How can the overlay feel instant and integrated? | Raycast, Things | Stable first frame, deliberate focus, fast keyboard paths, restrained transitions. |
| How can a large board stay calm? | Linear, Spark | Unequal visual weight, predictable state indicators, quiet supporting controls. |
| How can one product support many card types? | Notion, Craft | A common Card grammar, understandable local actions, contextual detail. |
| How can themes coexist with a strong identity? | Bear, Craft | Stable proportions and behavior across palettes; expressiveness in supporting surfaces. |
| How can the app grow without burdening the basic action? | Todoist, Things, Bear | Start with the useful content, expose additional controls when needed, reject panels that do not earn space. |
| How should the site demonstrate quality? | All eight, in different ways | Legible real product scenes, short completed workflows, and precise separation of current behavior from concepts. |

These are research-derived proposals. Their transfer to Summon should be judged with actual boards, long content, Light/Dark themes, keyboard-only operation, reduced effects, and the existing `<150 ms` responsiveness target. A reference screenshot cannot establish those outcomes.

[L1]: https://linear.app/now/behind-the-latest-design-refresh
[L2]: https://linear.app/now/how-we-redesigned-the-linear-ui
[L3]: https://linear.app/changelog/2026-03-12-ui-refresh
[N1]: https://www.notion.com/blog/updating-the-design-of-notion-pages
[N2]: https://www.notion.com/help/what-is-a-block
[N3]: https://www.notion.com/
[R1]: https://www.raycast.com/blog/the-new-raycast
[R2]: https://www.raycast.com/blog/a-technical-deep-dive-into-the-new-raycast
[R3]: https://manual.raycast.com/new-in-v2
[T1]: https://culturedcode.com/things/blog/2025/09/things-for-os-26/
[T2]: https://culturedcode.com/things/blog/2026/11/things-for-touch-macs/
[T3]: https://culturedcode.com/things/features/
[T4]: https://culturedcode.com/things/
[C1]: https://www.craft.do/blog/craft-update-3-6-5
[C2]: https://www.craft.do/blog/craft-update-3-2-6
[B1]: https://blog.bear.app/2026/11/bear-turns-10-and-it-still-feels-like-day-one/
[B2]: https://bear.app/
[B3]: https://bear.app/faq/about-free-and-pro-themes-in-bear/
[B4]: https://blog.bear.app/2025/09/bear-is-now-com-paw-tible-with-new-oses-with-adapted-glassy-look/
[D1]: https://www.todoist.com/help/todoist/product-updates/2026-changelog-HD3jJAtLd
[D2]: https://www.todoist.com/features
[D3]: https://www.todoist.com/
[S1]: https://sparkmailapp.com/help/tips-tricks/whats-new-in-spark-desktop-3275
[S2]: https://sparkmailapp.com/blog/spark-vs-spark-classic
[S3]: https://sparkmailapp.com/

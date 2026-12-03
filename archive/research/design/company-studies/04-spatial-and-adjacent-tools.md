# Spatial workspaces and adjacent desktop tools

Research date: **2 December 2026**. These six studies complement the 24 platform, productivity and brand references. They were selected for the problems they solve closest to Summon: bringing tools into the current context, organizing personally meaningful space, composing actions, and growing a collection without losing it. They are not a ranking or a claim that every studied product has exemplary accessibility.

The most consequential competitive finding is that **summoning an overlay, displaying visual grids, and running customizable actions are already shared territory**. Summon's opportunity should be evaluated as a particular combination of freeform personal layout, reusable composition, mixed tools, continuity and a short return-to-work loop. The evidence below supports that framing; it does not establish exclusivity or market demand.

## 1. Alfred — action grammar and multiple representations

**Why study it.** Alfred is a close reference for fast invocation, accumulated expertise and programmable workflows. Its current Grid View documentation also makes it a useful counterexample to the claim that launchers are necessarily text-only.

**Current evidence.** Universal Actions starts with an object—text, a URL or files—and offers actions relevant to its type. The documentation makes the selection and action stages explicit. Grid View presents thumbnails and files, can include filtering, and offers a choice between usage-based sorting and a fixed input sequence. These are current documented capabilities, not a claim about a newly launched 2026 redesign. [SPA-A1] · [SPA-A2]

![Alfred Grid View with a selected image, labeled thumbnails and an input area.](../images/references/alfred-grid-navigation.webp)

*Official current documentation image, asset date unspecified. Grid View gives a visual collection both recognition cues and a keyboard-oriented selection model. © Alfred.*

**Visual reading.** The image shows a compact dark frame, repeated thumbnail bounds, short labels and a strong selected item. Imagery does most of the differentiation; the surrounding controls establish consistency. It is expressive because the user's material is expressive. Uniform chrome makes the active item's teal treatment meaningful.

![Alfred Universal Actions with source text and actions shown in adjacent areas.](../images/references/alfred-universal-actions.webp)

*Official documentation image. The source text remains visible beside the relevant actions, reducing ambiguity about what the command will affect. © Alfred.*

**Interaction lesson.** Object-first and action-first flows can coexist. “Use this text” differs from “find my review prompt,” even if both open the same application. Alfred's cheatsheet also distinguishes navigating a stacked view from dismissing the whole launcher, while showing shortcuts in the context of real operations. Snippets can be browsed as well as invoked through keywords. [SPA-A3] · [SPA-A4]

**Apply to Summon.** Make the target and outcome readable before activation: a Snippet copies resolved text; a Terminal runs its configured command; a Browser opens or restores a session. Keep Master List search and direct canvas recognition as equal routes into the same objects. An eventual clipboard transformation should show the chosen input and destination rather than using a generic sparkling action button.

**Do not copy blindly.** A ranked result grid is not equivalent to a user's saved arrangement. Reordering a search result can be useful; reordering a personally arranged canvas can destroy its learned map. Universal Actions' global selection shortcut requires macOS Accessibility permission according to Alfred's help; that mechanism cannot simply be imported into Summon's App Store edition. [SPA-A1]

**Design question.** Can a person name both the object and the effect before pressing Return, and can they still do it when only images—not familiar titles—are visible?

## 2. Obsidian Canvas — visible relationships and navigable complexity

**Why study it.** Canvas demonstrates the difference between a spatial representation and a collection of decorative cards. Position, groups and labeled connections can carry information that a list cannot show simultaneously.

**Current evidence.** The product page places notes beside images, PDFs, media and interactive web pages, and describes local storage in the open JSON Canvas format. Its help distinguishes canvas-only text cards from file-backed notes: text cards persist in the canvas but do not participate in backlinks until converted to files. [SPA-O1] · [SPA-O2]

![Obsidian Canvas with research notes and images grouped into colored regions.](../images/references/obsidian-canvas-grouping.webp)

*Official current product-page screenshot; asset date unspecified. Broad tinted regions establish grouping while small cards retain their own identities. © Obsidian.*

**Visual reading.** Color is concentrated in group boundaries and a few relationship cues; most reading surfaces stay neutral. Different content sizes are tolerated. A large image, a short label and a dense note can participate in the same composition without identical interiors. The result feels arranged around thought rather than forced into a dashboard template.

![An Obsidian help canvas that places linked notes inside named groups.](../images/references/obsidian-canvas-help-vault.webp)

*Official product-page example. Connection lines help explain this particular knowledge map; they would be excessive around every routine Summon action. © Obsidian.*

**Interaction lesson.** A spacious canvas eventually needs deliberate ways to navigate and recover orientation. Current help includes explicit alignment controls, zoom-to-selection, zoom-to-fit, jumping to a named group, and a read-only setting. Those are tools for managing spatial complexity, not evidence that infinite space is intrinsically easy to use. [SPA-O2]

**Apply to Summon.** Preserve the distinction between the personal working surface and the complete collection. Summon's hidden-but-searchable cards already allow reusable ingredients to remain in the Master List while a few frequently used compositions occupy the canvas. Future grouping should communicate purpose and make collective manipulation easier, without requiring every user to create a taxonomy first. Show composition relationships on demand, near the editor, where the question is “what does this use?” or “what changes if I edit it?”

**Do not copy blindly.** Obsidian's selected-card editing model serves a sustained thinking space. Summon's current Snippet canvas action serves rapid copy and return. Replacing single-action cards with double-click-to-edit semantics would change the product's core loop. Nor should connection lines imply that an item executes another item: a visual link, a text reference and a command dependency have different meanings.

**Design question.** As the collection grows, does each additional representation reduce uncertainty, or merely add another place the user must search?

## 3. Allume, formerly Muse — personal space and restrained navigation

**Why study it.** This product explores informal, mixed-media thought without insisting that every collection become a structured project database. Its current name is **Allume**; the earlier Muse work remains valuable when identified as historical research.

**Current evidence.** The live site describes nested boards, mixed content, search and quick-jump, local-first data and native iPad/Mac experiences. Its v4 announcement describes pulling back navigation chrome, adding Liquid Glass navigation/action bars, and offering optional AI integration with separate off, read-only and read-write settings. The article visibly displays **2 May 2026**, although its URL contains `2026-07`; the displayed date is recorded rather than inferring a July release. [SPA-U1] · [SPA-U2]

![Allume light mode with notes, images and excerpts arranged freely on a board.](../images/references/allume-2026-light-board.webp)

*Official v4.0 asset from the current website. The content has varied shape and density; navigation occupies a limited set of peripheral locations. © Allume.*

**Visual reading.** Small notes coexist with full documents and annotations. The surrounding canvas has a quieter value than the paper-like documents, so the content establishes hierarchy. Sparse controls do not make the arrangement sterile. This is useful evidence for a warmer Summon direction that retains specificity through actual user material.

![The same Allume content in dark mode with restrained navigation.](../images/references/allume-2026-dark-board.webp)

*Official v4.0 asset. Dark mode preserves the relative weight of excerpts and media instead of flattening everything into identical dark tiles. © Allume.*

**Interaction lesson.** Ink & Switch's **April 2019** Muse prototype report explains spatial zoom, continuous orientation and a shelf that carries material between boards. It also records constraints and unresolved problems; it is a design research account, not a modern product specification or controlled proof of universal spatial superiority. [SPA-U3]

**Apply to Summon.** Borrow the respect for personally meaningful arrangements and continuity between an object and its detail view. If future widgets contain real text, controls or images, give their interiors the structure their task requires. The brand can feel personal and thoughtful without pretending that every action is a page in a notebook. For optional AI work, explicit access levels are a better starting point than an unexplained “AI enabled” switch.

**Do not copy blindly.** Nested boards and continuous zoom belong to a sustained thinking environment. Summon's fast overlay needs an immediate scale and a reachable next action; a person retrieving a familiar prompt should not navigate through a world. If nested collections are explored later, they must preserve a clear route home and coexist with direct retrieval. A minimal toolbar also needs discoverable alternatives to gestures.

**Design question.** Can users feel at home in their own arrangement while still understanding how to navigate someone else's workspace?

## 4. Dropover — temporary surfaces that still have clear ownership

**Why study it.** Dropover is a particularly close reference for a small surface that appears during work, accepts material, and lets the user continue. Its modern scope extends beyond a passive temporary shelf.

**Current evidence.** Dropover 5.4, dated **1 November 2026**, adds integrated screenshot capture, shelf sorting and broader color tinting. Current guides describe persistent pinned shelves, customizable actions and separate global versus active-shelf shortcuts. [SPA-D1] · [SPA-D2] · [SPA-D3] · [SPA-D4]

![Dropover shelf and its name, color and pinning controls.](../images/references/dropover-2026-shelf-colors.webp)

*A single sampled frame from the official 5.4 animation. It shows the customization popover, not the full animated transition. © Tappable Software / Dropover.*

**Visual reading.** The shelf preserves a recognizable collection while its settings appear in an adjacent layer. Name, color and pinning are understandable local attributes. This is a useful example of progressive disclosure through a small, anchored surface rather than a trip to a full settings window for every decision.

![Dropover shelf with a sort menu next to its file grid.](../images/references/dropover-2026-shelf-sort.webp)

*Official 5.4 screenshot. The menu exposes the collection's ordering rule without replacing the file view. © Tappable Software / Dropover.*

**Interaction lesson.** Floating does not mean globally active. Dropover explicitly separates global shortcuts from commands that work only on the active shelf. Its FAQ also explains that adding a Finder file to a shelf retains a reference rather than copying or moving the file; later dragging has separate move/copy semantics. That distinction is a major part of the product's usability, even though it is less photogenic than blur. [SPA-D3] · [SPA-D5]

**Apply to Summon.** Define what a future asset card owns: an embedded copy, a link to a local file, or a temporary selection. Show missing-file and permission states rather than presenting an empty thumbnail. Distinguish “remove from this workspace” from “delete the original file.” For shortcuts, let the active context determine the recipient; a key inside an editor or live Terminal should not also act on the whole canvas.

**Do not copy blindly.** Summon's current cards persist and have reference relationships; they are not disposable staging objects. A close button should not be allowed to conflate hiding a card, closing a Browser session and deleting an object. Pinned shelves and Custom Actions also mean that “all shelves are single-purpose and temporary” is an inaccurate competitive claim. [SPA-D2] · [SPA-D4]

**Design question.** Does every movement of material make ownership and destination clearer, especially when the destination is another app?

## 5. Elgato / Stream Deck — actions, context and the virtual deck

**Why study it.** Stream Deck makes repeated actions recognizable and learnable through stable placement, customized labels and immediate local feedback. Its **Virtual Stream Deck** is direct evidence that an on-demand software overlay is no longer a category distinction by itself.

**Current evidence.** Elgato's current product page describes virtual keys that can be pinned or summoned to the cursor. Its setup guide, updated **26 March 2026**, describes fixed/dynamic placement, multiple panels, configurable auto-hide, and layouts up to 8 × 8. The guide also specifies supported-device or Stream Deck Mobile Pro unlocking conditions; the product should not be described as an unrestricted free standalone overlay. [SPA-E1] · [SPA-E2]

![Virtual Stream Deck panels visible around a laptop workspace.](../images/references/elgato-virtual-deck-desktop.webp)

*Official guide composite. Multiple on-screen action groups show why “available above your work” alone is insufficient differentiation. © Elgato.*

**Visual reading.** The deck uses familiar pictograms, large stable targets and a finite grid. Personal iconography can make the surface recognizable, while the frame establishes a common grammar. This favors repeated discrete actions; it leaves less room for long readable material than Summon's resizable cards.

![A Virtual Stream Deck layout with only the occupied keys visible.](../images/references/elgato-virtual-deck-layout.webp)

*Official appearance example from the setup guide. This is a rendered key layout, not a screenshot of settings controls. © Elgato.*

**Interaction lesson.** Smart Profiles can follow the foreground application, but Elgato disables automatic switching while its configuration software is open. That is a valuable general principle: automation should not change the context a person is actively editing. Multi Actions exposes sequences and delays; its current help explicitly disallows nesting one Multi Action inside another. [SPA-E3] · [SPA-E4]

**Apply to Summon.** For proposed context-aware Profiles, preserve manual override and make a switch understandable. Avoid switching while the user is naming a card, dragging an object or preparing an action. For future action chains, show stages, their current result and what stopping actually stops. Text composition and command execution should share discoverable object relationships without pretending they have the same failure or undo behavior.

**Do not copy blindly.** Every action tile should not become an icon-only square. A reference sheet, scratchpad, Browser and running Terminal require different content density and input ownership. A fixed grid trades flexibility for predictable acquisition; Summon should retain freeform arrangement where it is useful, and test whether an optional compact deck is needed rather than automatically adding one.

**Design question.** Can users predict what a tile will do after a context switch, and can they identify partial completion in a sequence without reopening its configuration?

## 6. Milanote — making a flexible canvas teachable

**Why study it.** Milanote shows how a broad creative workspace can present concrete activities and useful beginnings. It is particularly relevant to the gap between “you can arrange anything” and “I know what to do first.”

**Current evidence.** Its visual note-taking page combines notes, images, tasks, media and files. The first-project guide, dated **7 April 2026**, starts with creating a board and adding content, then introduces templates and nested boards. A separate nesting guide explains navigation through a board hierarchy and inherited sharing. [SPA-M1] · [SPA-M2] · [SPA-M3]

![Milanote podcast-research board presented in a product marketing image.](../images/references/milanote-visual-notes.webp)

*Official current product-page image, asset date unspecified. A real project gives the flexible canvas a purpose; the perspective presentation is marketing art direction, not a usable reading size. © Milanote.*

**Visual reading.** Small text, images, color accents and task content create a visual rhythm tied to the project. The board demonstrates breadth through one credible working collection rather than a separate isolated tile for every feature. Summon's website can use the same narrative discipline with a prompt-review or meeting-preparation workspace.

![Milanote mixed content example with a project note, checklist, video and nested board.](../images/references/milanote-mixed-content.webp)

*Official product-page composite. Different interior structures tell users what each object contains. © Milanote.*

**Interaction lesson.** Empty states are part of information architecture. Templates give people a starting structure, but a structure that is too elaborate can create another thing to maintain. Nesting also has consequences: in Milanote's documented model, sharing a parent grants access to its nested boards. A folder-like appearance can therefore carry permissions meaning, not just visual organization. [SPA-M2] · [SPA-M3]

**Apply to Summon.** Propose a small useful starter workspace with one successful action and one visible opportunity to customize it. Let people replace example content immediately. Teach references by changing a reusable ingredient and seeing the result, after the user has already copied one useful composition. Keep the first onboarding choice closer to “what do you want within reach?” than to a questionnaire of every possible card type.

**Do not copy blindly.** Do not make a cloud account, template marketplace or collaborative structure the prerequisite to local value. Summon's Profile boundaries currently make references self-contained; visual grouping inside a Profile must not silently imply a new sync or sharing boundary. Future team surfaces need explicit membership and permissions, even when the visual nesting looks simple.

**Design question.** Can a newcomer achieve something with the sample workspace, then understand how to make it their own without reading a manual?

## Synthesis for Summon

| Adjacent pattern | Useful lesson | Summon-specific constraint |
| --- | --- | --- |
| Alfred's object → relevant action | Make target and outcome explicit; preserve multiple representations | App Store permission limits; stable canvas placement differs from ranked search |
| Obsidian's groups and connections | Relationships can be spatially inspectable | Quick-copy cards need not expose their entire content or connection graph on every invocation |
| Allume's personal mixed-media space | Let user material carry character; preserve orientation | Retrieval should not require traversing a zoomable world |
| Dropover's floating shelves | Make input context and file ownership unambiguous | Hiding, closing a session and deleting persistent content are separate actions |
| Stream Deck's learned action surface | Stable targets, local feedback, visible context | Freeform content and composition extend beyond a fixed icon grid |
| Milanote's concrete starting points | Teach flexibility through a useful example | Local value should precede optional accounts and complex setup |

A credible design promise is **“keep the reusable pieces and tools you need within reach of the work you are already doing.”** That is a proposed positioning direction, not final copy. Its proof should be a concrete workflow: invoke a familiar workspace over an active app, use or compose the right item, and continue in the original context.

## Sources

All sources retrieved **2026-12-02**. “Current” means inspected on that date; it does not supply a publication date. Images are attributed research references and are not cleared for reuse in Summon's marketing.

[SPA-A1]: https://www.alfredapp.com/help/features/universal-actions/ "Alfred — Universal Actions; current documentation, undated"
[SPA-A2]: https://www.alfredapp.com/help/workflows/user-interface/grid/ "Alfred — Grid View; current documentation, undated"
[SPA-A3]: https://www.alfredapp.com/help/getting-started/cheatsheet/ "Alfred — Cheatsheet; current documentation, undated"
[SPA-A4]: https://www.alfredapp.com/help/features/snippets/ "Alfred — Snippets and Text Expansion; current documentation, undated"
[SPA-O1]: https://obsidian.md/canvas "Obsidian — Canvas; current product page, undated"
[SPA-O2]: https://obsidian.md/help/plugins/canvas "Obsidian — Canvas help; current documentation, undated"
[SPA-U1]: https://allume.com/ "Allume — current product page, undated"
[SPA-U2]: https://allume.com/memos/2026-07-allume-v4/ "Allume, Glass, AI, and more; page displays 2026-05-02 despite URL month"
[SPA-U3]: https://www.inkandswitch.com/muse/ "Ink & Switch — Muse: Designing a studio for ideas; April 2019 historical research"
[SPA-D1]: https://dropoverapp.com/whats-new/5.4.0 "Dropover 5.4.0; 2026-11-01"
[SPA-D2]: https://dropoverapp.com/kb/pinned-shelves "Dropover — Pinned shelves; current documentation, undated"
[SPA-D3]: https://dropoverapp.com/kb/shelf-keyboard-shortcuts "Dropover — Keyboard shortcuts; current documentation, undated"
[SPA-D4]: https://dropoverapp.com/kb/custom-actions "Dropover — Custom Actions; last updated 2025-02-14"
[SPA-D5]: https://dropoverapp.com/faq "Dropover — FAQ; current documentation, undated"
[SPA-E1]: https://www.elgato.com/us/en/s/virtual-stream-deck "Elgato — Virtual Stream Deck; current product page, undated"
[SPA-E2]: https://www.elgato.com/us/en/explorer/products/stream-deck/virtual-stream-deck-beta-overview/ "Elgato — Virtual Stream Deck setup guide; updated 2026-03-26"
[SPA-E3]: https://www.elgato.com/us/en/explorer/products/stream-deck/smart-profiles-stream-deck/ "Elgato — Smart Profiles; current guide, undated"
[SPA-E4]: https://help.elgato.com/hc/en-us/articles/360027960912-Elgato-Stream-Deck-Multi-Actions "Elgato — Multi Actions; updated 2026-06-24"
[SPA-M1]: https://milanote.com/product/note-taking "Milanote — Visual note-taking; current product page, undated"
[SPA-M2]: https://help.milanote.com/en/articles/112349-creating-your-first-project "Milanote — Creating your first project; 2026-04-07"
[SPA-M3]: https://help.milanote.com/en/articles/9860073-nesting-boards "Milanote — Nesting boards; 2024-11-18, current documentation"

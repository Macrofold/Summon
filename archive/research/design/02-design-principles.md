# Design principles for Summon

These are the **recommended principles from this research**. Existing repository constraints remain binding; new suggestions remain proposals until adopted. The principles are written to guide decisions, not to become a list of decorative requirements.

## 1. Make returning to work the success state

Summon's short interaction loop should end with the user confidently back in the original task. Minimize the steps between invocation and useful action. Preserve the existing focus-restoration and Escape rules. An entrance animation should never become a gate that delays input.

**Example:** A familiar Snippet is invoked, copied, and the user resumes typing where they were. An embedded Terminal stays interactive when the user deliberately enters it. Those are different intents and should not share a blanket dismissal rule.

**Review question:** Can a user complete the common action without reading a modal, waiting for decoration, or repairing focus? **Evidence:** [overlay lifecycle](../../../docs/features/platform/overlay-lifecycle-and-focus.md), [performance targets](../../../docs/features/platform/accessibility-and-performance.md), Raycast and Things studies.

## 2. Preserve the meaning of place

Position, size, label and neighborhood can become a user's learned map. Treat their arrangement as content. A screen-size change may require non-destructive display adaptation, but it should not silently rewrite the saved layout. Future context-aware switching should make the active Profile clear and give the user control over unexpected changes.

**Example:** The large review card stays in its familiar area when nearby cards change. Search results can be ranked dynamically; the user's saved board should not be rearranged merely because ranking changes.

**Review question:** Will repeated use strengthen recognition, or will the interface keep moving the target? Historical spatial-memory evidence is suggestive, not a guarantee; test repeated-use retrieval against search. [Spatial canvas owner](../../../docs/features/workspace/spatial-canvas-and-layout.md) · [Data Mountain research](https://www.microsoft.com/en-us/research/publication/data-mountain-using-spatial-memory-for-document-management/).

## 3. Make the primary action predictable

Before activation, a user should understand whether a card copies text, opens a Browser, or runs a Terminal command. Preserve recognizable type cues and action names. Editing, moving and invoking a card must have distinct interaction paths; passing the drag threshold must not run its primary action.

**Example:** A Terminal has a visible running/idle state and an action that explains execution. A Snippet's edit utility does not compete with its copy target. Future destructive or external actions need consequence-specific handling rather than inheriting a harmless copy interaction.

**Review question:** What will happen if I click this, and can I inspect or edit it without triggering that action? [Card types](../../../docs/features/workspace/card-creation-and-type-system.md) · [UI rules](../../../.agents/rules/ui-ux.md).

## 4. Reveal complexity at the moment it becomes useful

Keep the everyday board direct. Put detailed configuration in a consistent editor, inspector or Theme Studio route. Progressive disclosure works when the next layer is discoverable; hiding every meaningful control behind an unexplained icon does not make a product simple.

**Example:** A new user creates one useful card without understanding all appearance options. Someone editing a reusable prompt can inspect its references and dependents. A person changing themes can reach advanced materials deliberately rather than seeing every slider at first use.

**Review question:** Does this control help the current decision, and can users find it when needed? [Progressive disclosure](https://www.nngroup.com/articles/progressive-disclosure/) · [Theme Studio owner](../../../docs/features/appearance/themes-and-theme-studio.md).

## 5. Keep content more stable than its surroundings

Use material, elevation and motion to establish relationships. Text, controls and live tools need a dependable reading plane. Transparency must be controlled against the actual background, not only a curated wallpaper. A subtle effect is still a problem if it reduces legibility or causes a flash during summon.

**Example:** The workspace veil softly separates the desktop; a floating toolbar can feel translucent; a long editor remains sufficiently opaque. Reduced Transparency produces attractive, legible solid surfaces without hiding the entire working context behind an unnecessary opaque wall.

**Review question:** Is the content still readable over a white spreadsheet, a dark terminal and a busy image? **Sources:** Apple and Microsoft material guidance in the [platform study](company-studies/01-platform-and-system-design.md); existing [appearance contract](../../../docs/features/appearance/themes-and-theme-studio.md).

## 6. Assign visual signals one meaning at a time

Hover, keyboard focus, selection, running, saving, error and synchronization are different states. Do not express all of them as the same colored glow. Pair important state with shape, icon or text so hue is not the only cue. Preserve the user's chosen theme while keeping these distinctions stable.

| State | Recommended expression | Common ambiguity to avoid |
| --- | --- | --- |
| Hover | Small surface/border change; optional description | Appearing selected or already activated |
| Keyboard focus | Clear, stable focus outline | A glow that disappears into the desktop |
| Selection | Persistent selected treatment | Looking like a temporary hover |
| Running | Labeled status, steady indicator under reduced motion | Suggesting an idle Browser is executing something |
| Unsaved/failure | Nearby explicit text and recovery action | A success toast before persistence succeeds |
| Local/synced/shared | Scope-specific icon and readable details where relevant | Implying that every card is uploaded or shared |

**Review question:** Can a user explain the state without guessing from color? [Truthful-state rule](../../../.agents/rules/ui-ux.md) · [non-text contrast](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html).

## 7. Design for recognition and efficient retrieval together

Titles, icons, images, grouping and consistent placement help recognition. Search, shortcuts and the Master List help large or unfamiliar collections. Neither route should become a second-class fallback. Icons work best when recognizable; unfamiliar actions need labels or an easy explanation.

**Example:** A person recognizes their own colored review card, while a teammate finds an unfamiliar card through the Master List. Both can inspect its description and activate it from the keyboard.

**Review question:** Can a first-time user find the action, and can an experienced user perform it quickly? [Recognition guidance](https://www.nngroup.com/articles/recognition-and-recall/) · [Profiles/Master List owner](../../../docs/features/workspace/profiles-and-master-list.md).

## 8. Make composition understandable through concrete outcomes

Show the source reference, its resolved content and the scope of an edit when they matter. Avoid requiring the user to understand a directed graph to reuse text. A future action chain or AI transformation should retain inspectable inputs, outputs and provenance rather than hiding behind a vague “magic” control.

**Example:** Editing a shared rules snippet shows where it is used. A composed review prompt can be inspected as the text that will actually be copied. Broken references or cycles explain what the user can repair.

**Review question:** Can someone predict what changes elsewhere when this item is edited? [Snippet/composition owner](../../../docs/features/cards/snippet-cards-and-composition.md). Future action/AI examples are research proposals, not shipped behavior.

## 9. Keep identity consistent while allowing personal expression

A design system should define semantics and component behavior; a theme should change their expression. Preserve the same action hierarchy, state meanings and interaction geometry across themes. Keep the recognizable Summon identity in its mark, tone, structural rhythm and motion, not in a hardcoded accent that overrides personal settings.

**Example:** Kyoto Washi can feel paper-like while Tokyo Night feels darker and more technical. Both still make focus, edits, references and errors understandable. Account pages can use the existing neutral palette without pretending to be a user's live desktop theme.

**Review question:** Is this a shared semantic rule or only a style preference? Reuse `ResolvedTheme` and shared surfaces rather than adding local exceptions. [Theme system](../../../docs/features/appearance/themes-and-theme-studio.md) · [web UI blueprint](../../../docs/projects/personal-cloud-sync-ui-design.md).

## 10. Treat accessibility and input behavior as core craft

Keyboard-only use, screen-reader names, IME input, text scaling and reduced-motion/transparency states should be designed with the ordinary UI. Card manipulation also needs non-drag alternatives where required. The website should target WCAG 2.2 AA; native interfaces should honor platform guidance and the repository's existing accessibility contract. This is a proposed website target, not a conformance certification.

For web surfaces, normal text generally needs 4.5:1 contrast and qualifying large text 3:1; meaningful non-text controls/states generally need 3:1 against adjacent colors. WCAG 2.2's 24-by-24 CSS-pixel target-size minimum has exceptions and spacing provisions; it is not a universal instruction to make every desktop control 24 pixels, nor a substitute for comfortable touch targets. The dragging criterion requires a single-pointer non-drag alternative; keyboard support alone does not satisfy that particular criterion.

**Review question:** Can the same task be completed without precision dragging, hover, color recognition or animation? [Contrast](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) · [Target size](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html) · [Dragging](https://www.w3.org/WAI/WCAG22/Understanding/dragging-movements.html) · [Native owner](../../../docs/features/platform/accessibility-and-performance.md).

## 11. Make scope, privacy and recovery visible when they matter

Local-first value should be available before optional accounts or network features. The interface must tell the truth about local-only versus synced data, Direct-only capabilities, stale information, failed writes and recoverable history. A calm interface should not hide consequential uncertainty.

**Example:** A local-only card is not described as backed up to the cloud. A Terminal capability unavailable in the App Store edition is explained before purchase or setup. A failed save offers recovery beside the affected work.

**Review question:** What might the user believe has happened, and does that match the actual state? [Sync specifications](../../../docs/features/sync/README.md) · [Terminal capabilities](../../../docs/features/cards/terminal-cards.md).

## 12. Earn delight through useful precision

Use a limited set of expressive moments: invocation, a successful action, a live theme preview, or a clear explanation of composition. Repeated interactions should become comfortable, not theatrical. Marketing can use more expressive scale and storytelling, while preserving an honest view of the product.

**Example:** A concise summon transition establishes the temporary layer. A homepage demonstration shows a prompt assembled from reusable pieces. Neither requires persistent particles, animated borders around every card, or a long transition before input works.

**Review question:** If the effect is removed, what information or feeling is lost—and is that benefit worth its cost? [Modern effects](03-modern-visual-language-and-effects.md) · [Marketing principles](06-marketing-site-strategy.md).

## A practical review rubric

Evaluate a proposed change through five tasks: find a familiar card, find an unfamiliar card, edit a composed snippet, use a live tool, and recover from an error. Check both a sparse board and a dense board; light/dark backgrounds; keyboard/pointer; large text; reduced motion/transparency; and both distribution/platform constraints when applicable.

Reject a direction for a concrete failure—unreadable text, ambiguous action, lost focus, destructive layout change, blocked input or misleading scope—before comparing aesthetic preference. Among directions that work, choose the one that best communicates the product and remains enjoyable under repeated use. Detailed evaluation belongs in [Validation and adoption](07-validation-and-adoption.md).

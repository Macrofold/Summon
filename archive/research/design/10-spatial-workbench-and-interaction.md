# Designing a spatial workbench that stays within reach

**Research synthesis, 2 December 2026.** Summon's design should reconcile two legitimate intents: briefly borrowing something from a familiar workspace, and deliberately working inside a live tool or editor. The first should finish quickly; the second should remain stable for as long as the user needs it. A blanket “everything dismisses after a click” rule would damage the second, while permanent dashboard chrome would burden the first.

This chapter develops an interaction language for the broader ambition in [PRODUCT_IDEAS.md](../../../PRODUCT_IDEAS.md). **Current contract** means the behavior in the linked repository specification; it does not mean this research ran the native app. **Proposed** means a research recommendation for future design, particularly for card types that do not yet exist. The [principles](02-design-principles.md) define the overall standard; this chapter makes that standard concrete through journeys, object semantics and edge cases.

## 1. Define the product through a complete loop

The useful unit of design is **invoke → recognize or find → act or work → return**. The product should be understandable at each step:

| Moment | User's immediate question | What the interface should provide |
| --- | --- | --- |
| Invoke | “Did my workspace appear, and is it the right one?” | Immediate stable placement, active Profile identity, reachable controls |
| Recognize or find | “Where is the thing I need?” | Personal landmarks plus an equally effective searchable Master List |
| Inspect if needed | “What will this do?” | Type, action name, relevant input and scope; a clear edit route |
| Act or work | “Did it happen, or am I still interacting?” | Confirmation for completed transfer; sustained focus for an editor or live tool |
| Return | “Am I back where I intended?” | Correct focus restoration, retained work, no surprise paste or context switch |

The [adjacent-tool studies](company-studies/04-spatial-and-adjacent-tools.md) establish that visual grids, floating shelves, custom actions and cursor-summoned decks already exist. A stronger Summon identity comes from the coherence of this full loop with reusable composition and a persistent personal arrangement. This is a design opportunity to validate, not a claim of unique invention.

![Original interaction study contrasting quick retrieval with sustained work while the original app remains visible behind Summon.](images/interaction/quick-use-and-work.svg)

*Original explanatory study. Current card names and action semantics are used; geometry and styling are illustrative. It is not a live application screenshot or a proposed replacement layout.*

## 2. Establish the layers before deciding their appearance

A spatial interface becomes difficult when everything appears equally elevated and equally interactive. Give each layer a distinct purpose:

1. **Original work:** The external app is the reason Summon was invoked. Keep enough context to explain the relationship, while avoiding unreadable text on a busy background.
2. **Workspace:** The user's persistent arrangement and current Profile. This is content they own, not an automatically reflowed collection of suggestions.
3. **Active object:** A focused card, current search result, editor or expanded tool. Its boundaries identify where input belongs.
4. **Temporary decision:** A menu, reference picker, dialog or tool-specific popover. It should appear near its cause and have a predictable route back.
5. **Outcome:** A copied result, saved edit, running process or failed operation. Feedback belongs near the object where possible; a global banner is justified when the whole workspace is affected.

These are conceptual roles, not five mandatory panels or five new rendering components. The existing [canvas layering contract](../../../docs/features/workspace/spatial-canvas-and-layout.md) already defines actual layers. Material, borders and typography should clarify that hierarchy before decorative depth is added.

A frosted editor may look beautiful in isolation and still fail if the underlying browser changes from white to a saturated image. An opaque editor can preserve the feeling of a floating workbench through its relationship to the canvas, edge treatment and entrance, without making its reading plane translucent.

## 3. Preserve the current action grammar

Summon's existing objects already have different lifecycles. A future visual system should communicate those differences instead of normalizing every tile into a generic “Open” button.

| Current surface | Primary interaction in the canonical contract | What remains active | Consequence for visual design |
| --- | --- | --- | --- |
| Snippet canvas card / Master List row | Resolve references, write clipboard, confirm, dismiss; optional Auto-Paste depends on edition/settings | The original app receives focus when appropriate | Type cue should mean copy; no multiline body dump on the current canvas card |
| Snippet editor selection | Standard selected-text copy resolves selected references for external text; it does not dismiss the overlay | Editor and caret remain active | Selection-copy and whole-card Copy are different operations |
| Idle Terminal card | Run the configured command when supported; an already running process is not restarted by primary activation | Session can continue while hidden or in another Profile | Distinguish idle, running and stopped; retain access to output and control |
| Interactive mini-terminal | The interior receives typing, selection and scrolling; its header handles card movement | Terminal owns its input | Do not place a whole-card click handler over the live interior |
| Browser card | Expand or restore the live session | Browser can remain alive when minimized | “Open,” “minimize,” “close session” and “open in system browser” require distinct cues |
| Card edit utility | Open the shared editor without triggering primary activation | Editor owns its task and save state | Edit must not look like the primary copy/run/open target |
| Drag / resize | Dragging crosses the existing movement threshold; resizing uses a perimeter handle | No primary action should also fire | Feedback should identify manipulation without moving the pointer target unexpectedly |

Sources: [Snippet composition and copy](../../../docs/features/cards/snippet-cards-and-composition.md), [Card types and shared editor](../../../docs/features/workspace/card-creation-and-type-system.md), [Canvas geometry](../../../docs/features/workspace/spatial-canvas-and-layout.md), [Overlay lifecycle](../../../docs/features/platform/overlay-lifecycle-and-focus.md).

**Hover is not focus; focus is not activation; activation is not always completion.** A pointer hovering over a card may reveal its description. Keyboard focus identifies the next recipient of input. A running indicator describes a process or session, even when another object has focus. A selected theme in a preview is not necessarily saved as the user's theme. Color alone cannot carry all these meanings.

For the current canvas, preserve the specification's title/icon/image labels and type badge. A small card may be a highly recognizable action target precisely because it does not show its whole payload. Longer content belongs in the editor or the appropriate live-tool interior. Future scratchpads and reference sheets may need visible content; that is a new card behavior to design explicitly, not a reason to silently alter Snippet semantics.

## 4. Make first use an actual success

A flexible canvas can create a blank-page problem. A tutorial that explains every type merely replaces that problem with a reading task. The current contract already provides an empty `Personal` Profile and a dismissible hint with the active shortcut. Any richer onboarding is a proposal layered onto that starting point. [Current Profile contract](../../../docs/features/workspace/profiles-and-master-list.md) · [First-launch behavior](../../../docs/features/platform/overlay-lifecycle-and-focus.md).

A useful proposed learning sequence is:

| Learning moment | Experience to prototype | What the person should understand afterward |
| --- | --- | --- |
| First useful action | Offer one relevant sample workspace or “Start empty”; use a clearly named Snippet in a real external task | Summon appears over existing work; this card copies something useful |
| Personal ownership | Replace the sample's title/content and place it somewhere memorable | The arrangement and content are theirs |
| Reuse | Add a second Snippet; show an example of an `@` reference only when editing | A reusable ingredient can be changed once and used in several compositions |
| Efficient retrieval | Introduce the Master List when the collection grows or the person searches | Visible cards are a working subset; hidden cards still exist |
| Additional power | Introduce another card type, Profile or optional network feature when the task calls for it | Advanced capability is available without being mandatory |

Milanote's concrete first-project flow and templates show how examples can teach a flexible workspace; Alfred's contextual commands show a route from visible actions to learned expertise. Those observations inform this sequence rather than proving its conversion rate. [Adjacent studies](company-studies/04-spatial-and-adjacent-tools.md).

Keep samples small and disposable. A starter workspace that opens with dozens of cards, fake integrations and unfamiliar shortcuts makes the user manage someone else's system. An AI prompt example should show ordinary useful text, not require provider credentials before the first successful copy. Optional account setup should explain continuity after local value has been demonstrated.

**Permission timing is part of onboarding.** Explain a permission at the point the person requests the feature that needs it. Summoning itself must not imply a need for macOS Accessibility permission; the current App Store edition does not support Auto-Paste. A shortcut conflict needs an alternative path through the menu bar/tray and a clear setting, not a failed first impression.

## 5. Grow the collection without moving the landmarks

A workspace can have thousands of stored cards without showing thousands of equally prominent tiles. Summon's current distinction between dedicated visible cards and the complete Master List is an important structural advantage: ingredients can remain searchable and referenceable without occupying the working surface. The current list searches titles, descriptions and literal content, and has stable title ordering outside search. [Master List contract](../../../docs/features/workspace/profiles-and-master-list.md).

A useful hierarchy is **Profile → working arrangement → object → detail**, with search available across the active Profile. It describes existing concepts; it does not propose an additional folder system. Maintain these separations:

- **Visibility is presentation.** Hiding an object from the canvas should not mean deleting it, stopping its live session, breaking references, or making it private.
- **Search ranking is retrieval.** It may surface a relevant result without changing the saved board. Exiting search should not leave the user in a rearranged personal space.
- **Grouping is meaning.** Optional future frames could express “review tools” or “call preparation.” The visual frame must not silently become a sync, permission or execution boundary.
- **Profile is context.** Its name should stay visible enough to prevent operating on the wrong collection. Current references are limited to one Profile; a cross-Profile reference is not an implied extension.

### Fit a different screen without rewriting the workspace

The current geometry contract temporarily clamps cards to a smaller display and restores their stored geometry on returning to a larger one. Only an intentional drag or resize changes saved geometry. The overlay chooses the display containing the pointer and remains on it throughout that invocation. [Canvas contract](../../../docs/features/workspace/spatial-canvas-and-layout.md) · [Display/focus contract](../../../docs/features/platform/overlay-lifecycle-and-focus.md).

The hard design problem is not merely “are all cards onscreen?” Several clamped cards may overlap, and an enlarged text scale can change what is readable within a small card. Review reachable edit controls, stable focus, recognizable labels and the Master List route under those conditions. Do not solve crowding with unrequested automatic sorting. If an explicit “arrange for this display” action is explored later, its persistence and undo semantics need separate design.

### Treat automated context switching as assistance

A future app-aware Profile should indicate why it changed and let a manual choice remain meaningful. Prototype suppression during active editing, dragging, dialogs and an in-flight action. Elgato's Smart Profiles pause while its configuration software is open, an instructive precedent for protecting the context a person is modifying. [Smart Profiles](https://www.elgato.com/us/en/explorer/products/stream-deck/smart-profiles-stream-deck/).

## 6. Teach composition as reuse before showing a graph

A reference means something more concrete than “connected.” In the current Snippet model, it inserts another card's text into the resolved output, in order. It does not open the referenced card, execute a command, copy its styling, or establish a permission relationship. The editor's reference chip, Back navigation and Used by section already expose useful parts of that model. [Composition contract](../../../docs/features/cards/snippet-cards-and-composition.md).

Use a worked example when designing explanations:

1. **Review Rules** contains the reusable instruction “Check correctness and missing cases.”
2. **Review Prompt** includes `@Review Rules`, a literal line break, and its task-specific instruction.
3. Editing **Review Rules** changes the text used by its parent compositions.
4. Whole-card Copy produces the resolved plain text, preserving explicit spacing; it does not include a visual chip.

A proposed resolved-output preview would answer “what will I copy?” near the primary action. It should label source versus output and reveal errors before a user mistakes them for successful copying. Current error behavior already protects the clipboard on missing references, cycles, empty output and write failure; the visual design should make the repair path understandable.

For future dynamic templates, surface only the fields the chosen action actually requires. Repeated references to one variable should not ask the same question many times. That recommendation needs an eventual field-scope contract; it is not current functionality. For future live or AI outputs, record whether a downstream value is current, stale, missing or based on an earlier run. A live connection line does not prove the value is fresh.

**Do not make the graph the default dashboard.** On-demand relationships help people edit and troubleshoot; permanent connectors around familiar copy targets can turn an efficient board into a diagram the user must parse on every invocation.

## 7. Expand card types through behavior families

A common shell can preserve identity without forcing every widget into one shape. The table below is a **proposal for evaluating the product-ideas ambition**, not a list of approved features or an instruction to change existing card types.

| Behavior family | Examples | Information needed before acting | Result and lifecycle |
| --- | --- | --- | --- |
| Transfer | Current Snippet; future fill-in template | What text/material will transfer and where | Confirm the actual transfer; dismiss only when that transfer ends the interaction |
| Trigger | Current Terminal command; future Shortcut/action | Action name, relevant target and current availability | Show accepted/running/completed/failed distinctly; hiding does not imply stopping |
| Live workspace | Current Terminal/Browser; future scratchpad | Which interior owns input and how to leave it | Retain purposeful work; separate minimize, stop and delete |
| Reference | Future cheat sheet or pinned excerpt | Subject, source and scale | Reading need not activate anything; content can remain visible deliberately |
| Stateful control | Future checklist, counter, timer | Current value and next operation | One interaction changes state; reset and pause differ from deletion |
| Live information | Future meeting or telemetry card | Source, freshness and loading/offline status | Updates should not constantly demand attention or reorder the board |
| Transformation | Future AI/clipboard tool | Exact input, provider/local scope, expected output | Output is inspectable; copying, replacing and sending remain separate acts |
| Asset collection | Future file shelf/brand kit | Embedded file versus reference, count and destination | Removing a card must not silently delete external originals |

The shared anatomy is **identity, primary purpose, current state and access to detail**. Its expression can vary: a compact icon tile for a familiar command, a wider number-and-label timer, a readable note, or a full live tool. The common system should prevent ambiguity, not eliminate useful variety.

![Original study of four behavior families with distinct actions and state feedback.](images/interaction/card-behavior-families.svg)

*Original proposal study. Snippet follows the current header-only idea; checklist, live-information and transformation examples illustrate future families. They do not imply shipped functionality or approved components.*

A design review should ask of each new card: **What does clicking the body do? What does typing do? What continues when hidden? What is persisted? What is reversible?** If those answers differ from another type, visual similarity must not conceal the difference.

## 8. Make automation legible through control and consequences

The broader ambition includes AI transforms, action chains and live data. The right starting point is an explicit operation, not a universal chat box attached to every card. Microsoft's Human-AI Interaction guidelines offer useful grounding for setting expectations, enabling dismissal and correction, and accommodating failure; the underlying paper is from **2019** and does not specifically validate modern agentic workflows or Summon. [Research paper](https://www.microsoft.com/en-us/research/publication/guidelines-for-human-ai-interaction/).

For proposed automation, design these moments together:

- **Before:** Show the input or a useful summary, what it will affect, and whether it uses the device or an external service. A clipboard source should be deliberate rather than silently changing while the person reviews the action.
- **During:** Distinguish queued, started and actually completed work. A spinner is not evidence that an external action happened. Offer a stop control only when its effect can be explained.
- **After:** Keep useful output inspectable. “Copy result,” “replace selection” and “send to a service” have different consequences and should not be conflated.
- **On partial failure:** Identify completed stages and the failed stage. Retrying a whole sequence can repeat earlier side effects; a generic Retry button is unsafe when that difference matters.
- **On changed inputs:** Explain that an output was produced from an earlier source. A previously useful summary should not look current after its context changes.

Allume's current opt-in off/read-only/read-write access model is an instructive example of making external tool access concrete. Summon's existing local-first and edition constraints still govern its own design. No new access model is adopted by this research. [Allume v4 announcement](https://allume.com/memos/2026-07-allume-v4/).

Avoid reflexive confirmation dialogs on harmless repeated actions. Proportion friction to consequence and uncertainty. The cost of copying familiar text differs from running an external action, overwriting a document, or publishing information. A clear preview and a stable permission boundary can often do more useful work than repeatedly asking “Are you sure?”

## 9. Make spatial operation accessible without sight or dragging

A canvas is a visual representation; it must not become the only way to understand the collection. The Master List can provide a logical route to every card, but it is not sufficient if actions, state or relationships are available only in the canvas. A nonvisual route should answer the same questions about identity, type, state, scope and outcome.

For native interfaces, use platform accessibility semantics; for Windows/web-rendered components, use the corresponding web conventions where appropriate. WAI-ARIA guidance distinguishes focus from selection and describes navigation within composite controls. A `grid` role carries keyboard and assistive-technology expectations; applying the role alone does not make an arbitrary freeform canvas accessible. [Keyboard interface guidance](https://www.w3.org/WAI/ARIA/apg/practices/keyboard-interface/) · [Grid pattern](https://www.w3.org/WAI/ARIA/apg/patterns/grid/).

**Research recommendations for the future design kit:**

| Need | Design implication |
| --- | --- |
| Understand a card without its visual position | Expose its full title, type, state and primary action in a logical reading order |
| Find an object at a predictable point | Keep focus visible and stable when results update; restore it after dialogs and deletions |
| Reach details without accidental activation | Offer explicit Edit/details routes for keyboard, pointer and assistive technology |
| Manipulate without precise dragging | Explore menu or dialog operations for position/size and object movement, with a single-pointer alternative as well as keyboard access |
| Operate a live interior | Make entry and exit discoverable; do not intercept a terminal, editor or IME's keys |
| Hear useful progress | Announce meaningful completion/error states without reading every telemetry refresh |
| Use voice input | Keep visible labels and accessible names aligned; avoid controls named only “button” or “more” without context |
| Enlarge text or change language | Preserve the full canonical title in accessible detail; allow layout to adapt without truncating the only action label |

WCAG's dragging criterion specifically calls for a single-pointer alternative when applicable; keyboard support alone does not satisfy that requirement. These proposed routes need actual prototype and assistive-technology testing. They are not a claim that the current native canvas already implements every suggested operation. [Dragging movements](https://www.w3.org/WAI/WCAG22/Understanding/dragging-movements.html).

## 10. Design interrupted work as carefully as the ideal path

Current focus rules already address situations that attractive stills cannot show: innermost-first Escape, IME ownership, Terminal Escape passing through to the PTY, deliberate application switching, and cancelling stale copy/Auto-Paste work. Preserve those rules while changing appearance. [Overlay lifecycle](../../../docs/features/platform/overlay-lifecycle-and-focus.md).

Use these scenarios to review a proposed design:

1. A user opens a reference picker, then presses Escape. Only the picker should close; the edit remains understandable.
2. A user types in a Terminal. Escape belongs to the shell interaction rather than dismissing the workspace.
3. A user deliberately switches to a different external app. Summon should not pull them back to the app that happened to precede invocation.
4. A user dismisses and immediately reopens during a copy operation. Old completion feedback must not paste into the new context or close it.
5. A user loses a cloud connection. Local save and remote synchronization need distinguishable messages.
6. A user deletes or hides a card. Focus needs a sensible destination, and live sessions or dependencies must follow the established contract.
7. A user changes display size. The saved arrangement must remain intact even if presentation is temporarily constrained.
8. A future action partially succeeds. The result must explain what happened, not return to an apparently untouched “Run” state.

The visual system should make errors proportionate and actionable. “Unsaved — Retry” belongs to persistence; “Copied” belongs to a successful clipboard write; “Running” belongs to an active process; “Updated 8 minutes ago” belongs to information freshness. These are different messages because they answer different user questions.

## What to prototype next

Use one consistent workflow across the visual directions: **summon over real work → copy a familiar Snippet → return to the original app → summon again → edit a reusable ingredient → return to its parent → use a live tool → dismiss deliberately**. Add an unfamiliar-item search, a smaller display and one recovery case. The sparse, personally arranged canvas and the dense Master List should both feel intentional.

Before choosing components, evaluate whether users can predict each action, retain orientation and explain the current state. Then evaluate style preference. The [validation chapter](07-validation-and-adoption.md) owns the broader evaluation process; the [design-system blueprint](05-design-system-blueprint.md) translates adopted findings into reusable components. Future families remain research proposals until their behavior is selected and specified.

# Validation and adoption

This describes how to choose and develop the eventual visual language. It does not report tests of a new application, select a final direction, or add an implementation requirement to the current task.

## Separate three questions

**Does it work?** Check task completion, errors, input/focus behavior, legibility, accessibility and speed. A direction that fails a core workflow needs correction before aesthetic comparison.

**Does it feel right for Summon?** Compare personality, distinctiveness, trust, flexibility and repeat-use comfort. These are informed judgments, not objective scores derivable from a screenshot.

**Does the site explain and attract?** Check whether visitors understand the product, choose the correct platform/edition and reach a successful first use. A compelling hero is not enough if it gives the wrong product expectation.

## Keep concept comparison fair

Use the same card names, content, layout problem and task across directions. Show real UI at realistic scale, not only a cropped hero. Alternate presentation order to reduce first-option and novelty effects. Test an opaque fallback as well as the most attractive material state. Ask participants what they expect a control to do before telling them.

A small formative round with several people from the intended audience can expose confusion; it cannot establish a statistically representative conversion lift. Include people new to Summon and people comfortable with keyboard-oriented tools. A second session after repeated use is particularly valuable for the spatial-memory hypothesis.

Attractiveness and ease are separate observations. NN/g's discussion of the aesthetic-usability effect describes people overlooking interaction problems while praising an interface's appearance. Record the action, hesitation and error before asking for a visual preference. A participant can reasonably like a direction that still needs a usability correction. [Aesthetic-usability research synthesis](https://www.nngroup.com/articles/aesthetic-usability-effect/) (published February 3, 2024; reviewed September 1, 2026).

## Questions the research leaves worth testing

| Hypothesis | Test that could disprove it | Design consequence |
| --- | --- | --- |
| Stable placement helps repeated retrieval | People still search every time, repeatedly lose targets, or find the same items faster through a list | Improve names, grouping and Master List access; avoid making spatial retrieval mandatory. |
| A broad audience understands the first demonstration | Visitors describe a dashboard, notes app or AI chat without identifying invocation above current work | Change the scene and copy before polishing the hero. |
| Composition is a useful differentiator | Participants can copy a sample but cannot explain what changes when a referenced source is edited | Teach one concrete source/result relationship and inspect the editor's language. |
| A vivid brand can coexist with calm use | Users confuse decorative color with running/focus/error state or struggle on a dense board | Reduce the number of concurrent visual signals while retaining the chosen personality. |
| Rich material improves the sense of context | Users find the desktop distracting, content unreadable, or opaque treatment equally convincing | Prefer the opaque treatment for that role; reserve material for another layer. |
| Newcomers can grow into expert behavior | First use succeeds but people cannot rediscover editing, search, or a shortcut later | Improve contextual hints and re-entry paths rather than lengthening the initial tour. |

These are proposed questions, not assertions about user behavior. The [adjacent-tool study](company-studies/04-spatial-and-adjacent-tools.md) helps avoid testing a false premise that only Summon can summon visual controls.

## Use the right prototype for the question

| Stage | Build enough to learn | What this evidence can establish |
| --- | --- | --- |
| Visual direction | Comparable A, B and D boards; same real content; light and dark expression | Character, hierarchy, readability at shown scale, and perceived product category. |
| Task prototype | A short connected sequence with creation, find, inspect, copy, edit and recovery | Whether labels, routes and state transitions are understood. |
| Desktop interaction slice | The smallest real overlay path that performs one action in an actual foreground app | Focus restoration, IME behavior, dismissal, embedded-input boundaries and latency. |
| Repeated-use trial | The same people use their own modest board over several working days | Learnability, forgotten shortcuts, layout stability, maintenance burden and repeated-motion fatigue. |
| Marketing page | Desktop/narrow layouts, a readable real demonstration, and working release-appropriate CTA | Comprehension, audience relevance, correct edition choice and installation expectations. |

A static visual study cannot answer whether dismissal restores focus. A clickable simulation cannot establish reliable clipboard/PTY behavior. A technical benchmark cannot establish whether someone understands `@` composition. Match evidence to the decision before choosing how much to build.

## A compact formative study

A practical starting proposal is six to eight participants across two or three plausible work patterns, followed by a smaller repeat-use return session. This is a manageable exploratory sample, not a rule that guarantees coverage or statistical confidence. Include a person who relies on keyboard navigation and seek relevant assistive-technology participation; simulated impairment is not equivalent to lived use.

Start by asking about a recent recurring task and the material they repeatedly retrieve. Have participants explain the homepage in their own words, choose an example that resembles their work, and complete a task without a guided tour. Use outcome prompts such as “Put your review instructions into this draft” instead of teaching the control through “Click the Review Prompt card.” Ask what they expect before activation, then observe the result. When comparison requires the same content, counterbalance the presentation order and avoid reusing a memorized answer as evidence that the second design is clearer.

In the return session, ask participants to find one familiar item, find a forgotten one, change a reusable source, and recover a deliberately filtered-empty view. Ask what they removed or stopped using. A board that looks beautiful on day one but becomes a maintenance chore is a design problem, even if every individual control works.

### Record useful evidence

For each task, record independent completion, requests for help, wrong activations, recovery, and the participant's stated expectation. Record timing only with a defined start/end, environment and comparable task; use medians and the spread rather than presenting a single fast trial. A slow correct action and a fast wrong action need different fixes. Keep aesthetic preference, trust, perceived effort and actual task outcome as separate fields.

One finding should contain: **task → observed behavior → consequence → likely design cause → proposed change → next check**. Example: “While searching the new Profile, the participant believes its board is empty because the old query remains visible; they start recreating a card. Make the scope change and filter state clearer.” In current Windows `main`, the Profile-switch query reset is already implemented; this example describes a research method, not an open implementation defect. [Current source change](https://github.com/Macrofold/Summon/commit/888e3605d42ab5f077a5879e9cca44bc26794c09).

## Core app scenarios

| Scenario | What to observe | Evidence needed before implementation sign-off |
| --- | --- | --- |
| Summon, use a familiar Snippet, return | Time to correct action, unintended extra steps, focus restoration | Real foreground app and actual desktop build; a prototype cannot prove OS focus. |
| Find an unfamiliar card | Success using labels, Master List or search | No reliance on knowing the author's intended icon meaning. |
| Move/resize without invoking | Accidental action, discoverability, precision burden | Pointer and non-drag routes appropriate to platform and requirements. |
| Edit a composed prompt | Understanding of source versus resolved output, dependent impact | Real reference cases and error/recovery states. |
| Use an embedded Terminal/Browser | Correct input routing, Escape behavior, active-state clarity | Real runtime and relevant distribution edition. |
| Switch Profile on a different display | Context recognition, preserved arrangement, recoverability | Multi-display/DPI hardware coverage where relevant. |
| Change theme and text scale | Consistent meaning, clipping, legibility and saved/modified state | Built-in/custom appearance cases and OS accessibility preferences. |
| Encounter offline/failed-save/conflict state | Correct interpretation and a safe next action | Representative real failures or controlled fixtures. |
| Inspect a dense board | Scanability, visual competition and perceived effort | Dense real content, including long titles and descriptions. |
| Invoke repeatedly during work | Fatigue, unnecessary motion, lost attention | Repeated use, not only a one-minute aesthetic review. |

The repository's under-150-ms summon-to-interactive and other performance targets remain the relevant app constraints. They were not remeasured for this research. Prototype responsiveness is not evidence that a native or Electron implementation meets them. [Current budgets](../../../docs/features/platform/accessibility-and-performance.md).

### A reusable content set for design review

Use a small believable board before a stress fixture: one reusable review prompt, two referenced source cards, a Browser, a Terminal, and a clearly named Profile. Keep a second Profile with a similarly named item so scope is tested. Then include specific stress content:

- A title such as “Production incident — Europe — recovery checklist” and two near-duplicate labels that need disambiguation.
- A very short Snippet, a long resolved output, an empty draft, and a reference whose source is missing.
- Paths and commands with punctuation; mixed-script names; a right-to-left phrase; and emoji/symbol labels.
- A running Terminal, a Browser loading failure, an unsaved edit and a local-only item. Each needs a distinct cue.
- A white spreadsheet, dark editor and busy image behind the overlay; default and enlarged Reading Text Scale; opaque and high-contrast treatments.

Use these examples for comparison, not to change existing card layout rules. At product-validation time, add the repository's large-workspace fixture: 3,000 cards with 150 dedicated canvas cards. A useful visual specimen at ordinary scale and a performance stress fixture answer different questions.

## Website scenarios

Show the homepage briefly, then ask what Summon does, when someone would use it, and what happens after selecting a card. Check whether people mistake it for a notes app, a normal dashboard, a chat assistant, or a command launcher. Use those answers to improve the demonstration and copy.

Ask a visitor to choose the correct download for their platform and needs. Edition limitations, release availability, supported systems and any account requirement should be understandable before installation. Test a narrow viewport, keyboard-only navigation, zoom, reduced motion and a slow connection.

For future implementation, use the current Core Web Vitals good thresholds as initial website targets: LCP at or below 2.5 seconds, INP at or below 200 milliseconds and CLS at or below 0.1, evaluated at the 75th percentile of real visits. Lab checks help during development, but are not equivalent to field evidence. These are website measures, not replacements for Summon's desktop latency target. [Official Web Vitals guidance](https://web.dev/articles/vitals).

## Accessibility checks to include

The website should target WCAG 2.2 AA. In addition to text and non-text contrast, inspect visible focus, focus not hidden by authored overlays, target-size/spacing provisions, keyboard access, meaningful names, and alternatives to dragging. Hover/focus descriptions should be dismissible, hoverable and persistent when the relevant criterion applies. Preserve native OS conventions and the repository's existing desktop contract. [Focus](https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html) · [Hover/focus](https://www.w3.org/WAI/WCAG22/Understanding/content-on-hover-or-focus.html) · [Dragging](https://www.w3.org/WAI/WCAG22/Understanding/dragging-movements.html).

Static contrast calculations and automated checks cover only part of accessibility. A visual concept does not establish keyboard, assistive-technology or operating-system behavior. Record those limits honestly.

For the spatial surface, verify a coherent nonvisual path through the Master List, named card actions, context changes and editor return. Keyboard focus and visual selection must remain distinguishable. Reordering or moving should have an understandable alternative to precision dragging; the alternative should express the user's outcome, such as placing or aligning a card, rather than requiring a pointer gesture in disguise. Web reflow and zoom should be tested separately from the native canvas's obligation to preserve saved positions. See [interaction research](10-spatial-workbench-and-interaction.md) and the [canonical accessibility contract](../../../docs/features/platform/accessibility-and-performance.md).

## A decision rubric without false precision

Discuss each finalist against six criteria: immediate comprehension, repeated-use efficiency, legibility/accessibility, distinctive identity, fit across existing themes/platforms, and practical rendering cost. Use evidence and notes rather than fabricated numerical scores. If two directions both work, Mike's aesthetic preference and intended audience can decide between them.

The recommended comparison is **Quiet Studio**, **Editorial Workbench**, and **Playful Modular**: three meaningfully different answers to how the brand should feel. Use **Precision Instrument** to test information density, **Natural Focus** for warmth/comfort, and **Luminous Field** for expressive material and campaign atmosphere. Any can become the chosen direction if the evidence and Mike's preference support it. Calmness, accessibility and speed are requirements for all candidates, so they should not automatically award the decision to the most neutral palette.

Use pass/needs-work judgments for task and accessibility failures, and descriptive language for taste: precise, welcoming, expressive, quiet, crafted, familiar. If someone calls a design “premium,” ask which visible details produced that impression. Avoid a weighted numerical league table unless the team has a meaningful reason for each weight; a precise-looking total can disguise subjective assumptions.

## Adoption boundary

The research and visual studies are complete deliverables. Final brand selection, detailed component design, production app changes and marketing-site implementation are subsequent work. Track the selected direction and any accepted change in the existing [appearance tracker](../../../docs/maintainers/appearance-and-themes.md) and [design-decision register](../../../docs/maintainers/needs-design.md), then promote actual contracts to their canonical owners.

Do not turn every idea in this archive into a backlog item. Preserve only the next actionable design decisions and any concrete issue discovered while implementing them. Existing release, cloud-provisioning and physical-hardware gates remain with their current owners.

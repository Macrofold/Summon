# A practical design-system blueprint

This is the research recommendation for what Summon's eventual design system should contain. It is **not a replacement implementation plan, a final token set, or approval to alter existing themes**. Its purpose is to make the next design phase small, coherent and grounded in the repository.

## Start with the existing system

Summon already has semantic theme resolution, shared surface rendering, appearance preferences, a Theme Studio, and a cross-platform theme vocabulary. The account portal also has its own neutral tokens. The next step should consolidate the intended meaning of those pieces and improve their coverage, rather than create another parallel abstraction.

| Existing owner | What it already owns | Research implication |
| --- | --- | --- |
| [`AppTheme.swift`](../../../Summon/Models/AppTheme.swift) | Theme palettes, type/geometry/material traits and `ResolvedTheme` | Keep theme meaning here; do not distribute default hex values through individual views. |
| [`AdaptiveSurface.swift`](../../../Summon/Views/AdaptiveSurface.swift) | Shared rendering and appearance adaptation | Define surface roles before adding new effects or per-component rendering exceptions. |
| [`ThemeStudioView.swift`](../../../Summon/Views/ThemeStudioView.swift) | Appearance customization and saved themes | Evaluate changes in real populated previews; preserve user's custom appearance choices. |
| [`windows/src/shared/themes.ts`](../../../windows/src/shared/themes.ts) and [ThemeProvider](../../../windows/src/renderer/theme/ThemeProvider.tsx) | Windows theme definitions and resolution | Align semantic behavior while using platform-appropriate rendering. |
| [`web/src/styles/tokens.css`](../../../web/src/styles/tokens.css) | Neutral account-portal palette and typography roles | Share brand intent with marketing without forcing dense account screens into hero-page styling. |
| [Appearance spec](../../../docs/features/appearance/themes-and-theme-studio.md) | Canonical appearance behavior | Promote an adopted decision here once; keep this research as evidence, not a second live contract. |

## 1. Separate foundations, meaning and component rules

Three levels are sufficient:

**Foundations** are the available type families, numeric spacing scale, radius range, palette values and motion curves. They describe ingredients, not their application.

**Semantic roles** describe meaning: primary text, secondary text, panel, input, active focus, warning, or elevated editor. Themes resolve a role differently while preserving its purpose.

**Component rules** explain how a Card, Master List row, picker, editor or dialog combines those roles and behaves in each relevant state. A component should not invent a new accent or shadow to solve a local screenshot problem.

This is a design vocabulary, not a requirement for three new code packages. Reuse existing ownership and introduce an abstraction only when it represents shared meaning or a real second use.

### Map to existing roles first

`ResolvedTheme` already exposes `panelSurface`, `panelHeader`, `inputBackground`, `subtleFill`, `border`, `strongBorder`, `textPrimary`, `textSecondary`, `textTertiary`, `accent`, `accentText`, `glassTint`, `gridDot` and optional `glow`. Those are stronger starting points than a new palette named after a preferred mockup. The account portal's `--bg-*`, `--text-*`, `--action-*`, `--danger`, `--success` and `--focus-ring` variables provide an analogous web foundation. [Source](../../../Summon/Models/AppTheme.swift) · [Web tokens](../../../web/src/styles/tokens.css).

Additional semantic roles, if needed, should be justified by a real missing state. Do not add a generic design-token catalog simply because a large company's system has one.

### Make a semantic decision sheet before a token export

| Meaning | Existing starting point | Decision the design kit must show |
| --- | --- | --- |
| Main reading plane | `panelSurface`, `textPrimary` | Readable foreground/background pair in each mode and material; no reliance on a favorable wallpaper. |
| Supporting explanation | `textSecondary`, `textTertiary` | Which text is optional metadata; essential instructions remain readable rather than being dimmed into decoration. |
| Structural boundary | `border`, `strongBorder` | Which boundaries identify a hit area or an overlapping surface, and which are merely decorative. |
| Keyboard location | Theme `accent` and existing focused-control treatment | A consistent visible ring that remains distinct from selection and survives Increase Contrast. |
| Chosen item | Existing selection treatment using resolved roles | Persistent selection after hover leaves; visible focus when selection and keyboard location differ. |
| User categorization | Existing card color choices | User-assigned color remains separate from success, failure, execution and network scope. |
| Running / unavailable / failed | Existing component status owners | Labeled component state; add a new shared semantic role only when repeated meaning warrants it. |
| Site identity | Existing neutral web tokens plus proposed brand treatment | A stable public voice whose accent never silently overrides an individual's app theme. |

For each adopted role, record its purpose, owner, affected components, light/dark resolution, accessibility behavior, and a real example. An implementation token name without these decisions is only a variable. A marketing palette, a syntax-highlighting palette, and a control-state palette should not become interchangeable because all contain a blue.

## 2. Define a small typography system

Use roles for page/section headings, card titles, body/editor text, metadata, controls, shortcuts and code. Each role should specify size range, weight, line height, truncation/wrapping behavior, and how it responds to Reading Text Scale. Choose the final font family after evaluating real content; do not lock typography from a brand specimen alone.

The existing sync blueprint uses compact functional text and 15–20-point headings. Those are existing design choices, not universal readability thresholds. A marketing page can begin with a larger body size and expressive headline scale, but should retain hierarchy at narrow widths and high zoom. Native points and CSS pixels are different contexts; test their rendered result instead of converting by name alone. [Current UI blueprint](../../../docs/projects/personal-cloud-sync-ui-design.md).

Use monospace for commands, paths, code and aligned numeric information where it helps. Do not use an entire monospace UI merely to attract developers. Use editorial or humanist type to add personality where it does not compromise scanability. Prototype with properly licensed fonts or system fallbacks; final font selection and any purchase remain separate decisions.

The type specimen should pair the actual hero promise with a dense Master List, `@` picker, multiline error, command/path, and mixed-script title. Evaluate apparent size, x-height, ambiguous glyphs, punctuation, weight, line breaks and fallback behavior together. A font that looks strong at display size can still be unsuitable for small controls. The [font audition and optical examples](09-design-foundations.md) provide the evaluation method; choose numeric sizes only after comparing their rendered roles.

## 3. Specify spacing by relationship

Define a small spacing scale, then document which relationships use it: icon to label, label to description, related controls, section breaks, container edges. A list row and a paragraph should not be forced to share one vertical gap. Notion's spacing research and the density work in Linear and Things are useful references. [Productivity study](company-studies/02-productivity-and-desktop-craft.md).

Keep three density contexts explicit:

- **Quick-use canvas:** recognizable objects with sufficient hit area and intentional spatial grouping.
- **Editing and lists:** compact, aligned information with clear selection and text hierarchy.
- **Marketing and onboarding:** larger explanatory compositions and a slower reading rhythm.

The existing 16-point Shift-to-grid behavior is a canvas interaction contract; it should not automatically become the universal spacing token for every control. Likewise, do not change a user's freeform layout to satisfy a new internal design grid.

## 4. Give components a shared anatomy, not identical interiors

The common card shell should make identity, type, state, primary action and secondary controls recognizable. A Snippet, Terminal and Browser legitimately need different interiors. Future timers or checklists can share the shell without being squeezed into a text-card layout.

Current dedicated Snippets are compact header-only surfaces; the editor carries their longer content. Preserve that distinction in the component sheet. “Shared anatomy” means shared cues and predictable actions, not a mandatory title/body/footer card template. A timer, a command, a reference image and a checklist will have different information priorities if those proposed types are later designed. [Current and proposed interaction families](10-spatial-workbench-and-interaction.md).

| Component family | Rules worth documenting | Stress case |
| --- | --- | --- |
| Card shell | Title/type position, label image/icon treatment, focus, action access, drag/resize behavior | Long title, tiny card, selected card over a busy desktop |
| Snippet / composed text | Reference pill, edit/preview distinction, copy action and error explanation | Deep composition, missing reference, long resolved output |
| Terminal / Browser | Content boundary, active status, local scope and external action | Embedded input focus, unavailable capability, loading/failure |
| Master List | Row hierarchy, search, selection, visibility toggle and keyboard route | Thousands of entries, narrow panel, long descriptions |
| Editor / inspector | Current object, save state, primary action, related information | Large text, IME composition, unsaved edit, references |
| Picker / menu / popover | Query versus hover versus selection, placement and Escape | Edge of display, nested picker, screen reader |
| Dialog | Task, consequences, one clear next action, cancel and recovery | Destructive action, modal inside a floating panel |
| Theme Studio | Preview, selected/saved/modified state, reset and recoverability | Custom low-contrast color, light/dark switching, OS override |
| Account / sync / history | Scope, current status, timestamps, conflict and restore | Offline, local-only, entitlement uncertainty, failed request |
| Marketing navigation / sections | Reading hierarchy, real demo, platform CTA and accessibility | Phone-width screen, no motion, slow connection |

Document states that actually apply. A static label does not need an invented loading state; a live tool does. A polished component library is useful only if its examples resemble the product's real content.

### Specify simultaneous states

Most libraries show hover, focus and error separately. Summon's difficult cases combine them. An editor can be focused, modified and local-only while an embedded Terminal runs elsewhere. Document precedence and coexistence:

| Combination | Required design outcome |
| --- | --- |
| Hover + keyboard focus elsewhere | Pointer feedback does not move or hide the keyboard location. |
| Selected + focused | Both meanings remain visible without doubling the component's visual weight. |
| Running + focused | Stable focus plus an independent process state; a single glow cannot carry both meanings. |
| Unsaved failure + active editing | Preserve the draft and insertion point; show recovery beside the work without replacing the editor. |
| Filtered-empty + populated Profile | Explain the query's result and offer a clear-filter route; do not imply the Profile has no cards. |
| Unavailable capability + selected object | The object remains inspectable where appropriate; explain the edition/platform limitation rather than suggesting an execution failure. |
| Custom color + High Contrast | Follow existing accessibility overrides while retaining identity through text, geometry and labels. |

The actual state transition belongs with its existing component owner. The design kit demonstrates the outcome and names where it is implemented; it does not create another state machine solely for documentation.

## 5. Keep state, color and material separate

A surface's material answers “What layer is this?” Its color may express a theme or the user's categorization. State answers “What is happening?” Avoid forcing all three through the same accent fill.

For example, a warm colored card might be the user's own category, while a stable outline identifies keyboard focus and a labeled badge identifies a running process. An error should remain legible without erasing the card's identity. A saved theme and a modified theme need explicit state, not merely a slightly different swatch.

Define text contrast against the actual composite background. Preset palette tests do not prove every custom color and translucent composition is accessible. Preserve the repository's validation and live accessibility behavior; establish additional checks only for the new combinations actually adopted. [Appearance owner](../../../docs/features/appearance/themes-and-theme-studio.md) · [Contrast guidance](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html).

## 6. Treat motion as a state-transition specification

For each transition, state its purpose, triggering action, interruption behavior, input readiness and reduced-motion alternative. A duration value alone is not a motion system.

| Transition | Purpose | Proposed design rule |
| --- | --- | --- |
| Summon / dismiss | Establish and release the temporary workspace | Preserve the existing brief transition and focus contract; input should not wait for spectacle. |
| Hover / focus | Locate the target | Immediate stable feedback; never imply activation. |
| Card / editor relationship | Explain continuity | Preserve object identity; do not add a costly morph unless it improves understanding. |
| Save / copy feedback | Confirm the actual result | Show only confirmed state; keep it small and near the action. |
| Theme preview | Demonstrate personal appearance | Keep layout stable while expression changes. |
| Marketing demonstration | Explain a workflow | User-controllable replay and a static equivalent; no hidden content when motion is disabled. |

These are proposed refinements within the [existing UI rules](../../../.agents/rules/ui-ux.md), not measured runtime behavior.

For the quick-copy path, the useful storyboard is **input accepted → action result → dismissal according to the existing contract → restored working context**. Keep perceived acknowledgment close to the target, but never delay input or claim copying succeeded before it did. For editing and live tools, continuity means preserving the working session; reuse of the same appearance does not imply the same dismissal rule. The [interaction chapter](10-spatial-workbench-and-interaction.md) separates these paths.

## 7. Write interface language as part of the system

Use concrete action names and distinguish scope. “Copy,” “Edit,” “Open in browser,” “Run,” “Retry,” “Keep local,” and “Restore” are useful when they accurately describe the action. Use Summon's existing terminology consistently; do not rename Profile/Workspace, Card, Snippet or Master List merely to suit a new visual direction.

State messages should distinguish saved locally from synced remotely, an empty collection from an empty search, and an unavailable capability from a failure. Present a recoverable next step where one exists. A successful-looking animation must never contradict the underlying state.

| Situation | Example wording to evaluate | Why it is clearer |
| --- | --- | --- |
| No search result | “No cards match ‘release’. Clear search” | Identifies the filter and a next action. |
| Local write failed | “Couldn't save this edit. Your changes are still here. Retry” | Separates failure from loss and keeps recovery explicit; use only if the draft is in fact retained. |
| Local success, sync pending | “Saved on this device · Waiting to sync” | Distinguishes durable local work from remote delivery. |
| Source missing | “Review Rules is unavailable. Choose another reference” | Names the affected object and repair action. |
| Future external AI transform | “Send selected text to [provider]” | Names the destination and scope before processing; this is proposed future wording. |

These are content-design examples, not replacements for accepted strings. Test them with actual failure behavior and localization before adopting them. Keep error details available without asking every user to read a technical diagnosis.

For marketing, explain the product in ordinary language before introducing ideas such as composability or a widget environment. The phrase “spatial operating system” may describe ambition internally; it is a poor substitute for showing what a customer can do today. [Marketing strategy](06-marketing-site-strategy.md).

## 8. Build the smallest useful design kit after choosing a direction

The next design package should contain:

1. A single page of brand intent: audience, product promise, visual character and examples of appropriate expression.
2. A role-based token sheet mapped to existing Mac, Windows and web owners, with light/dark and accessibility behavior.
3. A compact component/state sheet for the families above, using real titles, descriptions, references and error content.
4. Worked screens for the quick-use board, dense board, editor, Master List, Theme Studio and account/recovery flows.
5. A marketing homepage at desktop and narrow widths, with a storyboard for a real summon/use/return demonstration.
6. Evidence from the [validation tasks](07-validation-and-adoption.md), plus the remaining subjective or hardware checks.

Do not create an exhaustive component inventory before those screens show which rules are genuinely shared. Adopt accepted changes into existing feature owners and trackers. Preserve this archive as the rationale and reference set.

## 9. Maintain the system through complete examples

An adopted component should carry one understandable contract: purpose and anatomy; input/focus behavior; states and recovery; content rules; theme/platform adaptations; and the evidence that it works. A sparse happy-path screenshot is not a sufficient component definition. Include a small set of adverse examples with long labels, empty results, large text and simultaneous states.

Keep a clear division between **invariants** (what activation means, saved placement, input ownership, truthful state), **theme expression** (palette, material, title character), and **surface adaptation** (native app, account pages, marketing). Review proposed changes against that division. A new website illustration does not require a desktop token; a repeated inaccessible focus treatment does require a shared correction.

When a decision is adopted, update the existing semantic owner and representative specimens together. Keep exceptions explicit and narrow. The goal is a small system that makes future decisions easier, with enough consistency for many card types and enough freedom for a personal workspace.

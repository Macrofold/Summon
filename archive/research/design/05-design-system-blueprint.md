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

## 2. Define a small typography system

Use roles for page/section headings, card titles, body/editor text, metadata, controls, shortcuts and code. Each role should specify size range, weight, line height, truncation/wrapping behavior, and how it responds to Reading Text Scale. Choose the final font family after evaluating real content; do not lock typography from a brand specimen alone.

The existing sync blueprint uses compact functional text and 15–20-point headings. Those are existing design choices, not universal readability thresholds. A marketing page can begin with a larger body size and expressive headline scale, but should retain hierarchy at narrow widths and high zoom. Native points and CSS pixels are different contexts; test their rendered result instead of converting by name alone. [Current UI blueprint](../../../docs/projects/personal-cloud-sync-ui-design.md).

Use monospace for commands, paths, code and aligned numeric information where it helps. Do not use an entire monospace UI merely to attract developers. Use editorial or humanist type to add personality where it does not compromise scanability. Prototype with properly licensed fonts or system fallbacks; final font selection and any purchase remain separate decisions.

## 3. Specify spacing by relationship

Define a small spacing scale, then document which relationships use it: icon to label, label to description, related controls, section breaks, container edges. A list row and a paragraph should not be forced to share one vertical gap. Notion's spacing research and the density work in Linear and Things are useful references. [Productivity study](company-studies/02-productivity-and-desktop-craft.md).

Keep three density contexts explicit:

- **Quick-use canvas:** recognizable objects with sufficient hit area and intentional spatial grouping.
- **Editing and lists:** compact, aligned information with clear selection and text hierarchy.
- **Marketing and onboarding:** larger explanatory compositions and a slower reading rhythm.

The existing 16-point Shift-to-grid behavior is a canvas interaction contract; it should not automatically become the universal spacing token for every control. Likewise, do not change a user's freeform layout to satisfy a new internal design grid.

## 4. Give components a shared anatomy, not identical interiors

The common card shell should make identity, type, state, primary action and secondary controls recognizable. A Snippet, Terminal and Browser legitimately need different interiors. Future timers or checklists can share the shell without being squeezed into a text-card layout.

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

## 7. Write interface language as part of the system

Use concrete action names and distinguish scope. “Copy,” “Edit,” “Open in browser,” “Run,” “Retry,” “Keep local,” and “Restore” are useful when they accurately describe the action. Use Summon's existing terminology consistently; do not rename Profile/Workspace, Card, Snippet or Master List merely to suit a new visual direction.

State messages should distinguish saved locally from synced remotely, an empty collection from an empty search, and an unavailable capability from a failure. Present a recoverable next step where one exists. A successful-looking animation must never contradict the underlying state.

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

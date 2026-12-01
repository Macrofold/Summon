# Validation and adoption

This describes how to choose and develop the eventual visual language. It does not report tests of a new application, select a final direction, or add an implementation requirement to the current task.

## Separate three questions

**Does it work?** Check task completion, errors, input/focus behavior, legibility, accessibility and speed. A direction that fails a core workflow needs correction before aesthetic comparison.

**Does it feel right for Summon?** Compare personality, distinctiveness, trust, flexibility and repeat-use comfort. These are informed judgments, not objective scores derivable from a screenshot.

**Does the site explain and attract?** Check whether visitors understand the product, choose the correct platform/edition and reach a successful first use. A compelling hero is not enough if it gives the wrong product expectation.

## Keep concept comparison fair

Use the same card names, content, layout problem and task across directions. Show real UI at realistic scale, not only a cropped hero. Alternate presentation order to reduce first-option and novelty effects. Test an opaque fallback as well as the most attractive material state. Ask participants what they expect a control to do before telling them.

A small formative round with several people from the intended audience can expose confusion; it cannot establish a statistically representative conversion lift. Include people new to Summon and people comfortable with keyboard-oriented tools. A second session after repeated use is particularly valuable for the spatial-memory hypothesis.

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

## Website scenarios

Show the homepage briefly, then ask what Summon does, when someone would use it, and what happens after selecting a card. Check whether people mistake it for a notes app, a normal dashboard, a chat assistant, or a command launcher. Use those answers to improve the demonstration and copy.

Ask a visitor to choose the correct download for their platform and needs. Edition limitations, release availability, supported systems and any account requirement should be understandable before installation. Test a narrow viewport, keyboard-only navigation, zoom, reduced motion and a slow connection.

For future implementation, use the current Core Web Vitals good thresholds as initial website targets: LCP at or below 2.5 seconds, INP at or below 200 milliseconds and CLS at or below 0.1, evaluated at the 75th percentile of real visits. Lab checks help during development, but are not equivalent to field evidence. These are website measures, not replacements for Summon's desktop latency target. [Official Web Vitals guidance](https://web.dev/articles/vitals).

## Accessibility checks to include

The website should target WCAG 2.2 AA. In addition to text and non-text contrast, inspect visible focus, focus not hidden by authored overlays, target-size/spacing provisions, keyboard access, meaningful names, and alternatives to dragging. Hover/focus descriptions should be dismissible, hoverable and persistent when the relevant criterion applies. Preserve native OS conventions and the repository's existing desktop contract. [Focus](https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html) · [Hover/focus](https://www.w3.org/WAI/WCAG22/Understanding/content-on-hover-or-focus.html) · [Dragging](https://www.w3.org/WAI/WCAG22/Understanding/dragging-movements.html).

Static contrast calculations and automated checks cover only part of accessibility. A visual concept does not establish keyboard, assistive-technology or operating-system behavior. Record those limits honestly.

## A decision rubric without false precision

Discuss each finalist against six criteria: immediate comprehension, repeated-use efficiency, legibility/accessibility, distinctive identity, fit across existing themes/platforms, and practical rendering cost. Use evidence and notes rather than fabricated numerical scores. If two directions both work, Mike's aesthetic preference and intended audience can decide between them.

The recommended first comparison is **Quiet Studio** against **Editorial Workbench**, with **Precision Instrument** included if the launch audience is strongly technical. The other directions are useful alternatives and stress tests of how expressive the brand should be. This recommendation is a design judgment; it does not lock the brand.

## Adoption boundary

The research and visual studies are complete deliverables. Final brand selection, detailed component design, production app changes and marketing-site implementation are subsequent work. Track the selected direction and any accepted change in the existing [appearance tracker](../../../docs/maintainers/appearance-and-themes.md) and [design-decision register](../../../docs/maintainers/needs-design.md), then promote actual contracts to their canonical owners.

Do not turn every idea in this archive into a backlog item. Preserve only the next actionable design decisions and any concrete issue discovered while implementing them. Existing release, cloud-provisioning and physical-hardware gates remain with their current owners.

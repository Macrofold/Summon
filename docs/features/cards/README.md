# Card-Type Feature Specifications

This folder defines the complete desired behavior, inputs, outputs, controls, and edge cases for every **Card Type** supported by Summon across macOS and Windows.

## Documents in This Folder

| Document | Card Type | Tier | Responsibility |
| --- | --- | --- | --- |
| [Snippet Cards & Composition](./snippet-cards-and-composition.md) | `snippet` | Basic *(variables & cross-type `@` in Pro)* | Composable multiline text cards, `@` live references, inline atomic reference chips, 3-tier field-priority search, `@@` escape, recursive resolution, backlinks, deletion guard, authenticated clipboard fragments, Auto-Paste, and live Token/Word/Char counters. |
| [Terminal Cards](./terminal-cards.md) | `terminal` | Basic *(Direct/Windows; `@` output in Pro)* | Embedded interactive PTY terminals (in both Card Editor and live canvas card), always-`cd` + idle-only command execution, OS-level running process detection, ANSI syntax highlighting, exact column/row wrapping, Windows per-card shell selection, parameterized commands, and composable recent output. |
| [Browser Cards](./browser-cards.md) | `browser` | Basic | Expandable persistent-cookie web browser cards, minimized/running/closed lifecycle, remembered expanded window frames, Open in System Browser (`↗`), navigation toolbar, Find, Zoom, Mobile viewport, Screenshot, History, Home URL controls, and parameterized URLs. |
| [Checklist Cards](./checklist-cards.md) | `checklist` | Basic *(standalone)* / Pro *(conditional `@` clauses)* | Interactive on-canvas resettable checklists and live conditional `@` prompt/template builders where checking or unchecking boxes dynamically rebuilds parent cards. |
| [Scratchpad & Reference Cards](./scratchpad-and-reference-cards.md) | `scratchpad`, `reference` | Basic *(`Palette` & `@` ref in Pro)* | Live inline on-canvas editable Scratchpad cards (`scratchpad`) plus glanceable Reference/Cheat Sheet cards (`reference`) supporting formatted Markdown & tables, 1-click Color Swatch Palettes, and zoomable Reference Images. |
| [Action & Macro Cards](./action-and-macro-cards.md) | `action`, `macro` | Pro | Zero-hardware software Stream Deck: parameterized URL/deep-link launchers, macOS Apple Shortcuts & Windows launchers (`action`), and `@`-chained multi-step Macro Stacks (`macro`) with unified variable prompting and live step progress. |
| [Timer Cards](./timer-cards.md) | `timer` | Pro | Focus Timer, Pomodoro, and Stopwatch cards with live canvas controls, background monotonic accuracy, non-intrusive completion banners, composable elapsed/status output, and Tear-Off Pinning support. |
| [File Drop Shelf Cards](./file-drop-shelf-cards.md) | `shelf` | Pro | Persistent drag-in/drag-out spatial file & asset staging (Managed Vault copies + live local file references) plus AI Context Pack mode composing checked text/code files with live token estimates. |
| [AI Transform Cards](./ai-transform-cards.md) | `ai_transform` | Pro | Zero-tab-switch, strictly user-initiated AI transforms running via On-Device Apple Foundation Models (macOS 26+), local Ollama/LM Studio, or BYOK cloud API keys (OS credential store only), with streaming Result Popover and chainable `@` outputs. |

## Related Documents

- [Master Feature Index](../README.md)
- [Generalized Composition Engine](../composition/README.md)
- [Card Creation & Type System](../workspace/card-creation-and-type-system.md)
- [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md)
- [Tear-Off Pinning & Hold-to-Peek](../workspace/tear-off-pinning-and-hold-to-peek.md)
- [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md)
- [Windows Platform Parity](../platform/windows-platform-parity.md)

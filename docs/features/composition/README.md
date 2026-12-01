# Composition Engine Feature Specifications

This folder defines Summon's **generalized composition layer**—the shared rules that allow **every card type** to consume dynamic variables and live system tokens, emit structured text outputs into `@` reference graphs, and display accurate live prompt size and token metrics across macOS and Windows.

> **Core Product Principle:** Summon is a single composable operating surface, not a pile of disconnected mini-apps. Every capability added to Summon plugs into the same `@` reference graph and the same `{{variable}}` resolution pass.

## Documents in This Folder

| Document | Responsibility |
| --- | --- |
| [Dynamic Variables & Live System Tokens](./dynamic-variables-and-tokens.md) | Complete generalized syntax, resolution order, graph-wide deduplication, inline Fill-In Popover UX, recent-value recall, escaping rules, and cross-card usage across Snippets, Terminal commands, Browser URLs, Action launchers, and AI Transform prompts. |
| [Composable Card Outputs & Token Metrics](./composable-outputs-and-token-metrics.md) | Generalized `@`-target output contract for every composable card type (Snippets, Checklists, Scratchpads, Reference cards, Terminal recent output, File Drop Shelf AI Context Packs, Focus Timers, and AI Transform results) plus live resolved Token, Word, and Character counters. |

## Related Documents

- [Master Feature Index](../README.md)
- [Card Creation & Type System](../workspace/card-creation-and-type-system.md)
- [Snippet Cards & Composition](../cards/snippet-cards-and-composition.md)
- [Terminal Cards](../cards/terminal-cards.md)
- [Browser Cards](../cards/browser-cards.md)
- [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md)
- [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md)

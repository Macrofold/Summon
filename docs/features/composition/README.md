# Composition Engine Feature Specifications

This folder defines Summon's **generalized composition layer**—the shared rules that allow **every card type** to accept inline merge-tag inputs (`{{...}}`), switch between saved **Presets** and **Last Used** values, emit structured text outputs into `@` reference graphs, and display accurate live prompt size and token metrics across macOS and Windows.

> **Core Product Principle:** Summon is a single composable operating surface, not a pile of disconnected mini-apps. Every capability added to Summon plugs into the same `@` reference graph and the same inline `{{placeholder}}` input system.

## Documents in This Folder

| Document | Responsibility |
| --- | --- |
| [Dynamic Variables & Live System Tokens](./dynamic-variables-and-tokens.md) | Generalized `{{...}}` placeholder syntax, **Inline Merge-Tag Filler** UX (tag-like controls embedded directly inside the rendered text—never a detached form above a preview), **Named Presets (Saved Versions)**, **Remember Last Used** recall, graph-wide deduplication, escaping rules, and cross-card usage across Snippets, AI Tasks, Terminal commands, Browser URLs, Launchers, and Macros. |
| [Composable Card Outputs & Token Metrics](./composable-outputs-and-token-metrics.md) | Generalized `@`-target output contract for composable card types (`Snippet`, `Checklist`, `Scratchpad`, `Reference` Color Palettes, `Terminal` recent output, `Focus Timer`, `Browser` URL, and `AI Task` results) plus live resolved Token, Word, and Character counters. |

## Related Documents

- [Master Feature Index](../README.md)
- [AI Models, AI Task & AI Quick Chat Suite](../ai/README.md)
- [Card Creation & Type System](../workspace/card-creation-and-type-system.md)
- [Snippet Cards & Composition](../cards/snippet-cards-and-composition.md)
- [Launcher & Macro Cards](../cards/launcher-and-macro-cards.md)
- [Community Workflow Research](../../research/desktop-agent-and-hud-workflows.md)
- [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md)

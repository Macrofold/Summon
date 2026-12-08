# AI & Agent Feature Specifications

This folder defines Summon's **unified AI and coding/desktop agent system** across macOS and Windows—allowing users to connect **subscription CLI agents** (such as Claude Code and Codex), **API keys**, **local models**, and **On-Device Apple Intelligence** once in Settings, and invoke them effortlessly through **AI Task** and **AI Quick Chat** cards (or inside **Macros**).

> **Core Privacy & Ownership Principle:** Summon never forces users through a proprietary middleman AI proxy or double-bills AI usage. Every request runs directly through the user's own logged-in local CLI agent subscription, local/on-device model, or OS-Keychain-stored API key—strictly when initiated by the user.

## Documents in This Folder

| Document | Card Type / Surface | Responsibility |
| --- | --- | --- |
| [AI Models & Agent Subscriptions Settings](./ai-models-and-agent-settings.md) | `Settings → AI & Agents` + Unified Picker | Central configuration for CLI Agent Subscriptions (Claude Code, Codex, Gemini CLI, custom CLI harnesses), BYOK API keys, Local Model servers (Ollama / LM Studio), and On-Device Apple Intelligence, plus the unified Model & Agent Picker used across all AI surfaces. |
| [AI Task Cards](./ai-task-cards.md) | `ai_task` | Repeatable 1-click or input-driven AI & Agent workflows—covering both background CLI agent tasks (with Project Folder, Base Branch, isolated Git Worktree, background spinner, desktop notifications, UI-fied output, expandable thinking/tool steps, follow-up chat, and worktree cleanup) and fast text/clipboard transforms using the Inline Merge-Tag Filler. |
| [AI Quick Chat Cards](./ai-quick-chat-cards.md) | `ai_chat` | Opens a floating conversation. macOS supports a native chat surface for eligible model routes and Direct-edition coding agents. Windows Quick Chat uses a configured CLI session. |

The proposed [model provider recipes](../integrations/catalog/README.md#ai-models-and-agent-accounts) use these existing AI card types and settings. Each recipe distinguishes API, hosted gateway, local model, signed-in website and subscription-agent access where relevant.

## Related Documents

- [Master Feature Index](../README.md)
- [Dynamic Placeholders, Inline Merge-Tag Filler & Presets](../composition/dynamic-variables-and-tokens.md)
- [Composable Card Outputs & Token Metrics](../composition/composable-outputs-and-token-metrics.md)
- [Launcher & Macro Cards](../cards/launcher-and-macro-cards.md)
- [Terminal Cards](../cards/terminal-cards.md)
- [Community Workflow Research](../../research/desktop-agent-and-hud-workflows.md)
- [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md)

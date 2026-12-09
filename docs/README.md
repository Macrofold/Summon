# Summon Documentation Index

Choose the owner for your question; these indexes are navigation, not required reading lists. Known owners can be opened directly. Current behavior, active projects, TODOs and decision history have distinct homes under the [documentation system](documentation-system.md).

## Directory Map

| Need | Start Here |
| --- | --- |
| **What Summon does (Product Specs)** | [Feature Specifications](features/README.md) — Authoritative, implementation-independent behavior across macOS (App Store & Direct) and Windows. |
| **Default Design System (Lumen)** | [Lumen Design System](features/appearance/lumen-design-system.md) — Canonical default visual language, Light/Dark tokens, typography, and component ownership across macOS, Windows, `getsummon.app`, and `account.getsummon.app`. |
| **MVP & Phased Rollout Plan** | [Product Roadmap & MVP Plan](roadmap/mvp.md) ([index](roadmap/README.md)) — Agreed 3-wave MVP build order, `Summon Free` (`1` workspace / `15` cards) + `$29` Pro + `$3.99/mo` or `$36/yr` Cloud Sync pricing, `type_payload_json` schema choice, and post-MVP deferrals. |
| **Active TODOs & Next Steps** | [Maintainer Work Index](maintainers/README.md) · [Cross-Cutting TODO](maintainers/TODO.md) — Live task tracking, blockers, verification gates and remaining work. |
| **Open Questions & Design Readiness** | [Needs Design & Open Decisions](maintainers/needs-design.md) — Rolled-up `OQ-*` / `SYNC-OQ-*` decisions and design dispositions. |
| **Active Technical Plans** | [Active Projects](projects/README.md) — Concrete engineering plans tied to the repository ([Cloud Hosting & Billing Launch](projects/cloud-hosting-and-billing-launch-plan.md), [Wave 1: Schema, Placeholders & Flow](projects/composable-foundation-and-wave1-design.md), [Wave 2: AI & Subscription Agents](projects/ai-agents-and-wave2-design.md), [Wave 3: Workbench, Zones & OSS](projects/workbench-cards-and-wave3-design.md), [Personal Cloud Sync & SQLite WAL](projects/personal-cloud-sync-design.md), [Windows Direct Parity](projects/windows-direct-parity-design.md)). |
| **Policies to Revisit Later** | [Revisitable Policies](maintainers/revisitable-policies.md) — Accepted bounded choices (`store.json` vs. SQLite, dual editions, blur optics, cookie scope, Neon scale-to-zero, Stripe Tax jurisdictions) with explicit review triggers. |
| **External Research & Standards** | [Research Index](research/README.md) — Auth, privacy, App Store guidelines, client stack, Cloudflare + Neon hosting, and Stripe Tax analyses. |
| **Completed Work & Decision History** | [Decision History (Changelog)](documentation-changelog.md) · [Completed Projects](projects/completed/README.md) · [Completed 2026 Records](maintainers/completed/2026/) |
| **Release, Vision & Repo Setup** | [App Store Submission](../APP_STORE_SUBMISSION.md) · [Product Vision & Roadmap](../PRODUCT_IDEAS.md) · [Repository Overview](../README.md) |
| **Agent Instructions & Guidelines** | [AGENTS.md](../AGENTS.md) · [Agent Guidance System](../.agents/README.md) · [Documentation System](documentation-system.md) · [Feature Doc Structure](feature-documentation.md) |

## Core Conventions

1. **One canonical owner per concept:** Feature behavior lives in `docs/features/`, technical execution plans in `docs/projects/`, live TODOs/blockers/acceptance in `docs/maintainers/`, and consequential decision history in `docs/changelog/`.
2. **Always track TODOs and next steps:** Record unfinished implementation, open human/signed verification gates and newly discovered defects in their owning `docs/maintainers/` tracker rather than leaving them in chat history.
3. **Truthful status:** Separate delivered agent-verified work from open human/account-gated checks (such as Apple Developer signing or multi-OS hardware verification).

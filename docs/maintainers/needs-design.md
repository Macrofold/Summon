# Future Work Needing Design & Open Decisions

This register tracks unresolved product decisions and design-readiness items across Summon's specifications. Focused trackers under [`docs/maintainers/`](README.md) own implementation and verification; this register keeps unresolved choices visible so agents resolve them with Mike before dependent engineering work starts.

## Dispositions

| Disposition | Meaning |
| --- | --- |
| **Decision required** | Product/owner choice needed before locking dependent design or implementation. |
| **Needs scoped design** | Wanted capability still needs a concrete UX or technical contract before coding. |
| **Open** | Recommended default exists in the spec; confirm or adjust before implementation. |

## Core Product & Windows Parity Specifications (`docs/features/`)

All product and UX decisions across the core v1.0–v1.5 specification suite (`platform/`, core `workspace/`, core `cards/`, `appearance/`, and `storage/`) are **resolved and incorporated directly into each canonical spec** (see [`docs/features/README.md`](../features/README.md#6-open-questions-status)).

Technical architecture and stack design for portable storage, `.summon.json` import/export, and Windows Direct Edition Phases W1–W3 is **complete** in [`docs/projects/portable-storage-and-json-io-design.md`](../projects/portable-storage-and-json-io-design.md) (`STO03`–`STO04`) and [`docs/projects/windows-direct-parity-design.md`](../projects/windows-direct-parity-design.md) (`WIN01`–`WIN03`, `THM04`). No product or technical design items remain open for these workstreams; implementation status and remaining verification are owned by [`storage-and-unification.md`](storage-and-unification.md) and [`windows-parity.md`](windows-parity.md).

## Personal Cloud Sync & Version History Open Questions (`SYNC-OQ-*`)

All product decisions (`SYNC-OQ-01`–`06`, `08`–`10`) and visual/component UI designs (`SYNC-OQ-07`) across [`docs/features/sync/`](../features/sync/README.md#6-decisions--open-design-items) and [`docs/features/distribution/`](../features/distribution/README.md#4-consolidated-decisions--open-questions) are **resolved and designed** in:
- [Cloud Hosting & Billing Launch Plan](../projects/cloud-hosting-and-billing-launch-plan.md) *(Cloudflare Workers + Neon + R2 + Pages + Resend, `Summon Free` `1` workspace / `15` cards, `$29` one-time Pro, `$3.99/mo` & `$36/yr` Cloud Sync, Stripe Tax, isolated Billing Portal, and `?checkout=<sku>` public-website handoff)*
- [Personal Cloud Sync Technical Design](../projects/personal-cloud-sync-design.md) (`summon.sqlite` WAL `RP01`, Auth0 Universal Login + decoupled PostgreSQL `users`, sync/conflict/history engines, and `EXP-SYNC-*` experiments)
- [Personal Cloud Sync UI & Web Portal Design Blueprint](../projects/personal-cloud-sync-ui-design.md) *(resolves `SYNC-OQ-07` across Settings → Account, Sync badges & Option-B dialog, Merge modals, Version History drawer + `@`-ref diff, Trash, and `account.getsummon.app` / `auth.getsummon.app` in an OpenAI / Anthropic / Exa aesthetic)*

No open product or design blockers remain across the v1.0–v1.5 foundation, Windows parity, or Personal Cloud Sync & Billing workstreams. Implementation and verification live in [Personal Cloud Sync & Billing Tracker](personal-cloud-sync.md) (`SYN03`–`SYN06`, `BIL01`–`BIL06`), including subjective human visual sign-off once rendered. The separate visual-language exploration below does not reopen those contracts.

## Composable Expansion, AI/Agent Suite & Open-Core Distribution (`OQ-COMP-*`, `OQ-CARD-*`, `OQ-AI-*`, `OQ-FLOW-*`, `OQ-DIST-*`)

All MVP product and technical design items across **Waves 1–3 & Billing/Hosting** (`OQ-COMP-01`–`04`, `OQ-AI-01`–`06`, `OQ-CARD-01`–`02`, `05`–`06`, `08`–`09`, `OQ-FLOW-01`–`06`, and `OQ-DIST-01`–`06`) are **resolved and fully designed** in:
- [Wave 1 Technical Design: Shared Polymorphic Schema, Inline Placeholders & Flow Multipliers](../projects/composable-foundation-and-wave1-design.md) *(resolves `OQ-COMP-01`–`02`, `OQ-FLOW-01`–`02`, and `EXP00` `type_payload_json` schema)*
- [Wave 2 Technical Design: Unified AI & Subscription Agents, `AI Task`, `AI Quick Chat` & Token Metrics](../projects/ai-agents-and-wave2-design.md) *(resolves `OQ-AI-01`–`06` and `OQ-COMP-03`–`04`)*
- [Wave 3 Technical Design: Workbench Cards, Spatial Zones, Starter Boards & Open-Source Prep](../projects/workbench-cards-and-wave3-design.md) *(resolves `OQ-CARD-01`–`02`, `05`–`06`, `08`–`09`, `OQ-FLOW-03`–`06`, and `OQ-DIST-02`–`04`)*
- [Cloud Hosting & Billing Launch Plan](../projects/cloud-hosting-and-billing-launch-plan.md) *(resolves `OQ-DIST-01`, `OQ-DIST-05`, and `OQ-DIST-06`: `Summon Free` `1` workspace / `15` active cards with 100% local features unlocked & zero 14-day trial, `$29` one-time `Summon Pro`, `$3.99/mo` & `$36/yr` `Summon Cloud Sync`, Auth-first `?checkout=<sku>` public-website handoff, NY-first exclusive Stripe Tax, and Cloudflare + Neon stack)*

**Zero open product or technical design blockers remain for MVP Waves 1–3.** Implementation checklists and isolated `EXP-*` verification gates are tracked in [Open-Source & Expansion Tracker](open-source-and-v2-expansion.md).

### Deferred Post-MVP Items (Non-Blocking for Waves 1–3)

Only items belonging to card types explicitly deferred out of MVP (`Reference` and `Focus Timer` per [MVP Rollout Plan §4](../roadmap/mvp.md#4-explicitly-deferred-post-mvp-out-of-scope-for-waves-13)) remain deferred until revisited post-MVP:

| ID | Owning Spec | Topic | Disposition | Notes |
| --- | --- | --- | --- | --- |
| `OQ-CARD-03` | [Scratchpad & Reference Cards](../features/cards/scratchpad-and-reference-cards.md) | `2,048 px` max sanitized dimension for post-MVP Reference Image Lightbox cards | **Open (Post-MVP)** | Deferred with `Reference` card type; revisit only if `Reference` is scheduled post-MVP. |
| `OQ-CARD-04` | [Scratchpad & Reference Cards](../features/cards/scratchpad-and-reference-cards.md) | `"Keep overlay open after swatch copy"` default on post-MVP Color Palette cards | **Open (Post-MVP)** | Deferred with `Reference` card type (`OFF` default recommended). |
| `OQ-CARD-07` | [Timer Cards](../features/cards/timer-cards.md) | Optional Menu Bar / System Tray active timer countdown indicator | **Open (Post-MVP)** | Deferred with `Focus Timer` card type (`EXP05`, `OFF` default recommended). |

## Visual Language and Marketing Direction (`OQ-VIS-01`)

| ID | Disposition | Decision and evidence | Owner |
| --- | --- | --- | --- |
| `OQ-VIS-01` | Resolved (Lumen direction selected and implemented for both website and native/web UI; human visual sign-off open) | On December 4–6, 2026, Mike selected the supplied Lumen design system and portable handoff for both the role-based marketing website (implemented locally in [`site/`](../../site/README.md), `THM08`) and the native macOS/Windows + Web Account Portal UI overhaul (implemented across `Summon/`, `windows/`, and `web/` with 9 Lumen themes listed first above the 18 Classic themes, `THM07`). The [ten earlier alternatives](../../archive/research/design/marketing-sites/index.html), [comparison guide](../../archive/research/design/marketing-sites/README.md), and [six researched directions](../../archive/research/design/04-design-directions.md) remain references. Launch pricing is settled in the [MVP plan](../roadmap/mvp.md); public hosting, official release, checkout readiness, and human visual sign-off remain separate delivery gates. | [Appearance & Themes — THM06](appearance-and-themes.md#thm06--design-language-and-marketing-research) · [Native/Web — THM07](appearance-and-themes.md#thm07--lumen-design-system-overhaul-cursor-follow-sheen--8-curated-role-starter-boards) · [Website — THM08](appearance-and-themes.md#thm08--lumen-marketing-website) |

## Integration cards and provider recipes

| Area | Design disposition | Owner |
| --- | --- | --- |
| `INT01–INT05` | Proposed post-MVP catalog and shared interaction design available for review. Initial provider selection, workspace validation against configured alternatives and platform-specific external window placement remain open. | [Design decisions](../features/integrations/README.md#decisions-and-open-items) · [Delivery tracker](integration-cards.md) |

## Maintenance Rules

- When an item is answered by Mike, update both the owning feature spec table and this register, record consequential product choices in [docs/documentation-changelog.md](../documentation-changelog.md), and move execution into the linked focused tracker.
- Do not invent answers to `Decision required` or `Needs scoped design` items while implementing dependent code.


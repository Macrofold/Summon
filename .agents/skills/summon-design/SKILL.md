---
name: summon-design
description: >-
  Choose the scope of Summon feature specs and technical designs, execute a project plan after chat
  approval, or design changed storage, sync, theme, or cross-platform contracts; not routine fixes
  or prose corrections.
---

# Design from user flow

Start with real user journeys: how the user summons the overlay, what they see, what action they take, what gets persisted or restored, and what happens on failure or OS constraint (App Sandbox, Reduce Transparency, missing path, offline state, or dual-launch collision). Separate the long-term vision (in [PRODUCT_IDEAS.md](../../../PRODUCT_IDEAS.md)) from feasible incremental stages. Follow [Plan before implementation](../../../AGENTS.md#plan-before-implementation), scaling detail to the task.

Apply [the developer-question rule](../../../AGENTS.md#resolve-developer-questions-before-dependent-work) to design as well as code: finish independent parts, then ask Mike for answers before designing dependent contracts around assumptions. Open-question tables track unresolved items; they do not authorize inventing answers while proceeding.

## Feature-spec or technical-design requests

Honor an explicit request for only one document or for both. When Mike asks for a design without restricting deliverables, choose by what needs deciding:

- **Feature specifications (`docs/features/<area>/<topic>.md`):** Authoritative, implementation-independent description of desired user-facing behavior across macOS (App Store & Direct) and Windows, including inputs, outputs, invariants, edge cases, worked examples and open questions. Update an existing spec when modifying an established area.
- **Technical designs / project plans (`docs/projects/<project>-plan.md` or `<project>-tech-design.md`):** Concrete engineering execution plan tied to repository structure, target/entitlement boundaries, persistence schemas, concurrency, verification checklists and staged rollout.
- **Small changes to an established feature:** Update its existing owner directly and reconcile its focused tracker under `docs/maintainers/` rather than creating redundant documents.

Follow [Feature documentation](../../../docs/feature-documentation.md) for required sections and the **Maintained records** block linking the focused `docs/maintainers/` tracker and counterpart project/spec docs. Keep current behavior distinct from accepted targets and unapproved proposals.

## Architecture and platform boundaries

Before finalizing a design, check:

1. **Dual macOS editions:** Does it respect `Summon` (100% App-Sandboxed, Apple public frameworks + approved static SwiftUI packages, zero Accessibility/`CGEvent`/PTY/CLI) vs. `SummonDirect` (`#if DIRECT_DISTRIBUTION`)?
2. **Portable vs. machine-local data & cross-platform lockstep:** Does any new field belong in portable workspace data (SQLite + Cloud Sync + `.summon.json` across macOS, Windows, and Backend) or strictly machine-local device state?
3. **Backward compatibility & durability:** Will existing `summon.sqlite` and legacy `store.json` files migrate and decode cleanly without losing user cards, zones, profiles, custom themes, or assets?
4. **Performance & accessibility:** Does it preserve `< 150 ms` summon latency, off-main-actor persistence, WCAG 2.1 AA contrast across all 18 dual-mode themes, Reduce Transparency and Reduce Motion?
5. **Agent-verifiable vs. human-gated checks:** Separate automated unit/pre-flight checks from human/account-gated verification (such as Apple Developer signing or multi-OS hardware checks).

## Approval to implementation

Use [root task authorization](../../../AGENTS.md#task-scope-and-authorization). Mike's chat approval of the discussed plan authorizes starting its approved scope. Honor qualifications such as “phase one only” or “do not implement yet.” A standalone “continue” resumes the current mode (design stays design; authorized implementation resumes implementation).

For a design-only request, deliver the documents, feasible stages and open decisions, then reconcile affected specs, [needs-design](../../../docs/maintainers/needs-design.md), focused trackers and navigation under [Documentation](../../rules/documentation.md#reconcile-documentation). Only after executable work is authorized, follow [Implementation](../../rules/implementation.md) and [Verification](../../rules/verification.md), updating project status and trackers as stages complete.

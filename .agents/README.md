# Agent guidance system

[AGENTS.md](../AGENTS.md) is the entrypoint for people and agents working on **Summon**. It routes by task intent and affected paths; matching rule and skill bodies are read on demand. No global instruction glob, network setup or proprietary agent is required.

## Layout and authority

Root instructions hold universal constraints and top-level routing. `.agents/rules/` holds development policy; `.agents/skills/<name>/SKILL.md` holds reusable procedures. Existing specifications in `docs/features/` own product behavior; `docs/projects/` owns concrete technical designs and implementation plans; `docs/maintainers/` owns active TODOs, open questions and acceptance tracking; code comments retain local rationale.

Markdown links resolve from the containing document; shell commands run from the repository root unless stated otherwise. A skill read by itself still obeys root instructions and applicable rules.

Follow [root task authorization](../AGENTS.md#task-scope-and-authorization) for task mode and permissions. Do not fork policy into editor-specific copies.

Canonical owners:

- [Root](../AGENTS.md): communication, reporting, task authorization, dual-edition/storage boundaries, completion and handoff.
- [Implementation](rules/implementation.md): adaptive planning, execution through existing owners and session continuity.
- [Code comments](rules/code-comments.md): concise caller contracts, effects/cost notes, local rationale and maintenance.
- [UI/UX](rules/ui-ux.md): native floating HUD ergonomics, theme/surface reuse, accessibility and visual verification.
- [Verification](rules/verification.md): selecting proportional XCTest, pre-flight, Swift 6, Direct build and live smoke checks.
- [Documentation](rules/documentation.md): single-owner specs, maintainer TODO synchronization, project status, filing and weekly decision history.
- [Performance](skills/summon-performance/SKILL.md): bounding work and preserving Summon's `< 150 ms` summon and 3,000-card interactive speed.
- [Design](skills/summon-design/SKILL.md): feature specs vs. technical designs and approval-to-implementation transitions.
- [Review](skills/summon-review/SKILL.md): routine affected-diff review and substantial multi-angle review.
- [Prioritization](skills/summon-prioritize/SKILL.md): choosing or comparing future Summon work by user value and prerequisites.
- [Rebase](skills/summon-rebase/SKILL.md): base selection, safe reconciliation, history protections and mandatory conflict stops.
- [Merge branch](skills/merge-branch/SKILL.md): explicitly requested squash-merge, provenance reporting and destination push.
- [Full documentation review](skills/full-documentation-review/SKILL.md): exhaustive reconciliation when explicitly requested.
- [Guidance maintenance](skills/summon-guidance/SKILL.md): editing instructions without duplication or accidental preloads.

## Cross-agent compatibility

- **Codex / Antigravity / OpenCode / Cursor:** Native `AGENTS.md` and `.agents/skills/`; explicitly read applicable rules/skills on demand rather than preloading everything.
- **Claude Code:** `CLAUDE.md` imports only `@AGENTS.md`. Root routing directs on-demand reads of `.agents/rules/` and `.agents/skills/` without duplicating bodies into `.claude/`.
- **Other agents:** Start with “Read `AGENTS.md` and applicable `.agents/rules/` or `.agents/skills/` for this task.”

**No private agent memory:** Never store project rules, decisions or TODOs in an AI tool's private memory. Always record durable knowledge in this repo's `AGENTS.md`, `.agents/`, or `docs/` owners so every agent and human sees the exact same state.

---
name: summon-guidance
description: >-
  Edit Summon agent instructions, rules, skills or cross-agent adapters while preserving single
  policy ownership, selective on-demand loading and exact links.
---

# Maintain guidance as code

Read [.agents/README.md](../../README.md) and only the affected instructions. Assess the work a rule mandates and the representative context it loads—not only word count.

- **Choose the narrowest owner:** `AGENTS.md` for universal constraints and top-level routing; `.agents/rules/` for development policies; `.agents/skills/<name>/SKILL.md` for reusable procedures; `docs/` for product specs, project plans, trackers and decision history; code comments for local rationale.
- **One body, zero forked copies:** `CLAUDE.md` imports `@AGENTS.md`; do not duplicate instruction bodies into editor-specific folders or private AI memory.
- **Promote lessons selectively:** Add a rule only for a recurring or high-impact failure class (such as App Store sandbox leaks or `CODE_SIGN_ENTITLEMENTS` SwiftPM propagation). A one-off bug needs a local fix and a clear code comment, not a new global rule.
- **Standard skill frontmatter:** Keep unique directory-matched `name` and concise, accurate `description` fields in every `.agents/skills/<name>/SKILL.md` because descriptions load during skill discovery.
- **Keep links and claims true:** Verify all relative links from every edited guidance file and confirm referenced commands, file paths and scripts actually exist in the repository.
- **Separate reading from execution:** Reading a workflow skill to maintain it never authorizes executing that workflow.

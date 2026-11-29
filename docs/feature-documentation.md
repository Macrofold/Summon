# Feature documentation structure

Use one maintained behavior owner per feature area under `docs/features/`. [Design](../.agents/skills/summon-design/SKILL.md#feature-spec-or-technical-design-requests) decides whether to update an existing spec or add a concrete technical plan under `docs/projects/`.

Project plans and technical designs follow [Project status and completion](../.agents/rules/documentation.md#project-status-and-completion). Update status and dates when substantive scope, progress, decisions or verification changes.

## Required content

- **Feature specifications (`docs/features/`):** Purpose, supported user-facing behavior across macOS (App Store & Direct) and Windows, inputs/outputs, invariants, edge cases, worked examples and open questions. Distinguish implemented behavior from accepted targets and draft proposals.
- **Technical designs / project plans (`docs/projects/`):** Compact status table directly below the title, exact file/target/entitlement ownership, data/persistence flow, dual-edition (`Summon` vs. `SummonDirect`) boundaries, failure/migration handling, automated verification plan and separate human/account-gated verification checklist.
- **Maintained records block:** Each active project plan and substantially updated feature spec includes a compact **Maintained records** block linking its active owners rather than copying task inventories:

```markdown
## Maintained records

- Implementation & TODOs: [Focused tracker](../maintainers/<topic>.md)
- Related spec / plan: [Counterpart document](../projects/<plan>.md)
```

Adjust relative paths to match the document's location. Keep task checkboxes, blockers and verification status in `docs/maintainers/`, not duplicated across multiple files.

## Change together

When a feature or architectural change alters behavior, entitlements, defaults, open questions or verification status:
1. Update the affected feature spec / project plan and its owning `docs/maintainers/` tracker in the same change.
2. Reconcile [APP_STORE_SUBMISSION.md](../APP_STORE_SUBMISSION.md) and `AppStore/Metadata/` whenever App Store entitlements, privacy disclosures, test counts or review notes change.
3. Record consequential product/architecture decisions in [docs/documentation-changelog.md](documentation-changelog.md) (current week's file).
4. Verify all relative links and heading anchors before finishing.

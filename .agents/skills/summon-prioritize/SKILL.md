---
name: summon-prioritize
description: >-
  Choose, compare or reprioritize future Summon work around worthwhile daily-driver user
  experiences and the foundations that enable or protect them; not routine execution of an
  agreed task.
---

# Choose work by the user workflow it earns

Use this workflow when Mike asks what to build next, requests a roadmap ordering or wants to compare future projects. Ordinary continuation or explaining the next step of an already-chosen task does not load this skill.

This workflow recommends work; it grants no implementation or release authority unless Mike explicitly authorizes it. Apply [the developer-question rule](../../../AGENTS.md#resolve-developer-questions-before-dependent-work) before making recommendations that depend on unanswered product choices.

## Principles for choosing

1. **Begin with a daily-driver workflow.** Name who benefits and what becomes noticeably faster, clearer or more dependable when summoning Summon dozens of times a day (macOS App Store, macOS Direct, or Windows). A clean abstraction or extra setting does not justify itself without concrete user value.
2. **Deliver a complete end-to-end slice before expanding breadth.** Find the smallest complete capability with real daily payoff (for example, Windows Phase W1 core before Phase W2 full 18-theme polish, or local JSON Export/Import before hosted Cloud Sync). Separate genuine technical prerequisites from arbitrary document order.
3. **Protect core foundations when real risk exists.** Data safety, single-instance locking, Mac App Store submission readiness, `< 150 ms` summon speed, focus restoration and accessibility bugs can outrank flashy features when they block daily trust or release.
4. **Make complexity earn its weight.** Count implementation effort, cross-OS/dual-edition maintenance, UI clutter, permission prompts and ongoing operational cost (such as AWS hosting/auth maintenance for Cloud Sync). Compare with a simpler alternative or deferral.
5. **Distinguish priority from readiness.** Inspect [docs/maintainers/README.md](../../../docs/maintainers/README.md), [needs-design.md](../../../docs/maintainers/needs-design.md), active [projects](../../../docs/projects/README.md) and actual code/evidence before recommending work. Separate items ready to start immediately from items gated by open product decisions (`OQ-*` / `SYNC-OQ-*`) or external prerequisites (such as an Apple Developer `TEAM_ID`).

## Recommendation format

For each serious candidate, explain concisely:
- **User problem or capability addressed** and why it matters.
- **Smallest complete delivery** (and what is explicitly deferred).
- **Main tradeoff or burden** (including dual-edition or cross-OS impact).
- **Readiness / open prerequisites** (referencing owning tracker IDs or `OQ-*` items).
- **Why this choice wins over the strongest alternative** right now.

Use grounded qualitative reasoning rather than invented numerical scores. Recommending finishing an open release/verification gate before starting net-new features is valid whenever supported by the trackers.

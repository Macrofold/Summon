# Obsidian · Send a thought to a vault

**Proposed experience** · Launcher for opening a note, or a native append form with a device-local app handoff.

A writer clips an observation into today's research log without navigating a vault. A developer opens the release runbook by name while checking a deployment. Configure one of three actions per card: **Open note**, **Append to note**, or **Append to daily note**. Select or enter the intended vault name and, for a fixed note, its full vault-relative path. Daily notes use the vault's Obsidian Daily Notes configuration.

## Capture without losing the destination

Compact mode names the vault, file or daily note, and the action. Opening an append card expands a Markdown draft. Show its exact text, resolved destination and **Send to Obsidian**. Keep the destination visible in the pinned view so users can collect several thoughts during a call. Each send contains only the current draft. A reference or clipboard value enters the draft through an explicit insert or composition action. Newlines and characters such as `#`, `&` and non-Latin text remain literal.

The local Obsidian app handles the deep link. Show **Sent to Obsidian** when the OS accepts it. A confirmed callback may report the target; without confirmation retain the text for **Copy draft** and deliberate clearing. An append to a named note may create the note if missing, so the action names that behavior before sending. All three actions end in a handoff. None produces a composable note snapshot.

## Acceptance examples

- A machine without the selected vault requests a device-specific mapping or opens Obsidian for setup. It never substitutes whichever vault opened last.
- Daily Notes disabled or Obsidian absent leaves the complete draft available. Reopening the card never resends it. **Open note** yields an app handoff and no textual output.

[Obsidian URI actions, daily notes and callbacks](https://obsidian.md/help/uri)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

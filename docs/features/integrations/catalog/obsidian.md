# Obsidian · Send a thought to a vault

*Proposed Launcher or native append form with a local app handoff.*

A writer clips an observation into today's research log without navigating a vault. A developer opens the release runbook by name while checking a deployment. Choose **Open note**, **Append to note**, or **Append to daily note** for each card. Select or enter the intended vault name and, for a fixed note, its full vault-relative path. Daily notes use the vault's Obsidian Daily Notes configuration.

## Capture without losing the destination

Compact mode names the vault, file or daily note, and the action. Opening an append card expands a Markdown draft. Show its exact text, resolved destination and **Send to Obsidian**. Keep the destination visible in the pinned view so users can collect several thoughts during a call. Each send contains only the current draft. A reference or clipboard value enters the draft through an explicit insert or composition action. Newlines and characters such as `#`, `&` and non-Latin text remain literal.

The local Obsidian app handles the deep link. Show **Sent to Obsidian** when the OS accepts it. Retain the draft for copying or deliberate clearing unless Obsidian confirms the operation. An append to a named note may create the note if missing, so the action names that behavior before sending. App handoffs yield no composable note content.

## Acceptance examples

- An imported card asks for the local vault. Opening a missing vault can prompt for setup in Obsidian. Summon never substitutes the last-opened vault or claims the note was appended.
- Daily Notes disabled or Obsidian absent leaves the complete draft available. Reopening the card never resends it. **Open note** yields an app handoff and no textual output.

[Obsidian URI actions, daily notes and callbacks](https://obsidian.md/help/uri)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

# Anthropic · Claude with the evidence beside it

A researcher compares competing explanations using two supplied documents. A writer can pin Claude’s editorial notes beside a manuscript while revising the original themselves.

## Set up the card

Choose **Anthropic API** in AI & Agents and bind an accessible Claude model. In an AI Task, define the question and select document inputs. Enable document citations if the chosen model and document format support them. Claude Code uses its own local login, project and permission controls. The Claude website opens in a Browser card with its own history.

## Using the card

Compact shows the recurring job and run state. Expand the answer to follow citation markers to a specific supplied document and location when provided. Give equal filenames distinct source labels before sending. Pin the result while checking quoted passages. Follow-up questions stay in the explicitly opened session. Selecting a different document set starts a fresh task run with the new source list.

## Output and exceptions

The final Markdown answer includes human-readable citation labels where returned. A source label must resolve to the same version supplied for the run. When that version is no longer accessible, keep the citation text and label the original unavailable. Do not turn a provider refusal, token cutoff or a partial response into a completed evidence summary.

## Worked checks

- The user asks about two contracts both named Agreement.pdf. Each citation opens its own attachment or identifies the unavailable version.
- If a required citation mode cannot be used with a chosen document, stop before submission and offer to change inputs or explicitly run without citations.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Claude Messages](https://platform.claude.com/docs/en/api/messages) · [Document citations](https://platform.claude.com/docs/en/build-with-claude/citations)

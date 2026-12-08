# Anthropic · Claude with the evidence beside it

A researcher pins Claude's comparison of two contracts beside the source documents. A writer can use the same layout for editorial notes on a manuscript.

Bind an Anthropic API model, attach the chosen documents and enable source citations when the model and format support them. The result shows the provider's citation labels in the answer. Opening a citation returns to the supplied document version and location when available. If its version is gone, keep the citation text and label its source unavailable. A run requiring citations waits for compatible inputs or the user's choice to proceed without citations.

For two files named Agreement.pdf, show separate labels before Run and preserve those identities in the answer. Changing attachments updates the draft for the next explicit run. An existing answer keeps its original source references. Claude Code uses the local agent login and permission controls. The Claude website keeps its own conversation history in a Browser card.

[Claude Messages](https://platform.claude.com/docs/en/api/messages) · [Document citations](https://platform.claude.com/docs/en/build-with-claude/citations)

[AI Task](../../ai/ai-task-cards.md) · [Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

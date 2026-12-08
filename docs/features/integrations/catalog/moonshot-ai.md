# Moonshot AI · Read a long packet with Kimi

A product lead asks how two long design proposals differ. An editor wants to find which interview contradicts a draft paragraph without granting access to their entire notes folder.

## Set up the card

Connect the user’s Moonshot/Kimi API account and choose a supported text model. Configure a document-review AI Task with labeled text inputs. Before running, show the ordered packet, size estimate, selected model and its applicable limits when known. A user may paste excerpts or attach supported files explicitly. Each retained input keeps its human-readable source label.

## Using the card

Compact shows the job and run state. Expand the packet to remove documents, change their order or shorten individual excerpts. A pinned result shows the answer and source labels so the user can compare the model’s interpretation with the documents. A model suggestion such as ‘see interview B’ opens the user-selected item only when the label matches. It is still an attribution to verify.

## Output and exceptions

The completed answer is composable text. If the packet exceeds the supported context, identify the issue and let the user choose what to exclude. Avoid silent truncation or a paid multi-run summary. When uploads are required for a supported file, show the remote destination and request explicit inclusion. Deleting a local card never claims deletion of a provider file.

## Worked checks

- The two proposals exceed the model’s window together. The reviewer removes an appendix and sees exactly what the next run will contain.
- A file produces no readable text. Mark that input unavailable before sending a comparison that depends on it.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Kimi API overview, supported inputs and context](https://www.kimi.ai/help/kimi-api/api-overview)

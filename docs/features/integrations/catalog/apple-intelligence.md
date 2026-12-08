# Apple Intelligence · Private rewrites on the Mac

A founder cleans up private meeting notes on a flight. A writer tries a shorter version of a paragraph without configuring an AI account or sending their manuscript off-device.

## Set up the card

Select the built-in on-device option in AI & Agents on an eligible Mac running the required macOS version with Apple Intelligence enabled and its model ready. Both macOS editions can offer the device model. Windows preserves imported card configuration and shows an unavailable route. An appropriate model on Windows can be explicitly chosen for a subsequent run.

## Using the card

Compact shows the task and on-device label. Expand for a text prompt and the returned answer. A pinned editor can compare a revision with the original while the user remains in their writing app. Show distinct recovery text when the hardware is ineligible, Apple Intelligence is disabled, or the system model is still preparing. A provider model availability check does not submit the task input.

## Output and exceptions

The AI Task’s completed answer is plain Markdown text. A system refusal or context limit leaves the source unchanged and offers revision of the prompt or a smaller selection. If a task cannot run locally, a user may deliberately change providers after seeing the new destination. Summon never converts an offline local task into a cloud request on its own.

## Worked checks

- The system model is downloading when a user opens the card. Show preparation status and preserve their draft until they choose to run later.
- An imported Windows card still names Apple Intelligence and keeps the original reusable prompt. Peeking at the card never triggers inference.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Apple Foundation Models](https://developer.apple.com/documentation/foundationmodels) · [System model availability](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/availability-swift.property)

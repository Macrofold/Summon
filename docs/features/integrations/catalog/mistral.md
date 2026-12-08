# Mistral · Turn messy notes into predictable fields

A product manager turns one customer interview into a record with three named fields. A studio producer repeatedly extracts owner, deadline and next action from rough meeting notes while keeping the source on screen.

## Set up the card

Choose Mistral and an available model. Configure an AI Task with text input and an optional structured result. In that mode define field names, expected types, required fields and which values can be unknown. Show the requested shape in the editor with the user’s example. Offer schema-enforced output only where supported.

## Using the card

Compact shows the task title and run state. Expand to inspect the original input and a field-by-field result. Pin it next to the destination tracker while copying a value. Show null, empty text and missing required fields separately. **Copy JSON** outputs the full validated object. Ordinary prose tasks use the normal Markdown result.

## Output and exceptions

In structured mode the canonical AI Task final text is the validated JSON object, preserving field names and value types. Invalid or incomplete results remain inspectable and cannot become the latest completed structured answer. Changing the output shape marks older results with the previous shape. A successful transform creates no task, calendar entry or record in any other service.

## Worked checks

- A note contains a date but no owner. If owner permits null, the result can show null without inventing a person.
- A streaming interruption leaves half a JSON object. The result shows incomplete output and retains the prior completed answer for references.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Mistral structured output modes](https://docs.mistral.ai/capabilities/structured_output)

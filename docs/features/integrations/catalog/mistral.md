# Mistral · Turn messy notes into predictable fields

A product manager turns meeting notes into owner, deadline and next action. A producer pins the extracted fields beside a tracker and copies the values after checking them against the notes.

Use a Mistral AI Task with a model that supports structured output. Supply the expected field names, types, required fields and allowed null values. Show that shape before Run. A successful structured result displays each field and offers **Copy JSON**. Its composable result is the validated JSON text, preserving names, values and types. A prose task uses its normal text result.

A missing owner can appear as null only if the specified field permits it. Empty text, null and a missing required field remain distinguishable. An interrupted or invalid object stays available for inspection and cannot replace the previous completed result. Editing the expected shape leaves prior results attributed to the shape used.

[Mistral structured output modes](https://docs.mistral.ai/capabilities/structured_output)

[AI Task](../../ai/ai-task-cards.md) · [Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

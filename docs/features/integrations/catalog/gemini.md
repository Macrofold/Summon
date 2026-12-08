# Google Gemini · Compare selected images

A designer asks what changed between two exports. A marketer compares a landing-page screenshot against approved campaign copy without sharing their whole Drive.

## Set up the card

Choose a Gemini Developer API connection and model in AI & Agents. An AI Task contains the reusable brief, text and explicit attachments. Give ordered inputs labels such as **Before** and **After** that remain visible through the result. Google Cloud project inference uses the separate Vertex AI profile. A Google Workspace sign-in or Gemini CLI login does not authorize this API run.

## Using the card

The tile shows the comparison task, selected model and run state. Expanded review shows attachment names and ordered thumbnails, a prompt field and the returned answer. Replace or reorder an attachment before running. Pin the result beside the source material and run a fresh comparison on the next pair. Show image actions only for models advertising image input.

## Output and exceptions

A completed comparison is Markdown text in the AI Task. The output can retain the input labels. Selecting an image never grants access to its folder or linked Drive documents. Unsupported MIME types, unavailable models and size limits identify the offending input before submission whenever knowable. A filtered response displays the provider outcome with the prior successful answer clearly dated.

## Worked checks

- Swap the input order. The preview and the submitted labels both reflect the new order.
- The selected card is shared with a teammate. Opening it requires their Google API binding and explicit selection of any missing attachments. No account is inferred from Gmail.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Gemini models](https://ai.google.dev/gemini-api/docs/models) · [Image understanding](https://aistudio.google.com/docs/image-understanding)

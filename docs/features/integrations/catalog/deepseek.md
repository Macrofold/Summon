# DeepSeek · Short rewrites or a deliberate second pass

A writer rephrases a release note between edits. A developer runs a slower comparison of two explicitly pasted designs, with time to inspect the final recommendation separately from the response in progress.

## Set up the card

Connect a DeepSeek API key in AI & Agents and choose a model available to the account. A text AI Task can request the provider’s thinking or non-thinking mode when the model supports the choice. Persist an explicit mode or **Provider default**. Show the resolved model/mode when the provider reports it. A pasted comparison contains labeled A and B inputs.

## Using the card

The tile shows the recurring task and run state. Expand before submission to inspect the two inputs and route. A running request can remain pinned or minimized. While the provider is still processing, show a neutral working state. The completed recommendation is separate from timing, model and usage information. A user switching modes starts a new run, preserving the identity of the earlier result.

## Output and exceptions

Only the final answer is AI Task output. Intermediate provider events do not appear as completed prose. Unsupported or retired mode selection offers a model or mode change. Insufficient credits, loss of connectivity and an output cutoff identify different next actions. When a request is interrupted, Summon never submits another billed run simply to fill in the missing response.

## Worked checks

- An answer has generated intermediate events but no final answer. A dependent card retains the prior completed answer, subject to the AI Task composition rules.
- A teammate imports a comparison card whose model is unavailable. Its model and mode remain visible until they choose a replacement.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[DeepSeek thinking mode](https://api-docs.deepseek.com/guides/thinking_mode/)

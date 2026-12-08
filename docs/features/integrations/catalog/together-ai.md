# Together AI · Compare a prototype with an existing endpoint

An engineer compares a serverless baseline against an existing team deployment before approving a model change. A studio uses a dedicated voice-and-tone model to draft copy from the same style guide every afternoon.

## Set up the card

In AI & Agents choose Together AI and its account. Select **Serverless model** or **Existing dedicated endpoint**, then the exact model or deployment identifier. Show the endpoint’s user-assigned name and identifier separately. Explain at setup that already-reserved dedicated capacity can incur charges independently of card activity.

## Using the card

Compact identifies the task and route type. Expanding exposes the model or endpoint, input preview and run result. Pin two independent tasks side by side with the same agreed test prompt. Store the model or endpoint selection that produced each result even if the card is edited later. Opening the Together console hands off deployment management.

## Output and exceptions

The AI Task emits its completed final text. A stopped or unavailable dedicated endpoint shows its identity and a link to inspect it. Summon never provisions or resizes hardware, restarts an endpoint, or falls back to serverless to complete the run. An unsupported input format offers to remove the input or select an appropriate model.

## Worked checks

- Both cards use the same public base model, but one is bound to a team endpoint. Their result headers retain that difference.
- Closing the card ends its local UI session according to normal AI Task behavior. The provider’s dedicated reservation remains under the team’s control.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Together AI dedicated and serverless models](https://support.together.ai/articles/2226355974-dedicated-vs-serverless-models)

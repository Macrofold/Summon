# OpenRouter · One account with a visible routing choice

A developer compares two models without maintaining separate provider keys. A consultant wants one particular model and serving-provider policy for a client’s drafts.

## Set up the card

Choose the OpenRouter account and model. Show a routing choice of **OpenRouter defaults** or **Restrict serving providers**. Default routing must be described as delegating provider selection to OpenRouter. A restricted route lists explicitly allowed providers. Show supported account privacy constraints alongside a routing choice. A user may pin one provider by allowing just that provider.

## Using the card

Compact names the task and chosen model. Expand to review routing and allowed providers before submitting. Show the actual provider/model after a run when reported, or **Serving provider not reported**. Pin the result and use a separate card or new explicit run for comparisons. Editing a model or route leaves earlier runs attributed to the choices used at their submission.

## Output and exceptions

The AI Task’s final answer is composable. Route metadata is visible in run detail. If no permitted provider can satisfy the requested combination, show that result with options to revise or retry. A provider outage cannot broaden the allowed list, relax privacy settings or add another model without the user selecting it. The OpenRouter account itself remains the chosen billing relationship.

## Worked checks

- The only allowed provider goes offline while two other providers serve the same model. The restricted card fails with its list intact.
- An unrestricted route returns an answer without serving-provider metadata. The card names the selected router and model and leaves the vendor unspecified.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[OpenRouter provider selection and fallback controls](https://openrouter.ai/docs/guides/routing/provider-selection)

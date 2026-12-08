# Hugging Face · Try a Hub model on a real task

An ML engineer compares open-weight models on a documentation example before choosing one for a product. A designer can keep a single supported vision model pinned for iterative critique without setting up their own GPU.

## Set up the card

Choose a Hugging Face account in AI & Agents and enter the Hub model identifier, including its owner. Select an available inference provider for the model or explicitly choose the account’s routing policy. A model’s Hub page can be saved even if no provider currently serves the requested task. Public weights, provider availability and gated model access are separate conditions.

## Using the card

Compact displays the task and abbreviated model name. Expanded shows the full owner/model ID, serving-provider selection, input type and link to the model card. A pinned comparison keeps the model and route visible. Opening the Hub page allows the user to inspect intended use, limitations and access requirements. Changing the selected provider requires a new run.

## Output and exceptions

An AI Task emits the completed final response. A Hub model without hosted inference opens its model card for inspection. A gated model prompts the user to request access in Hugging Face. Neither case silently starts a deployment, downloads weights, or substitutes another provider. Record the actual route only if reported.

## Worked checks

- Two organizations publish models with the same short name. The picker and result details retain their distinct owner prefixes.
- The model’s only permitted provider stops serving vision. Preserve the image input and let the user change model or provider deliberately.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Hugging Face Inference Providers](https://huggingface.co/docs/inference-providers/providers) · [Inference billing](https://huggingface.co/docs/inference-providers/main/pricing)

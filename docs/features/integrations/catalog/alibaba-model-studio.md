# Alibaba Cloud Model Studio · Regional Qwen tasks

A cross-border product team drafts Chinese and English release notes using its selected regional workspace. A support lead compares a bilingual response against the original customer message before sending anything.

## Set up the card

Choose the organization’s Alibaba Cloud Model Studio workspace, service region, local API credential and model available there. Display a readable region name with its identifier. Keep the source message and language direction as distinct inputs to an AI Task. A copied API key alone never determines a new regional destination.

## Using the card

Compact shows the job and region. Expand for the selected workspace, model, language direction, original message and output. Pin the translation beside the help desk. Keep user-supplied product names and glossary entries visible as input so a reviewer can compare terminology. Switching the language direction reuses the route but starts a new explicit run.

## Output and exceptions

AI Task emits the completed translated or drafted text. A regional key mismatch, a model absent in the chosen region and a quota failure identify the affected workspace and offer specific corrections. Another available region must be explicitly selected with its own credential. The card never treats its configured access region as a blanket data-residency promise.

## Worked checks

- A user connects a Singapore key to a card configured for Frankfurt. The connection fails and the prompt remains unsent until the destination is corrected.
- A reviewer corrects a technical term in a glossary. The next explicit run uses the revision while the prior answer keeps its own input context.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Alibaba Cloud Model Studio regions and regional credentials](https://www.alibabacloud.com/help/en/model-studio/regions)

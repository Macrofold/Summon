# Amazon Bedrock · An AWS-scoped AI Task

A product team drafts support replies with models available through its AWS account. A second team compares two permitted models on the same incident report and needs to know which AWS routing policy each used.

## Set up the card

Choose the named AWS identity, account, source region and model or inference profile in AI & Agents. Display profile scope, including geographic or global cross-region processing when applicable. A cross-region inference profile requires explicit selection. Reauthentication uses the organization’s approved local credential workflow.

## Using the card

The tile identifies the task and Bedrock connection. Expanded input review shows the account label, region, model or inference profile, text and any model-supported attachments. A pinned result keeps its run attribution. To compare models, create a second task or deliberately choose a different model for a new run. Both cards retain their original input and result identity.

## Output and exceptions

AI Task emits the completed final answer. Region and inference profile remain visible in details. An expired AWS session, missing model access, organization policy denial and throttling call for different recoveries. A regional failure never silently changes to a cross-region profile. The source region of a cross-region request is not represented as a guarantee of processing in that one region.

## Worked checks

- A user chooses a US geographic profile. The run preview describes possible routing within that geography.
- Revoking model access leaves the AWS account connected and the affected card blocked. Running a different model or account requires a visible user selection.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Amazon Bedrock Converse](https://docs.aws.amazon.com/bedrock/latest/userguide/conversation-inference.html) · [Cross-region inference profiles](https://docs.aws.amazon.com/bedrock/latest/userguide/cross-region-inference.html)

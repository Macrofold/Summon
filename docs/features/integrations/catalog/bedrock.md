# Amazon Bedrock · An AWS-scoped AI Task

A support team drafts replies through its AWS account. A reviewer comparing two models pins the results beside the incident report and needs to see the routing used for each one.

Bind the AWS identity, account, source region and model or inference profile. Before Run, show supported inputs and whether the chosen profile allows geographic or global cross-region processing. A US geographic profile, for example, can route within that geography. The result retains the profile used for that run. For a comparison, use the same prompt in two explicitly bound tasks.

An expired session prompts for the organization's usual reauthentication. Distinguish missing model access, an organization-policy denial and throttling. A failed regional request leaves that selection intact. Switching to a cross-region inference profile requires an explicit choice.

[Amazon Bedrock Converse](https://docs.aws.amazon.com/bedrock/latest/userguide/conversation-inference.html) · [Cross-region inference profiles](https://docs.aws.amazon.com/bedrock/latest/userguide/cross-region-inference.html)

[AI Task](../../ai/ai-task-cards.md) · [Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

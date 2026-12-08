# Azure OpenAI · Stay on the company deployment

A consultant summarizes notes using a client's approved Azure deployment. An engineer compares wording on a test deployment without spending the production deployment's quota.

Select the Azure resource endpoint, permitted resource key or Microsoft Entra identity, and the actual deployment name. Show the tenant/client label and deployment in the pinned result, even when the underlying model name is different. **Test connection** distinguishes successful authentication from permission to invoke the deployment. Any billed sample is a separate explicit action.

Two clients can both name a deployment “assistant.” An imported task requires its own binding to the intended resource. If invocation is denied, name the deployment, retain the input and offer the organization's Azure portal or reconnection. Public OpenAI credentials cannot substitute for Azure access.

[Microsoft endpoint and deployment names](https://learn.microsoft.com/en-us/azure/ai-foundry/openai/how-to/switching-endpoints) · [Azure OpenAI role permissions](https://learn.microsoft.com/en-us/azure/ai-foundry/openai/how-to/role-based-access-control)

[AI Task](../../ai/ai-task-cards.md) · [Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

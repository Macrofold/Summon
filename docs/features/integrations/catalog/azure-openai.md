# Azure OpenAI · Stay on the company deployment

A consultant needs to summarize notes using the client’s approved Azure deployment. An engineer compares candidate phrasing on a test deployment without consuming the production deployment’s quota.

## Set up the card

Bind the organization’s Azure endpoint, local credential and deployment name in AI & Agents. Name the connection for its tenant or client. Choose the deployment by its actual deployment name, even when that differs from its underlying model. A resource key or a permitted Microsoft Entra identity may be selected according to organization policy.

## Using the card

Compact shows the task and connection label. Expand for endpoint host, deployment name, input preview and final answer. Keep the deployment visible in a pinned result. Changing deployments is a new explicit target choice. **Test connection** distinguishes successful sign-in from ability to invoke a particular deployment. Any billable sample run requires its own explicit action.

## Output and exceptions

The final answer feeds AI Task composition and preserves its deployment attribution in the result details. Quota, policy and missing deployment errors name the selected resource. If organization policy or networking prevents access, offer to reconnect or open the organization’s Azure portal. Private prompts stay within the selected route. Public OpenAI credentials are separate.

## Worked checks

- Two clients both use a deployment named assistant. A card bound to the first client cannot resolve against the second on import.
- An administrator removes invocation rights but portal sign-in still works. Show the denied deployment and keep the unsent prompt for correction.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Microsoft endpoint and deployment names](https://learn.microsoft.com/en-us/azure/ai-foundry/openai/how-to/switching-endpoints) · [Azure OpenAI role permissions](https://learn.microsoft.com/en-us/azure/ai-foundry/openai/how-to/role-based-access-control)

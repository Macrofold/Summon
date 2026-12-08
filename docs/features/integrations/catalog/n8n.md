# n8n · Run a named workflow

A customer success manager needs an onboarding folder for one account. An engineer wants a staging build report beside the IDE. Use the [Webhook action](webhook-action.md) form for one published n8n Cloud or self-hosted workflow. Bind its production webhook and credentials locally. Label its owner, environment, inputs and expected effects. Keep the optional editor or executions link separate from the trigger URL.

The compact card identifies the workflow and its last submission. Expand to inspect the actual input and owner-described effects. **Run workflow** submits once to the displayed destination. A test URL cannot stand in for the production hook. Editing the workflow, its downstream connections, retries or schedule belongs in n8n.

Pin the receipt while working. An immediate reply, a reply produced by a chosen step and a reply at the end of a workflow can all acknowledge the webhook. Only a separately authorized lookup matched to this execution ID can establish its **Running**, **Waiting**, **Success** or **Failed** status. **Use as output** offers the execution ID, observed status or selected non-secret response fields labeled **Workflow response**.

- An immediate “OK” arrives, then folder creation fails. The pin shows the acknowledgement and, if available, the matching execution failure. It cannot claim the folder exists.
- After a timeout, **Check executions** opens the owner’s history. Resubmission requires a deliberate action and can create another run.

[Webhook behavior](https://docs.n8n.io/integrations/builtin/core-nodes/n8n-nodes-base.webhook/) · [Execution states](https://docs.n8n.io/workflows/executions/all-executions/)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

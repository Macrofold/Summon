# n8n · Run a named workflow with a small form

A customer success manager wants one button to prepare an onboarding folder for a specific account. An engineer keeps a staging-only build-report workflow beside the IDE. Each card targets one workflow published and approved by its owner.

## Set up the card

Bind an n8n Cloud or self-hosted instance and a single production webhook. Its URL and authentication stay on this device. Name the workflow, its owner, environment, expected external effects and typed inputs. Link its editor or executions page separately when available. Permit one named action per card. Test URLs are ineligible for a production card. Setting up, refreshing, importing or previewing never fires the hook.

## Using the card

Compact shows the workflow, environment and last submission state. Expand to fill the form and review the actual fields, destination and expected effects. Label effects supplied by the workflow owner as such. If effects or recipients cannot be established for the intended use, open n8n for inspection. **Run workflow** sends the displayed input once. Credentials, editing, publication, schedules, retries and downstream connections remain under the n8n owner’s control. Pin the run receipt while waiting.

## Output and exceptions

n8n workflows can reply immediately, from a chosen step, or after their last step. Display a successful webhook reply as **Webhook acknowledged**, with its observation time. An error reply shows its reported error and any confirmed execution outcome separately. A custom success string alone proves only that reply. An authorized execution lookup matched by this execution’s ID can show n8n’s **Running**, **Waiting**, **Success** or **Failed**. A run marked successful proves that execution’s status. A separate downstream outcome needs its own evidence. **Use as output** offers an execution identifier and observed provider status, or permitted fields from the response labeled **Workflow response**. Require preview before choosing fields.

## Worked checks

- A workflow replies ‘OK’ and later fails while creating a folder. Show the acknowledgement. If the matching execution is available, show its failure. Never mark the folder created from ‘OK’.
- The request times out before a receipt arrives. Keep the submitted values and offer **Check executions**. Retrying may duplicate external effects and requires a new deliberate submission.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

[n8n production and test webhooks](https://docs.n8n.io/integrations/builtin/core-nodes/n8n-nodes-base.webhook/) · [Respond to Webhook](https://docs.n8n.io/integrations/builtin/core-nodes/n8n-nodes-base.respondtowebhook/) · [Execution states](https://docs.n8n.io/workflows/executions/all-executions/)

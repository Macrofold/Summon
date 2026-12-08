# Fireworks AI · Check an existing tuned model against a baseline

A support team tests whether its fine-tuned model follows a revised refund policy. A product engineer can keep a baseline answer and the candidate model’s answer side by side while writing an evaluation.

## Set up the card

Bind the Fireworks account and choose a serverless model or an existing account deployment that accepts text generation. Label a tuned model with its full account-qualified model identifier when supplied. A deployment identifier and the underlying base model can be different. Summon lets the user pick an available target without asking for training or deployment administration privileges.

## Using the card

Compact shows the task and chosen target. Expand for the input test case, reference policy, model and deployment details. Pin either result beside the feedback form. To compare, create a separate explicitly bound task and reuse the same prompt or selected passage. Show timing and usage only if the respective run reports those values.

## Output and exceptions

The final answer is available to AI Task composition. Rating, approving or copying the answer stays a local evaluation action unless the user independently saves it elsewhere. Prompts and feedback never become training examples through this card. An unavailable deployment offers a console link and preserves the test case. A replacement model must be chosen explicitly.

## Worked checks

- A deployment is removed after the reviewer captures its answer. The old result retains its original target. A fresh run asks for a valid target.
- If the baseline returns an answer and the candidate is throttled, show one completed result and one failed attempt, with no invented comparison score.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Fireworks AI inference, deployments and training](https://docs.fireworks.ai/)

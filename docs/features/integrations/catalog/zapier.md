# Zapier · Submit one handoff to a Zap

A marketer sends an approved asset to a review queue. A team lead uses the same form to hand off one customer record. Configure a [Webhook action](webhook-action.md) for one existing **Catch Hook** on an eligible Zapier plan. Keep the complete trigger URL on this device. Name the Zap, its organization and expected effects, and optionally link its history. The owner manages the automation and app grants in Zapier.

The card shows **Prepare handoff** and its last receipt. Expand or pin it to review the fields, destination and any owner-described effects. **Trigger Zap** sends one top-level object. Reject a top-level array, which can start multiple runs. If the owner changes what the Zap does, its current setup can be inspected in Zapier before sending.

A successful hook reply displays **Received by Zapier** and its time. **Use as output** offers only that time and receipt state. **Open Zap history** is where the user checks whether a run was delayed, filtered, held or failed.

- A hook is acknowledged at 10:02 and its Zap starts minutes later. The receipt can satisfy a Macro step requiring submission. A downstream delivery still needs its own confirmation.
- A recently disabled Zap can briefly return success. A timeout can also leave delivery uncertain. Neither condition authorizes a replay.

[Catch Hook](https://help.zapier.com/hc/en-us/articles/8496288690317-Trigger-Zaps-from-webhooks) · [Delayed processing](https://help.zapier.com/hc/en-us/articles/29972220283789-Webhooks-by-Zapier-rate-limits) · [Array behavior](https://help.zapier.com/hc/en-us/articles/39349960317581-Unexpected-multiple-runs-for-a-single-webhook) · [Zap history](https://help.zapier.com/hc/en-us/articles/8496291148685-View-and-manage-your-Zap-history)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

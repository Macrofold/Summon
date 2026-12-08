# Zapier · Trigger one approved Zap

A marketer can add a submitted asset to a review workflow while looking at the creative. A team lead can send one approved handoff to a cross-app Zap without copying its fields into three tools.

## Set up the card

Bind one existing active Webhooks by Zapier **Catch Hook** for an eligible Zapier plan. Its complete trigger URL is a local secret. Name the Zap, owning organization, expected downstream effects and form fields. Optionally save the owner’s ordinary Zap or history page for inspection. Account access, app grants and the automation itself stay in Zapier. The workflow owner can change them after this card is configured.

## Using the card

The tile identifies its specific workflow with **Prepare handoff** and the last dated receipt. Expand to review one set of typed values, its intended destinations, and any owner-supplied description of effects. If the user cannot identify what they are invoking, open the linked Zap for inspection. **Trigger Zap** sends exactly one top-level object for this handoff. Keep credentials and private URLs out of the preview and composition. Reject an accidental top-level array, which can initiate multiple Zap runs. Pin the receipt while the Zap runs elsewhere.

## Output and exceptions

A successful webhook reply shows **Received by Zapier**. A webhook alone cannot prove that an enabled Zap executed or that a later message or file was delivered. **Open Zap history** lets the user inspect actual runs, filters, delays, held tasks and failed steps in the owner’s account. A rate-limited or unavailable hook shows the reported state. An ambiguous timeout offers inspection before an explicit retry. **Use as output** offers submission time and the receipt state only. The receipt can satisfy a Macro step requiring submission, never one requiring a downstream result.

## Worked checks

- Zapier acknowledges a hook during heavy load. The card shows receipt time, even if the Zap begins minutes later.
- The Zap was recently turned off. A rejection prompts checking its state. Even if Zapier briefly returns success, the card still makes only the receipt claim. Reopening the board never replays the handoff.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

[Catch Hook setup](https://help.zapier.com/hc/en-us/articles/8496288690317-Trigger-Zaps-from-webhooks) · [Delayed processing](https://help.zapier.com/hc/en-us/articles/29972220283789-Webhooks-by-Zapier-rate-limits) · [Array behavior](https://help.zapier.com/hc/en-us/articles/39349960317581-Unexpected-multiple-runs-for-a-single-webhook) · [Zap history](https://help.zapier.com/hc/en-us/articles/8496291148685-View-and-manage-your-Zap-history)

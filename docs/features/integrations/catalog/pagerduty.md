# PagerDuty · My active incidents

The on-call engineer wants the incident number and assigned service while on a bridge. At shift handoff, the outgoing responder needs to distinguish acknowledged incidents still underway from resolved incidents.

## Set up the card

Bind a PagerDuty account and select **Assigned to me**, a permitted service, or one incident number. Choose the active states to include. The display always includes the service and incident number so identically titled incidents remain distinguishable.

## Using the card

Compact shows the active count, highest displayed urgency and selected incident. Expand for assignees, last reported state and incident link. Where the user has the relevant incident permission, **Acknowledge** names the incident and explains the effect on escalation before submission. Show confirmation only after PagerDuty reports the new state. Reassignment, adding responders, resolving and escalation policy changes open the exact incident in PagerDuty. Pin a single incident during the call.

## Output and exceptions

**Use as output** offers the incident number, title, service, urgency, observed state and URL as individually selectable fields. Acknowledging an incident acknowledges it in PagerDuty. Dismissing the tile, archiving a card or copying a link has no incident effect. If another responder acknowledges or resolves first, show the actual current state and remove the obsolete action. Preserve an unknown outcome until refreshed.

## Worked checks

- A responder confirms acknowledgment and loses connectivity. The card offers **Check incident** before repeating the action.
- The responder pins an acknowledged issue, then a colleague resolves it. A subsequent refresh shows **Resolved** on that pin and removes it from the active queue.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

[PagerDuty incident lifecycle](https://docs.pagerduty.com/incident-management/incidents/overview)

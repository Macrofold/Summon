# PagerDuty · My active incidents

The on-call engineer wants the incident number and assigned service while on a bridge. At shift handoff, the outgoing responder needs to distinguish acknowledged incidents still underway from resolved incidents.

## Set up the card

Bind a PagerDuty account and select **Assigned to me**, a permitted service, or one incident number. Choose the active states to include. The display always includes the service and incident number so identically titled incidents remain distinguishable.

## Using the card

Compact shows the active count, highest displayed urgency and selected incident. Expand for assignees, last reported state and incident link. Where the user has the relevant incident permission, **Acknowledge** names the incident and explains the effect on escalation before submission. Show confirmation only after PagerDuty reports the new state. Reassignment, adding responders, resolving and escalation policy changes open the exact incident in PagerDuty. Pin a single incident during the call.

## Output and exceptions

**Use as output** offers the incident number, title, service, urgency, observed state and URL as individually selectable fields. Only the labeled Acknowledge action changes the incident. If another responder acknowledges or resolves first, show the actual current state and remove the obsolete action. Preserve an unknown outcome until refreshed.

## Worked checks

- A responder selects **Acknowledge** and loses connectivity before a receipt arrives. Show **Outcome unknown** and **Check incident**. Offer Acknowledge again only if a fresh read confirms the incident still needs it.
- The responder pins an acknowledged issue, then a colleague resolves it. A subsequent refresh shows **Resolved** on that pin and removes it from the active queue.

[PagerDuty incident lifecycle](https://docs.pagerduty.com/incident-management/incidents/overview)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

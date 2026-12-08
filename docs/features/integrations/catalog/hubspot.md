# HubSpot · Account brief and notes in the right CRM record

**Proposed experience** · Native integration.

An account executive wants the deal stage and associated company visible during a call. A customer-success manager wants to record “renewal requires a security review” against the right customer before the next meeting. Connect a HubSpot account. Bind a company, contact or deal by choosing an accessible result; show object type and portal alongside similarly named records.

## Brief and capture

Compact mode shows the chosen record, company or domain when available, and a configured summary field such as deal stage. Expanding or pinning shows the selected record's configured fields and accessible associated records. Empty values display as unknown. Direct users to HubSpot for activities or properties their account cannot read. Selecting an associated record inspects it without silently changing the saved card.

**Log note** opens text, timestamp and a list of record associations. Initially select only the record on which the action was invoked. The user can explicitly add accessible contacts, companies or deals in that portal. Before submission display every resulting association and the signed-in actor. Success identifies the saved activity and its destinations. A CRM note is internal record activity and does not send an email. **Use as output** offers individually chosen displayed fields with labels; the card does not expose an entire customer timeline.

## Acceptance examples

- Two deals share an account name. The amount, pipeline and deal identifier disambiguate them before a rep logs a note.
- If a record is merged or removed during drafting, preserve text and ask for confirmation of the surviving record or a replacement. Never guess the association from the domain. A note lacking confirmed association is surfaced as an incomplete save requiring reconciliation.

[HubSpot notes and activity associations](https://developers.hubspot.com/docs/api-reference/crm-notes-v3/guide)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

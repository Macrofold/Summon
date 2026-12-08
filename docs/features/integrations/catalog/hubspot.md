# HubSpot · Account brief and notes in the right CRM record

*Proposed native card.*

An account executive wants the deal stage and associated company visible during a call. A customer-success manager wants to record “renewal requires a security review” against the right customer before the next meeting. Connect a HubSpot account. Bind a company, contact or deal by choosing an accessible result. The picker distinguishes similarly named records by object type and portal.

## Brief and capture

Compact mode shows the chosen record, company or domain when available, and a configured summary field such as deal stage. A [call layout](../workspace-examples.md) can supply an explicitly selected deal or verified meeting association instead of requiring a permanent card for each deal. Show **Next step** as the team’s stored deal property. A customer-agreed action must cite an accessible note or quote that attributes it to the customer. Expanding or pinning shows the selected record's configured fields and accessible associated records. A returned empty property shows **No value**. An inaccessible property shows **Unavailable**. Selecting an associated record inspects it without silently changing the saved card.

**Log note** opens text, timestamp and a list of record associations. Initially select only the record on which the action was invoked. The user can explicitly add accessible contacts, companies or deals in that portal. Before submission display every resulting association and the signed-in actor. Success identifies the saved activity and its destinations. A CRM note is internal record activity and does not send an email. **Use as output** offers individually chosen displayed fields with labels.

## Acceptance examples

- Two deals share an account name. The amount, pipeline and deal identifier disambiguate them before a rep logs a note.
- If a record is merged or removed during drafting, preserve text and ask for confirmation of the surviving record or a replacement. Never guess the association from the domain. A note lacking confirmed association is surfaced as an incomplete save requiring reconciliation.

[HubSpot notes and activity associations](https://developers.hubspot.com/docs/api-reference/crm-notes-v3/guide)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

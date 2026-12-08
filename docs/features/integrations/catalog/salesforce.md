# Salesforce · Opportunity briefing and next-step capture

**Proposed experience** · Native integration.

A seller pins an opportunity beside a demo and needs the agreed next step captured before joining another call. A sales engineer checks which account and opportunity a follow-up belongs to when several deals are open. Connect a Salesforce organization, visibly mark sandbox or production, then choose a record the user can read. Support Account, Contact and Opportunity as briefing targets.

## Brief and follow-up

The compact tile displays object type, name and one chosen accessible field, such as opportunity stage. Expanded or pinned mode adds the chosen labelled fields, record identifier, org and provider link. Two records with the same display name remain distinct. Missing field permission hides the value and offers a clear unavailable state. The card never substitutes data from another org.

**Create follow-up task** opens fields for subject, due date, assignee, **Person** and **Related to**. The last two identify distinct Salesforce relationships. Default the selected contact into Person or the selected account/opportunity into Related to. Leave the other unset. Validate offered combinations and org-required fields before submit. If a custom rule or unsupported required field intervenes, preserve the proposed details and open the record in Salesforce. Success identifies the Task and the actual related record. **Use as output** allows selected briefing fields with their labels. Approval, mass updates, and deal-stage edits belong in Salesforce.

## Acceptance examples

- The user starts a task on a contact and chooses an opportunity with a similar name to another. Show both selected relationships and the org before create.
- Moving a copied board from a sandbox to a production machine requires explicit rebinding. Identical names or superficially similar record IDs never authorize a production write.

[Salesforce relationship fields](https://developer.salesforce.com/docs/platform/object-reference/guide/field-types.html) · [Task fields](https://developer.salesforce.com/docs/platform/field-reference/references/field-reference/salesforce-field-reference-task.html)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

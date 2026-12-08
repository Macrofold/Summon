# Airtable · A small window into a working view

**Proposed experience** · Native integration.

An editor watches **Awaiting images** while assembling a newsletter. A studio manager updates one approved field on a shoot record between calls. Select the Airtable account, base, table and view. Pick the primary label and a short ordered set of displayed fields from the available schema. A separate **Editable field** choice allows a single text, checkbox or single-select field to be changed from this card.

## Use the view

Compact mode shows the chosen view and its first row with selected display fields that fit. Expand or pin to browse rows in view order and inspect one record at a time. An omitted empty field renders blank with its field label. Unavailable fields are labelled unavailable. Types unsupported for inline editing remain readable when the provider supplies a display value, with **Open record** for full details. Selecting a linked-record field never enumerates unrelated tables.

Editing shows field name, current value and proposed replacement. For single-select fields the list contains the existing choices. **Save** applies that one field to the selected record. After acknowledgment, re-evaluate view membership. **Copy selected fields** returns only the named fields of one chosen row, in displayed order, with their labels. Those visible, individually chosen fields are eligible for **Use as output**. Opening a record preserves Airtable's own permission checks.

## Acceptance examples

- Changing **Artwork status** to **Received** removes an item from **Awaiting images**. A linked receipt explains that it left the view.
- After a field rename, follow its identity and show the new label. If deleted, request a replacement. If it became a formula, show read-only and retain the unsent edit for copying. Never write a blank value merely because a field was absent from the response.

[Airtable Web API](https://support.airtable.com/articles/6292134965-getting-started-with-airtables-web-api) · [Filtering and ordering](https://support.airtable.com/articles/1941464361-airtable-web-api-using-filterbyformula-or-sort-parameters)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

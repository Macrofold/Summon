# Outlook Mail

A support lead pins one shared mailbox folder while triaging a ticket. A consultant wants to prepare a reply from the client’s assigned mailbox while leaving their personal account alone.

## Set up and summon

Select an Outlook account and **Folder** or **Compose draft**. A shared mailbox is a separate explicit selection requiring delegated access to that mailbox. Compact shows the mailbox address, folder and first returned message or **New draft**. A subject-only view is available when sharing a screen. Expanded and pinned views show individual messages with sender, subject, received time and read status. Opening the detail inside this card leaves mailbox read status alone.

## Work in the card

Select a message for **Reply** or **Reply all**. A composer presents From, To, Cc, subject and editable body. **Save draft to Outlook** and **Send reviewed draft** have distinct effects. Where the sender is delegated, identify the sending identity and any provider-reported on-behalf-of identity. Full HTML formatting and attachments open the saved draft in Outlook. **Use as output** selects the subject or highlighted text from the chosen message. A provider-accepted send displays **Submitted to Outlook**. Delivery and read confirmation require independent provider evidence.

## When the situation changes

Read access to a shared mailbox does not imply Send As or Send on Behalf permission. If send authority is missing, retain permitted draft operations and offer Outlook to review the mailbox settings. A subject match is insufficient to associate two messages. Preserve the selected mailbox, message and recipients when folder contents change. If a draft was already sent or moved in another client, resolve its status before offering another send. Do not retry an uncertain send automatically.

## Acceptance examples

- Compose from `support@company` while signed in as `alex@company`. If delegated send fails, no mail goes from Alex as a fallback.
- A colleague replies while the draft is open. The original target remains visible and recipients do not silently change.

## Maintained records

Proposed behavior for macOS App Store, macOS Direct, and Windows. [Integration catalog](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md).

Provider documentation · [Create, send and process Outlook messages](https://learn.microsoft.com/en-us/graph/outlook-create-send-messages) · [Send a draft](https://learn.microsoft.com/en-us/graph/api/message-send?view=graph-rest-1.0).

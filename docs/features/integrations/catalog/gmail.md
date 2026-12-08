# Gmail

A founder wants only messages labeled `Customer pilots` during calls. A support writer wants to turn a reusable answer into a Gmail draft without sending the wrong version.

## Set up and summon

Bind the card to one mailbox. Choose **Inbox slice** with a label and optional Gmail search expression, or **Compose draft** with optional recipient and subject presets. Show the mailbox address on the tile. Compact lists the first matching thread’s sender, subject and time, or **New draft**. Permit subject-only previews. Explain when Gmail permissions limit searching or displaying bodies, with **Open in Gmail** available separately.

## Work in the card

Expand a thread to examine messages in order. Select an explicit message for **Reply** or **Reply all**. Show From, To, Cc, any Bcc recipients, and subject before submission. Reply all never introduces hidden recipients. Editable draft input can include selected Summon text. **Save draft to Gmail** creates or updates the identified provider draft. **Send** is a separate action on the reviewed draft. Attachments and rich composition hand off to Gmail with the saved draft. Pinning keeps your selected thread in view. **Use as output** offers selected subject or a highlighted plain-text excerpt, never all matching mail. Native message previews use text and do not load remote images or trackers.

## When the situation changes

Opening a thread in Summon leaves read status untouched. Resolve draft ownership by mailbox and draft identity, including when another Gmail client edits or sends it. On conflict keep the local edit for comparison. If the send acknowledgement is lost, show **Check Sent in Gmail**. Show **Submitted to Gmail** after acknowledgement. If the user switches mailboxes midway, keep the draft bound to the original sender and show that address on return.

## Acceptance examples

- Reply to the first of two messages from different people. The displayed recipients derive from the chosen message.
- Save a draft, reopen the card, and change its subject. The same Gmail draft updates once the user confirms.

[Gmail drafts](https://developers.google.com/workspace/gmail/api/guides/drafts) · [Gmail threads](https://developers.google.com/workspace/gmail/api/guides/threads) · [API authorization scopes](https://developers.google.com/workspace/gmail/api/auth/scopes)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

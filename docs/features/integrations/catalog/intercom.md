# Intercom · Handle a live customer conversation

*Proposed native card.*

A founder wants to read one escalated conversation while investigating a customer's report. A support teammate wants to leave a private handoff while keeping the draft customer reply separate. Bind the Intercom workspace and a specific conversation, or a queue filtered to the connected teammate's assignments. Show the workspace on each composer and the customer or participant identity supplied by Intercom.

## In the inbox

Compact mode shows selected conversation, assignee and reported state (open, snoozed or closed). Expanded or pinned mode shows participants, recent parts in conversation order and distinct **Note** and **Reply** actions. Label teammate notes, customer messages and automated messages. If the returned history is incomplete, offer the full conversation in Intercom. Timestamps use the user's display zone while preserving provider ordering. A selection change preserves each draft against its original conversation and audience.

**Add teammate note** previews private context. **Reply to customer** shows the sender identity, the permitted recipients and the exact reply. Open conversations with ambiguous recipients or unsupported channel formats in Intercom for sending. A successful submission shows the confirmed conversation part and author. Show delivery and read receipts only when Intercom supplies those states. **Use as output** allows a selected subject or chosen message excerpt with its author and visibility. Choosing another row never changes an existing output snapshot.

## Acceptance examples

- A conversation is reassigned and leaves the user's queue while a note is open. Keep the draft attached to that conversation, then recheck access before post.
- A customer sends a new message while the user is reviewing their reply. Show the new part before confirming the original text. A closed conversation requiring reopening uses an explicit provider action and never reopens just because a user read it.

[Conversation states and available history](https://developers.intercom.com/docs/references/rest-api/api.intercom.io/conversations/conversation) · [Intercom conversation replies and notes](https://developers.intercom.com/docs/references/rest-api/api.intercom.io/conversations/replyconversation)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

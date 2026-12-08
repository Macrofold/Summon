# Buffer · Put a draft in the correct social account

**Proposed experience** · Native integration.

A founder writes an announcement beside a product demo and saves it for review in the company's Buffer channel. A community manager wants a separate variant for their personal account without accidentally publishing as the company. Bind one Buffer organization and one connected social channel per card. Show the network, account handle and channel name so similarly named profiles stay distinguishable.

## Draft from the workspace

Compact mode offers **Draft for [handle]**. Expand or pin to edit plain text with an optional URL. Explicitly inserted Snippets resolve into a reviewable draft, preserving line breaks. Show any applicable channel length or media requirements before submit when known. The user can keep a device-local draft or choose **Save draft in Buffer**. Preview the exact channel and text before creating a provider draft. The receipt identifies the confirmed new draft and opens it in Buffer where supported. A link-only handoff goes to the chosen Buffer destination.

Scheduling, queueing, posting now, attaching assets and cross-posting use Buffer's own editor. Saving a draft has no scheduled delivery time. A network requiring media for a complete post may accept a text draft where Buffer permits it. If the service rejects the draft, show the returned requirement and keep the text available; do not substitute a different network. **Use as output** may select confirmed draft text, without publishing it.

## Acceptance examples

- Two cards for similarly named personal and brand accounts save independent drafts. Changing the active Profile never reroutes a draft.
- Clicking Save twice submits once. If the result is unknown after a connection interruption, direct the user to that channel's drafts to reconcile before offering a deliberate retry. An unsupported channel still allows local drafting and copying into Buffer.

[Buffer draft-post behavior](https://developers.buffer.com/examples/create-draft-post.html)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

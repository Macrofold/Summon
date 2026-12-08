# Zendesk · Support queue and private handoff

**Proposed experience** · Native integration.

A support engineer finds the latest ticket while inspecting a product issue and leaves the next agent a private diagnosis. A shift lead pins a small view of tickets awaiting engineering. Select a Zendesk account and an accessible saved view or exact ticket. The binding includes the account because ticket numbers repeat across companies.

## Queue and reply

Compact mode shows the selected ticket number, subject and status. Expanding or pinning a view displays its returned ordering. The ticket inspector distinguishes requester-visible comments from internal notes using explicit text and shows the latest available activity. Drafting begins in **Internal note**. A separate **Public reply** action names the audience, including known recipients, and requires reviewing the exact text before sending. Changing audience on a nonempty draft requires confirmation; it never posts or silently reclassifies earlier comments.

Success appends one comment with its confirmed visibility and ticket number. Sending does not also solve or reassign the ticket. Provider triggers may change status or recipients; refresh and show the returned ticket. **Copy ticket link** yields its staff record URL and confers no access. **Use as output** can select subject, number and status. Copying a specific comment requires choosing it with its visibility label.

## Acceptance examples

- The agent starts a public reply while a colleague posts a newer reply. Show the intervening activity and preserve the draft for review before submission.
- A pinned internal note stays internal after a different ticket previously had a public draft. Permission loss or a closed ticket keeps unsent text accessible and opens Zendesk for permitted actions; it never converts a closed-ticket reply into a new follow-up ticket automatically.

[Zendesk ticket updates and collisions](https://developer.zendesk.com/documentation/ticketing/managing-tickets/creating-and-updating-tickets/) · [Comment visibility](https://support.zendesk.com/hc/en-us/articles/4408828489370-Adding-comments-to-tickets)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

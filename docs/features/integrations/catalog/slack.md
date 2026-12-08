# Slack

An on-call developer pins one incident channel beside the logs. A freelance designer keeps a client’s shared channel within reach and can reply to a specific approval thread without opening the rest of Slack.

## Set up and summon

Select the Slack workspace, acting identity and one accessible conversation. Choose **Channel feed** or paste a message link for **Thread**. Compact shows the workspace and channel, latest loaded message excerpt, author, and refresh time. Private and externally shared conversations carry their provider labels. Use **Hide previews** before sharing a screen.

## Work in the card

Expand the feed to read messages in chronological order and open a thread. Pinning preserves the selected channel and reading position. New messages offer **Show new messages** while reading older ones. The composer shows **Post to #channel** or **Reply in thread**, the author identity and the external audience indicator when applicable. Post replies in the thread only. Use a reply permalink for the receipt when Slack supplies it. **Use as output** offers the selected message link or explicitly selected text, excluding surrounding channel history and attachments.

## When the situation changes

When Slack limits channel history or thread replies, show the last read and next permitted refresh. Reading a card never advances Slack’s read marker. Edits and deletions replace prior rendered content on refresh. On archived channels, disable posting. If the app can see the channel but lacks thread-read or posting permissions, retain the working actions and offer **Open thread in Slack**. Channel rename follows the same channel identity.

## Acceptance examples

- Type a reply in an external client thread, then switch workspaces. The draft stays bound to its original workspace and parent message.
- Refresh an incident feed while reading message 15. New items leave the selected row and reading position intact.

[Conversation threads](https://docs.slack.dev/reference/methods/conversations.replies/) · [Posting messages](https://docs.slack.dev/reference/methods/chat.postMessage/) · [History and reply rate limits](https://docs.slack.dev/changelog/2025/05/29/rate-limit-changes-for-non-marketplace-apps/)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

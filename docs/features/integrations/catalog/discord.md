# Discord · A single community channel beside the game

**Proposed experience** · Native integration.

A raid organizer wants the strategy thread visible while playing. A community manager wants the launch channel beside the build they are testing. Bind one server and channel or thread using a Discord link. **Open in Discord** works as a handoff. An optional native read-only feed is available only when the installed Discord app can access that channel and Summon can establish that the signed-in person can read that same history. A bot's broader server access cannot confer access on the viewer.

## Glance and participate

Compact mode names the server and channel and shows the newest accessible message excerpt and author when native access permits. Expanding or pinning shows a chronological slice with visible timestamps and a **Jump to message** action. Newly fetched messages accumulate behind an indicator when the reader is reviewing older history. Joining voice, replying as oneself, reviewing attachments and moderation open the exact location in Discord. The recipe never sends under a bot identity on behalf of the person.

A restricted message-content permission may leave bodies inaccessible. Show **Open channel in Discord** and only metadata authorized for that user. An archived private thread and a permitted channel with zero messages are different states. Direct messages use the Discord client. **Copy message link** copies an explicitly selected accessible message destination. An authorized native card offers a chosen message excerpt or ordinary message link through **Use as output**. If the app’s approved use does not permit reuse, offer the ordinary message link alone. The browser handoff produces no message output.

## Acceptance examples

- The user loses a channel role while a feed is pinned. Clear the affected feed after access loss is known. Switching servers cannot expose the prior channel's content.
- A streamer pins a strategy channel. Summoning, dismissing or refreshing the card never joins voice, posts, or marks a conversation read on the user's behalf.

[Discord messages and channel permissions](https://docs.discord.com/developers/resources/message) · [Message content access](https://docs.discord.com/developers/events/gateway) · [Discord developer policy](https://support-dev.discord.com/hc/en-us/articles/8563934450327-Discord-Developer-Policy)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

# Discord · A single community channel beside the game

*Proposed channel Launcher with conditional native history.*

A raid organizer wants the strategy thread visible while playing. A community manager wants the launch channel beside the build they are testing. Bind one server and channel or thread using a Discord link. **Open in Discord** works as a handoff. Offer native history only when Summon's authorized Discord application can read the channel and establish that the signed-in member can read the same history, including private-thread membership. A pasted link or a bot's broader permissions cannot grant the viewer access.

## Glance and participate

Compact mode names the server and channel and shows the newest accessible message excerpt and author when native access permits. Expanding or pinning shows a chronological slice with visible timestamps and a **Jump to message** action. Newly fetched messages accumulate behind an indicator when the reader is reviewing older history. Joining voice, replying as oneself, reviewing attachments and moderation open the exact location in Discord. The recipe never sends under a bot identity on behalf of the person.

A restricted message-content permission may leave bodies inaccessible. Show **Open channel in Discord** and only metadata authorized for that user. An archived private thread and a permitted channel with zero messages are different states. Direct messages use the Discord client. **Copy message link** copies an explicitly selected accessible message destination. A native card can offer the ordinary message link through **Use as output**. Offer selected message text only when the approved use covers that downstream destination. A Launcher exposes no message output.

## Acceptance examples

- The user loses a channel role while a feed is pinned. Clear the affected feed after access loss is known. Switching servers cannot expose the prior channel's content.
- A streamer pins a strategy channel. Summoning, dismissing or refreshing the card never joins voice, posts, or marks a conversation read on the user's behalf.

[Discord messages and channel permissions](https://docs.discord.com/developers/resources/message) · [Message content access](https://docs.discord.com/developers/events/gateway) · [Discord developer policy](https://support-dev.discord.com/hc/en-us/articles/8563934450327-Discord-Developer-Policy)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

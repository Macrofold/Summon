# Twitch · Check the broadcast the audience can see

**Proposed experience** · Native integration.

A streamer starts recording in OBS and wants an independent answer to “Is my Twitch channel live?” A player wants to check a tournament channel without starting audio over their game. Bind one Twitch channel chosen by its current handle and stable identity. A channel URL alone permits opening Twitch. Native status requires access to Twitch stream information.

## Broadcast status

Compact mode names the channel and displays **Live**, **Offline**, or **Status unknown** with an observation time. A live result can show title, category, reported start time and current viewer count when supplied. Expand or pin for the channel and the individual observed fields. A timer can display elapsed time since a confirmed start. On stale data it is labelled **Last seen live**, with the observation time. A failed query never establishes that a stream ended.

**Watch on Twitch** opens the selected channel. **Open chat** hands off to the provider for sending as the appropriate user, following, subscribing or moderation. Neither pinning nor status refresh loads an audiovisual player, joins chat or starts a broadcast. **Use as output** offers channel, last observed live state, title, category and observation time. Exclude a stale title from an “offline” observation unless explicitly labelled as historical.

## Acceptance examples

- OBS reports recording while Twitch reports offline. Both cards keep their own state, allowing the streamer to diagnose recording versus broadcasting.
- A channel changes its public display name. Keep the original identity and refresh the label. An unknown or deleted channel returns **Channel unavailable** after the access check. An existing channel with a successful result and no active stream returns **Offline**. A link belonging to a different channel requires rebinding.

[Twitch stream and channel API](https://dev.twitch.tv/docs/api/reference/streams) · [Provider playback and chat surfaces](https://dev.twitch.tv/docs/embed/)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

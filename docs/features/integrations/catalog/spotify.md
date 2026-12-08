# Spotify · Focus playlist and playback

*Launcher for general distribution. Conditional native player.*

A writer pins a focus playlist beside a manuscript. Save a user-supplied playlist, album, show or track link and title. **Open in Spotify** hands the destination to Spotify, which owns playback and sign-in. The same button works from the canvas or a pin without a Summon-side Spotify account, metadata request or playback confirmation.

## Native player eligibility

Spotify classifies controlling a background Spotify app through its platform as streaming and restricts commercial streaming integrations. Offer the native player only if Spotify separately authorizes Summon's commercial use and distribution. Development access, a Premium subscription and quota approval alone do not establish that authorization. [Developer terms](https://developer.spotify.com/terms) · [Developer policy](https://developer.spotify.com/policy) · [Quota modes](https://developer.spotify.com/documentation/web-api/concepts/quota-modes)

If authorized, a Premium user chooses a controllable Spotify Connect device. Show the actual playing item and that device beside the saved destination, with Spotify attribution and a provider link for displayed content. **Resume on Headphones** continues the current item. **Play Writing Mix on Headphones** replaces it. **Pause** targets that named device. Show **Pending** until Spotify confirms the resulting device and playback state. The card has no composable output. [Playback controls](https://developer.spotify.com/documentation/web-api/reference/start-a-users-playback)

## Acceptance examples

- Opening the playlist Launcher never promises the playlist started. Summoning or pinning either recipe never starts music.
- If Headphones disappears and the living-room speaker becomes active, withhold the playback command and offer a device choice or the saved link.

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

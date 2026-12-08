# Spotify · Focus playlist and playback

**Proposed experience** · Link handoff or eligible native player control.

A writer wants their usual instrumental playlist beside a manuscript. A gamer wants to pause headphones before joining voice chat without sending music to the living-room speaker. One card binds a chosen Spotify playlist, album, show or track link. A link alone enables **Open in Spotify**. The separate native control recipe requires eligible Spotify API access for the distributed product, a Premium account and a controllable Spotify Connect device. Opening the saved link remains available without those prerequisites.

## On the canvas

Show the saved destination and **Open in Spotify**. With eligible playback access, add the current item, artist or show, named device and Play or Pause as appropriate. Show artwork with Spotify attribution when available. In the expanded or pinned view, put the actual playing item above the saved destination when they differ. Label actions **Resume on Headphones** and **Play Writing Mix on Headphones** so resuming an audiobook and replacing it with a playlist are distinct decisions. Selecting another device requires an explicit choice. The card carries no audio stream of its own.

## Actions and outcomes

Opening a destination hands off to Spotify. Opening the HUD, pinning, or resolving a reference never starts playback. After a playback request, show pending until the player reports its state. If the device disappears, loses control privileges, or the account lacks eligibility, keep the link available. An empty playback state says **Open Spotify and select a device**. A user can copy the saved Spotify link. This recipe has no composable output.

## Acceptance examples

- With the laptop paused and a speaker active, an unavailable headphone target never redirects a command to the speaker.
- With only a playlist URL configured, reopening the card offers that playlist even after a different track played elsewhere. Provider approval for distributed native controls is a release dependency.

[Spotify playback](https://developer.spotify.com/documentation/web-api/reference/start-a-users-playback) · [Quota modes](https://developer.spotify.com/documentation/web-api/concepts/quota-modes) · [Developer policy](https://developer.spotify.com/policy)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

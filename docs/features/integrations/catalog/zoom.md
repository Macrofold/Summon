# Zoom

A team lead starts their next hosted review from the canvas. A contractor joins a client’s call from the same layout without ever receiving the client’s host controls.

## Set up and summon

**Hosted meetings** connects the user’s Zoom account and lists the meetings it can enumerate. A separate **Join link** card accepts the participant link of an invitation. Google Calendar and Outlook Calendar can also route individual occurrences directly to Zoom. A compact hosted tile shows the next scheduled occurrence, local time and **Start in Zoom** only when host authority is verified. A participant tile says **Join in Zoom**. Overlapping meetings require choosing a row.

## Work in the card

Expanded or pinned, the user sees scheduled occurrences with their source and account. Resolve host launch authority at action time. **Start in Zoom** hands the host link directly to Zoom. **Join in Zoom** passes the participant invitation. The provider handles sign-in, passcodes, waiting rooms, lobby and camera settings. Both report **Opened in Zoom** once the handoff succeeds. On the native hosted-meetings card, **Use as output** can select title/time. The join-link Launcher has no composable output. Copying a participant invitation with a passcode requires a separate explicit **Copy invite link** action. Host launch links never appear in the clipboard, history, exports, synced configuration, or composition.

## When the situation changes

A participant invitation pasted into a card never acquires host rights through its meeting number or organizer name. Refuse to save pasted host launch URLs and prompt for a participant link or a connected host account. If a host launch link expires, request a fresh authorized launch on the next Start. A cancellation disables launching the canceled occurrence. If the app is unavailable, offer Zoom’s supported web flow where the host enables it.

## Acceptance examples

- A host and guest save the same meeting. Only the authorized host sees Start. Both see their own acting identity.
- Dismiss a waiting-room window after the handoff. Summon displays no claim of admission or live recording.

## Maintained records

Proposed behavior for macOS App Store, macOS Direct, and Windows. [Integration catalog](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md).

Provider documentation · [Zoom Meetings API, host and participant launch URLs](https://developers.zoom.us/docs/api/meetings/).

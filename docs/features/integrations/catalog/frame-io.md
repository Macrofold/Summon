# Frame.io · Review notes for this cut

**Proposed experience** · Native integration.

A video editor wants the client's exact note beside the timeline in their editor. A producer reviewing a trailer wants to leave feedback on the right cut while keeping their scratch notes visible. Bind a Frame.io account, workspace and specific file version. The card always identifies the cut and version under review. When a newer version appears, offer **Switch version** and keep the original visible until chosen.

## Notes beside the timeline

Compact mode displays the selected note with its author and position, or **No comments** for an accessible file with none. Expanded or pinned mode lists comments by media position, displaying untimed comments separately and using creation order to break ties. A single-frame comment shows its exact frame. Display timecode only where the file metadata specifies enough timing information to convert it correctly, including drop-frame treatment. A reference to frame 121 never becomes “121 seconds.”

**Copy selected note** produces the version label, position and note text. This same selected note is eligible for **Use as output** if the account can still read it. **Open in Frame.io** hands off to the specific file for playback, drawing, replies and review decisions. **Add comment** accepts text, a confirmed file version, and optionally a frame within that file. Show the author and audience context before posting. A provider or account without native comment access uses the file or review-page handoff.

## Acceptance examples

- The editor opens version 3 while a draft is targeted at version 2. Keep the draft on version 2 until the user explicitly retargets and confirms its frame for version 3.
- An invitation grants playback but restricts commenting. Show the permitted review surface, disable native posting, and keep the draft for copying. A posted comment appears once even if the user refreshes before acknowledgment.

[Frame.io V4 file and comment behaviors](https://developer.adobe.com/frameio/guides/Migration/)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

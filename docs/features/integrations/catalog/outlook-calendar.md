# Outlook Calendar

A project manager needs a one-click doorway into a client’s Teams meeting. An assistant checks a shared executive calendar alongside their own before proposing a time.

## Set up and summon

Choose a Microsoft account, calendars accessible to that account, and a display time zone. **Agenda** shows the current local day. **Next meeting** shows ongoing timed events followed by upcoming timed events that day. Compact shows calendar identity, subject if disclosed, time, and a labeled **Join in Teams** or other provider action only when a recognized conference is provided. Choosing between overlapping meetings always shows the organizer and source calendar when visible.

## Work in the card

Expand or pin the agenda to view timed occurrences and a distinct all-day section. Respect the source calendar for all-day dates. Display time zones explicitly when they differ. Shared and delegated calendars keep their own permissions and labels. Opening the selected occurrence hands scheduling to Outlook. Join goes to the provider’s pre-join experience. Do not derive host rights from being an assistant or delegate. **Use as output** offers the selected subject, start/end with zone or an access-controlled event link. A free/busy-only block outputs **Busy** and times.

## When the situation changes

A rearranged occurrence uses its exception date and conference data. Declined or canceled events do not become next-join actions. If an invite has no online meeting but lists a physical room, show its permitted location alongside **Open event**. A meeting invite with no authoritative conferencing metadata can show a manually opened URL from the event detail, never an inferred host action. A denied shared calendar is reported independently so the user’s accessible calendar still works.

## Acceptance examples

- The executive’s private appointment appears as **Busy** and cannot expose its subject or conference details through composition.
- A Teams meeting moves across a daylight-saving transition. Recompute its displayed local date/time from the occurrence. The join action continues to target that occurrence.

## Maintained records

Proposed behavior for macOS App Store, macOS Direct, and Windows. [Integration catalog](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md).

Provider documentation · [Outlook calendar view](https://learn.microsoft.com/en-us/graph/api/user-list-calendarview) · [Online meeting details in Outlook](https://learn.microsoft.com/en-us/graph/outlook-calendar-online-meetings).

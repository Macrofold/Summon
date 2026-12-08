# Outlook Calendar

A project manager needs a one-click doorway into a client’s Teams meeting. An assistant checks a shared executive calendar alongside their own before proposing a time.

## Set up and summon

Choose a Microsoft account, authorized calendars and display time zone. **Agenda** opens the current local day. **Next meeting** shows the first eligible timed occurrence that day, with subject and time where disclosed. An assistant can include a delegated calendar without gaining host rights. Shared and personal calendars retain separate permission and source labels. [Agenda rules](upcoming-meetings.md#agenda-rules) govern overlaps, recurrence exceptions, all-day entries and free/busy holds.

## Work in the card

Expand or pin to inspect occurrences. Show organizer and source when choosing between competing invitations. **Join in Teams** or another identified provider opens that occurrence’s conference. **Open in Outlook** opens the event for scheduling or for a manually supplied link in its details. **Use as output** offers the permitted subject, start/end with zone or ordinary authenticated event link. A free/busy-only block produces **Busy** and times only. If the shared calendar becomes inaccessible, its private entries disappear and the personal calendar can still be used with a **Partial** label.

## Acceptance examples

- The executive’s private appointment appears as **Busy** and cannot expose its subject or conference details through composition.
- A Teams meeting moves across a daylight-saving transition. Recompute its displayed local date/time from the occurrence. The join action continues to target that occurrence.

[Outlook calendar view](https://learn.microsoft.com/en-us/graph/api/user-list-calendarview) · [Online meeting details in Outlook](https://learn.microsoft.com/en-us/graph/outlook-calendar-online-meetings)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

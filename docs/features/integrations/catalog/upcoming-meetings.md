# Upcoming meetings across calendars

A seller wants one reliable **Join** button beside a pinned talk track. A leader wants to see two conflicting commitments before choosing a room. This optional native recipe combines authorized calendar sources. Calendar, Zoom, Meet and recorder cards can each stand alone.

## Build the agenda

Select one or more Google or Outlook calendars, or any authorized calendars on this Mac. The combined view defaults to the rest of today plus tomorrow in device time. Expand to select another date. Show the source account and calendar for every entry.

### Agenda rules

The combined card and individual calendar cards use the same rules for eligible occurrences, conflicts and guest links:

- Display timed occurrences in start order and all-day entries separately on their source calendar dates. An exception overrides the series time and conferencing details. Known cancellations and declined invitations are excluded from the next meeting.
- Show an ongoing timed event first, otherwise the earliest upcoming event within the selected range. Multiple ongoing events or a tie for the next start time show **Choose meeting**. Later overlaps remain visible in the agenda. A selected row stays selected as time passes.
- Combine cross-calendar copies only when a common event identity (and original occurrence start for a series), current time, visible details and conference destination agree. Keep the underlying calendar labels. Different rooms, ambiguous identity and mismatched access remain separate. A free/busy block shows only **Busy** and times.
- A provider-identified participant link on a selected occurrence is a guest handoff. Several supported join methods get a chooser. With no conference, show its location if visible or **Open event**. An arbitrary link in the description can be opened in the event itself.

## In the moment

The guest handoff follows the same freshness rule on every calendar card. Pin the next meeting or the expanded day. A unique meeting with one known participant link offers **Join** directly, including on reopening the HUD. Show the time it was last checked. If refresh fails, keep an authorized previously loaded link on that specific occurrence with the offline or stale label and offer **Refresh**. Known cancellation, revoked access or an expired credential disables this action. If another calendar failed, label the list **Partial**. The compact face offers **Choose meeting** so an incomplete list cannot pick the room for the user.

**Open event** opens the selected occurrence in its calendar. **Start as host** belongs to Zoom’s verified host action. **Open recorder** launches the selected provider separately. **Use as output** offers the selected title, start/end with zone and calendar label where permitted. Guest links, dial-in credentials and attendee lists stay out of composition.

## Worked checks

- A recurring call moves from 11:00 to 11:30 across a daylight-saving transition. The next refresh shows the changed occurrence once at its correct local time. A duplicate invitation on another calendar with a conflicting time remains visible for resolution.
- An inaccessible work calendar and a healthy family calendar are both selected. Mark the agenda **Partial · work calendar unavailable**. Preserve the healthy list, but the user first chooses its specific event before opening a room. A failed source cannot establish an empty day.

[Google Calendar](google-calendar.md) · [Outlook Calendar](outlook-calendar.md) · [Apple Calendar](apple-calendar.md) · [Zoom](zoom.md) · [Granola](granola.md)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

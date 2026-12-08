# Apple Calendar

A parent with school and work schedules already on the Mac wants to glance at both without authorizing a second Google account. A consultant wants the next appointment visible while finishing a presentation offline.

## Set up and summon

On either macOS edition, choose **Agenda on this Mac**. Reading events requires Apple’s full Calendar access grant. Explain it on Connect, then let the user select calendars grouped by source account. This recipe only reads those calendars. Default to the current day and system time zone. The face shows the next eligible timed event. [Agenda rules](upcoming-meetings.md#agenda-rules) govern conflicts, all-day entries, guest links and occurrence selection.

## Work in the card

Expand or pin to see calendar labels and times. A recognized conference URL attached to the event opens its provider. Show other event URLs as **Open link** with their host name. **Use as output** offers title, displayed start/end with zone, and permitted location. Changes to the event go to Calendar. The timestamp measures the last read from the Mac’s calendar store. Apple and the account provider control when remote changes reach it.

## When the situation changes

If access is denied, provide **Open Calendar** and a route to the Mac’s permission settings. A calendar removed or renamed cannot be rebound by an identical title. On Windows keep the card configuration inactive and explain that it was bound to a Mac calendar. Offer a separate iCloud Calendar browser action where the user has iCloud data, or a separate Google/Outlook recipe for the actual originating service. A Mac-only calendar has no equivalent web data by default.

## Acceptance examples

- Two accounts have `Family`. Selecting one never reveals events from the other, even if their names later change.
- Read yesterday’s locally stored agenda on a disconnected Mac. Report the local read and do not claim remote freshness.

[Apple calendar access](https://developer.apple.com/documentation/eventkit/accessing-the-event-store) · [Calendar on iCloud.com](https://support.apple.com/en-euro/guide/icloud/mmd67283e4/icloud)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

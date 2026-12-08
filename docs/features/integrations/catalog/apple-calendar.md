# Apple Calendar

A parent with school and work schedules already on the Mac wants to glance at both without authorizing a second Google account. A consultant wants the next appointment visible while finishing a presentation offline.

## Set up and summon

On macOS App Store or Direct, choose **Agenda on this Mac**. Explain that Apple requires full Calendar access to read events. Summon uses the selected calendars for this read-only recipe. Request the OS grant only after the user chooses Connect. Group calendars by account/source, with an explicit selection for each calendar. Default to the system time zone and current local day. Compact shows the next ongoing or upcoming timed event, or **Choose meeting** on a tie.

## Work in the card

Expand or pin to see timed events sorted chronologically, with a separate all-day section and source calendar labels. A supported conference URL attached to the event offers a provider-labeled open action. For an ambiguous URL show **Open link** with the host name. Only event title, displayed start/end with zone, and permitted location are eligible for **Use as output**. Changes and recurring-series edits go to Calendar. Dates come from the selected occurrence, including individual exceptions. The timestamp reports when Summon last read the Mac’s calendar store. Remote synchronization is controlled by the account on that device.

## When the situation changes

If access is denied, provide **Open Calendar** and a route to the Mac’s permission settings. A calendar removed or renamed cannot be rebound by an identical title. On Windows keep the card configuration inactive and explain that it was bound to a Mac calendar. Offer a separate iCloud Calendar browser action where the user has iCloud data, or a separate Google/Outlook recipe for the actual originating service. A Mac-only calendar has no equivalent web data by default.

## Acceptance examples

- Two accounts have `Family`. Selecting one never reveals events from the other, even if their names later change.
- Read yesterday’s locally stored agenda on a disconnected Mac. Report the local read and do not claim remote freshness.

## Maintained records

Proposed behavior for macOS App Store, macOS Direct, and Windows. [Integration catalog](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md).

Provider documentation · [Apple calendar access](https://developer.apple.com/documentation/eventkit/accessing-the-event-store) · [Calendar on iCloud.com](https://support.apple.com/en-euro/guide/icloud/mmd67283e4/icloud).

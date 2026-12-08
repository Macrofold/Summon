# Apple Reminders

A parent adds something to a shared grocery list while a recipe is on screen. A freelancer checks off one promised deliverable while reading the client’s email and keeps the rest of their personal lists out of view.

## Set up and summon

On either macOS edition, choose a Reminders list from an explicitly authorized account on this Mac. Explain the system’s full Reminders permission before prompting. Pick **Open tasks** or **Capture to list**. Optional due filter is **Any**, **Due today**, or **Overdue**. Compact shows the list name with account identity, the next matching incomplete reminder and its due date if present, or **Add reminder**. Shared lists identify their shared status when available.

## Work in the card

Expand or pin to see overdue items, other dated items in due order, then undated items, breaking ties by title and stable identity. **Add reminder** takes a required title, optional notes, and either a date only or a date/time with a displayed zone. A blank date remains undated. Preview the list before saving. **Complete** marks precisely the selected reminder complete in that list. For a repeating reminder, report the completion of this occurrence and let Reminders provide the next one. **Use as output** selects a title or deliberately chosen title/due date from displayed items.

## When the situation changes

A date-only reminder becomes overdue after the local date ends. A timed reminder is overdue after its due instant. If another device completes or deletes the selected task, refresh its state before submitting. A revoked permission disables reading and changes. A read-only list may still be inspected. On Windows preserve the card shell and offer a separately confirmed iCloud Reminders window for an iCloud list. Reminders stored solely on a particular Mac cannot be recovered through a browser.

## Acceptance examples

- Add `Bring permission form` due Friday with no time. The card never creates a midnight alarm.
- Complete this week’s recurring handoff. The receipt references that occurrence. The next occurrence is shown only if returned by Reminders.

## Maintained records

Proposed behavior for macOS App Store, macOS Direct, and Windows. [Integration catalog](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md).

Provider documentation · [Event and reminder access](https://developer.apple.com/documentation/eventkit/ekeventstore) · [Reminder fields](https://developer.apple.com/documentation/eventkit/ekreminder) · [Reminders and iCloud](https://support.apple.com/guide/icloud/set-up-reminders-mmbf52194b5a/icloud).

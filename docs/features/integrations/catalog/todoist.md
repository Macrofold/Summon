# Todoist · Capture and finish the next task

**Proposed experience** · Native integration.

A parent can capture a school errand from an email and return to the message. A consultant can finish today's weekly invoice reminder from a pinned list and see when Todoist schedules the next occurrence. Pick the Todoist account, a destination project for capture, and a view of incomplete tasks in that project. Optional section and assignee narrow the list. Show the destination beside the input even when the view hides tasks for someone else.

The due filter has three choices. **All** includes undated tasks. **Today** includes tasks due on the current local date. **Overdue** includes incomplete tasks whose due instant has passed or whose date-only due date is before today in the account time zone.

## Capture and focus

Compact mode shows the quick-add field, first due item and its date. Expanding or pinning adds the filtered queue, project breadcrumb, priority and a separate date control. Sort overdue first, then due date and time, then undated tasks in Todoist order. An entered title stays literal. Changing the due date is explicit, with local date, time and zone where supplied. Preserve all-day dates. A deadline and a due date retain their separate labels when both exist.

**Add** creates one task at the displayed destination. Show the resulting title and link even if it falls outside the filter. **Complete** closes the selected occurrence. Confirm the returned state before removing a row. For recurring tasks show the next due date when Todoist provides it. Opening subtasks, rearranging recurrence rules, or changing project permissions hands off to Todoist. **Use as output** offers the selected title, due date and link. The user previews the exact fields before capturing them.

## Acceptance examples

- An undated errand added from an overdue-only view gets a creation receipt that opens the task.
- Completing Friday's repeating task on Monday reflects Todoist's computed next date. If another device already completed the displayed occurrence, refresh that task and ask before acting on a newly scheduled occurrence.

[Todoist tasks, completion and due dates](https://developer.todoist.com/api/v1/)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

# Asana · Project handoffs beside a deliverable

**Proposed experience** · Native integration.

A producer reviewing a storyboard sees which handoffs are waiting in **Ready for review**. A designer creating a revision can assign follow-up work before leaving the design app. Bind an Asana workspace, project and optional section. An optional **Assigned to me** filter controls the queue. Quick capture always names the selected project and the section where the new task will appear.

## Canvas and detail

Show the first unfinished task in the bound section's provider order, its assignee, due date and a **New task** control. Expanding or pinning reveals the section's remaining tasks, including unassigned rows and milestones labelled as such. Selecting a row reveals description, assignee and the memberships visible to this account. A task belonging to multiple projects appears once in this queue. Show a task's current assignee separately from the person viewing it.

Create requires a title and target, with optional notes, assignee and due date. Show resulting task link after acknowledgment. A selected regular task can be completed with an explicit **Complete task** control. If it belongs to several visible projects, explain that completion applies to the task everywhere. More complex approvals and changes to project membership open the task in Asana. **Copy task summary** returns the selected title, assignee, due date and link, omitting missing fields. Those same fields are eligible for **Use as output**.

## Acceptance examples

- Capturing a task for Lee from a **My work** filter leaves a linked receipt after it disappears from the filtered list.
- If the project is archived or the section deleted while a draft is open, retain the draft and require the user to select a valid destination. Removing the section filter never moves an existing task.

[Asana task creation](https://developers.asana.com/reference/createtask) · [Task project memberships](https://developers.asana.com/reference/addprojectfortask)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

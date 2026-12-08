# Toggl Track · Bill the work you actually started

**Proposed experience** · Native integration.

A freelancer switches from one client mockup to another and needs a timer beside the artwork. A consultant wants to see which account is being billed before taking a call. Bind a Toggl account and workspace, then choose a project or explicit **No project**. An optional description template and tags are inputs for a new entry. The card always distinguishes the saved preset from the entry currently running on that account.

## Read the clock

In compact mode show the active entry's description, project and elapsed time, or **No timer running** with **Start**. In expanded or pinned mode show the intended next entry, actual start timestamp and controls for the selected workspace. Elapsed display advances locally from the last confirmed start and shows stale status when disconnected. Billing totals belong to Toggl. This card does not infer active work from app switches or stop timing when the HUD closes.

**Start** previews workspace, project and description. If another entry is running, present its name and **Stop that entry and start this one**. Dismissing keeps it running. **Stop** targets the identified entry, then shows the confirmed duration. If stopping succeeded and starting failed, show the stopped receipt and the unsent new entry independently. **Use as output** can select the confirmed description, project, start time and duration, marked running where applicable.

## Acceptance examples

- A second card sees the same running entry. Reopening that card or starting an identical already-running entry does not create a duplicate.
- If a colleague or mobile device changes the timer, refresh before stopping or switching. An unreachable provider shows an unconfirmed state and never backfills time automatically.

[Toggl running entries, start and stop](https://engineering.toggl.com/docs/api/time_entries/)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

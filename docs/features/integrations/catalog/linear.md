# Linear

An engineer sees a UI defect while running a build. They can file it under the right team without losing the reproduction. On support rotation the same engineer pins a personal triage queue and claims one issue while keeping the customer's message visible.

## Set up and summon

Choose a Linear workspace and team, then **Issue**, **Queue**, or **Capture**. Issue takes an issue link or identifier within that workspace. Queue takes assignee, status and an optional project, defaulting to the connected user’s unfinished issues in the chosen team. Capture saves a team and optional project as proposed destinations. The compact face shows the issue key and title, the first queued issue and loaded count, or **New issue** respectively.

## Work in the card

Expand a queue to select a row and inspect description, state and assignee. In Issue or Queue, **Change state**, **Assign to me**, and **Comment** identify the issue and acting account before committing. Capture opens a title and optional description with a visible team. Formatted context from another card enters as an editable draft. Success returns the actual issue key and opens the saved issue detail inside the card. Pinning keeps that selection while the queue changes. **Use as output** offers the selected issue’s key, title, URL, or a chosen description excerpt.

## When the situation changes

State choices belong to the issue’s current team. If an issue moves teams or changes state during review, reload its identity and available transitions before resubmitting. Completing the last matching issue leaves its receipt accessible above the empty queue. An archived project or inaccessible private team blocks capture and retains the entered text.

## Acceptance examples

- File `Keyboard overlap` in Mobile, then change the queue filter to Web. The receipt still links to the Mobile issue.
- While triaging a queue, another person takes the issue. Show the current assignee and require a new choice before replacing them.

## Maintained records

Proposed behavior for macOS App Store, macOS Direct, and Windows. [Integration catalog](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md).

Provider documentation · [Linear API and webhooks](https://linear.app/docs/api-and-webhooks).

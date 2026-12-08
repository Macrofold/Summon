# Saved task layouts

**Proposed post-MVP behavior for desktop.** A [Profile](profiles-and-master-list.md) is a named workspace. Use it to save where tools go **and which views of those tools belong to a recurring activity**. A producer can keep the same rundown, clock and crew chat for a whole show. A reviewer can work through ten pull requests using one queue and one arrangement.

## Set up once

Start with the current Profile or choose individual cards or a complete layout from the [Card Library](../integrations/role-library.md). Arrange Summon cards on its existing canvas. For an outside tool, add the exact URL, installed-app destination or supported resource from the tool the user chose. Only explicitly added destinations belong to the arrangement. Card positions, sizes and stacking order persist with the Profile under the usual canvas rules.

| What a card displays | Example | What is saved |
| --- | --- | --- |
| A fixed resource or view | The team’s escalation channel, the queue of reviews assigned to me, a reusable checklist | Its chosen account binding on this device, safe configuration under the card’s transfer rules, and its position. A queue keeps its filter as rows change. |
| A view that follows a selection | Checks for the selected PR’s head commit, the selected incident’s channel, tracking for a particular shipment | The kind of input it accepts and how to find the intended resource. Show which cards will follow before enabling it. Choosing an ordinary queue row opens its usual details unless the user has assigned the queue to drive this layout. |
| An explicit comparison | Hold the failing build while selecting the candidate fix | **Keep this item** freezes the identity of this view and displays its ID or version and a **Follow again** action. Data for that identity can still refresh. Pinning controls window placement independently. |

All-fixed layouts open directly. For example, a consultant can keep a fixed desk for each long-running engagement with its own project channel, brief and reporting window. The layouts stay useful even if no service exposes a record lookup. A Profile that follows work has one workspace selector. Label it **Choose incident**, **Choose review** or another label that names the job. The queue, a pasted canonical link, or an explicit **Open in workspace** handoff from a supported tool can supply the selection. Show the source and account before using an ambiguous identifier such as “42”. Opening or focusing Chrome, copying text, or receiving an alert never silently selects a different customer, build or incident.

## Changing the work on the desk

Each follower uses its authorized account and a provider link, a correctly typed parameter or an explicit user mapping. Show the source in details. A mapping defaults to this case. A broader choice names its scope, such as **this service in production**. A Retool lookup configured for customer IDs accepts the ticket’s verified customer ID. Substituting the ticket number or inferring an account from a company name can open the wrong record. A cross-origin handoff previews its destination and outgoing fields before sending. A signed-in browser page supplies no structured fields.

| On selection | Required result |
| --- | --- |
| Exactly one authorized match | Show the new identity immediately. Choosing a record deliberately opens the visible native read views configured to follow it. Those views can load once under their existing permissions. Hidden and paused feeds retain their refresh rules. A parameterized query shows the proposed input and waits for **Run**. Ignore late results for the previous selection. |
| Several or zero matches | Show **Choose…** with disambiguating details for permitted candidates, or **Add link / Open source** when supported. Leave the affected slot empty and keep the rest of the desk usable. |
| Another item has unfinished work | Save the native draft against its original account, item and audience. If switching would discard work, settle that choice before changing the workspace selection. **Stay** leaves the whole desk on the prior case. Pending submissions and their outcomes remain with their original items. |
| A Browser view or outside app is open | Update the intended destination. Label a still-open page with the item it was opened for. If navigation is cancelled, keep that label and offer the new destination. An OS handoff confirms only that the request was accepted. |
| A source disappears, is offline, or denies access | Show the affected card’s state and recovery in place. Apply its ordinary freshness and revocation rules. Other views retain their own identities. Never substitute another account or display a previous case’s answer under the new one. |

On a committed switch, update the selector and all following native cards together across the workspace, overlay and pins. An unresolved follower shows the new identity and its own loading or empty state. Fixed and deliberately held views keep their original labels. Selection never posts, runs a Macro or replaces a chosen `@` snapshot. Identify any older snapshot by its source item. A shared Checklist keeps its reusable steps across cases. Save case notes against the ticket or a case-specific document. [Output selection](../integrations/composition-and-actions.md)

## Open, leave and resume

**Open workspace window** shows the named Profile in a normal, resizable OS window. It can stay beside the host app for a shift. Summon and Hold-to-Peek continue to use the overlay’s active Profile. Changing foreground apps, displays or overlay Profiles cannot switch an open workspace window.

| User action | What happens |
| --- | --- |
| Open or change a workspace | Focus its existing window if one is open. Otherwise open it, or reuse the current window if the user explicitly switched that window to a different Profile. Edits and selections are shared with any overlay showing the same Profile. |
| Switch or dismiss the overlay | Close its transient controls and minimize its expanded Browser views. Leave surfaces owned by the workspace window, pins and external apps in place. Opening an already-live detail or editor focuses its owner. |
| Switch, minimize or close the workspace window | Switching minimizes its outgoing Browser sessions without terminating them. Minimize counts as hidden for refresh. Escape at the window’s root leaves it open. Close saves the Profile and drafts and leaves independent pins, external apps and running activities under their usual lifecycle. Deleting the Profile closes its workspace window. |
| Copy from the workspace window | Copy from the window’s Profile and keep the window open. Never paste into a previously focused app. The [overlay’s return-and-paste behavior](../cards/snippet-cards-and-composition.md#62-copy-feedback--auto-paste-lifecycle) belongs to that overlay invocation. |
| Keep a card above other apps | Use the existing [tear-off pin](tear-off-pinning-and-hold-to-peek.md), subject to the global six-pin limit. The pin keeps its source Profile. A following card still follows unless held. **Pin this PR** or **Pin this incident** fixes the pin to that item. Restoring such a pin requires its exact local target or **Choose item**. Unpin returns to the card’s prior mode. Pinning the queue retains its filter. |

Opening a board never starts a build, joins a meeting, records or broadcasts. An explicit open can resume an opted-in visible feed under the [refresh rules](../integrations/card-behavior.md). Background restore, Peek and automatic Profile switching cannot initiate reads. After quit, live feeds wait for **Resume live**. **Refresh** reads once. On a smaller or missing display, [fit the canvas](spatial-canvas-and-layout.md) without overwriting its saved positions.

**Returning to a case.** Within an app session, reopening a Profile restores its selection. Returning to an incident brings back the chosen absolute chart interval. A relative “last 15 minutes” advances with time. **Clear selection** empties followers and releases temporary comparisons after the draft check. An explicit single-item pin stays on its item. A workspace with no selected record shows its queue or chooser. Fixed tools stay in place.

Quit clears transient selections, temporary comparisons and ordinary read results. **Remember this item on this device** keeps one qualified reference and its explicit view parameters for this Profile across launches, where the provider permits. Restore its labeled shell and recheck access before fetching. A temporary selection leaves that remembered item in place until explicitly replaced or forgotten. Drafts remain available under their original records.

## Web views and other apps

- **Open a particular view.** An exact URL can identify a frame, build, filter or time range. A generic URL opens the site. An embedded page owns its sign-in, scroll and forms. An external handler receives a destination through **Open in…**. If it cannot identify an existing window, indicate that it may open another.
- **Open several together.** **Open linked views** opens the selected navigation destinations in one action. To include fixed links when deliberately opening the workspace, review and opt into that exact set on this device. Import, restore or a changed destination requires a fresh choice. Commands, meeting joins and recording controls keep their own actions. Review any new fields sent across origins. Show which handoffs the OS accepted and retry only selected failures. Preview and automatic switching never launch links.
- **Position eligible external windows.** Proposed separately for editions that support it. With **Arrange linked windows**, select the windows, preview their intended placements, then apply. Two Slack windows require a choice unless the registered one is identifiable. If a display is missing or placement is denied, offer **Open** and preserve the intended geometry. For a missing document, offer **Locate**. Leave unrelated windows untouched and keep outside windows in place on dismissal. [Supported surfaces](../integrations/web-and-app-surfaces.md)

## Sharing and portability

A template can carry geometry, safe configuration and a prompt to connect an incident queue. Credentials, customer-specific mappings, remembered items, comparisons, drafts and monitor assignments stay on the originating device. Recipients choose their own accounts and missing links. A provider’s web sign-in is independent of its native connection. Notes inside a shared workspace window are visible to its audience. Detached pins retain their own **Hide from Screen Share** setting. [Connection and transfer rules](../integrations/connections-and-data.md)

## Decisions and evaluation

| Item | Status | Decision criterion |
| --- | --- | --- |
| Persistent desktop window and one selection across tools | Proposed for workflow validation | Compare a prepared layout against the participant’s already configured desk. Count setup, time to the correct action, wrong-resource errors and return after interruption. [Research and test cases](../../research/task-workspaces.md) |
| Placement of external app windows | Open, beyond the first comparison | Consider it only where supported on the named OS and edition, when opening the correct destination still leaves a recurring manual placement problem. Include single-display users and fallback when the chosen app cannot reveal an exact resource. |

## Maintained records

[Workspace feature index](README.md) · [Integration behavior](../integrations/README.md) · [Cases across professions](../integrations/workspace-examples.md) · [Delivery tracker](../../maintainers/integration-cards.md)

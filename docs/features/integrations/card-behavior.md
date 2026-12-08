# Using an integration card

This specification defines proposed desktop behavior. A recipe tells Summon which service, scoped view and actions the user wants to keep in reach. A card is one configured instance. Two Slack cards can point to different channels, accounts or customers and occupy different corners of the same Profile.

## Create a card

1. **+ New → Integrations** opens the integration recipes in the proposed [Card Library](role-library.md). The main picker keeps its existing type order. A matching service or job such as “Slack” or “join meeting” can show recipes in a separate results group. Within it, sort by service and then recipe name. The installed edition lists shipped actions only. A supported **Open in…** shortcut may appear even when a native feed is unavailable. Show the action the user will actually get.
2. A recipe shows its provider name and logo, a local example, primary action, card type and any account or plan requirement. Browsing, hovering and changing themes make no provider requests. All roles can use the same recipes.
3. Choose an account and resource, enter a destination, or select **Set up later**. Check existing Profile capacity before requesting access. If capacity changes during setup, preserve the draft. **Add card** creates one card in the current Profile. Cancelling before Add creates none. An account the user explicitly connected remains in Settings.
4. Feeds, forms, controls and query results use the proposed **Integration** type. Web apps and embeds use **Browser**, external shortcuts use **Launcher**, and model recipes use **AI Task** or a supported **AI Quick Chat**. A native card can also open its provider. Creating a different card type leaves the original card and its references intact.

## What stays under your fingertips

| Surface or action | User-visible behavior |
| --- | --- |
| Compact canvas face | Card title, service label, scoped target, the recipe's most useful fact or first row, and one prominent action. Show time/account/environment when confusion could change the meaning of a value or send an action to the wrong place. The header opens details. Clicking empty body space inspects. Only a labeled action can send, record, modify or launch. |
| Expand | Opens the selected item in a resizable detail surface with full source identity, as-of time, filters, recovery and supported actions. Back returns to the same filter, item and scroll position. Narrow widths collapse secondary controls to a labeled menu. Truncated titles can be read in full by keyboard or pointer. |
| Pin | Tear off the same interactive surface. The canvas slot focuses the existing pin. A pin keeps its source Profile and account when another Profile becomes active. The global six-pin limit, opacity, click-through and unpin behavior apply. A visible pin may use its device-local refresh choice. Restore its shell according to the feed rules below. |
| Hold-to-Peek | Uses the last available local view, with freshness visible. Peek, automatic Profile changes and moving a card never initiate or resume reads. Normal summon can resume an already authorized visible feed as defined below. A click or Tab can promote Peek under the existing focus rules. Hover, Peek alone and screen wake cannot perform an action. |
| Quick-Jump, Master List and zones | Match card title, description, provider and recipe name locally. Private message text, query rows and meeting transcripts stay out of global search. Locate and Pin retain their usual meanings. Activating a native Integration search result inspects it. An active selection stays anchored by identity when rows update. |
| Duplicate, move, remove | Duplicate copies configuration into a separate card. It starts with no snapshot, active subscription, draft or pending action. Reuse the verified local binding only for a duplicate in the same Profile on that device. Copying into another Profile asks for a binding there. Removing a card deletes its device-local content after normal backlink/draft checks. It never deletes a provider object, signs out another card or reverses an external action. |

Use Summon’s [accessibility, theme and responsiveness requirements](../platform/accessibility-and-performance.md). The overlay meets its under-150-ms summon target without waiting on providers. Announce a requested result once. Keep changing feed counts out of the screen reader’s focus while the user is reading. Restore focus to the prior app on dismiss unless the user deliberately opened another app.

## Reads, freshness and feeds

**Manual is the default.** Opening a native read view can load it. Showing its face on the board presents the last local result or **Load**. Run a parameterized query only through its explicit Run action. A successful zero-row read shows the empty state; an unconfigured or unread card shows **Connect** or **Load**.

A feed may offer **Refresh while visible**, enabled per card on this device. Show the source, effective cadence and an off switch. Periodic feeds default to five minutes, subject to the provider’s allowed rate; event-driven feeds identify themselves as such. One opted-in visible surface is sufficient, including a click-through pin.

| Event | Feed behavior |
| --- | --- |
| Interactive HUD, deliberately opened workspace window, or pin visible | Refresh on deliberate entry when due, then at the displayed cadence. Switching focus to the foreground app leaves a visible pin active. |
| Hide or minimize the last visible surface, collapse its zone, lock or sleep | Pause. A deliberate interactive return resumes an enabled feed once access is valid. Unlocking, waking, moving a card or automatically switching Profiles alone cannot start a read. |
| Hold-to-Peek | Show local content immediately. Wait for promotion to interactive use or a completed tap before starting reads. An independently visible, enabled pin can continue its existing feed. |
| Quit, import, sign out or change binding | End the session. After relaunch, canvas cards and restored pins stay paused until **Resume live**. **Refresh** reads once. A new binding or imported card starts in Manual. |

Show when data was last read and label a paused, offline, overdue, failed, partial or rate-limited view. A countdown can tick from a known event time without confirming the meeting still exists. Honor provider retry times. One new session or wake does not replay missed polls. Hiding a feed does not end a call, stop music or terminate another provider-owned activity the user started.

Keep a selected row or thread anchored as new items arrive. Offer **New items** while the user is reading. Append additional pages on request and distinguish loaded rows from a provider total.

## Actions, drafts and failure recovery

| Situation | Required outcome |
| --- | --- |
| Safe navigation and reversible personal controls | Open the identified source, pause a selected player, or mark a personal item complete through its labeled control. Display the account/device/target. The provider-specific page defines the supported action set. |
| Drafting versus an external effect | Typing edits a device-local draft unless the user chooses a clearly labeled provider draft action. **Save draft in Gmail**, **Send**, **Reply in thread**, **Start recording in…** and **Open recorder** express different effects. Show recipients, audience, account, environment, changed fields and attachment names as relevant before commitment. A visible final Send/Post/Start control in a complete preview is sufficient confirmation. Destructive, billing or permission changes require an individually specified flow or remain in the provider. |
| Double invocation, cancel and timeout | One pending action locks only its matching submit control for that card. Inspecting or hiding its face cannot submit it again. Before submission, Cancel has no remote effect. After submission use **Cancel** only when the service supports cancellation. When acknowledgement is lost, say **Outcome unknown**, retain the draft, and offer **Check in service**. Reconcile the exact operation or show the user the ambiguity before any manual resubmission. Never automatically repeat an external write. |
| Edits elsewhere or partial success | Preserve the local draft and show the changed remote fields before replacing them. Never retarget a write to the first available row after deletion. For multi-item results show a separate outcome per item and permit retry only for confirmed failures. Macro Stop cannot undo confirmed earlier steps. |
| Permissions, plan or source changes | Keep permitted reads usable. Explain missing write access only where that action would otherwise be available. A revoked read or known loss of source access clears affected previews and outputs immediately. Renaming a resource with the same stable identity updates the label. A new object reusing an old name requires an explicit rebind. |
| Closing, quitting or editing settings | Preserve unsent plain-text input as a private draft on this device. Remove it on successful submission or explicit discard. Warn before deleting a native draft or switching its account or target. In a provider-owned Browser page, honor the provider’s close warning when it supplies one. While a request is outstanding, the user can hide the view. On relaunch show any unresolved submission as **Check status**. Restoration cannot submit it. |

## Worked acceptance cases

- A designer holds the shortcut over a full-screen artboard. A stale Figma comment count appears immediately. Releasing the shortcut returns to the same caret. The provider receives no request from the peek.
- An on-call engineer pins a filtered feed and changes Profiles. Its pinned account and filter remain visible. Locking the computer conceals the feed and pauses reads. Unlocking alone makes no request. Deliberately reopening the card resumes its enabled feed.
- A user is drafting a reply to the third Slack message. A new message arrives at the top and the original author's display name changes. The preview still names the original conversation and thread. The user can finish or discard their draft.
- A handoff reports **Opened Zoom** after the OS accepts an attendee link. No part of the card, its history or a subsequent Macro step claims the user joined a call.

## Maintained records

[Integration index](README.md) · [Connections and data](connections-and-data.md) · [Outputs and Macros](composition-and-actions.md) · [Web and app surfaces](web-and-app-surfaces.md) · [Tear-off and Peek](../workspace/tear-off-pinning-and-hold-to-peek.md) · [Accessibility](../platform/accessibility-and-performance.md) · [Delivery and verification](../../maintainers/integration-cards.md)

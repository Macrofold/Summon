# Recall.ai · Send a recorder to this call

An organizer running a research interview wants to capture the discussion after everyone agrees, then stop before a private debrief. A sales rep wants to see whether the recorder is still in the lobby while presenting from another screen.

## Set up the card

Connect an authorized Recall.ai workspace in its correct region. Choose an explicitly selected, supported meeting link from a Calendar card or paste a link. Show the meeting, destination workspace, participant-visible recorder name, captured media, transcript settings and who can retrieve the resulting recording under the workspace policy. If the audience or retention cannot be verified, state what is unknown and offer the workspace controls before sending. Store the join link as a local secret. A calendar event never dispatches a bot on its own.

## Using the card

**Send meeting bot** confirms the exact call and visible bot identity, then sends one bot configured to join without capture. **Joining**, **Waiting for admission** and **In call · not recording** follow provider evidence. Once the organizer confirms the required notice and permissions for the disclosed capture and audience, **Start recording** requests capture for this bot. Provider or host permission is still required wherever applicable. Only the corresponding confirmed capture state turns the pin to **Recording**. Disclose the recorder’s name and intended use in the call using a supported provider notice or an organizer announcement before capture. A host admitting the bot is a separate action from agreeing to recording. If recording permission is denied or an organizer reports consent withdrawn, request that capture stop and that the bot leave. Do not rejoin automatically.

## Output and exceptions

**Stop recording** ends capture while leaving the bot present when supported. **End and leave** requests departure. Until confirmed, show **Stop requested** or **Leaving** with the time of the last confirmed state. While the HUD is hidden, a Recording or Pending recorder entry in the menu bar or tray reopens the card’s controls. Before deleting the card or quitting Summon, offer **End and leave**, **Keep bot in Recall** with its management destination, or **Cancel**. Keeping it in Recall can continue capture after Summon quits. After a confirmed stop with the bot present, show **In call · recording stopped**. If status is unavailable, show **Status unknown · check Recall**. A completed call can still be processing. Enable **Open recording** only for an authorized, ready provider artifact. **Use as output** offers only meeting title, confirmed capture status and observation time. Meeting credentials and temporary media download links are ineligible.

## Worked checks

- Double-clicking Send or restoring a Profile while a bot is pending does not launch another bot. Ambiguous dispatch requires checking Recall before another attempt.
- A bot is admitted and the host denies recording. Show the denial, request departure and distinguish **Leaving** from **Left**. A bot never admitted yields no recording receipt.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

[Recall.ai manual recording and confirmed capture](https://docs.recall.ai/docs/recording-control) · [Bot status](https://docs.recall.ai/docs/bot-status-change-events) · [Remove bot from call](https://docs.recall.ai/reference/bot_leave_call_create)

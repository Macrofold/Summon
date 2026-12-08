# Calendly · Put the right booking link into a conversation

**Proposed experience** · Native integration.

A recruiter needs their 30-minute interview link while answering an applicant. A consultant wants a prospect to be able to book exactly one discovery call. Bind an accessible Calendly event type on a named host or team, or save a known reusable booking URL as a link-only card. Show the event name, owner, duration when known, and whether this card copies a reusable link or can create a single-use link.

## Two deliberate actions

The connected native card offers **Copy reusable link** on its compact face when available. Expanded or pinned mode adds **Create single-use link** for an eligible connected account. Show event type, owner and one-booking limit before creation. The resulting URL remains available to copy in the result. Copying the result several times copies the same link. A separate **Create another** is the only way to request a new one. Generating a link neither books a slot nor sends a message. Times and invitee time zones are resolved on the Calendly booking page.

A connected native card offers the non-secret reusable event-type URL as an optional output. A link-only card is a Launcher that opens the supplied booking URL and exposes no composable output. Its explicit Copy action copies the configured URL only when supported by the Launcher surface. Single-use URLs are private action results with explicit copy, excluded from automatic composition and sharing. **Open event type** hands off host edits, routing, cancellation and rescheduling to Calendly. Account, billing or permission restrictions leave the reusable handoff available when the address is known.

## Acceptance examples

- With “Design interview” and “Customer interview” both at 30 minutes, the destination preview shows the owner and exact event before issuing a link.
- If a single-use request times out after submission, report unknown creation and offer review in Calendly. Reopening never requests another. A previously copied one-use link can be consumed by its first recipient regardless of who copied it.

[Calendly single-use link behavior](https://developer.calendly.com/api-docs/calendly-api/scheduling-links/create-scheduling-link)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

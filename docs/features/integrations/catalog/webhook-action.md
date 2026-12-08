# Webhook action · Submit a named form

An operations lead needs a “Request a proof print” button for the team's production queue. Their existing automation accepts three fields. A marketer wants to enqueue one approved asset for review in a different team tool. A named, reviewable form lets both users keep the destination and effect in sight.

## Set up and submit

Choose a fixed HTTPS endpoint, account label and human-readable description of the expected effect. The address of a secret webhook is a credential stored on this device. Configure a POST form with named text, number, date, switch and choice fields, required values and defaults. Use a fixed mapping from these fields to the recipient's documented JSON properties. Reference chips can supply ordinary field values. A received value cannot add a field, alter the destination or supply a new credential. **Preview** is local and sends nothing. A validation or sandbox send is a real action and is available only for a separately chosen test destination.

The compact card says **Prepare proof request** and identifies the Print queue and environment. Expand or pin to review quantity, asset identifier and requestor, including the exact non-secret body. **Submit to Print queue** is the sole committing action. Display accepted, rejected, pending or unknown, the receipt time and an allowed provider receipt ID. A successful HTTP acceptance means the endpoint accepted the submission. Show downstream completion only if the recipient's documented status lookup confirms it. **Use as output** can select that non-secret receipt ID. A response body containing an arbitrary URL or instructions is never executed or opened automatically.

## Recovery and examples

A timeout after delivery leaves **Outcome unknown** with the submitted fields and time. Offer an explicit status lookup only where the destination has a configured documented read. Otherwise guide the user to check their queue before manually submitting again. Never replay after a reconnect, new board import or double-click. Replacing a destination invalidates the old preview and requires a fresh review.

- The HTTP reply says accepted and the printer is offline. The card displays **Accepted by Print queue**. The user can open the queue to track production.
- A shared template sent to a colleague has labels for asset and quantity. The endpoint secret and past asset values are absent. It cannot run until the colleague binds and confirms their destination.

## Maintained records

[Integration index](../README.md) · [Shared behavior](../card-behavior.md) · [Composition and actions](../composition-and-actions.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [HTTP response semantics](https://www.rfc-editor.org/rfc/rfc9110)

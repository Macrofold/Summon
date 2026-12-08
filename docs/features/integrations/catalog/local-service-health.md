# Local service health · Check one known development server

A developer has the editor, a running Terminal and a Browser preview open. Before interpreting a blank preview, they want to see whether the designated local service answered its own health check. A designer testing a local component library can use the same card without opening a shell.

## Set up and read

Give the card a service label such as “Component preview.” On each device bind the exact loopback HTTP or HTTPS URL, including port and path, that the user owns or operates. Choose the expected success status or a single expected JSON field/value. The card checks only this saved endpoint. Its creation, Peek, Profile switching and a shared starter board perform no discovery or port scan. **Check now** issues a read of the fixed endpoint. A redirect outside that local origin stops the check and shows the destination without following it.

The face shows the service, port, last check time and one of **Answered**, **Unexpected response**, **Could not connect**, **Timed out**, **Never checked**. Expand to see the checked path, status, elapsed time and the user's expected condition. A successful HTTP response that reports an unhealthy database displays **Unexpected response** and the mismatched field. Pin the same view or explicitly enable visible-only reads. The card neither starts a process nor asserts that a particular Terminal owns the endpoint. Offer a separate, user-chosen **Open preview** Browser handoff. **Use as output** offers the annotated service label, check outcome and time, excluding the response body.

## Worked checks

- A different app takes the known port and serves a sign-in page. A card expecting a JSON build status reports a mismatch. It cannot label the intended service healthy merely because a process answered.
- A teammate imports the card on Windows. It shows **Bind local service** before accessing localhost. Checking the service works independently of whether this edition supports launching a terminal.

## Maintained records

[Integration index](../README.md) · [Shared behavior](../card-behavior.md) · [Browser cards](../../cards/browser-cards.md) · [Product ideas](../../../../PRODUCT_IDEAS.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

# Local service health · Check one known development server

A developer has an editor, Terminal and Browser preview open. When the preview goes blank they want to know whether the intended local service actually answered. A designer can use the same card while testing a component library.

On each device, bind one known loopback HTTP or HTTPS health endpoint, including its port and path. Pick an expected status code or a named JSON field and expected value. **Check now** reads only this destination. Opening or importing the card never discovers services. A redirect outside the origin stops the check.

The face shows service, port, last check time and **Answered**, **Unexpected response**, **Could not connect**, **Timed out** or **Never checked**. Details show the path, elapsed time, status and any mismatched field. If a different app takes the port and serves a login page, a card expecting a build identifier reports an unexpected response. A successful HTTP status cannot establish that the whole service is healthy.

Pin the status or explicitly enable visible-only checks. **Open preview** hands off to Browser. **Use as output** offers the labeled outcome and check time. On another device the user must bind its own endpoint. Checking requires no shell or Terminal capability.

[Browser cards](../../cards/browser-cards.md) · [Local health tile in the product vision](../../../../PRODUCT_IDEAS.md)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

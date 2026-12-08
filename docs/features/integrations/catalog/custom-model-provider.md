# Custom model endpoint · Bring a compatible provider

A team needs its internal model gateway and project-specific alias. Another user wants to try a compatible hosted model without waiting for a branded recipe. Both can bind the same existing AI Task to an explicitly chosen connection.

Enter a connection name, HTTPS address, supported chat interface, optional masked credential and model ID in AI & Agents. A device-local loopback server may use HTTP. Manual model entry works when discovery is unavailable. Distinguish reaching the endpoint from listing or invoking models. A paid test needs an explicit send.

Text input and a final text response are the baseline. Enable images, structured output or streaming only where supported. The result identifies the chosen host and model. An identical model ID on another host cannot substitute for that binding. A redirect to another origin requires explicit rebinding before sending content or credentials. An interface-compatible label establishes no data-retention or local-processing guarantee. Offer an ordinary Browser card for a web-only service.

[Chat interface reference](https://platform.openai.com/docs/api-reference/chat) · [Example of partial compatibility](https://lmstudio.ai/docs/developer)

[AI Task](../../ai/ai-task-cards.md) · [Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

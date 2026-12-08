# Custom model endpoint · Bring a compatible provider

A team uses an internal model gateway with a project-specific alias. An individual wants to try a new hosted model provider before Summon has a branded entry. Both can keep their existing AI Tasks and spatial layout.

## Set up the card

In AI & Agents enter a recognizable connection name, HTTPS service address, supported text chat interface, optional masked credential and model ID. A loopback connection may use HTTP and its machine-local address. Choose manual model entry when the service permits inference but forbids model listing. A user-initiated connection check distinguishes reaching the endpoint, listing models and invoking a model. A billable sample requires an explicit send.

## Using the card

The task tile uses the connection label and chosen model. Expand to see the service host before first use and before sending after a host change. The minimum supported capability is text in and a final text answer out. Show streaming or structured/visual inputs only after compatibility is known for that route. Pin the result using ordinary AI Task behavior. An incompatible web-only service can still have a dedicated Browser card or launcher.

## Output and exceptions

Only the completed final answer becomes AI Task output. Treat a model name or an OpenAI-compatible label as an interface hint. It establishes no vendor, retention or local-processing guarantees. Redirects to a different origin require explicit rebinding before sending credentials or content. Device bindings stay local. A shared template carries only the non-secret connection hint and model choice. Unknown capabilities stay unavailable until verified.

## Worked checks

- An endpoint supplies working text completions but disables model discovery. The user verifies a manually entered model with an explicit test.
- A government-network gateway and a public endpoint both advertise the same model ID. A card bound to the gateway never resolves to the public endpoint by name.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Chat interface reference](https://platform.openai.com/docs/api-reference/chat) · [Example of partial compatibility](https://lmstudio.ai/docs/developer)

# Ollama · A local model within reach

A researcher makes short abstracts of unpublished notes on a train. A developer drafts release notes from an explicitly chosen changelog while keeping the repository on their machine.

## Set up the card

Bind the Ollama loopback endpoint on this device in AI & Agents. **Detect installed models** is user initiated. Select a locally runnable model and keep its full tag visible. A local-only task must exclude cloud-backed models even when the request enters through a localhost address. If the execution location cannot be established, block that local-only run and explain how to choose a verified local model.

## Using the card

The tile shows the task and model tag. Expand to preview the exact notes and ask a follow-up on a supported chat surface. Pin the result while editing offline. Distinguish service stopped, model missing, model loading and running out of memory. Offer setup or model selection. A model download is an explicit action in Ollama with its network and disk implications visible there.

## Output and exceptions

The AI Task emits the completed final answer. No cloud model substitutes for missing local weights. An intentional cloud model belongs to a separately labeled remote route with a new destination choice before sending content. Imported cards retain their model hint and require the device to bind its own endpoint. Comparing outcomes across machines does not assume identical model contents behind a tag.

## Worked checks

- Disconnect Wi-Fi while the selected model is installed and locally served. The card remains eligible to run using that server.
- A user selects an Ollama cloud model accessible through the same loopback server. The local-only card blocks submission and explains why.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Ollama local behavior](https://docs.ollama.com/faq) · [Cloud inference through Ollama](https://docs.ollama.com/cloud)

# Cohere · Rank the passages already on your desk

A support lead has six approved answers and needs the closest match to a customer’s question. A policy writer wants the most relevant passages from a short list before drafting a change.

## Set up the card

Choose the Cohere connection. For a generative answer, select a chat model and ordinary AI Task. For **Rank passages**, select a rerank-capable model, supply a query and an explicitly ordered set of labeled text passages. Let the user set the number of matches up to the number of supplied passages. A reranker is selectable only for ranking.

## Using the card

The tile names the job and displays run state. Expand to inspect candidate labels and text before submitting. Results list the selected passages in returned order with their original labels and any supplied relevance scores. A pinned result lets the user compare the ranked excerpt with the question. Opening a source follows only the source link the user supplied.

## Output and exceptions

The ranking task’s final Markdown is an ordered list of original passage labels and excerpts with their supplied source links. Ties preserve candidate input order. Scores are relevance signals for this query and are never labeled probabilities of factual correctness. Missing candidates, an empty query or a chat-only model block the rank operation. An empty result stays distinguishable from an answer written by a model.

## Worked checks

- Two passages have the same title but different source IDs. A click opens the original selected passage in each case.
- A user ranks three saved answers. The run cannot search the workspace or send additional documents to Cohere.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Cohere reranking](https://docs.cohere.com/docs/rerank-overview) · [Chat generation](https://docs.cohere.com/docs/chat-api)

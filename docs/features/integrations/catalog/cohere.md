# Cohere · Rank the passages already on your desk

A support lead has six approved answers and needs the closest match to a customer's question. A policy writer can rank supplied source passages before drafting a revision.

Choose a Cohere reranking model for **Rank passages**. Supply one query, an ordered set of labeled passages and the number of matches to return, up to the supplied count. Ordinary generative answers use a chat model. Before Run, inspect the actual candidates. Results show the matched passages in ranked order with original labels and optional provider scores. Equal scores use the original input order.

The completed result is a Markdown list of labels, excerpts and user-supplied source links. Scores express relevance to the query. Two passages with the same title still lead to their own sources. An empty query or missing candidates blocks Run. A ranking request never searches the workspace for additional passages.

[Cohere reranking](https://docs.cohere.com/docs/rerank-overview) · [Chat generation](https://docs.cohere.com/docs/chat-api)

[AI Task](../../ai/ai-task-cards.md) · [Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

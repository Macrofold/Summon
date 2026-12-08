# Perplexity · Keep sources beside the answer

A seller prepares for a call by checking a prospect’s public announcements. An editor investigates a product claim and wants the cited pages one click away while writing.

## Set up the card

Bind the user’s Perplexity API account. Pick **Find sources** for ranked search results, or **Research answer** for a supported answer-producing route with cited search. Set the question and any supported domain or date constraints. A selected domain constraint appears above Run. The user explicitly submits the query and selected context.

## Using the card

Compact shows the saved question and state. Expand source-only results as titles, URLs and supplied excerpts. Research answers put a navigable source list next to the response. Selecting a citation focuses its matching source when the provider supplies that association. Pin the expanded view while reading, and open individual source pages separately. Expanding a link never submits a follow-up query.

## Output and exceptions

An AI Task emits the final answer with its real citation links, or an ordered source list in source-only mode. Do not manufacture citations for uncited assertions. An empty search shows zero returned results with its active constraints. If the answer service fails after retrieval, keep partial source results labeled and offer a fresh run. Restricted domains are never removed silently to increase coverage.

## Worked checks

- A search restricted to one company website finds nothing. The card keeps the restriction and lets the user change it deliberately.
- An article is inaccessible after a successful run. The original title and URL remain useful without claiming Summon verified its contents.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Perplexity Search API](https://docs.perplexity.ai/docs/search/quickstart) · [Perplexity Agent API](https://docs.perplexity.ai/docs/agent-api/quickstart)

# xAI · Search a public conversation on demand

A community manager wants to understand what customers said publicly about a release. A writer wants to compare the original announcement with reactions, and open the posts behind the summary.

## Set up the card

Choose a Grok model through the xAI connection. Configure a text AI Task, then optionally select the provider’s **X Search** or **Web Search** capability if the chosen model supports it. The expanded prompt names each enabled search destination before submitting. Plain text generation starts with both search tools off.

## Using the card

Compact shows the task name and search mode. Expanded results distinguish linked posts, web sources and generated commentary. When available, show author or domain and publication time from the supplied source metadata. Pin a result beside the release thread. Opening a linked post uses the provider’s public or signed-in viewing flow. Creating, liking and reposting remain in the user’s X account.

## Output and exceptions

The completed answer includes the source links returned for that run. Generated claims without source data have no fabricated links. Rate limits or inaccessible, removed and private posts show the extent of available evidence. A search run does not publish the prompt or post from the user’s account. Enabling search can incur provider tool charges, displayed as a capability of the chosen mode.

## Worked checks

- A result cites a post later deleted. Keep its original source URL and let opening it show the current access condition.
- The user chooses **X Search** only. Summon sends the chosen search request with that tool and never expands it to web search automatically.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[xAI X Search](https://docs.x.ai/developers/tools/x-search) · [Web Search](https://docs.x.ai/developers/tools/web-search)

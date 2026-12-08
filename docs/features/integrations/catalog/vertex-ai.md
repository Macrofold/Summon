# Google Cloud Vertex AI · Project-scoped model work

A data team reviews release messaging through its authorized Google Cloud billing project. A researcher who works for two organizations can keep the same prompt on separate cards with visibly different destinations.

## Set up the card

Choose the Google Cloud identity, project, location and available publisher model or deployment in AI & Agents. A configured Google Workspace integration or Gemini Developer API key cannot select an enterprise project on the user’s behalf. The user may bind a named deployment directly when authorized to invoke it but unable to list every model.

## Using the card

The tile shows task name and project label. Expanded input review shows project, location, model and selected content. A global endpoint carries the explicit label **Global**. Keep the project and model visible in a pinned result so a reviewer can attribute each answer. A user may reopen the result while a different Google account is active in a Browser card.

## Output and exceptions

The completed response is AI Task text. The result identifies the route used. Project billing disabled, access denied, model unavailable at the chosen location and user quota are distinct states. Keep unsent input available. Suggest other locations only as explicit new selections, with their location labels visible before another request. Never infer regional processing guarantees from the user’s desktop location.

## Worked checks

- Switch from a personal Google account to a corporate account in the browser. The Vertex card remains bound to its explicit project identity.
- A regional model becomes unavailable while the same model works globally. Show the regional failure until the user selects another route.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Google Cloud model endpoints and locations](https://cloud.google.com/vertex-ai/generative-ai/docs/learn/locations)

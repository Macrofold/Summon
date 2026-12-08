# LM Studio · A desk-side local model

A game writer brainstorms alternative lines for an unreleased scene. An engineer compares how two locally installed models explain the same design, keeping separate pinned results.

## Set up the card

Start the local model server in LM Studio. In AI & Agents choose its loopback endpoint, supply its optional local authentication, and explicitly detect available models. Select the exact model identifier. Display server availability separately from whether the selected model is loaded. Local-only mode requires a locally executing model. Remote model sharing or forwarding must be identified separately before private content can leave the machine.

## Using the card

The compact tile names the task and model. Expand to inspect prompt inputs and run it. If LM Studio takes time to load the model, show a loading state when reported and keep cancellation accessible. A pinned result remains readable while another application uses the foreground. Model download, server configuration, unload and resource tuning remain in LM Studio.

## Output and exceptions

AI Task emits the completed answer. If an idle model was evicted, show the server-reported load or failure outcome on the next explicit run. A stopped server, absent model, authentication failure and insufficient resources each point to the relevant recovery. Never start downloading model files or substitute an online model as a consequence of reopening the board.

## Worked checks

- Two local models have similar display names. Each comparison card keeps its full selected identifier in run detail.
- A teammate imports the game-writer card onto a device with no model server. They see setup and the saved model hint before any inference.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[LM Studio server, authentication and model lifecycle](https://lmstudio.ai/docs/developer)

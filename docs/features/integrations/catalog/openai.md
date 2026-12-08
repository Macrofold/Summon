# OpenAI · Reusable prompts and image critique

A designer keeps a screenshot critique beside the Figma artboard. A builder uses the same saved prompt to turn selected release notes into a customer-facing draft.

Choose an OpenAI API connection and model in AI & Agents. The AI Task takes the resolved prompt and the images the user attaches. Its expanded result shows the selected attachments and the critique. Opening Summon over Figma captures nothing. If the model cannot accept images, identify the incompatible attachment before Run and offer to remove it or change models. Replacing an image creates input for the next explicit run.

A ChatGPT conversation opens in its own Browser card. Codex uses its separate Direct-edition agent route. Signing in to either leaves the API card awaiting its own connection. Quota, access denial, refusal and interrupted output retain their distinct AI Task states.

[OpenAI image inputs](https://developers.openai.com/api/docs/guides/images-vision) · [OpenAI API reference](https://platform.openai.com/docs/api-reference/chat)

[AI Task](../../ai/ai-task-cards.md) · [Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

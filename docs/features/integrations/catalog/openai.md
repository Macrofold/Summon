# OpenAI · Reusable prompts and image critique

A designer can pin a critique of a specific screenshot beside a Figma artboard. A builder can turn selected release notes into a customer-facing draft while their editor remains in front.

## Set up the card

Choose **OpenAI API** in AI & Agents, verify the user’s key, then choose an accessible model and create an AI Task for the recurring job. A Codex subscription agent and an existing ChatGPT website conversation are separately selectable routes. Choose a Browser card for the latter. Connecting one route grants neither of the others.

## Using the card

A task tile shows its job, model and run state. Expand for the resolved prompt, explicitly chosen images if supported, and final response. A screenshot is supplied through the user’s attachment choice. Summoning over Figma never captures the window. Pin a result while making edits, or ask a follow-up in the same result view. Starting the Codex route invokes its distinct Direct-edition agent controls.

## Output and exceptions

The completed answer is the AI Task’s composable text. The original attachment stays an input. An image-incompatible model prompts for a compatible model or removal of that attachment. Quota, permission, refusal and interrupted responses remain distinguishable. A failed API run does not open a paid subscription session or send the prompt elsewhere.

## Worked checks

- The only connected credential is ChatGPT in a Browser card. Opening an API-backed critique card names the missing API connection and retains the selected model.
- After the first critique, selecting a revised screenshot and running again uses that screenshot and no other open Figma content.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[OpenAI image inputs](https://developers.openai.com/api/docs/guides/images-vision) · [OpenAI API reference](https://platform.openai.com/docs/api-reference/chat)

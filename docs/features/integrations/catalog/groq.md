# Groq · A fast text task during live work

A support rep turns terse notes into a short customer response during a call. An editor tries alternative headlines while writing and wants to distinguish the answer for one draft from the next.

## Set up the card

Configure a Groq API key and choose an accessible text-generation model. Build an AI Task with a short reusable instruction and one text input. A selected length or output preference is shown before submission. Model-dependent capabilities appear only when available to this connection.

## Using the card

The tile shows the task and whether a request is in progress. Expand to inspect the entered text and the streaming result. Pin the task beside a ticket or draft. If the user edits the input while an earlier response is running, keep the changes as the next draft and label the in-flight response with its original input. Running again is a new explicit action.

## Output and exceptions

The completed final answer is AI Task output. A transient interruption preserves partial text for inspection and leaves the previous completed result identifiable. A provider rate limit exposes its retry time if supplied and leaves the user’s draft intact. Reopening a pinned card or waiting out the timer does not submit a new request. A retired model has a model-selection recovery, with no hidden service substitution.

## Worked checks

- The rate limit resets in 20 seconds. At expiry the user can press Run again. No duplicate draft appears without that action.
- While the first headline is generating, edit the prompt to request a different tone. The first result still names its original prompt.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [AI & Agents](../../ai/ai-models-and-agent-settings.md) · [AI Task](../../ai/ai-task-cards.md)

[Groq account and model rate limits](https://console.groq.com/docs/rate-limits)

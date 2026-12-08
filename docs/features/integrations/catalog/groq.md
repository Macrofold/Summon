# Groq · A fast text task during live work

A support rep drafts a short answer mid-call. An editor tries a new headline tone while the first candidate is still arriving. Both use a Groq API account, an accessible text model, a reusable instruction and the text they select.

The expanded task shows streaming text beside the submitted input. Edits made while it runs become the next draft. They cannot change which input produced the current result. Pin the response alongside the ticket or manuscript and start a new run when the next draft is ready.

If a request is throttled, show the provider's retry time when supplied and preserve the draft. An expired timer makes **Run** available again. It does not send anything. Interrupted text remains visibly partial. A retired model prompts for a replacement rather than triggering another request.

[Groq account and model rate limits](https://console.groq.com/docs/rate-limits)

[AI Task](../../ai/ai-task-cards.md) · [Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

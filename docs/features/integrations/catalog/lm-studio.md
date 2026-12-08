# LM Studio · A desk-side local model

A game writer pins draft dialogue from a local model beside an unreleased scene. An engineer compares two installed models on the same design.

Start LM Studio's local server, bind its loopback address and optional authentication, and choose **Detect models**. Select the full model identifier. Distinguish a running server from a loaded model. A local-only run requires local execution. Remote forwarding requires a separate, visibly remote binding before sending material.

If a model loads when invoked or has been evicted, display the loading or failure state LM Studio reports. The user can cancel waiting. A missing model, stopped server or failed authentication points to its own recovery. Model downloads and resource settings stay in LM Studio. On another device the task keeps its model hint and asks for that device's binding.

[LM Studio server, authentication and model lifecycle](https://lmstudio.ai/docs/developer)

[AI Task](../../ai/ai-task-cards.md) · [Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

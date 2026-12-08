# Integration cards and provider recipes

An integration earns space on a Summon board when it helps someone finish a task in the app they already have open. A developer can pin one database result beside a ticket. A seller can join the right occurrence of a meeting. A designer can check a comment against the exact frame under review.

**Proposed post-MVP design.** The [catalog](catalog/README.md) describes 99 possible provider integrations and reusable recipes. Each page defines the user’s job, inputs, actions, results, failure states and worked examples. A release can support one recipe, one operation or one platform without committing to the rest of the inventory.

| Question | Specification |
| --- | --- |
| What would I summon while working? | [Browse the catalog by job](catalog/README.md) or [see the website’s eight roles and mixed board in use](workspace-examples.md). |
| What happens when I add, inspect, pin, refresh or act on a card? | [Shared card behavior](card-behavior.md) |
| Which account acts and what travels with my board? | [Connections and data](connections-and-data.md) |
| Can I reuse the result in a Snippet, AI Task or Macro? | [Composition and actions](composition-and-actions.md) |
| When does the card show a native control, an embed or a separate app? | [Web and app surfaces](web-and-app-surfaces.md) |

Use a native **Integration** for a bounded job that benefits from its own control or output. Reuse **Browser** for a signed-in site or permitted embed, **Launcher** for an external destination and the existing AI cards for model access. An additional provider can fit the [custom API](catalog/custom-api.md), [model endpoint](catalog/custom-model-provider.md) or [web app](catalog/custom-web-app.md) recipe without adding another permanent card type. The provider page narrows the shared rules to the actions the service, account and edition permit.

## Decisions and open items

| Item | Status | Outcome |
| --- | --- | --- |
| Initial release | Open · product sequencing | A low-scope first candidate is [next meeting → Join](catalog/upcoming-meetings.md) with one calendar source. It gives several roles a daily action without requiring mail, recording or cross-calendar matching. For a developer-first launch, [the review queue and checks for a specific commit](catalog/github.md) work independently of issue tracking or chat. Select by audience and provider eligibility. |
| Provider eligibility | Verify per operation before release | Publish a native recipe when its ordinary intended users can authorize and use it under provider distribution rules. Where a link or app window is the available experience, name that action explicitly. [Delivery tracker](../../maintainers/integration-cards.md) |

## Maintained records

[Delivery and verification](../../maintainers/integration-cards.md) · [Design register](../../maintainers/needs-design.md) · [Desktop workflow research](../../research/desktop-agent-and-hud-workflows.md) · [Related composition design](../../projects/composable-foundation-and-wave1-design.md) · [AI design](../../projects/ai-agents-and-wave2-design.md) · [Workbench design](../../projects/workbench-cards-and-wave3-design.md) · [Feature index](../README.md)

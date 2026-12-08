# Integration cards and provider recipes

Summon should let someone bring one useful part of another tool into the work already on their screen. A developer can keep one query result next to a support ticket. A seller can open the right Zoom occurrence and pin the customer's next step under the camera. A designer can keep a comment beside the exact frame under review. When the provider offers a supported app or source page, the user can open it for work beyond the compact controls.

**Status: proposed feature design for review.** The catalog specifies desired experiences on macOS App Store, macOS Direct and Windows Direct, subject to the platform and provider limits in each page. This design extends existing card behavior beyond the MVP. A provider's published API, a functioning Browser card or an existing AI model connection does not establish that a named integration recipe has shipped.

## Find the design

| If you want to know… | Read |
| --- | --- |
| What could I summon? | [Catalog of 99 integrations and reusable recipes](catalog/README.md). Each entry has its own use cases, controls, eligible results, limitations and acceptance examples. |
| Which combinations make sense for actual users? | [Workspaces by role](workspace-examples.md), based on the website's eight specialist roles and mixed board. |
| How does a card get created, pinned, refreshed or repaired? | [Shared card behavior](card-behavior.md). |
| Which account acts, what stays private, and what travels with my board? | [Connections and data](connections-and-data.md). |
| Can a Snippet, AI Task or Macro use the result? | [Composition and actions](composition-and-actions.md). |
| When is it a native control, iframe, installed app or browser window? | [Web and app surfaces](web-and-app-surfaces.md). |
| Which questions or delivery checks are still open? | [Decisions and open items](#decisions-and-open-items) and [the focused tracker](../../maintainers/integration-cards.md). |

## Browse by job

- [Issues, projects and time](catalog/README.md#issues-projects-and-time)
- [Messages, meetings and personal schedules](catalog/README.md#messages-meetings-and-personal-schedules)
- [Notes, documents, knowledge and files](catalog/README.md#notes-documents-knowledge-and-files)
- [Design, media and creative review](catalog/README.md#design-media-and-creative-review)
- [Sales, service, commerce and measurement](catalog/README.md#sales-service-commerce-and-measurement)
- [Development, deployment and operations](catalog/README.md#development-deployment-and-operations)
- [AI models and agent accounts](catalog/README.md#ai-models-and-agent-accounts)
- [Custom services, automation and devices](catalog/README.md#custom-services-automation-and-devices)

## What a recipe must define

A recipe declares one recognizable job, an account and resource boundary, and an explicit result. Provider pages specify the fields and actions users can actually choose. The shared specification supplies default behavior wherever a page does not narrow it. The effective permissions are the intersection of the recipe, provider, active account/tenant, edition, device and user's choices. A provider-specific prohibition on retention, output, playback, writing or embedding takes precedence. The interface explains which part remains usable and why.

| Recipe decision | Example of a complete definition |
| --- | --- |
| Identity and setup | “One Slack conversation in this workspace” is precise enough for the user to distinguish an internal incident room from an external customer channel. |
| Primary surface and escape | A native pin can show a bounded Sheets range. A dedicated Browser window can host the full spreadsheet editor. A named fallback preserves the intended origin and item if the primary surface fails. |
| Inputs and refresh | A PostgreSQL card accepts a named read-only database binding, query and typed parameters. Changing a parameter marks the old result with its previous input. Running is deliberate. |
| Compact, expanded and pinned states | A Frame.io comment face shows which file version and frame it concerns. Details expose the discussion and original media location. Pinning keeps that same version visible. |
| Action and evidence of completion | **Save draft**, **Send**, **Open**, **Start** and **Requested** must correspond to distinguishable effects. A confirmed result can be a document ID, a verified device state or an accepted OS handoff. A request lacking acknowledgement remains unresolved. |
| Output and sensitivity | Name each field eligible for Copy or **Use as output**, its format, restrictions and source. A title can be permitted while a host token, invitation secret or live document body is excluded. A web app may have no integration output. |
| Failure and capability gates | State what happens for empty, stale, partial, missing, read-only, revoked, incompatible and unknown-outcome cases wherever each applies. An unsupported capability stays unavailable until verified for the actual provider and account. |
| Addition of another provider | Use an existing category when the semantics match. A compatible new model can use [a custom endpoint](catalog/custom-model-provider.md). A service offering a supported JSON read can use [a custom API card](catalog/custom-api.md). A signed-in service can use [a dedicated web app](catalog/custom-web-app.md). A new native recipe earns its place when it gives the user a better scoped action or result. |

## Decisions and open items

| Item | Status | Design disposition |
| --- | --- | --- |
| Provider brands versus permanent card types | Specified | Discover a brand in one integration gallery. Use a native Integration only for bounded data and actions. Existing Browser, Launcher, AI Task and AI Quick Chat retain their distinct behaviors. |
| Combined or separate meeting tools | Specified | Offer [one upcoming-meetings view](catalog/upcoming-meetings.md) plus independent calendar, conferencing and recorder cards. Choosing Join, starting as host and starting capture are three separate acts. |
| Coverage of AI vendors | Specified | Dedicated pages cover named routes. Custom compatible endpoints extend the catalog. Show the real operator, route and supported capabilities. Unsupported protocols require a provider-specific design or an explicit website handoff. |
| Database mutation | Specified | Native read-only saved and ad hoc queries cover quick lookups and metrics. Data editing and administrative operations open the user's database client. An environment that cannot enforce read-only access stays handoff-only. |
| Passive access versus a live feed | Specified | Default to explicit reads and local Peek. Users may choose visible-only refresh for individual cards on this device. A restored pin cannot restart it on its own. |
| First integrations to ship | Open · product sequencing | The catalog defines the target behavior independently of release order. Choose the first group once user demand and provider distribution eligibility are known. No design behavior depends on choosing that group. |
| Provider and OS eligibility | External verification before offering an action | Check scopes, subscription requirements, moderation/distribution approval, sandbox access and permitted form of embed or login. Until confirmed use only a documented, available fallback. [Tracker](../../maintainers/integration-cards.md) |

## Suggested delivery sequence

A first group could accompany a single end-to-end job: [Linear](catalog/linear.md), [GitHub](catalog/github.md) and [Slack](catalog/slack.md) cover issue → review → discussion for Builder. Calendar, [Zoom](catalog/zoom.md) and [Granola](catalog/granola.md) cover agenda → join → notes for Seller and Leader. Each group exercises more than one surface while remaining useful with only one connected service. Start with read, open and deliberate capture. Add externally visible writes and compound workflows only when the recipient preview, failure recovery and provider checks can meet this specification. Database, custom services and additional AI routes can be delivered independently. This sequence is a proposal, with no provider launch dates or implementation approvals implied.

## Maintained records

[Integration delivery and verification](../../maintainers/integration-cards.md) · [Design register](../../maintainers/needs-design.md) · [Product and workflow research](../../research/desktop-agent-and-hud-workflows.md) · [Card creation](../workspace/card-creation-and-type-system.md) · [AI settings and card types](../ai/README.md) · [Related composition design](../../projects/composable-foundation-and-wave1-design.md) · [Related AI design](../../projects/ai-agents-and-wave2-design.md) · [Related workbench design](../../projects/workbench-cards-and-wave3-design.md) · [Feature index](../README.md)

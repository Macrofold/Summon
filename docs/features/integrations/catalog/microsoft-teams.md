# Microsoft Teams

An engineer needs a client’s launch channel visible beside a build. An operations lead wants to answer one decision thread without working through Teams activity notifications.

## Set up and summon

Choose a supported work or school account, organization, team and channel. Pick **Channel posts** or pin a particular root post. Guest/shared channels must be visibly identified when the provider discloses that context. Compact shows the team and channel plus the newest loaded root post’s author and subject or excerpt. A personal account without the required channel API gets **Open in Teams** with a user-selected channel URL.

## Work in the card

Expand to read root posts and their separate reply lists. Keep announcements and system messages identifiable and attachments as links to the source. Pin a thread while elsewhere. **Reply** binds an editable plain-text draft to the selected root post and shows the acting identity and channel audience before confirmation. Provide a provider permalink for the submitted reply if available, otherwise the thread link. **Use as output** offers the selected post or reply link or selected plain text. Joining a Teams meeting is a distinct action exposed by an event with a Teams join link, including on the Outlook Calendar card.

## When the situation changes

When the channel is visible but the tenant blocks delegation or a guest cannot post, disable Reply and retain **Open in Teams**. Reply drafts stay with the original tenant and thread when switching accounts. If a post was deleted, disable submitting the reply. If it was edited while composing, show the changed parent text so the user can review their answer. Unsupported embedded content opens in Teams.

## Acceptance examples

- A consultant belongs to two tenants with `General` channels. Both the tile and reply review identify the right organization and team.
- One root post has 25 replies. Loading the first reply page labels it incomplete and never reports that it contains all 25.

## Maintained records

Proposed behavior for macOS App Store, macOS Direct, and Windows. [Integration catalog](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md).

Provider documentation · [List channel posts](https://learn.microsoft.com/en-us/graph/api/channel-list-messages) · [List replies](https://learn.microsoft.com/graph/api/chatmessage-list-replies?view=graph-rest-1.0) · [Send a reply](https://learn.microsoft.com/graph/api/chatmessage-post-replies?view=graph-rest-1.0).

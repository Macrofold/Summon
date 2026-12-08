# Confluence Cloud

A support engineer keeps the approved runbook section above a case. A team lead leaves an observation on the operating procedure without replacing someone’s edits to the page.

## Set up and summon

Select an Atlassian Cloud site and space, then search its accessible published pages or paste the page link. Choose **Page reference** or **Page discussion**. In a reference, select a named heading when it is identifiable or read the whole page. Compact shows site, page, selection and most recently fetched version number. The discussion face shows the latest loaded page comment’s author and excerpt. Data Center and self-managed sites can use a separate Browser recipe without assuming Cloud API parity.

## Work in the card

Expand to the selected section and pin it beside the active application. Display supported text and tables in document order. An app macro, attached diagram or restricted embedded item shows an explicit **Open in Confluence** placeholder. Page discussion distinguishes page-level comments from replies. **Comment on page** previews text, site, page and author before posting at the foot of the page. **Reply** targets the chosen comment. Neither action rewrites the runbook. **Use as output** offers a page link or an explicitly selected passage or comment with its source identified in the preview.

## When the situation changes

If a parent page moves or its title changes, keep the same page identity. If a target heading has disappeared between versions and cannot be identified uniquely, offer the latest page for reselection. Show the version change before commenting on stale quoted text. Page restrictions override general space membership. A missing/deleted page or restricted space never falls back to a same-named result. A tenant policy or missing comment permission leaves the allowed reading actions intact.

## Acceptance examples

- A runbook’s `Recover` heading moves below a new section. A known anchor still opens it. An ambiguous match asks the reader to choose.
- Post to a page that has ten inline annotations. The new comment appears as a page-level comment and the quoted paragraph remains unchanged.

## Maintained records

Proposed behavior for macOS App Store, macOS Direct, and Windows. [Integration catalog](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md).

Provider documentation · [Confluence Cloud pages and permissions](https://developer.atlassian.com/cloud/confluence/rest/v2/api-group-page/) · [Page comments and replies](https://developer.atlassian.com/cloud/confluence/rest/v2/api-group-comment/).

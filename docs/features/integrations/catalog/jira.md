# Jira Cloud · My review queue and issue transitions

**Proposed experience** · Native integration.

A QA tester keeps the issue they are reproducing beside a test environment. A developer can copy a bug key and move the same issue into review without navigating the project board. Bind a Jira Cloud site and a saved filter available to the connected user, or pin one issue by its site-qualified link. Display the site with the issue key whenever two configured accounts could make the key ambiguous.

## Work with an issue

Compact mode shows the selected key, summary and current status. Expanded or pinned mode shows the filter's returned order, assignee and issue type, then the chosen issue's description and available next transitions. Selecting another row changes the inspector without changing any issue. A search yielding no matches offers **Open filter in Jira**. A missing/private filter offers reselect or reconnect.

**Copy key**, **Copy issue link** and **Copy selected summary** operate on the displayed issue. The same key, ordinary issue link and summary fields are eligible for **Use as output**. Clicking a transition previews its target status and any required fields. Show permitted choices for supported fields. When a required workflow screen cannot be completed in the card, open the exact issue in Jira and leave its status unchanged in Summon. The receipt shows the actual status returned by Jira after refresh. Users can open the issue for editing, sprint planning and administration.

## Acceptance examples

- Two projects name transitions “Done” but require different resolutions. Only the current issue's offered transitions and values appear.
- A colleague closes the issue between opening the transition form and submitting it. Keep any entered values, explain the current state, and require a fresh choice. Reading a saved filter does not confer transition permission.

[Jira Cloud issue transitions and editable metadata](https://developer.atlassian.com/cloud/jira/platform/rest/v3/api-group-issues/)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

# GitHub · Review queue and checks

A reviewer triages many pull requests from one saved queue. Selecting a row can supply the repository, PR and head revision to the [review layout](../workspace-examples.md). There is no setup per PR. A one-PR pin is optional for a release someone is actively watching. For a single status check, an open PR tab or [GitHub CLI](https://cli.github.com/manual/gh_pr_status) already shows the answer.

## Set up the card

Choose a GitHub account, host and one repository. Select **My requested reviews**, **My open pull requests**, or **One pull request** by number or URL. A URL for another repository offers to create a separately scoped card. Read access suffices for these views.

## Using the card

The tile shows repository, queue name and count from the last complete refresh, or the selected pull request’s number, title and check summary. Expand for author, draft status, base and head branches, latest revision, review state and individual checks when visible. Select a row to inspect it without losing the queue. Pin that queue or the chosen pull request. **Open on GitHub** opens the exact review or check for comments, approvals, reruns and merging.

## Output and exceptions

**Use as output** offers fields from the selected pull request. Choose its number, title, repository, URL or observed head revision for a local snapshot. Including its checks is a separate choice. Distinguish no checks reported, checks still running and inaccessible results. A passing set of checks alone does not establish merge readiness. A refreshed head revision invalidates earlier green checks for that row until checks for the new head arrive.

## Worked checks

- A second push lands during review. The card shows the new revision and cannot label it green using the first revision’s checks.
- A reviewer receives no requests in the selected repository. A successful refresh shows an empty queue. Revoked access instead asks them to reconnect or choose a permitted repository.

[GitHub pull requests](https://docs.github.com/en/rest/pulls/pulls) · [Check runs](https://docs.github.com/en/rest/checks/runs)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

# GitLab · Merge requests and pipelines

A reviewer follows assigned merge requests on a self-managed GitLab while working in an IDE. A release engineer pins a branch pipeline to find the job holding up a handoff.

## Set up the card

Choose the GitLab instance, account and project, then **Review requests**, **Single merge request** or **Branch pipelines**. A merge request uses its number within that specific project. A branch must be selected explicitly. Display the host whenever two instances use the same project name.

## Using the card

The compact view shows project path, merge request title or branch, pipeline state and last update. Expand an MR for source and destination branches, review state and the linked head pipeline. Expand a pipeline for its commit and provider-visible jobs and stages. Pin the selected view and open a particular job in GitLab for logs or manual actions. A manual job stays labeled **Manual** even if other jobs have succeeded.

## Output and exceptions

**Use as output** offers the selected MR or pipeline title, project path, identifier, URL and observed state, plus its revision when available. Only the fields the user chooses enter the snapshot. Provider approval rules, branch protections and pipeline actions remain in GitLab. If job details require extra access, the permitted pipeline summary remains visible and the inaccessible section explains why.

## Worked checks

- Two projects each have MR !17. Opening a card for the second project resolves only its !17.
- A previous pipeline passed but the current revision has no pipeline. Show **No pipeline reported for this revision**. Selecting the previous pipeline reveals its own commit.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

[GitLab merge requests](https://docs.gitlab.com/api/merge_requests/) · [Pipelines](https://docs.gitlab.com/api/pipelines/)

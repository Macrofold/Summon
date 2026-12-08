# Sentry · Release error triage

The person shipping a checkout change can watch new issues in Production while keeping their release checklist open. A support engineer can pin one error group while investigating a user report.

## Set up the card

Choose organization, project or projects, environment, time window and a saved issue filter. A single-issue card accepts an issue link belonging to the selected organization. Display the active scope even when the card has a custom title. Use the user’s accessible Sentry region and organization.

## Using the card

Compact shows the most recent matching groups and last checked time. Each row shows short issue ID, title and status. Expand a selected issue for first/last seen and event count if returned for the displayed window. A release filter exposes its release label. Pin one group or the queue. Open Sentry for event details, stack traces, assignment, and resolving or archiving issues.

## Output and exceptions

**Use as output** offers the selected issue’s ID, title, project, environment filter, URL and observed time for a local snapshot. Offer counts only with their reported range. A missing value renders as **Not reported**. Event payloads, request bodies, stack variables and user identities are excluded from the card’s quick output. Merged, moved or unavailable groups show the provider’s replacement link only when supplied.

## Worked checks

- A pinned group has no events in the selected time window. Its historical existence stays separate from the window’s event count.
- An organization has no unresolved issues matching the filters. The empty message lists the filters. A permission error leaves the card in an access state.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

[Sentry organization issue search](https://docs.sentry.io/api/events/list-an-organizations-issues/) · [Events and issues](https://docs.sentry.io/api/events/)

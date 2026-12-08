# Google Analytics · The launch pulse for one property

**Proposed experience** · Native integration.

A product marketer pins active users beside a launch checklist. An analyst wants to paste yesterday's event count into a status update and show exactly what it measured. Select an authorized Google Analytics 4 property by name and property ID. Choose either **Realtime** for the last 30 minutes or **Period report** for an inclusive range of completed reporting dates. The first offers active users or event count. The second offers those metrics with supported date and event-name breakdowns. Incompatible combinations are unavailable.

## Inspect a number before sharing it

Compact mode names the metric, property, reporting window and last successful refresh. Expanded or pinned mode shows the value and matching breakdown rows returned by Analytics. Period reports show the property's reporting time zone, selected start/end dates, and any provider-supplied sampling or thresholding indicators. Realtime uses the rolling minute range and reports its retrieval time. A locally advancing clock does not refresh underlying observations.

**Use as output** selects one reported metric or one selected breakdown row. Its text includes metric, value, unit, property and window so “118 active users” keeps its meaning when another card consumes it. **Open Analytics** hands off exploration and configuration. The card reads reports. It never instruments the user's system or other Summon cards.

## Acceptance examples

- A property changes from Production to Staging during setup. Old results clear and fresh data must be loaded for the new property.
- A launch starts five minutes ago. A rolling 30-minute count includes earlier activity. The headline prints the full window. Missing, suppressed or unavailable data remains distinct from a returned zero. Per-row active-user counts are never summed to estimate a unique audience.

[Realtime report windows](https://developers.google.com/analytics/devguides/reporting/data/v1/realtime-basics) · [GA4 period reports](https://developers.google.com/analytics/devguides/reporting/data/v1/basics)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

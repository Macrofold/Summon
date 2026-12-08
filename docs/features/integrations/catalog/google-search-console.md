# Google Search Console · Which searches surface this page?

**Proposed experience** · Native integration.

A writer revising a tutorial wants to see the queries that already bring it readers. A founder reviewing a launch wants to see whether search impressions have appeared for a product page. Choose a verified account property, distinguishing a domain property from a URL-prefix property, then choose a page filter or the entire property. Select search type, inclusive date range, and **Queries** or **Pages** for the breakdown. The default range is the last 28 completed days requested as final data.

## Interpret the report

Compact mode shows clicks and impressions for the selected scope and range. The expanded or pinned view separates the ungrouped provider aggregate from a table of top returned rows, with clicks, impressions, click-through rate and average position. Show the filter and reporting dates beside the values. The row table is bounded and can omit anonymized or lower-volume queries. Its sum never replaces the property aggregate. If no aggregate was returned, display **No reported total**.

**Use as output** selects one returned row or the reported aggregate. Include its property, filters, date range, metric names and units. **Open Search Console** opens the selected property for inspection. Requesting indexing, changing ownership, editing sitemaps and URL-removal requests remain Search Console actions.

## Acceptance examples

- Two pages share a path on different hosts. The exact property and page filter appear above the results and the exported row, preventing a copied metric from being attributed to the other site.
- A recent day has no final data. Keep the requested range visible, mark the data available through the last reported date where known, and never fill missing dates with zeros. Low-volume queries missing from the table do not establish a lack of impressions.

[Search Analytics reporting, top-row limits and ranges](https://developers.google.com/webmaster-tools/v1/searchanalytics/query)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

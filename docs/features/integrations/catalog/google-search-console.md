# Google Search Console · Which searches surface this page?

*Proposed native card.*

A writer revising a tutorial wants to see the queries that already bring it readers. A founder reviewing a launch wants to see whether search impressions have appeared for a product page. Choose a property the connected account can read, distinguishing domain from URL-prefix properties, then choose a page filter or the entire property. Select the search type, a supported **Queries** or **Pages** breakdown, and inclusive dates in Search Console's Pacific time zone. Default to the 28 calendar days ending yesterday in that zone and request final data.

## Interpret the report

Compact mode shows clicks and impressions for the selected scope and range. The expanded or pinned view separates the ungrouped provider aggregate from a table of top returned rows, with clicks, impressions, click-through rate and average position. Show the filter and reporting dates beside the values. The row table is bounded and can omit anonymized or lower-volume queries. Its sum never replaces the aggregate for the selected scope. If no aggregate was returned, display **No reported total**.

**Use as output** selects one returned row or the reported aggregate. Include its property, filters, date range, metric names and units. **Open Search Console** opens the selected property for inspection. Requesting indexing, changing ownership, editing sitemaps and URL-removal requests remain Search Console actions.

## Acceptance examples

- Two pages share a path on different hosts. The exact property and page filter appear above the results and the exported row, preventing a copied metric from being attributed to the other site.
- A recent day has no final data. Keep the requested range visible, mark the data available through the last reported date where known, and never fill missing dates with zeros. Low-volume queries missing from the table do not establish a lack of impressions.

[Search Analytics reporting, top-row limits and ranges](https://developers.google.com/webmaster-tools/v1/searchanalytics/query)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

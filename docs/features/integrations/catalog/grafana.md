# Grafana · Pin a panel with its context

A founder watches signups during a launch. A data engineer compares a specific time interval in a dashboard with the incident timeline in another window.

## Set up the card

Paste an existing dashboard or panel link from a chosen Grafana instance. Keep its permitted dashboard variables, panel identity, timezone and time range. Mark a relative range such as **Last hour** separately from a fixed incident interval. Use an existing provider-issued embed only when the instance and signed-in account permit it.

## Using the card

The tile shows dashboard, panel and selected range. Expand the supported embed or open a dedicated Browser window on the same resource. Pin it while the HUD is hidden. A static shared snapshot carries **Snapshot** and its captured time when known. Full dashboard navigation, variable changes and authentication inside a Browser follow its normal session. **Open in Grafana** preserves the intended range and permitted parameters.

## Output and exceptions

The embed provides a visual surface. **Copy link** supplies the user-approved link with its scope and range. No chart pixels, table cells or hidden dashboard variables become composed text. Preview a link before copying when its query includes variable values. Unsupported embedding falls back to the authenticated top-level page. No fallback changes dashboard visibility, enables anonymous access or creates a public snapshot.

## Worked checks

- A private instance blocks frames. The same card opens its dashboard in a dedicated window and shows the original panel target.
- A fixed interval from yesterday stays fixed tomorrow. Switching to a relative range updates its label before opening the view.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

[Grafana dashboard, snapshot and panel sharing](https://grafana.com/docs/grafana/latest/visualizations/dashboards/share-dashboards-panels/)

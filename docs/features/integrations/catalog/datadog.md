# Datadog · A monitor beside the deploy

An engineer watches checkout latency during a canary. The incident lead keeps a short list of service monitors beside the call and can tell whether the provider actually has fresh data.

## Set up the card

Bind a Datadog site and organization. Pick a monitor or a tag-filtered monitor set, then choose a group when the monitor has multiple groups. The site, monitor name and group stay visible on inspection. Credentials are scoped to reading the permitted monitors.

## Using the card

The tile shows provider-reported status, named monitor or filter and last refresh. Expanded rows distinguish alert, warning, OK, no data, and any other state Datadog supplies. Show mute status separately from health. A multi-alert monitor lists its groups with their own states. Pin a group to keep its label fixed through updates. Open its canonical Datadog monitor for dashboards, muting, editing thresholds and event history.

## Output and exceptions

**Use as output** offers the selected monitor’s name, group, state, observation time and link. The user chooses the fields to capture. Optional threshold or measured value may be included only when returned for that monitor and group with units. A read failure retains an explicitly dated observation while access still permits it. Datadog site selection is explicit and never switches after an authorization error.

## Worked checks

- The global monitor alerts but the pinned region is OK. Show the region’s status and label any separate aggregate.
- The monitor was muted during a deploy and is still in alert. Show both **Alert** and **Muted**. Missing data never becomes a zero reading.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

[Datadog monitor capabilities and site selection](https://docs.datadoghq.com/api/latest/monitors/)

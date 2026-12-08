# Home Assistant · Desk lighting and room conditions

**Proposed experience** · Native device control and sensor display.

A creator wants to switch on a desk light before a recording. A remote worker wants to glance at office temperature without leaving a call. Connect an explicitly chosen Home Assistant instance and choose individual lights and read-only temperature or humidity sensors. Each card names its room and device. Names make good labels; the saved binding identifies the actual entity so renaming the office cannot redirect a control to another room.

## Light and sensor controls

Compact mode shows one selected entity's reported value and unit, or the light's reported state with a named **Turn on** or **Turn off** control. Expand or pin to inspect configured entities, last update and an optional brightness control for lights advertising that capability. Selecting brightness previews the level locally; applying sends the chosen value once. Use Home Assistant's configured measurement unit. An unavailable sensor is distinct from a zero reading.

A successful service request records that the command was accepted. Do not claim the physical bulb changed until its reported state reflects the request. If verification is unavailable, show **Requested · state unconfirmed**. **Use as output** can select a sensor name, value, unit and observed timestamp. This recipe exposes only the selected light actions and sensor readings. For locks, security systems, arbitrary scenes, schedules or broader automations, **Open Home Assistant** opens the user's own dashboard for deliberate operation.

## Acceptance examples

- Selecting **Turn on desk lamp** twice while the first request is pending does not turn it off. The command states the desired state explicitly.
- A remote worker opens a synced card on another machine. It stays unbound until they select the instance and entity. A stale cached brightness value never sends a light command during setup or reconnect.

[Home Assistant states and service actions](https://contributors.home-assistant.io/core/internals/rest-api/)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

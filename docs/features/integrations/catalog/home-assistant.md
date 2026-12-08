# Home Assistant · Desk lighting and room conditions

*Proposed native device control.*

A creator wants to switch on a desk light before a recording. A remote worker wants to glance at office temperature without leaving a call. Connect an explicitly chosen Home Assistant instance and choose individual lights and read-only temperature or humidity sensors. Each card names its room and device. Bind each control to its selected entity. If a renamed or replaced entity cannot be verified, require reselection before sending a command.

## Light and sensor controls

Compact mode shows one selected entity's reported value and unit, or the light's reported state with a named **Turn on** or **Turn off** control. Expand or pin to inspect configured entities, last update and an optional brightness control for lights advertising that capability. Selecting brightness previews the level locally. Applying sends the chosen value once. Use Home Assistant's configured measurement unit. An unavailable sensor is distinct from a zero reading.

A successful service request records that the command was accepted. Show the light's reported state when Home Assistant confirms it. A device with an assumed state cannot verify that the physical light changed. If verification is unavailable, show **Requested · state unconfirmed**. **Use as output** can select a sensor name, value, unit and observed timestamp. This recipe exposes only the selected light actions and sensor readings. For locks, security systems, arbitrary scenes, schedules or broader automations, **Open Home Assistant** opens the user's own dashboard for deliberate operation.

## Acceptance examples

- Selecting **Turn on desk lamp** twice while the first request is pending does not turn it off. The command states the desired state explicitly.
- A remote worker opens a synced card on another machine. It stays unbound until they select the instance and entity. A stale cached brightness value never sends a light command during setup or reconnect.

[States and service actions](https://contributors.home-assistant.io/core/internals/rest-api/) · [Reported and assumed state](https://contributors.home-assistant.io/core/entities/entity-class/)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

# OBS Studio · Preview a scene and control a recording

**Proposed experience** · Native control of an explicitly connected OBS instance.

A streamer wants to know which scene viewers actually see before cutting to a break. A tutorial author needs to start and later stop a local recording without exposing the OBS control window. Connect explicitly to an OBS instance the user controls. Name the device and choose scenes from its current collection. Store the local connection on this device. Imported cards ask for a fresh connection.

## Put the right thing on air

Compact mode displays OBS's reported program scene, recording state and connection status. Show streaming status separately if available. Pin or expand to reveal the configured scenes and an explicit **Start recording** or **Stop recording** control. In Studio Mode, selecting a scene previews it first, then **Take preview live** names the new program scene before transition. Outside Studio Mode, choosing a scene prepares a labelled **Switch program to …** action. Preview and program never share an ambiguous selected highlight.

Starting a recording requires an explicit user action with the target OBS instance visible. Stopping an active recording names it in the confirmation. Show pending, then OBS's reported recording state. Saving or deleting the card, closing Summon and hiding the overlay never stop OBS. Open OBS for streaming-start controls, scene editing and output configuration. **Copy scene name** and **Use as output** return only the selected scene label. There is no captured video or audio output in Summon.

## Acceptance examples

- OBS is already recording when the card reconnects. Show **Recording** from OBS and never send another start.
- A scene collection changed or a named scene vanished. Keep the mapping unresolved and require reselection. If the network drops during stop, show **Recording status unknown** until a fresh status arrives. A local timer cannot prove recording ended.

[OBS remote control](https://obsproject.com/kb/remote-control-guide) · [OBS control protocol](https://github.com/obsproject/obs-websocket/blob/master/docs/generated/protocol.md)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

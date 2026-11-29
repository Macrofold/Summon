# Workspace Feature Specifications

This folder defines Summon's spatial canvas mechanics, multi-profile organization, Master List directory, and generalized card creation and labeling system—shared identically across macOS and Windows.

## Documents in This Folder

| Document | Responsibility |
| --- | --- |
| [Spatial Canvas & Layout](./spatial-canvas-and-layout.md) | Freeform positioning & z-ordering, 4-pt drag threshold, 8-edge window-style resizing, live 16-pt Shift-to-grid snapping, non-destructive smaller-display clamping, header-only card presentation, and floating hover description popovers. |
| [Profiles & Master List](./profiles-and-master-list.md) | Independent workspaces (create, rename, delete, switch), per-profile Master List geometry & scroll memory, live search, visibility toggles, and soft ambient target highlighting. |
| [Card Creation & Type System](./card-creation-and-type-system.md) | Generalized immutable Card Type architecture, New Card Type Picker (Most Recent ordering + typeahead filtering), top-left card type corner badges with configurable pulsating running glow, visual label modes (Text / Icon / Image), cross-OS icon resolution, and image sanitization rules. |

## Related Documents

- [Master Feature Index](../README.md)
- [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md)
- [Card-Type Specifications](../cards/README.md)
- [Themes & Theme Studio](../appearance/themes-and-theme-studio.md)

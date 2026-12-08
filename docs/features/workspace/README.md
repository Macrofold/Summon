# Workspace Feature Specifications

This folder defines Summon's spatial canvas mechanics, multi-profile organization, Master List directory, and generalized card creation and labeling system—shared identically across macOS and Windows.

## Documents in This Folder

| Document | Responsibility |
| --- | --- |
| [Spatial Canvas & Layout](./spatial-canvas-and-layout.md) | Freeform positioning & z-ordering (incl. Spatial Zones tier), 4-pt drag threshold, 8-edge window-style resizing, live 16-pt Shift-to-grid snapping, non-destructive smaller-display clamping, header-only vs. inline card presentation, Tear-Off Pin controls, and floating hover description popovers. |
| [Profiles & Master List](./profiles-and-master-list.md) | Independent workspaces (create, rename, delete, switch), per-profile Master List geometry & scroll memory, live search, visibility toggles, running indicators, and soft ambient target highlighting. |
| [Card Creation & Type System](./card-creation-and-type-system.md) | Generalized immutable 12-type Card architecture, New Card Type Picker (Most Recent ordering + category groups + typeahead filtering), top-left card type corner badges with configurable pulsating running glow & amber attention states, visual label modes (Text / Icon / Image), cross-OS icon resolution, and image sanitization rules. |
| [Tear-Off Pinning & Hold-to-Peek](./tear-off-pinning-and-hold-to-peek.md) | Default `550 ms` press-and-hold zero-focus-theft Hold-to-Peek ghost flashing and Individual Card Tear-Off Pinning with per-card opacity, Click-Through Ghost Lock, independent pinned frames, and live state sync. |
| [Context Switching, Zones & Quick-Jump](./context-switching-zones-and-quick-jump.md) | App-aware Auto-Profile Switching, `⌘1`–`⌘9` / `Ctrl+1`–`Ctrl+9` quick profile hotkeys, Spatial Zones with independently resizable & draggable minimized/expanded shapes, and keyboard-first Overlay Quick-Jump (`⌘K` / `Ctrl+K`). |
| [Saved task layouts](task-layouts.md) | Proposed persistent workspace window, fixed and selection-driven views, external app destinations, and resuming the right case after an interruption. |
| [Onboarding & Starter Boards](./onboarding-and-starter-boards.md) | Zero-account-wall first-run welcome picker, 8 bundled role `.summon.json` Starter Boards paired to the Lumen themes, Starter Gallery, and community board sharing. |

## Related Documents

- [Master Feature Index](../README.md)
- [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md)
- [Generalized Composition Engine](../composition/README.md)
- [Card-Type Specifications](../cards/README.md)
- [Themes & Theme Studio](../appearance/themes-and-theme-studio.md)
- [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md)

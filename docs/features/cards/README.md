# Card-Type Feature Specifications

This folder defines the complete desired behavior, inputs, outputs, controls, and edge cases for every **Card Type** supported by Summon across macOS and Windows.

## Documents in This Folder

| Document | Card Type | Responsibility |
| --- | --- | --- |
| [Snippet Cards & Composition](./snippet-cards-and-composition.md) | `snippet` | Composable multiline text cards, `@` live references, inline atomic reference chips, 3-tier field-priority search, `@@` escape, recursive resolution, backlinks, deletion guard, authenticated clipboard fragments, and Auto-Paste. |
| [Terminal Cards](./terminal-cards.md) | `terminal` | Embedded interactive PTY terminals (in both Card Editor and live canvas card), always-`cd` + idle-only command execution, OS-level running process detection, ANSI syntax highlighting, exact column/row wrapping, and Windows per-card shell selection. |
| [Browser Cards](./browser-cards.md) | `browser` | Expandable persistent-cookie web browser cards, minimized/running/closed lifecycle, remembered expanded window frames, Open in System Browser (`↗`), navigation toolbar, Find, Zoom, Mobile viewport, Screenshot, History, and Home URL controls. |

## Related Documents

- [Master Feature Index](../README.md)
- [Card Creation & Type System](../workspace/card-creation-and-type-system.md)
- [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md)
- [Windows Platform Parity](../platform/windows-platform-parity.md)

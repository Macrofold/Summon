# Platform Feature Specifications

This folder defines how **Summon** integrates with the host operating system—summoning and dismissing the floating overlay, handling keyboard focus, adapting to multiple displays and DPI scales, delivering 1:1 parity on Windows, and meeting strict accessibility and performance guarantees.

## Documents in This Folder

| Document | Responsibility |
| --- | --- |
| [Overlay Lifecycle & Focus](./overlay-lifecycle-and-focus.md) | Global shortcut summoning, transition timing, pointer-display selection, Escape dismissal stack, focus restoration, menu bar / system tray presence, Dock/Taskbar toggle, and launch at login. |
| [Windows Platform Parity](./windows-platform-parity.md) | Windows-specific user expectations and edge cases: Direct-only edition, Windows shortcuts & modifier keys, UAC/elevated window Auto-Paste, virtual desktops, multi-DPI scaling, full-screen apps, and Windows rollout phase boundaries. |
| [Accessibility & Performance](./accessibility-and-performance.md) | Keyboard-only operation, screen reader semantics, Reading Text Scale, Reduce Motion / Reduce Transparency / Increase Contrast behavior, and quantitative latency/scale budgets. |

## Related Documents

- [Master Feature Index](../README.md)
- [Spatial Canvas & Layout](../workspace/spatial-canvas-and-layout.md)
- [Local Storage & Unification](../storage/local-storage-and-unification.md)

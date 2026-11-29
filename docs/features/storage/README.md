# Storage, Local Unification & Portability Feature Specifications

This folder defines Summon's **local-first storage contract**, **same-machine unification** (aligning directly with [`docs/projects/unified-storage-app-group-plan.md`](../../projects/unified-storage-app-group-plan.md)), **portable vs. machine-local data boundaries**, and **JSON Import & Export** across macOS and Windows.

> **Scope Boundary — Cloud Sync:** Continuous multi-device synchronization, user accounts, and version history are specified separately in [`docs/features/sync/`](../sync/README.md) (and future team multiplayer in [`PRODUCT_IDEAS.md`](../../../PRODUCT_IDEAS.md) §3.2). The local storage and JSON portability boundaries here align 1:1 with `sync/` so personal local storage, manual JSON export/import, and cloud sync share one consistent data model.

## Documents in This Folder

| Document | Responsibility |
| --- | --- |
| [Local Storage & Unification](./local-storage-and-unification.md) | Canonical local storage locations (macOS unified App Group vs. unsigned fallback, Windows unified user data folder), non-destructive legacy migration, single-instance guard, crash-safe atomic durability & backup recovery, and the 3-tier portable vs. machine-local data boundary. |
| [JSON Import & Export](./json-import-export.md) | Single canonical portable JSON format (`.summon.json`) for Full Workspace and Single Profile export/import, Sanitize-for-Sharing toggle, validation & preview, 3 clean import modes, and Mac ↔ Windows portability rules. |

## Related Documents

- [Master Feature Index](../README.md)
- [Personal Cloud Sync & Version History Suite](../sync/README.md)
- [Project Plan: Unified Local Storage Across Mac App Store & Direct Builds](../../projects/unified-storage-app-group-plan.md)
- [Product Vision & Sync/Multiplayer Ideas](../../../PRODUCT_IDEAS.md)
- [Terminal Cards](../cards/terminal-cards.md)
- [Card Creation & Type System](../workspace/card-creation-and-type-system.md)

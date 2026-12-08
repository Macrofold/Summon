# OneDrive · Keep one team's working folder close

**Proposed experience** · Native integration.

An analyst pins the finance team's forecast folder while presenting. A student wants the current syllabus file in their personal drive. Choose the Microsoft account and the specific drive or accessible SharePoint document library, then a folder or file. The saved card shows the account and drive, including when two tenants both call their library **Documents**.

## Browse and open

Compact mode shows the file title or the chosen folder and selected item. Expand or pin to browse direct children using name order, with a breadcrumb back to the saved root. Selection reveals modification time, file type and location. **Open in OneDrive** opens the item's ordinary provider web URL. **Copy item link** copies that URL and tells the user that recipients need their own access. This action leaves permissions unchanged.

**Preview** uses an eligible provider preview only after a user selects a file. Business and SharePoint previews can carry caller privileges and expire. Keep them inside this viewer, separate from Copy and **Use as output**. Personal drives, incompatible file types and blocked embeds offer the normal web URL instead. Select filename, ordinary item URL or location text as output. Downloading an actual file into a File Board is an explicit import of a copy.

## Acceptance examples

- A preview expires during a presentation. Show **Reload preview** against the same item. If access is gone, dismiss its contents; never offer the expired preview address as a share link.
- A folder shortcut points to another tenant that denies access. Show the named location and access error, without searching other accounts. An empty folder and a folder the user cannot list have distinct states.

[Drive item and web URL](https://learn.microsoft.com/en-us/graph/api/resources/driveitem) · [Preview constraints](https://learn.microsoft.com/en-us/graph/api/driveitem-preview?view=graph-rest-1.0)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

# Google Drive

A marketer wants approved artwork beside an email draft. A family member wants a shortlist of travel documents beside an airline booking, with their work Drive kept separate.

## Set up and summon

Choose an account and **Folder shelf**, **Pinned file**, or **Find in Drive**. Select an accessible folder, a file, or a search term plus a named location. A shared drive carries its own name. The picker identifies the authorized search scope, including when only individually selected files can appear. Compact shows the selected file name/type or the first result and its parent. Exact file identity distinguishes duplicate names.

## Work in the card

Expand a shelf to browse direct children, open subfolders with breadcrumbs, or refine a search. Pinned results retain the chosen location and selection, even if the returned order changes. Each row shows title, type and modification time. A shortcut row names its target when available. **Open** hands the actual file to its provider. **Copy link** uses the original access-controlled URL. Download requires permission and explicit destination selection. Native Docs, Sheets and Slides offer the relevant provider view instead of silently exporting another format. **Use as output** offers the selected title or file link. The browser’s item content and thumbnails are outside that output.

## When the situation changes

An unavailable shortcut target leaves the shortcut identifiable but disables its preview. A moved file remains bound by identity if still accessible. A folder shelf marks an item removed when it leaves that folder. Permission loss clears protected details on detection. If the card can open a file but the owner blocks copying or downloading its contents, present only permitted actions. Copying a link never changes sharing permissions.

## Acceptance examples

- Two assets named `logo.svg` appear in different shared drives. Opening one uses its displayed drive and identity.
- A legal file has viewer access and restricted download. Open still works, with no offered download route.

## Maintained records

Proposed behavior for macOS App Store, macOS Direct, and Windows. [Integration catalog](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md).

Provider documentation · [File search](https://developers.google.com/workspace/drive/api/guides/search-files) · [Shared drives and shortcuts](https://developers.google.com/workspace/drive/api/guides/about-shareddrives) · [Drive capabilities](https://developers.google.com/workspace/drive/api/reference/rest/v3/drives).

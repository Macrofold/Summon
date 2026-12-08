# Dropbox · Reach the right client deliverable

**Proposed experience** · Native integration.

A freelancer pins a client's delivery folder beside a design app to find the current handoff file. A producer needs the existing team review link to a cut without issuing a new invitation. Select a Dropbox account, team context if applicable, then a folder or individual file. Show the folder breadcrumb so duplicate client or project names stay distinguishable.

## File shelf

Compact mode shows the bound file, or a folder and the selected child. Expanding or pinning a folder lists its direct children, with folders first and names alphabetically ordered within each group. Opening a child folder updates the visible breadcrumb and permits returning to the bound root. Selecting a file reveals path, modification time and revision identity when supplied. **Preview** requests the provider's private preview when available. Unsupported formats open in Dropbox.

**Copy existing shared link** lists links the connected user may retrieve for that exact item. Show visibility, expiration and restrictions supplied by Dropbox before copying. If none exists, **Manage sharing in Dropbox** opens the provider, where the user can choose whether to create a link and set its audience. A temporary download link is for fetching a file and never appears as a durable sharing choice. **Use as output** offers selected filename and path text only. Copying bytes to a local File Board requires an explicit file transfer and destination.

## Acceptance examples

- A folder has a public link while its child has no direct shared link. Do not label the folder URL as a link to the selected child.
- A renamed file retains its binding where Dropbox identifies the same item. Deletion or access loss removes preview and disables copy. A file with the old name never inherits the binding.

[Dropbox sharing and visibility](https://docs.dropboxapi.com/dropbox-api/docs/sharing) · [Team file access](https://developers.dropbox.com/en-us/dbx-team-files-guide)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

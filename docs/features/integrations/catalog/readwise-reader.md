# Readwise Reader · Rescue a link and return to reading

**Proposed experience** · Native integration.

A researcher working in a PDF saves a cited essay to Reader for later. A writer pins a short reading queue and opens the next paper at their existing Reader position. Choose a Reader account and queue location, such as Later or Archive. Select a default destination for new saves independently of the displayed queue. A URL can be entered or pasted deliberately, with optional user-entered tags and title.

## Read and save

Compact mode shows **Save URL**, the queue name and the selected document title. Expanded or pinned mode shows documents in descending saved time, with source, tags and location when available. **Open in Reader** opens the document's Reader destination. **Open source** opens the original URL where present. A Reader document and its original article have separate, labelled links.

After **Save**, show the returned Reader document and whether it was newly created or already present when the provider distinguishes this. A saved URL can be awaiting processing. Leave its supplied title in place until Reader returns metadata. Moving a selected item to Archive requires an explicit action and removes it from a Later queue after confirmation. **Use as output** can select title, original URL, and the user's explicitly selected annotation text when available. Opening Reader preserves its own control of highlighting and reading progress.

## Acceptance examples

- A paid article returns a usable Reader record but no captured article body. Show its available metadata and **Open source**. Never manufacture a summary from the headline.
- Saving from the Archive card into Later shows the successful destination even though the item is absent from Archive. A throttled save preserves its input until retry is permitted.

[Reader document, save and update capabilities](https://readwise.io/reader_api)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

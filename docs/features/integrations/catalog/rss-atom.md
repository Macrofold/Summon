# RSS and Atom

A developer pins a dependency’s release feed beside the changelog draft. A researcher keeps a journal’s newest abstracts visible while reading, without adding a notification for every publication.

## Set up and summon

Enter an RSS 2.0 or Atom 1.0 feed URL. Preview the host and feed title on the first user-requested load. A private subscription URL, credentials or token stays local and masked. Filter by literal case-insensitive title text or exact category when the feed supplies categories. Compact shows feed title, first matching item and publication time when supplied. Track last successful fetch separately from the publisher’s timestamps.

## Work in the card

Expand or pin to inspect the feed in publisher-supplied order. Keep the current row anchored when updates arrive. Show an entry’s author, date, title, publisher-provided summary or body and article link as available. Sanitize markup for reading. Display media enclosures as named links with type and size when supplied. Loading a feed never downloads or plays its media. **Open article** uses the item’s explicit article link. Otherwise offer reading inside the card. **Use as output** offers selected title, excerpt or an eligible public article link. A subscription URL or private enclosure token cannot be selected.

## When the situation changes

An Atom ID or RSS GUID identifies an item across updates. Treat it as an opaque identifier unless a valid HTTP(S) article link or RSS permalink is provided. Without an identifier, match only an unambiguous identical article link. Unidentified entries without a durable link are displayed in returned order with refresh-local selection. A duplicate title never establishes identity. A malformed response, expired private link, or HTML homepage instead of a feed shows the specific problem and retains the last permitted timestamped result. A cross-origin redirect of an authenticated feed requires reviewing the destination before sending credentials.

## Acceptance examples

- A journal uses a URN as its Atom ID. The reader uses the article link and never tries to open the URN as a website.
- A podcast publishes an MP3 enclosure beside an abstract. The article appears without downloading audio or starting playback.

## Maintained records

Proposed behavior for macOS App Store, macOS Direct, and Windows. [Integration catalog](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md).

Provider documentation · [RSS 2.0](https://www.rssboard.org/rss-specification) · [Atom, RFC 4287](https://www.rfc-editor.org/rfc/rfc4287).

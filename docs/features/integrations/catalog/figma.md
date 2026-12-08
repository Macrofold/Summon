# Figma Design

A QA reviewer compares a ticket’s approved frame with the associated running build and acceptance criteria. The [saved comparison layout](../workspace-examples.md) earns its place across repeated reviews. For inspecting one frame or its properties, the person can stay in [Figma Dev Mode](https://help.figma.com/hc/en-us/articles/15023124644247-Guide-to-Dev-Mode-in-Figma).

## Set up and summon

Paste a file, frame or prototype link. Show the file and named frame or flow when available. Choose a Launcher for a link, or a native card with a connected account for frame previews and comments. Compact shows the chosen frame name and a scaled thumbnail with its refresh time. A prototype tile shows **Open prototype**. Show the file name beneath identical frame names.

## Work in the card

Expand or pin a zoomable frame preview with **Fit**, **Actual size**, **Open in Figma**, and a separate comments pane. For a frame show threads anchored to the chosen node where the provider identifies it. File-level discussions remain under **File comments**. On a versioned preview, label them **Current file comments** unless Figma identifies them with that specific version. A selected thread supports a reviewed text reply as the connected identity where comment access permits. Open interactive prototypes in Figma or the system browser. Figma restricts its embeds to browser-based applications. The native desktop card uses the authorized frame preview. On the connected native card, **Use as output** offers the selected frame link or selected permitted comment text.

## When the situation changes

A renamed frame retains its link by identity. A deleted frame prompts **Choose another frame** and offers the file separately. A saved version stays labeled with that version. Never switch a pinned version to latest during refresh. If preview access fails, offer **Open in Figma**. A view-only connection keeps frame preview and omits unsupported editing.

## Acceptance examples

- Open a prototype with a password. The card hands off to Figma’s access prompt without asking the owner to make the file public.
- Reply to a frame comment and change the selected frame. The reply receipt still identifies its original thread.

[Figma API capabilities](https://developers.figma.com/compare-apis/) · [Comment endpoints](https://developers.figma.com/docs/rest-api/comments-endpoints/) · [Embed sharing and access](https://help.figma.com/hc/en-us/articles/360039827134-Embed-files-and-prototypes)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

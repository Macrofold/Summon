# Native controls, embeds and app windows

A person reviewing an exact design frame needs a different surface from someone checking whether a deployment succeeded. The catalog names the primary surface and any handoff for each recipe. The final choice stays visible in the card editor.

| Surface in the catalog | When to use it | What the user sees and can do |
| --- | --- | --- |
| Native Integration | A small, well-defined read, input form, result grid or control whose effect can be identified | Summon presents normalized fields, explicit actions, errors and eligible outputs. Use provider detail for unsupported editing or administration. Never imply that authorization to read includes permission to act. |
| Official embed | A provider offers a specific frame, prototype, board, media player or dashboard embed suitable for this host | In a Browser card, show the service and resource title with **Load preview** until activated. Render the provider's own experience. Its own sharing restrictions, player controls, branding and sign-in rules apply. Pinning keeps the same surface. |
| Dedicated web app window | The full authenticated site or rich editor is the task, or embedding is refused | Open the selected destination as a top-level page in a named, resizable Summon Browser window. While open, invoking the same card focuses its existing window. Minimize preserves the live page. Close ends it and another activation starts at its saved home destination. Keep an accessible origin indicator, navigation, reload, edit home and external-open controls. |
| External website, installed web app or native app | Provider requires its own client, browser-based authentication, DRM, a media device or an OS-installed handler | Show the exact labeled verb and destination. A user can select a supported installed handler on this device. An external window has its own focus and lifecycle. **Pin** pins the Summon card, never forcibly changes another app's window level. |

## Choosing and recovering a surface

A website window offers the single-purpose feel of an installed Chrome app. It requires no Chrome installation. If the user prefers an already-installed web app, let them choose that supported local target. Summon never installs a PWA on their behalf or assumes the default browser can target a particular PWA or browser profile. If the handler is missing, offer **Open in default browser** and **Choose app**. Remember a changed preference only on explicit selection. Record an OS handoff as **Opened**; the provider decides authentication, participation and completion.

An embedded view must come from the provider's supported URL or share flow. Paste a resource link or a recognized embed URL. A user pasting official embed markup sees a preview of the extracted destination; only the supported embedded URL and recognized display options are used. Never execute pasted HTML or scripts. Show the actual origin and any third party required to load the view before first load. Standard media controls, zoom or interaction inside the frame remain provider-owned. When the service prohibits framing, blocks embedded login or denies desktop embedding, keep the card and offer its documented top-level URL, installed app, or explicit system-browser handoff. Do not loosen organization sharing permissions or require publishing a private document to make an embed work. [Framing policies](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Content-Security-Policy/frame-ancestors) · [Installed web apps](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Guides/Making_PWAs_installable)

Browser recipes inherit Summon's shared, device-local Browser cookie store. A dedicated window is a separate task surface, not a new account session. Show **Check account in provider** when native identity cannot be established. Never inject a native API token into a page, collect passwords, auto-select the current account in a federated sign-in flow or transfer cookies to an external browser. For accounts that must stay isolated, offer the user's separately configured provider app or browser profile and disclose that Summon cannot verify which account it opens.

New origins, redirects to untrusted destinations or unknown app links require the user to inspect the destination before passing any user-selected data. Open external origin links as ordinary destinations with no credentials or extra context attached by Summon. Provider-issued URLs that grant access by possession stay device-local. A public recipe may keep a non-secret HTTPS home address. Do not expose private embed tokens in tooltips, shared templates or activity history.

Camera, microphone, desktop capture, location, notifications and file upload require an explicit operation and the corresponding provider/OS permission. A remembered provider permission may let a provider continue an already started session when the card minimizes. Summon must keep known active capture visible, offer a route back to the owning controls, and avoid asserting capture when no trustworthy signal exists. On an unsupported capture path, hand off to the recorder's supported client. Browser-owned sessions continue under the existing Browser lifecycle; turning off a native feed cannot force a remote media player or recorder to stop.

An embed or web app does not become an API connector. Summon does not read its DOM, extract selected rows into the reference graph, issue hidden commands or treat page content as actions. Ordinary provider Copy and downloads initiated by the user work under the provider's controls. A separate user-authorized native recipe is required for structured outputs.

## Acceptance cases

- A private prototype refuses desktop embedding. The designer sees **Open in Figma** with the exact frame destination. They can keep the card in their design zone without changing who can view the file.
- A web app asks an agency user to sign into a different organization. Reopening its dedicated window preserves the provider page and browser account chooser. Switching Summon Profiles alone does not log out the other organization's Browser cards.
- A system browser accepts a meeting link but the meeting requires a waiting room. Summon records only the accepted handoff. The native attendee/host role remains whatever the provider last verified.

## Maintained records

[Integration index](README.md) · [Card behavior](card-behavior.md) · [Browser lifecycle](../cards/browser-cards.md) · [Launcher behavior](../cards/launcher-and-macro-cards.md) · [Delivery and verification](../../maintainers/integration-cards.md)

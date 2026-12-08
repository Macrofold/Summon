# Native controls, embeds and app windows

Each recipe names the surface the user will get and how to reach the original item. A pinned native card can open a provider window for occasional editing without creating a second card.

| Surface | Use it for | User experience |
| --- | --- | --- |
| Native Integration | A bounded read, form, result grid or control | Show the source, supported actions and eligible outputs. Hand off detailed editing or administration to the provider. |
| Official embed in a Browser card | A provider-supported frame, prototype, player or panel | Show the service and resource with **Load preview**. The provider owns the embedded controls, access rules and branding. |
| Dedicated Browser window | A whole signed-in website or editor | Open the exact destination as a top-level page in its own named Summon window. Reopen focuses its live window, Minimize preserves it and Close ends it. Use the existing [Browser controls and pinning](../cards/browser-cards.md). |
| Launcher or external handoff | A website, installed web app or native client | Open the chosen target in its own app. Pinning keeps the Summon shortcut in reach. The external window retains its own lifecycle and window level. |

## Opening the intended destination

A dedicated Summon window works independently of Chrome. A user may choose an already installed app or web app on this device when the OS exposes a suitable handler. If the handler disappears, offer **Open in default browser** or **Choose app**. Remember a replacement only when the user chooses it. An accepted OS handoff reports **Opened**. The provider alone can confirm admission, playback or recording.

For embeds, accept the provider’s supported URL or extract that URL and recognized display options from official embed markup. Discard executable markup. Identify the actual service before loading. If framing, desktop embedding or embedded sign-in is refused, offer a supported top-level URL or app for the same item. Its audience and sharing permissions stay intact. [Framing policies](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Content-Security-Policy/frame-ancestors) · [Installed web apps](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Guides/Making_PWAs_installable)

Dedicated windows share the existing device-local Browser cookie store. The provider shows and switches the signed-in account. A separate window or Summon Profile does not isolate browser accounts. Users who need isolation can choose a separately configured external browser or app. Native credentials stay out of web pages, redirects, clipboard and logs. If a handoff would attach user-selected data to a different origin, show the destination and data before sending. Ordinary navigation attaches no extra Summon data. Links that grant access by possession follow the [local-only data rules](connections-and-data.md).

A web page owns its forms, sign-in, copy, downloads and media controls. It yields no structured `@` output. A native connection and a website login are independent. Capture and device access follow explicit provider and OS permissions. Keep a route back to a known active capture; never infer that recording started based on a window opening. Closing a Summon view cannot certify that an external activity stopped.

## Acceptance examples

- A private prototype refuses framing. **Open in Figma** leads to the same frame without making it public.
- A customer’s site opens under the wrong agency account. Switching inside the site may affect other Browser cards signed into that service. Opening a separately configured external profile keeps the Summon browser session intact.
- A meeting link opens a waiting room. Summon displays **Opened** even if the user never enters the call.

## Maintained records

[Integration index](README.md) · [Browser lifecycle](../cards/browser-cards.md) · [Launcher behavior](../cards/launcher-and-macro-cards.md) · [Tracker](../../maintainers/integration-cards.md)

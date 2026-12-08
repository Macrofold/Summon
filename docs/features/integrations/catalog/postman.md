# Postman · Saved request shelf

An engineer wants the same staging health read beside their editor. A support lead wants the team's actual diagnostic request, including its tests and scripts.

Bind one Postman account and select a workspace, collection and saved request. Show the folder, method, request and intended environment. **Open in Postman** opens the saved request with its dependencies managed by Postman. Where the link cannot select an environment, name the intended one and let the user select it there. A user-supplied share link works without granting Summon collection access.

**Run here** is available only for a documented side-effect-free JSON GET representable by the [Custom API read](custom-api.md). Preview the fixed destination, resolved parameters and masked credential names. The Postman account credential grants access to the collection alone. Bind the target credential separately. An unresolved variable, inherited script or test, Vault reference, file dependency, unsupported authentication, write or collection run offers **Open in Postman**.

The native result shows status, duration and configured fields. **Use as output** captures selected eligible fields after preview. Authentication headers, cookies and recognizable credentials are excluded. Keep an older result labeled with the environment used. When the source request changes, review the new definition before running. If a teammate adds a script, the next review offers the Postman handoff. Opening the request in Postman never claims it ran.

[Postman collections](https://learning.postman.com/api-docs/api-reference/collections/get-collections/) · [Share work in Postman](https://learning.postman.com/docs/collaborating-in-postman/sharing/) · [Postman Vault](https://learning.postman.com/docs/sending-requests/postman-vault/postman-vault-secrets/) · [Request scripts and tests](https://learning.postman.com/docs/tests-and-scripts/write-scripts/intro-to-scripts/)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

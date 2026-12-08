# Postman · Saved request shelf

An API developer repeatedly needs the same staging health request between edits. A support engineer needs to open a team’s exact diagnostic request with its pre-request scripts intact. A pinned shelf makes both requests easy to find.

## Set up the card

Connect one Postman account and choose a workspace, collection and request from the permitted catalog. Display folder path, method and request name. **Open in Postman** is available with a user-supplied Postman share link even without an API connection. The native **Send** option applies to a plain HTTP request whose variables, authorization and dependencies Summon can explicitly represent.

## Using the card

The compact card shows request and selected environment label. Expand to inspect the resolved method, host, path, visible parameters, masked credentials and body before Send. Fill missing values locally. A request using scripts, inherited authentication Summon cannot resolve, Vault references, files, a collection runner or tests opens in Postman to preserve its semantics. An unchanged saved read request may be run from the card after setup. For a potentially mutating method require a fresh review of target and payload before sending.

## Output and exceptions

Keep the latest status, duration and selected response fields in the expanded result. **Use as output** captures the chosen response text or fields after an exact preview. Recognized credentials, session tokens, authentication headers and cookies are ineligible, wherever the response exposes them. Separate the Postman collection credential from the request’s target credential. Changes in Postman require another review before first execution of the changed request.

## Worked checks

- A saved request gains a pre-request script. Refresh switches the action to **Open in Postman** and explains the dependency.
- The user changes Staging to Production. The previous response retains its Staging label. A failed or uncertain write offers inspection and requires deliberate resubmission.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

[Postman collections](https://learning.postman.com/api-docs/api-reference/collections/get-collections/) · [Share work in Postman](https://learning.postman.com/docs/collaborating-in-postman/sharing/) · [Postman Vault](https://learning.postman.com/docs/sending-requests/postman-vault/postman-vault-secrets/)

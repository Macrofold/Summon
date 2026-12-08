# Custom API · Pin a result from an internal tool

A merchandiser wants the available stock for one SKU from an internal inventory service. A developer wants the build number returned by their known staging endpoint. Both can build a small native read card without waiting for a provider-specific integration.

## Configure a read

Enter a display name and a user-selected, fixed HTTPS origin, or explicitly bind a local development service on this device. Choose a documented, side-effect-free GET resource. Enter path segments and query fields separately. Define each changing input with a label and a type (text, number, date or fixed choice), an optional default, and whether it is required. Bind any supported API key or bearer credential on this device. The request preview identifies its method, origin, path, non-secret fields and any masked credential names. No template value or upstream output can change the host or provide executable code.

**Test read** performs one deliberate request. Preview the response locally before choosing a scalar value, an object as labeled fields, or an array as rows. Pick the displayed fields, optional units and which field can become output. Use field selection, ordering and labels directly against the sample. Unknown fields are hidden. Malformed JSON, unsupported authentication or binary content gives an actionable setup error. A provider dashboard can still be bound as a separate Browser recipe.

## Use the card

The face displays its source label, selected value or first row, input summary and as-of time. Expand for the full field names, parameter form and **Run**. An optional visible refresh applies only to a declared side-effect-free read with a fixed target. Display up to 100 rows per response with a truncation label. Do not follow response URLs or pagination fields automatically. Pin the same view beside the user's primary app. **Use as output** previews the selected scalar, or selected displayed fields of one row, as literal text. Explicit JSON null, an empty list, a missing field and an unavailable endpoint have different labels.

If the target, credentials or field mapping changes, retain the old result only as labeled previous input until a new authorized read, except when the old binding changes or loses access, which clears it. Redirections outside the configured origin, an invalid certificate, or an unexpected response cannot receive the original credentials or be accepted as new destinations. Unsupported custom writes have a separately configured, manually reviewed action recipe.

## Worked checks

- Changing SKU from “PAPER-A4” to “PAPER-A3” leaves the old count labeled with A4 until Run succeeds. A returned value of zero displays **0 in stock**.
- After a service renames a field from “available” to “onHand,” show **Field missing · edit mapping**, never a zero or a successful comparison.

## Maintained records

[Integration index](../README.md) · [Shared behavior](../card-behavior.md) · [Connections](../connections-and-data.md) · [Delivery tracker](../../../maintainers/integration-cards.md) · [HTTP method semantics](https://www.rfc-editor.org/rfc/rfc9110)

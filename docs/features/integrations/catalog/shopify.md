# Shopify · Check what actually shipped

*Proposed native card.*

A merchant needs to answer “Where is the other half of my order?” while chatting with a buyer. A fulfillment coordinator wants to confirm whether an order is on hold before asking the warehouse for an update. Bind an accessible Shopify store and choose a known order or enter a store-scoped order lookup. Show store name alongside the order number. A second store using the same number requires its own binding.

## Order inspector

Compact mode shows the order number with separate payment and fulfillment labels. Expand or pin to see applicable line items, ordered quantities, fulfilled quantities when supplied, and shipment/tracking details available for this account. Group tracking by fulfillment or shipment and keep unfulfilled lines separate. An absent tracking number does not imply a package has never shipped. This order-status recipe omits addresses and contact details from the card and its outputs.

**Open order in Shopify** opens the merchant record. **Copy shipment tracking** is available only for the user's selected shipment with a provider-supplied carrier URL or number. It identifies the shipment before copying. **Use as output** offers selected order number, payment status and fulfillment status. Packing, address changes, marking fulfilled, issuing refunds and customer notification remain provider actions. This card creates no shipping label or customer message.

## Acceptance examples

- A paid order with two of three items shipped displays **Paid** and **Partially fulfilled** with the affected items. “Paid” never implies delivered.
- If the order predates the app's authorized history window, state the search limit and offer Shopify admin. A permission-limited search cannot assert that the order does not exist. If a returned carrier link is missing, offer the available tracking number verbatim.

[Shopify order access, payment and fulfillment fields](https://shopify.dev/docs/api/admin-graphql/latest/objects/Order)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

# Stripe · Answer an invoice question during a call

*Proposed native card.*

An operator needs to tell whether the customer's invoice has been paid while reading a support ticket. A founder wants the amount still due on one specific invoice before replying. Bind a Stripe account and environment, then a specific invoice or a customer's invoices. Use read-only invoice access. Keep **Test** or **Live** visible in compact, expanded and pinned views.

## Read the actual invoice

Compact mode shows invoice number or identifier, currency, amount remaining and invoice status. Expand or pin for the invoice's effective issue date when available, due date, amount due, amount paid, amount remaining, and customer ID. A customer view displays invoices newest first and requires explicit selection before copying. Show the provider's status and amounts separately. A draft, a void invoice, and an open invoice with a partial payment need different descriptions.

**Open in Stripe** hands off to the merchant Dashboard. Where Stripe provides a hosted invoice page, **Copy customer invoice page** names the invoice and customer before copying. Treat the hosted invoice link as private. It is available only on explicit copy and is excluded from composition and exports. **Use as output** can select invoice number, status, currency and stated amounts. Collecting payment, refunding, voiding, issuing credit, or resending email requires deliberate action in Stripe.

## Acceptance examples

- A USD invoice and a EUR invoice on the same customer stay in their original currencies. The card never adds them or infers an exchange rate.
- A finalized invoice lacking a hosted URL offers only permitted actions. If a live lookup cannot find an ID copied from test data, show the active environment and ask for a separate selection. Never switch modes to find a matching customer.

[Stripe invoice fields and statuses](https://docs.stripe.com/api/invoices/object)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

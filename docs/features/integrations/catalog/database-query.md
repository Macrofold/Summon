# Database queries · A native result grid

A support engineer looks up one customer’s import status beside a ticket. A founder pins today’s trial count during a launch. Both can run a saved or ad hoc query, bind typed parameters, and inspect rows without opening a full database client.

## Set up the card

Choose PostgreSQL, MySQL or a user-picked SQLite file and bind a machine-local connection. Server connections require an account restricted to approved read-only objects, database-enforced read-only execution and verified encryption for remote connections. Open SQLite files read-only. If Summon cannot establish read-only execution, disable native Run and offer the external database client. Credentials, certificates, hosts, local paths and result rows stay on this device. Recent parameter recall is off by default. Opt-in recall stores only non-secret values on this device for this card and connection. **Clear recent values**, rebinding or disconnecting erases them. Reviewed query text and parameter definitions may travel under the sharing contract.

## Using the card

Expand to a schema/table picker, SQL editor, parameter form and grid. **Run** executes one read-only statement against the labeled database. Values bind with their declared types and cannot supply SQL fragments or identifiers. Missing required parameters block execution. A support rep can bind an order ID as text even if it contains a quote. An ad hoc edit runs as shown. **Save query** updates the reusable definition separately. Show rows in database return order and columns in query order. A run returns at most 200 display rows. Report **200 shown · more available** only if an additional row is observed, and **200 rows** when the completed result contains exactly 200. Narrow the query to inspect omitted rows. A scalar pin requires one row and one column. Other results open the grid.

## Output and exceptions

The 30-second deadline begins on dispatch and covers waiting for the first through the final displayed result. Manual **Cancel** or expiry requests server cancellation immediately. Show **Cancelling** until acknowledged, then **Cancelled** or **Timed out** as appropriate. If termination cannot be confirmed, show **Stopped waiting · server status unknown** and offer the database client for inspection. Incomplete runs cannot replace completed results or publish partial output. Writes, stored-routine execution and administration belong in the external client.

## Worked checks

- A completed zero-row result retains its column headers. In a row selection, **Use as output** offers JSON containing ordered column names, types and arrays of typed cell values. Database NULL is JSON `null`, empty text is `""`, and literal text NULL is `"NULL"`. Duplicate column names retain distinct ordinal positions. Integers or decimals that would lose precision use their exact decimal strings with column types. Dates and timestamps retain database precision and any reported offset. Binary cells display type and byte count and are ineligible for text output. For a single eligible cell offer the same typed JSON or an explicitly previewed text representation. Output defaults to the user’s selection.
- Changing the customer parameter keeps an earlier result labeled with its prior input and target until another run succeeds. On import the same portable query asks for an explicit local binding and parameter values. Local recall and prior results never transfer.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

[PostgreSQL transaction modes](https://www.postgresql.org/docs/current/sql-set-transaction.html) · [MySQL transaction access modes](https://dev.mysql.com/doc/refman/8.4/en/set-transaction.html) · [SQLite file URI modes](https://www.sqlite.org/uri.html)

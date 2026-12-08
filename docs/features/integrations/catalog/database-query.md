# Database queries · A native result grid

A support engineer looks up one customer’s import status beside a ticket. A founder pins today’s trial count during a launch. Both need a fast saved query, typed parameters and legible rows without opening a full database client.

## Set up the card

Choose PostgreSQL, MySQL or a user-picked SQLite file and bind a machine-local connection. Show the database and environment label prominently. Server connections require a read-only account, verified encrypted transport for remote connections, and database-enforced read-only access. SQLite opens the selected file read-only. Unsupported authentication, tunneling or access policies offer an explicit external-client handoff. Credentials, certificates, hosts, file paths, parameter history and results stay on this device. A shared template can contain reviewed query text and parameter definitions.

## Using the card

Expand into a SQL editor, schema/table picker limited to the authorized database, parameter form and results grid. Default to one read-only statement per run. Values bind as typed values. A text parameter never becomes a table name or SQL fragment. **Run** shows the effective target, reports duration and returned row count, and permits cancellation. The grid distinguishes NULL from empty text, preserves column order and exposes full cell text on selection. Show up to 200 rows per run with explicit truncation if more exist. Optional scalar view requires exactly one row and one column. Pin either view. Native editing, writes, stored routines and administrative operations stay in the user’s database client.

## Output and exceptions

**Use as output** offers a selected cell or specific rows and columns in tab-separated text with header, quoting tabs, newlines and embedded quotes. A NULL cell renders as `NULL` with its type shown in the grid. Preview the output before publishing. An empty result is a completed zero-row query. A past result keeps its time, parameter summary and environment until replaced or cleared. Timeout defaults to 30 seconds. Cancellation with unknown server status is labeled accordingly. Disallow native execution when a read-only guarantee cannot be established.

## Worked checks

- Opening a synced card on a laptop requests a local connection and never runs against a similarly named database.
- Changing the date range marks the old result as belonging to the previous inputs. A multirow response to a scalar card opens the grid with a shape warning.

## Maintained records

[Integration catalog and delivery status](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery tracker](../../../maintainers/integration-cards.md)

[PostgreSQL transaction modes](https://www.postgresql.org/docs/current/sql-set-transaction.html) · [MySQL transaction access modes](https://dev.mysql.com/doc/refman/8.4/en/set-transaction.html) · [SQLite file URI modes](https://www.sqlite.org/uri.html)

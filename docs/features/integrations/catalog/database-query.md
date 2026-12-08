# Database queries · A native result grid

A support engineer repeatedly needs an import-stage detail missing from the team's dashboard. They can run one authorized read beside the ticket. If an existing Retool view already answers the question, the [support layout](../workspace-examples.md) can use that view directly. A founder can also pin a saved scalar metric during a launch. Both saved and ad hoc queries support typed parameters.

## Connection and scope

Choose PostgreSQL, MySQL or a user-selected SQLite file. For a remote server require verified encrypted transport, an account restricted to approved read-only resources, and database-enforced read-only execution. Open SQLite files read-only. If those restrictions cannot be established, offer the user's external database client. A query that looks like a read is insufficient authorization. Writes, administrative commands and stored-routine execution belong in the external client.

Credentials, hosts, certificates, local paths and result rows stay on this device. Parameter values are forgotten unless the user enables the existing local recall for this card and connection. Clearing recall, rebinding or disconnecting erases recalled values. A template can carry reviewed SQL and parameter definitions under the sharing rules.

## Run and inspect

Expand for the permitted schema, SQL editor, typed parameter form and results grid. **Run** executes the one displayed read statement against the named database. **Save query** changes the reusable definition separately. Bind parameters as values. A customer ID containing a quote remains text and cannot supply SQL syntax or an identifier. Missing required values block Run.

Preserve row and column order. An empty result still shows its column headers. Display up to 200 rows, reporting **200 shown · more available** only when an additional row was observed. A one-row, one-column result can be pinned as a scalar. Other results use the grid. Changing a parameter leaves the old result labeled with its customer, target and run time until a new read succeeds.

**Cancel**, or a 30-second deadline measured from dispatch, requests cancellation. Acknowledge **Cancelled** or **Timed out** only when termination is confirmed. Otherwise show **Stopped waiting · server status unknown** and offer inspection in the client. Incomplete runs cannot replace completed results.

## Output

**Use as output** previews the selected cell or rows and columns. For rows, JSON carries column names and types in order and one array per row. Duplicate labels retain distinct positions. Database NULL, empty text and the literal word NULL render as `null`, `""` and `"NULL"`. Preserve precision-sensitive numbers as exact strings with their column type. Keep reported date/time precision and offset. Binary cells expose their type and byte count and are ineligible for text output. For one eligible cell, also offer plain text with its type visible in the preview.

An import restores only the SQL and parameter definitions included in the export. If the SQL was omitted, ask the user to supply it. Before Run, the recipient must bind the intended database on this device and supply the required parameter values.

[PostgreSQL transaction modes](https://www.postgresql.org/docs/current/sql-set-transaction.html) · [MySQL transaction access modes](https://dev.mysql.com/doc/refman/8.4/en/set-transaction.html) · [SQLite file URI modes](https://www.sqlite.org/uri.html)

[Card behavior](../card-behavior.md) · [Catalog](README.md) · [Tracker](../../../maintainers/integration-cards.md)

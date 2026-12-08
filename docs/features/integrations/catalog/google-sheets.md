# Google Sheets

An operator wants five inventory numbers above a supplier portal. A researcher logs a study response into the same intake table after every interview without opening an entire workbook.

## Set up and summon

Select an account, spreadsheet and sheet tab. **Range monitor** takes a bounded A1 range or named range. **Append row** requires a table with one identifiable header row and user-mapped writable columns. Preview the actual headers and range before saving. Compact shows the selected cell and its row/column label, or a table title and **Add row**. Preserve the workbook’s displayed formatting and distinguish blank, zero, formula error and unavailable value.

## Work in the card

Expand or pin to inspect the range as a keyboard-navigable grid with row/column labels. Choose cells to preview a tab-separated output in sheet row order. Enclose fields containing a tab, newline or double quote in double quotes and double any quote inside a quoted field. **Use as output** stores those displayed values or the workbook link. In append mode the form uses the mapped labels in source order. Accept strings literally by default, including a leading `=`. Explicit number fields accept a number in the shown locale. Preview typed values and destination. On success show the actual written range supplied by Sheets. Formula authoring, arbitrary cell overwrites, and sheet structure changes open in Sheets.

## When the situation changes

Reject a missing or ambiguous header, duplicate mapped headers, a moved/deleted target that cannot be identified, or an unverified append table. Keep the draft when write access is denied or the range is protected. Blank rows can split a logical table. If the detected table end differs from the reviewed preview, refresh that preview before submitting. A timeout never triggers a second row append automatically.

## Acceptance examples

- Enter `=1+2` as an interview quote. The resulting cell contains that text literally.
- Reorder intake headers while a form is open. Show the new mapping for review before sending fields to their new columns.

## Maintained records

Proposed behavior for macOS App Store, macOS Direct, and Windows. [Integration catalog](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md).

Provider documentation · [Read and write values](https://developers.google.com/workspace/sheets/api/guides/values) · [Append behavior and written range](https://developers.google.com/workspace/sheets/api/reference/rest/v4/spreadsheets.values/append).

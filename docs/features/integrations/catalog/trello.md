# Trello · Move work between named lists

**Proposed experience** · Native integration.

A content producer finishes cutting a trailer and moves its Trello card from **Editing** to **Needs captions**. A student keeps the first item on their reading board visible next to the course material. Set an account, board, and source list. Optionally choose a usual destination list on the same board. Show board and list names together in configuration and in the move preview.

## Canvas and inspector

Compact mode shows the first visible card in Trello list order, its due date if set, and position in that list. Expanding or pinning reveals ordered rows, labels as text, and the selected card's description and checklist items. Selection stays on the same card across a reorder while it still belongs to the list. **Add card** takes a title and creates it at the bottom of the configured list. **Move** names the selected card, destination list and placement at the bottom before submission. Refresh source membership after a confirmed move. Checking a checklist item changes that item alone.

**Copy card link** yields the selected Trello link. **Copy selected checklist** yields its title and item text with explicit checked states. The same selected checklist text or ordinary card link can be chosen as a native output. A board link opens in Trello for card covers, board administration and cross-board moves. Due-date completion and checklist changes are separate controls.

## Acceptance examples

- Moving the only card out produces **No cards in Editing** and a receipt linking the moved card.
- If a colleague archives or moves the selected card during review, show where it is when available. Require reselecting it before a further move. A deleted destination never defaults to the first list.

[Trello cards](https://developer.atlassian.com/cloud/trello/rest/api-group-cards/) · [Checklists](https://developer.atlassian.com/cloud/trello/rest/api-group-checklists/)

## Maintained records

[Integration catalog](../README.md) · [Shared card behavior and platform rules](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md)

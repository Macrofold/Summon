# Google Slides

A speaker rehearses a demo with their notes pinned over the app they will present. A marketer needs the current launch slide when answering a partner’s question.

## Set up and summon

Connect a Google account and choose a presentation. Select one slide or enable **Rehearsal** for sequential navigation. Bind to the slide’s identity so a deck reorder preserves selection. Compact shows deck, slide number in the last loaded order, available title and an optional thumbnail. When a slide has no title, label it by slide number. Notes remain hidden until the user opens **Speaker notes**.

## Work in the card

Expand or pin the preview to see a legible current slide, local Previous/Next and optional speaker notes. Navigation only moves the card’s rehearsal cursor. It does not advance a slideshow playing for an audience. Display **Rehearsal** beside the controls and offer **Open in Slides** for the editor or presentation controls. Keep speaker notes hidden on the pinned card until the user chooses **Show speaker notes**. Label that control so a presenter can see what will appear on a shared display. **Use as output** offers a slide link, selected slide text or separately selected speaker-note excerpt. Explicitly label the latter as private presenter material.

## When the situation changes

Slide numbers change with reordering. Preview shows current position after refresh while keeping the same object. If the slide was deleted, offer the remaining slides and preserve the card’s deck selection. Thumbnail access can expire before the deck link does. An explicit refresh may renew the visual. A protected or missing thumbnail falls back to the slide title and permitted text. Never use a temporary thumbnail URL as the share link.

## Acceptance examples

- Deck slide 3 becomes slide 6. The pinned cue remains on the same slide and updates to `6` after refresh.
- The speaker clicks Next while a colleague presents. The colleague’s slideshow stays on its current slide.

## Maintained records

Proposed behavior for macOS App Store, macOS Direct, and Windows. [Integration catalog](../README.md) · [Shared card behavior](../card-behavior.md) · [Delivery and verification](../../../maintainers/integration-cards.md).

Provider documentation · [Slide thumbnails](https://developers.google.com/workspace/slides/api/reference/rest/v1/presentations.pages/getThumbnail) · [Speaker notes](https://developers.google.com/workspace/slides/api/guides/notes).

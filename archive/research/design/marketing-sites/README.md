# Summon marketing websites

Ten complete HTML alternatives for introducing Summon: a personal desktop workspace that appears above the app you are using, keeps reusable words and tools close, and lets you continue your work. Each direction has its own page architecture, typography, visual treatment, product story, interactive illustrations, FAQs, and availability action.

Start with the [direction gallery](index.html). Its filters group the sites by light and calm, dark and focused, bold and expressive, or material and light. The gallery thumbnails summarize each visual language; open a direction to experience its actual layout and interactions. Every site links back through **All directions**.

## The ten directions

Audience descriptions are design hypotheses for comparison, not claims from user testing.

| Direction | Visual language and intended audience | Interactions to try |
| --- | --- | --- |
| [01 · Prism](01-prism.html) | Holographic foil, luminous silver, responsive light. For people drawn to a desirable personal tool with visible craft. | Move a pointer across the foil; choose Prism, Silver, or Graphite; use a Snippet; edit its reusable voice; switch Profiles. |
| [02 · Studio](02-studio.html) | Clear white surfaces, ice blue, precise hierarchy. A broad desktop audience that values calm, polished software. | Use a Snippet and reopen the workspace; compare the Browser action; switch Profiles, composition presets, and the illustrated light/dark appearance. |
| [03 · Fieldnotes](03-fieldnotes.html) | Expressive serif, warm ink, terracotta, editorial asymmetry. Writers, founders, and people who accumulate useful language and knowledge. | Edit the reusable voice, try its writing presets, and switch between Writing, Studio, and Everyday examples. |
| [04 · Blocks](04-blocks.html) | Modular geometry, lilac, tangerine, and chartreuse. Creative generalists who enjoy a tangible, personal arrangement. | Drag cards or move them with buttons and arrow keys; switch Profiles; reset the layout; change palette; choose the pieces of a composed instruction. |
| [05 · Nocturne](05-nocturne.html) | Midnight surfaces, controlled violet glow, quiet depth. People who prefer a focused evening atmosphere and dark desktop tools. | Choose a Snippet, watch the overlay step away, edit the source voice, and switch Profile examples. |
| [06 · Workshop](06-workshop.html) | Cobalt, warm paper, strong typography, graphic structure. Builders and makers who want a practical instrument with personality. | Use the workbench; edit reusable review rules; toggle Clarity, Edge cases, and Evidence to assemble an instruction. |
| [07 · Meadow](07-meadow.html) | Natural green, soft forms, spacious rhythm. Everyday users who want a comfortable home for recurring words and references. | Use the floating cards; edit the reusable tone; switch Writing, Work, and Personal Profiles; change the example appearance. |
| [08 · Signal](08-signal.html) | Technical precision, dark green, acid accents, meaningful density. Developers and frequent AI-tool users with recurring context. | Use a review Snippet; edit rules shared by two composed prompts; switch Building, Writing, and Personal Profiles. |
| [09 · Silverline](09-silverline.html) | Brushed aluminum, restrained reflections, tactile controls. People who appreciate well-made physical tools and understated software. | Explore bounded metallic tilt and gleam; choose a Snippet; edit a reusable voice; switch Profile examples. |
| [10 · Canvas](10-canvas.html) | Periwinkle, spatial collage, expressive placement. Visual thinkers and people working across creative, client, and personal contexts. | Arrange cards with dedicated drag grips or keyboard arrows; reset the arrangement; use a card; edit its voice; switch Profiles and illustrated light/dark appearance. |

## Open and use

Open `index.html` directly in a modern browser, keeping the `assets/` directory beside it. To serve the collection locally, run this from this directory:

```sh
python3 -m http.server 8000
```

Then open [http://localhost:8000/](http://localhost:8000/). No build or package installation is required. Each page contains its own CSS and JavaScript; the shared local font stylesheet and font files live in `assets/`.

Compare the complete journey: understand the promise, try the main interaction, edit an instruction, explore personal organization, and read the availability information. Consider both a wide desktop and a narrow phone viewport. Keyboard controls and reduced-motion treatments are implemented alongside pointer interactions.

## Product truth and scope

The pages introduce the current local-first product. They do not advertise unverified sync, team accounts, agents, an integration marketplace, or autonomous execution. The [research collection](https://github.com/Macrofold/Summon/tree/design/visual-language-research/archive/research/design) contains the wider product and design context.

- **Reusable text:** `@` references compose literal text from Snippets in the same Profile. They do not generate an AI answer or run a prompt. The website examples show source edits changing composed text.
- **Desktop behavior:** A successful whole-card Snippet copy resolves its references and dismisses the overlay. Browser and Direct-edition Terminal work can stay visible. Canvas Snippet cards are represented by their headers; text bodies appear in editor and composition illustrations.
- **Personal workspace:** Profiles, saved arrangements, 18 built-in themes, and custom themes provide the basis for personalization. Local use requires no account. Browser cards connect to the websites the user opens.
- **Availability:** The reviewed December 3, 2026 repository snapshot has source access and build instructions, with no public installer release listed. Every **Get Summon** action opens explanatory availability information and links to the repository and releases. macOS requires version 14 or later; live Terminal and optional Auto-Paste belong to the Direct edition. The Mac App Store edition copies for manual paste. Windows implementation exists with release verification still in progress.
- **Illustration boundary:** These are working page illustrations, not exact native-app screenshots. Their demonstrations place example text inside the page; they do not control the operating system, read or write the clipboard, or send example text to a service. Holographic, iridescent, and metallic finishes are website art direction, not a claim that the native app currently ships those materials.

## Implementation and assets

The collection uses plain HTML, inline CSS, inline JavaScript, and code-drawn product scenes. It includes no external JavaScript, framework, analytics, tracking, or remote font dependency. Repository and benchmark links navigate to external sites only when followed.

Inter, Manrope, Space Grotesk, Newsreader, and Instrument Serif are bundled as local WOFF2 files, with system fallbacks. Their license texts and source attribution are included in [assets/FONT-LICENSES.txt](assets/FONT-LICENSES.txt). Keep that file with redistributed assets.

## Official benchmarks and design lessons

These first-party websites were inspected during implementation. The lessons below are our interpretation of their presentation, not an endorsement or a claim that their design has been copied.

| Benchmark | Observed emphasis and interpretation for Summon |
| --- | --- |
| [Raycast](https://www.raycast.com/) | A clear product category, keyboard identity, and direct action. Summon should explain its desktop behavior early and make the central workflow demonstrable. |
| [Craft](https://www.craft.do/) | Personal-tool appeal supported by concrete writing, planning, and creative uses. Warmth becomes persuasive when visitors recognize something they actually do. |
| [Figma](https://www.figma.com/) | Expressive creative presentation alongside specific capabilities. Color and spatial play can communicate ownership while the product explanation stays precise. |
| [Notion Notes](https://www.notion.com/notes) | Familiar jobs and straightforward questions structure a broad productivity story. Summon benefits from recognizable examples and clear answers about where it fits. |
## Verification and practical limits

Reviewed December 3, 2026. All ten pages and the gallery received source review for product accuracy, structure, local links, unique IDs, ARIA references, and inline JavaScript syntax. The HTML structure and JavaScript checks passed for all eleven documents.

The ten sites were rendered in Chrome at a desktop viewport around 1,348px wide and in a 390px content viewport. All ten had matching viewport and document scroll widths after review. Prism, Blocks, Canvas, the shared availability dialog, and the gallery also received 320px checks. The phone-width checks used a constrained browser frame; they are responsive-layout checks, not physical-phone or touch-device certification.

| Direction | Browser interaction exercised |
| --- | --- |
| Prism | Pointer-controlled tilt and light position; Snippet dismissal/reopening; editable composed text; phone availability dialog and Escape focus return. |
| Studio | Snippet text shown in the example app, workspace dismissal and focus return; Browser-card action keeps the workspace visible. |
| Fieldnotes | Editing the source changes the composed text; editorial phone layout and the separate FAQ/closing sections inspected. |
| Blocks | Pointer dragging, arrow-key movement, explicit movement buttons, and a narrow arrangement viewport. |
| Nocturne | Editing the voice changes the review example; Snippet activation returns to the illustrated app; decorative lighting stays within the phone viewport. |
| Workshop | Edited rule text and paragraph breaks survive preset additions; exact-line preset states remain accurate; the hero review uses the current source. |
| Meadow | Edited voice appears in the review example; dark appearance updates the Profile illustration. |
| Signal | Edited rules update the composed review and the selected hero Snippet; phone layout inspected. |
| Silverline | Pointer tilt and moving metallic highlight; Snippet activation reveals the example text. |
| Canvas | Pointer dragging and keyboard movement; moved cards retain foreground order; title activation shows example text and dismisses the workspace. |

The gallery’s filters and return links were exercised. The shared availability dialog was inspected at phone widths, including scrolling, Escape dismissal, and return of focus to its trigger. Local fonts loaded during review.

Reduced-motion and keyboard treatments are present in the source. This review does not establish formal WCAG conformance, performance scores, Safari/Firefox compatibility, physical-device behavior, or conversion results. Those require targeted measurements or user sessions. The audience descriptions and direction preferences remain design judgments; none is presented as a measured winning variant.

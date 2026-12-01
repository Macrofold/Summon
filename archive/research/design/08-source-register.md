# Source register and image provenance

Research checked **1 December 2026**. The corpus contains **24 companies**, **87 company sources**, **10 cross-cutting sources**, and **48 attributed reference images**. The six original concept boards are a separate category of proposal, not evidence of a third-party interface.

The machine-readable [sources.json](sources.json) preserves exact source and download URLs, dates/status, credits, image dimensions, processing, SHA-256 file hashes, and links to the relevant company study. The [visual atlas](visual-atlas.html) makes the images browsable offline. This register is an index of evidence, not a ranking or a claim that every interface was tested hands-on.

## How to read the evidence

- **Current live guidance:** an official page was available at retrieval; an undated page does not prove a 2026 redesign.
- **Dated product evidence:** launch notes, update notes, and screenshots support the specific version and date described. Promotional composites do not establish measured usability or release verification.
- **Historical design rationale:** older first-party case studies remain useful for their decisions and tradeoffs. They are not represented as the newest visual state.
- **Original Summon proposals:** concept boards and recommendations synthesize the research; they are not shipped behavior or verified user preferences.
- **Attribution and use:** credits identify the source owner. They do not grant permission to reuse third-party images, logos, fonts, or layouts in the shipped app or marketing site.

Source IDs are namespaced in this combined register because company studies use local IDs that sometimes overlap. `SYS-` = platform/system study; `DES-` = productivity/desktop study; `BR-` = brand/marketing study; `X-` = cross-cutting research/standards. `study_local_id` preserves the original ID.

## Platforms & systems

Full analysis: [01-platform-and-system-design.md](company-studies/01-platform-and-system-design.md).

### Apple

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| SYS-A1 | [macOS 27 Golden Gate](https://www.apple.com/os/macos/) | Current page, retrieved 2026-12-01 |
| SYS-A2 | [Materials — Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/materials.md) | Current living guideline, no publication date shown |
| SYS-A3 | [Apple unveils next generation of Apple Intelligence, Siri AI, and more](https://www.apple.com/newsroom/2026/06/apple-unveils-next-generation-of-apple-intelligence-siri-ai-and-more/) | June 2026 announcement |
| SYS-A4 | [Apple introduces a delightful and elegant new software design](https://www.apple.com/newsroom/2025/06/apple-introduces-a-delightful-and-elegant-new-software-design/) | 2025-06-09; origin/history, not latest release |

### Google

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| SYS-G1 | [Better, Easier, Emotional UX](https://design.google/library/expressive-material-design-google-research) | 2025 research article; current page inspected |
| SYS-G2 | [Android and Wear OS are getting a big refresh](https://blog.google/products-and-platforms/platforms/android/material-3-expressive-android-wearos-launch/) | 2025-05-13 |
| SYS-G3 | [Material Design 3](https://m3.material.io/) | Search-indexed current page includes May 19, 2026 updates; direct extraction JS-only |
| SYS-G4 | [Google named Fast Company’s Design Company of the Year](https://design.google/library/design-company-of-year-2026) | 2026 award reported by Google; not independently scored here |

### Microsoft

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| SYS-M1 | [Material — Fluent 2](https://fluent2.microsoft.design/material) | Current living guideline; publication date not shown |
| SYS-M2 | [Typography — Fluent 2](https://fluent2.microsoft.design/typography/) | Current living guideline; publication date not shown |
| SYS-M3 | [Motion — Fluent 2](https://fluent2.microsoft.design/motion/) | Current living guideline; publication date not shown |
| SYS-M4 | [Elevation — Fluent 2](https://fluent2.microsoft.design/elevation) | Current living guideline; publication date not shown |

### Adobe

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| SYS-AD1 | [Spectrum is Adobe’s design system](https://spectrum.adobe.com/getting-started/introduction) | Current living guideline; Spectrum 2 identified as current expression |
| SYS-AD2 | [Typography system](https://spectrum.adobe.com/page/body) | Current living guideline; no publication date shown |
| SYS-AD3 | [Motion](https://spectrum.adobe.com/foundations/behavior/motion) | Current living guideline; no publication date shown |
| SYS-AD4 | [Introducing Spectrum 2](https://adobe.design/ideas/introducing-spectrum-2) | 2023-12-12 confirmed by HTML publication-date metadata; historical rationale/concepts |

### IBM

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| SYS-I1 | [Color — Carbon](https://www.carbondesignsystem.com/building-blocks/foundations/color/overview) | Page shows last updated 2026-09-25 |
| SYS-I2 | [Typography — Carbon](https://www.carbondesignsystem.com/building-blocks/foundations/typography/overview) | Page shows last updated 2026-09-29 |
| SYS-I3 | [Designing overview — Carbon](https://www.carbondesignsystem.com/getting-started/designing/overview) | Page shows last updated 2026-09-25 |
| SYS-I4 | [Color guidelines — Carbon](https://www.carbondesignsystem.com/building-blocks/foundations/color/guidelines) | Page shows last updated 2026-09-25 |

### Atlassian

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| SYS-AT1 | [Atlassian UI refresh updates and how to apply them](https://atlassian.design/whats-new/atlassian-ui-refresh-updates/) | 2025-04-22; rollout state is historical |
| SYS-AT2 | [Typography](https://atlassian.design/foundations/typography/) | Current living guideline; no publication date shown |
| SYS-AT3 | [Motion](https://atlassian.design/foundations/motion/) | Current living guideline; motion tokens marked Early Access |
| SYS-AT4 | [Foundations](https://atlassian.design/resources/) | Current living guideline; no publication date shown |

### Slack

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| SYS-S1 | [No Small Task: Evolving the Way Millions Catch Up in Slack](https://slack.design/articles/no-small-task-evolving-the-way-millions-catch-up-in-slack/) | 2026 article; asset paths show 2026-04; exact day not asserted |
| SYS-S2 | [Should we make it a preference?](https://slack.design/articles/should-we-make-it-a-preference-on-customization-defaults-and-accessibility/) | 2025-era essay; current primary page inspected; exact day not asserted |
| SYS-S3 | [Slack for iOS 26](https://slack.com/blog/news/redesigning-slack-ios26) | 2025-11-18; explicitly iOS, not desktop rollout evidence |
| SYS-S4 | [Our team](https://slack.design/team/) | Current design team page |

### Canva

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| SYS-C1 | [Introducing Visual Suite 2.0](https://www.canva.com/newsroom/news/canva-create-2025/) | 2025 launch; architectural context, not latest launch |
| SYS-C2 | [Introducing Canva’s Creative Operating System](https://www.canva.com/newsroom/news/creative-operating-system/) | 2025 launch corroborated by Canva 2025 year-in-review |
| SYS-C3 | [Introducing AI Controls: Your creativity, your call](https://www.canva.com/newsroom/news/ai-controls-canva/) | 2026-11-19 from newsroom listing; primary article inspected |
| SYS-C4 | [Everything you need to know about the Canva glow up](https://www.canva.com/newsroom/news/glow-up/) | Historical 2024-era redesign rationale; not current-release evidence |

## Desktop & productivity

Full analysis: [02-productivity-and-desktop-craft.md](company-studies/02-productivity-and-desktop-craft.md).

### Linear

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| DES-L1 | [A calmer interface for a product in motion](https://linear.app/now/behind-the-latest-design-refresh) | 2026-03-12 |
| DES-L2 | [How we redesigned the Linear UI (part II)](https://linear.app/now/how-we-redesigned-the-linear-ui) | 2024-03-28; Historical foundation |
| DES-L3 | [UI refresh](https://linear.app/changelog/2026-03-12-ui-refresh) | 2026-03-12 |

### Notion

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| DES-N1 | [Updating the design of Notion pages](https://www.notion.com/blog/updating-the-design-of-notion-pages) | 2026-03-18 |
| DES-N2 | [What is a block?](https://www.notion.com/help/what-is-a-block) | Undated live page / asset; publication date not established; Undated current page; checked on retrieval date |
| DES-N3 | [Current marketing homepage](https://www.notion.com/) | Undated live page / asset; publication date not established; Undated current page; checked on retrieval date |

### Raycast

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| DES-R1 | [The New Raycast](https://www.raycast.com/blog/the-new-raycast) | 2026-05-14 |
| DES-R2 | [A Technical Deep Dive Into the New Raycast](https://www.raycast.com/blog/a-technical-deep-dive-into-the-new-raycast) | 2026-05-14 |
| DES-R3 | [New in Raycast v2](https://manual.raycast.com/new-in-v2) | Undated live page / asset; publication date not established; Undated current page; checked on retrieval date |

### Cultured Code (Things)

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| DES-T1 | [Things for OS 26](https://culturedcode.com/things/blog/2025/09/things-for-os-26/) | 2025-09-15; Historical foundation |
| DES-T2 | [Things for Touch Macs](https://culturedcode.com/things/blog/2026/11/things-for-touch-macs/) | 2026-11-24 |
| DES-T3 | [Things features](https://culturedcode.com/things/features/) | Undated live page / asset; publication date not established; Undated current page; checked on retrieval date |
| DES-T4 | [Things product page and design recognition](https://culturedcode.com/things/) | Undated live page / asset; publication date not established; Undated current page; checked on retrieval date |

### Craft

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| DES-C1 | [Dark Mode Improvements and OS 27 Updates](https://www.craft.do/blog/craft-update-3-6-5) | 2026-09-15 |
| DES-C2 | [The Liquid Glass Update and more](https://www.craft.do/blog/craft-update-3-2-6) | 2025-09-15; Historical foundation |

### Shiny Frog (Bear)

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| DES-B1 | [Bear turns 10, and it still feels like day one](https://blog.bear.app/2026/11/bear-turns-10-and-it-still-feels-like-day-one/) | 2026-11-03 |
| DES-B2 | [Bear product page](https://bear.app/) | Undated live page / asset; publication date not established; Undated current page; checked on retrieval date |
| DES-B3 | [About free and Pro themes in Bear](https://bear.app/faq/about-free-and-pro-themes-in-bear/) | Undated live page / asset; publication date not established; Undated current page; checked on retrieval date |
| DES-B4 | [Bear glass update](https://blog.bear.app/2025/09/bear-is-now-com-paw-tible-with-new-oses-with-adapted-glassy-look/) | 2025-09-17; Historical foundation |

### Doist (Todoist)

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| DES-D1 | [2026 Changelog](https://www.todoist.com/help/todoist/product-updates/2026-changelog-HD3jJAtLd) | 2026-11-27 |
| DES-D2 | [Todoist Features](https://www.todoist.com/features) | Undated live page / asset; publication date not established; Undated current page; checked on retrieval date |
| DES-D3 | [Todoist homepage](https://www.todoist.com/) | Undated live page / asset; publication date not established; Undated current page; checked on retrieval date |

### Readdle (Spark)

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| DES-S1 | [What is new in Spark Desktop 3.27.5](https://sparkmailapp.com/help/tips-tricks/whats-new-in-spark-desktop-3275) | Undated live page / asset; publication date not established; Undated current page; checked on retrieval date |
| DES-S2 | [Spark vs. Spark Classic](https://sparkmailapp.com/blog/spark-vs-spark-classic) | 2026-04-27 |
| DES-S3 | [Spark homepage](https://sparkmailapp.com/) | Undated live page / asset; publication date not established; Undated current page; checked on retrieval date |

## Brand & marketing

Full analysis: [03-brand-and-marketing-craft.md](company-studies/03-brand-and-marketing-craft.md).

### OpenAI

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| BR-OA1 | [OpenAI design guidelines](https://openai.com/brand/) | Undated live page / asset; publication date not established |
| BR-OA2 | [GPT-6 and Intelligent UI for everyone](https://openai.com/index/gpt-6-for-everyone/) | 2026-10-07 |
| BR-OA3 | [OpenAI DevDay 2025](https://studiodumbar.com/work/openai-devday-2025) | 2025 case study |

### Anthropic

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| BR-AN1 | [Anthropic identity case study](https://geist.co/work/anthropic) | 2023 launch-era identity; undated case study |
| BR-AN2 | [Introducing Claude Design](https://www.anthropic.com/news/claude-design-anthropic-labs) | 2026-04-17 |
| BR-AN3 | [Claude Design product page](https://claude.com/product/design) | Undated live page / asset; publication date not established |
| BR-AN4 | [Get started with Claude Design](https://support.claude.com/en/articles/14604416-get-started-with-claude-design) | 2026-10-30 |

### Squarespace

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| BR-SQ1 | [Introducing Foundations](https://newsroom.squarespace.com/blog/introducing-foundations-squarespaces-updated-brand-guidelines) | 2026-05-20 |
| BR-SQ2 | [Behind the Build: Squarespace Foundations](https://www.squarespace.com/blog/squarespace-foundations-build) | 2026-05-20 |
| BR-SQ3 | [Foundations motion](https://brand.squarespace.com/motion) | Undated live page / asset; publication date not established |

### Figma

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| BR-FI1 | [Our approach to designing UI3](https://www.figma.com/blog/our-approach-to-designing-ui3/) | 2024-10-01 |
| BR-FI2 | [Config 2026 recap](https://www.figma.com/blog/config-2026-recap/) | 2026-06-24 |
| BR-FI3 | [Access tools from the toolbar](https://help.figma.com/hc/en-us/articles/360041064174-Access-design-tools-from-the-toolbar) | Undated live page / asset; publication date not established |

### Framer

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| BR-FR1 | [Homepage](https://www.framer.com/) | Undated live page / asset; publication date not established |
| BR-FR2 | [Fixing the mega menu diagonal problem](https://www.framer.com/blog/cursor-trajectory/) | 2026-08-20 |
| BR-FR3 | [Reduced motion settings](https://www.framer.com/help/articles/reduced-motion-settings/) | Undated live page / asset; publication date not established |
| BR-FR4 | [Interactive website examples](https://www.framer.com/blog/interactive-websites/) | 2025-05-15 |

### Webflow

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| BR-WE1 | [Designing a product for pros](https://webflow.com/blog/designing-a-product-for-pros) | Updated 2025-10-24; discusses 2023 redesign |
| BR-WE2 | [2026 builder keynote](https://webflow.com/blog/2026-builder-keynote) | 2026 |
| BR-WE3 | [The little things that count](https://webflow.com/blog/2026-conf-paper-cuts-room) | 2026 |

### Vercel

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| BR-VE1 | [Geist introduction](https://vercel.com/geist/introduction) | Undated live page / asset; publication date not established |
| BR-VE2 | [Geist typography](https://vercel.com/geist/typography) | Undated live page / asset; publication date not established |
| BR-VE3 | [Geist colors](https://vercel.com/geist/colors) | Undated live page / asset; publication date not established |
| BR-VE4 | [Geist materials](https://vercel.com/geist/materials) | Undated live page / asset; publication date not established |
| BR-VE5 | [Introducing Geist Serif](https://vercel.com/blog/introducing-geist-serif) | 2026-10-30 |
| BR-VE6 | [Dashboard redesign becomes default](https://vercel.com/changelog/dashboard-navigation-redesign-rollout) | 2026-02-26 |

### Dropbox

| ID | Primary source | Publication / update status |
| --- | --- | --- |
| BR-DR1 | [Typography](https://brand.dropbox.com/typography) | Undated live page / asset; publication date not established |
| BR-DR2 | [Color](https://brand.dropbox.com/color) | Undated live page / asset; publication date not established |
| BR-DR3 | [Motion](https://brand.dropbox.com/motion) | Undated live page / asset; publication date not established |
| BR-DR4 | [Building the new Dropbox experience](https://dropbox.tech/machine-learning/how-aiassisted-development-helped-us-build-the-new-dropbox-experience) | 2026-11-05 |

## Cross-cutting standards and foundational research

Standards pages below are current explanations consulted on the research date. Their age does not make a visual language modern or outdated. The historical research is used for interaction rationale only.

| ID | Source | Date and status |
| --- | --- | --- |
| X-R01 | [WCAG 2.2: Contrast (Minimum)](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) | Current understanding page; retrieved 2026-12-01 |
| X-R02 | [WCAG 2.2: Non-text Contrast](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html) | Current understanding page; retrieved 2026-12-01 |
| X-R03 | [WCAG 2.2: Target Size (Minimum)](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html) | Current understanding page; retrieved 2026-12-01 |
| X-R04 | [WCAG 2.2: Dragging Movements](https://www.w3.org/WAI/WCAG22/Understanding/dragging-movements.html) | Current understanding page; retrieved 2026-12-01 |
| X-R05 | [WCAG 2.2: Focus Not Obscured (Minimum)](https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html) | Current understanding page; retrieved 2026-12-01 |
| X-R06 | [WCAG 2.2: Content on Hover or Focus](https://www.w3.org/WAI/WCAG22/Understanding/content-on-hover-or-focus.html) | Current understanding page; retrieved 2026-12-01 |
| X-R07 | [Data Mountain: Using Spatial Memory for Document Management](https://www.microsoft.com/en-us/research/publication/data-mountain-using-spatial-memory-for-document-management/) | 1998; historical interaction research, not a modern visual reference |
| X-R08 | [Memory Recognition and Recall in User Interfaces](https://www.nngroup.com/articles/recognition-and-recall/) | 2024-01-15; retrieved 2026-12-01 |
| X-R09 | [Progressive Disclosure](https://www.nngroup.com/articles/progressive-disclosure/) | 2006-12-03; foundational interaction guidance, not current visual styling |
| X-R10 | [Web Vitals](https://web.dev/articles/vitals) | Published 2020-05-04; updated 2024-10-31; current page checked 2026-12-01 |

## Image-by-image provenance

All 48 images were visually inspected by the researcher responsible for the corresponding company study. Dimensions and file hashes were independently recomputed while building this register. Images are stored locally for review; the original page and asset links remain external. `Original asset` is the URL found in source evidence; `Downloaded asset` is the exact request used to obtain the research copy.

### SYS-IMG-01 · Apple · apple-macos27-materials.jpg

[apple-macos27-materials.jpg](images/references/apple-macos27-materials.jpg) — Mail content and controls in Apple’s current macOS 27 presentation.

- **Source:** [page](https://www.apple.com/os/macos/) · [original asset](https://www.apple.com/v/os/g/images/macos/highlights/liquid_glass__bf6kssw93vrm_large.jpg) · [downloaded asset](https://www.apple.com/v/os/g/images/macos/highlights/liquid_glass__bf6kssw93vrm_large.jpg).
- **Credit / kind:** Apple · Current product marketing illustration.
- **Date:** 2026; retrieved 2026-12-01.
- **Local file:** 1260 × 680 px; JPEG; 125,406 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-02 · Apple · apple-macos27-contextual-overlay.jpg

[apple-macos27-contextual-overlay.jpg](images/references/apple-macos27-contextual-overlay.jpg) — Contextual Visual Intelligence actions next to a selected image.

- **Source:** [page](https://www.apple.com/os/macos/) · [original asset](https://www.apple.com/v/os/g/images/macos/siri/mac__16rdvryuvv6e_large.jpg) · [downloaded asset](https://www.apple.com/v/os/g/images/macos/siri/mac__16rdvryuvv6e_large.jpg).
- **Credit / kind:** Apple · Current product marketing illustration.
- **Date:** 2026; retrieved 2026-12-01.
- **Local file:** 696 × 452 px; JPEG; 71,601 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-03 · Google · google-m3-expressive-components.jpg

[google-m3-expressive-components.jpg](images/references/google-m3-expressive-components.jpg) — Material 3 Expressive mobile component and screen examples.

- **Source:** [page](https://design.google/library/expressive-material-design-google-research) · [original asset](https://storage.googleapis.com/gd-prod/images/9eb4679b-45ac-4202-9749-deae98c5b904.799a99c1196c2fd4.webp) · [downloaded asset](https://storage.googleapis.com/gd-prod/images/9eb4679b-45ac-4202-9749-deae98c5b904.799a99c1196c2fd4.webp).
- **Credit / kind:** Google · Research/design-system illustration.
- **Date:** 2025; retrieved 2026-12-01.
- **Local file:** 1600 × 800 px; JPEG; 225,724 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-04 · Google · google-expressive-email.jpg

[google-expressive-email.jpg](images/references/google-expressive-email.jpg) — Expressive email concept from Google’s 2025 research. Its “4x faster” badge is a publisher study claim, not a measured result for Summon or a universal outcome.

- **Source:** [page](https://design.google/library/expressive-material-design-google-research) · [original asset](https://storage.googleapis.com/gd-prod/images/d651bb02-a503-448d-b70e-968ecfaa266c.799a99c1196c2fd4.webp) · [downloaded asset](https://storage.googleapis.com/gd-prod/images/d651bb02-a503-448d-b70e-968ecfaa266c.799a99c1196c2fd4.webp).
- **Credit / kind:** Google · Research concept, not a claim about current Gmail.
- **Date:** 2025; retrieved 2026-12-01.
- **Local file:** 1280 × 1600 px; JPEG; 138,639 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-05 · Microsoft · microsoft-fluent-acrylic.jpg

[microsoft-fluent-acrylic.jpg](images/references/microsoft-fluent-acrylic.jpg) — Fluent Acrylic material example.

- **Source:** [page](https://fluent2.microsoft.design/material) · [original asset](https://fluent2websitecdn.azureedge.net/cdn/designlanguage-material-acrylic-01.B607uS6o.webp) · [downloaded asset](https://fluent2websitecdn.azureedge.net/cdn/designlanguage-material-acrylic-01.B607uS6o.webp).
- **Credit / kind:** Microsoft · Current design-system illustration.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 1536 × 940 px; JPEG; 53,356 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-06 · Microsoft · microsoft-fluent-mica.jpg

[microsoft-fluent-mica.jpg](images/references/microsoft-fluent-mica.jpg) — Fluent’s empty dark and light Mica panels illustrating wallpaper-tinted opaque material.

- **Source:** [page](https://fluent2.microsoft.design/material) · [original asset](https://fluent2websitecdn.azureedge.net/cdn/designlanguage-material-mica-01.pb5eTBl_.webp) · [downloaded asset](https://fluent2websitecdn.azureedge.net/cdn/designlanguage-material-mica-01.pb5eTBl_.webp).
- **Credit / kind:** Microsoft · Current design-system illustration.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 1536 × 940 px; JPEG; 79,035 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-07 · Adobe · adobe-spectrum2-components.jpg

[adobe-spectrum2-components.jpg](images/references/adobe-spectrum2-components.jpg) — Spectrum 2 introductory component montage, published December 12, 2023; historical system rationale paired here with current Spectrum guidance.

- **Source:** [page](https://adobe.design/ideas/introducing-spectrum-2) · [original asset](https://adobe.design/ideas/media_117cc15fc21bedc0dbedc2e0243e25cbd53c1d2a9.jpg?width=1400&format=pjpg&optimize=medium) · [downloaded asset](https://adobe.design/ideas/media_117cc15fc21bedc0dbedc2e0243e25cbd53c1d2a9.jpg?width=1400&format=pjpg&optimize=medium).
- **Credit / kind:** Adobe · Historical system-introduction illustration; current system documented separately.
- **Date:** 2023-12-12; retrieved 2026-12-01.
- **Local file:** 1400 × 1050 px; JPEG; 159,910 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-08 · Adobe · adobe-spectrum2-type-roles.jpg

[adobe-spectrum2-type-roles.jpg](images/references/adobe-spectrum2-type-roles.jpg) — Current Spectrum component typography roles: pills, input and toast.

- **Source:** [page](https://spectrum.adobe.com/page/body) · [original asset](https://spectrum.adobe.com/page/media_114c9ac62642286319d93c86aba5097a85752c1a0.png?width=1200&format=png&optimize=medium) · [downloaded asset](https://spectrum.adobe.com/page/media_114c9ac62642286319d93c86aba5097a85752c1a0.png?width=1200&format=png&optimize=medium).
- **Credit / kind:** Adobe · Current design-system illustration.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 1200 × 600 px; JPEG; 59,478 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-09 · IBM · ibm-carbon-light.jpg

[ibm-carbon-light.jpg](images/references/ibm-carbon-light.jpg) — Carbon dashboard in its White theme.

- **Source:** [page](https://www.carbondesignsystem.com/building-blocks/foundations/color/overview) · [original asset](https://cdn.carbondesignsystem.com/cxp-prod-payload-cms/color-overview-themes-white.png) · [downloaded asset](https://cdn.carbondesignsystem.com/cxp-prod-payload-cms/color-overview-themes-white.png).
- **Credit / kind:** IBM · Current design-system illustration.
- **Date:** 2026-09-25 (page update); retrieved 2026-12-01.
- **Local file:** 1600 × 1066 px; JPEG; 113,207 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-10 · IBM · ibm-carbon-dark.jpg

[ibm-carbon-dark.jpg](images/references/ibm-carbon-dark.jpg) — The corresponding Carbon dashboard in Gray 90.

- **Source:** [page](https://www.carbondesignsystem.com/building-blocks/foundations/color/overview) · [original asset](https://cdn.carbondesignsystem.com/cxp-prod-payload-cms/color-overview-themes-gray90.png) · [downloaded asset](https://cdn.carbondesignsystem.com/cxp-prod-payload-cms/color-overview-themes-gray90.png).
- **Credit / kind:** IBM · Current design-system illustration.
- **Date:** 2026-09-25 (page update); retrieved 2026-12-01.
- **Local file:** 1600 × 1066 px; JPEG; 120,800 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-11 · Atlassian · atlassian-jira-refresh.jpg

[atlassian-jira-refresh.jpg](images/references/atlassian-jira-refresh.jpg) — Jira screen illustrating the refreshed Atlassian typography, icons and controls.

- **Source:** [page](https://atlassian.design/whats-new/atlassian-ui-refresh-updates/) · [original asset](https://atlassian.design/assets/829578028a8c/static/jira-screen-new-styles-fb273e94e629d50d5d3885d03ecb5624.png) · [downloaded asset](https://atlassian.design/assets/829578028a8c/static/jira-screen-new-styles-fb273e94e629d50d5d3885d03ecb5624.png).
- **Credit / kind:** Atlassian · 2025 release illustration; rollout caveats apply.
- **Date:** 2025-04-22; retrieved 2026-12-01.
- **Local file:** 1404 × 748 px; JPEG; 115,623 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-12 · Atlassian · atlassian-type-refresh.jpg

[atlassian-type-refresh.jpg](images/references/atlassian-type-refresh.jpg) — Comparison of previous typography and Atlassian Sans/Mono.

- **Source:** [page](https://atlassian.design/whats-new/atlassian-ui-refresh-updates/) · [original asset](https://atlassian.design/assets/829578028a8c/static/typography-styles-b889dbaf6f13264e69cfaf26022e5768.png) · [downloaded asset](https://atlassian.design/assets/829578028a8c/static/typography-styles-b889dbaf6f13264e69cfaf26022e5768.png).
- **Credit / kind:** Atlassian · 2025 release illustration.
- **Date:** 2025-04-22; retrieved 2026-12-01.
- **Local file:** 1404 × 740 px; JPEG; 96,750 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-13 · Slack · slack-activity-overview.jpg

[slack-activity-overview.jpg](images/references/slack-activity-overview.jpg) — Slack Activity interface from the Activity 2.0 design account.

- **Source:** [page](https://slack.design/articles/no-small-task-evolving-the-way-millions-catch-up-in-slack/) · [original asset](https://slack.design/wp-content/uploads/sites/8/2026/04/Hero-Image-1-1.png?w=1400) · [downloaded asset](https://slack.design/wp-content/uploads/sites/8/2026/04/Hero-Image-1-1.png?w=1400).
- **Credit / kind:** Slack · Product design case-study image.
- **Date:** 2026 (article; asset path April); retrieved 2026-12-01.
- **Local file:** 1400 × 787 px; JPEG; 180,119 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-14 · Slack · slack-activity-saved-views.jpg

[slack-activity-saved-views.jpg](images/references/slack-activity-saved-views.jpg) — Saved Views controls in the Activity design case study.

- **Source:** [page](https://slack.design/articles/no-small-task-evolving-the-way-millions-catch-up-in-slack/) · [original asset](https://slack.design/wp-content/uploads/sites/8/2026/04/Saved-Views.png) · [downloaded asset](https://slack.design/wp-content/uploads/sites/8/2026/04/Saved-Views.png).
- **Credit / kind:** Slack · Product design case-study image.
- **Date:** 2026 (article; asset path April); retrieved 2026-12-01.
- **Local file:** 1200 × 900 px; JPEG; 131,400 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-15 · Canva · canva-visual-suite.jpg

[canva-visual-suite.jpg](images/references/canva-visual-suite.jpg) — Canva’s 2025 Visual Suite launch composition showing content, format choices and collaborator cursors; a marketing illustration, not a current live-app capture.

- **Source:** [page](https://www.canva.com/newsroom/news/canva-create-2025/) · [original asset](https://content-management-files.canva.com/4e5a9c81-05a4-41dd-91ef-8d2fa41b9af4/Doctopus_Still1.png) · [downloaded asset](https://content-management-files.canva.com/4e5a9c81-05a4-41dd-91ef-8d2fa41b9af4/Doctopus_Still1.png).
- **Credit / kind:** Canva · 2025 product launch illustration.
- **Date:** 2025; retrieved 2026-12-01.
- **Local file:** 1600 × 900 px; JPEG; 219,163 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### SYS-IMG-16 · Canva · canva-editor-tools-2026.jpg

[canva-editor-tools-2026.jpg](images/references/canva-editor-tools-2026.jpg) — Canva editor with contextual image tools beside a fashion design.

- **Source:** [page](https://www.canva.com/newsroom/news/ai-controls-canva/) · [original asset](https://content-management-files.canva.com/353cf1a7-2068-4f24-b21b-00dcfe1c18bc/OffSwitch2.png) · [downloaded asset](https://content-management-files.canva.com/353cf1a7-2068-4f24-b21b-00dcfe1c18bc/OffSwitch2.png).
- **Credit / kind:** Canva · Current product article screenshot.
- **Date:** 2026-11-19; retrieved 2026-12-01.
- **Local file:** 1600 × 900 px; JPEG; 166,695 bytes.
- **Processing:** Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### DES-IMG-01 · Linear · linear-2026-sidebar.webp

[linear-2026-sidebar.webp](images/references/linear-2026-sidebar.webp) — Before-and-after sidebar study: reduced icon prominence and muted navigation.

- **Source:** [page](https://linear.app/now/behind-the-latest-design-refresh) · [original asset](https://webassets.linear.app/images/ornj730p/production/b6d6be14c96978b10553cfb9205be1065087e793-3904x2720.png?q=95&auto=format&dpr=2) · [downloaded asset](https://webassets.linear.app/images/ornj730p/production/b6d6be14c96978b10553cfb9205be1065087e793-3904x2720.png?w=1400&fm=webp&q=85).
- **Credit / kind:** Linear · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** 2026-03-12; retrieved 2026-12-01.
- **Local file:** 1400 × 975 px; WEBP; 21,324 bytes.
- **Processing:** Official CDN rendition requested with w=1400&fm=webp&q=85. Full composition preserved; no cropping or local pixel edits.

### DES-IMG-02 · Linear · linear-2026-surfaces.webp

[linear-2026-surfaces.webp](images/references/linear-2026-surfaces.webp) — Before-and-after surface study: softer separators between work areas.

- **Source:** [page](https://linear.app/now/behind-the-latest-design-refresh) · [original asset](https://webassets.linear.app/images/ornj730p/production/67561baa677fbc429d94edd080e95aecabb6bae2-3904x2720.png?q=95&auto=format&dpr=2) · [downloaded asset](https://webassets.linear.app/images/ornj730p/production/67561baa677fbc429d94edd080e95aecabb6bae2-3904x2720.png?w=1400&fm=webp&q=85).
- **Credit / kind:** Linear · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** 2026-03-12; retrieved 2026-12-01.
- **Local file:** 1400 × 975 px; WEBP; 19,588 bytes.
- **Processing:** Official CDN rendition requested with w=1400&fm=webp&q=85. Full composition preserved; no cropping or local pixel edits.

### DES-IMG-03 · Notion · notion-2026-page-rhythm.webp

[notion-2026-page-rhythm.webp](images/references/notion-2026-page-rhythm.webp) — Project kickoff page illustrating reading rhythm and content hierarchy.

- **Source:** [page](https://www.notion.com/blog/updating-the-design-of-notion-pages) · [original asset](https://images.ctfassets.net/spoqsaf9291f/7qPv9ZQVCbHjMCVcv7FSM7/dcbd1b1d296c983d1b374e83d4831db2/2.png?fm=webp&q=55&w=1920) · [downloaded asset](https://images.ctfassets.net/spoqsaf9291f/7qPv9ZQVCbHjMCVcv7FSM7/dcbd1b1d296c983d1b374e83d4831db2/2.png?fm=webp&q=55&w=1920).
- **Credit / kind:** Notion · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** 2026-03-18; retrieved 2026-12-01.
- **Local file:** 958 × 1500 px; WEBP; 145,588 bytes.
- **Processing:** Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### DES-IMG-04 · Notion · notion-2026-adjacent-spacing.webp

[notion-2026-adjacent-spacing.webp](images/references/notion-2026-adjacent-spacing.webp) — Mixed paragraphs and lists illustrating context-sensitive spacing.

- **Source:** [page](https://www.notion.com/blog/updating-the-design-of-notion-pages) · [original asset](https://images.ctfassets.net/spoqsaf9291f/52L59S6ncAlazQktHVG0gX/14453bb3afd68f48691618fe527a4101/7.png?fm=webp&q=55&w=3840) · [downloaded asset](https://images.ctfassets.net/spoqsaf9291f/52L59S6ncAlazQktHVG0gX/14453bb3afd68f48691618fe527a4101/7.png?fm=webp&q=55&w=3840).
- **Credit / kind:** Notion · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** 2026-03-18; retrieved 2026-12-01.
- **Local file:** 1628 × 1392 px; WEBP; 106,372 bytes.
- **Processing:** Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### DES-IMG-05 · Raycast · raycast-2026-launcher.webp

[raycast-2026-launcher.webp](images/references/raycast-2026-launcher.webp) — Raycast new launcher interface shown over a desktop background.

- **Source:** [page](https://www.raycast.com/blog/the-new-raycast) · [original asset](https://www.raycast.com/uploads/blog-new-raycast/app.png) · [downloaded asset](https://www.raycast.com/uploads/blog-new-raycast/app.png).
- **Credit / kind:** Raycast · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** 2026-05-14; retrieved 2026-12-01.
- **Local file:** 1600 × 872 px; WEBP; 73,484 bytes.
- **Processing:** Locally resized proportionally to 1600px width with Pillow LANCZOS, then encoded WebP quality 90, method 6. Full composition preserved; no cropping or content edits.

### DES-IMG-06 · Raycast · raycast-2026-compact.webp

[raycast-2026-compact.webp](images/references/raycast-2026-compact.webp) — Compact mode reduces launcher chrome around the immediate action.

- **Source:** [page](https://manual.raycast.com/new-in-v2) · [original asset](https://fz1sd71lwhbqy6sh.public.blob.vercel-storage.com/raycast/images/app/new-in-v2/newinv2-design-compact.png) · [downloaded asset](https://fz1sd71lwhbqy6sh.public.blob.vercel-storage.com/raycast/images/app/new-in-v2/newinv2-design-compact.png).
- **Credit / kind:** Raycast · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 1600 × 453 px; WEBP; 33,016 bytes.
- **Processing:** Locally resized proportionally to 1600px width with Pillow LANCZOS, then encoded WebP quality 90, method 6. Full composition preserved; no cropping or content edits.

### DES-IMG-07 · Cultured Code (Things) · things-os26-mac.jpg

[things-os26-mac.jpg](images/references/things-os26-mac.jpg) — Things on macOS: calm task rows and a subtly translucent sidebar.

- **Source:** [page](https://culturedcode.com/things/blog/2025/09/things-for-os-26/) · [original asset](https://culturedcode.com/frozen/2025/09/things-os26-screenshot-macos-io75.jpg) · [downloaded asset](https://culturedcode.com/frozen/2025/09/things-os26-screenshot-macos-io75.jpg).
- **Credit / kind:** Cultured Code (Things) · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** 2025-09-15; retrieved 2026-12-01.
- **Local file:** 1800 × 1200 px; JPEG; 128,162 bytes.
- **Processing:** Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### DES-IMG-08 · Cultured Code (Things) · things-os26-ipad.jpg

[things-os26-ipad.jpg](images/references/things-os26-ipad.jpg) — Things on iPad: multiple windows and exposed menu commands.

- **Source:** [page](https://culturedcode.com/things/blog/2025/09/things-for-os-26/) · [original asset](https://culturedcode.com/frozen/2025/09/things-os26-powerfulipad-io75.jpg) · [downloaded asset](https://culturedcode.com/frozen/2025/09/things-os26-powerfulipad-io75.jpg).
- **Credit / kind:** Cultured Code (Things) · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** 2025-09-15; retrieved 2026-12-01.
- **Local file:** 1360 × 978 px; JPEG; 80,910 bytes.
- **Processing:** Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### DES-IMG-09 · Craft · craft-2026-document-and-sidebar.webp

[craft-2026-document-and-sidebar.webp](images/references/craft-2026-document-and-sidebar.webp) — Craft document and sidebars after the September 2026 visual refinements.

- **Source:** [page](https://www.craft.do/blog/craft-update-3-6-5) · [original asset](https://www.craft.do/images/content/blog/craft-update-3-6-5/image-2.jpg) · [downloaded asset](https://www.craft.do/images/content/blog/craft-update-3-6-5/image-2.jpg).
- **Credit / kind:** Craft · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** 2026-09-15; retrieved 2026-12-01.
- **Local file:** 1600 × 900 px; WEBP; 109,970 bytes.
- **Processing:** Locally encoded WebP quality 90, method 6 with Pillow; retained 1600×900 dimensions and full composition. No cropping or content edits.

### DES-IMG-10 · Craft · craft-2026-toolbar.webp

[craft-2026-toolbar.webp](images/references/craft-2026-toolbar.webp) — Craft document browser with rounded glass toolbar controls.

- **Source:** [page](https://www.craft.do/blog/craft-update-3-6-5) · [original asset](https://www.craft.do/images/content/blog/craft-update-3-6-5/image-3.jpg) · [downloaded asset](https://www.craft.do/images/content/blog/craft-update-3-6-5/image-3.jpg).
- **Credit / kind:** Craft · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** 2026-09-15; retrieved 2026-12-01.
- **Local file:** 1600 × 900 px; WEBP; 63,900 bytes.
- **Processing:** Locally encoded WebP quality 90, method 6 with Pillow; retained 1600×900 dimensions and full composition. No cropping or content edits.

### DES-IMG-11 · Shiny Frog (Bear) · bear-current-editor.jpg

[bear-current-editor.jpg](images/references/bear-current-editor.jpg) — Bear Mac editor with tags, note list, and a readable central writing surface.

- **Source:** [page](https://bear.app/) · [original asset](https://bear.app/images/home/hero_mac.jpg) · [downloaded asset](https://bear.app/images/home/hero_mac.jpg).
- **Credit / kind:** Shiny Frog (Bear) · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 1258 × 919 px; JPEG; 267,376 bytes.
- **Processing:** Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### DES-IMG-12 · Shiny Frog (Bear) · bear-current-themes.png

[bear-current-themes.png](images/references/bear-current-themes.png) — Bear theme examples with English, Chinese, and Arabic text.

- **Source:** [page](https://bear.app/) · [original asset](https://bear.app/images/home/feature_spot_3.png) · [downloaded asset](https://bear.app/images/home/feature_spot_3.png).
- **Credit / kind:** Shiny Frog (Bear) · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 617 × 594 px; PNG; 89,276 bytes.
- **Processing:** Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### DES-IMG-13 · Doist (Todoist) · todoist-2026-quick-add.png

[todoist-2026-quick-add.png](images/references/todoist-2026-quick-add.png) — Todoist Quick Add before and after its 2026 progressive-disclosure redesign.

- **Source:** [page](https://www.todoist.com/help/todoist/product-updates/2026-changelog-HD3jJAtLd) · [original asset](https://res.cloudinary.com/imagist/image/fetch/q_auto,f_auto,c_scale,w_800/https%3A%2F%2Fget.todoist.help%2Fhc%2Farticle_attachments%2F30261431844380) · [downloaded asset](https://res.cloudinary.com/imagist/image/fetch/q_auto,f_auto,c_scale,w_800/https%3A%2F%2Fget.todoist.help%2Fhc%2Farticle_attachments%2F30261431844380).
- **Credit / kind:** Doist (Todoist) · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** 2026-08-20; retrieved 2026-12-01.
- **Local file:** 800 × 224 px; PNG; 24,368 bytes.
- **Processing:** Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### DES-IMG-14 · Doist (Todoist) · todoist-2026-recurring-tasks.png

[todoist-2026-recurring-tasks.png](images/references/todoist-2026-recurring-tasks.png) — Todoist recurring task entry with recognized date and schedule controls.

- **Source:** [page](https://www.todoist.com/features) · [original asset](https://res.cloudinary.com/imagist/image/upload/f_auto,q_auto/v1772543380/product-ui/scenes/en/RecurringDueDates-red) · [downloaded asset](https://res.cloudinary.com/imagist/image/upload/f_auto,q_auto/v1772543380/product-ui/scenes/en/RecurringDueDates-red).
- **Credit / kind:** Doist (Todoist) · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 1180 × 1100 px; PNG; 53,793 bytes.
- **Processing:** Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### DES-IMG-15 · Readdle (Spark) · spark-current-priority-inbox.png

[spark-current-priority-inbox.png](images/references/spark-current-priority-inbox.png) — Spark desktop email list and reading pane with collaboration comments visible beside the message.

- **Source:** [page](https://sparkmailapp.com/) · [original asset](https://cdn-rdstaticassets.readdle.com/assets/spark/07102026/pages/home/illustration-expand.png?1796036505) · [downloaded asset](https://cdn-rdstaticassets.readdle.com/assets/spark/07102026/pages/home/illustration-expand.png?1796036505).
- **Credit / kind:** Readdle (Spark) · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 1200 × 675 px; PNG; 100,667 bytes.
- **Processing:** Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### DES-IMG-16 · Readdle (Spark) · spark-2026-inbox-choices.webp

[spark-2026-inbox-choices.webp](images/references/spark-2026-inbox-choices.webp) — Spark desktop with compact navigation rail, inbox list, and large reading pane, from the Classic migration guide.

- **Source:** [page](https://sparkmailapp.com/blog/spark-vs-spark-classic) · [original asset](https://cdn-rdstaticassets.readdle.com/spark/Blog/spark-vs-spark-classic/Migration%20Campaign%20Blog%20post%20Static.webp) · [downloaded asset](https://cdn-rdstaticassets.readdle.com/spark/Blog/spark-vs-spark-classic/Migration%20Campaign%20Blog%20post%20Static.webp).
- **Credit / kind:** Readdle (Spark) · official product screenshot or explanatory comparison; marketing composites identified in captions.
- **Date:** 2026-04-27; retrieved 2026-12-01.
- **Local file:** 1920 × 1080 px; WEBP; 89,708 bytes.
- **Processing:** Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### BR-IMG-01 · OpenAI · openai-type-scale.webp

[openai-type-scale.webp](images/references/openai-type-scale.webp) — Descending type sizes demonstrate a controlled hierarchy on a white poster.

- **Source:** [page](https://openai.com/brand/) · [original asset](https://images.ctfassets.net/kftzwdyauwt9/26cZeYyyIlAxoJcfVZE2J7/3d8e13e3714afebdf7b98d70f5b9d120/OAI_BrandPage_12.png?w=3840&q=90&fm=webp) · [downloaded asset](https://images.ctfassets.net/kftzwdyauwt9/26cZeYyyIlAxoJcfVZE2J7/3d8e13e3714afebdf7b98d70f5b9d120/OAI_BrandPage_12.png?w=1440&q=85&fm=webp).
- **Credit / kind:** OpenAI · brand typography specimen.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 1080 × 1350 px; WEBP; 31,758 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-02 · OpenAI · openai-research-covers.webp

[openai-research-covers.webp](images/references/openai-research-covers.webp) — Pastel research covers share a precise typographic structure while varying color.

- **Source:** [page](https://openai.com/brand/) · [original asset](https://images.ctfassets.net/kftzwdyauwt9/1BjaIs5eT4OcDORVDEMHPQ/ab83c3390982fcee1f66d6fe7bd6e7e6/OAI_BrandPage_07_1080x1350.png?w=3840&q=90&fm=webp) · [downloaded asset](https://images.ctfassets.net/kftzwdyauwt9/1BjaIs5eT4OcDORVDEMHPQ/ab83c3390982fcee1f66d6fe7bd6e7e6/OAI_BrandPage_07_1080x1350.png?w=1440&q=85&fm=webp).
- **Credit / kind:** OpenAI · brand editorial composition.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 1080 × 1350 px; WEBP; 42,978 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-03 · Anthropic · anthropic-design-controls.webp

[anthropic-design-controls.webp](images/references/anthropic-design-controls.webp) — A design preview is shown beside theme, density, color, font, and scale controls.

- **Source:** [page](https://www.anthropic.com/news/claude-design-anthropic-labs) · [original asset](https://assets.claude.com/27d189475a69c8d847540d09821db517a2f7c66d.jpg?w=2560&q=70&fm=webp&fit=max) · [downloaded asset](https://assets.claude.com/27d189475a69c8d847540d09821db517a2f7c66d.jpg?w=2560&q=70&fm=webp&fit=max).
- **Credit / kind:** Anthropic · official product launch composition.
- **Date:** 2026-04-17; retrieved 2026-12-01.
- **Local file:** 1600 × 898 px; WEBP; 73,764 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-04 · Squarespace · squarespace-foundations-work.webp

[squarespace-foundations-work.webp](images/references/squarespace-foundations-work.webp) — A dense dark gallery frames a diverse collection of creative brand work.

- **Source:** [page](https://www.squarespace.com/blog/squarespace-foundations-build) · [original asset](https://static1.squarespace.com/static/5134cbefe4b0c6fb04df8065/t/6a0ca5f7875d71233fa14202/1779213838855/G068_Brand+Guidelines_Microsite_MAKINGIT_Inline2_2500x1600px.jpg) · [downloaded asset](https://static1.squarespace.com/static/5134cbefe4b0c6fb04df8065/t/6a0ca5f7875d71233fa14202/1779213838855/G068_Brand+Guidelines_Microsite_MAKINGIT_Inline2_2500x1600px.jpg).
- **Credit / kind:** Squarespace · brand-guidelines gallery.
- **Date:** 2026-05-20; retrieved 2026-12-01.
- **Local file:** 1600 × 1024 px; WEBP; 130,986 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-05 · Squarespace · squarespace-foundations-type.webp

[squarespace-foundations-type.webp](images/references/squarespace-foundations-type.webp) — Oversized black letterforms occupy a sparse white specimen with compact navigation.

- **Source:** [page](https://www.squarespace.com/blog/squarespace-foundations-build) · [original asset](https://static1.squarespace.com/static/5134cbefe4b0c6fb04df8065/t/6a0ca55b47c37442665c6107/1779213661256/G068_Brand+Guidelines_Microsite_MAKINGIT_Inline3_2500x1600px.jpg) · [downloaded asset](https://static1.squarespace.com/static/5134cbefe4b0c6fb04df8065/t/6a0ca55b47c37442665c6107/1779213661256/G068_Brand+Guidelines_Microsite_MAKINGIT_Inline3_2500x1600px.jpg).
- **Credit / kind:** Squarespace · brand typography specimen.
- **Date:** 2026-05-20; retrieved 2026-12-01.
- **Local file:** 1600 × 1024 px; WEBP; 47,272 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-06 · Figma · figma-ui3-overview.webp

[figma-ui3-overview.webp](images/references/figma-ui3-overview.webp) — Subdued UI3 panels surround a colorful creative canvas in a promotional composition.

- **Source:** [page](https://www.figma.com/blog/our-approach-to-designing-ui3/) · [original asset](https://cdn.sanity.io/images/599r6htc/regionalized/3225dab2b34419e6bc17bf52633ed13b4e86cd6d-3262x1836.jpg?rect=1,0,3260,1836&w=1632&h=919&q=75&fit=max&auto=format) · [downloaded asset](https://cdn.sanity.io/images/599r6htc/regionalized/3225dab2b34419e6bc17bf52633ed13b4e86cd6d-3262x1836.jpg?w=1440&q=85&fit=max&auto=format).
- **Credit / kind:** Figma · historical product design case study.
- **Date:** 2024-10-01; retrieved 2026-12-01.
- **Local file:** 1440 × 811 px; WEBP; 80,130 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-07 · Figma · figma-ui3-docked-panel.webp

[figma-ui3-docked-panel.webp](images/references/figma-ui3-docked-panel.webp) — A close-up shows the left navigation panel attached to the canvas edge after feedback.

- **Source:** [page](https://www.figma.com/blog/our-approach-to-designing-ui3/) · [original asset](https://cdn.sanity.io/images/599r6htc/regionalized/3b6deb50232a25d2b62b6dcd17b701518ecb7d4d-780x1168.png?w=390&h=584&q=75&fit=max&auto=format) · [downloaded asset](https://cdn.sanity.io/images/599r6htc/regionalized/3b6deb50232a25d2b62b6dcd17b701518ecb7d4d-780x1168.png?w=1440&q=85&fit=max&auto=format).
- **Credit / kind:** Figma · historical product interaction evidence.
- **Date:** 2024-10-01; retrieved 2026-12-01.
- **Local file:** 780 × 1168 px; WEBP; 14,526 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-08 · Framer · framer-canvas-agent.webp

[framer-canvas-agent.webp](images/references/framer-canvas-agent.webp) — Dark editor panels frame a studio website with an agent conversation panel at right.

- **Source:** [page](https://www.framer.com/) · [original asset](https://framerusercontent.com/images/p1nlsreSG3OgmowrP67Zn84BQZY.webp?width=2048&height=1412) · [downloaded asset](https://framerusercontent.com/images/p1nlsreSG3OgmowrP67Zn84BQZY.webp?width=2048&height=1412).
- **Credit / kind:** Framer · current homepage product composition.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 1600 × 1103 px; WEBP; 84,146 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-09 · Framer · framer-cms-agent.webp

[framer-cms-agent.webp](images/references/framer-cms-agent.webp) — A compact dark CMS collection table uses restrained chrome and a blue selected row.

- **Source:** [page](https://www.framer.com/) · [original asset](https://framerusercontent.com/images/uHqR4DeCTki45dB5NH7QbxD00U.jpg?width=1500&height=960) · [downloaded asset](https://framerusercontent.com/images/uHqR4DeCTki45dB5NH7QbxD00U.jpg?width=1500&height=960).
- **Credit / kind:** Framer · current homepage product composition.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 1500 × 960 px; WEBP; 43,222 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-10 · Webflow · webflow-visual-code-editing.webp

[webflow-visual-code-editing.webp](images/references/webflow-visual-code-editing.webp) — A form element is selected and edited directly inside the Webflow canvas.

- **Source:** [page](https://webflow.com/blog/2026-builder-keynote) · [original asset](https://cdn.prod.website-files.com/687e8d1b96312cc631cafec7/6a973a3cbcd0d92df2433c04_AICC_visual_editing%20(1).png) · [downloaded asset](https://cdn.prod.website-files.com/687e8d1b96312cc631cafec7/6a973a3cbcd0d92df2433c04_AICC_visual_editing%20(1).png).
- **Credit / kind:** Webflow · official product announcement screenshot.
- **Date:** 2026 builder keynote; retrieved 2026-12-01.
- **Local file:** 1095 × 626 px; WEBP; 15,134 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-11 · Webflow · webflow-breakpoint-canvas.webp

[webflow-breakpoint-canvas.webp](images/references/webflow-breakpoint-canvas.webp) — Several responsive layouts appear side by side inside one dark editor interface.

- **Source:** [page](https://webflow.com/blog/2026-builder-keynote) · [original asset](https://cdn.prod.website-files.com/687e8d1b96312cc631cafec7/6a974e27be2c83b95c12b87c_Breakpoint%20Canvas%201280x720.png) · [downloaded asset](https://cdn.prod.website-files.com/687e8d1b96312cc631cafec7/6a974e27be2c83b95c12b87c_Breakpoint%20Canvas%201280x720.png).
- **Credit / kind:** Webflow · official product announcement screenshot.
- **Date:** 2026 builder keynote; retrieved 2026-12-01.
- **Local file:** 1600 × 900 px; WEBP; 100,984 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-12 · Vercel · vercel-geist-serif.webp

[vercel-geist-serif.webp](images/references/vercel-geist-serif.webp) — A grid of high-contrast serif posters shows Vercel’s newer editorial display voice.

- **Source:** [page](https://vercel.com/blog/introducing-geist-serif) · [original asset](https://vercel.com/vc-ap-vercel-marketing/_next/image?url=https%3A%2F%2Fassets.vercel.com%2Fimage%2Fupload%2Fcontentful%2Fimage%2Fe5382hct74si%2F1iLdbvcNHGxxAp2VKP37IE%2Fc707d3450ae7fffbc239f23bdd0a9973%2Fposters-light.png&w=1920&q=95) · [downloaded asset](https://assets.vercel.com/image/upload/contentful/image/e5382hct74si/1iLdbvcNHGxxAp2VKP37IE/c707d3450ae7fffbc239f23bdd0a9973/posters-light.png).
- **Credit / kind:** Vercel · brand typography composition.
- **Date:** 2026-10-30; retrieved 2026-12-01.
- **Local file:** 1600 × 1414 px; WEBP; 114,998 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-13 · Vercel · vercel-dashboard-2026.webp

[vercel-dashboard-2026.webp](images/references/vercel-dashboard-2026.webp) — Light dashboard interface uses a left sidebar and deployment details.

- **Source:** [page](https://vercel.com/changelog/dashboard-navigation-redesign-rollout) · [original asset](https://vercel.com/vc-ap-vercel-marketing/_next/image?url=https%3A%2F%2Fassets.vercel.com%2Fimage%2Fupload%2Fcontentful%2Fimage%2Fe5382hct74si%2F2Y43YuHnMCvnuYMC3VCvWX%2F9a16131f4a4a06532246b10258b43cff%2FDash_-_Light__2_.png&w=1920&q=95) · [downloaded asset](https://assets.vercel.com/image/upload/contentful/image/e5382hct74si/2Y43YuHnMCvnuYMC3VCvWX/9a16131f4a4a06532246b10258b43cff/Dash_-_Light__2_.png).
- **Credit / kind:** Vercel · official product release screenshot.
- **Date:** 2026-02-26; retrieved 2026-12-01.
- **Local file:** 1200 × 628 px; WEBP; 24,706 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-14 · Dropbox · dropbox-variable-type.webp

[dropbox-variable-type.webp](images/references/dropbox-variable-type.webp) — Oversized blue and orange letterforms appear with a labeled collaborator cursor.

- **Source:** [page](https://brand.dropbox.com/typography) · [original asset](https://cdn.prod.website-files.com/66c503d081b2f012369fc5d2/673bd08c554a9ff79e07512a_Frame%201400003462.webp) · [downloaded asset](https://cdn.prod.website-files.com/66c503d081b2f012369fc5d2/673bd08c554a9ff79e07512a_Frame%201400003462.webp).
- **Credit / kind:** Dropbox · current brand typography specimen.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 814 × 604 px; WEBP; 15,470 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-15 · Dropbox · dropbox-brand-framework.webp

[dropbox-brand-framework.webp](images/references/dropbox-brand-framework.webp) — A light grid combines letterforms, bright color fields, motion curves, icons, and image motifs.

- **Source:** [page](https://brand.dropbox.com/) · [original asset](https://cdn.prod.website-files.com/66c503d081b2f012369fc5d2/675afe21a3d123e2ef72f69a_Home.png) · [downloaded asset](https://cdn.prod.website-files.com/66c503d081b2f012369fc5d2/675afe21a3d123e2ef72f69a_Home.png).
- **Credit / kind:** Dropbox · current brand-system overview.
- **Date:** Undated live page / asset; publication date not established; retrieved 2026-12-01.
- **Local file:** 1200 × 630 px; WEBP; 20,730 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

### BR-IMG-16 · Anthropic · anthropic-identity-article-grid.webp

[anthropic-identity-article-grid.webp](images/references/anthropic-identity-article-grid.webp) — Warm illustrated article cards show terracotta, cream, and gray surfaces; the cards contain 2023 dates.

- **Source:** [page](https://geist.co/work/anthropic) · [original asset](https://geist-studio.transforms.svdcdn.com/production/assets/anthropic/Anthropic_ArticleTiles.png?w=2880&h=1620&auto=compress%2Cformat&fit=min&dm=1720750836&s=51223a09709d1622075fee5e50ad690e) · [downloaded asset](https://geist-studio.transforms.svdcdn.com/production/assets/anthropic/Anthropic_ArticleTiles.png?w=2880&h=1620&auto=compress%2Cformat&fit=min&dm=1720750836&s=51223a09709d1622075fee5e50ad690e).
- **Credit / kind:** Geist Studio / Anthropic · historical brand-system composition.
- **Date:** 2023 launch-era identity; case study undated; retrieved 2026-12-01.
- **Local file:** 1600 × 900 px; WEBP; 85,668 bytes.
- **Processing:** Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

## Original concept boards

These six deliberately comparable studies show the same Summon content with different proposed visual languages. They are original SVG artwork, not a claim about the current app or another company’s interface. See [Design directions](04-design-directions.md) for rationale and risks. They are review artifacts, not production-ready site designs.

- [A · Quiet Studio](images/concepts/a-quiet-studio.svg): Warm neutral surfaces, restrained detail, and spacious editorial hierarchy. Balanced default; risk: needs a memorable signature to avoid generic minimalism.
- [B · Editorial Workbench](images/concepts/b-editorial-workbench.svg): An expressive editorial voice paired with a quiet, readable workspace. Distinctive public identity; risk: display typography must not leak into dense controls.
- [C · Precision Instrument](images/concepts/c-precision-instrument.svg): Technical clarity, compact hierarchy, and deliberate alignment. Strong for builders; risk: can feel narrow or severe to a broader audience.
- [D · Playful Modular](images/concepts/d-playful-modular.svg): Friendly modular forms and purposeful color make the card model approachable. Invites exploration; risk: color and variation can compete with working content.
- [E · Natural Focus](images/concepts/e-natural-focus.svg): Gentle organic color and tactile restraint create a calmer sense of place. Warm and personal; risk: atmosphere must preserve contrast and state meaning.
- [F · Luminous Field](images/concepts/f-luminous-field.svg): Light, translucency, and layered depth emphasize a surface above the desktop. Memorable spatial expression; risk: transparency and motion need strong fallbacks.

The [directions overview](images/concepts/directions-overview.png) is a 2400 × 2250 px raster contact sheet of those same six original boards. It is a convenience artifact, not a seventh direction; its dimensions, file size, hash, and composition provenance are recorded separately in `sources.json`.

## Verification and limits

The register normalizes metadata from three parallel primary-source studies. URLs were deduplicated by normalized full URL; source-local IDs remain traceable. The combined JSON records all image file hashes and processing notes. It does not assert ownership of third-party material, verify a signed-in product interaction, measure the products’ performance, or establish that a visual pattern caused a commercial outcome.

Existing Summon screenshots remain in the repository’s `AppStore/Screenshots/` directory and are not duplicated into this reference corpus. Repository behavior and release boundaries are documented separately in [Repository and product context](00-repository-and-product-context.md).

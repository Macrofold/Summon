# Source register and image provenance

Research reviewed **2 December 2026**. The corpus contains **30 companies/product makers**, **151 distinct source pages**, **69 attributed reference images**, **six original direction boards**, and **8 original teaching figures**. The raster direction overview is a derivative browsing aid, not an additional concept.

The machine-readable [sources.json](sources.json) preserves exact source/download URLs, publication and retrieval distinctions, citation aliases, credits, dimensions, processing and SHA-256 file hashes. The [visual atlas](visual-atlas.html) provides offline image search and full-size viewing.

## Reading the evidence

- **Current guidance:** an official page inspected at retrieval; an undated live page does not establish a new redesign.
- **Dated product evidence:** the specific release or case study described, with its own date and scope.
- **Historical rationale:** explicitly dated earlier work retained for a useful design decision.
- **Original proposals:** Summon illustrations and recommendations; no claim of shipped behavior or measured user preference.
- **Visual evidence:** screenshots, marketing compositions, film posters, system diagrams and type specimens are identified separately. An official homepage asset is not a full-page screenshot.
- **Attribution:** sources retain copyright. Research attribution is not permission to reuse proprietary artwork, fonts, marks or trade dress in production.

Source IDs are stable; `SYS`, `DES`, `BR`, and `SPA` identify the company studies. `FND`, `WEB`, and `X` identify foundations, homepage and cross-cutting research. Aliases preserve local document references when the same page supports several chapters. Counts deduplicate pages, including equivalent trailing slashes and fragments.

## Platforms & systems

| ID / aliases | Source | Publication / update status | Retrieved / verified |
| --- | --- | --- | --- |
| SYS-A1 | [macOS 27 Golden Gate](https://www.apple.com/os/macos/) | Current page, retrieved 2026-12-01 | 2026-12-01 / 2026-12-02 |
| SYS-A2 / FND-19 | [Materials — Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/materials.md) | Current living guideline, no publication date shown | 2026-12-01 / 2026-12-02 |
| SYS-A3 | [Apple unveils next generation of Apple Intelligence, Siri AI, and more](https://www.apple.com/newsroom/2026/06/apple-unveils-next-generation-of-apple-intelligence-siri-ai-and-more/) | June 2026 announcement | 2026-12-01 |
| SYS-A4 | [Apple introduces a delightful and elegant new software design](https://www.apple.com/newsroom/2025/06/apple-introduces-a-delightful-and-elegant-new-software-design/) | 2025-06-09; origin/history, not latest release | 2026-12-01 |
| SYS-G1 | [Better, Easier, Emotional UX](https://design.google/library/expressive-material-design-google-research) | 2025 research article; current page inspected | 2026-12-01 / 2026-12-02 |
| SYS-G2 | [Android and Wear OS are getting a big refresh](https://blog.google/products-and-platforms/platforms/android/material-3-expressive-android-wearos-launch/) | 2025-05-13 | 2026-12-01 |
| SYS-G3 | [Material Design 3](https://m3.material.io/) | Search-indexed current page includes May 19, 2026 updates; direct extraction JS-only | 2026-12-01 |
| SYS-G4 | [Google named Fast Company’s Design Company of the Year](https://design.google/library/design-company-of-year-2026) | 2026 award reported by Google; not independently scored here | 2026-12-01 / 2026-12-02 |
| SYS-M1 / FND-20 | [Material — Fluent 2](https://fluent2.microsoft.design/material) | Current living guideline; publication date not shown | 2026-12-01 / 2026-12-02 |
| SYS-M2 | [Typography — Fluent 2](https://fluent2.microsoft.design/typography/) | Current living guideline; publication date not shown | 2026-12-01 |
| SYS-M3 | [Motion — Fluent 2](https://fluent2.microsoft.design/motion/) | Current living guideline; publication date not shown | 2026-12-01 |
| SYS-M4 | [Elevation — Fluent 2](https://fluent2.microsoft.design/elevation) | Current living guideline; publication date not shown | 2026-12-01 |
| SYS-AD1 | [Spectrum is Adobe’s design system](https://spectrum.adobe.com/getting-started/introduction) | Current living guideline; Spectrum 2 identified as current expression | 2026-12-01 |
| SYS-AD2 | [Typography system](https://spectrum.adobe.com/page/body) | Current living guideline; no publication date shown | 2026-12-01 / 2026-12-02 |
| SYS-AD3 | [Motion](https://spectrum.adobe.com/foundations/behavior/motion) | Current developing guidance; Spectrum 2 motion and wayfinding are explicitly unfinished | 2026-12-01 / 2026-12-02 |
| SYS-AD4 | [Introducing Spectrum 2](https://adobe.design/ideas/introducing-spectrum-2) | 2023-12-12 confirmed by HTML publication-date metadata; historical rationale/concepts | 2026-12-01 / 2026-12-02 |
| SYS-I1 | [Color — Carbon](https://www.carbondesignsystem.com/building-blocks/foundations/color/overview) | Page shows last updated 2026-09-25 | 2026-12-01 |
| SYS-I2 | [Typography — Carbon](https://www.carbondesignsystem.com/building-blocks/foundations/typography/overview) | Page shows last updated 2026-09-29 | 2026-12-01 |
| SYS-I3 | [Designing overview — Carbon](https://www.carbondesignsystem.com/getting-started/designing/overview) | Page shows last updated 2026-09-25 | 2026-12-01 |
| SYS-I4 | [Color guidelines — Carbon](https://www.carbondesignsystem.com/building-blocks/foundations/color/guidelines) | Page shows last updated 2026-09-25 | 2026-12-01 |
| SYS-AT1 | [Atlassian UI refresh updates and how to apply them](https://atlassian.design/whats-new/atlassian-ui-refresh-updates/) | 2025-04-22; rollout state is historical | 2026-12-01 / 2026-12-02 |
| SYS-AT2 | [Typography](https://atlassian.design/foundations/typography/) | Current living guideline; no publication date shown | 2026-12-01 / 2026-12-02 |
| SYS-AT3 / FND-18 | [Motion](https://atlassian.design/foundations/motion/) | Current living guideline; motion tokens marked Early Access | 2026-12-01 / 2026-12-02 |
| SYS-AT4 | [Foundations](https://atlassian.design/resources/) | Current living guideline; no publication date shown | 2026-12-01 |
| SYS-S1 | [No Small Task: Evolving the Way Millions Catch Up in Slack](https://slack.design/articles/no-small-task-evolving-the-way-millions-catch-up-in-slack/) | Published 2026-04-09; publication date verified in JSON-LD and article metadata | 2026-12-01 / 2026-12-02 |
| SYS-S2 | [Should we make it a preference?](https://slack.design/articles/should-we-make-it-a-preference-on-customization-defaults-and-accessibility/) | Published 2025-01-23; updated 2025-09-04; dates verified in page metadata | 2026-12-01 / 2026-12-02 |
| SYS-S3 | [Slack for iOS 26](https://slack.com/blog/news/redesigning-slack-ios26) | 2025-11-18; explicitly iOS, not desktop rollout evidence | 2026-12-01 |
| SYS-S4 | [Our team](https://slack.design/team/) | Current design team page | 2026-12-01 |
| SYS-C1 | [Introducing Visual Suite 2.0](https://www.canva.com/newsroom/news/canva-create-2025/) | 2025 launch; architectural context, not latest launch | 2026-12-01 |
| SYS-C2 | [Introducing Canva’s Creative Operating System](https://www.canva.com/newsroom/news/creative-operating-system/) | 2025 launch corroborated by Canva 2025 year-in-review | 2026-12-01 |
| SYS-C3 | [Introducing AI Controls: Your creativity, your call](https://www.canva.com/newsroom/news/ai-controls-canva/) | 2026-11-19 from newsroom listing; primary article inspected | 2026-12-01 / 2026-12-02 |
| SYS-C4 | [Everything you need to know about the Canva glow up](https://www.canva.com/newsroom/news/glow-up/) | Historical 2024-era redesign rationale; not current-release evidence | 2026-12-01 |

## Desktop & productivity

| ID / aliases | Source | Publication / update status | Retrieved / verified |
| --- | --- | --- | --- |
| DES-L1 | [A calmer interface for a product in motion](https://linear.app/now/behind-the-latest-design-refresh) | 2026-03-12 | 2026-12-01 / 2026-12-02 |
| DES-L2 | [How we redesigned the Linear UI (part II)](https://linear.app/now/how-we-redesigned-the-linear-ui) | 2024-03-28 | 2026-12-01 |
| DES-L3 | [UI refresh](https://linear.app/changelog/2026-03-12-ui-refresh) | 2026-03-12 | 2026-12-01 |
| DES-N1 | [Updating the design of Notion pages](https://www.notion.com/blog/updating-the-design-of-notion-pages) | 2026-03-18 | 2026-12-01 / 2026-12-02 |
| DES-N2 | [What is a block?](https://www.notion.com/help/what-is-a-block) | Undated live page / asset; publication date not established | 2026-12-01 |
| DES-N3 | [Current marketing homepage](https://www.notion.com/) | Undated live page / asset; publication date not established | 2026-12-01 |
| DES-R1 | [The New Raycast](https://www.raycast.com/blog/the-new-raycast) | 2026-05-14 | 2026-12-01 |
| DES-R2 | [A Technical Deep Dive Into the New Raycast](https://www.raycast.com/blog/a-technical-deep-dive-into-the-new-raycast) | 2026-05-14 | 2026-12-01 / 2026-12-02 |
| DES-R3 | [New in Raycast v2](https://manual.raycast.com/new-in-v2) | Undated live page / asset; publication date not established | 2026-12-01 |
| DES-T1 | [Things for OS 26](https://culturedcode.com/things/blog/2025/09/things-for-os-26/) | 2025-09-15 | 2026-12-01 |
| DES-T2 | [Things for Touch Macs](https://culturedcode.com/things/blog/2026/11/things-for-touch-macs/) | 2026-11-24 | 2026-12-01 / 2026-12-02 |
| DES-T3 | [Things features](https://culturedcode.com/things/features/) | Undated live page / asset; publication date not established | 2026-12-01 |
| DES-T4 | [Things product page and design recognition](https://culturedcode.com/things/) | Undated live page / asset; publication date not established | 2026-12-01 |
| DES-C1 | [Dark Mode Improvements and OS 27 Updates](https://www.craft.do/blog/craft-update-3-6-5) | 2026-09-15 | 2026-12-01 / 2026-12-02 |
| DES-C2 | [The Liquid Glass Update and more](https://www.craft.do/blog/craft-update-3-2-6) | 2025-09-15 | 2026-12-01 |
| DES-B1 | [Bear turns 10, and it still feels like day one](https://blog.bear.app/2026/11/bear-turns-10-and-it-still-feels-like-day-one/) | 2026-11-03 | 2026-12-01 / 2026-12-02 |
| DES-B2 | [Bear product page](https://bear.app/) | Undated live page / asset; publication date not established | 2026-12-01 |
| DES-B3 | [About free and Pro themes in Bear](https://bear.app/faq/about-free-and-pro-themes-in-bear/) | Undated live page / asset; publication date not established | 2026-12-01 |
| DES-B4 | [Bear glass update](https://blog.bear.app/2025/09/bear-is-now-com-paw-tible-with-new-oses-with-adapted-glassy-look/) | 2025-09-17 | 2026-12-01 |
| DES-D1 | [2026 Changelog](https://www.todoist.com/help/todoist/product-updates/2026-changelog-HD3jJAtLd) | 2026-11-27 | 2026-12-01 / 2026-12-02 |
| DES-D2 | [Todoist Features](https://www.todoist.com/features) | Undated live page / asset; publication date not established | 2026-12-01 |
| DES-D3 | [Todoist homepage](https://www.todoist.com/) | Undated live page / asset; publication date not established | 2026-12-01 |
| DES-S1 | [What is new in Spark Desktop 3.27.5](https://sparkmailapp.com/help/tips-tricks/whats-new-in-spark-desktop-3275) | Undated live page / asset; publication date not established | 2026-12-01 |
| DES-S2 | [Spark vs. Spark Classic](https://sparkmailapp.com/blog/spark-vs-spark-classic) | 2026-04-27 | 2026-12-01 / 2026-12-02 |
| DES-S3 | [Spark homepage](https://sparkmailapp.com/) | Undated live page / asset; publication date not established | 2026-12-01 |
| WEB-ML1 | [Linear homepage](https://linear.app/) | Current page; publication date not established | 2026-12-02 |
| WEB-MY1 | [Raycast homepage](https://www.raycast.com/) | Current page; publication date not established | 2026-12-02 |

## Brand & marketing

| ID / aliases | Source | Publication / update status | Retrieved / verified |
| --- | --- | --- | --- |
| BR-OA1 | [OpenAI design guidelines](https://openai.com/brand/) | Undated live page / asset; publication date not established | 2026-12-01 / 2026-12-02 |
| BR-OA2 | [GPT-6 and Intelligent UI for everyone](https://openai.com/index/gpt-6-for-everyone/) | 2026-10-07 | 2026-12-01 / 2026-12-02 |
| BR-OA3 | [OpenAI DevDay 2025](https://studiodumbar.com/work/openai-devday-2025) | 2025 case study | 2026-12-01 |
| BR-AN1 | [Anthropic identity case study](https://geist.co/work/anthropic) | 2023 launch-era identity; undated case study | 2026-12-01 / 2026-12-02 |
| BR-AN2 | [Introducing Claude Design](https://www.anthropic.com/news/claude-design-anthropic-labs) | 2026-04-17 | 2026-12-01 / 2026-12-02 |
| BR-AN3 | [Claude Design product page](https://claude.com/product/design) | Undated live page / asset; publication date not established | 2026-12-01 / 2026-12-02 |
| BR-AN4 | [Get started with Claude Design](https://support.claude.com/en/articles/14604416-get-started-with-claude-design) | 2026-10-30 | 2026-12-01 |
| BR-SQ1 | [Introducing Foundations](https://newsroom.squarespace.com/blog/introducing-foundations-squarespaces-updated-brand-guidelines) | 2026-05-20 | 2026-12-01 |
| BR-SQ2 | [Behind the Build: Squarespace Foundations](https://www.squarespace.com/blog/squarespace-foundations-build) | 2026-05-20 | 2026-12-01 / 2026-12-02 |
| BR-SQ3 | [Foundations motion](https://brand.squarespace.com/motion) | Undated live page / asset; publication date not established | 2026-12-01 |
| BR-FI1 | [Our approach to designing UI3](https://www.figma.com/blog/our-approach-to-designing-ui3/) | 2024-10-01 | 2026-12-01 / 2026-12-02 |
| BR-FI2 | [Config 2026 recap](https://www.figma.com/blog/config-2026-recap/) | 2026-06-24 | 2026-12-01 / 2026-12-02 |
| BR-FI3 | [Access tools from the toolbar](https://help.figma.com/hc/en-us/articles/360041064174-Access-design-tools-from-the-toolbar) | Undated live page / asset; publication date not established | 2026-12-01 |
| BR-FR1 / WEB-MR1 | [Homepage](https://www.framer.com/) | Undated live page / asset; publication date not established | 2026-12-01 / 2026-12-02 |
| BR-FR2 | [Fixing the mega menu diagonal problem](https://www.framer.com/blog/cursor-trajectory/) | 2026-08-20 | 2026-12-01 / 2026-12-02 |
| BR-FR3 | [Reduced motion settings](https://www.framer.com/help/articles/reduced-motion-settings/) | Undated live page / asset; publication date not established | 2026-12-01 / 2026-12-02 |
| BR-FR4 | [Interactive website examples](https://www.framer.com/blog/interactive-websites/) | 2025-05-15 | 2026-12-01 |
| BR-WE1 | [Designing a product for pros](https://webflow.com/blog/designing-a-product-for-pros) | Updated 2025-10-24; discusses 2023 redesign | 2026-12-01 |
| BR-WE2 | [2026 builder keynote](https://webflow.com/blog/2026-builder-keynote) | 2026 | 2026-12-01 / 2026-12-02 |
| BR-WE3 | [The little things that count](https://webflow.com/blog/2026-conf-paper-cuts-room) | 2026 | 2026-12-01 |
| BR-VE1 | [Geist introduction](https://vercel.com/geist/introduction) | Undated live page / asset; publication date not established | 2026-12-01 |
| BR-VE2 | [Geist typography](https://vercel.com/geist/typography) | Undated live page / asset; publication date not established | 2026-12-01 |
| BR-VE3 | [Geist colors](https://vercel.com/geist/colors) | Undated live page / asset; publication date not established | 2026-12-01 |
| BR-VE4 / FND-21 | [Geist materials](https://vercel.com/geist/materials) | Undated live page / asset; publication date not established | 2026-12-01 / 2026-12-02 |
| BR-VE5 | [Introducing Geist Serif](https://vercel.com/blog/introducing-geist-serif) | 2026-10-30 | 2026-12-01 / 2026-12-02 |
| BR-VE6 | [Dashboard redesign becomes default](https://vercel.com/changelog/dashboard-navigation-redesign-rollout) | 2026-02-26 | 2026-12-01 |
| BR-DR1 | [Typography](https://brand.dropbox.com/typography) | Undated live page / asset; publication date not established | 2026-12-01 |
| BR-DR2 | [Color](https://brand.dropbox.com/color) | Undated live page / asset; publication date not established | 2026-12-01 |
| BR-DR3 | [Motion](https://brand.dropbox.com/motion) | Undated live page / asset; publication date not established | 2026-12-01 / 2026-12-02 |
| BR-DR4 | [Building the new Dropbox experience](https://dropbox.tech/machine-learning/how-aiassisted-development-helped-us-build-the-new-dropbox-experience) | 2026-11-05 | 2026-12-01 / 2026-12-02 |
| WEB-MO1 | [OpenAI homepage](https://openai.com/) | Current page; publication date not established | 2026-12-02 |
| WEB-MA1 | [Claude homepage](https://claude.com/) | Current page; publication date not established | 2026-12-02 |
| WEB-MS1 | [Squarespace homepage](https://www.squarespace.com/) | Current page; publication date not established | 2026-12-02 |
| WEB-MF1 | [Figma homepage](https://www.figma.com/) | Current page; publication date not established | 2026-12-02 |
| WEB-MW1 | [Webflow homepage](https://webflow.com/) | Current page; publication date not established | 2026-12-02 |
| WEB-MV1 | [Vercel homepage](https://vercel.com/) | Current page; publication date not established | 2026-12-02 |
| WEB-MD1 | [Dropbox homepage](https://www.dropbox.com/) | Current page; publication date not established | 2026-12-02 |

## Spatial & adjacent tools

| ID / aliases | Source | Publication / update status | Retrieved / verified |
| --- | --- | --- | --- |
| SPA-A1 | [Alfred — Universal Actions](https://www.alfredapp.com/help/features/universal-actions/) | current documentation, undated | 2026-12-02 |
| SPA-A2 | [Alfred — Grid View](https://www.alfredapp.com/help/workflows/user-interface/grid/) | current documentation, undated | 2026-12-02 |
| SPA-A3 | [Alfred — Cheatsheet](https://www.alfredapp.com/help/getting-started/cheatsheet/) | current documentation, undated | 2026-12-02 |
| SPA-A4 | [Alfred — Snippets and Text Expansion](https://www.alfredapp.com/help/features/snippets/) | current documentation, undated | 2026-12-02 |
| SPA-O1 | [Obsidian — Canvas](https://obsidian.md/canvas) | current product page, undated | 2026-12-02 |
| SPA-O2 | [Obsidian — Canvas help](https://obsidian.md/help/plugins/canvas) | current documentation, undated | 2026-12-02 |
| SPA-U1 | [Allume — current product page, undated](https://allume.com/) |  | 2026-12-02 |
| SPA-U2 | [Allume, Glass, AI, and more](https://allume.com/memos/2026-07-allume-v4/) | page displays 2026-05-02 despite URL month | 2026-12-02 |
| SPA-U3 | [Ink & Switch — Muse: Designing a studio for ideas](https://www.inkandswitch.com/muse/) | April 2019 historical research | 2026-12-02 |
| SPA-D1 | [Dropover 5.4.0](https://dropoverapp.com/whats-new/5.4.0) | 2026-11-01 | 2026-12-02 |
| SPA-D2 | [Dropover — Pinned shelves](https://dropoverapp.com/kb/pinned-shelves) | current documentation, undated | 2026-12-02 |
| SPA-D3 | [Dropover — Keyboard shortcuts](https://dropoverapp.com/kb/shelf-keyboard-shortcuts) | current documentation, undated | 2026-12-02 |
| SPA-D4 | [Dropover — Custom Actions](https://dropoverapp.com/kb/custom-actions) | last updated 2025-02-14 | 2026-12-02 |
| SPA-D5 | [Dropover — FAQ](https://dropoverapp.com/faq) | current documentation, undated | 2026-12-02 |
| SPA-E1 | [Elgato — Virtual Stream Deck](https://www.elgato.com/us/en/s/virtual-stream-deck) | current product page, undated | 2026-12-02 |
| SPA-E2 | [Elgato — Virtual Stream Deck setup guide](https://www.elgato.com/us/en/explorer/products/stream-deck/virtual-stream-deck-beta-overview/) | updated 2026-03-26 | 2026-12-02 |
| SPA-E3 | [Elgato — Smart Profiles](https://www.elgato.com/us/en/explorer/products/stream-deck/smart-profiles-stream-deck/) | current guide, undated | 2026-12-02 |
| SPA-E4 | [Elgato — Multi Actions](https://help.elgato.com/hc/en-us/articles/360027960912-Elgato-Stream-Deck-Multi-Actions) | updated 2026-06-24 | 2026-12-02 |
| SPA-M1 | [Milanote — Visual note-taking](https://milanote.com/product/note-taking) | current product page, undated | 2026-12-02 |
| SPA-M2 | [Milanote — Creating your first project](https://help.milanote.com/en/articles/112349-creating-your-first-project) | 2026-04-07 | 2026-12-02 |
| SPA-M3 | [Milanote — Nesting boards](https://help.milanote.com/en/articles/9860073-nesting-boards) | 2024-11-18, current documentation | 2026-12-02 |

## Foundations, accessibility and evaluation

| ID / aliases | Source | Publication / update status | Retrieved / verified |
| --- | --- | --- | --- |
| X-R01 | [WCAG 2.2: Contrast (Minimum)](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) | Current understanding page; retrieved 2026-12-01 | 2026-12-01 |
| X-R02 | [WCAG 2.2: Non-text Contrast](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html) | Current understanding page; retrieved 2026-12-01 | 2026-12-01 |
| X-R03 | [WCAG 2.2: Target Size (Minimum)](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html) | Current understanding page; retrieved 2026-12-01 | 2026-12-01 |
| X-R04 / SPA-X4 | [WCAG 2.2: Dragging Movements](https://www.w3.org/WAI/WCAG22/Understanding/dragging-movements.html) | Current understanding page; retrieved 2026-12-01 | 2026-12-01 / 2026-12-02 |
| X-R05 | [WCAG 2.2: Focus Not Obscured (Minimum)](https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html) | Current understanding page; retrieved 2026-12-01 | 2026-12-01 |
| X-R06 | [WCAG 2.2: Content on Hover or Focus](https://www.w3.org/WAI/WCAG22/Understanding/content-on-hover-or-focus.html) | Current understanding page; retrieved 2026-12-01 | 2026-12-01 |
| X-R07 | [Data Mountain: Using Spatial Memory for Document Management](https://www.microsoft.com/en-us/research/publication/data-mountain-using-spatial-memory-for-document-management/) | 1998; historical interaction research, not a modern visual reference | 2026-12-01 |
| X-R08 | [Memory Recognition and Recall in User Interfaces](https://www.nngroup.com/articles/recognition-and-recall/) | 2024-01-15; retrieved 2026-12-01 | 2026-12-01 |
| X-R09 | [Progressive Disclosure](https://www.nngroup.com/articles/progressive-disclosure/) | 2006-12-03; foundational interaction guidance, not current visual styling | 2026-12-01 |
| X-R10 | [Web Vitals](https://web.dev/articles/vitals) | Published 2020-05-04; updated 2024-10-31; current page checked 2026-12-01 | 2026-12-01 |
| SPA-X1 | [Developing a Keyboard Interface](https://www.w3.org/WAI/ARIA/apg/practices/keyboard-interface/) | Current living guidance; no publication date shown | 2026-12-02 |
| SPA-X2 | [Grid Pattern](https://www.w3.org/WAI/ARIA/apg/patterns/grid/) | Current living guidance; no publication date shown | 2026-12-02 |
| SPA-X3 | [Guidelines for Human-AI Interaction](https://www.microsoft.com/en-us/research/publication/guidelines-for-human-ai-interaction/) | CHI 2019; May 2019; historical research applied cautiously | 2026-12-02 |
| FND-01 | [Microsoft Fluent 2: Layout](https://fluent2.microsoft.design/layout) | Living design-system guidance; no publication date shown. | 2026-12-02 |
| FND-02 | [W3C: Use a Clear and Understandable Page Structure](https://www.w3.org/WAI/WCAG2/supplemental/patterns/o2p03-page-structure/) | Page footer gives original content publication 29 April 2021; web presentation January 2022. Supplemental cognitive-accessibility guidance, not a normative WCAG success criterion. | 2026-12-02 |
| FND-03 | [IBM Carbon: Spacing](https://www.carbondesignsystem.com/building-blocks/foundations/spacing/overview) | Page labels this date Last updated. | 2026-12-02 |
| FND-04 | [IBM Carbon: Typography style strategies](https://www.carbondesignsystem.com/building-blocks/foundations/typography/style-strategies) | Page labels this date Last updated. | 2026-12-02 |
| FND-05 | [Apple HIG: Typography](https://developer.apple.com/design/human-interface-guidelines/typography.md) | Current living guidance; no publication date asserted. | 2026-12-02 |
| FND-06 | [Inter typeface family, author documentation](https://rsms.me/inter/) | Current author-maintained specimen and documentation; no publication date asserted. | 2026-12-02 |
| FND-07 | [Adobe Research: Towards Individuated Reading Experiences](https://research.adobe.com/publication/towards-individuated-reading-experiences-different-fonts-increase-reading-speed-for-different-individuals/) | Undated primary publication summary of historical research; not a new 2026 study. | 2026-12-02 |
| FND-08 | [Apple HIG: Icons](https://developer.apple.com/design/human-interface-guidelines/icons) | Current living guidance; no publication date asserted. | 2026-12-02 |
| FND-09 | [W3C WAI: Designing for Web Accessibility](https://www.w3.org/WAI/tips/designing/) | Page footer: updated 16 July 2024, first published September 2015. | 2026-12-02 |
| FND-10 | [CSS Color Module Level 4](https://www.w3.org/TR/css-color-4/) | Document identifies this as a Candidate Recommendation Draft, not a final Recommendation. | 2026-12-02 |
| FND-11 | [Adobe Spectrum 2: Icon fundamentals](https://spectrum.adobe.com/page/iconography/) | Current living design-system guidance; no publication date asserted. | 2026-12-02 |
| FND-12 | [W3C: Use Clear Words](https://www.w3.org/WAI/WCAG2/supplemental/patterns/o3p01-clear-words/) | Page footer gives original content publication 29 April 2021; web presentation January 2022. Supplemental cognitive-accessibility guidance, not a normative WCAG success criterion. | 2026-12-02 |
| FND-13 | [W3C: Understanding SC 1.4.12 Text Spacing](https://www.w3.org/WAI/WCAG22/Understanding/text-spacing.html) | Informative explanation of WCAG 2.2 AA criterion; page footer says updated 1 October 2025. | 2026-12-02 |
| FND-14 | [W3C Internationalization: Text size in translation](https://www.w3.org/International/articles/article-text-size.en.html) | Current accessible guidance with historical examples; no new publication date asserted. | 2026-12-02 |
| FND-15 | [Apple HIG: Right to left](https://developer.apple.com/design/human-interface-guidelines/right-to-left.md) | Current living guidance; no publication date asserted. | 2026-12-02 |
| FND-16 | [CSS Fonts Module Level 4: Optical sizing](https://www.w3.org/TR/css-fonts-4/#font-optical-sizing-def) | Document identifies this as a Working Draft, not a final Recommendation. | 2026-12-02 |
| FND-17 | [Apple HIG: Motion](https://developer.apple.com/design/human-interface-guidelines/motion.md) | Current living guidance; no publication date asserted. | 2026-12-02 |
| WEB-MK-Pause | [Understanding SC 2.2.2: Pause, Stop, Hide](https://www.w3.org/WAI/WCAG22/Understanding/pause-stop-hide.html) | Current page; publication date not established | 2026-12-02 |
| WEB-MK-Animation | [Understanding SC 2.3.3: Animation from Interactions](https://www.w3.org/WAI/WCAG22/Understanding/animation-from-interactions.html) | Current page; publication date not established | 2026-12-02 |
| WEB-MK-ArtDirection | [Prescriptive syntaxes: art-directed images](https://web.dev/learn/images/prescriptive) | Current page; publication date not established | 2026-12-02 |
| X-AESTHETIC | [The Aesthetic-Usability Effect](https://www.nngroup.com/articles/aesthetic-usability-effect/) | Published 2024-02-03; last reviewed 2026-09-01 | 2026-12-02 |

## Reference image provenance

Every local reference below has been visually inspected. File hashes, exact byte sizes and source-study mappings remain in `sources.json`. Processing preserves the source composition; a sampled animation frame is identified as a still.

### Apple

**[apple-macos27-materials.jpg](images/references/apple-macos27-materials.jpg)** — Mail content and controls in Apple’s current macOS 27 presentation.

- Source: [Current product marketing illustration](https://www.apple.com/os/macos/); [original asset](https://www.apple.com/v/os/g/images/macos/highlights/liquid_glass__bf6kssw93vrm_large.jpg).
- Credit: Apple. Date: 2026; retrieved 2026-12-01.
- Local size: 1260 × 680. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

**[apple-macos27-contextual-overlay.jpg](images/references/apple-macos27-contextual-overlay.jpg)** — Contextual Visual Intelligence actions next to a selected image.

- Source: [Current product marketing illustration](https://www.apple.com/os/macos/); [original asset](https://www.apple.com/v/os/g/images/macos/siri/mac__16rdvryuvv6e_large.jpg).
- Credit: Apple. Date: 2026; retrieved 2026-12-01.
- Local size: 696 × 452. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### Google

**[google-m3-expressive-components.jpg](images/references/google-m3-expressive-components.jpg)** — Material 3 Expressive mobile component and screen examples.

- Source: [Research/design-system illustration](https://design.google/library/expressive-material-design-google-research); [original asset](https://storage.googleapis.com/gd-prod/images/9eb4679b-45ac-4202-9749-deae98c5b904.799a99c1196c2fd4.webp).
- Credit: Google. Date: 2025; retrieved 2026-12-01.
- Local size: 1600 × 800. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

**[google-expressive-email.jpg](images/references/google-expressive-email.jpg)** — Expressive email concept from Google’s 2025 research. Its “4x faster” badge is a publisher study claim, not a measured result for Summon or a universal outcome.

- Source: [Research concept, not a claim about current Gmail](https://design.google/library/expressive-material-design-google-research); [original asset](https://storage.googleapis.com/gd-prod/images/d651bb02-a503-448d-b70e-968ecfaa266c.799a99c1196c2fd4.webp).
- Credit: Google. Date: 2025; retrieved 2026-12-01.
- Local size: 1280 × 1600. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### Microsoft

**[microsoft-fluent-acrylic.jpg](images/references/microsoft-fluent-acrylic.jpg)** — Fluent Acrylic material example.

- Source: [Current design-system illustration](https://fluent2.microsoft.design/material); [original asset](https://fluent2websitecdn.azureedge.net/cdn/designlanguage-material-acrylic-01.B607uS6o.webp).
- Credit: Microsoft. Date: None; retrieved 2026-12-01.
- Local size: 1536 × 940. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

**[microsoft-fluent-mica.jpg](images/references/microsoft-fluent-mica.jpg)** — Fluent’s empty dark and light Mica panels illustrating wallpaper-tinted opaque material.

- Source: [Current design-system illustration](https://fluent2.microsoft.design/material); [original asset](https://fluent2websitecdn.azureedge.net/cdn/designlanguage-material-mica-01.pb5eTBl_.webp).
- Credit: Microsoft. Date: None; retrieved 2026-12-01.
- Local size: 1536 × 940. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### Adobe

**[adobe-spectrum2-components.jpg](images/references/adobe-spectrum2-components.jpg)** — Spectrum 2 introductory component montage, published December 12, 2023; historical system rationale paired here with current Spectrum guidance.

- Source: [Historical system-introduction illustration; current system documented separately](https://adobe.design/ideas/introducing-spectrum-2); [original asset](https://adobe.design/ideas/media_117cc15fc21bedc0dbedc2e0243e25cbd53c1d2a9.jpg?width=1400&format=pjpg&optimize=medium).
- Credit: Adobe. Date: 2023-12-12; retrieved 2026-12-01.
- Local size: 1400 × 1050. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

**[adobe-spectrum2-type-roles.jpg](images/references/adobe-spectrum2-type-roles.jpg)** — Current Spectrum component typography roles: pills, input and toast.

- Source: [Current design-system illustration](https://spectrum.adobe.com/page/body); [original asset](https://spectrum.adobe.com/page/media_114c9ac62642286319d93c86aba5097a85752c1a0.png?width=1200&format=png&optimize=medium).
- Credit: Adobe. Date: None; retrieved 2026-12-01.
- Local size: 1200 × 600. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### IBM

**[ibm-carbon-light.jpg](images/references/ibm-carbon-light.jpg)** — Carbon dashboard in its White theme.

- Source: [Current design-system illustration](https://www.carbondesignsystem.com/building-blocks/foundations/color/overview); [original asset](https://cdn.carbondesignsystem.com/cxp-prod-payload-cms/color-overview-themes-white.png).
- Credit: IBM. Date: 2026-09-25 (page update); retrieved 2026-12-01.
- Local size: 1600 × 1066. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

**[ibm-carbon-dark.jpg](images/references/ibm-carbon-dark.jpg)** — The corresponding Carbon dashboard in Gray 90.

- Source: [Current design-system illustration](https://www.carbondesignsystem.com/building-blocks/foundations/color/overview); [original asset](https://cdn.carbondesignsystem.com/cxp-prod-payload-cms/color-overview-themes-gray90.png).
- Credit: IBM. Date: 2026-09-25 (page update); retrieved 2026-12-01.
- Local size: 1600 × 1066. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### Atlassian

**[atlassian-jira-refresh.jpg](images/references/atlassian-jira-refresh.jpg)** — Jira screen illustrating the refreshed Atlassian typography, icons and controls.

- Source: [2025 release illustration; rollout caveats apply](https://atlassian.design/whats-new/atlassian-ui-refresh-updates/); [original asset](https://atlassian.design/assets/829578028a8c/static/jira-screen-new-styles-fb273e94e629d50d5d3885d03ecb5624.png).
- Credit: Atlassian. Date: 2025-04-22; retrieved 2026-12-01.
- Local size: 1404 × 748. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

**[atlassian-type-refresh.jpg](images/references/atlassian-type-refresh.jpg)** — Comparison of previous typography and Atlassian Sans/Mono.

- Source: [2025 release illustration](https://atlassian.design/whats-new/atlassian-ui-refresh-updates/); [original asset](https://atlassian.design/assets/829578028a8c/static/typography-styles-b889dbaf6f13264e69cfaf26022e5768.png).
- Credit: Atlassian. Date: 2025-04-22; retrieved 2026-12-01.
- Local size: 1404 × 740. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### Slack

**[slack-activity-overview.jpg](images/references/slack-activity-overview.jpg)** — Slack Activity interface from the Activity 2.0 design account.

- Source: [Product design case-study image](https://slack.design/articles/no-small-task-evolving-the-way-millions-catch-up-in-slack/); [original asset](https://slack.design/wp-content/uploads/sites/8/2026/04/Hero-Image-1-1.png?w=1400).
- Credit: Slack. Date: 2026 (article; asset path April); retrieved 2026-12-01.
- Local size: 1400 × 787. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

**[slack-activity-saved-views.jpg](images/references/slack-activity-saved-views.jpg)** — Saved Views controls in the Activity design case study.

- Source: [Product design case-study image](https://slack.design/articles/no-small-task-evolving-the-way-millions-catch-up-in-slack/); [original asset](https://slack.design/wp-content/uploads/sites/8/2026/04/Saved-Views.png).
- Credit: Slack. Date: 2026 (article; asset path April); retrieved 2026-12-01.
- Local size: 1200 × 900. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### Canva

**[canva-visual-suite.jpg](images/references/canva-visual-suite.jpg)** — Canva’s 2025 Visual Suite launch composition showing content, format choices and collaborator cursors; a marketing illustration, not a current live-app capture.

- Source: [2025 product launch illustration](https://www.canva.com/newsroom/news/canva-create-2025/); [original asset](https://content-management-files.canva.com/4e5a9c81-05a4-41dd-91ef-8d2fa41b9af4/Doctopus_Still1.png).
- Credit: Canva. Date: 2025; retrieved 2026-12-01.
- Local size: 1600 × 900. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

**[canva-editor-tools-2026.jpg](images/references/canva-editor-tools-2026.jpg)** — Canva editor with contextual image tools beside a fashion design.

- Source: [Current product article screenshot](https://www.canva.com/newsroom/news/ai-controls-canva/); [original asset](https://content-management-files.canva.com/353cf1a7-2068-4f24-b21b-00dcfe1c18bc/OffSwitch2.png).
- Credit: Canva. Date: 2026-11-19; retrieved 2026-12-01.
- Local size: 1600 × 900. Processing: Resized to maximum 1600px without cropping and JPEG encoded; composition unchanged.

### Linear

**[linear-2026-sidebar.webp](images/references/linear-2026-sidebar.webp)** — Before-and-after sidebar study: reduced icon prominence and muted navigation.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://linear.app/now/behind-the-latest-design-refresh); [original asset](https://webassets.linear.app/images/ornj730p/production/b6d6be14c96978b10553cfb9205be1065087e793-3904x2720.png?q=95&auto=format&dpr=2).
- Credit: Linear. Date: 2026-03-12; retrieved 2026-12-01.
- Local size: 1400 × 975. Processing: Official CDN rendition requested with w=1400&fm=webp&q=85. Full composition preserved; no cropping or local pixel edits.

**[linear-2026-surfaces.webp](images/references/linear-2026-surfaces.webp)** — Before-and-after surface study: softer separators between work areas.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://linear.app/now/behind-the-latest-design-refresh); [original asset](https://webassets.linear.app/images/ornj730p/production/67561baa677fbc429d94edd080e95aecabb6bae2-3904x2720.png?q=95&auto=format&dpr=2).
- Credit: Linear. Date: 2026-03-12; retrieved 2026-12-01.
- Local size: 1400 × 975. Processing: Official CDN rendition requested with w=1400&fm=webp&q=85. Full composition preserved; no cropping or local pixel edits.

### Notion

**[notion-2026-page-rhythm.webp](images/references/notion-2026-page-rhythm.webp)** — Project kickoff page illustrating reading rhythm and content hierarchy.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://www.notion.com/blog/updating-the-design-of-notion-pages); [original asset](https://images.ctfassets.net/spoqsaf9291f/7qPv9ZQVCbHjMCVcv7FSM7/dcbd1b1d296c983d1b374e83d4831db2/2.png?fm=webp&q=55&w=1920).
- Credit: Notion. Date: 2026-03-18; retrieved 2026-12-01.
- Local size: 958 × 1500. Processing: Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

**[notion-2026-adjacent-spacing.webp](images/references/notion-2026-adjacent-spacing.webp)** — Mixed paragraphs and lists illustrating context-sensitive spacing.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://www.notion.com/blog/updating-the-design-of-notion-pages); [original asset](https://images.ctfassets.net/spoqsaf9291f/52L59S6ncAlazQktHVG0gX/14453bb3afd68f48691618fe527a4101/7.png?fm=webp&q=55&w=3840).
- Credit: Notion. Date: 2026-03-18; retrieved 2026-12-01.
- Local size: 1628 × 1392. Processing: Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### Raycast

**[raycast-2026-launcher.webp](images/references/raycast-2026-launcher.webp)** — Raycast new launcher interface shown over a desktop background.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://www.raycast.com/blog/the-new-raycast); [original asset](https://www.raycast.com/uploads/blog-new-raycast/app.png).
- Credit: Raycast. Date: 2026-05-14; retrieved 2026-12-01.
- Local size: 1600 × 872. Processing: Locally resized proportionally to 1600px width with Pillow LANCZOS, then encoded WebP quality 90, method 6. Full composition preserved; no cropping or content edits.

**[raycast-2026-compact.webp](images/references/raycast-2026-compact.webp)** — Compact mode reduces launcher chrome around the immediate action.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://manual.raycast.com/new-in-v2); [original asset](https://fz1sd71lwhbqy6sh.public.blob.vercel-storage.com/raycast/images/app/new-in-v2/newinv2-design-compact.png).
- Credit: Raycast. Date: None; retrieved 2026-12-01.
- Local size: 1600 × 453. Processing: Locally resized proportionally to 1600px width with Pillow LANCZOS, then encoded WebP quality 90, method 6. Full composition preserved; no cropping or content edits.

### Cultured Code (Things)

**[things-os26-mac.jpg](images/references/things-os26-mac.jpg)** — Things on macOS: calm task rows and a subtly translucent sidebar.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://culturedcode.com/things/blog/2025/09/things-for-os-26/); [original asset](https://culturedcode.com/frozen/2025/09/things-os26-screenshot-macos-io75.jpg).
- Credit: Cultured Code (Things). Date: 2025-09-15; retrieved 2026-12-01.
- Local size: 1800 × 1200. Processing: Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

**[things-os26-ipad.jpg](images/references/things-os26-ipad.jpg)** — Things on iPad: multiple windows and exposed menu commands.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://culturedcode.com/things/blog/2025/09/things-for-os-26/); [original asset](https://culturedcode.com/frozen/2025/09/things-os26-powerfulipad-io75.jpg).
- Credit: Cultured Code (Things). Date: 2025-09-15; retrieved 2026-12-01.
- Local size: 1360 × 978. Processing: Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### Craft

**[craft-2026-document-and-sidebar.webp](images/references/craft-2026-document-and-sidebar.webp)** — Craft document and sidebars after the September 2026 visual refinements.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://www.craft.do/blog/craft-update-3-6-5); [original asset](https://www.craft.do/images/content/blog/craft-update-3-6-5/image-2.jpg).
- Credit: Craft. Date: 2026-09-15; retrieved 2026-12-01.
- Local size: 1600 × 900. Processing: Locally encoded WebP quality 90, method 6 with Pillow; retained 1600×900 dimensions and full composition. No cropping or content edits.

**[craft-2026-toolbar.webp](images/references/craft-2026-toolbar.webp)** — Craft document browser with rounded glass toolbar controls.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://www.craft.do/blog/craft-update-3-6-5); [original asset](https://www.craft.do/images/content/blog/craft-update-3-6-5/image-3.jpg).
- Credit: Craft. Date: 2026-09-15; retrieved 2026-12-01.
- Local size: 1600 × 900. Processing: Locally encoded WebP quality 90, method 6 with Pillow; retained 1600×900 dimensions and full composition. No cropping or content edits.

### Shiny Frog (Bear)

**[bear-current-editor.jpg](images/references/bear-current-editor.jpg)** — Bear Mac editor with tags, note list, and a readable central writing surface.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://bear.app/); [original asset](https://bear.app/images/home/hero_mac.jpg).
- Credit: Shiny Frog (Bear). Date: None; retrieved 2026-12-01.
- Local size: 1258 × 919. Processing: Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

**[bear-current-themes.png](images/references/bear-current-themes.png)** — Bear theme examples with English, Chinese, and Arabic text.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://bear.app/); [original asset](https://bear.app/images/home/feature_spot_3.png).
- Credit: Shiny Frog (Bear). Date: None; retrieved 2026-12-01.
- Local size: 617 × 594. Processing: Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### Doist (Todoist)

**[todoist-2026-quick-add.png](images/references/todoist-2026-quick-add.png)** — Todoist Quick Add before and after its 2026 progressive-disclosure redesign.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://www.todoist.com/help/todoist/product-updates/2026-changelog-HD3jJAtLd); [original asset](https://res.cloudinary.com/imagist/image/fetch/q_auto,f_auto,c_scale,w_800/https%3A%2F%2Fget.todoist.help%2Fhc%2Farticle_attachments%2F30261431844380).
- Credit: Doist (Todoist). Date: 2026-08-20; retrieved 2026-12-01.
- Local size: 800 × 224. Processing: Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

**[todoist-2026-recurring-tasks.png](images/references/todoist-2026-recurring-tasks.png)** — Todoist recurring task entry with recognized date and schedule controls.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://www.todoist.com/features); [original asset](https://res.cloudinary.com/imagist/image/upload/f_auto,q_auto/v1772543380/product-ui/scenes/en/RecurringDueDates-red).
- Credit: Doist (Todoist). Date: None; retrieved 2026-12-01.
- Local size: 1180 × 1100. Processing: Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### Readdle (Spark)

**[spark-current-priority-inbox.png](images/references/spark-current-priority-inbox.png)** — Spark desktop email list and reading pane with collaboration comments visible beside the message.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://sparkmailapp.com/); [original asset](https://cdn-rdstaticassets.readdle.com/assets/spark/07102026/pages/home/illustration-expand.png?1796036505).
- Credit: Readdle (Spark). Date: None; retrieved 2026-12-01.
- Local size: 1200 × 675. Processing: Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

**[spark-2026-inbox-choices.webp](images/references/spark-2026-inbox-choices.webp)** — Spark desktop with compact navigation rail, inbox list, and large reading pane, from the Classic migration guide.

- Source: [official product screenshot or explanatory comparison; marketing composites identified in captions](https://sparkmailapp.com/blog/spark-vs-spark-classic); [original asset](https://cdn-rdstaticassets.readdle.com/spark/Blog/spark-vs-spark-classic/Migration%20Campaign%20Blog%20post%20Static.webp).
- Credit: Readdle (Spark). Date: 2026-04-27; retrieved 2026-12-01.
- Local size: 1920 × 1080. Processing: Downloaded unchanged from the exact source URL listed; no local resizing, cropping, encoding, or content edits. Any server rendition is preserved in the URL.

### OpenAI

**[openai-type-scale.webp](images/references/openai-type-scale.webp)** — Descending type sizes demonstrate a controlled hierarchy on a white poster.

- Source: [brand typography specimen](https://openai.com/brand/); [original asset](https://images.ctfassets.net/kftzwdyauwt9/26cZeYyyIlAxoJcfVZE2J7/3d8e13e3714afebdf7b98d70f5b9d120/OAI_BrandPage_12.png?w=3840&q=90&fm=webp).
- Credit: OpenAI. Date: None; retrieved 2026-12-01.
- Local size: 1080 × 1350. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[openai-research-covers.webp](images/references/openai-research-covers.webp)** — Pastel research covers share a precise typographic structure while varying color.

- Source: [brand editorial composition](https://openai.com/brand/); [original asset](https://images.ctfassets.net/kftzwdyauwt9/1BjaIs5eT4OcDORVDEMHPQ/ab83c3390982fcee1f66d6fe7bd6e7e6/OAI_BrandPage_07_1080x1350.png?w=3840&q=90&fm=webp).
- Credit: OpenAI. Date: None; retrieved 2026-12-01.
- Local size: 1080 × 1350. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[openai-homepage-research-card.webp](images/references/openai-homepage-research-card.webp)** — Dark editorial artwork with large Astra and Sol typography and a luminous arc; homepage feature tile.

- Source: [Current homepage editorial feature artwork, not a complete webpage screenshot](https://openai.com/); [original asset](https://images.ctfassets.net/kftzwdyauwt9/1d9c8KyvgsiVxdUcBhE4L0/238c81e25d7e93e43c25c76e81d0f741/Art_Card_16x9__2_.png?w=3840&q=90&fm=webp).
- Credit: OpenAI. Date: Undated current homepage asset; retrieved 2026-12-02.
- Local size: 1600 × 901. Processing: Converted to WebP at quality 88; scaled proportionally to at most 1600 px; complete composition preserved.

### Anthropic

**[anthropic-design-controls.webp](images/references/anthropic-design-controls.webp)** — A design preview is shown beside theme, density, color, font, and scale controls.

- Source: [official product launch composition](https://www.anthropic.com/news/claude-design-anthropic-labs); [original asset](https://assets.claude.com/27d189475a69c8d847540d09821db517a2f7c66d.jpg?w=2560&q=70&fm=webp&fit=max).
- Credit: Anthropic. Date: 2026-04-17; retrieved 2026-12-01.
- Local size: 1600 × 898. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[anthropic-identity-article-grid.webp](images/references/anthropic-identity-article-grid.webp)** — Warm illustrated article cards show terracotta, cream, and gray surfaces; the cards contain 2023 dates.

- Source: [historical brand-system composition](https://geist.co/work/anthropic); [original asset](https://geist-studio.transforms.svdcdn.com/production/assets/anthropic/Anthropic_ArticleTiles.png?w=2880&h=1620&auto=compress%2Cformat&fit=min&dm=1720750836&s=51223a09709d1622075fee5e50ad690e).
- Credit: Geist Studio / Anthropic. Date: 2023 launch-era identity; case study undated; retrieved 2026-12-01.
- Local size: 1600 × 900. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[claude-homepage-film-poster.webp](images/references/claude-homepage-film-poster.webp)** — Person working among papers, books and wall notes; official film poster.

- Source: [Current homepage hero film poster, not a complete webpage screenshot](https://claude.com/); [original asset](https://assets.claude.ai/videos/login-hero-kt3-still-005fec8b.webp).
- Credit: Anthropic. Date: Undated current homepage asset; retrieved 2026-12-02.
- Local size: 1200 × 1500. Processing: Converted to WebP at quality 88; scaled proportionally to at most 1600 px; complete composition preserved.

### Squarespace

**[squarespace-foundations-work.webp](images/references/squarespace-foundations-work.webp)** — A dense dark gallery frames a diverse collection of creative brand work.

- Source: [brand-guidelines gallery](https://www.squarespace.com/blog/squarespace-foundations-build); [original asset](https://static1.squarespace.com/static/5134cbefe4b0c6fb04df8065/t/6a0ca5f7875d71233fa14202/1779213838855/G068_Brand+Guidelines_Microsite_MAKINGIT_Inline2_2500x1600px.jpg).
- Credit: Squarespace. Date: 2026-05-20; retrieved 2026-12-01.
- Local size: 1600 × 1024. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[squarespace-foundations-type.webp](images/references/squarespace-foundations-type.webp)** — Oversized black letterforms occupy a sparse white specimen with compact navigation.

- Source: [brand typography specimen](https://www.squarespace.com/blog/squarespace-foundations-build); [original asset](https://static1.squarespace.com/static/5134cbefe4b0c6fb04df8065/t/6a0ca55b47c37442665c6107/1779213661256/G068_Brand+Guidelines_Microsite_MAKINGIT_Inline3_2500x1600px.jpg).
- Credit: Squarespace. Date: 2026-05-20; retrieved 2026-12-01.
- Local size: 1600 × 1024. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[squarespace-homepage-hero-poster.webp](images/references/squarespace-homepage-hero-poster.webp)** — Sculptural leaves silhouetted against a warm glow; official hero film poster, 500 px wide.

- Source: [Current homepage hero film poster; September 2026 in asset path, not verified publication date](https://www.squarespace.com/); [original asset](https://media-www.sqspcdn.com/images/pages/homepage-2025/hero/videos/sept-2026/plants-desktop-poster-500w.jpg).
- Credit: Squarespace. Date: Undated current homepage asset; retrieved 2026-12-02.
- Local size: 500 × 280. Processing: Converted to WebP at quality 88; scaled proportionally to at most 1600 px; complete composition preserved.

### Figma

**[figma-ui3-overview.webp](images/references/figma-ui3-overview.webp)** — Subdued UI3 panels surround a colorful creative canvas in a promotional composition.

- Source: [historical product design case study](https://www.figma.com/blog/our-approach-to-designing-ui3/); [original asset](https://cdn.sanity.io/images/599r6htc/regionalized/3225dab2b34419e6bc17bf52633ed13b4e86cd6d-3262x1836.jpg?rect=1,0,3260,1836&w=1632&h=919&q=75&fit=max&auto=format).
- Credit: Figma. Date: 2024-10-01; retrieved 2026-12-01.
- Local size: 1440 × 811. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[figma-ui3-docked-panel.webp](images/references/figma-ui3-docked-panel.webp)** — A close-up shows the left navigation panel attached to the canvas edge after feedback.

- Source: [historical product interaction evidence](https://www.figma.com/blog/our-approach-to-designing-ui3/); [original asset](https://cdn.sanity.io/images/599r6htc/regionalized/3b6deb50232a25d2b62b6dcd17b701518ecb7d4d-780x1168.png?w=390&h=584&q=75&fit=max&auto=format).
- Credit: Figma. Date: 2024-10-01; retrieved 2026-12-01.
- Local size: 780 × 1168. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[figma-homepage-expressive-type.webp](images/references/figma-homepage-expressive-type.webp)** — Vivid pink and turquoise specimen with curved point-based type.

- Source: [Current homepage expressive-type demonstration asset, not a complete webpage screenshot](https://www.figma.com/); [original asset](https://cdn.sanity.io/images/599r6htc/regionalized/a43092a3987b43555ead7b8bba779647c4f28fc1-656x816.png?w=656&h=816&q=75&fit=max&auto=format).
- Credit: Figma. Date: Undated current homepage asset; retrieved 2026-12-02.
- Local size: 656 × 816. Processing: Converted to WebP at quality 88; scaled proportionally to at most 1600 px; complete composition preserved.

### Framer

**[framer-canvas-agent.webp](images/references/framer-canvas-agent.webp)** — Dark editor panels frame a studio website with an agent conversation panel at right.

- Source: [current homepage product composition](https://www.framer.com/); [original asset](https://framerusercontent.com/images/p1nlsreSG3OgmowrP67Zn84BQZY.webp?width=2048&height=1412).
- Credit: Framer. Date: None; retrieved 2026-12-01.
- Local size: 1600 × 1103. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[framer-cms-agent.webp](images/references/framer-cms-agent.webp)** — A compact dark CMS collection table uses restrained chrome and a blue selected row.

- Source: [current homepage product composition](https://www.framer.com/); [original asset](https://framerusercontent.com/images/uHqR4DeCTki45dB5NH7QbxD00U.jpg?width=1500&height=960).
- Credit: Framer. Date: None; retrieved 2026-12-01.
- Local size: 1500 × 960. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[framer-homepage-site-example.webp](images/references/framer-homepage-site-example.webp)** — Tall dark Haus studio website example with a bold wordmark and landscape imagery.

- Source: [Current homepage website-preview example; demonstrates the result created with the product](https://www.framer.com/); [original asset](https://framerusercontent.com/images/EX9NZExSFA4eodl7ZJOzgSOmf0.jpg?lossless=1&width=1200&height=1549).
- Credit: Framer. Date: Undated current homepage asset; retrieved 2026-12-02.
- Local size: 1200 × 1549. Processing: Converted to WebP at quality 88; scaled proportionally to at most 1600 px; complete composition preserved.

### Webflow

**[webflow-visual-code-editing.webp](images/references/webflow-visual-code-editing.webp)** — A form element is selected and edited directly inside the Webflow canvas.

- Source: [official product announcement screenshot](https://webflow.com/blog/2026-builder-keynote); [original asset](https://cdn.prod.website-files.com/687e8d1b96312cc631cafec7/6a973a3cbcd0d92df2433c04_AICC_visual_editing%20(1).png).
- Credit: Webflow. Date: 2026 builder keynote; retrieved 2026-12-01.
- Local size: 1095 × 626. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[webflow-breakpoint-canvas.webp](images/references/webflow-breakpoint-canvas.webp)** — Several responsive layouts appear side by side inside one dark editor interface.

- Source: [official product announcement screenshot](https://webflow.com/blog/2026-builder-keynote); [original asset](https://cdn.prod.website-files.com/687e8d1b96312cc631cafec7/6a974e27be2c83b95c12b87c_Breakpoint%20Canvas%201280x720.png).
- Credit: Webflow. Date: 2026 builder keynote; retrieved 2026-12-01.
- Local size: 1600 × 900. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[webflow-homepage-desktop.webp](images/references/webflow-homepage-desktop.webp)** — Finished insurance website framed by visual editing controls.

- Source: [Current homepage promotional editor composition](https://webflow.com/); [original asset](https://cdn.prod.website-files.com/686294e263eb7e215bd232f7/68c9a39c128261b2128439d0_webflow-desktop.webp).
- Credit: Webflow. Date: Undated current homepage asset; retrieved 2026-12-02.
- Local size: 1600 × 944. Processing: Converted to WebP at quality 88; scaled proportionally to at most 1600 px; complete composition preserved.

### Vercel

**[vercel-geist-serif.webp](images/references/vercel-geist-serif.webp)** — A grid of high-contrast serif posters shows Vercel’s newer editorial display voice.

- Source: [brand typography composition](https://vercel.com/blog/introducing-geist-serif); [original asset](https://vercel.com/vc-ap-vercel-marketing/_next/image?url=https%3A%2F%2Fassets.vercel.com%2Fimage%2Fupload%2Fcontentful%2Fimage%2Fe5382hct74si%2F1iLdbvcNHGxxAp2VKP37IE%2Fc707d3450ae7fffbc239f23bdd0a9973%2Fposters-light.png&w=1920&q=95).
- Credit: Vercel. Date: 2026-10-30; retrieved 2026-12-01.
- Local size: 1600 × 1414. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[vercel-dashboard-2026.webp](images/references/vercel-dashboard-2026.webp)** — Light dashboard interface uses a left sidebar and deployment details.

- Source: [official product release screenshot](https://vercel.com/changelog/dashboard-navigation-redesign-rollout); [original asset](https://vercel.com/vc-ap-vercel-marketing/_next/image?url=https%3A%2F%2Fassets.vercel.com%2Fimage%2Fupload%2Fcontentful%2Fimage%2Fe5382hct74si%2F2Y43YuHnMCvnuYMC3VCvWX%2F9a16131f4a4a06532246b10258b43cff%2FDash_-_Light__2_.png&w=1920&q=95).
- Credit: Vercel. Date: 2026-02-26; retrieved 2026-12-01.
- Local size: 1200 × 628. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[vercel-homepage-desktop-proof.webp](images/references/vercel-homepage-desktop-proof.webp)** — Notion interface customer-proof artwork; paired wide and narrow compositions preserve the subject.

- Source: [Current homepage desktop customer-proof artwork](https://vercel.com/); [original asset](https://lishhsx6kmthaacj.public.blob.vercel-storage.com/notion-desktop-light.webp).
- Credit: Vercel / Notion. Date: Undated current homepage asset; retrieved 2026-12-02.
- Local size: 1600 × 843. Processing: Converted to WebP at quality 88; scaled proportionally to at most 1600 px; complete composition preserved.

**[vercel-homepage-mobile-proof.webp](images/references/vercel-homepage-mobile-proof.webp)** — Notion interface customer-proof artwork; paired wide and narrow compositions preserve the subject.

- Source: [Current homepage mobile customer-proof artwork, useful for comparing deliberate art direction](https://vercel.com/); [original asset](https://lishhsx6kmthaacj.public.blob.vercel-storage.com/notion-mobile-light.webp).
- Credit: Vercel / Notion. Date: Undated current homepage asset; retrieved 2026-12-02.
- Local size: 1284 × 1026. Processing: Converted to WebP at quality 88; scaled proportionally to at most 1600 px; complete composition preserved.

### Dropbox

**[dropbox-variable-type.webp](images/references/dropbox-variable-type.webp)** — Oversized blue and orange letterforms appear with a labeled collaborator cursor.

- Source: [current brand typography specimen](https://brand.dropbox.com/typography); [original asset](https://cdn.prod.website-files.com/66c503d081b2f012369fc5d2/673bd08c554a9ff79e07512a_Frame%201400003462.webp).
- Credit: Dropbox. Date: None; retrieved 2026-12-01.
- Local size: 814 × 604. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[dropbox-brand-framework.webp](images/references/dropbox-brand-framework.webp)** — A light grid combines letterforms, bright color fields, motion curves, icons, and image motifs.

- Source: [current brand-system overview](https://brand.dropbox.com/); [original asset](https://cdn.prod.website-files.com/66c503d081b2f012369fc5d2/675afe21a3d123e2ef72f69a_Home.png).
- Credit: Dropbox. Date: None; retrieved 2026-12-01.
- Local size: 1200 × 630. Processing: Resized without cropping to a maximum of 1600 pixels and encoded as WebP for reference use.

**[dropbox-homepage-workflow.webp](images/references/dropbox-homepage-workflow.webp)** — Layered document, people and media with concrete file action prompts; official promotional composition.

- Source: [Homepage workflow/prompt promotional composition from fetched page variant; not whole-page capture](https://www.dropbox.com/); [original asset](https://fjord.dropboxstatic.com/warp/conversion/dropbox/warp/en-us/product-ui/chat-gpt/smarter-dropbox-1485x1485.png?id=a371f3ae-259a-4be2-a1bd-dc50f517eed5&output_type=png).
- Credit: Dropbox. Date: Undated current homepage asset; retrieved 2026-12-02.
- Local size: 1485 × 1485. Processing: Converted to WebP at quality 88; scaled proportionally to at most 1600 px; complete composition preserved.

### Alfred

**[alfred-grid-navigation.webp](images/references/alfred-grid-navigation.webp)** — Grid View displays a visual file collection with named thumbnails and an active item.

- Source: [Product documentation screenshot](https://www.alfredapp.com/help/workflows/user-interface/grid/); [original asset](https://www.alfredapp.com/help/workflows/user-interface/grid/demo-navigation.png).
- Credit: Alfred. Date: Current documentation; undated asset; retrieved 2026-12-02.
- Local size: 1480 × 1098. Processing: Full composition preserved; resized to maximum 1600px and WebP encoded.

**[alfred-universal-actions.webp](images/references/alfred-universal-actions.webp)** — Universal Actions separates selected text from actions available for it.

- Source: [Product documentation screenshot](https://www.alfredapp.com/help/features/universal-actions/); [original asset](https://www.alfredapp.com/help/features/universal-actions/universal-actions-text-action.png).
- Credit: Alfred. Date: Current documentation; undated asset; retrieved 2026-12-02.
- Local size: 1600 × 1068. Processing: Full composition preserved; resized to maximum 1600px and WebP encoded.

### Obsidian

**[obsidian-canvas-grouping.webp](images/references/obsidian-canvas-grouping.webp)** — Canvas groups mixed notes and images on a user-arranged field.

- Source: [Product marketing screenshot](https://obsidian.md/canvas); [original asset](https://obsidian.md/images/canvas/obsidian-canvas-cookies.png).
- Credit: Obsidian. Date: Current product page; undated asset; retrieved 2026-12-02.
- Local size: 1600 × 1120. Processing: Full composition preserved; resized to maximum 1600px and WebP encoded.

**[obsidian-canvas-help-vault.webp](images/references/obsidian-canvas-help-vault.webp)** — A Canvas containing a wider collection of linked notes and groups.

- Source: [Product marketing screenshot](https://obsidian.md/canvas); [original asset](https://obsidian.md/images/canvas/demo-help-vault.png).
- Credit: Obsidian. Date: Current product page; undated asset; retrieved 2026-12-02.
- Local size: 1600 × 787. Processing: Full composition preserved; resized to maximum 1600px and WebP encoded.

### Allume (formerly Muse)

**[allume-2026-light-board.webp](images/references/allume-2026-light-board.webp)** — Allume light-mode nested board with varied content and restrained navigation.

- Source: [Product marketing screenshot](https://allume.com/); [original asset](https://media.allume.com/website/2026/v4.0/screenshots/Mac%20-%20Darwin%20-%20light.webp).
- Credit: Allume (formerly Muse). Date: 2026 v4.0 asset path; current product page; retrieved 2026-12-02.
- Local size: 1600 × 1045. Processing: Full composition preserved; resized to maximum 1600px and WebP encoded.

**[allume-2026-dark-board.webp](images/references/allume-2026-dark-board.webp)** — Allume dark-mode board keeps content planes distinct from lighter navigation.

- Source: [Product marketing screenshot](https://allume.com/); [original asset](https://media.allume.com/website/2026/v4.0/screenshots/Mac%20-%20Darwin%20-%20dark.webp).
- Credit: Allume (formerly Muse). Date: 2026 v4.0 asset path; current product page; retrieved 2026-12-02.
- Local size: 1600 × 1045. Processing: Full composition preserved; resized to maximum 1600px and WebP encoded.

### Dropover

**[dropover-2026-shelf-colors.webp](images/references/dropover-2026-shelf-colors.webp)** — Dropover shelf customization exposes name, color and pinning; one sampled frame from the 5.4 release animation.

- Source: [Still from official product animation](https://dropoverapp.com/whats-new/5.4.0); [original asset](https://dropoverapp.com/assets/images/articles/5-4_colors.gif).
- Credit: Dropover. Date: 2026-11-01 release article; retrieved 2026-12-02.
- Local size: 1600 × 1118. Processing: Full composition preserved; resized to maximum 1600px and WebP encoded. Sampled frame 77 of 155 from source GIF.

**[dropover-2026-shelf-sort.webp](images/references/dropover-2026-shelf-sort.webp)** — Dropover shelf detail exposes sort choices while preserving recognisable files.

- Source: [Product documentation screenshot](https://dropoverapp.com/whats-new/5.4.0); [original asset](https://dropoverapp.com/assets/images/articles/5-4_sort.jpg).
- Credit: Dropover. Date: 2026-11-01 release article; retrieved 2026-12-02.
- Local size: 1600 × 912. Processing: Full composition preserved; resized to maximum 1600px and WebP encoded.

### Elgato / Stream Deck

**[elgato-virtual-deck-layout.webp](images/references/elgato-virtual-deck-layout.webp)** — Virtual Stream Deck key layout with empty positions hidden; this is an appearance example, not the settings screen.

- Source: [Product documentation screenshot](https://www.elgato.com/us/en/explorer/products/stream-deck/virtual-stream-deck-beta-overview/); [original asset](https://d32bbxx72p2025.cloudfront.net/images/VSD_-_Layout_Dc5Rjag.width-702.format-webp.webp).
- Credit: Elgato / Stream Deck. Date: Guide updated 2026-03-26; asset date unspecified; retrieved 2026-12-02.
- Local size: 702 × 394. Processing: Full composition preserved; resized to maximum 1600px and WebP encoded.

**[elgato-virtual-deck-desktop.webp](images/references/elgato-virtual-deck-desktop.webp)** — Virtual Stream Deck shown on a working desktop, making its overlay model visible.

- Source: [Product marketing composite](https://www.elgato.com/us/en/explorer/products/stream-deck/virtual-stream-deck-beta-overview/); [original asset](https://d32bbxx72p2025.cloudfront.net/images/Virtual_Stream_Deck_-_Laptop.width-702.format-webp.webp).
- Credit: Elgato / Stream Deck. Date: Guide updated 2026-03-26; asset date unspecified; retrieved 2026-12-02.
- Local size: 702 × 394. Processing: Full composition preserved; resized to maximum 1600px and WebP encoded.

### Milanote

**[milanote-visual-notes.webp](images/references/milanote-visual-notes.webp)** — Milanote arranges notes and visual references in a purposeful creative board.

- Source: [Product marketing screenshot](https://milanote.com/product/note-taking); [original asset](https://images.milanote.com/milanote/7070e0ef-38cf-41d7-a6cf-f84cf3bf3295_Visual-notetaking-app.png?auto=compress,format).
- Credit: Milanote. Date: Current product page; undated asset; retrieved 2026-12-02.
- Local size: 1600 × 1293. Processing: Full composition preserved; resized to maximum 1600px and WebP encoded.

**[milanote-mixed-content.webp](images/references/milanote-mixed-content.webp)** — Mixed Milanote card types reveal content through their different interior structure.

- Source: [Product marketing composite](https://milanote.com/product/note-taking); [original asset](https://images.milanote.com/milanote/5d7b5ebb-ef29-47ca-9339-bdeed9ad8f85_image-cards-mixed%402x.png?auto=compress,format).
- Credit: Milanote. Date: Current product page; undated asset; retrieved 2026-12-02.
- Local size: 1470 × 1400. Processing: Full composition preserved; resized to maximum 1600px and WebP encoded.

## Original direction boards and explanatory figures

| Original study | Kind / purpose | Created | Dimensions |
| --- | --- | --- | --- |
| [A · Quiet Studio](images/concepts/a-quiet-studio.svg) | Pale surfaces, restrained material depth, and a clear functional hierarchy. | 2026-12-01 | 1600 × 1000 |
| [B · Editorial Workbench](images/concepts/b-editorial-workbench.svg) | An expressive editorial voice paired with a quiet, readable workspace. | 2026-12-01 | 1600 × 1000 |
| [C · Precision Instrument](images/concepts/c-precision-instrument.svg) | Technical clarity, compact hierarchy, and deliberate alignment. | 2026-12-01 | 1600 × 1000 |
| [D · Playful Modular](images/concepts/d-playful-modular.svg) | Friendly modular forms and purposeful color make the card model approachable. | 2026-12-01 | 1600 × 1000 |
| [E · Natural Focus](images/concepts/e-natural-focus.svg) | Gentle organic color and tactile restraint create a calmer sense of place. | 2026-12-01 | 1600 × 1000 |
| [F · Luminous Field](images/concepts/f-luminous-field.svg) | Light, translucency, and layered depth emphasize a surface above the desktop. | 2026-12-01 | 1600 × 1000 |
| [Quick use and sustained work](images/interaction/quick-use-and-work.svg) | A header-only Snippet transfer and sustained editor/Terminal work have different completion behavior. | 2026-12-02 | 1600 × 1060 |
| [Card behavior families](images/interaction/card-behavior-families.svg) | Current Snippet and three explicitly proposed future families share identity but have distinct actions and lifecycles. | 2026-12-02 | 1600 × 1120 |
| [Hierarchy and spacing: competing emphasis versus clear relationships](images/analysis/foundation-hierarchy-and-spacing.svg) | Original editable teaching illustration. Proposed relationships, not a current-product screenshot or approved design. | 2026-12-02 | 1600 × 1000 |
| [Typography and density across quick use, retrieval and marketing](images/analysis/foundation-type-and-density.svg) | Original editable teaching illustration. Proposed relationships, not a current-product screenshot or approved design. | 2026-12-02 | 1600 × 1000 |
| [Independent encodings for interaction, operation, persistence and scope](images/analysis/foundation-state-semantics.svg) | Original editable teaching illustration. Proposed relationships, not a current-product screenshot or approved design. | 2026-12-02 | 1600 × 1000 |
| [Stable content and designed material alternatives](images/analysis/foundation-material-stack.svg) | Original editable teaching illustration. Proposed relationships, not a current-product screenshot or approved design. | 2026-12-02 | 1600 × 1000 |
| [Sources of Summon brand identity](images/concepts/marketing-brand-grammar.svg) | Sources of Summon brand identity. Rendered with sharp and visually inspected. Editable vector teaching diagram; not a screenshot or approved interface. | 2026-12-02 | 1500 × 860 |
| [Responsive marketing story for Summon](images/concepts/marketing-responsive-story.svg) | Responsive marketing story for Summon. Rendered with sharp and visually inspected. Editable vector teaching diagram; not a screenshot or approved interface. | 2026-12-02 | 1500 × 1210 |

Original SVGs use font fallbacks and retain editable text. They are illustrative research, not current product screenshots, final tokens, approved brand assets, or tested application interfaces. [Direction overview](images/concepts/directions-overview.png) combines the six direction boards.

## Repository evidence

Product work was surveyed from the [branch base](https://github.com/Macrofold/Summon/tree/5c63b0045187babed49bdde2ddf02878e9a52390) through [main at 888e3605d42ab5f077a5879e9cca44bc26794c09](https://github.com/Macrofold/Summon/tree/888e3605d42ab5f077a5879e9cca44bc26794c09). Current branches, pull requests and the latest main delta were inspected. The source paths and current/proposed distinction are explained in [Repository and product context](00-repository-and-product-context.md).

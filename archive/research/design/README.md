# Summon design research

Research date: **1 December 2026**. Repository baseline: [`Macrofold/Summon` at `5c63b0045187babed49bdde2ddf02878e9a52390`](https://github.com/Macrofold/Summon/tree/5c63b0045187babed49bdde2ddf02878e9a52390). Research branch: `design/visual-language-research`.

## Purpose

Build a useful design foundation for Summon's desktop app, future marketing site, and existing account surfaces. The research studies the interaction choices and visual systems behind strong software, then develops several coherent directions for Summon. It does not select a final brand, replace the existing theme system, or authorize a product implementation.

The central question is: **How should a workspace that appears for a moment, preserves spatial memory, and can grow into a composable workbench look and behave?**

## Scope and reading approach

The corpus covers 24 companies in three complementary groups: platform/design-system leaders; carefully crafted productivity tools; and companies with strong product/marketing identities. Inclusion is based on published design systems, explicit design practice, and relevant product work. This is a curated research set, not an objective ranking of the world's best designers.

Each company study separates observed product behavior, official design guidance, visual analysis, and proposed applications to Summon. Modern references receive priority; an older reference is dated and retained only when its lesson is still useful. An article's crawl date is not its publication date, and an undated live page is not evidence of a 2026 redesign.

## Start here

- **Browse the visuals:** [Visual atlas](visual-atlas.html) — 48 attributed reference images and six original app/marketing direction boards, with company/group filters and full-size viewing. Open the HTML with its neighboring `images/` folder to browse locally.
- **Understand the recommendations:** [Design principles](02-design-principles.md), then [Six visual directions](04-design-directions.md).
- **Move toward a design system and site:** [Design-system blueprint](05-design-system-blueprint.md), [Marketing-site strategy](06-marketing-site-strategy.md), and [Validation/adoption](07-validation-and-adoption.md).

## Complete reading map

| Document | What it answers |
| --- | --- |
| [00 · Repository and product context](00-repository-and-product-context.md) | What exists, what is proposed, which branches/workstreams were visible, and which constraints matter. |
| [01 · Method and cross-company findings](01-research-method-and-findings.md) | Why these 24 companies, how the evidence was assessed, and the strongest common lessons. |
| [Platform and system design](company-studies/01-platform-and-system-design.md) | Apple, Google, Microsoft, Adobe, IBM, Atlassian, Slack and Canva. |
| [Productivity and desktop craft](company-studies/02-productivity-and-desktop-craft.md) | Linear, Notion, Raycast, Things, Craft, Bear, Todoist and Spark. |
| [Brand and marketing craft](company-studies/03-brand-and-marketing-craft.md) | OpenAI, Anthropic, Squarespace, Figma, Framer, Webflow, Vercel and Dropbox. |
| [02 · Design principles](02-design-principles.md) | Twelve practical principles, examples, review questions and a compact state vocabulary. |
| [03 · Modern visual language and effects](03-modern-visual-language-and-effects.md) | Glass, typography, materials, gradients, motion, density and how to use each deliberately. |
| [04 · Six visual directions](04-design-directions.md) | Comparable visual concepts, strengths, risks, audiences and fit with existing themes. |
| [05 · Design-system blueprint](05-design-system-blueprint.md) | Semantic roles, component anatomy, typography, spacing and ownership mapped to the repository. |
| [06 · Marketing-site strategy](06-marketing-site-strategy.md) | Positioning, page structure, demonstrations, audience hypotheses and truthful launch messaging. |
| [07 · Validation and adoption](07-validation-and-adoption.md) | How to compare concepts, evaluate real workflows, and adopt only what earns its place. |
| [08 · Source register](08-source-register.md) | 97 source URLs, publication/retrieval distinctions, visual credits and exact provenance. |
| [Image guide](images/README.md) / [Machine-readable source register](sources.json) | Reference versus original-concept identification, source links, dimensions and integrity hashes. |

## Recommended starting point

**Quiet Studio** is the recommended structural baseline: readable content, light material depth, clear type, and a product-led website. **Editorial Workbench** is the strongest alternative for a warmer, more distinctive personality. **Precision Instrument** is especially worth comparing if the first audience is mostly developers. These are design judgments for discussion, not an approved brand selection. The other directions deliberately explore broader expression.

The most valuable shared principle is to make Summon's temporary presence feel effortless while its user-owned workspace remains dependable. The app and marketing site should share character while using different density and levels of expression.

## Evidence boundaries

- The repository was inspected at the pinned baseline. GitHub exposed one branch (`main`) and no open or closed pull requests when the inventory was taken. Local-only or unpushed work is outside that evidence.
- Existing specifications and focused trackers distinguish implementation, accepted targets, and open live verification. Research recommendations are proposals until adopted into their canonical owner.
- Product screenshots and official brand assets are attributed reference material, not assets for shipping in Summon's app or advertising. Original concept studies are labeled separately.
- No claim about a design's usability is proven by its appearance, popularity, or a company's marketing copy. Where evidence is qualitative or a hypothesis, it is identified that way.

## Repository context

Start with [Repository and product context](00-repository-and-product-context.md). Existing behavior remains owned by [feature specifications](../../../docs/features/README.md); the longer-term ambition remains in [PRODUCT_IDEAS.md](../../../PRODUCT_IDEAS.md).

This archive is the requested home for the research. The maintained research index points here so there is one research corpus rather than a duplicate under `docs/research/`.

## Maintained next decision

The requested research is complete. The choice of final visual direction and subsequent design/implementation are tracked as [`THM05`](../../../docs/maintainers/appearance-and-themes.md#thm05--design-language-and-marketing-research) / [`OQ-VIS-01`](../../../docs/maintainers/needs-design.md#visual-language-and-marketing-direction-oq-vis-01). This archive does not close the existing app-release, cloud-provisioning or physical-hardware verification gates.

## Verification scope

The corpus received evidence review, relative-link/anchor and citation checks, image provenance/hash/dimension checks, and visual inspection of the 48 references and six rendered SVG concepts. The atlas JavaScript passes syntax checking and its local assets/links resolve. Browser rendering and interaction were not exercised in this environment. No native application, production website, performance or accessibility-conformance result is claimed by this research.

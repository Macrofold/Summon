# Image collection

This folder separates **48 third-party visual references** from **six original Summon direction studies**. Research date: **1 December 2026**.

## Browse and trace

- Open [the visual atlas](../visual-atlas.html) locally for image search, group/company filters, and keyboard-accessible zoom. Its imagery, styles, and script are local; external source links still require a network connection.
- Read [the source register](../08-source-register.md) for source pages, original image URLs, dates, credits, and processing notes.
- Use [sources.json](../sources.json) for structured provenance, exact download URLs, dimensions, file sizes, SHA-256 hashes, and company-study mappings.

## `references/`

Two distinct images per company across 24 companies: official product screenshots, promotional compositions, design-system illustrations, typography specimens, and a small number of explicitly dated historical case-study images. No generated imitation is presented as a real product screenshot. Every image has a descriptive caption and source credit in its company study and the atlas.

The 48 local files total **4,390,880 bytes** (about 4.39 MB). Researchers downloaded official assets, sometimes with a source CDN resize/format query, and in some groups resized or re-encoded copies for efficient review. Changes are recorded per image; no unrecorded crop is intended. The original asset URL preserves a route back to the source composition. See individual processing notes rather than assuming every file went through the same transformation.

Publication dates belong to the source page or asset where known. Retrieval date only establishes when the researcher inspected it. Current undated guidance, a 2025 design launch, and a 2023 historical case study are deliberately distinguished.

**Rights:** copyright belongs to the respective source owners. These files support attributed internal design research. Attribution is not a license to ship a reference image, copy a company’s trade dress, distribute its proprietary typeface, or reuse its branded composition in Summon advertising. Choose properly licensed production assets separately.

## `concepts/`

Six original 1600 × 1000 SVG studies pair an app composition with a marketing hero: A Quiet Studio, B Editorial Workbench, C Precision Instrument, D Playful Modular, E Natural Focus, and F Luminous Field. They share comparable content so the visual differences can be assessed. The artwork is AI-assisted research, clearly labeled as a proposal; it is not a current Summon screenshot, an approved brand, or a tested UI. `directions-overview.png` is a raster contact sheet of the same six boards, recorded separately in the manifest rather than counted as another direction.

The boards use system/font-family fallbacks and do not bundle third-party font software. Rendering may vary by installed fonts. They illustrate direction, not final typography licensing, token values, platform behavior, responsive implementation, or accessibility conformance. Their rationale lives in [Design directions](../04-design-directions.md).

## Quality and integrity

Researchers inspected the reference imagery before captioning. The atlas build recomputed dimensions and SHA-256 hashes from the local files. Exact per-image metadata lives in `sources.json`; this README does not duplicate the full register. Existing Summon release screenshots stay in `AppStore/Screenshots/` at the repository root and are not counted among the 48 external references.

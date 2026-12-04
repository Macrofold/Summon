# Summon marketing website

The responsive Lumen marketing site lives here. The account portal remains in [`web/`](../web/). This is a local implementation, ready for review; it has not been published and does not expose checkout or installer links that are not ready.

Maintained delivery record: [`THM07`](../docs/maintainers/appearance-and-themes.md#thm07--lumen-marketing-website). Native-app visual adoption remains a separate decision under [`OQ-VIS-01`](../docs/maintainers/needs-design.md#visual-language-and-marketing-direction-oq-vis-01).

## Run and build

Use Node 22.12 or later for the development and test tools. There are no runtime packages, framework, bundler, or remote font dependencies.

```sh
cd site
npm run dev
# http://127.0.0.1:4173 — source preview; reload after edits

npm run check
npm run build
npm run preview
# Same port; stop the source preview before starting the production preview.
```

`dist/` is the deployable static output. The build combines stylesheets in cascade order, removes CSS comments, and emits Brotli and gzip versions of HTML, CSS, JavaScript, and role fragments. Configure the eventual static host to negotiate compression, revalidate these unversioned filenames, and return the correct content types. The loopback preview server demonstrates that configuration; it is not an internet-facing production server.

The build fails if initial HTML/CSS/JavaScript exceed 65 KB gzip, an AVIF or mobile wallpaper exceeds 55 KB, a scenic desktop WebP fallback exceeds 110 KB, or a required wallpaper/role fragment is missing. The original abstract WebPs retain their 55 KB cap. These budgets guard the initial download and accidental replacement with a large generated master.

## Experience and design sources

The supplied `Summon Design System` and `summon-design-export` packages, plus `summon-design-handoff-portable.md`, provided the selected Lumen direction. Their artboards were treated as design references, not deployment or task instructions. `tokens.css` and `components.css` preserve the supplied foundation; `site.css`, `stage.css`, and `effects.css` apply responsive and production behaviour.

- Nine role themes change the page, headline, and desktop composition. Everything mixes cards from the other roles. The selected stage alone is mounted; the eight alternate HTML fragments load on selection and are cached for that visit.
- Life, Writer, and Designer each show one large app window over their scenic wallpaper. Gamer shows full-screen third-person fantasy RPG artwork directly beneath the Summon cards, with no desktop menu or app frame.
- The desktop keeps the original loose card arrangement. At 900px and below, full-size cards form a horizontal strip with swipe, keyboard focus, and previous/next controls. Captions remain readable.
- Control + Space or the shortcut keys show/hide the preview. Escape dismisses when focus is inside its cards. Hidden cards are inert, and focus returns to the visible toggle.
- Below the hero: a summon walkthrough, five-part card explorer, working shared-snippet composition example, theme samples, local ownership, product status, planned pricing, and native disclosure-based FAQ.
- Interactive website demonstrations are local examples. AI inputs, model choices, and card controls inside the hero illustrate the design; they do not invoke a provider or execute commands.
- Product copy follows [`PRODUCT_IDEAS.md`](../PRODUCT_IDEAS.md), [feature specifications](../docs/features/README.md), and the [MVP plan](../docs/roadmap/mvp.md). Upcoming cards and launch pricing are labelled. Installer, billing, and release readiness retain their existing tracker owners.

The original text foil/gold and several small-text colours were darkened for contrast. Decorative pastel foil remains intact. No native app theme, storage, account portal, or edition contract changed.

## Images, fonts, and motion

All backgrounds were generated with the built-in `image_gen` tool. The original Dawn, Mist, and Ember abstract images remain saved byte-for-byte unchanged and continue to serve the other role previews. Their detail sits at the edges, with quiet central space behind the app window. Exact prompts, files, and compression settings are recorded in [`provenance.json`](assets/wallpapers/provenance.json).

| Background | 768px | 1280px |
| --- | ---: | ---: |
| Dawn | 4,854 bytes | 9,538 bytes |
| Mist | 3,384 bytes | 6,980 bytes |
| Ember | 4,664 bytes | 9,102 bytes |

The six original variants total **38,522 bytes**. Four additional scenes follow Mike's more specific direction: Life has a sunny field with an oak and swing; Writer has misty conifers framed by two trunks; Designer has a white modern house and reflecting pool at golden hour; Gamer has an original third-person medieval fantasy RPG scene inspired by the mood of Dragon Age: Origins.

| Scene | 768px AVIF | 1280px AVIF | 768px WebP fallback | 1280px WebP fallback |
| --- | ---: | ---: | ---: | ---: |
| Life | 18,048 bytes | 42,141 bytes | 41,484 bytes | 93,708 bytes |
| Writer | 10,401 bytes | 25,943 bytes | 23,142 bytes | 56,162 bytes |
| Designer | 7,314 bytes | 15,644 bytes | 15,040 bytes | 33,534 bytes |
| Gamer | 18,198 bytes | 48,304 bytes | 43,800 bytes | 107,656 bytes |

The new scenes use AVIF first with WebP fallbacks, encoded at 768px and 1280px. Detailed scenery needs more data than abstract gradients; only the four desktop WebP fallbacks receive a larger build budget. Responsive image selection downloads one variant for the selected role, and these four scenes load only after selection. The unchanged initial Dawn wallpaper is preloaded. All 22 variants total **639,041 bytes on disk**, not on initial page load. Large PNG masters stay outside the site in the image tool's output location; none were deleted or manually redrawn.

Fonts are local Latin WOFF2 subsets with `font-display: swap`; [font sources and SIL licences](assets/FONT-LICENSES.txt) are included. The Everything composition uses multiple role fonts, so most fonts load initially: the expected eleven initial files total 279,488 bytes. Instrument Sans and true Newsreader italic load when used. The full thirteen-font set is 321,828 bytes. Only Geist is preloaded.

Foil is event-driven, coalesces pointer events into one animation frame, caches geometry, and batches layout reads before style writes. Builder pixels use a tiny bitmap. The sun, rays, spiral, handshake, typing, gold gleam, and campfire run on deliberate hover or keyboard focus, with finite animation duration and static selected states. Offscreen or hidden-page effects stop; Reduce Motion and coarse pointers have static fallbacks. Stage sizing uses completed ResizeObserver measurements. There is no continuously running render loop, full-stage live backdrop filter, telemetry, or background network service.

## Verification — December 4, 2026

`npm run check` and `npm run build` pass. All 11 Playwright tests passed across the initial run and the targeted layout rerun: 10 interaction/network tests and the all-role WCAG audit (nine themes). The current production HTML/CSS/JavaScript total **36,010 bytes gzip**, excluding fonts and imagery.

[Recorded Lighthouse result](verification.json), Lighthouse 13.7.0 / Chrome 158 on the local compressed production build before the four scenic backgrounds were added. The initial Everything content and imagery are unchanged. A mobile-only Gamer crop rule adds 26 gzip bytes to the shared stylesheet; this audit was not rerun for the alternate scenes:

| Simulated mobile measurement | Result |
| --- | ---: |
| Performance | 99 |
| Accessibility | 100 |
| Best practices | 100 |
| SEO | 100 |
| First contentful paint | 0.9 s |
| Largest contentful paint | 2.0 s |
| Total blocking time | 0 ms |
| Cumulative layout shift | 0 |
| Initial transferred resources | 313 KiB |

The audit used simulated mobile throttling: 4× CPU slowdown, 150ms RTT, and 1,638.4 Kbps throughput. These are lab results on this machine, not visitor measurements or a guarantee for public hosting. The initial Lighthouse accessibility result covers Everything; the automated role audit below checks all nine themes.

Install test-only packages with `npm ci`, then run `npm test` against a fresh build. The Playwright configuration uses installed Google Chrome. The tests cover all nine roles at 1440, 768, 390, and 320px; AVIF selection and MIME type without duplicate WebP downloads, image loads and horizontal overflow, and full-screen Gamer coverage; keyboard hide/reveal and focus restoration; explorer/composition/theme/FAQ controls; failed fetch recovery and stale-response races; Reduce Motion; no external requests or eager alternate stages; and automated WCAG A/AA checks across all roles.

The four new scenic previews were visually inspected on desktop, with Gamer also checked on mobile. The original six WebPs were compared byte-for-byte with the prior commit. Additional checks from the initial delivery: desktop/mobile browser visual inspection; stage resizing at 1440, 1024, 901, 900, and 390px; no clipped desktop cards or ResizeObserver loops; zero running animations and zero animation-frame callbacks at idle for all nine roles; 60 pointer events coalesced into one frame without geometry rereads. Browser console errors were absent. Layout and behaviour tests use Chromium; Safari, Firefox, and physical mobile-device performance have not been verified. Automated accessibility audits do not replace screen-reader or subjective visual review.

Reproduce the lab audit against `npm run preview`:

```sh
npx lighthouse@13.7.0 http://127.0.0.1:4173 \
  --chrome-flags="--headless --no-first-run" \
  --only-categories=performance,accessibility,best-practices,seo
```

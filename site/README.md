# Summon marketing website

The responsive Lumen marketing site lives here. The account portal remains in [`web/`](../web/). This is a local implementation, ready for review; it has not been published and does not expose checkout or installer links that are not ready.

Maintained delivery record: [`THM08`](../docs/maintainers/appearance-and-themes.md#thm08--lumen-marketing-website). Native macOS/Windows and `web/` account portal Lumen adoption is tracked separately under [`THM07`](../docs/maintainers/appearance-and-themes.md#thm07--lumen-design-system-overhaul-cursor-follow-sheen--8-curated-role-starter-boards) and [`OQ-VIS-01`](../docs/maintainers/needs-design.md#visual-language-and-marketing-direction-oq-vis-01).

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

# Only after editing decorative desktop sources or their artwork:
npm run render:backgrounds
npm run build
```

`dist/` is the deployable static output. The build combines stylesheets in cascade order, removes CSS comments, and emits Brotli and gzip versions of HTML, CSS, JavaScript, and role fragments. Configure the eventual static host to negotiate compression, revalidate these unversioned filenames, and return the correct content types. The loopback preview server demonstrates that configuration; it is not an internet-facing production server.

The build fails if initial HTML/CSS/JavaScript exceed 65 KB gzip, a regular composed background exceeds 15 KB, Gamer exceeds 30 KB, or a required background/role fragment is missing. Generated assets are checked in, so ordinary builds do not launch Chrome or re-encode images. Sharp and Playwright are development tools only. Original wallpapers remain in the repository and are excluded from `dist/`.

## Experience and design sources

The supplied `Summon Design System` and `summon-design-export` packages, plus `summon-design-handoff-portable.md`, provided the selected Lumen direction. Their artboards were treated as design references, not deployment or task instructions. `tokens.css` and `components.css` preserve the supplied foundation; `site.css`, `stage.css`, and `effects.css` apply responsive and production behaviour.

- Nine role themes change the page, headline, and desktop composition. Everything mixes cards from the other roles. The selected stage alone is mounted. Hover, keyboard focus, or touch press prepares that role’s fragment and decoded background in parallel; a direct selection starts the same preparation. Nothing preloads all roles at idle. Fragments and one decoded background per visited role are retained for that visit.
- Life, Writer, and Designer each show one large app window over their scenic wallpaper. Gamer shows full-screen third-person fantasy RPG artwork beneath the Summon cards, with no desktop menu or app frame. All decorative desktops are now pre-rendered, lightly blurred images; the cards, captions, and controls remain sharp, live HTML. The backdrop stays softly blurred when the cards are hidden.
- The desktop keeps the original loose card arrangement. At 900px and below, full-size cards form a horizontal strip with swipe, keyboard focus, and previous/next controls. Captions remain readable.
- Control + Space or the shortcut keys show/hide the preview. Escape dismisses when focus is inside its cards. Hidden cards are inert, and focus returns to the visible toggle.
- Below the hero: a summon walkthrough, five-part card explorer, working shared-snippet composition example, theme samples, local ownership, pricing, and native disclosure-based FAQ.
- Interactive website demonstrations are local examples. AI inputs, model choices, and card controls inside the hero illustrate the design; they do not invoke a provider or execute commands.
- Product copy follows [`PRODUCT_IDEAS.md`](../PRODUCT_IDEAS.md), [feature specifications](../docs/features/README.md), and the [MVP plan](../docs/roadmap/mvp.md). At Mike’s direction on December 6, the marketing page omits development-status labels, Later badges, the built-versus-planned section, and release-readiness disclaimers. This presentation decision does not change implementation status in the specifications or trackers. Installer, billing, and release readiness retain their existing tracker owners; the closing link still opens the project on GitHub.

The original text foil/gold and several small-text colours were darkened for contrast. Decorative pastel foil remains intact. No native app theme, storage, account portal, or edition contract changed.

## Images, fonts, and motion

The wallpaper art was generated with the built-in `image_gen` tool. Dawn, Mist, and Ember remain saved unchanged, along with all four scenic originals: Life’s sunny oak and swing, Writer’s misty conifers framed by two trunks, Designer’s modern house and reflecting pool at golden hour, and Gamer’s original third-person RPG scene inspired by the mood of Dragon Age: Origins. Exact generation prompts and the preserved 22 AVIF/WebP source variants (639,041 bytes) remain in [`wallpapers/provenance.json`](assets/wallpapers/provenance.json). Generated PNG masters are also preserved outside the site in the image tool’s output location.

The website serves **one composed WebP per selected role**, replacing wallpaper decoding plus decorative window DOM. [`backgrounds/`](backgrounds/) preserves editable HTML for all nine desktops. [`render-backgrounds.mjs`](scripts/render-backgrounds.mjs) renders only the wallpaper and app window with local fonts in headless Chrome, then downsamples and lightly blurs them with Sharp. It excludes every Summon card. This deterministic optimization does not regenerate or redraw the AI art. The [asset manifest](assets/backgrounds/manifest.json) records source hashes, dimensions, blur, compression, and byte counts.

| Scene | Desktop | Tablet | Phone |
| --- | ---: | ---: | ---: |
| Everything | 4,374 bytes | 2,862 bytes | 1,878 bytes |
| Life | 8,592 bytes | 7,268 bytes | 4,962 bytes |
| Builder | 6,650 bytes | 4,996 bytes | 3,292 bytes |
| Marketer | 8,790 bytes | 5,458 bytes | 4,416 bytes |
| Designer | 6,814 bytes | 4,870 bytes | 2,424 bytes |
| Seller | 4,638 bytes | 3,542 bytes | 2,932 bytes |
| Writer | 7,812 bytes | 5,766 bytes | 3,218 bytes |
| Leader | 5,070 bytes | 3,720 bytes | 3,068 bytes |
| Gamer | 28,266 bytes | Same image | Same image |

The 25 production variants total **145,678 bytes on disk**. Only one is downloaded for the initial page. Desktop assets are 960×620; tablet assets are 640×433; phone assets are 390×520. Separate layouts preserve the window’s margins at narrow widths; media queries choose phone through 600px, tablet through 900px, then desktop. Gamer keeps one full-frame image, cropping toward the character on narrow screens. WebP removes the need for format fallbacks and keeps decoded pixel counts small. Blur is baked at approximately 2–3 source pixels, with no runtime filter or animated blur.

Initial Everything has matching media-specific preloads. Later selections fetch their HTML and image concurrently and decode before mounting, so a slow or failed image leaves the previous cards visible with a retry control. Request identifiers prevent late responses from replacing the newest selection. First-load card choreography remains; subsequent role changes use a simultaneous 120ms entrance. The page changes text color immediately, avoiding a 400ms inherited-color transition across the document.

Fonts are local Latin WOFF2 subsets with `font-display: swap`; [font sources and SIL licences](assets/FONT-LICENSES.txt) are included. The Everything composition uses multiple role fonts, so most fonts load initially: the expected eleven initial files total 279,488 bytes. Instrument Sans and true Newsreader italic load when used. The full thirteen-font set is 321,828 bytes. Only Geist is preloaded.

Everything’s selected button retains full-color foil when the pointer moves away; its gradient center stays within the button’s inner 25–75% to keep the spectrum visible. Reduced Motion and touch retain a static colored selection. Foil targets register once; role changes invalidate their cached geometry without scanning the document. Foil is event-driven, coalesces pointer events into one animation frame, caches geometry, and batches layout reads before style writes. Builder pixels use a tiny bitmap. The sun, rays, spiral, handshake, typing, gold gleam, and campfire run on deliberate hover or keyboard focus, with finite animation duration and static selected states. Offscreen or hidden-page effects stop; Reduce Motion and coarse pointers have static fallbacks. Stage sizing uses completed ResizeObserver measurements. There is no continuously running render loop, full-stage live backdrop filter, telemetry, or background network service.

## Presentation update — December 6, 2026

Removed development-status copy and all nine Later badges, replaced explorer statuses with card categories, and removed the built-versus-planned section with its unused styles and links. Everything’s selected foil remains colorful below and away from the pointer; browser inspection confirmed its saturation stays at 1 or above and its gradient center remains within 25–75%. Desktop (1440px) and phone (390px) layouts were visually checked, with no browser console errors.

`npm run check` and `npm run build` pass. All **17 existing Playwright tests passed** with Playwright’s isolated Chrome Headless Shell 159.0.8154.6, including all-role accessibility, four responsive widths, and Reduce Motion. Installed Chrome 158 stalled before running assertions; that attempt was stopped, and a temporary config cleared its Chrome channel for the successful run. The maintained test configuration is unchanged. The current initial HTML/CSS/JavaScript payload is **35,612 bytes gzip**. Background assets are unchanged. The December 4 page-load and theme-switch measurements below are historical; this copy/CSS update was not re-benchmarked.

## Verification — December 4, 2026

`npm run check` and `npm run build` pass. All 17 Playwright tests pass, including the all-role WCAG audit (nine themes). The December 4 production HTML/CSS/JavaScript totaled **36,467 bytes gzip**, excluding fonts and imagery.

[December 4 Lighthouse result](verification.json), Lighthouse 13.7.0 / Chrome 158 on the optimized local production build before the December 6 copy and button-color changes:

| Simulated mobile measurement | Result |
| --- | ---: |
| Performance | 99 |
| Accessibility | 100 |
| Best practices | 92 |
| SEO | 100 |
| First contentful paint | 1.1 s |
| Largest contentful paint | 1.1 s |
| Total blocking time | 120 ms |
| Cumulative layout shift | 0 |
| Initial transferred resources | 311 KiB |

The Best Practices score flags the deliberately low-resolution decorative image and its responsive stretching (390×520 source displayed at 374×520 in this audit). The softened background keeps its complete window frame; sharp cards and controls remain live HTML. Visual checks at phone, tablet, and desktop sizes confirmed this tradeoff.

The audit used simulated mobile throttling: 4× CPU slowdown, 150ms RTT, and 1,638.4 Kbps throughput. These are lab results on this machine, not visitor measurements or a guarantee for public hosting. The initial Lighthouse accessibility result covers Everything; the automated role audit below checks all nine themes.

Install test-only packages with `npm ci`, then run `npm test` against a fresh build. The Playwright configuration uses installed Google Chrome. The tests cover all nine roles at 1440, 768, 390, and 320px; correct composed-image selection and MIME type without duplicate or original-wallpaper downloads; image loads, horizontal overflow, and full-screen Gamer coverage; hover/focus preparation without selection; image failure recovery, delayed-decode races, viewport changes during decoding, and short unstaggered switching; keyboard hide/reveal and focus restoration; explorer/composition/theme/FAQ controls; failed fetch recovery and stale-response races; Reduce Motion; no external requests or eager alternate stages; and automated WCAG A/AA checks across all roles.

The composed backgrounds and live cards were visually checked in the browser at 1440, 768, 600, and 390px, including hide/show and return to Everything; there were no browser console errors. All original wallpaper variants remain byte-for-byte unchanged. Theme-switch timings and their measurement limits are recorded separately below. Additional checks from the initial delivery: desktop/mobile browser visual inspection; stage resizing at 1440, 1024, 901, 900, and 390px; no clipped desktop cards or ResizeObserver loops; zero running animations and zero animation-frame callbacks at idle for all nine roles; 60 pointer events coalesced into one frame without geometry rereads. Browser console errors were absent. Layout and behaviour tests use Chromium; Safari, Firefox, and physical mobile-device performance have not been verified. Automated accessibility audits do not replace screen-reader or subjective visual review.

Reproduce the lab audit against `npm run preview`:

```sh
CHROME_PATH="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  npx lighthouse@13.7.0 http://127.0.0.1:4173 \
  --chrome-flags="--headless --no-first-run" \
  --only-categories=performance,accessibility,best-practices,seo
```

## Theme-switch timing — December 4, 2026

[Recorded before/after evidence](theme-switch-verification.json) compares the prior implementation (`31f5fd3`) with the optimized production build. These are medians across nine repeat role switches, measured from the click to card animation completion plus two animation frames. They describe settling time, not a delay before the first response.

| Chrome lab case | Before | After |
| --- | ---: | ---: |
| 1440px, normal CPU | 438 ms | 173 ms |
| 390px, normal CPU | 428 ms | 172 ms |
| 1440px, 4× CPU slowdown | 538 ms | 222 ms |
| 390px, 4× CPU slowdown | 527 ms | 214 ms |
| 390px, 4× CPU + 150ms request latency | 515 ms | 214 ms |

Repeat style-recalculation work fell **73–83%** across these cases. Disabling just the former BODY color transition in a separate baseline experiment reduced style time by about two-thirds; the remaining optimizations were measured together, so their individual contributions were not isolated. A regular desktop background now has at most 595,200 decoded pixels, versus roughly 1,026,560 for the former 1280px wallpapers. Builder's selected stage drops from 311 DOM descendants to 180; Leader drops from 315 to 209. All live card markup remains unchanged.

Paired tests use the same Chrome and Playwright driver and include 40ms of pointer hover before each click. That lets intent preparation start earlier; it moves transfer/decoding work before selection rather than eliminating it. The 390px paired runs are narrow desktop viewports, not touch phones. Each role was sampled once per phase, and machine load affects results; the evidence file includes ranges and a slow first-baseline outlier.

A separate current-only touch simulation at 390px, 4× CPU and 150ms request latency used taps without pre-hover. Median first selections of new roles reached an estimated image presentation opportunity in **197ms** and settled cards in **333ms**; repeat medians were **53ms** and **187ms**. There is no paired touch baseline or measured touch speedup. Image presentation uses decode plus two animation frames, not a direct pixel timestamp. All measurements are local lab observations, not visitor or physical-device guarantees.

To reproduce with the project's installed Playwright and Chrome (the original paired evidence used Playwright 1.62.1; the maintained tool uses the project version):

```sh
npm run preview
npm run benchmark:themes -- /tmp/summon-theme-results.json
```

Run the benchmark alone, with no other browser audits or asset rendering in progress. `THEME_BENCH_CASES` accepts comma-separated case names from the script, including `touch-mobile-cpu4-rtt150` for the separate touch case. The result records the built-file fingerprint and checks it stays unchanged during the run.

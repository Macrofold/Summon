# Feature Spec: Summon Lumen Design System (Canonical Default)

- **Applies To:** macOS (`Summon/`), Windows (`windows/`), Marketing Website (`site/` → `getsummon.app`), Account Portal (`web/` → `account.getsummon.app`), and Universal Login (`web/auth0-universal-login/template.html` → `auth.getsummon.app`)
- **Status:** Canonical Default Design System
- **Last Updated:** `2026-12-07`
- **Related Specs:** [Themes & Theme Studio](./themes-and-theme-studio.md) · [Accessibility & Performance](../platform/accessibility-and-performance.md) · [UI/UX Rules](../../../.agents/rules/ui-ux.md)

---

## 1. Purpose & Authority

**Lumen** is Summon's canonical default visual design system across every product surface — desktop apps, marketing site, account management portal, authentication screens, and standalone legal/download pages.

All new UI features, modals, pickers, settings panes, web pages, and email/auth templates **MUST follow Lumen by default** unless the user explicitly switches their workspace profile to one of Summon's other 26 built-in themes or a custom `My Themes` preset. Inside the desktop apps, components consume semantic theme tokens so Lumen renders by default while automatically adapting to all 27 themes (9 Lumen family + 18 Classic).

---

## 2. Core Visual Principles

1. **Crisp Neutral Surfaces & Hairline Structure:** Clean white (`#FFFFFF`) card and page surfaces paired with quiet cool-tinted wells (`#F5F6F8`) in Light mode, and deep graphite surfaces (`#111318` / `#1C1F26`) in Dark mode, separated by crisp `1 px` hairlines (`#E1E3E8` / `#2C303A`) rather than heavy borders or busy gradients.
2. **Monochrome Ink Focal Action + Indigo Utility Accent:** Primary CTA buttons use high-contrast monochrome ink (`#0E0F12` with `#FFFFFF` label in Light mode; `#F4F5F7` with `#111318` label in Dark mode). One focal primary button per view. Interactive icons, variable chips, focus rings, checkboxes, and status highlights use Lumen Indigo (`#4B55C8` Light / `#8C93F0` Dark).
3. **Restrained Iridescent Foil Signature:** Summon's 6-stop pastel holographic foil (`#BFE6EE`, `#C3C7F0`, `#F2C9E6`, `#F5E0B4`, `#C4ECDA`, `#BCD0F4`) is reserved exclusively for tactile keycap rims (`⌃` / `␣`), the official foil-key brand mark, and display headline accents on the marketing site — **never** as a full-page background wash or body-text tint.
4. **Honest Typography Without Faux-Bold:** Three self-hosted SIL OFL 1.1 families with exact authored weight ranges (`Geist`, `Geist Mono`, `Space Grotesk`) prevent browser faux-bold rendering and eliminate external font CDN calls.
5. **Spatial Calm & Instant Responsiveness:** Zero decorative noise, zero sluggish fades (`0 ms` instant tooltips and overlay reveal), clear elevation hierarchy, and strict WCAG 2.1 AA contrast (`≥ 4.5:1`) in both Light and Dark modes.

---

## 3. Canonical Token Specification

### 3.1 Color Tokens (Light & Dark)

| Semantic Role | CSS Token (`web/src/design/tokens.css`) | Light Mode | Dark Mode | Usage |
| --- | --- | --- | --- | --- |
| **Page Ground** | `--lumen-page` | `#FFFFFF` (site) / `#F5F6F8` (portal canvas) | `#111318` | Base window / page backdrop |
| **Card / Panel Surface** | `--lumen-surface` | `#FFFFFF` | `#1C1F26` | Elevated cards, modals, headers, popovers |
| **Subtle Well / Tint** | `--lumen-well` | `#F5F6F8` | `#15181F` | Inputs, nested rows, snippet wells, badge fills, table headers |
| **Hairline Border** | `--lumen-border` | `#E1E3E8` | `#2C303A` | `1 px` card borders, dividers, control outlines |
| **Strong Border** | `--lumen-border-strong` | `#5B6070` | `#8B93A3` | Hover borders, active control boundaries |
| **Primary Ink** | `--lumen-ink` | `#0E0F12` | `#F4F5F7` | Headings, body copy, wordmark, active tabs |
| **Muted Ink** | `--lumen-muted` | `#5B6070` | `#A7ADBA` | Descriptions, metadata, secondary labels, nav links |
| **Primary Action Fill** | `--lumen-accent` | `#0E0F12` | `#F4F5F7` | Primary buttons, progress fill, active tab indicator |
| **On Primary Action** | `--lumen-on-accent` | `#FFFFFF` | `#111318` | Text and icons placed on `--lumen-accent` |
| **Primary Action Hover** | `--lumen-accent-hover` | `#242730` | `#E0E3EB` | Hover state for primary CTA buttons |
| **Utility / Icon Accent** | `--lumen-icon` | `#4B55C8` | `#8C93F0` | Type icons, `@Card` / `{{var}}` chips, checkmarks, links, focus accents |
| **Focus Ring** | `--lumen-focus-ring` | `rgba(75, 85, 200, 0.42)` | `rgba(140, 147, 240, 0.48)` | `:focus-visible` keyboard outline |
| **Success Text / Tint** | `--lumen-success` / `--lumen-success-bg` | `#047857` / `rgba(16, 185, 129, 0.10)` | `#34D399` / `rgba(52, 211, 153, 0.14)` | Active plan, Connected provider, Ready status |
| **Warning / Amber** | `--lumen-amber` / `--lumen-amber-bg` | `#B45309` / `rgba(217, 119, 6, 0.10)` | `#FBBF24` / `rgba(251, 191, 36, 0.14)` | Grace period, re-auth prompts, verification pending |
| **Danger Text / Fill** | `--lumen-danger` / `--lumen-danger-fill` | `#DC2626` / `#DC2626` | `#F87171` / `#B91C1C` | Destructive actions, errors, danger zone border |
| **Terminal Surface** | `--lumen-term-bg` / `--lumen-term-text` | `#0E1116` / `#B9C4CE` | `#0E1116` / `#B9C4CE` | Embedded terminal & code output wells (constant across modes) |
| **Backdrop Overlay Scrim** | Desktop `backdropScrimHex` | `#0E1118` (harmonized dark scrim) | `#080A0F` | Desktop overlay dim veil behind cards (never washed-out white in Light mode) |

#### Brand Foil Edge Spectrum (Keycaps & Brand Mark Only)
```css
--foil-1: #BFE6EE;
--foil-2: #C3C7F0;
--foil-3: #F2C9E6;
--foil-4: #F5E0B4;
--foil-5: #C4ECDA;
--foil-6: #BCD0F4;
```

### 3.2 Typography Scale

| Role | Font Family | Weight Range | Size / Line-Height / Tracking | Notes |
| --- | --- | --- | --- | --- |
| **Brand Wordmark** | `Space Grotesk` | `600` (exact) | `18–23 px / 1.0 / -0.03em` | Strictly reserved for lowercase `summon` beside the foil-key mark — never for headings. |
| **Page Title (`h1`)** | `Geist` | `600` | `22–24 px / 1.2 / -0.025em` | Portal & modal primary headings (`site/` hero uses responsive display `44–78 px` at weight `500`). |
| **Section Title (`h2`)** | `Geist` | `600` | `15–16 px / 1.3 / -0.015em` | Card headers and grouped settings sections. |
| **Body / UI Control** | `Geist` | `400` / `500` / `600` | `13.5–14 px / 1.5` | Crisp body text (`400`), nav/buttons (`500`), primary CTAs & emphasis (`600`). |
| **Metadata / Code / Pills** | `Geist Mono` | `400` / `500` | `10.5–12 px / 1.45` (`tabular-nums`) | Card type tags (`UPPERCASE`, `+0.06em`), quotas, timestamps, versions, `DELETE` confirm. |

### 3.3 Geometry, Spacing & Elevation

- **Corner Radii:** Cards & modals `10 px` (`--radius-card`); buttons, inputs & banners `8 px` (`--radius-control`); inner wells & chips `6 px` (`--radius-well`); floating HUD bars `12 px` (`--radius-hud`); status pills `999 px` (`--radius-pill`).
- **Spacing Rhythm:** Card padding `20–24 px` (web) / `12–16 pt` (desktop HUD); section gap `16–20 px`; tight control row gap `8–10 px`; micro stack gap `4–6 px`.
- **Elevation:** Flat-first with crisp `1 px` hairlines. Light mode cards use subtle ambient depth (`0 1px 2px rgba(14,15,18,0.04), 0 4px 12px -4px rgba(14,15,18,0.05)`); floating modals/auth cards lift gently (`0 12px 32px -8px rgba(14,15,18,0.10)`). Dark mode relies on elevated surface stepping (`#111318` → `#1C1F26`) plus hairline rims (`#2C303A`).

### 3.4 Accessibility & Appearance Modes

- **WCAG 2.1 AA Floor:** All text and interactive control pairs maintain `≥ 4.5:1` contrast in both Light and Dark modes (enforced by automated tests in `SummonTests` and `windows/tests/unit/`).
- **Theme Switching (`System` / `Light` / `Dark`):** Desktop apps follow OS appearance by default with explicit `Light`/`Dark` override in Settings & HUD Theme Studio. The Web Account Portal (`account.getsummon.app`) respects `prefers-color-scheme` by default and includes an explicit `System` / `Light` / `Dark` segmented control persisted in `localStorage` with an anti-FOUC boot script.
- **Reduced Motion & High Contrast:** Animations and transitions collapse under `prefers-reduced-motion: reduce`; `forced-colors: active` restores explicit `ButtonText` / `CanvasText` borders cleanly.

---

## 4. Source-of-Truth Architecture (Where Tokens & Components Live)

Keep every platform modular so design updates happen in one predictable place per stack:

| Surface | Token Source of Truth | Shared Component Primitives | Notes |
| --- | --- | --- | --- |
| **macOS (`Summon` & `SummonDirect`)** | [`Summon/Models/AppTheme.swift`](../../../Summon/Models/AppTheme.swift) (`lumen` + 8 Lumen role themes + 18 Classic) & [`Summon/Views/SummonDesignSystem.swift`](../../../Summon/Views/SummonDesignSystem.swift) (`LumenTokens`) | `AdaptiveSurface.swift`, `SummonBrandMark`, `SummonDashedTokenPill`, `SummonTooltipOverlayHost`, `AIAgentModelPickerView.swift` | Zero hardcoded colors; all 27 themes derive from `ResolvedTheme`. |
| **Windows (`windows/`)** | [`windows/src/shared/themes.ts`](../../../windows/src/shared/themes.ts) (`THEME_LUMEN` + `LUMEN_THEMES` + `CLASSIC_THEMES`) & [`windows/src/renderer/theme/ThemeProvider.tsx`](../../../windows/src/renderer/theme/ThemeProvider.tsx) | `SummonBrandMark.tsx`, `AIAgentModelPicker.tsx`, `ThemeStudio.tsx`, `InstantTooltip.tsx`, `styles.css` | 1:1 token parity with macOS `AppTheme.swift`. |
| **Marketing Website (`site/` → `getsummon.app`)** | [`site/tokens.css`](../../../site/tokens.css) & [`site/fonts.css`](../../../site/fonts.css) | [`site/components.css`](../../../site/components.css), [`site/site.css`](../../../site/site.css), [`site/public/subpage.css`](../../../site/public/subpage.css) (shared by `/privacy`, `/terms`, `/download`, `/404`) | Self-hosted WOFF2 fonts (CORS-enabled for `auth.getsummon.app`). |
| **Account Portal (`web/` → `account.getsummon.app`)** | [`web/src/design/tokens.css`](../../../web/src/design/tokens.css), [`web/src/design/fonts.css`](../../../web/src/design/fonts.css), [`web/src/design/theme.ts`](../../../web/src/design/theme.ts) | [`web/src/design/base.css`](../../../web/src/design/base.css), [`web/src/design/components.css`](../../../web/src/design/components.css), [`web/src/design/primitives.tsx`](../../../web/src/design/primitives.tsx) (`PortalLayout`, `AuthShell`, `BrandLockup`, `Card`, `PageHeader`, `Button`, `Badge`, `AlertBanner`, `ProgressMeter`, `ProviderIcon`, `ThemeSwitcher`) | Clean separation between design primitives (`web/src/design/`) and page logic (`web/src/pages/`). |
| **Auth0 Universal Login (`auth.getsummon.app`)** | [`web/auth0-universal-login/template.html`](../../../web/auth0-universal-login/template.html) | Mirrors `web/src/design/tokens.css` inline and loads self-hosted Geist / Space Grotesk from `https://getsummon.app/assets/fonts/`. | Keeps sign-in visually seamless with `getsummon.app` and `account.getsummon.app`. |

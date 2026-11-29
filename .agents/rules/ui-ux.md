# UI/UX rules for every interface task

For UI/UX design, implementation or review—including SwiftUI views, AppKit panels/popovers, themes, surface materials, backdrop blur, Settings and future Windows UI—read this short rule once per task, then inspect only the affected spec in `docs/features/` (such as [Themes & Theme Studio](../../docs/features/appearance/themes-and-theme-studio.md) or [Accessibility & Performance](../../docs/features/platform/accessibility-and-performance.md)). Prose-only edits that merely mention UI do not trigger this rule. Guidance is not authorization to implement future features.

## Essential rules

1. **Design the user's decision, not the data model.** Identify the user's immediate task, scope and next action. Put the most frequently changed controls at the top; use progressive disclosure (like Theme Studio's Overview → Edit / Browse flow) so everyday views stay calm while full controls remain one click away. Never expose raw internal fields just because they exist in `Models.swift`.
2. **Choose one coherent interaction pattern.** Keep query text, hovered preview, selected option and committed state distinct. Never nest an interactive control inside a button or listbox row in ways that fight click/hover targets. Reserve icon-only controls for recognizable utilities with tooltips and accessibility labels.
3. **Reuse semantic theme and surface owners.** Drive all colors, surfaces, borders, radii, typography, focus rings and selection highlights from `ResolvedTheme`, `AdaptiveSurface`, and `ThemeStudioView` (shared across Settings and the floating HUD popover). Never hardcode an app-wide accent color or theme-specific hex in asset catalogs or isolated views when it should follow the active theme or OS System Accent.
4. **Fit real content, not one screenshot.** Test long card titles, dense Master Lists, narrow/compact HUD popovers (`NSPopover`), resized Settings windows, and large Reading Text Scale. Prevent clipping, awkward wrapping and cramped spacing with explicit padding, clear visual hierarchy and safe scroll bounds.
5. **Protect input, focus and Escape layering.** Summon floats above active work:
   - Never steal focus unnecessarily on dismiss; always restore focus to the previously active app.
   - Innermost-first `Escape`: close active popovers/pickers/inline prompts before dismissing the editor or overlay.
   - Inside text inputs, terminals and embedded browsers, typing and IME confirmation must never accidentally trigger canvas/overlay shortcuts; dragging past threshold must never fire card click actions.
   - Modal inputs (such as rename/save prompts) must work cleanly inside both `NSWindow` and `NSPopover` without detaching or trapping focus.
6. **Prevent visual flashes and jitter.** Avoid abrupt frame/tint/blur flashes on summon or hover: pre-lay out and flush Core Animation transactions before revealing the overlay, key hover highlights cleanly by target ID, and keep transitions restrained (`120–150 ms` ease-out, instant under Reduce Motion).
7. **Accessibility is behavior, not an afterthought.**
   - Maintain WCAG 2.1 AA contrast (`≥ 4.5:1`) across all 18 built-in dual-mode themes in both Light and Dark modes (verified by `ThemeCatalogTests`).
   - Respect OS **Reduce Transparency** (never paint an opaque wall over the backdrop or leave unreadable glass), **Reduce Motion** (instant transitions), **Increase Contrast** (crisper borders) and **Reading Text Scale**.
   - Keep full keyboard navigation, visible focus states (using active theme accent rather than clashing hardcoded rings) and clear non-drag alternatives where applicable.
8. **Show truthful, recoverable states.** Distinguish empty, filtered-empty, running (Terminal/Browser glow), unsaved/modified, saved, unavailable (e.g., Terminal execution in Mac App Store edition), and disk-write failure (`Unsaved — Retry`). Never silently swallow errors or claim “Saved” before persistence succeeds.
9. **Respect dual-edition UX honesty.** In Mac App Store builds, never show broken Direct-only controls; explain Direct-only capabilities (live PTY execution, Auto-Paste `⌘V`) calmly and accurately, and degrade backdrop blur cleanly to public `NSVisualEffectView`.
10. **Verify visually and interactively.** Run unit/WCAG contrast tests, check both Light and Dark modes, inspect actual rendered behavior in the built app when possible, and honestly report any visual checks (such as multi-Space / Reduce Transparency / macOS 26 Liquid Glass) that still require Mike's hands-on look.

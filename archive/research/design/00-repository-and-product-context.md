# Repository and product context

Product snapshot: **2 December 2026**, including current `main` at [`888e3605d42ab5f077a5879e9cca44bc26794c09`](https://github.com/Macrofold/Summon/commit/888e3605d42ab5f077a5879e9cca44bc26794c09). The research branch, `design/visual-language-research`, was created from [`5c63b0045187babed49bdde2ddf02878e9a52390`](https://github.com/Macrofold/Summon/commit/5c63b0045187babed49bdde2ddf02878e9a52390). Current-main work was inspected as evidence; it was not merged into the research branch. This is a design-oriented repository survey, not a line-by-line correctness audit or a new performance measurement.

## 1. What was inspected

The product tree contains **310 tracked files**, before research additions. The survey covered the full directory inventory, the seven commits through the branch base and the subsequent 23-file hardening commit on `main`, branch and pull-request inventories, the root instructions, product vision, current feature specifications, active project plans and focused maintainers' trackers. UI-relevant source owners were inspected to ground the research in the actual product: theme definitions and surface rendering, overlay and card composition, Master List, Theme Studio, status surfaces, Windows overlay components, and the account portal's routes and CSS tokens.

| Area | Repository evidence | Design implication |
| --- | --- | --- |
| Native Mac app | [`Summon/`](../../../Summon/), [`project.yml`](../../../project.yml) | A floating desktop experience with two distribution editions; OS focus behavior is part of design. |
| Windows app | [`windows/`](../../../windows/), [Windows tracker](../../../docs/maintainers/windows-parity.md) | Shared product semantics with platform-specific input, rendering and accessibility behavior. |
| Account website | [`web/src/App.tsx`](../../../web/src/App.tsx), [`tokens.css`](../../../web/src/styles/tokens.css) | An existing account portal, not a marketing homepage. It already uses neutral editorial styling. |
| Cloud and billing | [`backend/`](../../../backend/), [Sync tracker](../../../docs/maintainers/personal-cloud-sync.md) | Account, device, billing, conflict and recovery states need clear, trustworthy language. |
| Shared interchange | [`shared/`](../../../shared/), [Import/export spec](../../../docs/features/storage/json-import-export.md) | Layout and identity travel between devices; export/import and local-only state must remain understandable. |
| Release and visuals | [`AppStore/`](../../../AppStore/), [Release tracker](../../../docs/maintainers/app-store-release.md) | Existing screenshots are useful product evidence but may precede the latest UI. They are not proof of current live polish. |
| Canonical docs | [`docs/features/`](../../../docs/features/), [`docs/projects/`](../../../docs/projects/), [`docs/maintainers/`](../../../docs/maintainers/) | Preserve the distinction between supported behavior, target behavior, and unfinished verification. |

### Branch and work inventory

The [GitHub branch inventory](https://api.github.com/repos/Macrofold/Summon/branches?per_page=100) exposed `main` and `design/visual-language-research`; no other remote branches were present. The [pull-request inventory](https://api.github.com/repos/Macrofold/Summon/pulls?state=all&per_page=100) contained no open or closed pull requests. Unpushed developer checkouts cannot be inferred from GitHub.

The visible product history runs through cloud sync, SQLite persistence, Windows parity, and subsequent hardening. The latest `main` commit strengthens cross-platform sync contracts, Trash recovery, account deletion, and persistence. Its Windows UI changes clear the Master List query when switching Profiles and reconcile externally changed titles without discarding active drafts. These details reinforce the design need to make scope changes, edit ownership, and recovery understandable. They do not introduce a new marketing site or a selected visual identity. See the [inspected main delta](https://github.com/Macrofold/Summon/compare/5c63b0045187babed49bdde2ddf02878e9a52390...888e3605d42ab5f077a5879e9cca44bc26794c09).

## 2. The product to design for

Summon is a **local-first spatial workbench that can be brought above the current app**. The core loop is summon, recognize a familiar card or find it in the Master List, use it, and return to work. It also supports sustained interactions inside an editor, Terminal, or Browser. Those two modes—brief retrieval and longer interaction—need different levels of visible controls.

Current source and specifications describe:

- Independently positioned and resized cards, optional Shift-to-grid alignment, and persistent profiles.
- Snippet cards with text, symbol, or image labels; live `@` composition and backlinks; an editor and searchable Master List.
- Interactive Terminal and Browser surfaces, with capabilities dependent on platform and distribution edition.
- Theme Studio, 18 dual-mode themes, seven surface materials and six backdrop treatments, including user-created themes.
- Local persistence, portable exchange, version-history/account/sync interfaces and an account portal. Focused trackers report implementation and automated checks while keeping provisioning, signing, physical-hardware and live-sync verification open.

These are source/spec observations, not a claim that this research ran either desktop app. See [card specifications](../../../docs/features/cards/README.md), [workspace specifications](../../../docs/features/workspace/README.md), [appearance specification](../../../docs/features/appearance/themes-and-theme-studio.md), and [sync tracker](../../../docs/maintainers/personal-cloud-sync.md).

### Existing visual evidence

![Existing Summon Studio canvas with reusable cards and Master List](../../../AppStore/Screenshots/01_studio_light_canvas.png)

*Existing repository App Store image: Studio canvas, reusable cards and Master List. This shows the product's spatial starting point; it was not captured live during this research.*

![Existing Summon editor showing reusable references and backlinks](../../../AppStore/Screenshots/02_tokyo_night_editor_backlinks.png)

*Existing repository App Store image: editor and “Used by” relationships in the Tokyo Night presentation. Some listing images predate the latest Theme Studio and account work; current specifications and source remain the behavior evidence.*

## 3. The ambition beyond snippets

[PRODUCT_IDEAS.md](../../../PRODUCT_IDEAS.md) presents a progression toward a summonable spatial action surface and composable widget environment. Its proposed families include fill-in templates, actions and macros, conditional checklists, scratchpads, drag-and-drop shelves, timers and live information, AI transformations, pinning and peek mode, reference/counter tools, and context-aware profiles. It also explores personal continuity, team sharing, community boards and a companion touch surface.

The enduring design challenge is not to display every proposed feature. It is to keep a recognizable card system as different kinds of work acquire different behavior.

Three product qualities should guide every exploration: **access** above ongoing work, **authorship** of a familiar personal arrangement, and **composition** of reusable pieces. Each can fail independently. A beautiful board may take too long to reach; an instant launcher may offer little personal arrangement; a flexible workspace may make references and consequences opaque. Summon's opportunity is the relationship among all three.

| Ambition | What the design system must eventually make clear | What should remain quiet |
| --- | --- | --- |
| Text and references | Editable source, reusable reference, resolved output, affected dependents | Graph internals and persistent connector lines during ordinary retrieval |
| Actions and macros | What will run, where, whether it succeeded, how to interrupt or recover | Unused configuration and a universal panel of controls |
| Live information | Freshness, source, stale/offline state | Constant animation and update chatter |
| File/context cards | What is included and what will leave the device | Undisclosed uploads or implied access to everything |
| Personal continuity | Local-only versus synced scope, device-specific exceptions, recoverability | Mandatory account setup before local value |
| Collaboration | Ownership, shared versus private state, edit impact | Presence that competes with a user's current action |
| Community boards | A useful preview, clear contents and any required permissions | A setup burden before the first successful use |

These are research implications, not accepted new feature contracts. Some sync/history concepts are already implemented in source; other ideas remain speculative. The vision file also contains illustrative pricing, willingness-to-pay estimates, productivity claims, platform assumptions and older roadmap language. Those are not validated launch facts. In particular, local storage alone does not establish regulatory compliance, and a historical reference to iCloud/Bonjour does not describe the current AWS/Auth0 sync architecture. Marketing copy should rely on the current owner and verified release evidence.

The competitive premises also need current evidence. Alfred has visual Grid View; Dropover supports more than temporary file holding; Elgato offers a Virtual Stream Deck that can appear near the cursor. The credible distinction is a particular combination of freeform persistent placement, reusable composition, mixed tools, and access above current work. The [adjacent-tool studies](company-studies/04-spatial-and-adjacent-tools.md) analyze that overlap. Avoid categorical claims that launchers have no visual access or that spatial controls require hardware.

## 4. Existing design decisions to preserve

The app already has a substantial visual system. A new design language must build on its semantic owners rather than introduce unrelated palettes or a second theme engine.

- [`AppTheme.swift`](../../../Summon/Models/AppTheme.swift) defines typography, palette and material personalities; [`AdaptiveSurface.swift`](../../../Summon/Views/AdaptiveSurface.swift) renders shared surfaces. Theme Studio already exposes appearance, materials, background treatment and custom themes.
- The [sync UI blueprint](../../../docs/projects/personal-cloud-sync-ui-design.md) establishes calm neutral account/web surfaces and theme-derived in-app controls. [`web/src/styles/tokens.css`](../../../web/src/styles/tokens.css) is evidence that this direction exists in code.
- [UI/UX rules](../../../.agents/rules/ui-ux.md) require progressive disclosure, coherent input patterns, truthful states, focus restoration, Escape layering and accessibility settings.
- [Accessibility/performance targets](../../../docs/features/platform/accessibility-and-performance.md) include under-150-ms summon-to-interactive, readable themes, keyboard operation, text scaling, and reduced-motion/transparency behavior. Those are constraints for future visual work, not measurements made here.
- App Store and Direct capabilities differ. A screenshot or download page must identify the edition when the difference affects what the user can do.

The six proposed brand directions should therefore be evaluated as coherent presentations of a common product. Their style boards include exploratory content treatments; current dedicated Snippet cards are compact header surfaces, while the editor exposes text and references. A content preview on a concept board is a proposal, not evidence of current card anatomy. The [interaction chapter](10-spatial-workbench-and-interaction.md) grounds the brief-copy, editing, and live-tool modes in the actual contracts. A recognizable Summon identity can coexist with a user's chosen theme.

## 5. What the site needs to explain

The repository contains an account portal but no dedicated marketing-site implementation in this snapshot. The site should make the spatial advantage visible: show a real working app, invoke Summon above it, use a useful card, then return to that app. A static grid alone can be mistaken for a dashboard; a pure command palette can hide the spatial distinction.

The product story should earn broader claims in stages: one quick task; a stable personal workspace; reusable composition; then additional tools and continuity. Website examples must identify which capabilities are available in the downloadable build and which are proposed. Code presence is not a substitute for a released, provisioned and verified service.

## 6. Evidence limits and next design boundary

This research can recommend a language, show comparable concepts, and define evaluation criteria. It cannot establish performance on Mike's hardware, verify macOS or Windows focus behavior, confirm a live cloud service, or choose his preferred aesthetic. Existing human/hardware gates remain with their focused trackers; this task does not close them.

The next design decision is the shared brand direction and first audience emphasis. That decision can be made from the research without treating every future widget as a launch requirement.

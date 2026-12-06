# Third-Party Notices

Summon builds on the following open-source libraries. Full license texts are included in their respective package distributions (`Package.resolved`, `package-lock.json`).

## macOS (Swift / AppKit / SwiftUI)

| Dependency | License | Purpose |
| --- | --- | --- |
| [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) | MIT | Native VT100/xterm terminal emulator powering embedded Terminal and AI Quick Chat cards (Direct edition) |
| [MarkdownUI](https://github.com/gonzalezreal/swift-markdown-ui) | MIT | Native SwiftUI GitHub-Flavored Markdown renderer for AI chat and task responses |
| [TipTap / ProseMirror](https://github.com/ueberdosis/tiptap) & [marked](https://github.com/markedjs/marked) | MIT | Offline bundled Notion-like rich-text Scratchpad editor hosted in `WKWebView` (`scratchpad-editor.html`) |

*(All other macOS frameworks are Apple system SDKs: AppKit, SwiftUI, WebKit, Carbon, CryptoKit, StoreKit, AuthenticationServices, ServiceManagement, Security, Network, ImageIO, UniformTypeIdentifiers, Speech, AVFAudio, AVFoundation, QuickLookUI, libsqlite3.)*

## Windows Desktop (Electron / TypeScript / React)

| Dependency | License | Purpose |
| --- | --- | --- |
| [Electron](https://github.com/electron/electron) | MIT | Cross-platform desktop shell & native window management |
| [React & React DOM](https://github.com/facebook/react) | MIT | Overlay and Settings UI rendering |
| [Zustand](https://github.com/pmndrs/zustand) | MIT | Atomic renderer store mirror |
| [TipTap / ProseMirror](https://github.com/ueberdosis/tiptap) & [marked](https://github.com/markedjs/marked) | MIT | Rich inline `@`-reference snippet editor and Notion-like Scratchpad Markdown editor |
| [@tanstack/react-virtual](https://github.com/TanStack/virtual) | MIT | Virtualized 3,000+ card Master List |
| [xterm.js](https://github.com/xtermjs/xterm.js) | MIT | Terminal emulation in Windows renderer |
| [node-pty](https://github.com/microsoft/node-pty) | MIT | Windows ConPTY pseudoterminal integration |
| [koffi](https://github.com/Koromix/koffi) | MIT | Lightweight Win32 FFI for focus restoration, Auto-Paste & Hold-to-Peek |
| [lucide-react](https://github.com/lucide-icons/lucide) | ISC | Vector icon catalog |
| [Vite](https://github.com/vitejs/vite) | MIT | Frontend bundler |
| [Vitest](https://github.com/vitest-dev/vitest) | MIT | Unit & benchmark test runner |

## Cloud Sync Backend & Account Web Portal

| Dependency | License | Purpose |
| --- | --- | --- |
| [aws-cdk-lib & constructs](https://github.com/aws/aws-cdk) | Apache-2.0 | Infrastructure-as-code definitions for AWS Lambda, API Gateway HTTP API v2, RDS PostgreSQL, S3, KMS, Secrets Manager, and EventBridge |
| [@aws-sdk/client-s3, @aws-sdk/s3-request-presigner, @aws-sdk/client-kms, @aws-sdk/client-secrets-manager, @aws-sdk/client-ses](https://github.com/aws/aws-sdk-js-v3) | Apache-2.0 | S3 presigned asset storage, KMS token encryption, Secrets Manager config loading, and SES account-deletion notifications |
| [pg (node-postgres)](https://github.com/brianc/node-postgres) | MIT | PostgreSQL client |
| [stripe-node](https://github.com/stripe/stripe-node) | MIT | Stripe Checkout, Customer Portal & Webhook verification |
| [@apple/app-store-server-library](https://github.com/apple/app-store-server-library-node) | MIT | StoreKit 2 JWS transaction & App Store Server Notifications V2 verification |
| [jose](https://github.com/panva/jose) | MIT | OIDC / JWT verification (JWKS) |
| [esbuild](https://github.com/evanw/esbuild) | MIT | Lambda bundle compilation |
| [React, React DOM & Vite](https://github.com/facebook/react) | MIT | Hosted Web Account Portal (`web/`) |

## Bundled Typography (macOS, Windows & Web)

All bundled typefaces are licensed under the **SIL Open Font License, Version 1.1** (full license text bundled in `Summon/Resources/Fonts/FONT-LICENSES.txt`, `windows/src/renderer/assets/fonts/FONT-LICENSES.txt`, and `web/src/assets/fonts/FONT-LICENSES.txt`):

| Typeface | License | Role in Lumen Design System |
| --- | --- | --- |
| Geist & Geist Mono | SIL OFL 1.1 | Primary UI, body, and uppercase monospace labels |
| Space Grotesk | SIL OFL 1.1 | Lowercase `summon` brand wordmark |
| Fraunces & Nunito | SIL OFL 1.1 | Golden Hour theme display & body typography |
| JetBrains Mono | SIL OFL 1.1 | Gridline theme display typography |
| Unbounded | SIL OFL 1.1 | Billboard theme display typography |
| Syne | SIL OFL 1.1 | Gallery theme display typography |
| Instrument Sans | SIL OFL 1.1 | Daylight theme display typography |
| Newsreader | SIL OFL 1.1 | Quiet Page theme display & reading typography |
| Crimson Pro | SIL OFL 1.1 | Compass theme display typography |
| Cinzel | SIL OFL 1.1 | Elemental theme display typography |

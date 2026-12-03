# Security Policy

## Supported Versions

Security fixes are applied to the latest `main` branch and the most recent tagged release of Summon (macOS App Store, macOS Direct, Windows Direct, and Cloud Sync Backend).

## Reporting a Vulnerability

**Please do not open a public GitHub issue for security vulnerabilities.**

Instead, please report security issues privately via:
- GitHub Security Advisories (**Security → Report a vulnerability**) on this repository, or
- Email: `security@getsummon.app`

Please include:
- Affected component(s) (macOS App Store / macOS Direct / Windows / Backend / Web)
- Clear reproduction steps or proof-of-concept
- Potential impact (e.g., command injection in shell quoting, URL scheme bypass, token leakage, sandbox escape, or auth bypass)

We aim to acknowledge reports within 48 hours and provide an initial remediation plan within 5 business days.

## Security Design Invariants

- **Local-First Storage:** Workspaces stay on-device unless you explicitly enable Cloud Sync.
- **Secret Handling:** BYOK API keys and sync tokens are stored in macOS Keychain / Windows DPAPI (`safeStorage`), never in plain-text SQLite or `.summon.json` exports.
- **Input & Scheme Hardening:** Launcher URLs block `javascript:`, `vbscript:`, `data:`, and `file:` schemes; Terminal placeholders support dialect-aware `{{shellquote: ...}}`; imported images enforce strict magic-byte, 25 MB, and 64 MP pixel-bomb limits before decode; `.summon.json` imports sanitize filenames and asset hashes.

## Summary
Briefly describe what changed and why.

## Checklist
- [ ] macOS dual-edition isolation preserved (`#if DIRECT_DISTRIBUTION` around unsandboxed APIs; zero external billing/download links in Mac App Store build)
- [ ] `project.yml` updated and `xcodegen generate` run (if macOS files/resources changed)
- [ ] Cross-OS wire compatibility / golden vectors verified (`shared/`)
- [ ] Tests pass locally (`./scripts/verify_app_store_ready.sh`, `./scripts/build_direct.sh`, `windows`, `backend`, `web`, `scripts/check_docs_links.py`)
- [ ] Relevant docs updated in `docs/`

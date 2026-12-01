#!/usr/bin/env python3
"""
Lightweight zero-dependency Markdown relative link & anchor checker for Summon documentation.
Scans root markdown files (`AGENTS.md`, `CLAUDE.md`, `README.md`), `.agents/`, and `docs/`,
ignoring fenced code blocks and inline code spans, and fails with non-zero exit on broken links.
"""

from __future__ import annotations

import os
import re
import sys
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parent.parent
SCAN_FILES = ["AGENTS.md", "CLAUDE.md", "README.md"]
SCAN_DIRS = [".agents", "docs"]

HEADING_RE = re.compile(r"^(#{1,6})\s+(.+?)\s*#*\s*$")
LINK_RE = re.compile(r"(?<!!)\[[^\]]*\]\(([^)]+)\)")
INLINE_CODE_RE = re.compile(r"`[^`]*`")


def gfm_slug(heading_text: str) -> str:
    """GitHub Flavored Markdown heading anchor slug (preserving double hyphens from em-dashes)."""
    cleaned = re.sub(r"`([^`]*)`", r"\1", heading_text)
    cleaned = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", cleaned)
    cleaned = cleaned.strip().lower()
    # Keep Unicode word chars (alphanumeric + underscore), spaces, and hyphens
    cleaned = re.sub(r"[^\w\s-]", "", cleaned)
    return cleaned.replace(" ", "-")


def collect_headings(md_path: Path, cache: dict[Path, set[str]]) -> set[str]:
    if md_path in cache:
        return cache[md_path]
    anchors: set[str] = set()
    counts: dict[str, int] = {}
    in_fence = False
    try:
        lines = md_path.read_text(encoding="utf-8").splitlines()
    except OSError:
        cache[md_path] = anchors
        return anchors

    for line in lines:
        stripped = line.lstrip()
        if stripped.startswith("```") or stripped.startswith("~~~"):
            in_fence = not in_fence
            continue
        if in_fence:
            continue
        m = HEADING_RE.match(line)
        if not m:
            continue
        base = gfm_slug(m.group(2))
        n = counts.get(base, 0)
        counts[base] = n + 1
        anchors.add(base if n == 0 else f"{base}-{n}")

    cache[md_path] = anchors
    return anchors


def collect_markdown_files() -> list[Path]:
    files: list[Path] = []
    for name in SCAN_FILES:
        p = ROOT / name
        if p.is_file():
            files.append(p)
    for dname in SCAN_DIRS:
        d = ROOT / dname
        if not d.is_dir():
            continue
        for dirpath, dirnames, filenames in os.walk(d):
            dirnames[:] = [dn for dn in sorted(dirnames) if dn not in {".git", "node_modules", "dist", "build"}]
            for fn in sorted(filenames):
                if fn.endswith(".md"):
                    files.append(Path(dirpath) / fn)
    return files


def is_external_target(target: str) -> bool:
    lower = target.lower()
    return (
        lower.startswith("http://")
        or lower.startswith("https://")
        or lower.startswith("mailto:")
        or lower.startswith("tel:")
        or lower.startswith("summon://")
    )


def check_all() -> tuple[int, list[str]]:
    md_files = collect_markdown_files()
    heading_cache: dict[Path, set[str]] = {}
    errors: list[str] = []
    checked_links = 0

    for md_path in md_files:
        rel_src = md_path.relative_to(ROOT)
        in_fence = False
        for line_no, raw_line in enumerate(md_path.read_text(encoding="utf-8").splitlines(), start=1):
            stripped = raw_line.lstrip()
            if stripped.startswith("```") or stripped.startswith("~~~"):
                in_fence = not in_fence
                continue
            if in_fence:
                continue

            scrubbed = INLINE_CODE_RE.sub("", raw_line)
            for match in LINK_RE.finditer(scrubbed):
                raw_target = match.group(1).strip()
                if not raw_target:
                    continue
                # Strip optional link title: path/to/file.md "Title"
                target = raw_target.split()[0].strip("<>")
                if is_external_target(target):
                    continue
                checked_links += 1

                if "#" in target:
                    path_part, anchor_part = target.split("#", 1)
                else:
                    path_part, anchor_part = target, ""

                path_part = unquote(path_part)
                anchor_part = unquote(anchor_part).strip().lower()

                if not path_part:
                    resolved = md_path
                elif path_part.startswith("/"):
                    resolved = (ROOT / path_part.lstrip("/")).resolve()
                else:
                    resolved = (md_path.parent / path_part).resolve()

                if not resolved.exists():
                    errors.append(f"{rel_src}:{line_no}: broken link target `{target}`")
                    continue

                if anchor_part and resolved.is_file() and resolved.suffix.lower() == ".md":
                    anchors = collect_headings(resolved, heading_cache)
                    if anchor_part not in anchors:
                        errors.append(
                            f"{rel_src}:{line_no}: broken anchor `#{anchor_part}` in `{resolved.relative_to(ROOT)}`"
                        )

    return checked_links, errors


def main() -> int:
    checked_links, errors = check_all()
    if errors:
        print(f"ERROR: Found {len(errors)} broken documentation link(s) across {checked_links} checked links:")
        for err in errors:
            print(f"  - {err}")
        return 1
    print(f"Documentation links OK ({checked_links} relative links & anchors verified).")
    return 0


if __name__ == "__main__":
    sys.exit(main())

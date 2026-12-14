#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

python3 - "$root" "$@" <<'PY'
from collections import defaultdict
from pathlib import Path
import re
import sys
import urllib.parse

root = Path(sys.argv[1]).resolve()
args = sys.argv[2:]
errors = []


def error(message):
    errors.append(message)


release_tag = None
if args:
    if len(args) == 2 and args[0] == "--release":
        release_tag = args[1]
    else:
        print("usage: scripts/check-docs.sh [--release <tag>]", file=sys.stderr)
        sys.exit(2)

SKIP_DIRS = {".git", "build", "out", "lib", "third_party", "node_modules"}
SKIP_SCHEMES = ("http://", "https://", "mailto:", "tel:", "data:", "//")

FENCE_RE = re.compile(r"^[ \t]{0,3}(`{3,}|~{3,})(.*)$")
INLINE_CODE_RE = re.compile(r"(`+)(?!`)(.*?)(?<!`)\1(?!`)")
COMMENT_RE = re.compile(r"<!--.*?-->", re.S)
LINK_RE = re.compile(
    r"!?\[[^\]]*\]\(\s*(?:<([^>]+)>|([^\s)]+))(?:\s+[\"'][^)]*[\"'])?\s*\)"
)
HEADING_RE = re.compile(r"^[ \t]{0,3}(#{1,6})[ \t]+(.+?)[ \t]*#*[ \t]*$")


def strip_code_and_comments(text):
    out = []
    fence = None
    for line in text.splitlines(keepends=True):
        bare = line.rstrip("\r\n")
        match = FENCE_RE.match(bare)
        newline = "\n" if line.endswith("\n") else ""
        if fence is not None:
            if (
                match
                and match.group(1)[0] == fence[0]
                and len(match.group(1)) >= len(fence)
                and not match.group(2).strip()
            ):
                fence = None
            out.append(newline)
            continue
        if match:
            fence = match.group(1)
            out.append(newline)
            continue
        newline_char = "\n" if line.endswith("\n") else ""
        content = bare + newline_char
        content = INLINE_CODE_RE.sub(
            lambda m: " " * len(m.group(0)), content
        )
        out.append(content)
    stripped = "".join(out)
    return COMMENT_RE.sub(
        lambda m: re.sub(r"[^\n]", " ", m.group(0)), stripped
    )


def slugify(heading):
    heading = re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", heading)
    heading = re.sub(r"`([^`]*)`", r"\1", heading)
    heading = heading.strip().lower()
    heading = re.sub(r"[^\w\- ]", "", heading)
    return heading.replace(" ", "-")


def markdown_slugs(path):
    text = strip_code_and_comments(path.read_text(encoding="utf-8", errors="replace"))
    slugs = set()
    counts = defaultdict(int)
    for line in text.splitlines():
        match = HEADING_RE.match(line)
        if not match:
            continue
        base = slugify(match.group(2))
        if base in counts:
            slug = f"{base}-{counts[base]}"
        else:
            slug = base
        counts[base] += 1
        slugs.add(slug)
    return slugs


_slug_cache = {}


def links_in(path):
    text = strip_code_and_comments(path.read_text(encoding="utf-8", errors="replace"))
    for match in LINK_RE.finditer(text):
        target = (match.group(1) or match.group(2)).strip()
        line = text.count("\n", 0, match.start()) + 1
        yield target, line


def is_local(target):
    if not target:
        return False
    if target.startswith(SKIP_SCHEMES):
        return False
    return True


def resolve_target(source, target):
    path_part = target.split("#", 1)[0].split("?", 1)[0]
    path_part = urllib.parse.unquote(path_part)
    if not path_part:
        return source.resolve()
    if path_part.startswith("/"):
        return (root / path_part.lstrip("/")).resolve()
    return (source.parent / path_part).resolve()


def rel(path):
    try:
        return path.relative_to(root).as_posix()
    except ValueError:
        return str(path)


def markdown_files():
    for path in sorted(root.rglob("*.md")):
        relative = path.relative_to(root)
        if any(part in SKIP_DIRS for part in relative.parts):
            continue
        yield path


for path in markdown_files():
    for target, line in links_in(path):
        if not is_local(target):
            continue
        resolved = resolve_target(path, target)
        if not resolved.exists():
            error(f"{rel(path)}:{line}: broken local link: {target}")
            continue
        if "#" in target and resolved.is_file() and resolved.suffix.lower() == ".md":
            fragment = urllib.parse.unquote(target.split("#", 1)[1])
            if fragment:
                if resolved not in _slug_cache:
                    _slug_cache[resolved] = markdown_slugs(resolved)
                if fragment not in _slug_cache[resolved]:
                    error(
                        f"{rel(path)}:{line}: broken anchor #{fragment} in link: {target}"
                    )


def index_targets(path):
    targets = set()
    for target, _ in links_in(path):
        if is_local(target):
            targets.add(resolve_target(path, target))
    return targets


docs_dir = root / "docs"
docs_index = docs_dir / "README.md"
if not docs_index.is_file():
    error("docs/README.md is missing")
else:
    indexed = index_targets(docs_index)
    for page in sorted(docs_dir.rglob("*.md")):
        if page == docs_index:
            continue
        relative = page.relative_to(docs_dir)
        if relative.parts and relative.parts[0] == "releases":
            continue
        if page.resolve() not in indexed:
            error(f"docs/README.md is missing an index entry for {rel(page)}")

releases_dir = docs_dir / "releases"
release_index = releases_dir / "README.md"
if not release_index.is_file():
    error("docs/releases/README.md is missing")
else:
    indexed = index_targets(release_index)
    for note in sorted(releases_dir.glob("*.md")):
        if note == release_index:
            continue
        if note.resolve() not in indexed:
            error(
                f"docs/releases/README.md is missing an index entry for {rel(note)}"
            )
    if release_tag:
        note = releases_dir / f"{release_tag}.md"
        if not note.is_file():
            error(f"docs/releases/{release_tag}.md is missing")
        elif note.resolve() not in indexed:
            error(
                f"docs/releases/README.md is missing an index entry for {rel(note)}"
            )

if errors:
    print(f"docs check failed ({len(errors)} error(s)):", file=sys.stderr)
    for message in errors:
        print(f"  - {message}", file=sys.stderr)
    sys.exit(1)

print("docs check passed")
PY

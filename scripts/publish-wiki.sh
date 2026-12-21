#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repo="${1:-MiguelCock/yun}"
ref="${2:-main}"
dry_run="${WIKI_DRY_RUN:-0}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

clone_url="https://github.com/${repo}.wiki.git"
if [ -n "${WIKI_TOKEN:-}" ]; then
	clone_url="https://x-access-token:${WIKI_TOKEN}@github.com/${repo}.wiki.git"
fi
if ! git clone -q "$clone_url" "$tmp/wiki" 2>/dev/null; then
	cat >&2 <<'EOF'
GitHub creates the wiki git repository only after the first page exists.

Open https://github.com/MiguelCock/yun/wiki in a browser, choose
"Create the first page", give it the title "Home", and save any body.
Then run this script again.
EOF
	exit 1
fi

cd "$tmp/wiki"
find . -maxdepth 1 -name '*.md' -delete
cp "$root/docs/guide/"*.md .
cat > Home.md <<EOF
# Yun

Yun is a canvas-based code IDE. Files are movable cards and folders are clusters
on an infinite pan/zoom canvas.

This wiki mirrors the user guide in the repository. The canonical, versioned
copy lives in [docs/guide](https://github.com/MiguelCock/yun/tree/${ref}/docs/guide).

- [Getting started](getting-started)
- [Canvas and navigation](canvas)
- [Editing](editing)
- [Search and connections](search)
- [Import arrows](imports)
- [Git](git)
- [Console](console)
- [Language servers](lsp)
- [Mods](mods)
- [AI assistant](ai)
- [Settings and keybindings](settings)
- [Skins](skins)
- [Troubleshooting](troubleshooting)
- [Demo gallery](demos)
EOF
cat > _Sidebar.md <<EOF
- [Home](Home)
- [Getting started](getting-started)
- [Canvas](canvas)
- [Editing](editing)
- [Search](search)
- [Imports](imports)
- [Git](git)
- [Console](console)
- [LSP](lsp)
- [Mods](mods)
- [AI assistant](ai)
- [Settings](settings)
- [Skins](skins)
- [Troubleshooting](troubleshooting)
- [Demos](demos)
- [Repository](https://github.com/MiguelCock/yun)
EOF

python3 - "$root" "$ref" <<'PY'
from pathlib import Path
import re, sys
root = Path(sys.argv[1])
ref = sys.argv[2]
raw = f'https://raw.githubusercontent.com/MiguelCock/yun/{ref}/'
blob = f'https://github.com/MiguelCock/yun/blob/{ref}/'
for page in Path('.').glob('*.md'):
    s = page.read_text()
    s = re.sub(r'\((\.\./screenshots/[^)]+)\)', lambda m: '(' + raw + 'docs/' + m.group(1)[3:] + ')', s)
    s = re.sub(r'\[([^\]]+)\]\((\.\./[^)]+\.md)\)', lambda m: '[' + m.group(1) + '](' + blob + 'docs/' + m.group(2)[3:] + ')', s)
    s = re.sub(r'\[([^\]]+)\]\((?!https?:|#)([^)/]+\.md)\)', lambda m: '[' + m.group(1) + '](' + blob + 'docs/guide/' + m.group(2) + ')', s)
    page.write_text(s)
PY

if [ -z "$(git status --porcelain)" ]; then
	echo "Wiki is already up to date."
	exit 0
fi
if [ "$dry_run" = "1" ]; then
	echo "Wiki changes:"
	git --no-pager diff --stat
	exit 0
fi
git add .
git -c user.name="Yun docs" -c user.email="docs@yun.invalid" commit -qm "Sync user guide from ${repo}@${ref}"
git push origin HEAD
echo "Wiki updated: https://github.com/${repo}/wiki"

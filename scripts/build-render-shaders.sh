#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mode="${1:-}"
if [[ -n "$mode" && "$mode" != "--check" ]]; then
	echo "usage: scripts/build-render-shaders.sh [--check]" >&2
	exit 2
fi

tmpdir="${TMPDIR:-/tmp}"
tmp="$(mktemp -d "$tmpdir/yun-shaders.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

glslc -fshader-stage=vert "$root/src/render/shaders/rect.vert" -o "$tmp/rect.vert.spv"
glslc -fshader-stage=frag "$root/src/render/shaders/rect.frag" -o "$tmp/rect.frag.spv"

python3 - "$tmp/rect.vert.spv" "$tmp/rect.frag.spv" "$tmp/spv_shaders.c3" <<'PY'
from pathlib import Path
import struct
import sys

vert = Path(sys.argv[1]).read_bytes()
frag = Path(sys.argv[2]).read_bytes()
if len(vert) % 4 or len(frag) % 4:
    raise SystemExit("SPIR-V size is not a multiple of 4")
words_vert = struct.unpack(f"<{len(vert)//4}I", vert)
words_frag = struct.unpack(f"<{len(frag)//4}I", frag)

def fmt(name, words):
    lines = [f"const uint[] {name} = {{"]
    for word in words:
        lines.append(f"\t0x{word:08x},")
    lines.append("};")
    return "\n".join(lines)

out = "module yun::render;\n\n"
out += fmt("RENDER_SPV_RECT_VERT", words_vert)
out += "\n\n"
out += fmt("RENDER_SPV_RECT_FRAG", words_frag)
Path(sys.argv[3]).write_text(out)
PY

target="$root/src/render/spv_shaders.c3"
if [[ "$mode" == "--check" ]]; then
	if ! cmp -s "$tmp/spv_shaders.c3" "$target"; then
		echo "render shaders are out of date; run scripts/build-render-shaders.sh" >&2
		exit 1
	fi
else
	cp "$tmp/spv_shaders.c3" "$target"
fi

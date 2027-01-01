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

for name in rect.vert rect.frag texture.vert texture.frag text.frag; do
	stage="${name##*.}"
	glslc -fshader-stage="$stage" "$root/src/render/shaders/$name" -o "$tmp/$name.spv"
done

python3 - "$tmp" <<'PY'
from pathlib import Path
import struct
import sys

tmp = Path(sys.argv[1])
outputs = [
    (
        "spv_shaders.c3",
        [
            ("RENDER_SPV_RECT_VERT", (tmp / "rect.vert.spv").read_bytes()),
            ("RENDER_SPV_RECT_FRAG", (tmp / "rect.frag.spv").read_bytes()),
        ],
    ),
    (
        "spv_texture_shaders.c3",
        [
            ("RENDER_SPV_TEXTURE_VERT", (tmp / "texture.vert.spv").read_bytes()),
            ("RENDER_SPV_TEXTURE_FRAG", (tmp / "texture.frag.spv").read_bytes()),
        ],
    ),
    (
        "spv_text_shaders.c3",
        [
            ("RENDER_SPV_TEXT_FRAG", (tmp / "text.frag.spv").read_bytes()),
        ],
    ),
]

def fmt(name, words):
    lines = [f"const uint[] {name} = {{"]
    for word in words:
        lines.append(f"\t0x{word:08x},")
    lines.append("};")
    return "\n".join(lines)

for filename, sources in outputs:
    out = "module yun::render;\n\n"
    for index, (name, data) in enumerate(sources):
        if len(data) % 4:
            raise SystemExit(f"{name} SPIR-V size is not a multiple of 4")
        words = struct.unpack(f"<{len(data)//4}I", data)
        if index:
            out += "\n\n"
        out += fmt(name, words)
    (tmp / filename).write_text(out)
PY

for name in spv_shaders.c3 spv_texture_shaders.c3 spv_text_shaders.c3; do
	target="$root/src/render/$name"
	if [[ "$mode" == "--check" ]]; then
		if ! cmp -s "$tmp/$name" "$target"; then
			echo "render shaders are out of date; run scripts/build-render-shaders.sh" >&2
			exit 1
		fi
	else
		cp "$tmp/$name" "$target"
	fi
done

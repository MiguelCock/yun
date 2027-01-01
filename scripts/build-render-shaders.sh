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

for name in rect.vert rect.frag texture.vert texture.frag text.frag material_rounded.frag material_inner_shadow.frag material_glass.frag; do
	stage="${name##*.}"
	glslc -fshader-stage="$stage" "$root/src/render/shaders/$name" -o "$tmp/$name.spv"
done

python3 - "$tmp" "$root" <<'PY'
from pathlib import Path
import struct
import sys

tmp = Path(sys.argv[1])
root = Path(sys.argv[2])
gen = tmp / "gen"
gen.mkdir()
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
    (gen / filename).write_text(out)


def write_material_shader(file_prefix, const_prefix, data):
    if len(data) % 4:
        raise SystemExit(f"{const_prefix} SPIR-V size is not a multiple of 4")
    words = struct.unpack(f"<{len(data)//4}I", data)
    chunks = [words[i : i + 400] for i in range(0, len(words), 400)]
    for index, chunk in enumerate(chunks):
        chunk_name = f"{const_prefix}_{index}"
        (gen / f"{file_prefix}_{index}.c3").write_text(
            "module yun::render;\n\n" + fmt(chunk_name, chunk)
        )
    return len(words), len(chunks)


rounded_words, rounded_chunks = write_material_shader(
    "spv_material_rounded",
    "RENDER_SPV_MATERIAL_ROUNDED_FRAG",
    (tmp / "material_rounded.frag.spv").read_bytes(),
)
shadow_words, shadow_chunks = write_material_shader(
    "spv_material_inner_shadow",
    "RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG",
    (tmp / "material_inner_shadow.frag.spv").read_bytes(),
)
glass_words, glass_chunks = write_material_shader(
    "spv_material_glass",
    "RENDER_SPV_MATERIAL_GLASS_FRAG",
    (tmp / "material_glass.frag.spv").read_bytes(),
)
out = "module yun::render;\n\n"
rounded_name = "RENDER_SPV_MATERIAL_ROUNDED_FRAG_WORDS"
shadow_name = "RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG_WORDS"
glass_name = "RENDER_SPV_MATERIAL_GLASS_FRAG_WORDS"
width = max(len(rounded_name), len(shadow_name), len(glass_name))
out += f"const int {rounded_name.ljust(width)} = {rounded_words};\n"
out += f"const int {shadow_name.ljust(width)} = {shadow_words};\n"
out += f"const int {glass_name.ljust(width)} = {glass_words};\n\n"
out += "fn void render_spv_material_rounded_frag_fill(uint* out)\n{\n\tusz offset = 0;\n"
for index in range(rounded_chunks):
    out += (
        f"\tforeach (word : RENDER_SPV_MATERIAL_ROUNDED_FRAG_{index}) out[offset++] = word;\n"
    )
out += "}\n\n"
out += "fn void render_spv_material_inner_shadow_frag_fill(uint* out)\n{\n\tusz offset = 0;\n"
for index in range(shadow_chunks):
    out += (
        f"\tforeach (word : RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG_{index}) out[offset++] = word;\n"
    )
out += "}\n\n"
out += "fn void render_spv_material_glass_frag_fill(uint* out)\n{\n\tusz offset = 0;\n"
for index in range(glass_chunks):
    out += (
        f"\tforeach (word : RENDER_SPV_MATERIAL_GLASS_FRAG_{index}) out[offset++] = word;\n"
    )
out += "}"
(gen / "spv_material_shaders.c3").write_text(out)


def c3_string(text):
    escaped = (
        text.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "\\r")
    )
    return '"' + escaped + '"'


compat = [
    ("RENDER_RL_MATERIAL_VERT", "compat_material.vert"),
    ("RENDER_RL_MATERIAL_ROUNDED_FRAG", "compat_material_rounded.frag"),
    ("RENDER_RL_MATERIAL_INNER_SHADOW_FRAG", "compat_material_inner_shadow.frag"),
    ("RENDER_RL_MATERIAL_GLASS_FRAG", "compat_material_glass.frag"),
]
out = "module yun::render;\n\n"
for index, (name, filename) in enumerate(compat):
    if index:
        out += "\n\n"
    source = (root / "src/render/shaders" / filename).read_text()
    out += f"const String {name} = {c3_string(source)};"
(gen / "rl_material_shaders.c3").write_text(out)
PY

if [[ "$mode" == "--check" ]]; then
	for source in "$tmp"/gen/*.c3; do
		name="$(basename "$source")"
		target="$root/src/render/$name"
		if [[ ! -f "$target" ]] || ! cmp -s "$source" "$target"; then
			echo "render shaders are out of date; run scripts/build-render-shaders.sh" >&2
			exit 1
		fi
	done
	shopt -s nullglob
	for target in "$root"/src/render/spv_material_*.c3; do
		name="$(basename "$target")"
		if [[ ! -f "$tmp/gen/$name" ]]; then
			echo "render shaders have stale generated file $name; run scripts/build-render-shaders.sh" >&2
			exit 1
		fi
	done
else
	rm -f "$root"/src/render/spv_material_*.c3
	for source in "$tmp"/gen/*.c3; do
		cp "$source" "$root/src/render/$(basename "$source")"
	done
fi

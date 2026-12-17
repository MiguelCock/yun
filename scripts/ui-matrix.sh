#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out=""
build=1
extra=()
for arg in "$@"; do
	case "$arg" in
		--no-build)
			build=0
			;;
		-h|--help)
			echo "usage: scripts/ui-matrix.sh <out-dir> [--no-build] [--ui-matrix-<filter>=<value>...]" >&2
			exit 0
			;;
		--ui-matrix-*)
			extra+=("$arg")
			;;
		--*)
			echo "unknown option: $arg" >&2
			exit 2
			;;
		*)
			if [[ -n "$out" ]]; then
				echo "unexpected argument: $arg" >&2
				exit 2
			fi
			out="$arg"
			;;
	esac
done
if [[ -z "$out" ]]; then
	out="$root/.yun/ui-matrix"
elif [[ "$out" != /* ]]; then
	out="$root/$out"
fi

base="$(mktemp -d)"
project="$base/matrix-fixture"
log="$base/ui-matrix.log"
trap 'rm -rf "$base"' EXIT

mkdir -p "$project/src_with_a_long_folder_name" "$project/assets" "$base/home" "$base/config"
cat > "$project/src_with_a_long_folder_name/main.c3" <<'C3'
module main;

import util;

fn void main()
{
	int sum = util::add(20, 22);
	print(sum);
}
C3
cat > "$project/src_with_a_long_folder_name/util.c3" <<'C3'
module util;

fn int add(int a, int b)
{
	return a + b;
}
C3
cat > "$project/src_with_a_long_folder_name/component_with_a_very_long_name_that_should_elide.ts" <<'TS'
import { state as use_state } from "framework";

export function VeryLongComponentName()
{
	const [value] = use_state(0);
	return value;
}
TS
cat > "$project/src_with_a_long_folder_name/README.md" <<'MD'
# Matrix fixture

Documentation card used to exercise document role styling.
MD
cat > "$project/src_with_a_long_folder_name/settings.toml" <<'TOML'
[ui]
theme = "nord"
style = "paper"
TOML
cat > "$project/src_with_a_long_folder_name/.env.local" <<'ENV'
API_TOKEN=not-a-real-token
ENV
for n in 01 02 03 04 05 06 07 08 09; do
cat > "$project/src_with_a_long_folder_name/module_${n}_with_a_deliberately_verbose_filename.c3" <<C3
module module_${n};

fn int value_${n}()
{
	return ${n};
}
C3
done
cat > "$project/root_note.md" <<'MD'
Root level note.
MD
cat > "$project/package.json" <<'JSON'
{
  "name": "matrix-fixture",
  "private": true
}
JSON
cp "$root/docs/screenshots/canvas.png" "$project/assets/preview.png"
python3 -c 'import struct,sys; w=h=64; row=bytes((0,120,255))*w; pad=(4-(w*3)%4)%4; pixels=(row+bytes(pad))*h; open(sys.argv[1],"wb").write(struct.pack("<2sIHHI",b"BM",54+len(pixels),0,0,54)+struct.pack("<IiiHHIIiiII",40,w,h,1,24,0,len(pixels),2835,2835,0,0)+pixels)' "$project/assets/wallpaper.bmp"
GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null LC_ALL=C git -C "$project" init -q
GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null LC_ALL=C git -C "$project" symbolic-ref HEAD refs/heads/main
printf '\nmodified\n' >> "$project/package.json"

if [[ "$build" -eq 1 ]]; then
	(cd "$root" && c3c build)
fi

if ! (cd "$root" && env \
	HOME="$base/home" \
	XDG_CONFIG_HOME="$base/config" \
	ENV=/dev/null \
	PS1='$ ' \
	LANG=C \
	LC_ALL=C \
	TZ=UTC \
	GIT_CONFIG_NOSYSTEM=1 \
	GIT_CONFIG_GLOBAL=/dev/null \
	LIBGL_ALWAYS_SOFTWARE=1 \
	"$root/build/yun" "$project" "--ui-matrix=$out" "${extra[@]}" >"$log" 2>&1); then
	cat "$log" >&2
	exit 1
fi

if [[ ! -s "$out/manifest.json" ]]; then
	cat "$log" >&2
	echo "missing ui matrix manifest: $out/manifest.json" >&2
	exit 1
fi

echo "ui matrix passed: $out"

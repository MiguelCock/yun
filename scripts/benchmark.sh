#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
c3c="${C3C:-c3c}"
mode="micro"
out="build/benchmark-results"
cards=200
frames=240
repeat=1
do_build=1
tmp_home=""

die()
{
	echo "scripts/benchmark.sh: $*" >&2
	exit 1
}

usage()
{
	cat <<'EOF'
usage: scripts/benchmark.sh [micro|render|all] [options]

Build and run Yun benchmarks at O2 (release-equivalent).

Modes:
  micro    Microbenchmarks from src/benchmarks.c3 (default, headless)
  render   Synthetic canvas render benchmark (needs a display or xvfb-run)
  all      Both

Options:
  --output DIR   Artifact directory (default: build/benchmark-results)
  --cards N      Render benchmark cards (default: 200)
  --frames N     Measured render frames after warmup (default: 240)
  --repeat N     Microbenchmark runs (default: 1)
  --no-build     Run existing build/benchmarkrun and build/yun
  -h, --help     Show this help

Environment:
  C3C                     C3 compiler (default: c3c)
  LIBGL_ALWAYS_SOFTWARE   Render GL mode (default: 1, software GL)
  DISPLAY                 Render display; when unset the script uses xvfb-run -a

Logs and metadata are written under --output without touching the repository
.yun data. Render mode uses a temporary HOME/XDG config.
EOF
}

while [[ $# -gt 0 ]]; do
	case "$1" in
		micro|render|all)
			mode="$1"
			shift
			;;
		--output)
			[[ $# -ge 2 ]] || die "--output requires a directory"
			out="$2"
			shift 2
			;;
		--cards)
			[[ $# -ge 2 ]] || die "--cards requires a number"
			cards="$2"
			shift 2
			;;
		--frames)
			[[ $# -ge 2 ]] || die "--frames requires a number"
			frames="$2"
			shift 2
			;;
		--repeat)
			[[ $# -ge 2 ]] || die "--repeat requires a number"
			repeat="$2"
			shift 2
			;;
		--no-build)
			do_build=0
			shift
			;;
		-h|--help)
			usage
			exit 0
			;;
		*)
			die "unknown argument: $1 (see --help)"
			;;
	esac
done

[[ "$cards" =~ ^[1-9][0-9]*$ ]] || die "--cards must be a positive integer"
[[ "$frames" =~ ^[1-9][0-9]*$ ]] || die "--frames must be a positive integer"
[[ "$repeat" =~ ^[1-9][0-9]*$ ]] || die "--repeat must be a positive integer"
command -v "$c3c" >/dev/null 2>&1 || die "C3 compiler not found: $c3c"

case "$out" in
	/*)
		;;
	*)
		out="$root/$out"
		;;
esac
case "$out" in
	"$root/.yun"|"$root/.yun/"*)
		die "refusing to write benchmark results under the repository .yun directory"
		;;
esac
mkdir -p "$out"

cleanup()
{
	if [[ -n "$tmp_home" ]]; then
		rm -rf "$tmp_home"
	fi
}
trap cleanup EXIT

write_metadata()
{
	local meta="$out/metadata-$mode.txt"
	local dirty="no"
	if [[ -n "$(git -C "$root" status --porcelain --untracked-files=no 2>/dev/null)" ]]; then
		dirty="yes"
	fi
	{
		printf 'mode=%s\n' "$mode"
		printf 'opt=O2\n'
		printf 'date_utc=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
		printf 'git_commit=%s\n' "$(git -C "$root" rev-parse HEAD)"
		printf 'git_branch=%s\n' "$(git -C "$root" rev-parse --abbrev-ref HEAD)"
		printf 'git_dirty=%s\n' "$dirty"
		printf 'c3c=%s\n' "$("$c3c" --version | head -n1)"
		printf 'uname=%s\n' "$(uname -sm)"
		printf 'cpus=%s\n' "$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo unknown)"
		if [[ "$mode" != "micro" ]]; then
			printf 'cards=%s\n' "$cards"
			printf 'frames=%s\n' "$frames"
			printf 'libgl_always_software=%s\n' "${LIBGL_ALWAYS_SOFTWARE:-1}"
		fi
		if [[ "$mode" != "render" ]]; then
			printf 'micro_repeat=%s\n' "$repeat"
		fi
	} > "$meta"
}

filter_micro()
{
	python3 - "$1" <<'PY'
import re
import sys
from pathlib import Path

ansi = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")
data = Path(sys.argv[1]).read_text(encoding="utf-8", errors="replace")
for line in ansi.sub("", data).replace("\r", "\n").splitlines():
    line = line.rstrip()
    if not line:
        continue
    if "BENCHMARKS" in line or "benchmarks run" in line or ("avg," in line and "iters in" in line):
        print(line)
PY
}

filter_render()
{
	python3 - "$1" <<'PY'
import re
import sys
from pathlib import Path

ansi = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")
data = Path(sys.argv[1]).read_text(encoding="utf-8", errors="replace")
for line in ansi.sub("", data).replace("\r", "\n").splitlines():
    line = line.rstrip()
    if "benchmark:" in line:
        print(line)
PY
}

run_micro()
{
	local raw="$out/micro-O2-raw.log"
	local log="$out/micro-O2.log"
	local binary="$root/build/benchmarkrun"
	rm -f "$out"/micro-O2-run*-raw.log
	: > "$raw"
	: > "$log"
	printf 'microbenchmarks: O2, %d run(s)\n' "$repeat" | tee -a "$log"
	if [[ "$do_build" -eq 1 ]]; then
		printf 'building: %s benchmark -O2 --suppress-run\n' "$c3c" | tee -a "$log"
		if ! "$c3c" benchmark -O2 --suppress-run >>"$raw" 2>&1; then
			cat "$raw" >&2
			die "microbenchmark build failed"
		fi
	fi
	[[ -x "$binary" ]] || die "missing benchmark binary: $binary (run without --no-build)"
	local i
	for ((i = 1; i <= repeat; i++)); do
		local run_raw="$out/micro-O2-run$i-raw.log"
		printf '\nmicrobenchmark run %d/%d\n' "$i" "$repeat" | tee -a "$log"
		if ! "$binary" >"$run_raw" 2>&1; then
			cat "$run_raw" >&2
			die "microbenchmark run $i failed"
		fi
		cat "$run_raw" >>"$raw"
		filter_micro "$run_raw" | tee -a "$log"
	done
	local summaries
	summaries="$(grep -cE '^[0-9]+ benchmarks? run\.$' "$log" || true)"
	[[ "$summaries" -ge "$repeat" ]] || die "microbenchmark output is missing a 'benchmarks run' summary"
	if grep -qE '^0 benchmarks? run\.$' "$log"; then
		die "microbenchmark run executed no benchmarks"
	fi
	printf '\nmicrobenchmark results: %s\n' "$log"
}

run_render()
{
	local raw="$out/render-O2-$cards-raw.log"
	local log="$out/render-O2-$cards.log"
	local binary="$root/build/yun"
	rm -f "$raw" "$log"
	: > "$raw"
	: > "$log"
	printf 'render benchmark: O2, %d cards, %d frames\n' "$cards" "$frames" | tee -a "$log"
	if [[ "$do_build" -eq 1 ]]; then
		printf 'building: %s build -O2\n' "$c3c" | tee -a "$log"
		if ! "$c3c" build -O2 >>"$raw" 2>&1; then
			cat "$raw" >&2
			die "render benchmark build failed"
		fi
	fi
	[[ -x "$binary" ]] || die "missing render binary: $binary (run without --no-build)"

	local runner=("$binary" "--benchmark=$cards" "--benchmark-frames=$frames")
	if [[ -z "${DISPLAY:-}" ]]; then
		if command -v xvfb-run >/dev/null 2>&1; then
			runner=(xvfb-run -a "${runner[@]}")
		else
			die "no DISPLAY and xvfb-run not found (install Xvfb or run with a display)"
		fi
	fi

	tmp_home="$(mktemp -d)"
	mkdir -p "$tmp_home/.config" "$tmp_home/.local/share"
	local rc=0
	(
		cd "$root"
		env \
			HOME="$tmp_home" \
			XDG_CONFIG_HOME="$tmp_home/.config" \
			XDG_DATA_HOME="$tmp_home/.local/share" \
			LANG=C \
			LC_ALL=C \
			LIBGL_ALWAYS_SOFTWARE="${LIBGL_ALWAYS_SOFTWARE:-1}" \
			"${runner[@]}"
	) >"$raw" 2>&1 || rc=$?
	if [[ "$rc" -ne 0 ]]; then
		cat "$raw" >&2
		die "render benchmark exited with status $rc"
	fi
	filter_render "$raw" | tee -a "$log"
	if ! grep -qE '^benchmark: [0-9]+ cards \| [0-9]+ folders \| [0-9]+ frames \| avg [0-9.]+ ms ' "$log"; then
		cat "$raw" >&2
		die "render benchmark did not report a result (project open or benchmark aborted)"
	fi
	printf '\nrender benchmark results: %s\n' "$log"
}

write_metadata
case "$mode" in
	micro)
		run_micro
		;;
	render)
		run_render
		;;
	all)
		run_micro
		run_render
		;;
esac

printf '\nartifacts: %s\n' "$out"

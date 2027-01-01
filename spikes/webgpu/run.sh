#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$root"

if ! command -v c3c >/dev/null 2>&1; then
	echo "webgpu spike: SKIPPED: c3c not found"
	exit 0
fi

lib_dir="${WGPU_NATIVE_LIB_DIR:-}"
version="${WGPU_NATIVE_VERSION:-}"
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists wgpu-native; then
	if [ -z "$lib_dir" ]; then
		lib_dir="$(pkg-config --variable=libdir wgpu-native)"
	fi
	if [ -z "$version" ]; then
		version="$(pkg-config --modversion wgpu-native)"
	fi
fi
if [ -z "$lib_dir" ]; then
	for dir in /usr/lib /usr/local/lib /usr/lib/x86_64-linux-gnu; do
		if [ -e "$dir/libwgpu_native.so" ] || [ -e "$dir/libwgpu_native.a" ]; then
			lib_dir="$dir"
			break
		fi
	done
fi
if [ -z "$lib_dir" ] || { [ ! -e "$lib_dir/libwgpu_native.so" ] && [ ! -e "$lib_dir/libwgpu_native.a" ]; }; then
	echo "webgpu spike: SKIPPED: wgpu-native library not found (install wgpu-native 29.x or set WGPU_NATIVE_LIB_DIR)"
	exit 0
fi
case "$version" in
	29.*) ;;
	"")
		echo "webgpu spike: warning: wgpu-native version not reported; bindings are pinned to the 29.x ABI"
		;;
	*)
		echo "webgpu spike: SKIPPED: unsupported wgpu-native version $version (bindings pinned to 29.x ABI)"
		exit 0
		;;
esac

out_dir="build/webgpu-spike"
bin="$out_dir/webgpu_spike"
mkdir -p "$out_dir"

sources=(
	src/render/model.c3
	src/render/draw.c3
	src/render/backend.c3
	src/render/resources.c3
	src/render/target_api.c3
	spikes/webgpu/bindings_types.c3
	spikes/webgpu/bindings_structs.c3
	spikes/webgpu/bindings_api.c3
	spikes/webgpu/wgpu_state.c3
	spikes/webgpu/wgpu_pipelines.c3
	spikes/webgpu/wgpu_readback.c3
	spikes/webgpu/wgpu_resources.c3
	spikes/webgpu/wgpu_targets.c3
	spikes/webgpu/wgpu_draw.c3
	spikes/webgpu/wgpu_backend.c3
	spikes/webgpu/main.c3
)

c3c compile -O2 "${sources[@]}" -L "$lib_dir" -l wgpu_native -o "$bin"

set +e
"$bin" "$@"
status=$?
set -e
if [ "$status" -eq 77 ]; then
	echo "webgpu spike: SKIPPED: no usable WebGPU adapter or driver"
	exit 0
fi
exit "$status"

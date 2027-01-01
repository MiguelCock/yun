#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$root"

if ! command -v c3c >/dev/null 2>&1; then
	echo "webgpu spike: SKIPPED: c3c not found"
	exit 0
fi

canon_dir() {
	if [ -d "$1" ]; then
		(cd "$1" && pwd -P)
	else
		printf '%s' "$1"
	fi
}

custom_lib_dir="${WGPU_NATIVE_LIB_DIR:-}"
version="${WGPU_NATIVE_VERSION:-}"
pkg_lib_dir=""
pkg_version=""
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists wgpu-native; then
	pkg_lib_dir="$(pkg-config --variable=libdir wgpu-native)"
	pkg_version="$(pkg-config --modversion wgpu-native)"
fi

lib_dir=""
if [ -n "$custom_lib_dir" ]; then
	if [ ! -d "$custom_lib_dir" ]; then
		echo "webgpu spike: SKIPPED: WGPU_NATIVE_LIB_DIR does not exist: $custom_lib_dir"
		exit 0
	fi
	lib_dir="$(canon_dir "$custom_lib_dir")"
	if [ -z "$version" ]; then
		if [ -n "$pkg_lib_dir" ] && [ "$(canon_dir "$pkg_lib_dir")" = "$lib_dir" ]; then
			version="$pkg_version"
		else
			echo "webgpu spike: SKIPPED: custom WGPU_NATIVE_LIB_DIR=$lib_dir has no matching pkg-config metadata; set WGPU_NATIVE_VERSION=29.x"
			exit 0
		fi
	fi
elif [ -n "$pkg_lib_dir" ]; then
	lib_dir="$(canon_dir "$pkg_lib_dir")"
	if [ -z "$version" ]; then
		version="$pkg_version"
	fi
else
	for dir in /usr/lib /usr/local/lib /usr/lib/x86_64-linux-gnu; do
		if [ -e "$dir/libwgpu_native.so" ] || [ -e "$dir/libwgpu_native.a" ]; then
			lib_dir="$(canon_dir "$dir")"
			break
		fi
	done
	if [ -n "$lib_dir" ] && [ -z "$version" ]; then
		echo "webgpu spike: SKIPPED: cannot determine wgpu-native version for $lib_dir without pkg-config; set WGPU_NATIVE_VERSION=29.x"
		exit 0
	fi
fi

if [ -z "$lib_dir" ] || { [ ! -e "$lib_dir/libwgpu_native.so" ] && [ ! -e "$lib_dir/libwgpu_native.a" ]; }; then
	echo "webgpu spike: SKIPPED: wgpu-native library not found (install wgpu-native 29.x or set WGPU_NATIVE_LIB_DIR)"
	exit 0
fi
case "$version" in
	29.*) ;;
	"")
		echo "webgpu spike: SKIPPED: wgpu-native version unknown; set WGPU_NATIVE_VERSION=29.x"
		exit 0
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
	spikes/webgpu/tests.c3
)

c3c compile -O2 "${sources[@]}" -L "$lib_dir" -l wgpu_native -z "-Wl,-rpath,$lib_dir" -o "$bin"

set +e
LD_LIBRARY_PATH="$lib_dir${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" "$bin" "$@"
status=$?
set -e
if [ "$status" -eq 77 ]; then
	echo "webgpu spike: SKIPPED: no usable WebGPU adapter or driver"
	exit 0
fi
exit "$status"

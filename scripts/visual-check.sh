#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out=""
update_golden=0
for arg in "$@"; do
	case "$arg" in
		--update-golden)
			update_golden=1
			;;
		-h|--help)
			echo "usage: scripts/visual-check.sh [out-dir] [--update-golden]" >&2
			exit 0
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
	out="$root/.yun/visual-out"
elif [[ "$out" != /* ]]; then
	out="$root/$out"
fi
golden="$root/test/visual/golden/linux-x64"

base="$(mktemp -d)"
project="$base/visual-fixture"
log="$base/visual-suite.log"
trap 'rm -rf "$base"' EXIT

mkdir -p "$project/src" "$base/home" "$base/config"
cat > "$project/src/util.c3" <<'C3'
module util;

fn int add(int a, int b)
{
	return a + b;
}
C3
cat > "$project/src/demo.c3" <<'C3'
module demo;

import std::io;
import util;

fn void hello()
{
	io::printn("hello");
	io::printn("sum %d", util::add(1, 2));
}
C3
cat > "$project/arrow_util.c3" <<'C3'
module arrow_util;

fn int answer()
{
	return 42;
}
C3
cat > "$project/arrow_main.c3" <<'C3'
module arrow_main;

import arrow_util;

fn int use_answer()
{
	return arrow_util::answer();
}
C3
cat > "$project/src/web.ts" <<'TS'
import { useEffect, useState as state } from "react";

export function useCounter()
{
	const [count] = state(0);
	useEffect(() => {}, []);
	return count;
}
TS
cat > "$project/README.md" <<'MD'
# Visual fixture

This project exists only for deterministic UI screenshots.
MD
printf '{\n  "name": "visual-fixture"\n}\n' > "$project/package.json"
cp "$root/docs/screenshots/canvas.png" "$project/preview.png"
python3 -c 'import struct,sys; w=h=64; row=bytes((0,120,255))*w; pad=(4-(w*3)%4)%4; pixels=(row+bytes(pad))*h; open(sys.argv[1],"wb").write(struct.pack("<2sIHHI",b"BM",54+len(pixels),0,0,54)+struct.pack("<IiiHHIIiiII",40,w,h,1,24,0,len(pixels),2835,2835,0,0)+pixels)' "$project/wallpaper.bmp"
GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null LC_ALL=C git -C "$project" init -q
GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null LC_ALL=C git -C "$project" symbolic-ref HEAD refs/heads/main

(cd "$root" && c3c build)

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
	"$root/build/yun" "$project" --visual-suite="$out" >"$log" 2>&1); then
	cat "$log" >&2
	exit 1
fi

mkdir -p "$base/input-home" "$base/input-config"
cp -R "$root/test/input/find_replace_fixture" "$base/topbar-fixture"
if ! (cd "$root" && env \
	HOME="$base/input-home" \
	XDG_CONFIG_HOME="$base/input-config" \
	ENV=/dev/null \
	PS1='$ ' \
	LANG=C \
	LC_ALL=C \
	TZ=UTC \
	GIT_CONFIG_NOSYSTEM=1 \
	GIT_CONFIG_GLOBAL=/dev/null \
	LIBGL_ALWAYS_SOFTWARE=1 \
	"$root/build/yun" "$base/topbar-fixture" \
		--input-script="$root/test/input/topbar.input" \
		--input-script-out="$base/topbar-input-out" >"$base/topbar-input.log" 2>&1); then
	cat "$base/topbar-input.log" >&2
	exit 1
fi

mkdir -p "$base/semantics-home" "$base/semantics-config"
cp -R "$root/test/input/find_replace_fixture" "$base/semantics-fixture"
if ! (cd "$root" && env \
	HOME="$base/semantics-home" \
	XDG_CONFIG_HOME="$base/semantics-config" \
	ENV=/dev/null \
	PS1='$ ' \
	LANG=C \
	LC_ALL=C \
	TZ=UTC \
	GIT_CONFIG_NOSYSTEM=1 \
	GIT_CONFIG_GLOBAL=/dev/null \
	LIBGL_ALWAYS_SOFTWARE=1 \
	"$root/build/yun" "$base/semantics-fixture" \
		--input-script="$root/test/input/semantics.input" \
		--input-script-out="$base/semantics-input-out" >"$base/semantics-input.log" 2>&1); then
	cat "$base/semantics-input.log" >&2
	exit 1
fi
if [[ ! -s "$base/semantics-input-out/snapshots/semantics-settings.semantic.json" \
	|| ! -s "$base/semantics-input-out/snapshots/semantics-keyboard.semantic.json" ]]; then
	cat "$base/semantics-input.log" >&2
	echo "missing semantics.input semantic snapshot sidecars" >&2
	exit 1
fi

mkdir -p "$base/dump-home" "$base/dump-config"
if ! (cd "$root" && env \
	HOME="$base/dump-home" \
	XDG_CONFIG_HOME="$base/dump-config" \
	ENV=/dev/null \
	PS1='$ ' \
	LANG=C \
	LC_ALL=C \
	TZ=UTC \
	GIT_CONFIG_NOSYSTEM=1 \
	GIT_CONFIG_GLOBAL=/dev/null \
	LIBGL_ALWAYS_SOFTWARE=1 \
	"$root/build/yun" "$project" \
		--selftest \
		--semantic-dump="$base/semantic-dump.json" >"$base/semantic-dump.log" 2>&1); then
	cat "$base/semantic-dump.log" >&2
	exit 1
fi
python3 - "$base/semantic-dump.json" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    data = json.loads(path.read_text(encoding="utf-8"))
except (OSError, json.JSONDecodeError) as exc:
    print(f"invalid --semantic-dump output: {exc}", file=sys.stderr)
    raise SystemExit(1)
if not isinstance(data, dict) or "platform" not in data or "status" not in data:
    print("--semantic-dump output missing platform/status", file=sys.stderr)
    raise SystemExit(1)
tree = data.get("tree")
if not isinstance(tree, dict) or not isinstance(tree.get("nodes"), list):
    print("--semantic-dump output missing semantic tree nodes", file=sys.stderr)
    raise SystemExit(1)
PY

expected=(
	canvas
	settings
	connections
	source-control
	console
	problems
	search
	symbols
	connections-details
	palette
	browser
	topbar-bottom
	topbar-left
	topbar-right
	topbar-labels
	terminal
	vim
	notifications
	imports
	imports-far
	skin
	image-picker
	wallpaper
	grid-dots
	grid-crosses
	grid-diamonds
	style-paper
	style-blueprint
	panel-paper
	panel-blueprint
	style-terminal
	panel-terminal
	style-paper-light
	style-blueprint-light
	style-terminal-light
	panel-paper-light
	folder-far
	focus-backdrop
	menu-image
	palette-image
	card-surfaces
	minimap-zoom
	arrows-closed
	closed-cards
	grid-custom
	grid-custom-dots
	focus-git-panel
	focus-connections
	camera-free
	multi-select
	findbar-panned
	findbar-replaced
	console-shell
	ai-ghost
	ai-chat-streaming
	ai-permission
	ai-diff-preview
	ai-slash-menu
	ai-context-menu
	ai-focus-resize
	ai-model-picker
	ai-rich-transcript
	color-tags
	explorer
	folded-code
	arrows-overlay
	theme-dropdown
	far-zoom-icons
	editing-ring-clip
	update-notice
	ai-resume-chooser
	ai-transcript-selection
	interaction-menu
	interaction-menu-light
	interaction-palette-disabled
	interaction-palette-empty
	interaction-scale-125
	interaction-hover
	interaction-drag
	ai-transcript-selection-light
	component-states
	topbar-hover
	topbar-focus
	topbar-pressed
	topbar-selected
	topbar-rail-hover
	glass-panel
	glass-overlay
	glass-panel-light
	glass-fallback
	glass-liquid
	glass-skin-dpi
)

for name in "${expected[@]}"; do
	if [[ ! -s "$out/$name.png" ]]; then
		cat "$log" >&2
		echo "missing visual state: $name.png" >&2
		exit 1
	fi
done

python3 - "$out" "${expected[@]}" <<'PY'
import json
import math
import struct
import sys
from pathlib import Path

out = Path(sys.argv[1])
expected = sys.argv[2:]
failed = False
manifest_path = out / "manifest.json"
try:
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
except (OSError, json.JSONDecodeError) as exc:
    print(f"invalid visual manifest: {exc}", file=sys.stderr)
    raise SystemExit(1)
states = manifest.get("states", [])
names = [state.get("name") for state in states if isinstance(state, dict)]
if names != expected:
    print(f"manifest states mismatch: expected {expected}, got {names}", file=sys.stderr)
    failed = True
for idx, state in enumerate(states):
    if not isinstance(state, dict):
        print(f"invalid manifest state entry at {idx}", file=sys.stderr)
        failed = True
        continue
    if state.get("index") != idx:
        print(f"manifest state index mismatch for {state.get('name')!r}: {state.get('index')!r}", file=sys.stderr)
        failed = True
    name = state.get("name")
    if isinstance(name, str):
        if state.get("image") != f"{name}.png":
            print(f"manifest image mismatch for {name}: {state.get('image')!r}", file=sys.stderr)
            failed = True
        if state.get("snapshot") != f"snapshots/{name}.json":
            print(f"manifest snapshot mismatch for {name}: {state.get('snapshot')!r}", file=sys.stderr)
            failed = True
window = manifest.get("window", {})
width = window.get("width")
height = window.get("height")
if not isinstance(width, int) or not isinstance(height, int) or width <= 0 or height <= 0:
    print(f"invalid manifest window: {window!r}", file=sys.stderr)
    failed = True
required_snapshot_keys = (
    "name",
    "index",
    "theme",
    "ui_scale",
    "reduced_motion",
    "interaction",
    "selection",
    "scroll",
    "clipboard",
    "last_notification",
)
required_interaction_keys = (
    "pointer_valid",
    "pointer_x",
    "pointer_y",
    "focused_widget",
    "hovered_widget",
    "pressed_widget",
    "captured_widget",
    "press_origin_widget",
    "pointer_consumed",
    "focus_scope",
    "clip_active",
    "clip_x",
    "clip_y",
    "clip_width",
    "clip_height",
    "layer_depth",
    "target_count",
)
required_selection_keys = ("anchor", "cursor", "start", "end", "text")
required_scroll_keys = (
    "palette",
    "palette_selected",
    "menu_selected",
    "menu_selected_enabled",
    "settings_px",
    "settings_selected",
)

def is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)

def is_int(value):
    return isinstance(value, int) and not isinstance(value, bool)

for idx, name in enumerate(expected):
    path = out / f"{name}.png"
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n" or len(data) < 24:
        print(f"not a PNG: {path}", file=sys.stderr)
        failed = True
        continue
    png_width, png_height = struct.unpack(">II", data[16:24])
    if png_width <= 0 or png_height <= 0:
        print(f"invalid dimensions: {path} {png_width}x{png_height}", file=sys.stderr)
        failed = True
    elif (png_width, png_height) != (width, height):
        print(
            f"dimension mismatch: {path} {png_width}x{png_height} != manifest {width}x{height}",
            file=sys.stderr,
        )
        failed = True
    else:
        print(f"{name}: {png_width}x{png_height}")
    snapshot_path = out / "snapshots" / f"{name}.json"
    try:
        snapshot = json.loads(snapshot_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"invalid visual snapshot {snapshot_path}: {exc}", file=sys.stderr)
        failed = True
        continue
    if not isinstance(snapshot, dict):
        print(f"snapshot root is not an object: {snapshot_path}", file=sys.stderr)
        failed = True
        continue
    missing = [key for key in required_snapshot_keys if key not in snapshot]
    if missing:
        print(f"snapshot {snapshot_path} missing keys: {missing}", file=sys.stderr)
        failed = True
    if snapshot.get("name") != name or snapshot.get("index") != idx:
        print(f"snapshot identity mismatch: {snapshot_path}", file=sys.stderr)
        failed = True
    ui_scale = snapshot.get("ui_scale")
    if not is_number(ui_scale) or not (0.5 <= ui_scale <= 2.0):
        print(f"invalid snapshot ui_scale: {ui_scale!r} ({snapshot_path})", file=sys.stderr)
        failed = True
    reduced_motion = snapshot.get("reduced_motion")
    expected_reduced = name != "glass-liquid"
    if not isinstance(reduced_motion, bool) or reduced_motion != expected_reduced:
        print(f"visual snapshot must report reduced_motion={str(expected_reduced).lower()}: {reduced_motion!r} ({snapshot_path})", file=sys.stderr)
        failed = True
    if not isinstance(snapshot.get("clipboard"), str) or not isinstance(snapshot.get("last_notification"), str):
        print(f"snapshot clipboard/last_notification must be strings: {snapshot_path}", file=sys.stderr)
        failed = True
    interaction = snapshot.get("interaction")
    if not isinstance(interaction, dict):
        print(f"snapshot missing interaction object: {snapshot_path}", file=sys.stderr)
        failed = True
    else:
        missing = [key for key in required_interaction_keys if key not in interaction]
        if missing:
            print(f"snapshot interaction missing keys: {missing} ({snapshot_path})", file=sys.stderr)
            failed = True
        for key in ("pointer_valid", "pointer_consumed", "focus_scope", "clip_active"):
            if not isinstance(interaction.get(key), bool):
                print(f"snapshot interaction {key} must be bool: {snapshot_path}", file=sys.stderr)
                failed = True
        for key in ("focused_widget", "hovered_widget", "pressed_widget", "captured_widget", "press_origin_widget"):
            if not isinstance(interaction.get(key), str):
                print(f"snapshot interaction {key} must be string: {snapshot_path}", file=sys.stderr)
                failed = True
        for key in ("pointer_x", "pointer_y", "clip_x", "clip_y", "clip_width", "clip_height"):
            if not is_number(interaction.get(key)):
                print(f"snapshot interaction {key} must be a finite number: {snapshot_path}", file=sys.stderr)
                failed = True
        for key in ("layer_depth", "target_count"):
            value = interaction.get(key)
            if not is_int(value) or value < 0:
                print(f"snapshot interaction {key} must be a non-negative integer: {snapshot_path}", file=sys.stderr)
                failed = True
        if is_number(interaction.get("clip_width")) and interaction.get("clip_width") < 0:
            print(f"snapshot interaction clip_width must be non-negative: {snapshot_path}", file=sys.stderr)
            failed = True
        if is_number(interaction.get("clip_height")) and interaction.get("clip_height") < 0:
            print(f"snapshot interaction clip_height must be non-negative: {snapshot_path}", file=sys.stderr)
            failed = True
    selection = snapshot.get("selection")
    if not isinstance(selection, dict):
        print(f"snapshot missing selection object: {snapshot_path}", file=sys.stderr)
        failed = True
    else:
        missing = [key for key in required_selection_keys if key not in selection]
        if missing:
            print(f"snapshot selection missing keys: {missing} ({snapshot_path})", file=sys.stderr)
            failed = True
        for key in ("anchor", "cursor", "start", "end"):
            value = selection.get(key)
            if not is_int(value) or value < 0:
                print(f"snapshot selection {key} must be a non-negative integer: {snapshot_path}", file=sys.stderr)
                failed = True
        if not isinstance(selection.get("text"), str):
            print(f"snapshot selection text must be a string: {snapshot_path}", file=sys.stderr)
            failed = True
        if is_int(selection.get("start")) and is_int(selection.get("end")) and selection.get("start") > selection.get("end"):
            print(f"snapshot selection start > end: {snapshot_path}", file=sys.stderr)
            failed = True
    scroll = snapshot.get("scroll")
    if not isinstance(scroll, dict):
        print(f"snapshot missing scroll object: {snapshot_path}", file=sys.stderr)
        failed = True
    else:
        missing = [key for key in required_scroll_keys if key not in scroll]
        if missing:
            print(f"snapshot scroll missing keys: {missing} ({snapshot_path})", file=sys.stderr)
            failed = True
        for key in ("palette", "palette_selected", "menu_selected", "settings_px", "settings_selected"):
            if not is_int(scroll.get(key)):
                print(f"snapshot scroll {key} must be an integer: {snapshot_path}", file=sys.stderr)
                failed = True
        if not isinstance(scroll.get("menu_selected_enabled"), bool):
            print(f"snapshot scroll menu_selected_enabled must be bool: {snapshot_path}", file=sys.stderr)
            failed = True
def snapshot_named(name):
    return json.loads((out / "snapshots" / f"{name}.json").read_text(encoding="utf-8"))

hover_interaction = snapshot_named("interaction-hover").get("interaction", {})
if not isinstance(hover_interaction, dict) or hover_interaction.get("hovered_widget") != "ai.close":
    print(f"interaction-hover must record hovered_widget ai.close, got {hover_interaction!r}", file=sys.stderr)
    failed = True
scale_interaction = snapshot_named("interaction-scale-125").get("interaction", {})
if not isinstance(scale_interaction, dict):
    failed = True
else:
    if scale_interaction.get("clip_active") is not True or scale_interaction.get("layer_depth", 0) < 1:
        print(f"interaction-scale-125 must record active clip/layer: {scale_interaction!r}", file=sys.stderr)
        failed = True
    if scale_interaction.get("hovered_widget") != "palette.row.0":
        print(f"interaction-scale-125 must record palette row hover: {scale_interaction!r}", file=sys.stderr)
        failed = True
    if scale_interaction.get("focused_widget") != "palette.field":
        print(f"interaction-scale-125 must record palette field focus: {scale_interaction!r}", file=sys.stderr)
        failed = True
menu_interaction = snapshot_named("interaction-menu").get("interaction", {})
if not isinstance(menu_interaction, dict) or menu_interaction.get("layer_depth", 0) < 1:
    print(f"interaction-menu must record peak layer depth: {menu_interaction!r}", file=sys.stderr)
    failed = True
drag_interaction = snapshot_named("interaction-drag").get("interaction", {})
if not isinstance(drag_interaction, dict):
    failed = True
else:
    widget_fields = (
        "focused_widget",
        "pressed_widget",
        "captured_widget",
        "press_origin_widget",
    )
    for key in widget_fields:
        value = drag_interaction.get(key)
        if not isinstance(value, str) or not value.startswith("canvas.card."):
            print(f"interaction-drag must record real {key}, got {value!r}", file=sys.stderr)
            failed = True
    if drag_interaction.get("pointer_consumed") is not True:
        print(f"interaction-drag must record consumed pointer: {drag_interaction!r}", file=sys.stderr)
        failed = True
    if drag_interaction.get("clip_active") is not True or drag_interaction.get("layer_depth", 0) < 1:
        print(f"interaction-drag must record active clip/layer: {drag_interaction!r}", file=sys.stderr)
        failed = True
component_interaction = snapshot_named("component-states").get("interaction", {})
if not isinstance(component_interaction, dict) or component_interaction.get("target_count", 0) < 1:
    print(f"component-states must record semantic target registration: {component_interaction!r}", file=sys.stderr)
    failed = True
topbar_hover = snapshot_named("topbar-hover")
if topbar_hover.get("interaction", {}).get("hovered_widget") != "topbar.action.7":
    print(f"topbar-hover must record hovered_widget topbar.action.7: {topbar_hover.get('interaction')!r}", file=sys.stderr)
    failed = True
topbar_focus = snapshot_named("topbar-focus")
if topbar_focus.get("ui_mode") != "topbar" or topbar_focus.get("interaction", {}).get("focused_widget") != "topbar.action.1":
    print(f"topbar-focus must record topbar action focus: {topbar_focus.get('interaction')!r}", file=sys.stderr)
    failed = True
topbar_pressed = snapshot_named("topbar-pressed")
if topbar_pressed.get("interaction", {}).get("pressed_widget") != "topbar.action.2":
    print(f"topbar-pressed must record pressed_widget topbar.action.2: {topbar_pressed.get('interaction')!r}", file=sys.stderr)
    failed = True
topbar_selected = snapshot_named("topbar-selected")
if topbar_selected.get("theme") != "yun_light" or topbar_selected.get("interaction", {}).get("focused_widget") != "topbar.action.7" or topbar_selected.get("features", {}).get("explorer_open") is not True or topbar_selected.get("interaction", {}).get("focus_scope") is not True:
    print(f"topbar-selected must record light active+focus topbar state: {topbar_selected.get('interaction')!r} features={topbar_selected.get('features')!r}", file=sys.stderr)
    failed = True
topbar_rail = snapshot_named("topbar-rail-hover")
if topbar_rail.get("topbar_position") != "left" or topbar_rail.get("interaction", {}).get("hovered_widget") != "topbar.action.7":
    print(f"topbar-rail-hover must record left rail hover: {topbar_rail.get('interaction')!r}", file=sys.stderr)
    failed = True
for glass_name in ("glass-panel", "glass-overlay", "glass-panel-light", "glass-skin-dpi"):
    glass = snapshot_named(glass_name).get("glass")
    if not isinstance(glass, dict):
        print(f"{glass_name} must record a glass snapshot object", file=sys.stderr)
        failed = True
        continue
    if glass.get("configured") != "frosted" or glass.get("effective") != "frosted" or glass.get("reason") != "":
        print(f"{glass_name} must record effective frosted glass: {glass!r}", file=sys.stderr)
        failed = True
    if glass.get("supported") is not True or glass.get("frame_captures", 0) < 1 or glass.get("surfaces_drawn", 0) < 1 or glass.get("shader_failures") != 0 or glass.get("budget_rejections") != 0:
        print(f"{glass_name} must record active bounded glass drawing: {glass!r}", file=sys.stderr)
        failed = True
glass_light = snapshot_named("glass-panel-light")
if glass_light.get("theme") != "yun_light":
    print(f"glass-panel-light must use yun_light theme: {glass_light.get('theme')!r}", file=sys.stderr)
    failed = True
glass_skin = snapshot_named("glass-skin-dpi")
if glass_skin.get("ui_scale") != 1.25 or glass_skin.get("skin", {}).get("surface_images", {}).get("panel") is not True:
    print(f"glass-skin-dpi must record 125% scale and panel skin image: {glass_skin.get('ui_scale')!r} {glass_skin.get('skin')!r}", file=sys.stderr)
    failed = True
glass_fallback = snapshot_named("glass-fallback")
if glass_fallback.get("theme") != "yun_dark":
    print(f"glass-fallback must use yun_dark theme: {glass_fallback.get('theme')!r}", file=sys.stderr)
    failed = True
glass_object = glass_fallback.get("glass")
if not isinstance(glass_object, dict):
    print("glass-fallback must record a glass snapshot object", file=sys.stderr)
    failed = True
elif (
    glass_object.get("configured") != "liquid"
    or glass_object.get("effective") != "off"
    or glass_object.get("reason") != "reduced_motion"
    or glass_object.get("surfaces_drawn") != 0
    or glass_object.get("frame_captures") != 0
    or glass_object.get("fallbacks", 0) < 1
):
    print(f"glass-fallback must record counted reduced-motion fallback: {glass_object!r}", file=sys.stderr)
    failed = True
glass_liquid = snapshot_named("glass-liquid")
if glass_liquid.get("reduced_motion") is not False:
    print(f"glass-liquid must record non-reduced-motion capture: {glass_liquid.get('reduced_motion')!r}", file=sys.stderr)
    failed = True
glass_liquid_object = glass_liquid.get("glass")
if not isinstance(glass_liquid_object, dict):
    print("glass-liquid must record a glass snapshot object", file=sys.stderr)
    failed = True
elif (
    glass_liquid_object.get("configured") != "liquid"
    or glass_liquid_object.get("effective") != "liquid"
    or glass_liquid_object.get("reason") != ""
    or glass_liquid_object.get("supported") is not True
    or glass_liquid_object.get("surface_texture_size", 0) != 128
    or glass_liquid_object.get("frame_captures", 0) < 1
    or glass_liquid_object.get("surfaces_drawn", 0) < 1
    or glass_liquid_object.get("shader_failures") != 0
    or glass_liquid_object.get("budget_rejections") != 0
):
    print(f"glass-liquid must record active liquid glass: {glass_liquid_object!r}", file=sys.stderr)
    failed = True
if failed:
    raise SystemExit(1)
PY

if [[ "$update_golden" -eq 1 ]]; then
	python3 "$root/scripts/visual-compare.py" update --golden "$golden" --actual "$out"
	echo "visual goldens updated: $golden"
elif [[ ! -d "$golden" ]]; then
	echo "missing visual golden directory: $golden (run scripts/visual-check.sh --update-golden)" >&2
	exit 1
else
	python3 "$root/scripts/visual-compare.py" compare --golden "$golden" --actual "$out"
fi

echo "visual suite passed: $out"

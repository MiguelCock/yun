# Rendering backend decision and migration plan

Status: #626 decision spike complete; #627 M1a boundary slice landed in #684,
the runtime-loaded Vulkan offscreen slice landed in #686, the `std::gfx`
Vulkan window/swapchain/presentation slice landed in #688, the M2a
backend-neutral resources slice (buffers, textures, samplers, render targets,
image/GIF upload seam, and textured-quad rendering) landed in #690, the
#628 WebGPU feasibility gate completed as **keep as research** (isolated
archived prototype under `spikes/webgpu/`; no production dependency or
`--renderer=webgpu` path), the M2b font atlas/backend-neutral text draw
slice landed in #691, the M2c shared clip stack and built-in material slice
landed in #692, the M3a backend-neutral 2D primitive API and adapters landed
in #714, the M3b core workspace draw migration landed in #715, and the opt-in
glass/backdrop material slice landed in #629. `src/render/` now contains
backend-neutral core types,
runtime selection, shared clip/transform stacks, draw-list/text/material/
primitive recording and CPU geometry tessellation, `NULL_TEST`, the
raylib/OpenGL compatibility adapter (including resource, clip, text, material,
and primitive mapping), offline SPIR-V and compatibility GLSL shaders, a
Vulkan offscreen RGBA8 target with pixel readback, resource-backed
Vulkan/OpenGL render targets with resize and readback, textured-quad,
triangle/line, material/glass, and alpha-blended text pipelines, the bounded
glass backdrop primitive used by shared UI surfaces, and a thin
`std::gfx` window adapter plus Vulkan swapchain/presentation path with an
isolated windowed smoke mode. Production draw and window ownership are still
raylib/OpenGL. Core workspace drawing (background/grid, imports, folders,
cards, editor, minimap, mods, workspace font/text, icons, and card/folder/style
shapes) records through the `yun::render` workspace context added in #715.
UI panels/overlays/chrome, skin wallpapers/shaders, markdown preview,
findbar/Vim bar, minimap panel chrome when a `MINIMAP` skin surface is ready,
and #676 selectable text keep the raylib/legacy bridge until #716/later slices.
#629 adds opt-in glass materials through `ui::surface`/`panel` (`app.glass`,
default `off`) and the `GLASS_BACKDROP` draw-list material plus OpenGL
compatibility backdrop capture; cards/folders, windowed Vulkan production
backdrop capture, and full UI migration remain follow-ups. Full window/input/
DPI migration and production UI migration remain planned for later #627
slices; interface sketches below show the target shape. Parity gates and
follow-up slices are tracked under #621, #627, and #629; the #628 WebGPU gate
is recorded below as research-only. #715 migrates core workspace draw paths to
the shared workspace recording context while preserving the OpenGL/raylib
default and the unchanged pre-existing 86-state visual baseline (92 states
after #629's six opt-in glass states; the original 86 remain unchanged).

## Decision

Yun keeps raylib 6 / OpenGL as the current production renderer and adds a
**Vulkan-first backend behind a backend-neutral `yun::render` renderer boundary
and C3's `std::gfx` platform layer**, with the existing raylib/OpenGL path
retained as the compatibility and fallback backend for at least the migration
window. `auto` selection tries Vulkan first and falls back to OpenGL when Vulkan
is unavailable, denied, or fails capability checks. The #628 gate evaluated
WebGPU (wgpu-native/Dawn/C3 bindings, prototype, costs, and risks) and keeps it
as research only; no WebGPU backend is selectable in production. macOS stays
on the OpenGL/raylib fallback until the MoltenVK/Metal choice is resolved in a
dedicated follow-up (using `std::gfx`'s Cocoa/Metal-layer and MoltenVK support
when that path is selected).

This follows the direction recorded for #621 and the C3 standard library:

- C3 and the current codebase are C-ABI oriented, and Vulkan can be loaded at
  runtime without linking the Vulkan loader or shipping a Vulkan runtime.
  `std::gfx` already provides the dynamic Vulkan/OpenGL/EGL loaders and native
  Vulkan/WGPU/Metal/DXGI surface/context connection helpers.
- `std::gfx` already owns cross-platform windows, monitors/DPI, input events,
  clipboard, cursors, drag-and-drop, and X11/Wayland/Win32/Cocoa/WASM backends;
  Yun should reuse it instead of inventing a second window/input layer.
- `std::math` already provides geometry (`Rect`), vectors (`Vec2` ==
  `RLVector2` = `float[<2>]`), matrices, quaternions, linear algebra, and
  easing; new backend/UI math should reuse those modules instead of local
  duplicates.
- Shaders can be compiled offline to SPIR-V in the build pipeline instead of
  compiling GLSL text at startup.
- Linux and Windows are the primary desktop packaging targets; headless CI can
  use Mesa lavapipe while the fallback keeps llvmpipe coverage.
- The compatibility backend preserves current visual coverage, macOS/older
  drivers, and the existing deterministic harness while surfaces migrate.
- No Rust/C++ GUI framework is adopted as a runtime dependency. Reference
  projects are evaluated for architecture only.

## Scope and constraints

In scope for #626:

- Inventory the current raylib/OpenGL/rlgl surface across the repository.
- Evaluate Raven, BamboUI, gpui-kit, and iced as architecture references.
- Define the planned backend-neutral renderer resources, batches, text,
  clipping, materials, transforms/DPI, and offscreen capture, plus the
  `std::gfx` platform/window/input integration boundary.
- Record the Vulkan-first recommendation, the WebGPU decision gate, baseline
  metrics, and a staged migration plan.

Out of scope for #626:

- Shipping a Vulkan/WebGPU backend or changing production rendering.
- Rewriting the editor canvas, cards, skins, or interaction model.
- Making a Rust or C++ framework a build or runtime dependency.

## Current rendering inventory

Counts below are the frozen static baseline from commit `de1df6d` (the start of
the #626/#675 spike); later rows note #715 ownership where it changed. Refresh
them with the same grep commands as code moves; they include declarations of
input/event types as well as draw calls, so they are an inventory aid, not a
target metric. The current #715 draw/ownership map is in the M3b section and
the frame map below.

| Area | Current implementation | Baseline |
| --- | --- | --- |
| Dependency | `project.json` depends on packed `raylib6::rl` plus `tree_sitter` and `lua54`; `third_party/yun_stb_image.c` adds JPEG fallback decoding | 1 packed renderer dependency; prebuilt raylib archives for linux-x64, macos-aarch64, windows-x64/aarch64, emscripten/wasm-32; no linux-aarch64 or macos-x64 archive |
| Coupling | C3 sources importing `raylib6::rl` | 251 of 528 files |
| API surface | Distinct `rl::` symbols and occurrences | 105 symbols, 2,009 occurrences |
| Drawing primitives | `rl::draw_*` calls (rectangles, lines, circles, triangles, textures, text) | 336 calls across 16 symbols (`draw_rectangle_rec` 151, `draw_line_ex` 79, `draw_circle_v` 24, `draw_rectangle_lines_ex` 19, `draw_text_ex` 14, ...) |
| Clipping | `begin_scissor_mode` / `end_scissor_mode` pairs across editor, panels, overlays, lists, markdown, vim bar, console | 35 begins in 28 files; 48 ends in 32 files (extra pops reset/unwind) |
| Camera/world | `rl::@mode2d` draw blocks and screen/world helpers | 2 mode2d blocks (`src/app/draw.c3`, `src/canvas/draw.c3`); 12 `get_world_to_screen2d`, 1 `get_screen_to_world2d` |
| Immediate rlgl/GL | Raw quads/vertices, default white texture, viewport reset, batch flush | 24 `rl::gl_*` occurrences in 5 files (`src/canvas/grid.c3`, `src/editor/draw_overlays.c3`, `src/app/draw.c3`, `src/app/visual_suite.c3`, `src/app/ui_matrix.c3`) |
| Shaders/materials | Inline GLSL 330 vertex/fragment sources loaded from memory in `src/skin/lifecycle.c3`; uniform updates in `src/skin/draw.c3` | 2 shader programs: rounded surface clip and inner shadow; shader mode begin/end and 8 shader-related `rl::` calls in 2 files |
| Fonts/text | `ui::load_cached_font_weight`/`load_cached_font` exact-pixel raylib font atlas cache (64 entries), glyph codepoint ranges in `src/fonts.c3`, editor font and UI font metrics, plus the #676 shared selectable-text layout/selection model (`text_selection.c3`, `selectable_text_layout.c3`, `selectable_text_wrap.c3`, `selectable_text_selection.c3`, `clipboard.c3`) with a raylib font-metric/draw bridge (`selectable_text_draw.c3`). `yun::render` owns `RenderFont` descriptors/load, rectangular exact-pixel cached glyph atlas pages, measurement, and text draw commands (`text_*.c3`) with NULL_TEST, OpenGL, and Vulkan adapters from #691. #715 routes core workspace and UI text through per-`(path,pixel_size)` `RenderFont` faces with raylib-compatible fixed-row TTF atlas layout, ASCII prewarm, and DPI/scaled ASCII support; non-ASCII scaled text, missing/invalid faces, and non-default-padding faces fall back to the legacy bridge, while top-level UI panels/overlays/chrome and selectable text still draw through raylib directly | `load_font_ex` with explicit glyph list; `ui::text_draw_ex`/`measure_text_ex`; backend-neutral selectable/copyable text model used by the AI transcript and Markdown preview; backend-neutral font/text API landed in #691, production UI/overlay migration is a follow-up |
| Images/GIFs | `yun::image` wraps raylib still/animated image loading with `stb` JPEG fallback; `src/skin/assets.c3` uploads frames under a 128 MiB texture budget; #715 decodes icons through `yun::image` into a bounded `RenderTexture` cache preloaded before the frame; image picker previews remain raylib textures; mod textures decode synchronously in `on_draw` to RGBA pixels and upload deferred `RenderTexture` handles outside the frame | `load_image`/`load_image_anim`/`load_texture_from_image`/`unload_*`; GIF frames are separate `RLTexture2D` frames |
| Input/window | Window init/config flags/DPI/monitors in `src/main.c3` and `src/app/settings_fonts.c3`; `src/input/queries.c3` exposes virtual snapshots for scripts/tests; most surfaces still call raylib input directly | 320 direct input-query calls across 48 files (50 `get_mouse_position`, 161 `is_key_*`, 61 `is_mouse_*`, 36 `get_char_pressed`); 160 screen/window/monitor/DPI calls across 45 files |
| C3 stdlib reuse | `std::math` and `std::math::geometry` (`Rect`) are imported across the repo; `std::gfx`, `std::math::vector`/`matrix`/`quaternion`/`ease`/`linalg` are not yet used by production UI/backend code | Plan: `std::gfx` owns platform windows/input/monitors/GPU loaders/surfaces; `std::math` owns geometry/vector/transform/easing math; `yun::render` owns only the draw pipeline |
| Clipboard/files | UI clipboard reads/writes route through `input::clipboard_get/set/view` (`src/input/clipboard.c3`, with deterministic mock mode); raylib clipboard remains only in the real-window backend path; raylib directory listing for fonts/imports; raylib dropped-file events | No direct raylib clipboard calls in UI code; directory and dropped-file APIs are raylib-specific |
| Mods | Lua `yun.draw.*` maps `clear/rect/rect_lines/line/circle/text/image/texture` to the `yun::render` workspace context with deferred `RenderTexture` uploads; decoding is synchronous in `on_draw` with explicit cleanup before every Lua error path; failed GPU create/upload marks the texture failed, the next Lua asset access evicts it and raises `"could not load asset"`, and a later access retries; `yun.input`/event tables map to raylib input | 8 draw entry points, 16-texture cap, 4,096 primitive/frame draw budget |
| Visual/headless capture | `--visual-suite`, `--ui-matrix`, and `--input-script` drive deterministic fixtures and semantic snapshots; capture forces a raylib batch flush then `rl::take_screenshot`; pointer parking uses a direct GLFW cursor hook; input scripts inject GLFW events | 92 deterministic visual states (86 pre-#629 states including #677 `component-states` and #624 top-bar states, plus #629 `glass-panel`/`glass-overlay`/`glass-panel-light`/`glass-fallback`/`glass-liquid`/`glass-skin-dpi`) + manifest + semantic snapshots under `test/visual/golden/linux-x64/`; CI uses Xvfb + Mesa software GL; no offscreen render-target capture path owned by a backend interface |
| Performance harness | `--benchmark=N --benchmark-frames=N` measures capped frame wall time; `--benchmark-uncapped[=N]` disables vsync/fps cap and reports draw record/submit, command/glyph, and workspace flush/legacy/submit-error counters; `--benchmark-panel` opens Settings for glass panel comparisons; `@benchmark` covers micro paths; `docs/contributing/benchmarking.md` documents O2 runs and caveats | Existing 0.6.0 baseline in `docs/contributing/performance-baseline.md`; workspace command/flush counters added in #715 |

### Frame and ownership map

1. `src/main.c3` currently creates the raylib window, loads bundled UI/editor
   fonts, and owns the LIFO teardown chain. The planned `std::gfx` adapter
   takes over window/event/surface ownership for the new renderer path.
2. The frame phases in `src/app/frame.c3` prepare input/time/DPI and sync
   models; `src/app/overlays.c3` routes input through an exclusive overlay
   chain, then workspace input/update runs.
3. One `rl::@drawing()` block runs `@draw_frame` in `src/app/draw.c3`.
   `@draw_frame` prewarms workspace text, flushes deferred icon-cache
   destroys, reprepares the icon `RenderTexture` cache when cards/theme change,
   uploads deferred mod textures, then opens a workspace render span
   (`render_workspace_begin`) for:
   - canvas surface/background, focus backdrop, and camera-pushed world
     (folders, imports, cards, folder fronts, selection rings, drop target,
     marquee, minimap, follow labels, mods `BELOW`),
   - recorded text/icons/style shapes and explicit legacy islands (skin
     world/backdrop images and shaders, markdown preview, findbar/Vim bar,
     minimap panel when a `MINIMAP` skin surface is ready, non-ASCII scaled or
     missing-face text fallback),
   then flushes/ends the workspace span. Screen-space UI/panels/overlays
   (top bar, Connections, Explorer, console, Git, AI panel, update notice,
   menus, prompts, palette, settings, search/symbols/definition menus,
   history/diff/conflict views, notifier) draw directly through raylib.
   Only when `Mods.has_drawable(ABOVE)` is true does it open a second
   no-clear workspace span for mods `ABOVE`; diagnostics, tooltip, and
   visual-suite/ui-matrix tick follow.
4. Screen-space UI draws through `yun::ui` primitives/surfaces, but many modules
   still call raylib draw functions directly. Inside the workspace span clip and
   transform state use the shared `yun::render` stacks (and are bridged to
   raylib scissor/matrix during legacy islands); UI panels and legacy scenes
   still use manual raylib scissor pairs.
5. `src/input/queries.c3` provides a virtual-input seam for input scripts and
   tests, but direct raylib input polling bypasses it in many surfaces.
   `src/app/visual_suite.c3` and `src/app/ui_matrix.c3` import raylib plus direct
   GLFW symbols for capture/pointer parking; `src/app/input_script_runtime.c3`
   uses direct GLFW injection to bridge virtual snapshots back into raylib.
6. `src/mods/draw.c3`, `src/mods/textures.c3`, and `src/mods/input.c3` expose
   the workspace render primitives (`yun.draw.*` records into the workspace
   context; image decoding is synchronous in `on_draw`, GPU uploads are deferred
   to `Mods.prepare_draw`, and failed uploads evict/retry) and raylib input
   state to sandboxed Lua mods; decoded images/frames are freed on all error
   paths before `lua::l_error`; the mod API must remain stable and
   capability-gated across backends.

Key risks visible in the inventory:

- Rendering and input/window concerns are mixed in UI modules; a backend swap
  must not start by rewriting editor screens.
- Raw rlgl quads and scissor pairs assume raylib batch state; batching and
  clipping semantics must be explicit in the new API.
- The #676 shared selectable-text model (`src/ui/text_selection.c3`,
  `selectable_text_layout.c3`, `selectable_text_wrap.c3`,
  `selectable_text_selection.c3`, `selectable_text_input.c3`) keeps
  layout/selection/hit-test semantics backend-neutral; #691 provides the
  `yun::render` `RenderFont`/measurement/draw seam, and #715 routes core
  workspace/UI text through it when parity-safe, while production selectable
  text and top-level UI panels still use raylib font metrics and glyph drawing
  until the UI migration adopts it.
- The visual harness has direct raylib/GLFW hooks and the default 60 fps cap
  hides sub-frame work; #715 adds `--benchmark-uncapped` plus workspace
  command/flush counters for CPU draw comparisons, but backend-neutral capture
  and broader metrics remain needed before backend parity claims.

## Reference evaluation

All four projects are architecture references only. No code is vendored and no
runtime/build dependency is added.

| Reference | License and stack | Concrete takeaways | Risks / why not embedded |
| --- | --- | --- | --- |
| Raven | Apache-2.0; C11 with bindings including C3; native windows (Win32/X11/Wayland/Cocoa); Vulkan/Metal backends with runtime driver loading | Backend table/dynamic loading with no link-time Vulkan; selectable labels with drag/word/line selection and copy; accessibility roles/actions and keyboard focus; headless no-GPU/no-window testing; clear C API boundary | 0.x public API; large widget/XML/docking layer and own native windowing would replace too much of Yun; we only reference the backend table, dynamic loading, selectable-text semantics, accessibility, and headless test patterns |
| BamboUI | Apache-2.0; C++20 + WebGPU via Dawn; WGSL/SPIR-V; instanced SDF rect/glyph/image/triangle renderer; component registry/data manifests | Single-pass instanced batching model and per-family pipelines; analytic SDF rounded/clip shapes; baked/on-demand glyph atlas; layered paint with explicit effect barriers/blur; offscreen/headless capture and embedded host; component manifests separated from core | C++20/Dawn/FreeType/HarfBuzz/ICU stack and retained layout/component runtime are too heavy/opinionated for Yun; known limits include parsed-but-unenforced `clip()` and no MSAA, and Linux/Windows are supported while macOS is experimental; reference batching/effects/atlas ideas only |
| gpui-kit | Apache-2.0 (repository `LICENSE-APACHE` plus `LICENSE-DOCS.md`; GitHub metadata reports `NOASSERTION`); Rust/GPUI | Separates unstyled behavior/state from styled components; stable element IDs; accessibility roles/names/states/actions tested as part of behavior; headless UI integration tests drive real pointer/keyboard/scroll and assert state/focus/layout; pixel checks use a separate real offscreen renderer with explicit platform skips | Rust/GPUI framework and AccessKit dependency cannot be adopted; test snapshots do not prove painted pixels or screen-reader announcements, so visual and semantic checks must stay separate in Yun; reference behavior/style split and test boundaries |
| iced | MIT; Rust, renderer-agnostic runtime with `iced_wgpu` (Vulkan/Metal/DX12) and `iced_tiny_skia` software renderer | Core `Renderer` trait over primitives/layers; runtime fallback enum delegates to preferred GPU renderer then software fallback; null renderer for tests/headless; damage regions/layers and explicit resource/prepare/render stages; feature-gated renderer crates | Rust runtime and renderer crates are not C3-compatible dependencies; full retained widget runtime is out of scope; reference the fallback composition, null/recording backend, and resource/prepare/render boundaries |

## C3 standard library reuse

Yun should reuse the C3 standard library wherever it already owns the platform
or math problem instead of defining parallel APIs. The repository already uses
`std::math` and `std::math::geometry` (`Rect`) broadly, but only small portions
of `std::math` today and no `std::gfx` yet. New rendering, platform, and UI math
code should use these modules by default.

### `std::gfx`: windowing, monitors, input, and GPU connection

`std::gfx` is the standard C3 platform layer (RGFW-style: X11, Wayland, Win32,
Cocoa/macOS, WASM) and is **not** a 2D renderer. It already provides:

- Initialization and GPU-library loading: `std::gfx::init(name, options)` with
  `GfxInitOption` (`init_opengl`, `init_egl`, `init_vulkan`, `enable_x11`,
  `enable_x11_resize_sync`), `load_opengl`, `load_egl`, `load_vulkan`,
  `unload_*`, and `finalize`.
- Windows and surfaces: `create_window`, `GfxWindow` lifecycle, `GfxWindowFlags`,
  `GfxWindow.get_size`, `get_size_in_pixels`, `get_origin`, focus/visibility,
  fullscreen/border/opacity/mouse capture, `GfxSurface`/`GfxFormat` blit support.
- Events and input: `GfxEvent`/`GfxEventType`, `poll`, `wait`, callbacks,
  `GfxKey`/`GfxKeyModifier`, `GfxMouseButton`, scroll/delta, mouse enter/leave,
  data drag/drop, focus events, and `SCALE_UPDATED` events.
- Monitors and DPI: `GfxMonitor`, `get_monitors`, `get_primary_monitor`,
  `get_workarea`, modes, `scale`, `pixel_ratio`, and monitor-change events.
- Clipboard, cursors, and drag-and-drop: `write_clipboard`, `read_clipboard`,
  `GfxMouseIcon`, custom cursor helpers, and data-drop file/text APIs.
- GPU connection helpers: `GfxWindow.create_vulkan_surface`,
  `create_wgpu_surface` (built with the `WGPU` feature), `create_metal_layer`
  (macOS), `create_opengl_context`, `create_egl_context`,
  `create_directx_swap_chain` (Win32), `get_required_vulkan_extensions`,
  `get_vulkan_physical_device_presentation_support`, and OpenGL/EGL swap/buffer
  helpers.

Feature and risk notes:

- `std::gfx` is feature-gated by `GFX_ENABLED`; Linux/Wayland uses the `WAYLAND`
  feature, X11 can be disabled with `NO_X11`, and WebGPU surface creation needs
  `WGPU`. CI and release packaging must test the selected feature matrix.
- The stdlib source notes that `std::gfx` is largely experimental until 0.8.6
  (the repo currently builds with c3c 0.8.7). Keep the raylib/GLFW path working
  until the `std::gfx` adapter is verified for events, DPI, clipboard, cursor,
  and drag-and-drop parity on Linux X11/Wayland, Windows, and macOS.
- `std::gfx::GfxSurface` is a 2D blit/image surface, not a text/batch/clip/
  material/render-target abstraction. The draw pipeline still belongs to
  `yun::render`.
- Do not create a second window/input abstraction or run two window systems in
  one process. `std::gfx` owns platform windows/events for the new Vulkan path;
  the compatibility backend owns its raylib/GLFW window until the shared
  adapter can replace it, and both normalize events into `yun::input` /
  `ui::interaction`.

Illustrative usage (planned integration sketch, not production code):

```c3
import std::gfx;
import std::math;
import std::math::geometry;
import std::math::vector;

std::gfx::init("Yun", { .init_vulkan = true })!;
GfxWindow*? window = std::gfx::create_window("Yun", 0, 0, 1280, 720);
if (try win = window)
{
	GfxPoint pixels = win.get_size_in_pixels();
	GfxEvent? event = std::gfx::poll(win);
}
```

### `std::math`: geometry, vectors, transforms, easing, and linear algebra

| Module | Provides | Yun adoption rule |
| --- | --- | --- |
| `std::math` | Scalar constants/functions (`PI`, `TAU`, `deg_to_rad`, `clamp`, `lerp`, `sqrt`, `sin`/`cos`, `is_approx`, ...) | Use for scalar math and angle conversion; do not add local constants/macros for the same operation |
| `std::math::geometry` | `Rect`/`IntRect` (`Rectangle{float}`, fields `.x/.y/.width/.height` and `.origin/.size`), `Bounds`, `contains_point_inclusive`, `intersection`, `intersects`, `merge`, `inset`, `expand`, `center` | `Rect` is already Yun’s UI geometry type; use standard queries/ops instead of local point-in-rect, intersection, inset, and center helpers while preserving inclusive/empty-clip semantics |
| `std::math::vector` | `Vec2`/`Vec3`/`Vec4`, `IntVec*`, dot/cross/rotate/lerp/distance/length/normalize | `Vec2` and raylib’s `RLVector2` are both aliases of `float[<2>]`; new backend/UI math uses `Vec2` |
| `std::math::matrix` | `Mat2`/`Mat3`/`Mat4`, `Matrix3f`/`Matrix4f`, translate/scale/rotate, look-at, ortho/perspective, inverse | Use for renderer transforms/projections and 2D/3D camera math instead of hand-rolled matrices |
| `std::math::quaternion` | `Quat`/`Quaternionf`, slerp, axis-angle/euler, vector rotation | Use when 3D rotation/material transforms need it |
| `std::math::linalg` | `LinearSystem`, solve/QR helpers | Use for linear algebra problems rather than bespoke solvers |
| `std::math::ease` | linear, smoothstep/smootherstep, cubic/quad/etc., back/bounce/elastic, steps, cubic Bezier, `@clamped` | Replace local easing curves with these functions (Yun’s `ui/motion.c3` currently duplicates a small subset) |

Compatibility: `RLVector2` is `float[<2>]`, `Vec2` is `float[<2>]`, `RLRectangle`
is `Rect`, and `Rect` is `Rectangle{float}`, so stdlib-based interaction/renderer
types interop with raylib calls at the compatibility adapter without conversion.
Keep raylib-specific enum/camera types only at adapter boundaries; do not encode
their names into the long-term backend-neutral geometry API.

## Backend-neutral C3 interfaces

The landed #627 slices (#684, #686, #688, #690, #691, #692) implement a
subset of the target interfaces below in `src/render/`; full window/input/DPI
normalization, the UI transform stack, and production UI migration remain
planned for later #627 slices. File names and signatures may still change during the
vertical slice, but ownership boundaries and the capability list remain the
contract for #627/#628/#675-#679.

### Module split

Current `src/render/` files:

- `model.c3` - handles, capability bits (`TEXTURES`, `RENDER_TARGETS`,
  `BUFFERS`, `SAMPLERS`, `MATERIALS`, `PRESENTATION`, ...), formats (including
  `NONE` for optional target depth), texture/buffer/sampler/render-target and
  material descriptors/params, `RenderTransform`, clip diagnostics, usage
  flags, colors/geometry aliases, errors, draw-list model (including
  `RenderCamera2D`, `RenderTransformStack`/`RenderTransformDiagnostics`,
  `RenderQuad`, `RenderPrimitiveVertex`/`RenderPrimitiveTopology`, primitive
  and transform command kinds, and texture/radial/opacity/quad/transform
  command fields), backend selection enums, and
  `RenderSurfaceInfo`/`RenderPresentationInfo`.
- `backend.c3` - backend function table, runtime selection/fallback, and frame/
  target configuration dispatch.
- `clip.c3` - shared backend-neutral clip stack/intersection/empty-fallback,
  scissor conversion, DPI/physical scaling, `RenderCamera2D` world/screen/rect
  helpers, bounded `RenderTransformStack`/diagnostics, and transform helpers
  used by draw lists, interaction geometry, and adapters.
- `primitives.c3`, `primitives_validate.c3`, `primitives_geometry.c3`,
  `primitives_geometry_curves.c3` - high-level primitive draw-list builders
  (rounded outlines, hairlines, circles/sectors/rings, triangles, texture-pro
  regions/rotation, quads/gradients, transform stack/camera push, opacity),
  front-end command validation, and the backend-neutral CPU tessellator
  (`RenderPrimitiveGeometry`) shared by Vulkan and geometry tests; rounded
  rect/curve/ring geometry follows raylib's vertices, angle/radius swaps, and
  adaptive-segment rules.
- `resources.c3`, `target_api.c3` - generation/kind/backend-tagged handle
  encoding, argument/limit validation, and the public buffer/sampler/texture/
  render-target create, upload, write/readback, resize/reconfigure, destroy,
  and `render_begin_frame_target` API.
- `material.c3` - generation/kind/backend-tagged `RenderMaterial` handles,
  built-in `ROUNDED_SURFACE_CLIP`/`INNER_SHADOW` descriptors/validation,
  parameter normalization/effective transforms/named setters, capability/
  diagnostics dispatch.
- `surface.c3` - windowed backend initialization, surface configuration and
  reconfiguration validation, and presentation diagnostics dispatch.
- `draw.c3` - draw-list recording, shared clip-stack push/pop/current and
  diagnostics, primitive/texture commands, and material draw commands.
- `null_backend.c3`, `null_resources.c3`, `null_object_resources.c3`,
  `null_materials.c3` - deterministic `NULL_TEST` command recorder,
  capability/limit tables, stored texture/buffer pixels for deterministic
  readback, sampler/target/material tables, material/clip diagnostics,
  render-target clear/readback, and windowed lifecycle stub.
- `rl_backend.c3`, `rl_primitives.c3`, `rl_resources.c3`,
  `rl_buffer_target.c3`, `rl_materials.c3`, `rl_text.c3` -
  raylib/OpenGL compatibility adapter for primitive/scissor clips, transform
  stack mapping (`rlPushMatrix`/`rlMultMatrixf`), opacity folding, textured
  source/rotation/origin mapping, raylib primitive calls, and immediate
  `RL_QUADS` batches plus raylib image/texture creation/upload/readback,
  CPU-backed buffers with a VBO mirror, sampler metadata, render-texture
  targets with per-frame rendering, resize, readback, and lazy compatibility
  GLSL material shaders with uniform/draw mapping and teardown. Resource/
  material calls return structured `UNSUPPORTED` when no raylib window/GL
  context is active.
- `platform.c3` - thin `std::gfx` adapter: `std::gfx::init("Yun", { .init_vulkan = true })`,
  window create/poll, close/Esc handling, pixel/logical size and scale queries,
  required Vulkan extension lookup, and `GfxWindow.create_vulkan_surface`.
- `lib/vulkan.c3l` - vendored `c3lang/vendor` Vulkan bindings (types, structs,
  constants, and API declarations; upstream pinned in `UPSTREAM.md`). The local
  `manifest.json` removes `linked-libraries` so runtime loading remains required
  and no Vulkan dev package is needed at build time.
- `vulkan_api.c3`, `vulkan_fns.c3`, `vulkan_flags.c3` - runtime Vulkan loader,
  dynamically resolved function table (including copy/barrier/sampler/
  descriptor entry points), and typed flag constants over the vendor bindings.
- `vulkan_backend.c3`, `vulkan_pipeline.c3`, `vulkan_material.c3`,
  `vulkan_material_draw.c3`, `vulkan_primitives.c3` - Vulkan device/queue
  lifecycle, offline-SPIR-V color/textured/line/material pipelines with
  push-constant parameter blocks and alpha blending, descriptor layout/pool,
  material tables/validation, primitive geometry emission and shared CPU
  tessellation conversion, range preparation/submission, and backend table
  wiring.
- `vulkan_wsi.c3`, `vulkan_extensions.c3`, `vulkan_window.c3`,
  `vulkan_swapchain.c3`, `vulkan_swapchain_targets.c3`, `vulkan_present.c3` -
  window surface and swapchain WSI bindings/selection helpers, instance
  extension filtering/enumeration, windowed instance/device setup, swapchain
  images/views, render pass/pipelines/framebuffers/semaphores,
  acquire/submit/present, resize/out-of-date/suboptimal recreation, optional
  swapchain readback conversion, and structured surface/swapchain/device
  diagnostics.
- `vulkan_target.c3`, `vulkan_draw.c3`, `vulkan_geometry.c3`,
  `vulkan_offscreen.c3` - offscreen RGBA8 target/readback buffers and render
  pass/target-slot cleanup, shared CPU vertex/scissor helpers, frame
  recording/submission/presentation/readback lifecycle with transform stack,
  line ranges and triangle/texture range merging, and target-frame
  submission.
- `vulkan_resources.c3`, `vulkan_textures.c3`, `vulkan_buffers.c3`,
  `vulkan_target_resources.c3`, `vulkan_upload.c3`, `vulkan_readback.c3` -
  Vulkan resource tables/cleanup, image creation and mip upload via staging
  buffers/barriers, image views/samplers/descriptors, host-visible and
  device-local buffers, render-target images/depth attachments/render pass/
  framebuffers/pipelines/resize, and readback conversions.
- `text_model.c3`, `text_utf8.c3`, `text_raster.c3`, `text_font.c3`,
  `text.c3`, `text_atlas.c3`, `text_atlas_pack.c3`, `text_measure.c3`,
  `text_draw.c3`, `text_validate.c3` - backend-neutral `RenderFont`
  descriptors/table/handles, strict UTF-8 decoding, CPU glyph rasterization
  isolation (raylib `LoadFontData` behind the text layer), TTF/OTF metrics
  parsing, exact-pixel glyph cache, rectangular atlas pages with shelf packing
  or raylib-compatible fixed-row TTF packing, LRU eviction/reuse,
  measurement/scaled measurement, #676 measurement/draw seam contract, and
  text draw-list recording/validation.
- `workspace.c3`, `workspace_compat.c3`, `workspace_font.c3` - #715 workspace
  render context (begin/flush/end/no-clear, camera/transform/clip capture,
  primitive/text wrappers, diagnostics), explicit raylib legacy-island bridge
  (flush/suspend, scissor/modelview matrix application, and
  `render_workspace_rect_compat` for style panel ornaments outside the
  workspace), and bounded per-`(path,pixel_size)` workspace `RenderFont`
  face/request/warm caches with raylib-layout prewarm, LRU eviction before
  load/restore-on-failure, and retained failed warm retries.
  `src/icons/render_cache.c3` caches preloaded icon/logo textures as workspace
  `RenderTexture` handles with pre-eviction and deferred active-frame destroys.
- `null_text.c3`, `rl_text.c3`, `vulkan_text.c3`, `vulkan_text_draw.c3` -
  NULL_TEST text command/glyph recording, raylib/OpenGL glyph-quad mapping via
  `DrawTexturePro`, and Vulkan text pipeline creation/validation/glyph
  tessellation/batching with alpha-blended offline SPIR-V.
- `glass.c3`, `rl_glass.c3`, `rl_glass_blur.c3`, `rl_glass_capture.c3` -
  backend-neutral glass backdrop primitive (`RenderGlassParams`/
  `RenderGlassDiagnostics`, `render_glass_begin_frame`/`supported`/
  `validate_params`/`draw`/`note_fallback`/`diagnostics`/`reset`) and the
  raylib/OpenGL compatibility implementation: bounded FBO
  blit/downsample/readback capture, deterministic contiguous-frame throttle,
  rect pre-validation, per-surface 128x128 bilinear crop, separable CPU
  pre-blur, reusable scratch texture, and shader tint/edge/refraction.
- `spv_shaders.c3`, `spv_texture_shaders.c3`, `spv_text_shaders.c3`,
  `spv_material_shaders.c3`, `spv_material_{rounded,inner_shadow,glass}_*.c3`,
  `rl_material_shaders.c3`, `shaders/{rect,texture}.{vert,frag}`,
  `shaders/text.frag`, `shaders/material_{rounded,inner_shadow,glass}.frag`,
  `shaders/compat_material.vert`,
  `shaders/compat_material_{rounded,inner_shadow,glass}.frag` - generated
  checked-in SPIR-V chunks and embedded compatibility GLSL sources rebuilt
  with `scripts/build-render-shaders.sh [--check]`; Vulkan uses shared vertex
  SPIR-V plus material fragment SPIR-V, and the compatibility backend embeds
  the GLSL 330 shaders ported from the skin shader behavior and glass
  material.
- `smoke.c3`, `smoke_materials.c3`, `smoke_primitives.c3`, `smoke_opengl.c3`,
  `smoke_opengl_checks.c3`, `smoke_opengl_text.c3`, `smoke_opengl_material.c3` -
  isolated `--render-smoke=offscreen` Vulkan pixel-check path (including
  rounded clip, inner shadow, glass blur/tint, primitive-family readback, and
  offscreen target reconfiguration), `--render-smoke=vulkan` windowed
  presentation path (also drawing primitive shapes and glass), and
  `--render-smoke=opengl` raylib/OpenGL compatibility resource/readback,
  usage/policy, text, material/glass, and primitive pixel-readback smoke.

Planned next slices add:

- Full `std::gfx` input/DPI normalization into `yun::input`/`ui::interaction`,
  clipboard/cursor/drag-drop migration, and production window swap for later
  #627 slices. The M1c adapter already exposes the window/surface subset used by
  the isolated Vulkan smoke path; windowing/input/monitor/clipboard/cursor/GPU-
  loader APIs stay in `std::gfx`; no duplicate `RenderWindow`/
  `RenderInputEvent` API. The shared clip stack is in place for UI draw clip
  helpers; #677's nested `clip_draw_push`/`clip_draw_pop` in
  `src/ui/layout_box.c3` now delegates to the shared render clip stack with
  its bounded draw-cap/overflow wrapper preserved.

### Core handles, capabilities, and backend table

```c3
module yun::render;

// Opaque handles; backends store their own objects behind these.
alias RenderBuffer      = ulong; // generation-tagged handle, 0 = invalid
alias RenderTexture     = ulong;
alias RenderSampler     = ulong;
alias RenderTarget      = ulong;
alias RenderFont        = ulong;
alias RenderColor       = char[<4>]; // RGBA8; matches raylib's RLColor at the adapter
alias RenderShader      = ulong;
alias RenderPipeline    = ulong;
alias RenderMaterial    = ulong;

enum RenderBackendKind : int
{
	AUTO,
	VULKAN,
	OPENGL,   // current raylib/OpenGL compatibility backend
	NULL_TEST, // recording/no-op backend for deterministic tests
}

enum RenderPixelFormat : int
{
	NONE, // optional/no target depth or unset descriptor format
	RGBA8,
	BGRA8,
	R8,
	RGBA16F,
	DEPTH24_STENCIL8,
}

// Capability bits are uint constants because C3 enums are sequential.
const uint RENDER_CAPABILITY_TEXTURES          = 1 << 0;
const uint RENDER_CAPABILITY_RENDER_TARGETS    = 1 << 1;
const uint RENDER_CAPABILITY_OFFSCREEN_CAPTURE = 1 << 2;
const uint RENDER_CAPABILITY_INSTANCED_RECTS   = 1 << 3;
const uint RENDER_CAPABILITY_INSTANCED_TEXT    = 1 << 4;
const uint RENDER_CAPABILITY_OFFLINE_SPIRV     = 1 << 5;
const uint RENDER_CAPABILITY_COMPUTE           = 1 << 6;
const uint RENDER_CAPABILITY_PRESENTATION      = 1 << 7;
const uint RENDER_CAPABILITY_BUFFERS           = 1 << 8;
const uint RENDER_CAPABILITY_SAMPLERS          = 1 << 9;
const uint RENDER_CAPABILITY_MATERIALS         = 1 << 10;
const uint RENDER_CAPABILITY_PRIMITIVES        = 1 << 11;

struct RenderCapabilities
{
	uint mask;
	int max_texture_size;
	int max_render_targets;
	usz max_buffer_size;
	bool prefers_fallback;
}

struct RenderDeviceInfo
{
	RenderBackendKind kind;
	String name;
	String api_version;
	RenderCapabilities capabilities;
	bool software;
}
```

A backend is a table of C3 function pointers (the Raven/iced pattern) in
`backend.c3`; callers hold `RenderBackendKind`/`RenderDeviceInfo` and handles.
Runtime selection is `--renderer=auto|vulkan|opengl|null-test` with
`YUN_RENDERER` as an environment fallback (CLI wins) and `null-test` as the
deterministic recording backend. Selection failure returns a structured error;
`auto` currently resolves to the raylib/OpenGL compatibility backend, and normal
app `--renderer=vulkan` still returns a structured unsupported error until the
UI migration slices. The Vulkan backend initializes through
`render_init_kind(RenderBackendKind.VULKAN)` for the isolated
`--render-smoke=offscreen` mode, and through `render_init_kind_windowed` /
`render_configure_surface` / `render_presentation_info` for the isolated
`--render-smoke=vulkan` windowed smoke mode. There is no implicit network or
runtime shader compiler dependency; SPIR-V is generated offline and checked in.

### Current M1a boundary slice (#684)

The landed slice defines `yun::render` core types and handles using
`std::math::geometry::Rect`/`std::math::vector::Vec2`, with no raylib imports in
`model.c3`, `draw.c3`, `backend.c3`, or `null_backend.c3`. `RenderDrawList`
records rectangle, rounded-rectangle, rectangle-outline, line, clip-push, and
clip-pop commands; nested clips intersect through `Rect.intersection` with an
explicit zero-size fallback. `NULL_TEST` records frame clear/command data and
owns generation-tagged texture handles that reject invalid or stale handles
safely. The raylib/OpenGL adapter maps the same minimal draw/clip commands to
raylib calls; the M1a slice advertised no resource capability bits, and M2a
(#690, below) later added resource support with capabilities reported only
while a raylib window/GL context is active. Production `@draw_frame`/window
ownership is unchanged; selftest and `YUN_DEBUG_UI=1` diagnostics report the
selected backend.

### Current M1b Vulkan offscreen slice (#686)

The Vulkan backend uses the vendored C3 Vulkan bindings in `lib/vulkan.c3l` for
all Vulkan types, structs, constants, and declarations, dynamically loads the
platform Vulkan library through `std::gfx::load_vulkan()`/`unload_vulkan()`, and
resolves the required function pointers at runtime; it adds no link-time Vulkan
dependency (the local vendor manifest patch is recorded in
`lib/vulkan.c3l/UPSTREAM.md`). It creates an instance,
chooses a graphics-capable physical device (preferring hardware over a CPU
device), opens a logical device/queue, and reports structured unsupported/
failure diagnostics when no loader or device is available. Target setup
(`render_configure_target`) creates an offscreen RGBA8 image, render pass,
framebuffer, and host-visible readback buffer; `render_read_pixels` copies the
rendered image back through a transfer command buffer and returns RGBA8 bytes.
`RenderDrawList` rect, rounded-rect (currently rendered as a rect), rect-outline,
line, and clip commands are tessellated into vertex-colored triangles and
submitted with dynamic viewport/scissor state. The M1b slice advertised
`RENDER_CAPABILITY_OFFSCREEN_CAPTURE` only; M2a (#690, below) adds texture/
buffer/sampler/render-target resources and texture-quad pipelines.
`--render-smoke=offscreen` runs before raylib window creation,
renders a deterministic clear/rect/clip scene, validates readback pixels, and
exits without opening a window. Normal `@draw_frame`/window ownership is
unchanged. Shader regeneration requires `glslc` only when changing GLSL sources;
runtime and normal builds never invoke a shader compiler, and
`scripts/build-render-shaders.sh --check` verifies the checked-in SPIR-V.
Adding that check to CI/pre-push is a follow-up coordinated with release/CI
ownership.

### Current M1c Vulkan window presentation slice (#688)

`src/render/platform.c3` is the thin `std::gfx` adapter. It initializes
`std::gfx` with `.init_vulkan = true`, creates a resizable `GfxWindow`, handles
close/Esc and resize/pixel-size/scale queries, exposes
`std::gfx::get_required_vulkan_extensions()`, and creates the Vulkan surface
with `GfxWindow.create_vulkan_surface`. `render_platform_poll` maps
`WINDOW_RESIZED`/`SCALE_UPDATED` into a surface-change event state with a
surface-changed callback seam, reports zero size while minimized, and
`render_platform_shutdown` unloads the stdlib Vulkan handle before finalizing
`std::gfx`. `render_init_kind_windowed` determines the platform surface
extension matching the active `std::gfx` window backend (Xlib or Wayland on
Linux, Win32 on Windows, Metal on macOS), queries available instance extensions
dynamically (including more than 64 extensions), and requests only
`VK_KHR_surface` plus that active extension; a missing active extension
returns a structured `UNSUPPORTED` diagnostic. It creates the surface, selects
a graphics+presentation queue family and a `VK_KHR_swapchain` device, and
builds swapchain images/image views, a compatible render pass/pipeline (reusing
the existing offline-SPIR-V rect shader), per-image framebuffers, and
image-available/render-finished semaphores. Rejected surface formats
(rank-0/unsupported and `VK_FORMAT_UNDEFINED`) are skipped rather than selected.

`render_end_frame` refreshes the current platform pixel size before
recreation/acquire, acquires an image, records the shared draw-list
geometry/clip pipeline, submits with the image-available semaphore, presents
with the render-finished semaphore, and waits for the queue so frames remain
deterministic. Resize and `VK_ERROR_OUT_OF_DATE_KHR`/`VK_SUBOPTIMAL_KHR`
recreate the swapchain and resources using the latest platform pixel size and
chosen extent; minimized/transient zero-size windows defer recreation with
`RenderErrorKind.DEFERRED` (not counted as a presented frame, retaining any
previous valid readback) instead of reporting a successful frame. Failed
swapchain recreation keeps `recreate_pending` set so `render_begin_frame` and
the next frame/configure call retry instead of returning a misleading
not-configured error; mid-frame acquire/record/submit/wait errors mark
synchronization state lost and force a clean swapchain/semaphore recreation
before the next presentation. Structured errors cover
surface/queue/device/swapchain failures and surface/device loss. When the
surface supports `TRANSFER_SRC_BIT` and an RGBA8/BGRA8 UNORM or sRGB format, a
readback buffer is copied before the present layout transition so
`render_read_pixels` returns RGBA8 pixels (BGRA swizzle and sRGB decode are
handled). `NULL_TEST` implements the same windowed API as a recording stub; the
OpenGL compatibility adapter returns structured `UNSUPPORTED`;
`render_configure_target` is rejected in windowed mode.

`--render-smoke=vulkan` runs in `render_smoke_main` before raylib/GLFW window
creation, so no process creates both a `std::gfx` and a raylib window.
`--render-smoke=offscreen` also runs rounded-clip/inner-shadow material pixel
checks (`smoke_materials.c3`), and unknown `--render-smoke*` values return an
explicit usage error. The windowed smoke renders a deterministic
clear/rect/clip/line/outline/text plus proportional inner-shadow material scene
for a small time/frame budget (1.5 s or 2000 frames) or until close/Esc,
skipping frames while the window is minimized or smaller than 16x16 (including
`RenderErrorKind.DEFERRED` from the backend). Its pixel check verifies the
proportional material fade (top clear, bottom shadowed) when the window is at
least 96x64; smaller windows skip only that material pixel assertion while
still exercising the material pipeline. It
verifies swapchain readback pixels when available; when the surface lacks
`TRANSFER_SRC_BIT` or a supported 8-bit format, it renders and verifies the
same scene through the offscreen Vulkan target and reports
`readback=offscreen-only`. In that fallback it validates only window-level
presentation diagnostics (windowed state, positive surface size, at least one
presented frame, and non-zero swapchain image count), not the pixel contents of
the presented swapchain images. It exits nonzero with an explicit diagnostic
when no display, Vulkan loader, surface extension, or device/swapchain is
available; it never silently passes. Manual check: run
`./build/yun --render-smoke=vulkan` on a desktop session (or force X11/XWayland
with `env -u WAYLAND_DISPLAY`), resize the window during the run to exercise
swapchain recreation, and close/Esc to exit early. Headless CI can run
`./build/yun --render-smoke=offscreen`; `--render-smoke=vulkan` requires a
display/swapchain and reports `unavailable` without one.

Cross-platform policy: the adapter and WSI code use portable `std::gfx` and
Vulkan bindings on Linux, Windows, and macOS. On macOS this path requires a
Vulkan runtime able to provide `VK_KHR_surface`/`VK_EXT_metal_surface` (for
example MoltenVK); a missing loader/MoltenVK/surface returns structured
`UNSUPPORTED` diagnostics, while the normal app remains on the raylib/OpenGL
fallback. Normal app `--renderer=vulkan` stays a structured unsupported error
until later UI migration. `test/render_window_test.c3` and
`test/render_window_state_test.c3` cover platform helpers/errors and resize/
scale event mapping, active-backend WSI extension matching and mismatch
rejection, extension filtering over 64+ properties, WSI/format/classification/
readback conversion, synchronization-loss and failed-recreation pending state,
deferred zero-size frame state, `NULL_TEST` windowed lifecycle and API
validation, OpenGL windowed rejection, and Vulkan offscreen rejection of
window-surface calls.

### Current M2a resources slice (#690)

`yun::render` now exposes backend-neutral resource handles and descriptors:
`RenderBuffer` (`RenderBufferDesc`: size/kind/memory for vertex, index, uniform,
storage, instance buffers), `RenderSampler` (`RenderSamplerDesc`:
filter/wrap), `RenderTexture` (`RenderTextureDesc`: dimensions, pixel format,
filter/wrap, mip levels, usage flags; `RenderTextureUpload` with subrect/stride),
and `RenderTarget` (`RenderTargetDesc`: dimensions, color/depth format,
samples). Handles encode resource kind, backend tag, generation, and slot
index, so invalid, duplicate-destroyed, stale-after-shutdown/reuse, wrong-type,
and foreign-backend handles are rejected with `INVALID_HANDLE`; `destroy`
functions return `bool` and are no-ops returning `false` for invalid/stale/
foreign handles or while a frame is active (`true` only when an owned resource
was released). Resource creation/upload/readback/reconfigure are rejected while
a frame is active (`FRAME_ACTIVE`), matching destroy's frame-active rejection.
Limits are enforced from live device capabilities: texture/target dimensions
against `max_texture_size`, buffer sizes against `max_buffer_size`, table
exhaustion with `LIMIT`, and unsupported formats/usages/features with
structured `UNSUPPORTED` errors. `RenderDeviceInfo` reports capability bits for
buffers/samplers and real per-backend limits; capabilities are queried live
from the backend, so the OpenGL compatibility adapter reports resource bits and
limits only while its raylib window/GL context is active (normal app startup
occurs before `rl::init_window`, so probes before the window show zero resource
capability bits; after window creation they become available). `NULL_TEST`
reports deterministic tables/capabilities, and Vulkan reports the adapter name
and device max 2D image dimension (capped to 8192).

Format support is exact: all backends support `RGBA8`, `BGRA8`, and `R8`
textures; `RGBA16F` resources are explicitly unsupported. Render-target color
is `RGBA8`/`BGRA8` on `NULL_TEST` and Vulkan and `RGBA8` only on the OpenGL
compatibility adapter (`R8`/`RGBA16F` targets are rejected with `UNSUPPORTED`).
Optional target depth is `NONE` or `DEPTH24_STENCIL8`; multisampled targets
(`samples != 1`) are unsupported. Vulkan depth render targets create both
color and textured pipelines with a valid `VkPipelineDepthStencilStateCreateInfo`
(depth test/write enabled, `LESS_OR_EQUAL`, stencil disabled) and clear both
color and depth attachments; OpenGL compatibility render textures include a
raylib depth attachment. Readback currently outputs `RGBA8` on all backends;
readback before the first rendered target frame returns zeroed pixels on
`NULL_TEST`, Vulkan, and OpenGL (OpenGL tracks `frames` and short-circuits
unrendered readback).

Texture usage is enforced consistently rather than silently expanded:
`RenderTextureDesc.usage == 0` defaults to
`SAMPLED | TRANSFER_SRC | TRANSFER_DST`; unknown bits are rejected. Vulkan maps
usage bits exactly to `VkImageUsageFlags` (no hidden transfer bits). Upload
requires `TRANSFER_DST`; upload with `mip_levels > 1` additionally requires
`TRANSFER_SRC` (Vulkan regenerates the full linear mip chain from the base
level on every upload, including partial/re-upload; `NULL_TEST` records mip
metadata only; OpenGL compatibility rejects `mip_levels > 1` with `UNSUPPORTED`
because raylib mip generation cannot honor an explicit level count). Readback
requires `TRANSFER_SRC`; sampling via `RenderDrawCommandKind.TEXTURE` requires
`SAMPLED`. `RENDER_TEXTURE_USAGE_RENDER_TARGET` reserves color-attachment usage
for future render-to-texture work. Draw-list texture handles are validated
consistently at `render_submit_draw_list`: static kind/backend/generation
checks happen in the front end before backend submission, and each backend
validates the active slot and `SAMPLED` usage at submit time (NULL rejects
deterministically before recording any command; OpenGL validates before
drawing; Vulkan validates before queuing commands). `render_draw_list_texture`
only records; errors surface at submit.

Source/readback barriers use the previous image layout's real stage/access
scope (`UNDEFINED` -> top/none, `TRANSFER_*` -> transfer read/write,
`SHADER_READ_ONLY_OPTIMAL` -> fragment/shader-read, color/depth attachment
layouts -> output/depth scopes, unknown layouts -> all-commands/memory
read+write) instead of assuming transfer-read for every non-undefined layout.
Vulkan textures track a resting layout in the resource slot: textures with
`SAMPLED` rest in `SHADER_READ_ONLY_OPTIMAL`, otherwise textures with
`TRANSFER_SRC` rest in `TRANSFER_SRC_OPTIMAL`, and `TRANSFER_DST`-only textures
rest in `TRANSFER_DST_OPTIMAL`. Upload, mip-blit, readback, and re-upload
transitions use the previous layout's scope and return to that resting layout,
so transfer-only textures never transition into a shader-read layout without
`SAMPLED` usage. Vulkan record-frame failures after a render pass are avoided
by validating readback state and allocating texture descriptor sets before
beginning the pass;
host validation failures in the window path request swapchain recreation rather
than marking device synchronization lost (only `BACKEND_FAILURE` marks sync
lost). Vulkan's descriptor pool supports up to 64 textured draw ranges per
frame; exceeding it fails with `LIMIT`.

`NULL_TEST` records resource tables deterministically, stores uploaded
texture/buffer bytes for deterministic readback, simulates render-target clears
for `render_target_readback`, and supports target resize/reconfigure with
boundary failures. The raylib/OpenGL compatibility adapter maps textures to
`RLTexture2D` (image creation, subrect upload, readback, BGRA8 conversion),
buffers to CPU-backed storage with an rlgl VBO mirror for vertex/instance kinds,
samplers to recorded parameters, and render targets to `RLRenderTexture2D` with
`begin_texture_mode`/`end_texture_mode` rendering, vertical flip on readback,
and unload/recreate on resize; operations without an active raylib window/GL
context return structured `UNSUPPORTED` errors and capabilities are live only
while the context exists. The Vulkan adapter uses the vendored bindings and
runtime function table for exact-usage image creation, staging-buffer upload
with previous-layout barriers, full mip-chain generation via linear blits,
image views and samplers/descriptors, host-visible and device-local buffers
with staging transfers, render-target images/depth attachments/render passes/
framebuffers/pipelines with depth state and safe reconfigure, and RGBA8
readback; it adds no Vulkan link dependency. `RenderDrawCommandKind.TEXTURE` and
`render_draw_list_texture` render a full-texture quad through an offline-SPIR-V
textured pipeline/descriptor set on Vulkan, `draw_texture_pro` on the
compatibility adapter, and recorded commands on `NULL_TEST`.
`--render-smoke=opengl` verifies live capabilities, texture upload/readback,
buffer roundtrip/zero-size bounds, colored+textured render-target
readback/resize/unrendered-zero readback, usage/mip/target-format rejections,
frame-active destroy rejection, and draw-handle validation when a display/GL
context is available (it reports `unavailable` and exits nonzero otherwise).
Automated unit tests cover the OpenGL no-window `UNSUPPORTED` and invalid-handle
paths only; the live OpenGL resource-policy checks above are part of that
display-dependent `--render-smoke=opengl` manual smoke. All three smokes now
exercise built-in materials: `--render-smoke=offscreen` and
`--render-smoke=opengl` render/check rounded-clip and inner-shadow targets, and
`--render-smoke=vulkan` draws and pixel-checks the proportional inner-shadow
material in the windowed (or offscreen-fallback) scene.

Still-image and GIF decoding stays in `yun::image` (`PreparedFrame`,
`frame_view`, `prepare_frame`, `prepare_animation_frame`); `PreparedFrame`
retains its `RLImage` backing for decode ownership at the `yun::image` boundary
(recorded in `docs/stdlib-reuse.md`), while the new `src/skin/asset_upload.c3`
seam is raylib-free. It uploads still/GIF frames through
`render_texture_create`/`render_texture_upload` with per-asset `RenderAsset`
lifetimes and `TextureBudget` reservations backed by `src/skin/budget.c3`
(frame limits reuse `frame_limit_for_budget`, including GIF frame caps and
optional dimension limits), with explicit teardown/trim that destroys render
textures and releases reserved bytes. Stale or foreign handles (for example
after renderer shutdown or a backend switch) are treated as already released
for list/budget purposes because no live backend resource remains. A live
destroy refused during an active frame (or otherwise refused) preserves frames,
dimensions, and reserved budget; trim reports failure, load fails without
overwriting live frames, and teardown keeps retryable state instead of zeroing
and leaking budget. Failed texture creation/uploads (including partial
multi-frame cleanup), the `RenderAssetOps` failure-injection seam, and
post-shutdown teardown are covered in `test/skin_asset_upload_test.c3`.
Production skin/UI draw code remains on the
existing raylib `RLTexture2D` path (`src/skin/assets.c3` is unchanged) until M3.
Coverage lives in `test/render_resources_test.c3`,
`test/render_resource_policy_test.c3`,
`test/render_vulkan_resources_test.c3`,
`test/render_vulkan_resource_policy_test.c3`,
`test/render_vulkan_resource_limits_test.c3`, and
`test/skin_asset_upload_test.c3`; Vulkan tests skip with an explicit diagnostic
when no Vulkan driver/device is available (including
`VK_ICD_FILENAMES=/nonexistent`, which makes the smoke commands report
`unavailable`).

### Current M2b text slice (#691)

`yun::render` now exposes backend-neutral fonts, exact-pixel glyph atlases, and
text draw commands without changing production UI draw paths:

- `RenderFont` handles are generation/kind/backend-tagged (`RENDER_HANDLE_KIND_FONT`)
  and limited to `RENDER_MAX_FONTS` (16) slots. `render_font_load(RenderFontDesc,
  RenderError*)` loads either the bundled `assets/fonts/JetBrainsMono-Regular.ttf`
  (or Bold with `desc.bold`) or an explicit TTF/OTF path (relative paths also
  check the executable directory). Descriptor fields accept `0` as the default:
  `default_pixel_size` (`0` -> 16, valid `1..512`),
  `atlas_page_size` (`0` -> 512, valid `32..2048`, also capped by the device
  maximum texture size), `max_pages` (`0` -> 4, valid `1..8`), and
  `max_glyphs` (`0` -> 2048, valid `1..8192`). Malformed descriptors, missing
  or invalid font files, and limit violations return structured
  `INVALID_ARGUMENT`/`LIMIT` errors; loading before init or while a frame is
  active returns `NOT_INITIALIZED`/`FRAME_ACTIVE`. Fonts are destroyed with
  `render_font_destroy` (double-destroy, stale, foreign, and frame-active
  destroy return `false`); `render_shutdown` releases all fonts and their atlas
  textures and resets the atlas budget/accounting to defaults. Handle lookups
  reject invalid, stale, cross-backend, and wrong-kind handles with
  `INVALID_HANDLE` (or `NOT_INITIALIZED` before init).
- `RenderFontMetrics` scales the TTF `hhea` ascender/descender by
  `pixel_size / (ascender - descender)` (falling back to units-per-em when the
  span is non-positive), so `ascent + descent == pixel_size`,
  `glyph_height == pixel_size`, and `line_height == pixel_size +
  RENDER_TEXT_LINE_SPACING` (2 px). For bundled JetBrains Mono at 16 px this is
  ascent `12.363636`, descent `3.636364`, line height `18.0`. `pixel_size == 0`
  resolves to the font's configured `default_pixel_size` in metrics, glyph
  queries, measurement, and draw; negative sizes or sizes above
  `RENDER_TEXT_MAX_PIXEL_SIZE` (512) return `INVALID_ARGUMENT`.
- `render_font_measure` is the physical exact-pixel measurement API: it matches
  raylib 6 `MeasureTextEx(font, text, physical_px, 0)` at the same integer pixel
  size (including the non-positive-advance glyph fallback
  `bearing_x + bitmap width` in pen advancement and newline stepping of
  `physical_px + 2` px).
  `render_font_measure_scaled(font, physical_px, scale, ...)` applies a uniform
  scale to widths and uses the same `pixel_size * scale + 2` line step as draw;
  the 2 px line spacing is fixed, not scaled. `scale == 0` normalizes to `1.0`
  in both measurement and draw, and negative scale returns `INVALID_ARGUMENT`.
  Empty text returns `0 x 0` from measurement and records no draw command, but
  handles, pixel size, and scale are validated first. Logical UI parity at
  100%/125%/150% DPI is a separate seam: call
  `render_font_measure_scaled(font, round(logical_size * render_scale),
  1.0f / render_scale, ...)` (the `test/render_text_helpers.c3` callback does
  this) so logical widths match `ui::measure_text_ex`; raw physical widths match
  raylib `MeasureTextEx` at the scaled physical pixel size instead.
- Glyph queries are exact-pixel:
  `render_font_glyph`/`render_font_glyph_ex(font, pixel_size, codepoint, ...)`,
  `render_font_atlas`, `render_font_atlas_info`, and
  `render_font_get_diagnostics` expose deterministic glyph metrics, atlas
  pages/rects, and counters (including `atlas_bytes` for the font's accounted
  atlas memory). UTF-8 decoding is strict and deterministic
  (`render_utf8_next`): ASCII and 1/2/3/4-byte sequences, combining marks as
  separate codepoints, malformed bytes/truncated/overlong/surrogate/out-of-range
  sequences produce U+FFFD without reading past the slice. Missing glyphs keep
  the requested codepoint, set `missing = true`, and fall back to `'?'` metrics
  and atlas rectangle when available (otherwise an empty valid glyph). Space
  advances without an atlas bitmap (`atlas_page = -1`); a tab resolves through
  the missing/fallback path when `'?'` is available (`missing = true`, fallback
  atlas rect) and is skipped during draw along with space. Missing fallback for
  normal glyphs is drawn.
- Glyph rasterization is isolated in `text_raster.c3` (raylib
  `LoadFontData` on CPU, no GPU state) and produces coverage bitmaps copied
  into backend-neutral RGBA8 atlas pages (white RGB, alpha coverage). Atlas
  pages are ordinary `RenderTexture` resources created with `SAMPLED |
  TRANSFER_SRC | TRANSFER_DST` usage and nearest/clamp sampling; pages upload
  their zero-initialized buffer on creation and partial glyph rectangles via
  `render_texture_upload`. Shelf packing uses 1 px padding; glyphs exceeding
  the usable page size return `LIMIT`. Page allocation is bounded by
  `max_pages` plus a global aggregate atlas memory budget
  (`RENDER_TEXT_ATLAS_BUDGET_BYTES`, 128 MiB by default, shared across all
  fonts; each page accounts both its CPU RGBA8 pixel buffer and GPU RGBA8
  texture, i.e. `page_size * page_size * 4 * 2` bytes). `render_text_set_atlas_budget`
  overrides the budget (`0` restores the default) and
  `render_text_atlas_budget_bytes`/`render_text_atlas_used_bytes` expose it;
  exceeding it returns `LIMIT` without allocating a page, evicting glyph cache
  entries, or consuming upload/allocation/eviction counters.
  When a font's pages are full, the least-recently-used page is atomically
  reset: a temporary zero buffer uploads first, and only after success are CPU
  pixel data, shelves, glyph count, generation (64-bit `ulong`), cache entries,
  and upload/eviction/reuse diagnostics updated. Failed uploads leave the page,
  cache, generation, and diagnostics intact. The glyph cache is bounded by
  `max_glyphs` with oldest-entry ejection; `glyph_rasterized` increments only
  after a successful cache entry is committed with `raster.present`.
  Recorded glyph quads capture the page generation so an evicted page is
  rejected explicitly at submit (`INVALID_HANDLE`). Glyph queries that need a
  fresh atlas upload while a frame is active return `FRAME_ACTIVE` without
  mutating page/cache state.
- `RenderDrawCommandKind.TEXT` records text bounds/color/font/pixel
  size/scale/rotation; resolved glyph quads live in `RenderDrawList.text_glyphs`
  with atlas texture handle, source rect, transformed corners, and page
  generation. `render_draw_list_text_ex`/`render_draw_text`/`render_draw_text_ex`
  support translation, uniform scale, rotation, clip-stack intersection (glyph
  records fully outside the active clip are dropped and backends apply the
  scissor), missing-glyph fallback, and newline layout. Zero-advance glyphs
  advance the pen by the same `bearing_x + width` contribution used by
  measure. `render_submit_draw_list` validates font/texture handles, glyph
  ranges, and page generations before backend submission. The #676 seam is
  `RenderFont` physical measurement plus `render_font_measure_scaled` logical
  measurement and `RenderTextDraw` layout/draw over physical pixel sizes from
  `ui::physical_text_px` at 100%/125%/150% DPI scale; #691 does not edit
  `src/ui/selectable_text*` or production panels, so the existing raylib bridge
  stays until a later UI migration.
- `NULL_TEST` records TEXT commands and glyph quads deterministically (with
  cumulative `text_commands`/`text_glyphs_submitted` counters, glyph-range
  rebasing across multiple draw-list submissions in one frame, and atlas
  texture readback) and supports repeated deterministic runs; tests cover
  glyph coverage/missing fallback, UTF-8 boundaries, physical measurement
  parity with raylib `MeasureTextEx` and logical scaled measurement parity with
  UI metrics at 100/125/150% DPI, zero-advance combining pen advancement,
  atlas page bounds/eviction/reuse/atomic reset failure, aggregate budget
  accounting/release, default pixel size zero forms, empty/scale-0 validation,
  stale handles, clip/transform/scaling, and NULL determinism.
- The raylib/OpenGL compatibility adapter maps recorded glyph quads through
  `DrawTexturePro` using existing resource-table `RLTexture2D` handles and
  applies clip/scale/rotation/color without changing production callers;
  `--render-smoke=opengl` verifies atlas readback and text render-target pixels,
  and `test/render_text_opengl_test.c3` covers readback/clip/color/scale/
  rotation/missing-fallback pixels/stale handles and explicit display skips
  (plus no-window `UNSUPPORTED` diagnostics).
- The Vulkan adapter adds an alpha-blended text pipeline using checked-in
  offline SPIR-V (`RENDER_SPV_TEXT_FRAG`, shared texture vertex shader) and the
  existing texture descriptor layout/pool. Glyph quads are batched into
  contiguous same-texture/scissor ranges (merging consecutive text commands and
  adjacent textured-quad commands), clipped by per-range scissor, and sampled
  through `render_vulkan_allocate_texture_descriptor`; pipeline availability is
  checked per selected text/textured pipeline, and the 64-descriptor-per-frame
  limit applies to the merged ranges (more than 64 same-page text calls batch
  into one range, while alternating pages past 64 ranges return `LIMIT`). Atlas
  textures upload through the M2a resource path, and text renders into both
  offscreen and resource targets with RGBA8 readback; pixel tests verify
  solid/antialiased coverage, clear color, clip scissor, rotation direction and
  size, scaling dimensions, missing-glyph fallback, multi-page atlases, stale
  handles, and clean teardown/recreation. The windowed Vulkan `--render-smoke=vulkan`
  scene draws text (`"yun"`) and checks text-ink pixels in windowed readback (or
  an offscreen fallback scene when window readback is unavailable); Vulkan
  tests skip explicitly with `[SKIP]` when no driver/device is available
  (including `VK_ICD_FILENAMES=/nonexistent`) and no Vulkan link dependency is
  added. NULL_TEST, Vulkan (offscreen/windowed), and OpenGL-with-context
  advertise `RENDER_CAPABILITY_INSTANCED_TEXT` as the text capability bit.

Coverage lives in `test/render_text_font_test.c3`,
`test/render_text_utf8_measure_test.c3`, `test/render_text_atlas_test.c3`,
`test/render_text_memory_test.c3`, `test/render_text_draw_test.c3`,
`test/render_text_null_test.c3`, `test/render_text_vulkan_test.c3`,
`test/render_text_vulkan_extra_test.c3`, `test/render_text_opengl_test.c3`, and
the shared helper `test/render_text_helpers.c3`.

### Current M2c shared clip stack and built-in materials slice (#692)

`yun::render` now exposes a shared clip stack and built-in material pipeline
without changing production skin/UI draw paths:

- `clip.c3` defines `RenderClipStack`, `RenderClipScissor`, `RenderTransform`,
  intersection with explicit canonical empty fallback (`{0,0,0,0}`), sanitized
  non-positive/non-finite pushes, unbounded current clip when depth is zero,
  bounded depth (`RENDER_MAX_CLIPS` = 16), diagnostics counters, shared
  clamping + floor-left/top/ceil-right/bottom `render_clip_to_scissor`, pure
  DPI physical scaling helpers (`render_clip_to_physical`/`_xy`; adapters use
  the caller/target-pixel contract and do not convert implicitly), and
  point/rect transforms (zero scale components resolve to `1.0`; negative
  scales are applied; zero-initialized transforms are identity).
  Draw-list clip commands, `interaction_push_clip`/`interaction_pop_clip`/
  `interaction_clip`/frame peak snapshots, and both real adapters use the same
  stack and scissor conversion. `src/ui/layout_box.c3`'s #677
  `clip_draw_push`/`clip_draw_pop` wrapper now delegates intersection,
  current, empty-fallback, and reset semantics to `yun::render::RenderClipStack`
  while retaining its bounded 8-entry draw cap/overflow accounting. Its raylib
  `begin_scissor_mode` application also routes through the shared
  `render_clip_to_scissor` clamping/empty conversion (using window width/height
  and `(0,0,0,0)` for empty/out-of-window clips); the interaction hit-test
  stack uses a separate `RenderClipStack` instance with the same shared rules. `CLIP_DRAW_MAX` is
  limited in the wrapper to preserve #677 behavior, and `render_clip_stack_push`
  remains the single intersection/empty-fallback implementation.
  `render_draw_list_clip_diagnostics` exposes depth/current/empty/counters, and
  `NULL_TEST` copies those diagnostics deterministically. Adapters skip
  draw commands when the current clip is empty or outside the target, and apply
  scissor consistently to rects, rounded rects, lines, textures, text, and
  materials.
- `material.c3` defines `RenderMaterial` handles (generation/kind/backend-tagged
  `RENDER_HANDLE_KIND_MATERIAL`, table cap `RENDER_MAX_MATERIALS` = 16), built-in
  `RenderMaterialKind` (`ROUNDED_SURFACE_CLIP`, `INNER_SHADOW`), and
  `RenderMaterialParams` (rect, radius, clip mode, color, fade, transform).
  `render_material_create`/`destroy`/`set_params`/`get_params`/`get_info`/
  `effective`/`diagnostics` and named `render_material_set_vec4` (`rect`,
  normalized `color`) and `render_material_set_float` (`radius`, `fade`,
  `clip_mode`/`top_only`, `translation_x/y`, `scale_x/y`, `rotation_radians`)
  APIs validate finite values, kinds, clip modes, and handles; negative/NaN
  rect/radius/fade components return `INVALID_ARGUMENT`, unknown/future kinds
  and nonzero material rotation transforms return `UNSUPPORTED`, and
  rounded materials created with all-zero color use the zero-form default of
  opaque white only at creation; an explicit transparent-black `color` passed
  through `set_params` or `set_vec4("color", ...)` is preserved and renders
  transparent.
  Frame-active create/update (`set_params`/`set_vec4`/`set_float`) return
  `FRAME_ACTIVE` errors; frame-active `render_material_destroy` returns `false`
  without an error out-parameter. Stale/foreign/wrong-kind handles return
  `INVALID_HANDLE`, and table exhaustion returns `LIMIT`. Material transforms
  accept translation and scale (including negative scale components, which are
  applied through `render_transform_rect`; zero scale components normalize to
  `1.0`), producing an effective axis-aligned rect with radius and inner-shadow
  `fade` scaled by `min(|scale_x|, |scale_y|)`; nonzero rotation is explicitly
  unsupported. `render_material_diagnostics` reports
  active/capacity/created/destroyed/updates/draws and compatibility shader
  loads/failures; `draws` counts material commands rasterized in successfully
  completed frames (positive effective rect intersecting the active clip and
  target bounds, after validation/preparation and frame submission succeed) so
  NULL_TEST, OpenGL, and Vulkan agree for clipped/zero-size/failed draws.
  `render_draw_list_material`,
  `render_draw_list_material_texture`, and `render_draw_list_material_rect`
  record `RenderDrawCommandKind.MATERIAL` commands; rounded clip requires a
  sampled, uploaded texture, while inner shadow takes no texture.
- The existing skin shaders (`src/skin/lifecycle.c3`/`draw.c3`) are ported
  faithfully (rect/rounded silhouette discard, full/top-only/bottom-only
  clipping, texture*tint*material color for rounded, right/bottom edge fade
  for inner shadow; the existing hard-edged discard is preserved and analytic
  anti-aliasing remains a follow-up) into `shaders/material_rounded.frag` and
  `shaders/material_inner_shadow.frag` for offline Vulkan SPIR-V, and into
  `shaders/compat_material.vert`/`compat_material_rounded.frag`/
  `compat_material_inner_shadow.frag` for OpenGL compatibility.
  `scripts/build-render-shaders.sh` deterministically compiles with `glslc`,
  splits the checked-in SPIR-V arrays into bounded chunk files
  (`spv_material_*` plus `spv_material_shaders.c3` fill helpers), embeds the
  compatibility GLSL in `rl_material_shaders.c3`, and `--check` verifies all
  generated files and stale chunks. Runtime never invokes `glslc` or any
  external shader compiler; OpenGL driver compilation matches the existing
  raylib skin shader path.
- Vulkan adds `VkCmdPushConstants` runtime resolution, a 48-byte fragment
  push-constant material block (`rect`/`color`/`params`), material pipelines
  on offscreen, render-target, and swapchain render passes, alpha blending,
  submit validation (handles, required/forbidden texture, sampled+uploaded
  state), descriptor allocation/batching, scissor clipping, target
  resize/reconfigure pipeline recreation, and cleanup. Rounded silhouette,
  clip-mode, clip-scissor, inner-shadow gradient, render-target resize, and
  stale-handle pixel tests pass on offscreen Vulkan; tests skip explicitly with
  `[SKIP]` when no Vulkan driver/device is available (including
  `VK_ICD_FILENAMES=/nonexistent`).
- The raylib/OpenGL compatibility adapter lazily loads the compatibility
  material shaders on first use (once per renderer lifetime), maps material
  params to `u_rect`/`u_radius`/`u_top_only`/`u_color`/`u_fade` and
  `draw_texture_pro`/`draw_rectangle_rec`, applies scissor clips, validates
  texture constraints, tracks shader load/failure diagnostics, unloads shaders
  when the context is alive, and returns structured `UNSUPPORTED`/capability 0
  before a window exists. `NULL_TEST` records MATERIAL commands/material slots,
  validates handles/textures/uploads, and exposes deterministic material and
  clip diagnostics.
- Multi-submit material diagnostics are aligned across adapters: each
  successfully submitted draw list adds its visible material draws to the
  frame pending count; a failed submission contributes zero and preserves
  earlier successful submissions; `end_frame` commits the pending count only
  for a completed frame. Vulkan accepts one successful draw list per frame
  (later submits return `UNSUPPORTED` without discarding the first); NULL_TEST
  and OpenGL accumulate multiple successful submissions in one frame.
- `--render-smoke=offscreen` renders/checks rounded surface clip and
  inner shadow pixels (`smoke_materials.c3`), `--render-smoke=opengl` does the
  same through `smoke_opengl_material.c3`, and `--render-smoke=vulkan` draws
  and pixel-checks a proportional inner-shadow material in its windowed (or
  offscreen-fallback) scene (material pixel check skipped below a 96x64
  window). Compatibility/material pixel tests skip explicitly when no display
  is available. Production skin/UI draw
  and visual goldens were unchanged at #692 landing (80 pre-#677 goldens plus
  #677 `component-states`, 81 total, with no #692 golden changes); #624 later
  appends the five top-bar states and refreshes top-bar chrome for 86 total.
  #629 later appends the six opt-in glass/fallback/liquid/skin-dpi states for 92 total; the
  UI transform stack and M3 surface migration remain planned.

Coverage lives in `test/render_clip_test.c3`, `test/render_clip_ui_test.c3`,
`test/render_material_test.c3`, `test/render_material_vulkan_test.c3`,
`test/render_material_vulkan_extra_test.c3`,
`test/render_material_opengl_test.c3`,
`test/render_material_opengl_extra_test.c3`,
`test/render_material_diagnostics_test.c3`, and the shared helper
`test/render_material_helpers.c3`. Material tests cover explicit transparent
black defaults/updates and rendered alpha, translation/scale rect/radius/fade
transforms, textured gradient/UV orientation with tint/material-color
multiplication, inner-shadow top/bottom clip modes, OpenGL clip modes and
inner-shadow scissor clipping, caller-converted DPI/physical clip contract, and
cross-backend diagnostics parity for valid, clipped, zero-size, and failed
draws.

### Current M3a 2D primitive API and adapters slice (#714)

`yun::render` now exposes the high-level 2D primitive surface needed by
production UI/canvas/editor drawing and implements it in `NULL_TEST`, the
raylib/OpenGL compatibility adapter, and Vulkan without changing production
draw paths or visual goldens (#714 adds no golden changes; #624's 86-state
top-bar baseline remains active):

- **Production inventory (refreshed on the #714 branch over 656cfc47):** 364
  `rl::draw_*`/`rl::gl_*` call sites across 25 symbols outside `src/render/`:
  `draw_rectangle_rec` 155, `draw_line_ex` 79, `draw_circle_v` 24,
  `draw_rectangle_lines_ex` 19, `draw_text_ex` 14, `gl_vertex2f` 8,
  `draw_triangle` 8, `draw_texture_pro` 7, `draw_circle_sector` 7,
  `draw_circle_lines_v` 7, `draw_ring_lines` 5, `draw_line` 4,
  `gl_color4ub` 3, `draw_rectangle_rounded` 3, `draw_rectangle` 3,
  `gl_tex_coord2f`/`gl_set_texture`/`gl_get_texture_id_default`/`gl_end`/
  `gl_begin`/`gl_draw_render_batch_active` 2 each,
  `draw_rectangle_rounded_lines_ex` 2, `draw_circle` 2, `gl_viewport` 1,
  `draw_fps` 1. Scissors are
  opened with 30 `begin_scissor_mode` sites, 2 `rl::@mode2d` blocks, and 13
  `get_world_to_screen2d`/`get_screen_to_world2d` conversions. Production has
  no `draw_poly`, `draw_spline*`, `draw_rectangle_gradient*`, or
  `draw_circle_gradient` calls; `draw_fps` is debug-only and `gl_viewport`/
  batch-flush calls are frame/capture lifecycle, not primitives.
- **Primitive API (`primitives.c3`, `clip.c3`, `model.c3`):** `render_draw_list_rect`,
  `render_draw_list_rounded_rect[_ex]` (absolute radius in pixels, corner
  `segments`, default 4), `render_draw_list_rect_lines` (non-rounded),
  `render_draw_list_rounded_rect_lines[_ex]`, `render_draw_list_line` (thick
  `DrawLineEx` strip), `render_draw_list_hairline` (1 px `RL_LINES`), circles
  (`render_draw_list_circle` 36 segments, `render_draw_list_circle_lines` 36
  segments), sectors (`render_draw_list_circle_sector` with angles in radians
  and raylib's swap/adaptive-segment behavior), rings
  (`render_draw_list_ring`, `render_draw_list_ring_lines`),
  `render_draw_list_triangle`, texture regions/rotation/tint
  (`render_draw_list_texture_pro` source/dest/origin/radians/tint; existing
  `render_draw_list_texture` keeps full-texture semantics; zero source means
  full texture; negative source widths flip X and negative source heights
  follow raylib `DrawTexturePro` normalization), and batched colored quads
  (`RenderQuad` corner order top-left, bottom-left, bottom-right, top-right;
  `render_draw_list_quad[_ex]`, `render_draw_list_quads`,
  `render_draw_list_rect_gradient` matching `DrawRectangleGradientEx` corner
  order). Angles use radians in the backend-neutral API; the compatibility
  adapter converts to raylib degrees. `TRIANGLE` follows raylib
  `DrawTriangle` winding/culling: vertices must be counter-clockwise in GL/NDC
  order (negative signed screen area), and back-facing triangles are skipped
  by CPU tessellation; the Vulkan adapter consumes the same tessellation, and
  the OpenGL adapter disables raylib backface culling for its submission and
  performs the same transformed-winding check before `draw_triangle`, so
  mirrored transforms render consistently across CPU/Vulkan/OpenGL. Segment
  counts are capped at `RENDER_MAX_CURVE_SEGMENTS` (1024); `segments <= 0`
  selects raylib's adaptive computation for curves/rounded rects, while
  rounded-rect builders default missing segments to 4. All curve/rounded fill
  and thick-line triangles use raylib's winding order (negative signed screen
  area).
- **Transforms, camera, clip, opacity:** `RenderCamera2D` (offset, target,
  rotation_radians, zoom) + `render_camera_transform`,
  `render_camera_world_to_screen`, `render_camera_screen_to_world`, and
  `render_camera_world_rect_to_screen` match raylib `GetCameraMatrix2D`,
  `GetWorldToScreen2D`, and `GetScreenToWorld2D` (zero zoom normalizes to 1). Draw lists carry a bounded
  `RenderTransformStack` (`RENDER_MAX_TRANSFORMS` = 16) via
  `render_draw_list_push_transform`/`pop_transform`/`push_camera` with
  `render_draw_list_transform_diagnostics`; pushed transforms compose in
  raylib modelview order (newest local transform applies first), non-finite
  transforms are rejected, overflow/invalid counters are tracked, and
  `render_submit_draw_list`/adapter validation rejects malformed transform
  command streams (non-finite transforms, depth overflow, pop underflow, or
  unbalanced frames) consistently on NULL_TEST, OpenGL, and Vulkan. Clip rectangles
  remain screen/target pixels (scissor is screen-space, independent of the
  transform stack), matching raylib scissor behavior; callers convert world
  clips with the camera helpers. `render_draw_list_set_opacity` (clamped 0..1,
  non-finite -> 0) multiplies alpha for primitive/texture/text colors and the
  rounded-material tint; material placement/color otherwise follows material
  params, `MATERIAL` commands under any active draw-list transform (including
  an identity pushed frame) return structured `UNSUPPORTED`, and inner-shadow
  material opacity is not modified.
- **Sharing and geometry queries:** `primitives_geometry.c3`/
  `primitives_geometry_curves.c3` tessellate commands into
  `RenderPrimitiveVertex` lists (`Vec2` position/uv, `RenderColor`) using
  `std::math`; `render_primitive_tessellate(geometry, quads, command,
  transforms, texture_width, texture_height)` is a pure geometry query used by
  Vulkan and tests. Rounded-rect fill/outline points and centers, circle/
  sector/ring segment reduction/swaps, thick/hairline lines, triangle winding,
  texture corner/UV/flip math, quad gradient colors, opacity, and transform
  application match raylib conventions. Existing low-level rect/line/texture/
  text/material APIs and tests continue to work unchanged.
- **`NULL_TEST`:** records commands plus `quads`/transform stream data,
  validates quad ranges, transform stream finiteness/balance/depth,
  texture/material handles and
  material texture usage, rejects material under transforms consistently, and
  exposes deterministic `g_null.quads`, `quad_batches`, `quads_submitted`,
  `transform_commands`, and transform diagnostics for deterministic tests.
  Geometry queries are covered through the shared tessellator.
- **OpenGL/raylib compatibility:** maps each high-level primitive to the
  matching raylib call (`draw_rectangle_rounded[_lines_ex]`,
  `draw_rectangle_lines_ex`, `draw_line_ex`/`draw_line_v`, `draw_circle_v`,
  `draw_circle_lines_v`, `draw_circle_sector` degrees, `draw_ring[_lines]`,
  `draw_triangle`, `draw_texture_pro`, immediate default-white-texture
  `RL_QUADS` batches for `QUADS`/gradients); rounded rects receive the command's
  raw `segments` value so `0`/`<4` uses raylib's adaptive corner segmentation.
  A full-scene target-readback comparison test checks parity with direct raylib
  rendering for the standard untransformed primitive scene (rects, rounded
  fills/outlines, thick lines/hairlines, circles/sectors/rings, triangles,
  gradients, quads, a texture source region, a rotated texture, opacity, and
  scissor clipping). Additional hardcoded-pixel readback tests cover draw-list
  and camera transforms (translation/scale, rotation, non-uniform/nested),
  mirrored shapes and mirrored `TRIANGLE` culling, negative source width/height
  texture flips, adaptive rounded-rect segments, negative rect dimensions
  staying clear, and text/material opacity/alpha. The transform stack uses
  `rlPushMatrix`/`rlMultMatrixf` with raylib's flat `MatrixToFloat` field order
  (`m0..m15`, column-major for `rlMultMatrixf`) and is released on submit
  failure/end frame; backface culling is disabled for the backend's submission
  frame and restored on end frame, with explicit transformed winding checks for
  `TRIANGLE`; opacity folds into the primitive color. Render targets larger than the
  hidden smoke window are avoided in smokes (compatibility targets work with an
  active window/context; no-window/no-display paths return/skip explicitly).
- **Vulkan:** adds a runtime-loaded, offline-SPIR-V line pipeline
  (`VK_PRIMITIVE_TOPOLOGY_LINE_LIST`, reuses rect vertex/fragment shaders) for
  hairlines, circle/ring outlines, and rounded outlines with thickness <= 1,
  created/destroyed for offscreen, render-target, and swapchain render passes;
  rect and textured pipelines now use `SRC_ALPHA`/`ONE_MINUS_SRC_ALPHA` alpha
  blending for both color and destination alpha, matching raylib
  `glBlendFunc` so opacity and translucent tints produce identical RGBA
  readback. All primitive/texture geometry is CPU-tessellated by the
  shared module with the active transform stack and opacity, then emitted into
  one vertex buffer/ranges; contiguous untextured triangles or lines with the
  same scissor coalesce into ranges (as do same-texture quad ranges), while
  line ranges reject texture/material mixing. Clips map to per-range scissor;
  text glyphs apply the transform stack and opacity; material draws remain
  supported with clips/opacity tint semantics (draw-list transforms rejected
  consistently by the front end). Existing offscreen/render-target/swapchain
  resize/recreation/cleanup paths dispose the line pipeline with the other
  pipelines; no new shader or Vulkan link dependency was added and
  `scripts/build-render-shaders.sh --check` passes with existing SPIR-V.
- **Explicit limits/follow-ups:** draw-list transforms (including active
  identity frames) are unsupported for `MATERIAL` commands (material transforms stay translation/scale params and
  rotation remains unsupported); material opacity is limited to rounded tint
  parameters; Vulkan line width is 1 px (thick lines are tessellated triangle
  strips), triangle winding follows raylib culling, `RenderQuad`/gradient
  corner order is fixed, curve segments cap at 1024, and material/primitive
  multisampling remains unsupported (M2a limits unchanged). Production UI
  migration to these APIs, the UI transform stack, and selectable-text
  adoption (#676) remain follow-ups; #714 changes no production draw path or
  golden files, and its merged 86-state suite (81 from #692 plus #624's five
  top-bar states) remained the active visual baseline until #629 later
  appended the six opt-in glass/fallback/liquid/skin-dpi states (92 total;
  the original 86 remained unchanged).
- **Smokes/tests:** `--render-smoke=offscreen` adds offscreen primitive-family
  pixel checks (`smoke_primitives.c3`) in addition to material checks;
  `--render-smoke=opengl` adds OpenGL compatibility primitive readback checks;
  `--render-smoke=vulkan` adds a hairline and circle-lines (`LINES` topology) to
  the windowed scene and pixel-checks those line primitives to exercise the
  swapchain line pipeline (the windowed scene also draws its existing
  circle/triangle shapes, line/rect outlines, text, and material; other
  primitive-family pixel checks live in the offscreen and OpenGL smokes).
  Coverage lives in
  `test/render_primitives_test.c3`, `test/render_primitives_geometry_test.c3`,
  `test/render_primitives_geometry_extra_test.c3`,
  `test/render_primitives_vulkan_test.c3`,
  `test/render_primitives_vulkan_extra_test.c3`,
  `test/render_primitives_opengl_test.c3`,
  `test/render_primitives_opengl_extra_test.c3`,
  `test/render_primitives_validation_test.c3`,
  `test/render_primitives_parity_extra_test.c3`, and the shared helper
  `test/render_primitives_helpers.c3`; Vulkan tests skip explicitly with
  `[SKIP]` without a driver (including `VK_ICD_FILENAMES=/nonexistent`), and
  OpenGL tests skip explicitly without a display/context.

### Current M3b core workspace draw migration slice (#715)

`@draw_frame` now owns a backend-neutral workspace render context and core
workspace draw paths record through it instead of calling raylib directly. The
OpenGL/raylib compatibility backend stays the production default and the
86 pre-existing visual golden states are unchanged (#715 changes no goldens
and adds no new visual states; the merged suite has 92 states with #629's six
opt-in glass states).

- **Workspace context (`src/render/workspace.c3`):** global `RenderDrawList`
  recording with `render_workspace_begin`, `render_workspace_begin_no_clear`,
  `render_workspace_flush`, `render_workspace_end`, and
  `render_workspace_shutdown` (wired into `render_shutdown`); wrappers for rects,
  rounded rects/outlines, rect outlines, thick lines, circles/outlines/sectors,
  ring lines, triangles, quads, texture regions, and text;
  camera/transform/clip stack push/pop;
  `render_workspace_recording`/`frame_active`/`scaled_transform`; diagnostics
  (`frames`, `flushes`, `legacy_blocks`, `submit_failures`, `commands`, `glyphs`,
  `last_error`). Flushing snapshots and reopens active clips/transforms around
  the submission so a legacy island or frame span does not drop state, and
  `render_workspace_end` balances open stacks. `render_begin_frame_no_clear`
  supports the conditional mods-ABOVE span after UI drawing without clearing the
  frame (`NULL_TEST` and OpenGL implemented; Vulkan omits the entry and reports
  structured `UNSUPPORTED`); `@draw_frame` only opens that span when
  `Mods.has_drawable(ModOverlay.ABOVE)` is true.
- **Migrated core modules:** `src/canvas/{draw,grid}.c3`,
  `src/project/{draw,folder_draw,folder_geometry,card_draw}.c3`,
  `src/card/{draw,frame,resize,roles,surface}.c3`, `src/imports/draw.c3`,
  `src/editor/{draw,draw_chrome,draw_overlays,inline}.c3`, `src/minimap.c3`,
  `src/mods/{draw,mods,runtime,textures}.c3`,
  `src/icons/{draw,builtin,model,render_cache}.c3`, workspace orchestration in
  `src/app/draw.c3` (frame begin/end, focus backdrop, camera push, mods
  BELOW/ABOVE spans, text/icon prewarm and pending icon-destroy flush),
  `src/app/settings_fonts.c3` font registration, workspace card/folder/style
  motif/frame/cover/shape paths in `src/style/*.c3` (panel ornaments use
  `style::s_rect`, which routes through
  `render::render_workspace_rect_compat` so workspace recording stays in
  `yun::render` and non-workspace UI panels use the legacy boundary), and narrow
  workspace-recording seams in `src/ui/primitives.c3` (`rounded_rect`,
  `rounded_rect_lines`, `rounded_top`, `rounded_bottom`) and
  `src/ui/{ui,text}.c3` text drawing/workspace font registry. Migrated core
  modules contain no direct `rl::draw_*`/`rl::gl_*`/scissor/per-mode draw calls;
  a source-check test enforces this across canvas/project/card/imports/editor,
  minimap, mods, app draw/settings fonts, and style modules. The `icons` module
  keeps a small `rl::` fallback in its helper wrappers for calls outside an
  active workspace and for preloaded-cache misses.
- **Camera/transform parity:** workspace camera/transform commands use the
  compatibility adapter's GPU matrix path (flush batch, `glLoadIdentity`, then
  `glMultMatrixf` per stacked transform), matching raylib 6 `BeginMode2D`
  behavior instead of CPU vertex transforms so skin shaders and legacy islands
  keep the same world-space shading/clip results.
- **Legacy compatibility bridge (`src/render/workspace_compat.c3`):** explicit
  legacy islands call `render_workspace_legacy_begin/end`, which flushes
  recorded commands, suspends workspace recording, applies the active clip
  stack as raylib scissor state and the transform stack as the GPU matrix, then
  resumes recording. Legacy nesting is tracked; unmatched state is cleaned up
  on end/shutdown. Remaining islands are skin world/backdrop images and shader
  paths, markdown preview, findbar/Vim bar, minimap panel chrome when a
  `MINIMAP` skin surface is ready, selectable text, and text/icon fallback
  cases. Skin world/backdrop and minimap spans are only opened when the
  corresponding skin surface is ready; unfilled style/skin draws record natively.
  Style modules contain no direct raylib draw calls: `style::s_rect` uses the
  compat helper in `workspace_compat.c3` for the non-workspace panel-ornament
  fallback, while all other style shape helpers record through `yun::render`.
- **Text/font bridge (`src/render/workspace_font.c3`, `src/ui/{ui,text}.c3`):**
  registers UI/editor `RLFont` faces by texture id/path and caches bounded
  `RenderFont` faces per `(path, pixel_size)` (16 faces, 16 pending requests,
  bounded LRU) created before the frame from `ui::prepare_workspace_text`.
  Face creation validates the TTF path/metrics before touching the cache, frees
  an empty/LRU slot before loading the new `RenderFont` (with restore of the
  evicted face if load or ASCII prewarm fails), and never caches a failed
  prewarm. Slot indices are stable/non-compacted; eviction removes only the
  dropped slot's warm entries so queued warmth cannot alias a new face. UI text
  selects physical pixel sizes from the raylib UI font cache and draws through
  `RenderFont` with logical `scale = draw_size / pixel_size` (including
  125/150/200% DPI), using raylib-compatible atlas page dimensions from the
  raylib font texture, fixed-row TTF packing with `glyphPadding=4` expansion,
  and ASCII prewarm order `32..126`. Both unscaled and scaled UI text require a
  layout-compatible face with default `glyphPadding=4`; non-default-padding
  faces are rejected at request time, and non-ASCII scaled text, missing/invalid
  or unsupported faces, or exhausted atlas pages fall back through the legacy
  bridge to raylib. When a text draw falls back (including after atlas page
  reuse evicts ASCII glyphs during a frame), all printable codepoints are
  queued for outside-frame prewarm; failed prewarm entries are retained for
  retry instead of being dropped, so ASCII glyphs recover on the next prepared
  frame. `RenderFont` gained rectangular atlas pages, actual-dimension padding
  validation (`padding*2 < width/height`), and TTF fixed-row packing plus
  zero-coverage glyph placement to match raylib pixels exactly for unscaled and
  scaled ASCII (pixel-parity tests cover both). Layout/measurement still uses
  raylib font metrics; `FONT_GLYPH_RANGES` lists the 1362 codepoints raylib
  preloads, while `RenderFont` resolves any glyph present in the TTF lazily,
  which is why scaled non-ASCII stays on the raylib path.
- **Icons:** `src/icons/render_cache.c3` preloads codicon, folder, and visible
  card file icons into a bounded 64-entry workspace `RenderTexture` cache
  before the frame (`@draw_frame` flushes pending destroys and reprepares when
  `cards_revision` or the icon theme/generation stamp changes; theme changes
  clear groups). Preparing a new icon selects/frees an empty or LRU entry before
  creating/uploading its texture so a full cache/table evicts instead of
  failing silently, and create/upload failure leaves the entry inactive with no
  leaked handle. Dropping a cached icon during an active render frame defers
  `render_texture_destroy` into a bounded pending queue flushed before the next
  frame or shutdown instead of clearing the entry and leaking its handle. Icon
  drawing records workspace primitives/textured quads, with `rl::` texture
  fallback only for cache misses or unsupported cases; UI/file-icon source PNGs
  decode through `yun::image` and upload as `RenderTexture` resources. The
  OpenGL compatibility resource table provides 256 texture slots (raised from
  64) so the 64-entry icon cache, workspace font atlas pages, glass/UI scratch
  resources, and at least the documented 16 textures per mod fit together;
  probing/limited backends retain their own 64-slot caps.
- **Mods (`src/mods/textures.c3`):** mod textures no longer hold `RLTexture2D`;
  `ModTexture` stores decoded RGBA pixels + dimensions, `Mods.prepare_draw`
  creates/uploads `RenderTexture` handles outside the frame, draw calls record
  through workspace wrappers, and destroy frees pending pixels/
  `render_texture_destroy` resources. Image decoding runs synchronously in the
  Lua draw callback on first use; decoded images and prepared frames are freed
  explicitly on every error path before `lua::l_error` (no defer relying on
  non-local exits). BELOW draws in the main workspace span; ABOVE draws in the
  no-clear workspace span after UI panels only when drawable. GPU create/upload
  failures mark the texture failed; the next Lua asset access evicts it and
  raises `"could not load asset"`, and a subsequent access retries. The
  256-slot OpenGL texture table keeps the 16-textures-per-mod budget available
  after icon/font preloads, while full-table create failure is handled through
  the same failed/evict/retry path.
- **Remaining direct raylib/legacy sites (explicit M3c/#716 and follow-up
  surface):** UI panels/overlays/chrome/console/AI/Git/Connections/
  Explorer/settings/topbar, selectable/copyable text, `skin/*` wallpaper/shader
  uploads and materials, markdown preview, findbar/Vim bar, minimap panel
  chrome when the `MINIMAP` skin surface is ready remain direct raylib or run
  through the legacy bridge inside the workspace context; style
  `*_panel_ornament` helpers record through `style::s_rect` while a workspace
  is recording and use the `workspace_compat` rect fallback for non-workspace
  panels (style files have no direct raylib draw calls). `src/ui/text.c3` still owns raylib text
  measurement/caret helpers and the workspace text fallback; input/window/DPI
  ownership remains unchanged (#702); normal `--renderer=vulkan` stays
  structured unsupported.
- **Tests and verification:** `test/render_workspace_test.c3` covers NULL_TEST
  recording/flush/reopen/clip/transform balance, no-clear frame behavior,
  scaled-transform detection, legacy block suspension/diagnostics, text padding
  fields, actual-page padding/rectangular-page validation, submit errors, and
  diagnostics; `test/render_workspace_font_test.c3` covers the 16-face bounded
  LRU, eviction-before-load at the RenderFont table limit, stable warm-face
  indices, missing-path no-evict, failed prewarm restore/no-cache, and ASCII
  eviction requeue/outside-frame recovery; `test/ui_workspace_text_test.c3`
  covers warm-up fallback, DPI 2.0 parity, scaled ASCII parity, non-ASCII
  scaled fallback, missing custom faces, real non-default-padding fallback, a
  real default-padding custom face, and workspace font path cleanup;
  `test/render_workspace_opengl_test.c3` checks OpenGL pixel readback for
  workspace primitives, transforms, clips, textures, legacy bridge, mod
  textures/ABOVE no-clear, and exact raylib text parity with padding;
  `test/icons_render_cache_test.c3` covers 64-entry icon eviction on a full
  64-slot null table and deferred active-frame group-clear destroy/flush;
  `test/mods_texture_test.c3`/`test/mods_texture_opengl_test.c3` cover deferred
  uploads, create/upload failure eviction/retry, packed OpenGL texture drawing,
  ABOVE no-clear, and 16 mod textures alongside 80 occupied shared-table slots;
  `test/render_workspace_source_test.c3` self-checks its detector and scans
  non-empty migrated core/mods/style files for direct raylib draw calls.
  `test_support::fail` uses a real panic/abort caught by the test runner (not
  fast-mode-elided `unreachable`), so the source-check failure is observed in
  both debug and O2 test runs. Existing
  geometry/LOD/occlusion/focus/DPI/reduced-motion tests and the 92-state visual
  suite/input scripts remain regression gates; the #715 branch matches the
  original 86 goldens with zero differing pixels alongside #629's unchanged
  glass goldens. `--render-smoke=offscreen`,
  `--render-smoke=vulkan`, and `--render-smoke=opengl` are unchanged baseline
  smokes (offscreen/OpenGL/windowed Vulkan primitive/text/material checks);
  Vulkan production workspace rendering stays behind the unsupported normal-app
  guard until #627 M4. `--benchmark-uncapped` reports workspace draw/submit and
  flush/legacy counters for honest CPU draw comparisons (the default 60 fps cap
  otherwise hides sub-frame work).
### Current glass/backdrop materials slice (#629)

`yun::render` provides an opt-in glass backdrop path layered on the #692
material system and #690 resources without changing the default visual
baseline:

- **Material kind and capabilities:** `RenderMaterialKind.GLASS_BACKDROP`
  (after `ROUNDED_SURFACE_CLIP` and `INNER_SHADOW`) is advertised through
  `RENDER_CAPABILITY_GLASS` (`1 << 12`) by `NULL_TEST`, Vulkan, and the
  OpenGL compatibility adapter while its window/GL context is live.
  `RenderMaterialParams` extends with `blur_radius`, `refraction`,
  `edge_highlight`, and `edge_color`; normalization requires finite,
  non-negative values, limits blur to `RENDER_GLASS_MAX_BLUR_RADIUS` (`16`)
  and refraction to `RENDER_GLASS_MAX_REFRACTION` (`8`) with structured
  `LIMIT` errors, requires `edge_highlight` in `0..1`, and scales
  blur/refraction with material transform scale. `set_float` accepts
  `blur_radius`, `refraction`, `edge_highlight`, and `tint_strength` (maps to
  tint color alpha in `0..1`); `set_vec4` accepts `edge_color`. Glass
  materials require a sampled, uploaded texture in draw-list/MATERIAL
  commands; zero-color tint is preserved (unlike the rounded material's
  white default). Material frame-active/update/handle/table/limit rules match
  the other built-ins.
- **Shaders and backends:** `shaders/material_glass.frag` (Vulkan SPIR-V via
  `scripts/build-render-shaders.sh`) and `shaders/compat_material_glass.frag`
  (OpenGL compatibility GLSL) implement the bounded 5-tap cross blur
  (`RENDER_GLASS_BLUR_TAPS = 5`: center plus four axis taps, with a
  single-sample fast path when `blur_radius == 0`), rounded/top/bottom
  silhouette clipping matching the other material shaders, tint/scrim mixing
  by `color.a`, rim edge highlight using `edge_highlight` and `edge_color`,
  and rim-driven refraction distortion. The Vulkan material push-constant
  block grows from 48 to 64 bytes (`u_extra` carries edge highlight/RGB and
  glass blur/refraction; rounded/inner-shadow shaders declare the same
  64-byte block). Glass pipelines are created/destroyed alongside rounded and
  inner-shadow pipelines for offscreen, render-target, swapchain, and
  swapchain-recreation paths, but glass failure is optional: the OpenGL
  adapter loads rounded/inner-shadow core shaders separately from glass, and
  a failed glass shader records `shader_failures` and marks glass material
  draws unsupported without failing rounded/inner-shadow/backend startup.
  Vulkan glass pipeline creation failure (or the test failure hook) clears
  the pipeline slot, increments the material glass failure counter
  (`shader_failures` in diagnostics), clears the pipeline error, and keeps
  the backend and other material pipelines alive; drawing a glass material
  then returns `UNSUPPORTED`. `NULL_TEST` validates glass texture requirements
  and records material diagnostics.
- **Production backdrop primitive:** `glass.c3` defines `RenderGlassParams`
  (rect, radius, blur_radius, refraction, edge_highlight, tint, edge_color),
  `RenderGlassDiagnostics`, `render_glass_validate_params`,
  `render_glass_supported`, `render_glass_draw`,
  `render_glass_note_fallback`, `render_glass_begin_frame`,
  `render_glass_diagnostics`, and `render_glass_reset`. `@frame_begin` calls
  `render_glass_begin_frame`; `render_shutdown` and visual-suite resets
  release cached resources. The OpenGL compatibility implementation
  (`rl_glass.c3`/`rl_glass_blur.c3`/`rl_glass_capture.c3`) rejects
  invalid/offscreen rects (`invalid_rect`) before shader setup or capture.
  Capture uses a small persistent FBO color target sized to the bounded
  destination dimensions (`RENDER_GLASS_BACKDROP_MAX_DIMENSION = 320`,
  `RENDER_GLASS_BACKDROP_MAX_PIXELS = 65536`, minimum downsample 4): the
  active framebuffer is blitted/downsampled with `glBlitFramebuffer` after
  flushing the raylib batch, only the bounded destination is read back via
  `gl_read_screen_pixels` (<= 256 KiB) into reusable CPU buffers, and the
  capture target is recreated on screen-size changes. There is no full-screen
  CPU image allocation or readback copy. Capture throttling is deterministic:
  at most one capture every two frames
  (`RENDER_GLASS_BACKDROP_REFRESH_FRAMES = 2`), cached buffers are reused only
  on the immediately following glass frame inside that interval (regardless
  of whether the first draw lands on an even or odd frame), multiple surfaces
  in a frame share one capture, and the first glass draw after a gap or resize
  recaptures instead of reusing stale data. Partial offscreen rects sample the
  full logical rect with clamped edge sampling, so the visible portion maps
  to the correct backdrop area instead of stretching a clamped crop. Each
  surface then resamples its rect into a reusable 128x128 RGBA texture with
  bilinear sampling and a separable box pre-blur (radius 1..3 derived from
  `blur_radius`, capped at 3) before drawing through the compatibility glass
  shader with `blur = 0` for a single-tap final sample (tint/edge/refraction
  still applied). The material shader keeps the 5-tap GPU blur for draw-list/
  offscreen use. Glass draws are capped at
  `RENDER_GLASS_MAX_SURFACES_PER_FRAME = 6`; over-budget draws return `LIMIT`
  (`surface_budget`), and invalid/offscreen rects or missing
  window/backend/capability/shader paths return `UNSUPPORTED`/
  `INVALID_ARGUMENT`/`BACKEND_FAILURE`. Every failed glass draw (including
  prechecks, reduced-motion fallback via `render_glass_note_fallback`,
  shader failure, capability/window loss, budget, rect validation, and
  capture failure) increments `fallbacks` and preserves a detailed
  `last_reason` (`not_initialized`, `backend_unsupported`,
  `capability_missing`, `no_window`, `no_screen`, `shader_failed`,
  `invalid_params`, `invalid_rect`, `surface_budget`, `backdrop_budget`,
  `backdrop_unavailable`, `texture_failed`, `reduced_motion`); UI status
  exposes that detailed reason instead of masking it with a generic
  unsupported string. The capture target, scratch texture, CPU crop/blur
  buffers, and shaders are reused and released on shutdown/reset; no render
  targets or textures are allocated per surface or per frame.
- **Per-surface fill and contrast policy:** the shared surface pipeline passes
  each surface's fill (`RLColor`, including skin-panel alpha, menu alternate
  fill, tooltip fill, notification `notice_bg`, and AI panel opacity-scaled
  `panel_bg_alt`) into `theme::glass_surface_tint`. It preserves the fill's
  color/alpha delta relative to the panel background, scales the requested
  tint strength by fill alpha/opacity, and raises alpha (or shifts toward the
  theme's polarity extreme only when needed) until every required contrast
  floor passes, so per-surface state/opacity still differs while contrast is
  clamped to the safe minimum. `theme::prepare_glass_tokens` and
  `theme::glass_surface_tint` validate worst-case contrast analytically over
  the full backdrop interval via composite endpoints plus explicit grids of
  pure black/white and representative midtone/saturated backdrops across all
  built-in themes and `classic`/`paper`/`blueprint`/`terminal` presets:
  `panel_text >= 4.5:1`, `panel_dim >= 3.2:1`, `focus_ring >= 3.0:1`,
  `panel_header >= 4.5:1`, `panel_disabled >= 2.2:1`, `selection_text >=
  4.5:1` over opaque/alpha-190 selected fills, and `glass_edge >= 2.0:1`.
  `glass_tint` starts at alpha >= 200 with up to a full shift toward the
  polarity extreme (without selecting an unchecked fallback base);
  `glass_edge` is selected against the tint interval.
- **Bounded cost and fallback contract:** at most one bounded capture every
  two frames (contiguous-frame reuse only; gap/resize recapture), one 128x128
  RGBA upload per drawn surface (max 64 KiB), at most six surfaces per frame,
  one persistent bounded capture target (<= 65536 pixels) plus one 128x128
  scratch texture, <= 256 KiB bounded capture readback, and CPU work bounded
  by the 128x128 crop and radius <= 3 separable box filter. Fallback is
  automatic when the setting is off, the renderer/backend/capability/window
  is unavailable, the shader fails, a rect is invalid/offscreen, a surface
  budget is exceeded, or the caller requests reduced-motion-safe fallback;
  every attempted supported surface is counted and the shared surface
  pipeline keeps its existing opaque/translucent fill + skin path in all
  fallback cases.
- **Tests, smokes, and visual states:** `test/render_glass_test.c3` covers
  NULL_TEST material validation/limits/policy/fallback/UI status;
  `test/render_glass_helpers.c3` provides shared textures/pixel checks and
  backend harness helpers; `test/render_glass_opengl_test.c3` covers OpenGL
  blur/tint/edge/refraction/rounded clip/scissor/cleanup with explicit
  display skips; `test/render_glass_opengl_backdrop_test.c3` covers
  production capture/reuse/budget/fallback/teardown;
  `test/render_glass_opengl_backdrop_pixels_test.c3` covers actual backdrop
  pixels, orientation/crop, blur, partial offscreen mapping, deterministic
  throttle from an even first frame, gap recapture, and resize invalidation;
  `test/render_glass_opengl_ui_test.c3` covers `surface_draw` budget/invalid
  rect/reduced-motion fallback integration;
  `test/render_glass_opengl_failure_test.c3` covers production shader-failure
  fallback and material shader-failure isolation; `test/ui_glass_test.c3`
  with `test/ui_glass_helpers.c3` covers mode resolution, supported rounded
  style subsets, surface fill preservation/params validation, and
  worst-case grid contrast across all themes/presets/fills;
  `test/glass_app_test.c3` covers config default/options and
  `apply_settings` mapping; `test/render_glass_vulkan_test.c3` covers Vulkan
  offscreen glass pixels and `test/render_glass_vulkan_failure_test.c3`
  covers Vulkan glass-pipeline failure leaving the backend/other materials
  working. `--render-smoke=offscreen`, `--render-smoke=vulkan`, and
  `--render-smoke=opengl` draw and pixel-check glass in addition to the
  previous materials/primitives. Six new visual states
  (`glass-panel`/`glass-overlay`/`glass-panel-light`/`glass-fallback`/
  `glass-liquid`/`glass-skin-dpi`, indices 86-91, 92 total) cover frosted
  dark/light panels with the Appearance glass setting visible, menus/overlays,
  reduced-motion liquid fallback with counted fallbacks, non-reduced active
  liquid, and 125% scale with a panel skin image; existing 86 states and
  goldens remain unchanged with the default `app.glass = "off"`.
- **Explicit follow-ups/limits:** production UI supports rounded
  `ui::surface_draw` panels/menus (`PANEL`/`MENU` with radius > 0.5 px):
  settings, palette, menus/context menus, tooltips (which use the panel
  radius), AI/Connections/browser/notifications/update notice, and any docked
  panel using a rounded panel style. `blueprint` and `terminal` presets set
  `panel_radius = 0`, so their square panels/menus, flush zero-radius docked
  edges, headers (`surface_draw_top`), app background/topbar, cards/folders/
  editor content, and custom-drawn surfaces fall back to their existing
  surfaces; glass tokens are still computed for every theme/preset.
  Cards/folders/editor content and square surfaces are documented follow-ups
  for later M3/#716/#702 adoption work. Production backdrop capture is
  OpenGL/raylib-only; windowed Vulkan glass uses the material pipeline
  (offscreen/readback tested) and full Vulkan UI backdrop capture waits for
  the M3 window/UI migration. Liquid mode is a stronger static
  blur/refraction/edge preset (no time-based animation) and falls back under
  reduced motion (`app.animations = false`), while frosted is static and
  reduced-motion-safe. Blur/refraction values and surface budgets are bounded
  constants; software-GL benchmarks on the shared host measured roughly a
  +4–5 ms/frame opt-in overhead with the full Settings panel open (off
  ~17.2–17.7 ms/frame vs frosted ~21.5–21.6 ms/frame and liquid
  ~20.4–21.7 ms/frame typical, with occasional shared-host outliers); the
  default render benchmark stays at ~16.66 ms/frame (~60 fps) and the off path
  is unchanged. See `docs/ui-architecture.md`
  for the UI setting, tokens, contrast policy, and visual-state checks.



### Platform, window, input, and DPI boundary (`std::gfx`-backed; M1c adapter subset landed)

Windowing, monitors, clipboard/cursor/drag-drop, event polling, and GPU library/
surface connection are owned by `std::gfx` (see the standard-library section
above), not duplicated in `yun::render`. The M1c adapter (`platform.c3`) landed
the window/surface subset used by the isolated Vulkan windowed smoke path; full
event/input/DPI normalization and production window replacement remain planned:

- Initialize `std::gfx::init("Yun", { .init_vulkan = true })` for the Vulkan
  window path; the M1c adapter creates one `GfxWindow` with `create_window`,
  sets Escape as the exit key, and polls `std::gfx::poll(window)`. Close and Esc
  map to the smoke close path; `WINDOW_RESIZED`/`SCALE_UPDATED` map to event
  state and a surface-changed callback; `get_size`/`get_size_in_pixels` feed
  `RenderSurfaceInfo` (pixel/logical dimensions and scale); resize/scale changes
  are re-applied through `render_configure_surface`.
- Future slices normalize `GfxEvent`/`GfxKey`/`GfxMouseButton`/mouse motion/
  scroll/key-char/focus/drop/scale events into `yun::input` snapshots and
  `ui::interaction` input. The existing deterministic virtual input and
  input-script paths continue to feed the same normalized seam.
- Feed `GfxWindow.get_size`, `get_size_in_pixels`, `GfxMonitor.scale`,
  `pixel_ratio`, and `SCALE_UPDATED` into `ui::set_dpi`/logical layout so the
  exact-pixel font atlas and `px`/`tpx` scaling stay consistent.
- Use `write_clipboard`/`read_clipboard`, `GfxMouseIcon`/cursor helpers, and
  data-drop events directly; do not add renderer-specific copies of these
  services.
- Create presentation surfaces through the backend-specific `std::gfx` helper
  (`GfxWindow.create_vulkan_surface`, `create_wgpu_surface` with `WGPU`,
  `create_metal_layer`, OpenGL/EGL context or DirectX swapchain) and let the
  renderer adapter bind its surface/context. The M1c Vulkan path calls
  `std::gfx::get_required_vulkan_extensions()` for instance creation and
  `GfxWindow.create_vulkan_surface` for the surface; `render_end_frame` submits
  and presents through the window swapchain adapter.

Compatibility-bridge contract (planned): the current raylib/GLFW path keeps its
window until `std::gfx` event/DPI/clipboard/drop/cursor parity and an OpenGL
renderer adapter are proven. During migration both window providers normalize
into the same `src/input`/`ui::interaction` state; only one window system runs
in a process. The `std::gfx`-backed Vulkan window is the target for #627.
Window/framebuffer metrics are passed to `yun::render` through a small
`RenderSurfaceInfo` value; no `RenderWindow`/`RenderInputEvent` abstraction
should duplicate `std::gfx`.

### Resources, textures, render targets, and batches (M2a resources landed in #690; M2b text landed in #691; M2c materials landed in #692; batching/UI migration planned)

```c3
enum RenderBufferKind : int { VERTEX, INDEX, UNIFORM, STORAGE, INSTANCE }
enum RenderMemoryKind : int { DEVICE, HOST_VISIBLE, HOST_READBACK }

struct RenderBufferDesc { usz size; RenderBufferKind kind; RenderMemoryKind memory; }
struct RenderSamplerDesc { bool filter_linear; bool clamp_to_edge; }

struct RenderTextureDesc
{
	int width;
	int height;
	RenderPixelFormat format;
	bool filter_linear;
	bool clamp_to_edge;
	int mip_levels;
	uint usage;
}

struct RenderTextureUpload { int x; int y; int width; int height; void* pixels; usz row_stride; }

struct RenderTargetDesc
{
	int width;
	int height;
	RenderPixelFormat color_format;
	RenderPixelFormat depth_format;
	int samples;
}

RenderBuffer  render_buffer_create(RenderBufferDesc desc, RenderError* error);
bool          render_buffer_destroy(RenderBuffer buffer);
bool          render_buffer_write(RenderBuffer buffer, usz offset, void* data, usz size, RenderError* error);
bool          render_buffer_read(RenderBuffer buffer, Allocator allocator, char[]* out_data, RenderError* error);

RenderSampler render_sampler_create(RenderSamplerDesc desc, RenderError* error);
bool          render_sampler_destroy(RenderSampler sampler);

RenderTexture render_texture_create(RenderTextureDesc desc, RenderError* error);
bool          render_texture_destroy(RenderTexture texture);
bool          render_texture_upload(RenderTexture texture, RenderTextureUpload upload, RenderError* error);
bool          render_texture_readback(RenderTexture texture, RenderPixelFormat format, Allocator allocator,
				      char[]* out_pixels, RenderError* error);

RenderTarget  render_target_create(RenderTargetDesc desc, RenderError* error);
bool          render_target_destroy(RenderTarget target);
bool          render_target_reconfigure(RenderTarget target, RenderTargetDesc desc, RenderError* error);
bool          render_target_resize(RenderTarget target, int width, int height, RenderError* error);
bool          render_target_readback(RenderTarget target, RenderPixelFormat format, Allocator allocator,
				     char[]* out_pixels, RenderError* error);
bool          render_begin_frame_target(RenderTarget target, RenderColor clear, RenderError* error);
void          render_draw_list_texture(RenderDrawList* list, RenderTexture texture, Rect rect, RenderColor tint);
```

`RenderBatch` is the unit between UI draw recording and backend submission: one
pipeline/material, one or more bound textures, a scissor/clip state, and
instance/vertex ranges. UI code emits primitives or instance records rather
than opening GPU state; the backend decides whether to instance, tessellate, or
emit triangles. The compatibility backend can translate the same batch to
raylib/rlgl calls, while Vulkan records device buffers/pipelines.

```c3
enum RenderDrawPrimitive : int
{
	RECT,
	ROUNDED_RECT,
	ROUNDED_RECT_LINES,
	LINE,
	CIRCLE,
	TRIANGLE,
	TEXTURE,
	TEXT,
	CLIP_PUSH,
	CLIP_POP,
}

struct RenderDrawList
{
	List{RenderDrawCommand} commands;
	RenderPipeline pipeline;
	RenderTexture texture;
};

void render_draw_list_begin(RenderDrawList* list, RenderPipeline pipeline, RenderTexture texture);
void render_draw_list_submit(RenderDrawList* list);
```

### Text/font atlas and images (M2b text landed in #691; M2c materials landed in #692; UI migration planned)

```c3
struct RenderFontDesc
{
	String path;          // empty -> bundled JetBrains Mono (regular or bold)
	bool bold;
	int default_pixel_size;
	int atlas_page_size;
	int max_pages;
	int max_glyphs;
}

struct RenderFontMetrics
{
	float ascent;
	float descent;
	float line_height;
	float glyph_height;
}

struct RenderGlyph
{
	int codepoint;
	int pixel_size;
	float advance;
	float bearing_x;
	float bearing_y;
	int atlas_page;
	int atlas_x;
	int atlas_y;
	int width;
	int height;
	bool missing;
	bool valid;
}

struct RenderTextDraw
{
	RenderFont font;
	int pixel_size;
	String text;
	Vec2 position;
	float scale;
	float rotation_radians;
	RenderColor color;
}

RenderFont render_font_load(RenderFontDesc desc, RenderError* error);
bool       render_font_destroy(RenderFont font);
int        render_font_has_glyph(RenderFont font, int codepoint);
bool       render_font_glyph_ex(RenderFont font, int pixel_size, int codepoint,
				RenderGlyph* out, RenderError* error);
RenderGlyph render_font_glyph(RenderFont font, int pixel_size, int codepoint);
bool       render_font_metrics(RenderFont font, int pixel_size, RenderFontMetrics* out,
			       RenderError* error);
bool       render_font_measure(RenderFont font, int pixel_size, String text,
			       float* width, float* height, RenderError* error);
bool       render_font_measure_scaled(RenderFont font, int pixel_size, float scale,
				      String text, float* width, float* height, RenderError* error);
RenderTexture render_font_atlas(RenderFont font, int page);
bool       render_font_atlas_info(RenderFont font, int page, RenderFontAtlasInfo* out,
				  RenderError* error);
bool       render_font_get_diagnostics(RenderFont font, RenderFontDiagnostics* out);
bool       render_text_set_atlas_budget(usz bytes, RenderError* error);
usz        render_text_atlas_budget_bytes();
usz        render_text_atlas_used_bytes();
bool       render_draw_list_text_ex(RenderDrawList* list, RenderTextDraw draw, RenderError* error);
bool       render_draw_text(RenderDrawList* list, RenderFont font, int pixel_size, String text,
			    float x, float y, RenderColor color, RenderError* error = null);
```

Fonts own bounded exact-pixel glyph cache/atlas pages and coverage queries;
rasterization stays on CPU (raylib `LoadFontData` isolated in
`src/render/text_raster.c3`) behind `RenderFont`, while layout/selection
semantics belong to `yun::ui` (#676). Glyph atlas textures are ordinary
`RenderTexture` resources, so upload/destroy lifetimes follow the render
resource rules. Still-image and GIF decoding stays in `yun::image` (including
`stb` JPEG fallback) and uploads into `RenderTexture`; frame arrays for
animated skins remain bounded by `src/skin/budget.c3`. No UI code should call
raylib or GPU APIs directly once a surface is migrated; core workspace and UI
text use the #691 `RenderFont` seam with per-size raylib-layout faces and
ASCII prewarm (#715), with bounded LRU face eviction/recovery and retained
warm retries, falling back to raylib for scaled non-ASCII text, missing/invalid
faces, non-default font padding, and unsupported layout faces, while top-level
UI panels/overlays and selectable text still use the raylib path until their
migration adopts the seam.

### Transforms, clipping, and materials (M2c clip stack and built-in materials landed in #692; UI transform/consumer migration planned)

```c3
struct RenderTransform
{
	Vec2 translation;     // std::math::vector; matches RLVector2 at adapter boundary
	Vec2 scale;           // zero components normalize to 1.0
	float rotation_radians;
}

struct RenderClipStack
{
	Rect[RENDER_MAX_CLIPS] rects;
	int count;
}

struct RenderClipScissor { int x; int y; int width; int height; }

struct RenderMaterialDesc
{
	RenderMaterialKind kind; // NONE, ROUNDED_SURFACE_CLIP, INNER_SHADOW
	RenderMaterialParams params;
}

struct RenderMaterialParams
{
	Rect rect;
	float radius;
	RenderMaterialClipMode clip_mode; // FULL, TOP_ONLY, BOTTOM_ONLY
	RenderColor color;
	float fade;
	RenderTransform transform;
}

Rect render_clip_intersection(Rect a, Rect b);
bool render_clip_to_scissor(Rect clip, int target_width, int target_height, RenderClipScissor* out);
bool render_clip_stack_push(RenderClipStack* stack, Rect rect);
bool render_clip_stack_pop(RenderClipStack* stack);
Rect render_clip_stack_current(RenderClipStack* stack);
Rect render_transform_rect(Rect rect, RenderTransform transform);

RenderMaterial render_material_create(RenderMaterialDesc desc, RenderError* error); // 0 on error
bool           render_material_destroy(RenderMaterial material);
bool           render_material_set_params(RenderMaterial material, RenderMaterialParams params, RenderError* error);
bool           render_material_get_params(RenderMaterial material, RenderMaterialParams* out, RenderError* error);
bool           render_material_set_vec4(RenderMaterial material, String name, Vec4 value, RenderError* error = null);
bool           render_material_set_float(RenderMaterial material, String name, float value, RenderError* error = null);
void           render_draw_list_material(RenderDrawList* list, RenderMaterial material, RenderTexture texture, RenderColor tint);
```

Transforms, clips, and vertices use `std::math` types (`Vec2`/`Vec3`/`Vec4`,
`Rect`, `Mat4`/`Quat` where 3D projection or rotation is needed) rather than
parallel geometry types. The shared clip stack is used by draw lists, the
interaction hit-testing stack, and both adapters: screen-space rects intersect
in logical coordinates, world-space clips are transformed through the shared
`RenderTransform` math. Draw-list geometry and clip-stack rectangles are in
caller/target pixels: adapters pass the current clip through the shared
`render_clip_to_scissor` clipping conversion against target pixel dimensions
and do not implicitly apply DPI scaling. When callers author logical UI
coordinates at a non-1 DPI scale, convert clip rectangles with the pure
`render_clip_to_physical`/`render_clip_to_physical_xy` helpers (and scale
geometry) before recording/submitting; this explicit target-pixel contract is
covered by clip helper tests. `render_clip_to_scissor` clamps to target bounds
and uses floor for left/top plus ceil for right/bottom so fractional clips
conservatively cover partially covered edge pixels consistently across render
adapters and UI draw clipping (this can expand a fractional clip by up to 1 px
per edge versus truncation; all 81 visual goldens remained unchanged at #692
landing, before #624 appended five top-bar states for 86 total). Materials
carry typed parameter blocks;
Vulkan uses offline SPIR-V with fragment push constants, OpenGL uses the
compatibility GLSL shaders, and `NULL_TEST` records deterministic material and
clip diagnostics. The built-ins port the existing skin shader effects
(`skin::draw_screen` rounded clip and `skin::draw_world_inner_shadow` inner
shadow from `src/skin/lifecycle.c3`/`src/skin/draw.c3`) into the render
boundary, while production skin drawing stays unchanged until M3. Material rotation
transforms are explicitly unsupported (translation/scale are supported);
blur/glass/offscreen scenes were deferred here and later landed in #629 (see
the glass/backdrop slice above).

### Frame lifecycle (planned)

```c3
bool render_begin_frame(RenderTarget target, RenderError* error);
void render_begin_pass(RenderTarget target, RenderClearColor clear);
void render_end_pass();
bool render_end_frame(RenderError* error); // submit; present via std::gfx window/swapchain
```

- **DPI/framebuffer resolution:** renderer resources/fonts use exact pixel sizes; `std::gfx` monitors/DPI events feed logical layout and `ui::set_dpi`, while render targets use physical pixels. The renderer does not reimplement monitor discovery.
- **Windowed M1c path:** the isolated smoke uses
  `render_init_kind_windowed(RenderBackendKind.VULKAN, window, ...)`,
  `render_configure_surface(RenderSurfaceInfo, ...)`, and `render_end_frame`
  (acquire/submit/present); `render_presentation_info` reports swapchain
  diagnostics. Core workspace frame recording and workspace/UI text, icon,
  minimap, and style migrations landed in #715; full window/input and
  UI/overlay migration remain later work (#702/#716).

For deterministic tests and CI, `NULL_TEST` records commands
without a GPU; an offscreen render target provides pixel capture for visual
checks without window-system screenshots. The compatibility backend can
implement capture through the existing screenshot path until offscreen targets
are available, but the test interface is backend-neutral.

### Boundary with #675-#679

- Shared UI/interaction code (`src/ui/`, #675-#679) consumes `yun::render`
  draw commands and `ui::interaction`; it must not add direct
  `raylib6::rl`/rlgl/GL calls. New geometry/vector/easing code uses
  `std::math` instead of local duplicates.
- Input routing/focus/hover/capture belongs to #675; the backend only supplies
  normalized pointer/key/text/wheel/focus/drop events and cursor/clipboard
  services.
- Selectable/copyable text (#676) owns text layout/selection semantics and uses
  the `yun::render` text/font APIs landed in #691 (`render_font_measure`,
  glyph queries, `RenderTextDraw`); it must not depend on Vulkan/GLSL specifics.
  #691 keeps UI selection/layout untouched, so adopting the renderer seam in
  `src/ui/selectable_text*` remains a follow-up migration.
- Shared interactive components (#677) build on the #675 context and
  `yun::render` primitives; the lean shared layer provides layout/scroll/clip/elision
  helpers, the component state contract and accurate registry, and shared
  button/chip/list-row/menu-item/overlay-list/text-field/loading-glyph pieces; accessibility/semantics (#678) attach stable IDs/roles to the
  same interaction tree; deterministic capture tests (#679) drive `input`
  snapshots and offscreen `yun::render` targets.
- Existing migrated surfaces keep their behavior under the raylib/OpenGL
  compatibility backend; new surfaces cannot bypass the boundary.

## WebGPU feasibility and decision (#628)

### #628 decision

**Gate outcome: FAIL — keep WebGPU as research only; do not ship it as a
selectable production backend now.** Production keeps raylib 6 / OpenGL as the
default and the #627 Vulkan-first path as the committed backend target, with
the raylib/OpenGL compatibility fallback. No `RenderBackendKind.WGPU`, backend
tag, `--renderer=webgpu` value, dependency, CI job, golden, or runtime file is
added by #628.

The feasibility spike is isolated under `spikes/webgpu/` (see its
[README](../spikes/webgpu/README.md) and opt-in
[`run.sh`](../spikes/webgpu/run.sh)); it is not built by `project.json` or CI.
The gate was evaluated before the #627 UI-migration prerequisite completed;
the decision is therefore conservative: the evidence below does not justify
the dependency, binding, packaging, and CI burden for a second GPU backend
while Vulkan-first + OpenGL fallback already covers the primary targets.

### Verified prototype evidence (local, Linux x86_64)

Environment: C3 0.8.7, system `wgpu-native` 29.0.1.1 (`/usr/include/webgpu`,
`libwgpu_native.so`, `libwgpu_native.a`), NVIDIA GeForce GTX 1650 Ti via the
Vulkan backend (adapter type discrete, `maxTextureDimension2D` 8192). The
prototype was built with `c3c compile -O2` against the unchanged production
`src/render/{model,draw,backend,resources,target_api}.c3` front end, a backend
table implementing the #626 function-pointer contract, and a minimal hand-written
subset of the `webgpu.h` v29 C ABI (`spikes/webgpu/bindings_types.c3`,
`bindings_structs.c3`, and `bindings_api.c3`, about 780 lines total; hand-written
from the upstream `webgpu.h`, BSD-3-Clause, Copyright 2019-2023 WebGPU-Native
developers, with provenance/license notes in the spike README and file headers).
Because production has no WebGPU enum
member or backend tag yet, the spike installs its backend through the
`NULL_TEST` selection and handle tag as an explicit prototype-only placeholder;
no production source was modified.

- `spikes/webgpu/run.sh` passed **81 checks** on the final tree:
  offscreen clear, colored rectangles, grid lines (`RECT_LINES`/`LINE`),
  clip push/pop scissor, triangle (spike extension), RGBA8 texture upload +
  readback round trip, unclipped and clipped textured quads, R8 glyph atlas
  with sub-UV/tint glyph draws (spike extension), render-target create/resize/
  readback, default-target resize, fractional clip floor boundaries, zero-thickness
  line/`RECT_LINES` skip semantics, and explicit unsupported-resource errors.
- Failure/availability paths are explicit and tested: `WGPU_SPIKE_FORCE_UNAVAILABLE=1`
  returns 77 and `run.sh` reports `SKIPPED`; `WGPU_SPIKE_FORCE_BACKEND_FAILURE=1`
  (post-device failure) exits nonzero and is never mapped to `SKIPPED`; custom
  `WGPU_NATIVE_LIB_DIR` builds embed a RUNPATH for and prepend `LD_LIBRARY_PATH`,
  require `WGPU_NATIVE_VERSION=29.x` when pkg-config metadata is for a different
  directory, and reject mismatched versions; missing libraries skip explicitly.
- Runtime WGSL compilation works with no external shader compiler: three WGSL
  shaders are compiled in-process by wgpu-native at backend init; no network or
  runtime tool dependency was needed. The prototype does not request or test
  the SPIR-V shader-source instance feature.
- Measured build/package cost on this host: clean `run.sh` build about 1.47 s
  wall; dynamically linked spike binary 678,208 bytes versus a 413,208-byte C3
  `-O2` hello baseline; `libwgpu_native.so` 7,783,856 bytes (7.43 MiB, NEEDED
  libc/libm/libgcc_s, no link-time Vulkan; drivers are loaded at runtime);
  `libwgpu_native.a` 47,716,952 bytes; static-linked spike binary 13,880,784
  bytes (13.24 MiB); installed system package 53.25 MiB. The upstream
  wgpu-native v29.0.1.1 release zips are 15.96 MB (Linux x86_64), 13.73 MB
  (macOS aarch64), and 17.06 MB (Windows x86_64 MSVC) compressed; debug zips
  are 41–88 MB.
- `wgpu-native` 29.0.1.1 aborts with a Rust panic
  (`Unsupported timed WaitAny features specified`) when an instance requests the
  `TimedWaitAny` instance feature used by the Dawn/BamboUI wait pattern. The
  prototype uses `AllowProcessEvents` callback mode plus an explicit
  `wgpuInstanceProcessEvents` pump; this is a concrete ABI/behavior difference
  that any production C3 binding must own and test.
- `std::gfx` source inspection shows `GfxWindow.create_wgpu_surface` exists
  behind the `WGPU` feature (`-D WGPU`) for X11, Wayland, Win32, Cocoa/Metal,
  and WASM. Its `WgpuSurfaceDescriptor` has only `nextInChain` while the v29
  header requires `nextInChain` plus a `StringView label`, and `std::gfx` does
  not wrap instance/device creation, surface configure/get-current-texture,
  swapchain present, or readback. Upgrading that ABI and adding presentation
  APIs would be additional #627/#628 work; the prototype is offscreen-only and
  does not exercise window presentation.

### Verified gaps versus raylib/Vulkan capabilities

The prototype proves the #626 draw/resource model can be driven by a WebGPU
implementation for a bounded scene, and records what is missing before parity:

- **Presentation/window/DPI:** `init_windowed`/`configure_surface` return
  `UNSUPPORTED`; no `std::gfx` surface binding, swapchain, resize present,
  input/DPI normalization, or readback-from-swapchain path exists.
- **Draw list/API fit:** `RenderDrawList` has no `TRIANGLE`, `TEXT`, UV-rect,
  or material commands; triangle and atlas-glyph draws use spike-only
  extensions, not the production API. Rounded rectangles are drawn as plain
  rectangles (no SDF/analytic AA), lines have no caps/joins, and each command
  creates a vertex buffer (no batching/instancing, uniforms, or material blocks).
  Clip/scissor conversion used the then-current non-negative truncation
  boundaries of production Vulkan (the shared render conversion now floors
  left/top and ceils right/bottom for fractional coverage), and
  zero/non-positive line/`RECT_LINES` thickness is skipped (tests cover
  fractional clips and zero-thickness lines).
- **Resources:** public buffer and sampler resources return `UNSUPPORTED`
  (capability bits not advertised); textures reject mip levels > 1; render
  targets support RGBA8 color with no depth attachment, no MSAA, no
  render-target sampling, and no BGRA8 target pipeline; only a basic offscreen
  capture readback path exists. The 128 MiB skin/asset upload seam and visual
  suite were not run on WebGPU.
- **Text/materials/glass:** no `RenderFont`/font atlas resource, shaping,
  subpixel coverage, rounded-clip/inner-shadow materials, blur/backdrop/pyramid
  targets, or glass/vibrancy materials. WebGPU does not supply these
  automatically; the BamboUI comparison shows they require independent
  multi-pass/effect infrastructure (barriers, backdrop captures, mip maps,
  shader variants) comparable to the Vulkan/#629 work.
- **Parity/performance:** no full visual-suite capture, semantic snapshot
  comparison, input-script run, benchmark, batch/draw-call count, GPU timing,
  or device-loss/fallback exercise was performed. The 81 prototype checks are a
  smoke suite, not a parity or performance gate.

### Implementation options and costs

| Option | ABI/C3 integration | Binary/download and build cost | Platform and risks |
| --- | --- | --- | --- |
| **wgpu-native 29.0.1.1** (chosen for the prototype) | C `webgpu.h`/`wgpu.h`; MIT/Apache-2.0; Rust implementation behind a C ABI; runtime embedded Naga compiles WGSL; SPIR-V needs `ShaderSourceSPIRV` instance feature | Prebuilt release zips 13.7–17.1 MB compressed for Linux/macOS/Windows (debug 41–88 MB); local `.so` 7.78 MB, `.a` 47.7 MB; static spike +13.24 MiB; clean prototype build 1.47 s; no Rust toolchain needed when using prebuilt libs | Upstream has Linux/macOS/Windows/mobile release assets, but local verification is Linux Vulkan only; v29 timed-wait panic and header ABI churn (StringView/callback structs) add binding maintenance; C3 bindings must be hand-maintained or upgraded |
| **Dawn** (`google/dawn` v20261229.211901 inspected) | C/C++ `webgpu.h` + C++ wrapper; BSD-3-Clause; Tint compiles WGSL/SPIR-V; C ABI usable in theory but C++ implementation and build | Nightly best-effort prebuilt assets (not signed/guaranteed): Ubuntu Release 25.97 MB compressed / Debug 636.6 MB; Windows Release 110.2 MB; macOS Release 11.94 MB; headers 12.50 MB; Apple xcframework 26.86 MB. Extracted Ubuntu archive: 90 MB total, `libwebgpu_dawn.a` 43.33 MB static, `bin/tint` 16.19 MB; source/cmake toolchain is C++20/CMake/Depot-style and heavier than C3 needs | Metal/D3D12/Vulkan coverage is a Dawn strength (BamboUI uses it, including runtime Tint vs baked SPIR-V), but the C++ build/link/runtime payload and CI tooling cost are higher than wgpu-native for Yun; static C++ library adds link/runtime constraints; not prototyped locally |
| **`c3lang/webgpu` vendor package 1.0.0** (inspected from registry) | C3 binding package for `webgpu-headers`; 30.1 MB compressed c3l, 113.9 MB unpacked; bundles `libwgpu_native.a` only for linux-x64 (45.1 MB), macos-aarch64 (26.7 MB), and windows-x64 (42.0 MB); manifest links `wgpu_native` on all targets | Prebuilt static libs would avoid hand-writing bindings, but the package is large to vendor and has no linux-aarch64 or macOS-x64 binaries; extracted bindings use the older `ZString`/direct-callback ABI, not the v29 StringView/callback-info ABI, so they are not drop-in for current wgpu-native headers | Would need version/ABI upgrade and larger target archive coverage before consideration; pulling/fetching at build time violates the offline-build requirement; not adopted |
| **Native Metal/Vulkan (Raven pattern)** | C11 native platform backend + dynamic backend table; no WebGPU/Dawn/wgpu-native dependency | Raven reports a ~1.3 MB stripped shared library including fonts, runtime-loaded Vulkan, and native Metal on Apple; Metal compiles MSL at runtime from sources (avoids Xcode `metal` compiler); custom SPIR-V effects do not run on Metal | Native Metal is the smallest/most direct macOS path if chosen, but requires separate MSL shaders/effects (Raven ports GLSL to MSL line by line and warns and degrades SPIR-V effects). Vulkan/MoltenVK is the existing #627 path; WebGPU would not remove this platform shader split |

C3 ecosystem search: `c3c fetch-list` lists `c3lang/webgpu` (above) and no other
WebGPU binding package; the vendored Vulkan bindings under `lib/vulkan.c3l`
remain the only shipped GPU API bindings.

### Reference takeaways (WebGPU-specific)

- **BamboUI** (Apache-2.0, C++20, Dawn/WebGPU, GLFW, HarfBuzz/FreeType/ICU):
  proves WebGPU is viable for a full instant-pass UI renderer and glass/blur
  effects, with one instanced pass per family (SDF rects, glyph atlas,
  images, triangles in one render pass), WGSL by default with runtime Tint
  compilation and optional baked SPIR-V (`BAMBOO_SPIRV`), explicit effect
  barriers and a reusable backdrop mip-pyramid service for blur/vibrancy/
  liquid glass, and headless `Embedded::offscreen` returning premultiplied
  RGBA plus a C ABI. Costs are a C++20/Dawn/GLFW/HarfBuzz/FreeType/ICU stack
  with pinned Dawn downloads/vendoring, Linux/Windows support with macOS
  experimental, and no MSAA (analytic SDF AA). Takeaway: the batching, atlas,
  and effect-barrier ideas are useful for Yun independent of WebGPU; adopting
  Dawn/WebGPU brings a heavy C++ toolchain and still leaves glass/material
  work to #629.
- **iced** (MIT, Rust): renderer-agnostic `Renderer` trait with `iced_wgpu`
  (Vulkan/Metal/DX12) as primary and `iced_tiny_skia` as software fallback
  through a `Renderer<A, B>` `Primary`/`Secondary` enum (`renderer/src/fallback.rs`),
  plus a null renderer `()` for tests/headless. Takeaway: the valuable pattern
  is explicit preferred-vs-software fallback separation and a null/recording
  backend, not wgpu itself; Yun already has `NULL_TEST`, the OpenGL
  compatibility fallback, and structured backend selection, with no Rust
  runtime dependency allowed.
- **gpui-kit** (Rust/GPUI, AccessKit): separates unstyled behavior/state from
  styling; stable IDs/scopes; headless UI integration tests drive real
  pointer/key/scroll events and assert state, focus, layout, and accessibility
  through native properties; docs explicitly note snapshots cannot inspect
  pixels and visible rendered text/labels are not inferred from accessibility
  queries; pixel checks need a separate real renderer and platform skips.
  Takeaway: a WebGPU/pixel prototype does not validate interaction or
  accessibility; Yun must keep semantic/headless tests (#675-#679) separate
  from backend pixel checks, and not treat the 81 spike checks as UI parity.
- **Raven** (Apache-2.0, C11): native Win32/X11/Wayland/Cocoa windows, Vulkan
  loaded at runtime on Linux/Windows (no link-time Vulkan, headers fetched or
  SDK at configure), native Metal on macOS/iOS using runtime-compiled MSL
  (no Xcode offline compiler), and a backend table of functions (~1.3 MB
  stripped shared library including fonts). Custom SPIR-V viewport effects
  cannot run on Metal and are drawn as warning rectangles unless the Vulkan
  (MoltenVK) backend is requested. Takeaway: a small native platform backend
  and dynamic function table are proven and avoid a 7–14 MB WebGPU runtime;
  the real cross-backend cost is shader/effect semantics across SPIR-V and
  MSL, which WebGPU would only move to WGSL vs SPIR-V/MSL rather than remove.

### Platform and product-fit comparison

- **Linux:** verified wgpu-native Vulkan offscreen path on this host; no
  software adapter (lavapipe) was installed/tested. CI would need a pinned
  wgpu-native library plus a software Vulkan driver (or another adapter) and
  an explicit skip/fail policy; neither is in CI today.
- **Windows:** wgpu-native release assets cover x86_64 (MSVC/GNU), aarch64,
  and i686; expected D3D12 via wgpu-native and `std::gfx` Win32/HWND surface
  hook, but neither D3D12 nor WARP software fallback was built or tested
  locally. Dawn's Windows Release archive is 110 MB compressed.
- **macOS/iOS:** wgpu-native/Dawn support Metal, and `std::gfx` has
  `create_metal_layer` and a `create_wgpu_surface` path; none of it was
  exercised locally (no macOS host). The v29 descriptor ABI gap and absent
  swapchain/present wrapper must be fixed first. Separately, native Metal via
  `std::gfx`/Raven pattern remains the smaller alternative for Apple targets.
- **Fallback/glass/materials:** WebGPU has no built-in software fallback
  guarantee; a fallback would still be the raylib/OpenGL path (two renderer
  stacks to validate). Glass/blur requires render targets, sampling, multi-
  pass barriers/mipmaps, and shader variants; the prototype only clears/draws
  to one RGBA8 target with no depth/MSAA/mips. WebGPU therefore does **not**
  reduce the separate Metal/MoltenVK decision unless Yun were to make WebGPU
  the primary cross-platform renderer; the evidence does not justify replacing
  the already-landed Vulkan path.

### Gate criteria outcome

| Criterion | Outcome | Evidence |
| --- | --- | --- |
| Runtime/library choice | **Not approved** | wgpu-native chosen for the bounded prototype, Dawn rejected for cost/C++ toolchain, `c3lang/webgpu` rejected for stale ABI/limited target archives; binding maintenance remains a real cost |
| Platform coverage | **Incomplete** | Linux Vulkan offscreen verified; Windows/macOS only upstream asset/source inspection; `std::gfx` WGPU surface descriptor misses v29 `label` and lacks swapchain/presentation APIs |
| Headless CI | **Incomplete** | Offscreen readback verified on local discrete Vulkan; no software adapter tested/installed; no CI package or pinned binary strategy; prototype script explicitly skips when library/adapter is unavailable |
| Shader tooling | **Partial** | Three runtime WGSL shaders compile in-process with no tool/network; SPIR-V path untested; no offline WGSL compiler (`tint`/`naga`) installed or wired; dual WGSL vs Vulkan SPIR-V material maintenance unresolved |
| Build/packaging cost | **Fails cost bar** | +7.78 MB shared runtime or +13.88 MB static binary (vs 0.41 MB C3 baseline) per platform; 47.7 MB local static archive; 30–114 MB C3 vendor package or 26 MB–110 MB Dawn archives; no CI baseline |
| Performance/parity | **Unmet** | No full visual-suite parity, semantic snapshots, benchmarks, or batch/draw-call/GPU measurements; prototype rebuilds vertex buffers per command |
| Maintenance/risk | **Fails gate** | v29 `TimedWaitAny` panic, ABI churn, hand-written binding subset, placeholder `NULL_TEST` tag/kind, no owner/upgrade plan, device-loss/fallback untested |
| Product fit | **Fails gate** | No clear need beyond Vulkan-first + OpenGL fallback; WebGPU does not remove Metal/MoltenVK decision unless adopted as the primary renderer, which costs/risks do not justify now |

### Risks, fallback behavior, and follow-ups

**Risks accepted by keeping research-only:** ABI/version coupling to
wgpu-native/Dawn and C3 bindings; release packaging of a 7–14 MB native
library per platform; headless CI driver/library availability; duplicate
WGSL vs SPIR-V/GLSL shader and material work; untested Windows/macOS output;
and risk of adding a third production renderer before the #627 UI migration
and parity gates finish.

**Fallback behavior:** Production stays on raylib 6 / OpenGL for all existing
targets and goldens; the Vulkan-first backend for Linux/Windows remains the
#627 path with OpenGL fallback; `--renderer=webgpu` is intentionally invalid
and no WebGPU code is linked or loaded. The prototype is explicit about
skips: missing `c3c`/wgpu-native/29.x ABI/driver/adapter prints `SKIPPED`
without faking success; present-but-broken tests exit nonzero. If the decision
is reopened, a new explicit gate must approve a production dependency,
`RenderBackendKind.WGPU` and handle tag, window/surface integration through
`std::gfx`, CMake/CI pinning, and a per-backend visual/benchmark plan before
promotion.

**Follow-up stories (not opened by #628):**

1. macOS rendering path decision (#627, #629 prerequisite): compare native
   Metal (`std::gfx::create_metal_layer`, Raven-style dynamic backend table
   and runtime MSL) against MoltenVK over the existing Vulkan/SPIR-V path;
   record shader/effect compatibility and package size before choosing.
2. If WebGPU is ever reopened: upgrade `std::gfx`'s WGPU surface descriptor to
   the current header (`label`/ABI) and add instance/device/config/present
   wrapper coverage, plus a pinned wgpu-native/Dawn release asset policy with
   Linux/Windows/macOS CI and software-adapter (lavapipe/WARP) checks.
3. Shader/material policy (used by #629 glass): keep Vulkan offline SPIR-V
   as the reference material path; evaluate WGSL runtime vs offline Tint/Naga
   only if a WebGPU or browser target is approved, and account for dual-source
   material maintenance (BamboUI/Raven demonstrate the cost).
4. Prototype retention/cleanup: retain `spikes/webgpu/` as archived #628
   evidence during #627/#629 work (not built by `project.json`/CI); remove it
   when this decision is superseded by a new approved rendering decision or when
   archived spike directories are retired; any reopening uses a separately
   approved slice with the production renderer enum/tag, pinned library, and CI/
   package plan.

## Baseline metrics and visual-equivalence strategy

### Existing baseline

- Static code counts in the inventory table above (`de1df6d`).
- Runtime baseline reference: `docs/contributing/performance-baseline.md`
  records a 0.6.0 pre-optimization baseline (O0/O2 frame timings, software GL,
  startup, memory) and its caveats; `docs/contributing/benchmarking.md` defines
  the reproducible O2 workflow. Current 0.7.2 measurements should be captured
  with the same commands before #627 lands and again after.
- Visual baseline: 92 deterministic states in `VISUAL_STATE_NAMES` /
  `scripts/visual-check.sh` (86 pre-#629 states plus the six #629 glass/
  fallback/liquid/skin-dpi states), manifest + semantic snapshots, Linux software-GL
  goldens under `test/visual/golden/linux-x64/` compared with perceptual
  tolerance (`--channel-tolerance 3`, `--max-diff-ratio 0.001`).

### Metrics to capture per backend and slice

- Frame: average/min/max/p95 CPU wall time, over-16.7 ms count, update/draw/scan
  split, and spin-free CPU work per frame (do not rely only on the 60 fps cap).
- GPU: submit/present wait, draw calls/batches, triangles/instances, texture
  uploads, glyph atlas pages/bytes, and render-target count when timestamp/
  counter queries are available.
- Memory: process RSS, texture/atlas budget bytes (`src/skin/budget.c3`),
  backend object counts, and startup-to-first-frame time.
- Correctness: visual-suite manifest/semantic snapshot parity, 92-state PNG
  golden comparison (or explicit per-backend golden policy), input-script
  assertions, and fallback-switch results (`auto`, `vulkan`, `opengl`, forced
  failure/missing driver).

### Visual-equivalence and fallback validation

1. **Compatibility reference:** run the existing 92-state visual suite against
   the raylib/OpenGL backend and keep its Linux software-GL goldens as the
   reference while surfaces move to `yun::render`.
2. **Recording/null testing:** #627 adds a `NULL_TEST` backend plus unit tests
   for draw lists, clip stacks, layer ordering, resource lifetimes, and
   fallback selection; this catches command-level regressions without a GPU.
3. **Offscreen capture:** each real backend renders the same deterministic
   states to an offscreen target and reads back pixels; the harness must not
   depend on OS cursor warping or window screenshots. #679 owns deterministic
   pointer/focus isolation so captures are independent of physical hover.
4. **Per-backend goldens:** once Vulkan output is stabilized, store and review
   Linux Vulkan software/GPU goldens separately from the OpenGL reference;
   compare semantic snapshots and screenshots; allow only reviewed intentional
   differences (e.g. rasterization/SDF edge pixels) with documented tolerance.
5. **Fallback switching:** exercise startup with Vulkan available, Vulkan
   missing/denied, surface creation failure, device loss/swapchain failure, and
   explicit `--renderer=opengl`; `auto` must fall back cleanly with a user
   message and still render the visual states.
6. **Benchmarks:** capture O2 micro + synthetic render + warm/cold project-open
   measurements on the same host/build; record raw logs/metadata; no numeric
   pass/fail thresholds on shared CI runners.

## Migration plan and follow-up breakdown

| Milestone | Owner issue(s) | Deliverable / exit criteria |
| --- | --- | --- |
| M0: Decision spike | #626 | This document, inventory, reference evaluation, planned API, baseline/strategy, follow-up breakdown; no production rendering changes |
| M1: Boundary + vertical slice | #627 | M1a (#684) landed core types/selection/draw-list/clip recording/`NULL_TEST`/minimal raylib adapter; M1b (#686) landed runtime-loaded Vulkan offscreen target, offline SPIR-V rect/line/clip pipeline, readback pixels, and `--render-smoke=offscreen`; M1c (#688) landed the thin `std::gfx` window/surface adapter, `GfxWindow.create_vulkan_surface`, Vulkan swapchain/presentation with resize/out-of-date/suboptimal recreation and readback, and isolated `--render-smoke=vulkan`. Remaining M1 work is full window/input/DPI normalization and UI/surface migration; unit tests cover the non-window/error paths and the windowed smoke covers display validation |
| M2: Textures/text/materials/clip | #627, #629 (render-target prerequisite) | M2a resources landed in #690: backend-neutral buffers/textures/samplers/render targets, image/GIF budget-bounded upload seam, Vulkan/OpenGL/NULL_TEST adapters, and textured-quad readback. M2b text landed in #691: `RenderFont`, bounded exact-pixel glyph atlas pages, measurement, text draw commands, NULL_TEST/OpenGL/Vulkan parity and readback. M2c clip/materials landed in #692: shared `RenderClipStack` (draw lists + interaction + `layout_box` draw clips + adapters + diagnostics/DPI/transforms), built-in rounded-surface-clip/inner-shadow materials ported to offline SPIR-V and compatibility GLSL, NULL/OpenGL/Vulkan adapters, pixel tests, and smoke checks. Remaining M2 work is mod draw API adaptation, UI transform consumer migration, and input/window services behind `std::gfx` |
| M3: Surface migration | #627, #675-#679 | M3b core workspace migration landed in #715: canvas/grid, project/folders/cards, card/editor/imports/minimap/mods, workspace text (per-size `RenderFont`, DPI/scaled ASCII), icons (preloaded `RenderTexture` cache), workspace card/folder/style ornament paths, and conditional ABOVE mod span record through `yun::render` workspace context with legacy bridge for skin wallpapers/shaders, markdown preview, findbar/Vim bar, minimap panel with skin, non-ASCII scaled/missing-face text, and selectable text; 86-state goldens unchanged; remaining UI panels/overlays/chrome/skin/selectable text is #716/later. Migrate remaining surfaces in vertical slices; remove direct raylib/rlgl calls outside the compatibility backend/window adapter; run all 92 visual states + ui-matrix + input scripts on both backends; keep `--renderer=opengl` fallback |
| M4: Vulkan rollout | #627 | Enable Vulkan default on Linux/Windows only after visual parity, fallback, and performance gates; validate Windows/Linux packages; resolve macOS path (fallback vs MoltenVK) after the gate; CI includes headless software-Vulkan smoke where available |
| WebGPU feasibility | #628 (complete, research-only) | **Gate outcome: fail / keep as research.** Evaluated wgpu-native 29.0.1.1 vs Dawn vs `c3lang/webgpu`; built the isolated `spikes/webgpu/` prototype (81 checks passing on Linux Vulkan) and retained it as archived evidence under the documented cleanup trigger; recorded binary/build costs, prototype gaps, references, risks, fallback, and follow-ups in the WebGPU feasibility section above. No production dependency, renderer kind, `--renderer` value, or CI workflow change |
| Advanced UI materials | #629 | Landed opt-in glass/backdrop slice: `GLASS_BACKDROP` material + bounded 5-tap blur/refraction/edge shader (offline SPIR-V + compatibility GLSL), `RENDER_CAPABILITY_GLASS`, OpenGL compatibility backdrop capture with bounded capture/downsample/CPU pre-blur/upload reuse, `app.glass` frosted/liquid modes, automatic fallback, six visual states, tests, smokes, contrast/limits docs; cards/folders + windowed Vulkan backdrop capture remain M3 follow-ups |

Suggested implementation slices for #627 to keep PRs reviewable:

1. (Landed partial in #684, #688) Add `src/render/` core types/backend
   selection + raylib adapter + `NULL_TEST` recording backend; compile with no
   visual change. The first M1a slice landed those pieces; #688 landed the thin
   `std::gfx` window/surface adapter (full event/input/DPI normalization remains
   for later slices).
2. (Landed in #686/#688) Use `std::gfx::load_vulkan()` and runtime function
   resolution for a Vulkan instance/device/offscreen target and clear/rect/
   line/clip batch with readback and `--render-smoke=offscreen`; #688 adds
   `std::gfx::init`/`create_window`/`poll`, `GfxWindow.create_vulkan_surface`,
   swapchain/presentation, resize/out-of-date/suboptimal recreation, and the
   isolated `--render-smoke=vulkan` path. Runtime app selection and full window/
   input normalization remain planned behind the same `yun::input`/
   `ui::interaction` seam.
3. (#690 landed resources/textures/render targets/image-GIF seam as M2a;
   #691 landed font atlas/text draw commands as M2b; #692 landed the shared
   clip stack and built-in rounded-clip/inner-shadow materials) Port grid
   crosses/editor placeholders off raw rlgl or through the adapter; migrate UI
   text consumers to the renderer seam and adopt shared clip helpers in UI draw
   code.
4. Migrate UI panels/overlays/canvas in vertical slices; each slice must pass
   selftest, visual suite, input scripts, sanitizer when ownership changes, and
   benchmark comparison; remove direct raylib imports only when all code in the
   slice uses `yun::render` and `std::gfx` platform abstractions.

Coordination with the UI foundation:

- #675 (interaction context) defines layers/IDs/hover/focus/capture and the
  logical coordinate/clip contract used by `yun::render` consumers.
- #676 (selectable/copyable text) defines text layout/selection semantics over
  `RenderFont`/atlas primitives.
- #677 (shared components) and #678 (semantics/accessibility) consume the
  same context/primitives; #679 extends deterministic capture/input coverage
  with offscreen `yun::render` targets.

## Open questions and risks

- **`std::gfx` maturity and feature matrix:** the stdlib describes `std::gfx` as
  largely experimental until 0.8.6. It is feature-gated (`GFX_ENABLED`,
  `WAYLAND`, `NO_X11`, `WGPU`) and platform backends differ in event/DPI/
  clipboard/cursor/drop details; the M1c window/surface subset is exercised on
  Linux X11/Wayland by `--render-smoke=vulkan`, but prove full event/DPI/
  clipboard/cursor/drop parity on Linux X11/Wayland, Windows, and macOS before
  relying on it as the only window provider, and keep the raylib/GLFW fallback
  window until then. Do not run both window systems in one process.
- **macOS/Metal:** raylib's packed library has no `macos-x64` archive and
  MoltenVK vs. native Metal is unresolved (the #628 WebGPU gate kept WebGPU
  as research); keep OpenGL/raylib fallback on macOS until a dedicated Metal/
  MoltenVK decision. `std::gfx` supplies
  Cocoa windows and `create_metal_layer` when that path is chosen.
- **Windowing/input ownership:** `std::gfx` replaces the planned custom window/
  input API; the adapter must map its events/keys/buttons/cursors to Yun’s
  normalized input and interaction layers without regressing shortcuts, IME/
  text input, Wayland/X11, or Windows high-DPI behavior.
- **Stdlib boundary discipline:** `std::gfx` is not a renderer (`GfxSurface` is a
  blit surface), and `std::math` must not be shadowed by local geometry/easing
  helpers; keep `yun::render` focused on draw resources/batches/text/clipping/
  materials/capture and use `std::math` types (`Vec2`, `Vec4`, `Rect`, `Mat4`,
  `Quat`, `math::ease`).
- **Rasterization parity:** raylib's shapes/fonts/scissors and a Vulkan batched
  SDF/tessellation renderer will differ at edges; define explicit tolerances
  and per-backend goldens rather than chasing byte-identical images.
- **Text stack:** current glyph-atlas text (including the #691 renderer text
  layer) has no shaping/RTL/IME or production UI migration; #676 owns selection
  and stays decoupled from the renderer backend. A future shaping stack
  (e.g. HarfBuzz/ICU-like capability) needs its own evaluation if required.
- **Raw immediate paths:** grid crosses and editor placeholders use rlgl quads;
  they must be expressed as batched geometry in `yun::render` rather than special-case
  backend pokes.
- **CI availability:** Vulkan software rendering may use lavapipe rather than
  llvmpipe; CI must verify actual device/offscreen capture instead of skipping
  silently. Window-system capture vs. offscreen readback should be separated.
- **License hygiene:** Raven/BamboUI are Apache-2.0 and iced is MIT; gpui-kit is
  Apache-2.0 (`LICENSE-APACHE` plus docs license). Do not copy code/design
  wholesale without recording license notices; keep references architectural.

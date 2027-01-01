# Rendering backend decision and migration plan

Status: #626 decision spike complete; #627 M1a boundary slice landed in #684,
the runtime-loaded Vulkan offscreen slice landed in #686, the `std::gfx`
Vulkan window/swapchain/presentation slice landed in #688, the M2a
backend-neutral resources slice (buffers, textures, samplers, render targets,
image/GIF upload seam, and textured-quad rendering) landed in #690, and the M2b
font atlas/backend-neutral text draw slice landed in #691. `src/render/` now
contains backend-neutral core types, runtime selection, draw-list/clip/text
recording, `NULL_TEST`, the raylib/OpenGL compatibility adapter (including
resource and text mapping), offline SPIR-V shaders, a Vulkan offscreen RGBA8
target with pixel readback, resource-backed Vulkan/OpenGL render targets with
resize and readback, textured-quad and alpha-blended text pipelines, and a thin
`std::gfx` window adapter plus Vulkan swapchain/presentation path with an
isolated windowed smoke mode. Production draw and window ownership are still
raylib/OpenGL; production UI/canvas/skin draw calls do not use the new resource
or text APIs yet, and #676 selectable text keeps its raylib bridge until a
later UI migration. Materials, full window/input/DPI migration, and production
UI migration remain planned for later #627 slices; interface sketches below
show the target shape. Parity gates and follow-up slices are tracked under
#621, #627, #628, and #629.

## Decision

Yun keeps raylib 6 / OpenGL as the current production renderer and adds a
**Vulkan-first backend behind a backend-neutral `yun::render` renderer boundary
and C3's `std::gfx` platform layer**, with the existing raylib/OpenGL path
retained as the compatibility and fallback backend for at least the migration
window. `auto` selection tries Vulkan first and falls back to OpenGL when Vulkan
is unavailable, denied, or fails capability checks. A WebGPU backend remains a
gated feasibility spike under #628 and is not part of the first backend
implementation. macOS stays on the OpenGL/raylib fallback until the
MoltenVK/WebGPU/Metal choice is resolved at that gate (using `std::gfx`'s
Cocoa/Metal-layer and MoltenVK support when that path is selected).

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

Counts below are a static baseline from commit `de1df6d` (the start of the
#626/#675 spike). Refresh them with the same grep commands as code moves; they
include declarations of input/event types as well as draw calls, so they are an
inventory aid, not a target metric.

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
| Fonts/text | `ui::load_cached_font_weight`/`load_cached_font` exact-pixel raylib font atlas cache (64 entries), glyph codepoint ranges in `src/fonts.c3`, editor font and UI font metrics, plus the #676 shared selectable-text layout/selection model (`text_selection.c3`, `selectable_text_layout.c3`, `selectable_text_wrap.c3`, `selectable_text_selection.c3`, `clipboard.c3`) with a raylib font-metric/draw bridge (`selectable_text_draw.c3`). `yun::render` now owns `RenderFont` descriptors/load, exact-pixel cached glyph atlas pages, measurement, and text draw commands (`text_*.c3`) with NULL_TEST, OpenGL, and Vulkan adapters from #691; production UI text still uses the raylib path | `load_font_ex` with explicit glyph list; `ui::text_draw_ex`/`measure_text_ex`; backend-neutral selectable/copyable text model used by the AI transcript and Markdown preview; backend-neutral font/text API landed in #691, production UI migration is a follow-up |
| Images/GIFs | `yun::image` wraps raylib still/animated image loading with `stb` JPEG fallback; `src/skin/assets.c3` uploads frames under a 128 MiB texture budget; icons, image picker previews, mod textures | `load_image`/`load_image_anim`/`load_texture_from_image`/`unload_*`; GIF frames are separate `RLTexture2D` frames |
| Input/window | Window init/config flags/DPI/monitors in `src/main.c3` and `src/app/settings_fonts.c3`; `src/input/queries.c3` exposes virtual snapshots for scripts/tests; most surfaces still call raylib input directly | 320 direct input-query calls across 48 files (50 `get_mouse_position`, 161 `is_key_*`, 61 `is_mouse_*`, 36 `get_char_pressed`); 160 screen/window/monitor/DPI calls across 45 files |
| C3 stdlib reuse | `std::math` and `std::math::geometry` (`Rect`) are imported across the repo; `std::gfx`, `std::math::vector`/`matrix`/`quaternion`/`ease`/`linalg` are not yet used by production UI/backend code | Plan: `std::gfx` owns platform windows/input/monitors/GPU loaders/surfaces; `std::math` owns geometry/vector/transform/easing math; `yun::render` owns only the draw pipeline |
| Clipboard/files | UI clipboard reads/writes route through `input::clipboard_get/set/view` (`src/input/clipboard.c3`, with deterministic mock mode); raylib clipboard remains only in the real-window backend path; raylib directory listing for fonts/imports; raylib dropped-file events | No direct raylib clipboard calls in UI code; directory and dropped-file APIs are raylib-specific |
| Mods | Lua `yun.draw.*` maps `clear/rect/rect_lines/line/circle/text/image/texture` to raylib; `yun.input`/event tables map to raylib input | 8 draw entry points, 16-texture cap, 4,096 primitive/frame draw budget |
| Visual/headless capture | `--visual-suite`, `--ui-matrix`, and `--input-script` drive deterministic fixtures and semantic snapshots; capture forces a raylib batch flush then `rl::take_screenshot`; pointer parking uses a direct GLFW cursor hook; input scripts inject GLFW events | 80 visual states + manifest + semantic snapshots under `test/visual/golden/linux-x64/`; CI uses Xvfb + Mesa software GL; no offscreen render-target capture path owned by a backend interface |
| Performance harness | `--benchmark=N --benchmark-frames=N` measures capped frame wall time; `@benchmark` covers micro paths; `docs/contributing/benchmarking.md` documents O2 runs and caveats | Existing 0.6.0 baseline in `docs/contributing/performance-baseline.md`; no draw-call/batch/VRAM counters yet |

### Frame and ownership map

1. `src/main.c3` currently creates the raylib window, loads bundled UI/editor
   fonts, and owns the LIFO teardown chain. The planned `std::gfx` adapter
   takes over window/event/surface ownership for the new renderer path.
2. The frame phases in `src/app/frame.c3` prepare input/time/DPI and sync
   models; `src/app/overlays.c3` routes input through an exclusive overlay
   chain, then workspace input/update runs.
3. One `rl::@drawing()` block runs `@draw_frame` in `src/app/draw.c3`:
   - canvas surface/background and camera pass (`rl::@mode2d`),
   - folders, imports, cards, folder fronts, selection rings, drop target,
     marquee,
   - minimap, follow labels, mods `BELOW`,
   - top bar, Connections, Explorer, console, Git, AI panel, update notice,
     menus, prompts, palette, settings, search/symbols/definition menus,
     history/diff/conflict views, notifier, mods `ABOVE`, diagnostics, tooltip,
     visual-suite/ui-matrix tick.
4. Screen-space UI draws through `yun::ui` primitives/surfaces, but many modules
   also call raylib draw functions directly. Clipping is a manual raylib scissor
   stack, not shared with hit testing.
5. `src/input/queries.c3` already provides a virtual-input seam for input
   scripts and tests, but direct raylib input polling bypasses it in many
   surfaces. `src/app/visual_suite.c3` and `src/app/ui_matrix.c3` import raylib
   plus direct GLFW symbols for capture/pointer parking; `src/app/input_script_runtime.c3`
   uses direct GLFW injection to bridge virtual snapshots back into raylib.
6. `src/mods/draw.c3` and `src/mods/input.c3` expose the same raylib primitives
   and input state to sandboxed Lua mods; the mod API must remain stable and
   capability-gated across backends.

Key risks visible in the inventory:

- Rendering and input/window concerns are mixed in UI modules; a backend swap
  must not start by rewriting editor screens.
- Raw rlgl quads and scissor pairs assume raylib batch state; batching and
  clipping semantics must be explicit in the new API.
- The #676 shared selectable-text model (`src/ui/text_selection.c3`,
  `selectable_text_layout.c3`, `selectable_text_wrap.c3`,
  `selectable_text_selection.c3`, `selectable_text_input.c3`) already keeps
  layout/selection/hit-test semantics backend-neutral; #691 now provides the
  `yun::render` `RenderFont`/measurement/draw seam, while production UI still
  uses raylib font metrics and glyph drawing until the UI migration adopts it.
- The visual harness has direct raylib/GLFW hooks and a 60 fps cap hides
  sub-frame work; both need backend-neutral capture and better metrics before
  backend parity claims.

## Reference evaluation

All four projects are architecture references only. No code is vendored and no
runtime/build dependency is added.

| Reference | License and stack | Concrete takeaways | Risks / why not embedded |
| --- | --- | --- | --- |
| Raven | Apache-2.0; C11 with bindings including C3; native windows (Win32/X11/Wayland/Cocoa); Vulkan/Metal backends with runtime driver loading | Backend table/dynamic loading with no link-time Vulkan; selectable labels with drag/word/line selection and copy; accessibility roles/actions and keyboard focus; headless no-GPU/no-window testing; clear C API boundary | 0.x public API; large widget/XML/docking layer and own native windowing would replace too much of Yun; we only reference the backend table, dynamic loading, selectable-text semantics, accessibility, and headless test patterns |
| BamboUI | Apache-2.0; C++20 + WebGPU via Dawn; WGSL/SPIR-V; instanced SDF rect/glyph/image/triangle renderer; component registry/data manifests | Single-pass instanced batching model and per-family pipelines; analytic SDF rounded/clip shapes; baked/on-demand glyph atlas; layered paint with explicit effect barriers/blur; offscreen/headless capture and embedded host; component manifests separated from core | C++20/Dawn/FreeType/HarfBuzz/ICU stack and retained layout/component runtime are too heavy/opinionated for Yun; known limits include parsed-but-unenforced `clip()` and no MSAA; Linux/Windows-only backends, no macOS/Metal; reference batching/effects/atlas ideas only |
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

The landed #627 slices (#684, #686, #688, #690, #691) implement a subset of
the target interfaces below in `src/render/`; material resources, full
window/input/DPI normalization, and production UI migration remain planned for
later #627 slices. File names and signatures may still change during the
vertical slice, but ownership boundaries and the capability list remain the
contract for #627/#628/#675-#679.

### Module split

Current `src/render/` files:

- `model.c3` - handles, capability bits (`TEXTURES`, `RENDER_TARGETS`,
  `BUFFERS`, `SAMPLERS`, `PRESENTATION`, ...), formats (including `NONE` for
  optional target depth), texture/buffer/sampler/render-target descriptors,
  usage flags, colors/geometry aliases, errors, draw-list model, backend
  selection enums, and `RenderSurfaceInfo`/`RenderPresentationInfo`.
- `backend.c3` - backend function table, runtime selection/fallback, and frame/
  target configuration dispatch.
- `resources.c3`, `target_api.c3` - generation/kind/backend-tagged handle
  encoding, argument/limit validation, and the public buffer/sampler/texture/
  render-target create, upload, write/readback, resize/reconfigure, destroy,
  and `render_begin_frame_target` API.
- `surface.c3` - windowed backend initialization, surface configuration and
  reconfiguration validation, and presentation diagnostics dispatch.
- `draw.c3` - draw-list recording, clip-stack intersection, primitive commands,
  and `render_draw_list_texture`.
- `null_backend.c3`, `null_resources.c3`, `null_object_resources.c3` -
  deterministic `NULL_TEST` command recorder, capability/limit tables, stored
  texture/buffer pixels for deterministic readback, sampler/target tables,
  render-target clear/readback, and windowed lifecycle stub.
- `rl_backend.c3`, `rl_resources.c3`, `rl_buffer_target.c3` - raylib/OpenGL
  compatibility adapter for primitives/scissor clips plus raylib image/texture
  creation/upload/readback, CPU-backed buffers with a VBO mirror, sampler
  metadata, render-texture targets with per-frame rendering, resize, and
  readback. Resource calls return structured `UNSUPPORTED` when no raylib
  window/GL context is active.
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
- `vulkan_backend.c3`, `vulkan_pipeline.c3` - Vulkan device/queue lifecycle,
  render pass, offline-SPIR-V color and textured pipelines, descriptor layout/
  pool, and backend table wiring.
- `vulkan_wsi.c3`, `vulkan_extensions.c3`, `vulkan_window.c3`,
  `vulkan_swapchain.c3`, `vulkan_swapchain_targets.c3`, `vulkan_present.c3` -
  window surface and swapchain WSI bindings/selection helpers, instance
  extension filtering/enumeration, windowed instance/device setup, swapchain
  images/views, render pass/pipelines/framebuffers/semaphores,
  acquire/submit/present, resize/out-of-date/suboptimal recreation, optional
  swapchain readback conversion, and structured surface/swapchain/device
  diagnostics.
- `vulkan_target.c3`, `vulkan_draw.c3`, `vulkan_geometry.c3`,
  `vulkan_offscreen.c3` - offscreen RGBA8 target/readback buffers, shared CPU
  quad/line/textured geometry and scissor mapping, frame recording/submission/
  presentation/readback lifecycle, and target-frame submission.
- `vulkan_resources.c3`, `vulkan_textures.c3`, `vulkan_buffers.c3`,
  `vulkan_target_resources.c3`, `vulkan_upload.c3`, `vulkan_readback.c3` -
  Vulkan resource tables/cleanup, image creation and mip upload via staging
  buffers/barriers, image views/samplers/descriptors, host-visible and
  device-local buffers, render-target images/depth attachments/render pass/
  framebuffers/pipelines/resize, and readback conversions.
- `text_model.c3`, `text_utf8.c3`, `text_raster.c3`, `text_font.c3`,
  `text.c3`, `text_atlas.c3`, `text_measure.c3`, `text_draw.c3`,
  `text_validate.c3` - backend-neutral `RenderFont` descriptors/table/handles,
  strict UTF-8 decoding, CPU glyph rasterization isolation (raylib
  `LoadFontData` behind the text layer), TTF/OTF metrics parsing, exact-pixel
  glyph cache, bounded shelf-packed atlas pages with LRU eviction/reuse,
  measurement/scaled measurement, #676 measurement/draw seam contract, and
  text draw-list recording/validation.
- `null_text.c3`, `rl_text.c3`, `vulkan_text.c3`, `vulkan_text_draw.c3` -
  NULL_TEST text command/glyph recording, raylib/OpenGL glyph-quad mapping via
  `DrawTexturePro`, and Vulkan text pipeline creation/validation/glyph
  tessellation/batching with alpha-blended offline SPIR-V.
- `spv_shaders.c3`, `spv_texture_shaders.c3`, `spv_text_shaders.c3`,
  `shaders/{rect,texture}.{vert,frag}`, `shaders/text.frag` - generated
  checked-in SPIR-V and GLSL sources rebuilt with
  `scripts/build-render-shaders.sh [--check]`; the text pipeline shares the
  texture vertex shader SPIR-V and uses `RENDER_SPV_TEXT_FRAG`.
- `smoke.c3`, `smoke_opengl.c3`, `smoke_opengl_checks.c3`,
  `smoke_opengl_text.c3` - isolated `--render-smoke=offscreen` Vulkan
  pixel-check path, `--render-smoke=vulkan` windowed presentation path, and
  `--render-smoke=opengl` raylib/OpenGL compatibility resource/readback,
  usage/policy, and text pixel-readback smoke.

Planned next slices add:

- `material.c3` - shader modules, pipelines, material parameter blocks, and
  built-in material IDs (rounded clip, inner shadow; later blur/glass under
  #629).
- Full `std::gfx` input/DPI normalization into `yun::input`/`ui::interaction`,
  clipboard/cursor/drag-drop migration, and production window swap for later
  #627 slices. The M1c adapter already exposes the window/surface subset used by
  the isolated Vulkan smoke path; windowing/input/monitor/clipboard/cursor/GPU-
  loader APIs stay in `std::gfx`; no duplicate `RenderWindow`/
  `RenderInputEvent` API.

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
`--render-smoke=offscreen` is unchanged, and unknown `--render-smoke*` values
return an explicit usage error. The windowed smoke renders a deterministic
clear/rect/clip/line/outline scene for a small time/frame budget (1.5 s or 2000
frames) or until close/Esc, skipping frames while the window is minimized or
smaller than 16x16 (including `RenderErrorKind.DEFERRED` from the backend). It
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
display-dependent `--render-smoke=opengl` manual smoke. Existing
`--render-smoke=offscreen` and `--render-smoke=vulkan` scenes are unchanged.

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

### Resources, textures, render targets, and batches (M2a resources landed in #690; M2b text landed in #691; materials/batches planned)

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

### Text/font atlas and images (M2b text landed in #691; materials/UI migration planned)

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
raylib or GPU APIs directly once a surface is migrated; production UI text still
uses the raylib path until that migration adopts the #691 seam.

### Transforms, clipping, and materials (planned)

```c3
import std::math;
import std::math::geometry;
import std::math::vector;

struct RenderTransform
{
	Vec2 translation;     // std::math::vector; matches RLVector2 at adapter boundary
	Vec2 scale;
	float rotation_radians;
};

struct RenderClip
{
	Rect rect; // std::math::geometry::Rect; logical screen or transformed world coords
	bool enabled;
};

void render_push_transform(RenderTransform transform);
void render_pop_transform();
void render_push_clip(RenderClip clip);
void render_pop_clip();
RenderClip render_current_clip();

// Built-in materials for effects currently implemented by raylib GLSL.
enum RenderBuiltinMaterial : int
{
	NONE,
	ROUNDED_SURFACE_CLIP,
	INNER_SHADOW,
	// later under #629: BLUR_BACKDROP, GLASS
}
RenderMaterial render_material_create(RenderMaterialDesc desc, RenderError* error);
void        render_material_set_vec4(RenderMaterial material, String name, Vec4 value);
void        render_material_set_float(RenderMaterial material, String name, float value);
void        render_material_bind(RenderMaterial material);
```

Transforms, clips, and vertices use `std::math` types (`Vec2`/`Vec3`/`Vec4`,
`Rect`, `Mat4`/`Quat` where 3D projection or rotation is needed) rather than
parallel geometry types. The clip stack is shared by drawing and hit-testing in
the UI/interaction layers: screen-space rects intersect in logical coordinates;
world-space clips are transformed through the camera/transform. Materials carry
typed parameter blocks; Vulkan uses offline SPIR-V, OpenGL uses the
compatibility GLSL shaders. Existing shader effects (`skin::draw_screen` rounded
clip and inner shadow) become built-in materials, not raw GLSL in UI modules.
Blur/glass/offscreen scenes are deferred to #629 until render targets and the
Vulkan backend exist.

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
  diagnostics. Full production frame migration remains later work.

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
  `yun::render` primitives; accessibility/semantics (#678) attach stable IDs/roles to the
  same interaction tree; deterministic capture tests (#679) drive `input`
  snapshots and offscreen `yun::render` targets.
- Existing migrated surfaces keep their behavior under the raylib/OpenGL
  compatibility backend; new surfaces cannot bypass the boundary.

## WebGPU decision gate (#628)

WebGPU stays a gated feasibility spike, not a committed backend. #628 may only
pass after #627 has a working Vulkan vertical slice and the `yun::render` boundary has
survived at least one full-screen UI migration. Criteria for proceeding:

| Criterion | Required evidence |
| --- | --- |
| Runtime/library choice | Compare Dawn vs. wgpu-native for C ABI/C3 integration, binary size, build toolchain, license, and release cadence; verify `std::gfx`'s `WGPU` feature and `GfxWindow.create_wgpu_surface` integration path; choose one explicitly or reject |
| Platform coverage | Concrete targets for Metal (macOS/iOS) via `std::gfx` Cocoa/Metal layer, D3D12 (Windows) via `std::gfx` Win32/DXGI, Vulkan (Linux) via `std::gfx` X11/Wayland, and Web/browser; identify unsupported platforms and fallback behavior |
| Headless CI | Offscreen rendering + readback works under the CI environment (e.g. lavapipe on Linux, WARP/D3D12 or software adapter on Windows, Metal offscreen on macOS), without relying on window presentation; no fake success on skipped platforms |
| Shader tooling | WGSL source + offline SPIR-V/WGSL compilation story; no runtime network/compiler requirement; shared material semantics with Vulkan builtins |
| Build/packaging cost | Measured clean-build time, artifact/binary size, compiler/toolchain requirements, and impact on Linux/macOS/Windows release packaging including `std::gfx` platform feature flags (`WAYLAND`, `NO_X11`, `WGPU`) |
| Performance/parity | Same benchmark fixture and visual states reach Vulkan/raylib parity; report frame/CPU/GPU/memory and draw-call/batch counts |
| Maintenance/risk | C3 binding/surface area, validation/debugging story, device-loss/fallback behavior, and long-term maintenance owner |
| Product fit | Clear need for browser/mobile/Metal coverage that Vulkan + OpenGL fallback cannot satisfy |

If the gate fails, Vulkan-first + OpenGL/raylib fallback remains the target and
WebGPU is closed with the findings recorded.

## Baseline metrics and visual-equivalence strategy

### Existing baseline

- Static code counts in the inventory table above (`de1df6d`).
- Runtime baseline reference: `docs/contributing/performance-baseline.md`
  records a 0.6.0 pre-optimization baseline (O0/O2 frame timings, software GL,
  startup, memory) and its caveats; `docs/contributing/benchmarking.md` defines
  the reproducible O2 workflow. Current 0.7.2 measurements should be captured
  with the same commands before #627 lands and again after.
- Visual baseline: 80 deterministic states in `VISUAL_STATE_NAMES` /
  `scripts/visual-check.sh`, manifest + semantic snapshots, Linux software-GL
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
- Correctness: visual-suite manifest/semantic snapshot parity, 80-state PNG
  golden comparison (or explicit per-backend golden policy), input-script
  assertions, and fallback-switch results (`auto`, `vulkan`, `opengl`, forced
  failure/missing driver).

### Visual-equivalence and fallback validation

1. **Compatibility reference:** run the existing 80-state visual suite against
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
| M2: Textures/text/materials/clip | #627, #629 (render-target prerequisite) | M2a resources landed in #690: backend-neutral buffers/textures/samplers/render targets, image/GIF budget-bounded upload seam, Vulkan/OpenGL/NULL_TEST adapters, and textured-quad readback. M2b text landed in #691: `RenderFont`, bounded exact-pixel glyph atlas pages, measurement, text draw commands, NULL_TEST/OpenGL/Vulkan parity and readback. Remaining M2c work is the clip stack shared with interaction (backend clip scissor exists; UI interaction clip sharing remains), built-in rounded-clip/inner-shadow materials ported to SPIR-V/GLSL, mod draw API adaptation, and input/window services behind `std::gfx` |
| M3: Surface migration | #627, #675-#679 | Migrate canvas/cards/folders/grid/imports/editor/panels/overlays/skins/mods in vertical slices; remove direct raylib/rlgl calls outside the compatibility backend/window adapter; run all 80 visual states + ui-matrix + input scripts on both backends; keep `--renderer=opengl` fallback |
| M4: Vulkan rollout | #627 | Enable Vulkan default on Linux/Windows only after visual parity, fallback, and performance gates; validate Windows/Linux packages; resolve macOS path (fallback vs MoltenVK) after the gate; CI includes headless software-Vulkan smoke where available |
| WebGPU feasibility | #628 (gated) | Evaluate against the criteria table above; proceed only with explicit gate approval; otherwise record rejection |
| Advanced UI materials | #629 | Blur/glass/offscreen scene materials layered on render targets/shader pipelines after M2/M3; track effect-budget and fallback behavior |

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
   #691 landed font atlas/text draw commands as M2b) Port grid crosses/editor
   placeholders off raw rlgl or through the adapter; add material interfaces and
   port skin shaders to offline SPIR-V; migrate UI text consumers to the
   renderer seam and share clip state with interaction.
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
  MoltenVK vs. native Metal/WebGPU is unresolved; keep OpenGL/raylib fallback
  on macOS until #628 or a dedicated Metal investigation. `std::gfx` supplies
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

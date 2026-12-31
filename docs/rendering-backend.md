# Rendering backend decision and migration plan

Status: design spike for #626 (planning record; no production backend replacement
in this change). The C3 interfaces below are **planned** for #627 and are not
implemented in the tree yet. Implementation, parity gates, and follow-up slices
are tracked under #621, #627, #628, and #629.

## Decision

Yun keeps raylib 6 / OpenGL as the current production renderer and adds a
**Vulkan-first backend behind a backend-neutral `yun::gfx` boundary**, with the
existing raylib/OpenGL path retained as the compatibility and fallback backend
for at least the migration window. `auto` selection tries Vulkan first and
falls back to OpenGL when Vulkan is unavailable, denied, or fails capability
checks. A WebGPU backend remains a gated feasibility spike under #628 and is
not part of the first backend implementation. macOS stays on the
OpenGL/raylib fallback until the MoltenVK vs. WebGPU/Metal choice is resolved
at that gate.

This follows the direction recorded for #621:

- C3 and the current codebase are C-ABI oriented, and Vulkan can be loaded at
  runtime without linking the Vulkan loader or shipping a Vulkan runtime.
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
- Define the planned backend-neutral resources, batches, text, clipping,
  materials, transforms/DPI, offscreen capture, and window/input boundary.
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
| Fonts/text | `ui::load_cached_font_weight`/`load_cached_font` exact-pixel raylib font atlas cache (64 entries), glyph codepoint ranges in `src/fonts.c3`, editor font and UI font metrics | `load_font_ex` with explicit glyph list; `ui::text_draw_ex`/`measure_text_ex`; no selectable/copyable text primitive |
| Images/GIFs | `yun::image` wraps raylib still/animated image loading with `stb` JPEG fallback; `src/skin/assets.c3` uploads frames under a 128 MiB texture budget; icons, image picker previews, mod textures | `load_image`/`load_image_anim`/`load_texture_from_image`/`unload_*`; GIF frames are separate `RLTexture2D` frames |
| Input/window | Window init/config flags/DPI/monitors in `src/main.c3` and `src/app/settings_fonts.c3`; `src/input/queries.c3` exposes virtual snapshots for scripts/tests; most surfaces still call raylib input directly | 320 direct input-query calls across 48 files (50 `get_mouse_position`, 161 `is_key_*`, 61 `is_mouse_*`, 36 `get_char_pressed`); 160 screen/window/monitor/DPI calls across 45 files |
| Clipboard/files | `get_clipboard_text`/`set_clipboard_text` in text fields, prompt, search, AI panel, context actions; raylib directory listing for fonts/imports; raylib dropped-file events | 26 clipboard calls in 16 files; directory and dropped-file APIs are raylib-specific |
| Mods | Lua `yun.draw.*` maps `clear/rect/rect_lines/line/circle/text/image/texture` to raylib; `yun.input`/event tables map to raylib input | 8 draw entry points, 16-texture cap, 4,096 primitive/frame draw budget |
| Visual/headless capture | `--visual-suite`, `--ui-matrix`, and `--input-script` drive deterministic fixtures and semantic snapshots; capture forces a raylib batch flush then `rl::take_screenshot`; pointer parking uses a direct GLFW cursor hook; input scripts inject GLFW events | 72 visual states + manifest + semantic snapshots under `test/visual/golden/linux-x64/`; CI uses Xvfb + Mesa software GL; no offscreen render-target capture path owned by a backend interface |
| Performance harness | `--benchmark=N --benchmark-frames=N` measures capped frame wall time; `@benchmark` covers micro paths; `docs/contributing/benchmarking.md` documents O2 runs and caveats | Existing 0.6.0 baseline in `docs/contributing/performance-baseline.md`; no draw-call/batch/VRAM counters yet |

### Frame and ownership map

1. `src/main.c3` creates the raylib window, loads bundled UI/editor fonts, and
   owns the LIFO teardown chain.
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
- Text is currently bitmap-font drawing with no selection model; #676 needs a
  selectable/copyable text model that does not bake selection into one backend.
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

## Planned backend-neutral C3 interfaces

Everything in this section is **planned** for #627 and later slices. No
`src/gfx/` module exists yet; file names and signatures may change during the
vertical slice, but the ownership boundaries and capability list are the
contract for #627/#628/#675-#679.

### Module split (planned)

Planned path `src/gfx/` (to be scoped when #627 starts):

- `model.c3` - handles, capabilities, formats, colors/geometry aliases,
  errors, and backend selection enums.
- `backend.c3` - backend function table and runtime selection/fallback.
- `resources.c3` - buffers, textures, samplers, render targets, uploads and
  readback.
- `draw.c3` - frame lifecycle, draw lists/batches, layers, transforms, clips,
  and primitive commands.
- `text.c3` - font objects, glyph coverage/atlas pages, shaping/measurement
  hooks, and text draw commands.
- `material.c3` - shader modules, pipelines, material parameter blocks, and
  built-in material IDs (rounded clip, inner shadow; later blur/glass under
  #629).
- `window.c3` - window/surface creation, DPI/framebuffer metrics, normalized
  input events, cursor/clipboard/file-drop hooks, and present/capture.

### Core handles, capabilities, and backend table (planned)

```c3
module yun::gfx;

// Planned opaque handles; backends store their own objects behind these.
alias GfxBuffer      = u64; // generation-tagged handle, 0 = invalid
alias GfxTexture     = u64;
alias GfxSampler     = u64;
alias GfxRenderTarget = u64;
alias GfxFont        = u64;
alias GfxShader      = u64;
alias GfxPipeline    = u64;
alias GfxMaterial    = u64;

enum GfxBackendKind : int
{
	AUTO,
	VULKAN,
	OPENGL,   // current raylib/OpenGL compatibility backend
	NULL_TEST, // recording/no-op backend for deterministic tests
}

enum GfxPixelFormat : int
{
	RGBA8,
	BGRA8,
	R8,
	RGBA16F,
	DEPTH24_STENCIL8,
}

enum GfxCapability : uint
{
	TEXTURES          = 1 << 0,
	RENDER_TARGETS    = 1 << 1,
	OFFSCREEN_CAPTURE = 1 << 2,
	INSTANCED_RECTS   = 1 << 3,
	INSTANCED_TEXT    = 1 << 4,
	OFFLINE_SPIRV     = 1 << 5,
	COMPUTE           = 1 << 6,
}

struct GfxCapabilities
{
	uint mask;
	int max_texture_size;
	int max_render_targets;
	bool prefers_fallback;
}

struct GfxDeviceInfo
{
	GfxBackendKind kind;
	String name;
	String api_version;
	GfxCapabilities capabilities;
	bool software;
}
```

A backend is a table of C3 function pointers (the Raven/iced pattern) owned by
`backend.c3`; callers only hold `GfxBackendKind`/`GfxDeviceInfo` and handles.
Runtime selection is planned as `--renderer=auto|vulkan|opengl` with
`YUN_RENDERER` as an environment override and deterministic/null test
selection through the same path. Selection failure returns a structured error
and `auto` falls back to OpenGL; there is no implicit network or runtime shader
compiler dependency.

### Window, surface, DPI, and input boundary (planned)

```c3
enum GfxKeyAction : int { DOWN, UP, REPEAT }
enum GfxPointerButton : int { LEFT, RIGHT, MIDDLE, BACK, FORWARD }

struct GfxWindowOptions
{
	String title;
	int width;
	int height;
	bool resizable;
	bool high_dpi;
	bool vsync;
	bool deterministic;
}

struct GfxSurfaceInfo
{
	int logical_width;
	int logical_height;
	int render_width;
	int render_height;
	float dpi_scale;
	float render_scale;
}

struct GfxInputEvent
{
	GfxInputEventKind kind; // key, text, pointer move/down/up, wheel, focus, drop
	GfxKeyAction key_action;
	GfxPointerButton button;
	uint mods;
	double x;
	double y;
	int codepoint;
	String path;
}

GfxWindow? gfx_window_create(GfxWindowOptions options, GfxError* error);
void       gfx_window_destroy(GfxWindow* window);
GfxSurfaceInfo gfx_surface_info(GfxWindow* window);
bool       gfx_surface_present(GfxWindow* window, GfxRenderTarget target);
bool       gfx_window_poll(GfxWindow* window, List{GfxInputEvent}* events);
void       gfx_window_set_cursor(GfxWindow* window, GfxCursorKind cursor);
bool       gfx_clipboard_get(GfxWindow* window, Allocator allocator, String* out);
bool       gfx_clipboard_set(GfxWindow* window, String text);
```

The window delivers normalized event snapshots into `yun::input` and the
interaction context from #675; the backend-neutral renderer never owns focus
or hit-testing policy. Logical coordinates stay in the same space that
`yun::ui` and `interaction` use for drawing/hit-testing; the backend supplies
`logical_width/height`, `render_width/height`, and DPI scales so `ui` can keep
its exact-pixel font atlas and `px`/`tpx` scaling without knowing the graphics
API. Platform font discovery, dropped files, clipboard, and cursor requests are
window/backend services, not UI state.

### Resources, textures, render targets, and batches (planned)

```c3
struct GfxTextureDesc
{
	int width;
	int height;
	int mip_levels;
	GfxPixelFormat format;
	bool render_target;
	bool filter_linear;
	bool clamp_to_edge;
}

struct GfxBufferDesc
{
	usz size;
	GfxBufferKind kind; // vertices, indices, uniforms, instances
	GfxMemoryKind memory;
}

struct GfxRenderTargetDesc
{
	int width;
	int height;
	GfxPixelFormat color_format;
	GfxPixelFormat depth_format;
	int samples;
};

struct GfxTextureUpload
{
	int x;
	int y;
	int width;
	int height;
	const void* pixels;
	usz row_stride;
};

GfxBuffer       gfx_buffer_create(GfxBufferDesc desc, GfxError* error);
void            gfx_buffer_destroy(GfxBuffer buffer);
void            gfx_buffer_write(GfxBuffer buffer, usz offset, const void* data, usz size);

GfxTexture      gfx_texture_create(GfxTextureDesc desc, GfxError* error);
void            gfx_texture_destroy(GfxTexture texture);
void            gfx_texture_upload(GfxTexture texture, GfxTextureUpload upload);
GfxRenderTarget gfx_render_target_create(GfxRenderTargetDesc desc, GfxError* error);
void            gfx_render_target_destroy(GfxRenderTarget target);
bool            gfx_render_target_readback(GfxRenderTarget target, GfxPixelFormat format,
					   Allocator allocator, byte[]* pixels, GfxError* error);
```

`GfxBatch` is the unit between UI draw recording and backend submission: one
pipeline/material, one or more bound textures, a scissor/clip state, and
instance/vertex ranges. UI code emits primitives or instance records rather
than opening GPU state; the backend decides whether to instance, tessellate, or
emit triangles. The compatibility backend can translate the same batch to
raylib/rlgl calls, while Vulkan records device buffers/pipelines.

```c3
enum GfxDrawPrimitive : int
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

struct GfxDrawList
{
	List{GfxDrawCommand} commands;
	GfxPipeline pipeline;
	GfxTexture texture;
};

void gfx_draw_list_begin(GfxDrawList* list, GfxPipeline pipeline, GfxTexture texture);
void gfx_draw_list_submit(GfxDrawList* list);
```

### Text/font atlas and images (planned)

```c3
struct GfxFontMetrics
{
	float ascent;
	float descent;
	float line_height;
	float glyph_height;
};

struct GfxGlyph
{
	int codepoint;
	float advance;
	float bearing_x;
	float bearing_y;
	int atlas_x;
	int atlas_y;
	int width;
	int height;
	bool missing;
};

GfxFont gfx_font_load(GfxFontDesc desc, GfxError* error);
void    gfx_font_destroy(GfxFont font);
int     gfx_font_has_glyph(GfxFont font, int codepoint);
GfxGlyph gfx_font_glyph(GfxFont font, int pixel_size, int codepoint);
bool    gfx_font_measure(GfxFont font, int pixel_size, String text, float* width, float* height);
GfxTexture gfx_font_atlas(GfxFont font, int page);
void    gfx_draw_text(GfxDrawList* list, GfxFont font, int pixel_size, String text,
		      float x, float y, GfxColor color);
```

Fonts own atlas pages and glyph coverage queries; rasterization can stay on
CPU (FreeType/stb or the current raylib path) behind `GfxFont`, and shaping/
selection metadata belongs to the text layer (#676). Still-image and GIF
decoding stays in `yun::image` (including `stb` JPEG fallback) and uploads into
`GfxTexture`; frame arrays for animated skins remain bounded by
`src/skin/budget.c3`. No UI code should call raylib or GPU APIs directly once a
surface is migrated.

### Transforms, clipping, and materials (planned)

```c3
struct GfxTransform
{
	float scale_x;
	float scale_y;
	float offset_x;
	float offset_y;
	float rotation_radians;
};

struct GfxClip
{
	Rect rect; // logical screen coordinates for UI, transformed for world draws
	bool enabled;
};

void gfx_push_transform(GfxTransform transform);
void gfx_pop_transform();
void gfx_push_clip(GfxClip clip);
void gfx_pop_clip();
GfxClip gfx_current_clip();

// Built-in materials for effects currently implemented by raylib GLSL.
enum GfxBuiltinMaterial : int
{
	NONE,
	ROUNDED_SURFACE_CLIP,
	INNER_SHADOW,
	// later under #629: BLUR_BACKDROP, GLASS
}
GfxMaterial gfx_material_create(GfxMaterialDesc desc, GfxError* error);
void        gfx_material_set_vec4(GfxMaterial material, String name, float[4] value);
void        gfx_material_set_float(GfxMaterial material, String name, float value);
void        gfx_material_bind(GfxMaterial material);
```

The clip stack is shared by drawing and hit-testing in the UI/interaction
layers: screen-space rects intersect in logical coordinates; world-space clips
are transformed through the camera/transform. Materials carry typed parameter
blocks; Vulkan uses offline SPIR-V, OpenGL uses the compatibility GLSL shaders.
Existing shader effects (`skin::draw_screen` rounded clip and inner shadow)
become built-in materials, not raw GLSL in UI modules. Blur/glass/offscreen
scenes are deferred to #629 until render targets and the Vulkan backend exist.

### Frame lifecycle (planned)

```c3
bool gfx_begin_frame(GfxWindow* window, GfxRenderTarget target, GfxError* error);
void gfx_begin_pass(GfxRenderTarget target, GfxClearColor clear);
void gfx_end_pass();
bool gfx_end_frame(GfxWindow* window, GfxError* error); // submit + present
```

For deterministic tests and CI, `NULL_TEST` records commands/capabilities
without a GPU; an offscreen render target provides pixel capture for visual
checks without window-system screenshots. The compatibility backend can
implement capture through the existing screenshot path until offscreen targets
are available, but the test interface is backend-neutral.

### Boundary with #675-#679

- Shared UI/interaction code (`src/ui/`, #675-#679) consumes `gfx` draw
  commands and `ui::interaction`; it must not add direct `raylib6::rl`/rlgl/GL
  calls.
- Input routing/focus/hover/capture belongs to #675; the backend only supplies
  normalized pointer/key/text/wheel/focus/drop events and cursor/clipboard
  services.
- Selectable/copyable text (#676) owns text layout/selection semantics and uses
  `gfx` text/font APIs; it must not depend on Vulkan/GLSL specifics.
- Shared interactive components (#677) build on the #675 context and `gfx`
  primitives; accessibility/semantics (#678) attach stable IDs/roles to the
  same interaction tree; deterministic capture tests (#679) drive `input`
  snapshots and offscreen `gfx` targets.
- Existing migrated surfaces keep their behavior under the raylib/OpenGL
  compatibility backend; new surfaces cannot bypass the boundary.

## WebGPU decision gate (#628)

WebGPU stays a gated feasibility spike, not a committed backend. #628 may only
pass after #627 has a working Vulkan vertical slice and the `gfx` boundary has
survived at least one full-screen UI migration. Criteria for proceeding:

| Criterion | Required evidence |
| --- | --- |
| Runtime/library choice | Compare Dawn vs. wgpu-native for C ABI/C3 integration, binary size, build toolchain, license, and release cadence; choose one explicitly or reject |
| Platform coverage | Concrete targets for Metal (macOS/iOS), D3D12 (Windows), Vulkan (Linux/Android), and Web/browser; identify unsupported platforms and fallback behavior |
| Headless CI | Offscreen rendering + readback works under the CI environment (e.g. lavapipe on Linux, WARP/D3D12 or software adapter on Windows, Metal offscreen on macOS); no fake success on skipped platforms |
| Shader tooling | WGSL source + offline SPIR-V/WGSL compilation story; no runtime network/compiler requirement; shared material semantics with Vulkan builtins |
| Build/packaging cost | Measured clean-build time, artifact/binary size, compiler/toolchain requirements, and impact on Linux/macOS/Windows release packaging |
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
- Visual baseline: 72 deterministic states in `VISUAL_STATE_NAMES` /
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
- Correctness: visual-suite manifest/semantic snapshot parity, 72-state PNG
  golden comparison (or explicit per-backend golden policy), input-script
  assertions, and fallback-switch results (`auto`, `vulkan`, `opengl`, forced
  failure/missing driver).

### Visual-equivalence and fallback validation

1. **Compatibility reference:** run the existing 72-state visual suite against
   the raylib/OpenGL backend and keep its Linux software-GL goldens as the
   reference while surfaces move to `gfx`.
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
| M1: Boundary + vertical slice | #627 | Planned `yun::gfx` core/resources/draw/window interfaces + raylib/OpenGL adapter + `NULL_TEST` backend; Vulkan device/surface/swapchain and one visible slice (clear + grid/rect + basic text or batch) behind runtime selection; unit tests, selftest, visual parity for migrated slice; no direct raylib calls in new `gfx` consumers |
| M2: Textures/text/materials/clip | #627, #629 (render-target prerequisite) | Texture/image/GIF uploads, font atlas pages, clip stack shared with interaction, built-in rounded-clip/inner-shadow materials ported to SPIR-V for Vulkan and GLSL for fallback; offscreen capture target; mod draw API adapted; input/window services moved behind `gfx`; PNG/GIF parity |
| M3: Surface migration | #627, #675-#679 | Migrate canvas/cards/folders/grid/imports/editor/panels/overlays/skins/mods in vertical slices; remove direct raylib/rlgl calls outside the compatibility backend/window adapter; run all 72 visual states + ui-matrix + input scripts on both backends; keep `--renderer=opengl` fallback |
| M4: Vulkan rollout | #627 | Enable Vulkan default on Linux/Windows only after visual parity, fallback, and performance gates; validate Windows/Linux packages; resolve macOS path (fallback vs MoltenVK) after the gate; CI includes headless software-Vulkan smoke where available |
| WebGPU feasibility | #628 (gated) | Evaluate against the criteria table above; proceed only with explicit gate approval; otherwise record rejection |
| Advanced UI materials | #629 | Blur/glass/offscreen scene materials layered on render targets/shader pipelines after M2/M3; track effect-budget and fallback behavior |

Suggested implementation slices for #627 to keep PRs reviewable:

1. Add planned `src/gfx/` modules with core types/backend selection + raylib
   adapter + `NULL_TEST` recording backend; compile with no visual change.
2. Add Vulkan dynamic loader/instance/device/surface/swapchain + offscreen
   target and clear/rect batch; runtime `--renderer` selection and unit tests.
3. Add texture/image/GIF surface upload and font atlas/text batches; port grid
   crosses/editor placeholders off raw rlgl or through the adapter; add clip
   stack/material interfaces and port skin shaders to offline SPIR-V.
4. Migrate UI panels/overlays/canvas in vertical slices; each slice must pass
   selftest, visual suite, input scripts, sanitizer when ownership changes, and
   benchmark comparison; remove direct raylib imports only when all code in the
   slice uses `gfx`/window abstractions.

Coordination with the UI foundation:

- #675 (interaction context) defines layers/IDs/hover/focus/capture and the
  logical coordinate/clip contract used by `gfx` consumers.
- #676 (selectable/copyable text) defines text layout/selection semantics over
  `gfx::GfxFont`/atlas primitives.
- #677 (shared components) and #678 (semantics/accessibility) consume the
  same context/primitives; #679 extends deterministic capture/input coverage
  with offscreen `gfx` targets.

## Open questions and risks

- **macOS/Metal:** raylib's packed library has no `macos-x64` archive and
  MoltenVK vs. native Metal/WebGPU is unresolved; keep OpenGL/raylib fallback
  on macOS until #628 or a dedicated Metal investigation.
- **Windowing ownership:** raylib currently owns GLFW/windowing; Vulkan swapchain
  and normalized events need a window backend boundary without regressing
  Wayland/X11/Windows high-DPI behavior.
- **Rasterization parity:** raylib's shapes/fonts/scissors and a Vulkan batched
  SDF/tessellation renderer will differ at edges; define explicit tolerances
  and per-backend goldens rather than chasing byte-identical images.
- **Text stack:** current glyph-atlas text has no shaping/RTL/IME or selection;
  #676 should not be coupled to a renderer backend, and a future shaping stack
  (e.g. HarfBuzz/ICU-like capability) needs its own evaluation if required.
- **Raw immediate paths:** grid crosses and editor placeholders use rlgl quads;
  they must be expressed as batched geometry in `gfx` rather than special-case
  backend pokes.
- **CI availability:** Vulkan software rendering may use lavapipe rather than
  llvmpipe; CI must verify actual device/offscreen capture instead of skipping
  silently. Window-system capture vs. offscreen readback should be separated.
- **License hygiene:** Raven/BamboUI are Apache-2.0 and iced is MIT; gpui-kit is
  Apache-2.0 (`LICENSE-APACHE` plus docs license). Do not copy code/design
  wholesale without recording license notices; keep references architectural.

# C3 standard library reuse

Status: audit and first cleanup slice for #682. Yun already uses many standard
library modules; this page records what the C3 standard library provides, what
has been adopted, and where Yun intentionally keeps custom code.

## Use the standard library first

Before adding a helper or parallel abstraction, check the standard library:

- `std::math` and its submodules:
  - `std::math`: scalar constants and functions (`PI`, `TAU`, `deg_to_rad`,
    `clamp`, `lerp`, `sqrt`, `sin`/`cos`, `is_approx`, ...).
  - `std::math::geometry`: `Rect`/`IntRect` (`Rectangle{float}` with
    `.x/.y/.width/.height` and `.origin/.size`), `Bounds`, `contains_point_inclusive`,
    `intersection`, `intersects`, `merge`, `inset`, `expand`, `center`.
  - `std::math::vector`: `Vec2`/`Vec3`/`Vec4`, `IntVec*`, dot/cross/rotate/
    lerp/distance/length/normalize. `Vec2` and raylib's `RLVector2` are both
    `float[<2>]` aliases; `Rect` is already Yun's UI geometry type.
  - `std::math::matrix`: `Mat2`/`Mat3`/`Mat4`, transforms/projection/inverse.
  - `std::math::quaternion`: `Quat`/`Quaternionf`, axis-angle/euler/slerp.
  - `std::math::linalg`: `LinearSystem` and solve/QR helpers.
  - `std::math::ease`: linear/smoothstep/cubic/quad/back/bounce/elastic/steps/
    cubic Bezier easing (use `@clamped` when inputs need clamping).
- `std::gfx` (loader adoption landed in #686; Vulkan window/surface subset landed in #688; full window/input/DPI adoption planned through #627): window creation, events/
  input, monitors/DPI, clipboard, cursor, drag-and-drop, X11/Wayland/Win32/
  macOS/WASM backends, OpenGL/EGL/Vulkan loaders, and native Vulkan/WGPU/Metal/
  DXGI surface/context helpers. It is a platform layer, not a 2D renderer;
  `yun::render` is the draw-resource/batch/text/clipping/material/capture
  abstraction (#684 landed its core boundary, #686 uses the stdlib Vulkan
  loader for the offscreen Vulkan slice, #688 uses `std::gfx` window/surface
  helpers for the isolated Vulkan windowed smoke, #690 landed backend-neutral
  resources/textures/render targets and the image/GIF upload seam, and #691
  landed backend-neutral font atlases/text draw commands using the CPU raylib
  rasterizer behind the `yun::render` text layer; #692 landed the shared clip
  stack and built-in rounded-clip/inner-shadow materials, while full input/DPI
  adoption and UI migration slices remain planned); see
  [rendering backend decision](rendering-backend.md).
- `lib/vulkan.c3l` (vendored from `c3lang/vendor`, pinned in `UPSTREAM.md`):
  Vulkan types, structs, constants, and API declarations used by `yun::render`;
  its local manifest removes `linked-libraries` so Yun keeps runtime Vulkan
  loading and fallback without a build-time/link-time Vulkan dependency.
- Already-used standard modules: `std::collections` (`List`, `Map`, `Deque`,
  `HashMap`, `Object`, `BitSet`, ...), `std::io`/`std::io::file`/`path`,
  `std::encoding` (`json`, `csv`, `ini`, `regex`, `xml`, base/hex), `std::os`
  (`process`, `env`, `xdg`), `std::thread`/`std::thread::channel`,
  `std::time`, `std::hash`, `std::compression`, `std::sort`, `std::crypto`,
  and `std::core::string`/`DString`. Check for an existing standard equivalent
  before adding new collections, parsers, sorting, hashing, or path logic.

## Adopted in #682

- `src/ui/motion.c3`: easing now delegates to `std::math::ease`
  (`ease::linear`, `ease::cubic_out`, `ease::smoothstep`) while preserving the
  existing `Easing`/`Motion` API and clamped behavior.
- `src/ui/controls.c3`: `pointer_in` delegates to
  `Rect.contains_point_inclusive`, keeping the inclusive UI hit-test contract.
- `src/theme/color.c3`: `lerp8` uses `math::lerp` + `math::clamp`.
- `src/project/selection.c3`: `rect_center` delegates to `Rect.center`.
- `src/project/clusters.c3`: `expand_rect` delegates to `Rect.expand`; `src/ui/scroll_list.c3` `rect_centered_in` uses `Rect.center`.
- `src/vim_bar.c3`: `rect_clip` uses `Rect.intersection` with an explicit empty
  rect fallback, preserving the prior zero-rect result.
- `src/minimap.c3`: `clip_rect_to_panel` uses `Rect.intersection` with the same
  empty-rect fallback origin/size behavior.
- `src/git/panel_layout.c3`: removed the `rect_contains` duplicate; git callers
  use shared `ui::pointer_in` (now backed by standard geometry).
- #675 interaction code (`src/ui/interaction*.c3`) uses `std::math` `Vec2`,
  `Rect` geometry methods, `Vec2.rotate`, `math::deg_to_rad`, and
  `distance_sq`; see [UI interaction architecture](ui-architecture.md).
- #691 render text (`src/render/text_*.c3`, `text_draw.c3`) uses `Vec2`/`Rect`
  geometry and `std::math` trig; only `text_raster.c3` imports raylib for CPU
  glyph rasterization and `rl_text.c3` maps quads via raylib texture APIs at
  the compatibility adapter boundary.
- #692 render clip and materials (`src/render/clip.c3`, `material.c3`, adapter
  slices) use `std::math::geometry::Rect`, `Vec2`/`Vec4`, `Vec2.rotate`, and
  scalar math helpers for shared clip intersection/empty fallback, camera/world
  transforms, DPI scaling, material effective rects/colors, and diagnostics;
  shader sources stay checked-in GLSL/SPIR-V rather than duplicating GLSL
  strings in C3 (the compatibility GLSL is embedded by
  `scripts/build-render-shaders.sh`).
- #714 render primitives (`src/render/primitives*.c3`, `primitives_geometry*.c3`,
  `rl_primitives.c3`, `vulkan_primitives.c3`) use `Vec2`/`Rect`/`std::math`
  trig and geometry for camera world/screen transforms, bounded transform
  stacks, primitive builders, and shared CPU tessellation (rounded rects,
  curves, rings, lines, quads, texture corner/UV math); raylib/Vulkan calls
  stay at the adapter boundary and only the compatibility adapter converts
  radians to raylib degrees. No duplicate matrix/vector primitives were added.
- #715 workspace draw migration (`src/render/workspace*.c3`, migrated
  canvas/project/card/imports/editor/minimap/mods/icons/style callers) uses
  `Vec2`/`Rect`/`std::math` geometry and reuses the #714 primitive builders,
  clip/transform stacks, and camera helpers. Compatibility-bridge matrix calls
  and the remaining raylib skin/markdown/findbar/Vim-bar/selectable-text
  legacy islands (plus non-ASCII scaled/missing-face text fallback) stay
  isolated in `workspace_compat.c3`/`rl_*` adapters/legacy-bridge call sites;
  no new geometry/vector math duplicates were added.

## Intentionally custom / follow-ups

- `src/project/clusters.c3` `rect_intersects` uses inclusive edge semantics
  (`<=`/`>=`) for layout/card visibility, while `Rect.intersects` is strict
  (`>`/`<`). Keep the custom wrapper unless behavior is deliberately changed and
  covered by tests.
- UTF-8/caret helpers appear in several modules (`ui/text.c3`, `input/model.c3`,
  `editor/actions.c3`, `console/buffer_stream.c3`, `vim/text_positions.c3`,
  `markdown/model.c3`, `ai/*`). The public standard modules do not currently
  expose a direct replacement for Yun's caret/truncation rules; centralizing
  them is a follow-up rather than a mechanical swap.
- Domain algorithms without a standard equivalent stay custom: piece-table text
  storage, fuzzy command matching, Markdown parsing/layout, terminal/ANSI
  parsing, import extraction/resolution, workspace/model persistence, and
  custom ASCII/UTF-8 normalization where Yun-specific behavior is required.
- `std::math::matrix`/`quaternion`/`linalg` adoption belongs with the planned
  renderer/camera transform work (#627) and any 3D/math features; do not add
  duplicate matrix/quaternion helpers in the meantime.
- `std::gfx` is not a 2D renderer (`GfxSurface` is a blit surface); keep
  renderer resources/batches/text/materials/render targets in `yun::render`
  (#684 landed the core boundary, #690 landed resources/textures/render
  targets, #691 landed fonts/glyph atlases/text draw commands, #692 landed
  the shared clip stack and built-in materials, and #715 landed the core
  workspace draw migration; UI/overlay migration slices remain planned). The #691 text layer intentionally
  isolates the raylib `LoadFontData` CPU rasterizer behind `text_raster.c3`
  while keeping its public API and adapters backend-neutral.
- `yun::image::PreparedFrame` intentionally retains an `RLImage` backing field
  for zero-copy decode ownership/cleanup until the M3 image migration; this is
  confined to the `yun::image` decode boundary. `src/skin/asset_upload.c3` uses
  only `PreparedFrame` pixel views and stays raylib-free.

## Rules for new code

1. Reuse `std::math`/`std::math::geometry`/`std::math::ease` rather than adding
   local geometry, vector, easing, or scalar-math copies.
2. A thin Yun wrapper is acceptable when it preserves an API name or documents
   different edge semantics; implement it with stdlib calls and test the edge
   behavior rather than duplicating the algorithm.
3. Use `std::gfx` for new platform/window/input/monitor/GPU-connection work;
   do not add a competing window/input abstraction.
4. Keep domain-specific algorithms custom when no standard equivalent exists;
   record the reason here or in the owning issue instead of rewriting for style.
5. When a standard replacement changes behavior (inclusive vs strict bounds,
   optional intersection vs zero rect, rounding), write a test and preserve the
   existing contract unless the issue explicitly changes it.

## Verification

Relevant checks for standard-library cleanup changes: `c3c build`, `c3c test`,
`c3fmt --check $(git ls-files '*.c3')`, `python3 scripts/check-file-sizes.py`,
`scripts/check-docs.sh`, selftest, and the visual suite for UI helper changes.

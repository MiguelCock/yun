# WebGPU feasibility prototype (#628)

Isolated, opt-in spike behind the `yun::render` boundary landed by #626/#627.
It is not built by `project.json`, not wired into `--renderer`, and not part
of CI. The decision record is in
[`docs/rendering-backend.md`](../../docs/rendering-backend.md#webgpu-feasibility-and-decision-628).

## Run

```sh
spikes/webgpu/run.sh
```

Prerequisites: C3 0.8.7 (`c3c`) and a system `wgpu-native` 29.x library
(`libwgpu_native.so`/`libwgpu_native.a`, discoverable via pkg-config or
`WGPU_NATIVE_LIB_DIR`). The prototype links dynamically or statically through
`-l wgpu_native`. No network access is used at build or run time. If `c3c`, a
compatible `wgpu-native`, a Vulkan/Metal/D3D12 driver, or an adapter is
unavailable, `run.sh` prints an explicit `SKIPPED` diagnostic and exits 0;
test failures exit nonzero.

## Scope

- Compiles the production `src/render/{model,draw,backend,resources,target_api}.c3`
  front end into the spike binary unchanged. The spike supplies a backend table
  behind the #626 function-pointer contract and temporarily maps it onto the
  `NULL_TEST` handle tag/kind because production has no `WGPU` enum member or
  tag yet. Production sources and `project.json` are untouched.
- Verifies offscreen clear, colored rectangles, grid lines (`RECT_LINES`/`LINE`),
  clip/scissor push/pop, textured RGBA8 quad + upload/readback round trip,
  R8 glyph atlas with sub-UV/tint glyph draws, render-target create/resize/
  readback, default-target resize, and explicit unsupported-resource errors.
- Uses a minimal hand-written subset of the `webgpu.h` v29 C ABI
  (`bindings_types.c3`, `bindings_structs.c3`, `bindings_api.c3`), three runtime-compiled WGSL
  shaders, and `wgpu-native`'s `AllowProcessEvents` callback path. It does not
  implement window presentation, depth, MSAA, mip levels, public buffer/sampler
  resources, rounded-rect SDFs, text shaping/atlas packaging, materials, or
  batching/instancing.
- Two #626 draw-list gaps are demonstrated with spike-only extensions:
  `render_spike_wgpu_add_triangle` (no `TRIANGLE` command in `RenderDrawList`)
  and `render_spike_wgpu_add_atlas_glyph` (no offscreen-only glyph/UV-rect
  command or `RenderFont`).

## Cleanup and CI impact

No CI workflow, project dependency, or release artifact changes. If the #628
gate closes WebGPU as research-only, delete this directory; if a future issue
reopens the path, promote the spike files behind a real `RenderBackendKind.WGPU`
and backend tag with a separate reviewed slice, a pinned vendored library
strategy, and an explicit CI/package plan.

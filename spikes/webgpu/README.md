# WebGPU feasibility prototype (#628)

Isolated, opt-in spike behind the `yun::render` boundary landed by #626/#627.
It is archived research evidence for the #628 decision (keep as research; see
[`docs/rendering-backend.md`](../../docs/rendering-backend.md#webgpu-feasibility-and-decision-628)).
It is not built by `project.json`, not wired into `--renderer`, and not part of CI.

## Run

```sh
spikes/webgpu/run.sh
```

Prerequisites: C3 0.8.7 (`c3c`) and a system `wgpu-native` 29.x library
(`libwgpu_native.so`/`libwgpu_native.a`). `pkg-config` is used when present to
locate the library and validate its version. A custom directory can be supplied
with `WGPU_NATIVE_LIB_DIR`; because the 29.x ABI is pinned, a custom directory
that is not pkg-config's `libdir` also requires `WGPU_NATIVE_VERSION=29.x`
(system pkg-config metadata is never mixed with a custom directory). The build
links `-l wgpu_native` with an embedded RUNPATH for the chosen directory, and
`run.sh` also prepends it to `LD_LIBRARY_PATH`, so the same library chosen at
link time is loaded at run time. No network access is used at build or run
time.

If `c3c`, a compatible 29.x wgpu-native library, or a graphics adapter/driver
is unavailable, `run.sh` prints an explicit `SKIPPED` diagnostic and exits 0.
The binary returns exit code 77 only for an `UNSUPPORTED` initialization error
(adapter/driver unavailability); `BACKEND_FAILURE` (broken ABI/device/queue/
shader/pipeline/forced failure) exits nonzero and is never mapped to `SKIPPED`.
For deterministic failure-path checks the prototype recognizes
`WGPU_SPIKE_FORCE_UNAVAILABLE=1` (returns 77 -> SKIPPED) and
`WGPU_SPIKE_FORCE_BACKEND_FAILURE=1` (post-device `BACKEND_FAILURE` -> nonzero).

## Scope

- Compiles the production `src/render/{model,draw,backend,resources,target_api}.c3`
  front end into the spike binary unchanged. The spike supplies a backend table
  behind the #626 function-pointer contract and temporarily maps it onto the
  `NULL_TEST` handle tag/kind because production has no `WGPU` enum member or
  tag yet. Production sources and `project.json` are untouched.
- Verifies offscreen clear, colored rectangles, grid lines (`RECT_LINES`/`LINE`),
  clip/scissor push/pop (fractional clip uses production Vulkan-style
  non-negative truncation/floor boundaries), zero-thickness line/`RECT_LINES`
  skip semantics aligned with production Vulkan/raylib, textured RGBA8 quad +
  upload/readback round trip, R8 glyph atlas with sub-UV/tint glyph draws,
  render-target create/resize/readback, default-target resize, and explicit
  unsupported-resource errors. Checks live in `main.c3` and `tests.c3`.
- Uses a minimal hand-written subset of the `webgpu.h` v29 C ABI
  (`bindings_types.c3`, `bindings_structs.c3`, `bindings_api.c3`), three
  runtime-compiled WGSL shaders, and `wgpu-native`'s `AllowProcessEvents`
  callback path. It does not implement window presentation, depth, MSAA, mip
  levels, public buffer/sampler resources, rounded-rect SDFs, text
  shaping/atlas packaging, materials, or batching/instancing.
- Two #626 draw-list gaps are demonstrated with spike-only extensions:
  `render_spike_wgpu_add_triangle` (no `TRIANGLE` command in `RenderDrawList`)
  and `render_spike_wgpu_add_atlas_glyph` (no offscreen-only glyph/UV-rect
  command or `RenderFont`).

## ABI provenance and license

The hand-written C3 declarations in `bindings_types.c3`, `bindings_structs.c3`,
and `bindings_api.c3` are a reduced transcription of the WebGPU native C ABI
from `webgpu.h`/`wgpu.h` as distributed by wgpu-native 29.0.1.1 (derived from
the `webgpu-native/webgpu-headers` project). The upstream `webgpu.h` is
Copyright 2019-2023 WebGPU-Native developers, SPDX BSD-3-Clause; wgpu-native is
dual-licensed MIT/Apache-2.0 (Dawn, referenced only in the decision record, is
BSD-3-Clause). No third-party source or binary is vendored by this directory;
the build links the system wgpu-native library. The C3 subset is hand-written
from the public ABI and this attribution is retained here and in the binding
file headers.

## Retention, cleanup, and CI impact

The #628 gate closed as research-only. This directory is retained as archived
evidence while #627/#629 work continues; no CI workflow, project dependency, or
release artifact references it, so ongoing build/CI cost is zero. Remove
`spikes/webgpu/` when this decision is superseded by a new approved rendering
decision (tracked by a new issue) or when repository cleanup retires archived
spike directories. Any reopening must promote the spike files behind a real
`RenderBackendKind.WGPU`/backend tag in a separate reviewed slice with a pinned
library strategy and an explicit CI/package plan.

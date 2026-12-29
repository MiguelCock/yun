---
name: yun-performance
description: Use when changing frame-loop, draw, input, canvas, editor, highlighting, imports, search, or allocation hot paths, or when investigating slow startup/frame time or adding/running benchmarks in Yun. Covers F3 timings, c3c benchmark, render benchmarks, baseline/delta comparison, profiling, and required checks.
---

# Yun performance

## Scope
- Hot paths: `src/main.c3` (thin shell loop skeleton), `src/app/{app_state,lifecycle,frame,overlays,overlays_search,overlay_actions,workspace_input,workspace_update,explorer,explorer_draw,explorer_input,lsp_drain,draw,diagnostics,settings,settings_diagnostics,settings_fonts,settings_open,commands,commands_canvas,commands_console,commands_files,commands_input,commands_panels,commands_vim,commands_workspace,navigation,visual_suite,ui_matrix,input_script,input_script_assert,input_script_assert_helpers,input_script_fields,input_script_model,input_script_runtime,input_script_session,ai_inline,ai_inline_actions,ai_inline_request,ai_inline_update,ai_panel,ai_panel_chooser,ai_panel_chips,ai_panel_context_menu,ai_panel_diff_input,ai_panel_draw,ai_panel_input,ai_panel_prompt_input,ai_panel_proposals,ai_panel_slash,ai_panel_submit,ai_panel_view,ai_panel_visual}.c3` (phase macros must stay zero-call-cost and preserve frame order), `src/canvas/{model,camera,camera_fit,grid,draw}.c3`, `src/project/*`, `src/editor/{editor,geometry,geometry_cursor,geometry_inlay,buffer,draw,draw_chrome,draw_overlays,inline}.c3`, `src/highlight/{model,queries,injections,roles,runs,highlighter}.c3`, `src/markdown/{model,parse,layout,view}.c3`, `src/imports/{imports,extract,context,paths,resolve,index,scan,cache,draw}.c3`, `src/search/{state,scan,results,replace,layout,input,draw}.c3`, `src/spatial.c3`, `src/workspace.c3`, `src/index_cache.c3`, `src/ui/{ui,motion,surface,overlay,text,controls,button,chip,list_row,text_field,layout}.c3`, `src/settings_panel/{draw,draw_chrome,draw_keys,draw_rows,draw_skin}.c3`, `src/skin/{model,config,layers,lifecycle,assets,draw,budget}.c3`, `src/text/piece_table.c3`, `src/ai/{service,service_acp}.c3` (pumped from `@workspace_update` only when `needs_pump()`; disabled/idle must stay zero-cost), `src/git/{state,state_refresh,state_update,state_actions,diff_view,diff_view_update,diff_view_draw,panel_mouse,panel_input}.c3`, and other per-frame/per-edit rendering and data paths.
- Benchmarks: `@benchmark` functions in `src/benchmarks.c3` (`c3c benchmark`, `scripts/benchmark.sh`); render benchmark flags `--benchmark`, `--benchmark=N`, `--benchmark-frames=N`; F3 in-app frame/update/draw/scan timings.
- Canonical docs: [verification matrix](../../../CONTRIBUTING.md#verification-matrix), [benchmarking and CI trends](../../../docs/contributing/benchmarking.md), [performance baseline report](../../../docs/contributing/performance-baseline.md), [troubleshooting: the window feels slow](../../../docs/guide/troubleshooting.md#the-window-feels-slow), [README quick keys](../../../README.md#quick-keys), [app shell skill](../yun-app-shell/SKILL.md), [testing skill](../yun-testing/SKILL.md), and [visual review skill](../yun-visual-review/SKILL.md).

## Measure first
- Establish a baseline before changing code and compare after on the same machine, compiler/build flags, fixture project, window/frame settings, and software-GL configuration. Do not compare numbers across environments or quote timings without the command and setup.
- Use F3 to locate the bottleneck (`frame/update/draw/scan` breakdown) before optimizing. Prefer algorithmic/allocation/invalidation fixes over micro-tweaks.
- Repeatable O2 workflow: `scripts/benchmark.sh micro --repeat 3`, `scripts/benchmark.sh render --cards 200 --frames 240`, or `scripts/benchmark.sh all`. The script builds at `-O2`, validates that result lines were reported, and writes readable/raw logs plus metadata (`metadata-*.txt`) under `build/benchmark-results/` (override with `--output DIR`); render mode uses a temp HOME/XDG and wraps itself in `xvfb-run -a` when `DISPLAY` is unset, forcing software GL unless `LIBGL_ALWAYS_SOFTWARE` is already set. `C3C=/path/to/c3c` selects the compiler.
- Microbenchmarks: `c3c benchmark` runs `@benchmark` functions in `src/benchmarks.c3` (or `c3c benchmark -O2 --suppress-run` then run `./build/benchmarkrun`). Add a focused `@benchmark` for pure hot loops when a perf change needs a repeatable measurement.
- Render benchmark: `c3c build -O2 && LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a ./build/yun --benchmark=200 --benchmark-frames=240` (or `scripts/benchmark.sh render --cards 200 --frames 240`). Locally `c3c run -- --benchmark`, `--benchmark=N`, and `--benchmark-frames=N` are available. Record cards/folders/frames, avg/min/max, and over-16.7ms counts, and note caveats (60 fps cap/raylib `WaitTime` spin, software GL not GPU perf, synthetic cards vs saved workspace, shared-runner noise, 30 warmup frames).
- CI's `benchmark` job runs O2 micro (`--repeat 3`) and headless software-GL render (200 cards, 240 frames) via `scripts/benchmark.sh`, uploads `benchmark-results` (14-day retention), and fails on build/runtime errors or missing result lines. Numeric timings are **non-gating** — no pass/fail thresholds on shared runners; do not describe it as a threshold gate. The `c3c` compiler is built/tested with 0.8.7 (CI pins it); note if your local compiler differs.

## Hot-path rules
- Avoid per-frame or per-edit heap allocations and whole-buffer copies; reuse buffers, caches, and precomputed bounds. Keep text edits on the piece table/line index path.
- Preserve correctness and invalidation invariants: cache invalidation and spatial/import/index/workspace/draw caches must stay consistent with edits, selection, layout, and workspace restore. Existing hot-path caches include workspace restore path/bounds/grid state, per-thread import extraction and arrow-route caches, module-lookup index, highlight/Markdown rendered state, piece-table piece cursor, and skin asset lifecycle/texture budget; add tests for cache hits, invalidation, and ownership/leaks.
- Skin textures share `TEXTURE_BUDGET_BYTES` (128 MiB split across active assets) with LRU-style eviction of unreferenced assets and GIF frame limits; keep budget arithmetic and cleanup tested when changing assets.
- Keep worker-thread work (project scan, search, LSP reader, git executor) off the main thread and deliver results through channels; only the main thread renders and mutates UI state.
- Use `mem`/`tmem` allocators deliberately and never let temp memory escape a pool or cross threads.
- Do not degrade visual behavior or input semantics for a micro-optimization. For rendering LOD or draw changes, review the affected visual states.
- Add or update `@test` coverage for correctness around the changed logic, and preserve or add a benchmark for the hot path. Document remaining limitations with numbers instead of vague claims.

## Required checks
Run the rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) that apply; do not substitute a shorter list.
- Build, test, and format for C3 changes.
- Selftest for app shell/frame/draw changes.
- Benchmark: `scripts/benchmark.sh` O2 micro/render before/after for frame/update/render/perf changes (or direct equivalent commands); report exact commands, environment, and numbers/logs. CI's `benchmark` job uploads non-gating `benchmark-results` artifacts.
- Visual (`scripts/visual-check.sh` with manifest/semantic/Linux golden comparison + manual review) for draw/rendering/UI changes.
- Sanitizer (address-sanitizer test/build/smoke) for allocator, lifetime, cleanup, or threading changes.
- Docs checks (`scripts/check-docs.sh`; `--release <tag>` for release notes) when user docs/perf notes change; run `git diff --check` before committing.
- State any gate that could not run or any environment caveat in the PR.

## Ownership
Work in your issue's worktree and do not edit the primary checkout or another agent's worktree; see [CONTRIBUTING.md#parallel-agents-and-worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees). Do not create baseline artifacts or scripts owned by another issue without coordinating.

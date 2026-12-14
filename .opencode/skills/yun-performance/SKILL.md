---
name: yun-performance
description: Use when changing frame-loop, draw, input, canvas, editor, highlighting, imports, search, or allocation hot paths, or when investigating slow startup/frame time or adding/running benchmarks in Yun. Covers F3 timings, c3c benchmark, render benchmarks, baseline/delta comparison, profiling, and required checks.
---

# Yun performance

## Scope
- Hot paths: `src/main.c3` (frame loop, draw pass, input, benchmark flags), `src/canvas.c3`, `src/project/*`, `src/editor.c3`, `src/highlight.c3`, `src/imports.c3`, `src/search.c3`, `src/spatial.c3`, `src/index_cache.c3`, `src/ui.c3`, and other per-frame/per-edit rendering and data paths.
- Benchmarks: `@benchmark` functions in `src/benchmarks.c3` (`c3c benchmark`); render benchmark flags `--benchmark`, `--benchmark=N`, `--benchmark-frames=N`; F3 in-app frame/update/draw/scan timings.
- Canonical docs: [verification matrix](../../../CONTRIBUTING.md#verification-matrix), [troubleshooting: the window feels slow](../../../docs/guide/troubleshooting.md#the-window-feels-slow), [README quick keys](../../../README.md#quick-keys), [app shell skill](../yun-app-shell/SKILL.md), [testing skill](../yun-testing/SKILL.md), and [visual review skill](../yun-visual-review/SKILL.md).

## Measure first
- Establish a baseline before changing code and compare after on the same machine, compiler/build flags, fixture project, window/frame settings, and software-GL configuration. Do not compare numbers across environments or quote timings without the command and setup.
- Use F3 to locate the bottleneck (`frame/update/draw/scan` breakdown) before optimizing. Prefer algorithmic/allocation/invalidation fixes over micro-tweaks.
- Microbenchmarks: `c3c benchmark` runs `@benchmark` functions in `src/benchmarks.c3`. Add a focused `@benchmark` for pure hot loops when a perf change needs a repeatable measurement.
- Render benchmark: `c3c build && LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a ./build/yun --benchmark=200 --benchmark-frames=240` (CI's non-gating benchmark shape). Locally `c3c run -- --benchmark`, `--benchmark=N`, and `--benchmark-frames=N` are available. Record cards/folders/frames, avg/min/max, and over-16.7ms counts.
- CI's `benchmark` job is non-gating and prints timings only; do not describe it as a pass/fail threshold. The `c3c` compiler is built/tested with 0.8.4; note if your local compiler differs.

## Hot-path rules
- Avoid per-frame or per-edit heap allocations and whole-buffer copies; reuse buffers, caches, and precomputed bounds. Keep text edits on the piece table/line index path.
- Preserve correctness and invalidation invariants: cache invalidation and spatial/import/index caches must stay consistent with edits, selection, layout, and workspace restore.
- Keep worker-thread work (project scan, search, LSP reader, git executor) off the main thread and deliver results through channels; only the main thread renders and mutates UI state.
- Use `mem`/`tmem` allocators deliberately and never let temp memory escape a pool or cross threads.
- Do not degrade visual behavior or input semantics for a micro-optimization. For rendering LOD or draw changes, review the affected visual states.
- Add or update `@test` coverage for correctness around the changed logic, and preserve or add a benchmark for the hot path. Document remaining limitations with numbers instead of vague claims.

## Required checks
Run the rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) that apply; do not substitute a shorter list.
- Build, test, and format for C3 changes.
- Selftest for app shell/frame/draw changes.
- Benchmark: `c3c benchmark` and the render benchmark before/after for frame/update/render/perf changes; report exact commands and numbers.
- Visual (`scripts/visual-check.sh` + manual review) for draw/rendering/UI changes.
- Sanitizer (address-sanitizer test/build/smoke) for allocator, lifetime, cleanup, or threading changes.
- Docs checks when user docs/perf notes change; run `git diff --check` before committing.
- State any gate that could not run or any environment caveat in the PR.

## Ownership
Work in your issue's worktree and do not edit the primary checkout or another agent's worktree; see [CONTRIBUTING.md#parallel-agents-and-worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees). Do not create baseline artifacts or scripts owned by another issue without coordinating.

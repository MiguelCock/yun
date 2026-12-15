# Yun 0.6.0 pre-optimization performance baseline (issue #459 / #445)

Captured: 2026-12-14 (worktree `/tmp/opencode/wt-445-perf-baseline`, branch `445-perf-baseline`)
Commit under test: `e01ddbbcc57536581024780cab103eb038b1fe5a` (`#448 keep LSP documents registered across root and server restarts (#449)`)
Scope: measurement/report only. No application code, tests, or repo docs were changed. The main checkout's `.yun` was only read (its `workspace.json` mtime is unchanged).

For the current reproducible O2 workflow and CI trend artifacts, see
[benchmarking and CI trends](benchmarking.md). This page records the original
one-off capture and its findings.

---

## 1. Environment and caveats

| Item | Value |
| --- | --- |
| CPU | Intel Core i5-10300H @ 2.50 GHz, 8 logical CPUs, governor `powersave` (turbo observed ~4.0 GHz when active) |
| RAM / OS | 15 GiB RAM (4.1 GiB available at start), Linux `cachyos-x8664` 7.3.6-1-cachyos x86_64 |
| GPU / display | Intel UHD Graphics (CML GT2), Mesa 26.3.2, OpenGL 4.6, desktop `DISPLAY=:0` (XWayland/Mutter). No `Xvfb`/`xvfb-run` installed; software GL was forced with `LIBGL_ALWAYS_SOFTWARE=1` on the same display. |
| Compiler | `c3c 0.8.7` (LLVM 23.1.7). Repo/CI pins **0.8.4**; note the version difference when comparing absolute numbers. |
| Build config | `project.json`: `cpu: generic`, default `opt: O0`; built with `c3c build` (O0) and `c3c build -O2`. |
| Runtime config | Isolated clean `HOME` / `XDG_*` under `/tmp/opencode/perf-baseline/home` (default dark config, bundled JetBrains Mono UI/editor fonts, no user skins). OS font scan still sees `/usr/share/fonts` (925 files). |
| Grammar/runtime assets | `YUN_GRAMMAR_DIR=/tmp/opencode/perf-baseline/grammars` containing symlinks to the 55 prebuilt `lib/*/linked-libs/linux-x64/*.so` from the main checkout (read-only). Run binaries with CWD = worktree root so `assets/` resolves. |
| Machine noise | Shared desktop (Firefox, ghostty, other agent worktrees); load average ~1.4–2.3; a sibling `c3c test` process was active during part of the capture. Occasional 60–130 ms wall stalls with almost no process CPU were observed (scheduler/compositor). CPU frequency/thermal variation also affected CPU-time micro measurements. Medians/ranges below reflect this. |

### Fixture (do not mutate main `.yun`)

Copied the 698-card workspace from `/home/miguelcock/projects/c3/yun/.yun/workspace.json` into a disposable template at `/tmp/opencode/perf-baseline/fixtures/repo698-template`:

- 698 files, 162 folders, 24 MB on disk (only paths listed in the workspace copied; `.git`, `build`, and untracked files excluded; mtimes preserved).
- `.yun/workspace.json`: 181,773 bytes, workspace v5, saved camera `(target 2459.77, 1419.79; zoom 0.312659)`, 698 cards open, 161/162 folders collapsed.
- `.yun/cache/imports.bin`: 512,929 bytes, 433 records; in the copied fixture 430 files match mtime/size and 3 cached paths are missing.
- `.yun/cache/symbols.bin`: 100,458 bytes, 429 records; 397 files match mtime/size and 32 are stale (mtime/size changed after cache creation).
- Each measured run restored a fresh copy from the template so workspace/cache writes on exit did not leak between runs.

---

## 2. Build commands, build time, and binary size

Commands from the worktree root:

```sh
c3c clean
c3c build            # O0 -> build/yun
c3c build -O2        # O2 -> build/yun
```

| Build | Command | Wall / user / sys | Binary size | `text` / `data` / `bss` | Debug/strip state |
| --- | --- | --- | --- | --- | --- |
| O0 | `c3c build` | 2.55 s / 4.94 s / 1.18 s | **7,842,832 B** (7.84 MB) | 4,809,667 / 112,696 / 264,704 | ELF PIE with debug_info, not stripped |
| O2 | `c3c build -O2` | 5.10 s / 23.15 s / 1.08 s | **7,305,904 B** (7.31 MB) | 3,281,535 / 89,960 / 199,136 | ELF PIE with debug_info, not stripped |
| O0 stripped | `strip --strip-debug` (copy) | — | 5,463,144 B (5.46 MB) | — | no debug sections |
| O2 stripped | `strip --strip-debug` (copy) | — | 3,858,528 B (3.86 MB) | — | no debug sections |

SHA-256:
- O0 `236b7aef82a6077973c7e8fff66e1909e003af27f66af27a387d2477af2679b7`
- O2 `9082e5a4e79e4a99c226f47f82488b90a9f2a8515b3bac20dea1a68a03b3ffc1`

Weight context: the 55 prebuilt grammar `.so` files linked into `linked-libs/linux-x64` total **71,900,760 B (~68.6 MiB)** uncompressed (from the main checkout). Release binaries are currently unstripped; debug stripping removes 47% of the O2 binary.

---

## 3. Microbenchmarks (`c3c benchmark`)

Built with `c3c benchmark --suppress-run` / `c3c benchmark -O2 --suppress-run`, then ran the resulting benchmark binary 3 times with `YUN_GRAMMAR_DIR` set and CWD = worktree root. Values are median of 3 runs (range in parentheses); harness reports 10,000 iterations per benchmark.

| Benchmark | O0 | O2 | O0/O2 |
| --- | --- | --- | --- |
| `bench_hit_test` | 0.517 µs (0.502–0.543) | 0.115 µs (0.111–0.119) | 4.5× |
| `bench_content_bounds_cached` | 0.027 µs (0.026–0.042) | 0.023 µs (0.023–0.027) | ~1.2× |
| `bench_content_bounds_uncached` | 5.040 µs (4.660–5.050) | 0.961 µs (0.950–1.130) | 5.2× |
| `bench_runs_for_line` (all lines of 8 KB/60-line C3 source) | 585.97 µs (571.35–586.14); 5.86 s total | 91.27 µs (90.19–94.96); 0.913 s total | **6.4×** |

The cached content-bounds benchmark is ~0.02–0.03 µs; uncached bounds on 200 cards cost ~1 µs O2 (5 µs O0), showing why `invalidate_bounds()` on every append/frame is expensive.

`bench_runs_for_line` is the highlight/run-splitting hot path (~1.5 µs/line O2, ~9.8 µs/line O0).

---

## 4. Render benchmark (`--benchmark=N --benchmark-frames=240`)

### 4.1 Standard (vsync + 60 fps cap) — GPU display

Command shape (clean env, CWD worktree root):

```sh
./build/yun --benchmark=200 --benchmark-frames=240
./build/yun --benchmark=698 --benchmark-frames=240
./build/yun --benchmark=1000 --benchmark-frames=240
```

3 runs each; median reported (ranges for max and over-16.7 counts show run variance):

| Build | Cards | avg | min | max | over 16.7 ms | fps | Process CPU (user+sys) / run |
| --- | --- | --- | --- | --- | --- | --- | --- |
| O0 | 200 | 16.67 ms | 16.51 | 17.56 | 15 (14–16) | 60.0 | 0.86 s |
| O2 | 200 | 16.66 ms | 16.52 | 16.79 | 17 (12–17) | 60.0 | 0.61 s |
| O0 | 698 | 16.66 ms | 16.54 | 16.80 | 11 (9–14) | 60.0 | 0.91 s |
| O2 | 698 | 16.66 ms | 16.52 | 16.83 | 14 (13–17) | 60.0 | 0.93 s |
| O0 | 1000 | **16.89 ms** | 16.53 | **44.0–71.1** | 17 (16–17) | 59.2 | 0.86 s |
| O2 | 1000 | 16.66 ms | 16.39 | 16.92 | 16 (9–16) | 60.0 | 0.78 s |

**Important methodology finding:** the default render benchmark is dominated by the 60 fps floor. Raylib `WaitTime` sleeps 95% of the remaining frame budget and busy-spins the last 5% (`0.05 × 16.67 ms ≈ 0.83 ms` CPU/frame), and `glfwSwapInterval`/vsync blocks presentation. Consequently 200/698-card averages are pinned at ~16.66 ms for both O0 and O2 and cannot expose sub-16.7 ms work differences. Only O0's 1000-card spikes (44–71 ms max, avg 16.89 ms) escaped the cap.

### 4.2 Software GL (`LIBGL_ALWAYS_SOFTWARE=1`, CI-like rasterizer, still on desktop XWayland)

| Build | Cards | avg | min | max (2 runs) | over 16.7 ms | process CPU | peak RSS / threads |
| --- | --- | --- | --- | --- | --- | --- | --- |
| O0 | 200 | 16.75 ms | 16.56 | 21.6 / 23.8 | 25 / 26 | 11.18 s | 119.6 MB / 34 |
| O2 | 200 | 16.70 ms | 16.55 | 17.1 / 19.7 | 14 / 25 | 10.91 s | 119.6 MB / 34 |
| O0 | 698 | 16.75 ms | 16.51 | 20.1 / 33.0 | 23 / 23 | 12.77 s | 122.5 MB / 34 |
| O2 | 698 | 16.79 ms | 16.45 | 20.8 / 22.3 | 34 / 51 | 12.47 s | 122.3 MB / 34 |

With llvmpipe the process uses ~2.5 CPU cores continuously (~40 ms CPU per 16.7 ms frame across llvmpipe threads), ~34 threads, and ~120–122 MB RSS. These numbers are dominated by software rasterization, not app logic.

### 4.3 Spin-free CPU work per frame (GPU display)

To separate app/driver CPU work from the 60 fps cap and the raylib 5% busy-spin, a temporary `LD_PRELOAD` shim (`/tmp/opencode/perf-baseline/tools/trace.so`, `YUN_NO_SPIN=1`) extended `nanosleep` to cover WaitTime's remaining budget and sampled `CLOCK_PROCESS_CPUTIME_ID` at frame boundaries. This changes the printed frame period to ~16.97 ms and is **only** for CPU-work attribution, not for the official capped numbers above. Two runs per cell; values are process CPU/ms per steady-state frame (timing noise from shared CPU/frequency; treat as ~±20%):

| Build | Cards | CPU avg (range) | p50 | p99 | max | RSS |
| --- | --- | --- | --- | --- | --- | --- |
| O0 | 200 | 1.72 ms (1.26–2.17) | 1.58 | 3.74 | 5.02 | 70.6 MB |
| O2 | 200 | 2.13 ms (2.09–2.17) | 2.08 | 4.26 | 4.68 | 70.4 MB |
| O0 | 698 | 2.54 ms (2.49–2.59) | 2.52 | 4.83 | 6.23 | 71.2 MB |
| O2 | 698 | 2.43 ms (2.38–2.48) | 2.40 | 4.42 | 5.76 | 71.0 MB |
| O0 | 1000 | 2.57 ms (2.45–2.68) | 2.53 | 4.71 | 7.91 | 71.4 MB |
| O2 | 1000 | 2.40 ms (2.36–2.44) | 2.28 | 4.42 | 7.47 | 71.4 MB |

For the synthetic grid benchmark (~2–3 ms/frame CPU on this machine), O0 vs O2 is within run-to-run noise; most frame CPU is raylib/UI/driver work, and the benchmark's camera path keeps only a sparse set of cards visible. That is **not** representative of the saved real workspace layout (see §5.2).

---

## 5. Startup and project open baseline

### 5.1 Measurement method

No application code was changed. External instrumentation:

- `/tmp/opencode/perf-baseline/tools/trace.so` (C, `LD_PRELOAD`): timestamps `fopen`/`fclose`/`opendir`/`closedir` relative to `CLOCK_MONOTONIC`, logs `CLOCK_PROCESS_CPUTIME_ID` (all process threads), wraps `glXSwapBuffers` when `TRACE_SWAP=1`, and logs raylib `nanosleep` calls when `TRACE_SLEEP=1`.
- `/tmp/opencode/perf-baseline/tools/measure.py` / `run_all.py`: launches fresh fixture copies, samples `/proc/<pid>/status` (RSS/threads), records wall time and `wait4` rusage.
- Project open runs used `./build/yun <fixture> --benchmark-frames=1`. That makes the app exit after opening + 30 warmup frames + 1 sample (~0.8 s total wall); phase markers below isolate open from that 30-frame benchmark tail.
- Clean HOME, `YUN_GRAMMAR_DIR` as described in §1.

Marker definitions:
- `root scan`: first `opendir(fixture root)` after argument parsing.
- `workspace open`: `fopen(.yun/workspace.json)`.
- `imports open`: `fopen(.yun/cache/imports.bin)` (warm/cache-hit path).
- `recovery marker`: `fopen(.yun/recovery/active)` written by `recovery::begin()` at the end of opening setup (after `import_index.start_scan()` and LSP root handling).
- `first swap` / `first swap end`: entry/exit of the first `glXSwapBuffers` after the recovery marker, i.e. submission/presentation of the first visual project frame.
- `first draw asset`: first icon asset open after recovery (next frame's folder/card icon load).

### 5.2 Warm 698-card workspace (workspace + valid import cache): O2 vs O0

Process starts from load to root scan, median of 4 runs (ranges in brackets). CPU is cumulative process CPU across all threads.

| Marker / phase | O2 median (range) | O0 median (range) |
| --- | --- | --- |
| Process start → root scan start | **91.6 ms** (87.7–103.7), CPU 74.2 ms | 99.1 ms (95.0–100.7), CPU 82.0 ms |
| Root scan → workspace.json open (scan/build/4 loading frames) | **102.9 ms** (99.1–140.2), CPU 66.4 ms | 119.2 ms (106.0–157.0), CPU 93.9 ms |
| Workspace file read (`fopen`→`fclose`) | 0.12 ms | 0.13 ms |
| Workspace parse/apply → imports.bin open* | **12.1 ms** (10.7–21.8), CPU 11.9 ms | 129.1 ms (72.5–156.3), CPU 128.1 ms |
| Import cache read (`fopen`→`fclose`) | 0.11 ms | 0.16 ms |
| Import cache validate/store → recovery marker | **9.9 ms** (8.0–16.5), CPU 9.8 ms | 37.1 ms (20.2–51.2), CPU 36.8 ms |
| Recovery marker → first swap entry (setup + first-frame update/draw submit) | 3.3 ms (2.2–4.1), CPU 4.9 ms | 3.3 ms (2.7–6.6), CPU 5.1 ms |
| `glXSwapBuffers` block on first project frame | **141.8 ms** (102.3–151.1), CPU +0.7 ms | 2.7 ms (0.2–65.2), CPU +0.35 ms; high variance |
| **First visual frame presented** (start → first swap end; median) | **360.8 ms** (360.4–388.9) | **397.1 ms** (365.7–455.3) |
| Next draw asset marker | 361.8 ms (361.1–390.6) | 398.0 ms (366.3–456.0) |
| Total process wall incl. 30 warmup + 1 sample frames | 800.3 ms (777.7–832.9) | 840.3 ms (828.5–918.5) |
| Total process CPU (user+sys, whole run) | **244.9 ms** (211.3–341.9) | **441.8 ms** (371.3–552.0) |
| Peak RSS / peak threads | **72.0 MB** / **21** | 71.8 MB / 21 |

\* Includes `workspace::load` + `config`/`apply_settings` font reload etc. The file read itself is ~0.1 ms; the cost is JSON parse, `Project.find_card()` (linear scan per saved card → O(cards²)), and restore apply.

Observations:
- O2 is ~2× faster in total CPU and ~2× faster on the workspace-apply and cache-validation phases; O0 pays ~197 ms extra CPU before the first frame.
- Warm O2 open itself (start → workspace ready) is ~194 ms; end of open setup ~216 ms; first frame becomes visible at ~361 ms, but **~142 ms of that is blocked inside `glXSwapBuffers`** with only ~5 ms of CPU submitted. The saved camera shows **~677 of 698 cards** in view (`1280×720` at zoom 0.3127, card 704×730 with 64-unit cull margin); on-screen card width is ~220 px > `CARD_DETAIL_MIN_PX = 180`, so those cards take the full-detail path. The synthetic grid benchmark never exercises this dense/overlapping deck view.
- First frame present block is ~102–156 ms in most warm/no-workspace/cold runs; on the faster O0 runs it occasionally was ~0.2–65 ms (high variance, likely scheduling/GPU timing), so treat the first-swap wait as "typically ~100–150 ms".

### 5.3 Warm / no-workspace / no-cache / cold variants (698 cards)

Scenarios: `warm` = workspace.json + valid caches; `no_workspace` = valid caches but no workspace file (fresh layout); `no_cache` = workspace file but no imports/symbol cache; `cold` = neither. Median of 3 runs except warm 4.

| Build | Variant | Total wall | Total CPU (user+sys) | Peak RSS | Peak threads | First frame presented (median) |
| --- | --- | --- | --- | --- | --- | --- |
| O2 | warm | 800 ms | **245 ms** | 72.0 MB | 21 | 360.8 ms |
| O2 | no_workspace | 809 ms | 261 ms | 71.7 MB | 21 | 364.6 ms |
| O2 | no_cache | 1019 ms | **5219 ms** | **115.8 MB** | 21 | 360.9 ms |
| O2 | cold | 1015 ms | **5142 ms** | **117.2 MB** | 21 | 369.7 ms |
| O0 | warm | 840 ms | **442 ms** | 71.8 MB | 21 | 397.1 ms |
| O0 | no_workspace | 845 ms | 432 ms | 71.7 MB | 21 | 390.8 ms |
| O0 | no_cache | 1077 ms | **4981 ms** | **114.3 MB** | 21 | 372.7 ms |
| O0 | cold | 1046 ms | **5269 ms** | **119.1 MB** | 21 | 365.2 ms |

Cache miss cost: importing 430+ supported files from scratch with the 8-worker pool consumes **~5.1–5.2 s CPU**, raises peak RSS by **+43–47 MB** (72 → 114–119 MB), and adds ~220 ms wall to the 1-sample run; warm cache validation is ~10 ms (O2) / ~37 ms (O0). Peak threads stay at 21 (main + prewarmed search/symbol/import workers + git/other).

### 5.4 No-project / selftest startup (`--selftest`)

Median of 3 runs with no preload, clean env:

| Build | Wall | CPU (user+sys) | Peak RSS | Threads |
| --- | --- | --- | --- | --- |
| O0 | 151–168 ms (after removing a contention outlier) | 92–101 ms | ~71 MB | 21 |
| O2 | 151–173 ms | 88–108 ms | ~69.6 MB | 21 |

Startup before project open (to `opendir(root)`) is ~91–99 ms in warm open runs, consistent with selftest: window/raylib init, bundled font loads, OS/user font directory scan, and prewarming the 21-thread worker pools all happen before a project opens. No-project startup target (<250 ms) is met on this machine.

### 5.5 Isolated workspace/cache probe (`/tmp/opencode/perf-baseline/c3probe`)

To time `workspace::load`, `ImportIndex.load_cache`, and `Symbols.load_cache` directly without opening the UI, a temporary copy of the project at `/tmp/opencode/perf-baseline/c3probe` added three `@test` probes under `probe/` and used `c3c test --test-noleak --suppress-run` for O0 and `-O2` for O2. Five runs each (test runtime uses tracking allocator style overhead; absolute values are inflated vs app trace — compare ratios/ranges):

| Probe | O0 median (range) | O2 median (range) |
| --- | --- | --- |
| `Workspace.load` (698 cards restored) | 206.8 ms (182.0–271.3) | 46.4 ms (28.2–64.4) |
| `ImportIndex.load_cache` (430 files loaded) | 28.4 ms (25.1–29.3) | 13.4 ms (8.4–22.2) |
| `Symbols.load_cache` (397 of 429 records valid) | 6.1 ms (4.3–8.4) | 2.9 ms (1.7–3.7) |

Symbol cache validation is **deferred** on normal open (`symbols.defer_project()`; `auto_scan=false`), so it is not part of the warm open baseline until Connections or the symbol palette is used. The fixture contains 32 stale symbol records and 3 missing import-cache paths; cache validation correctly rejects them.

---

## 6. Highlight/editor hot-path observations

- `bench_runs_for_line` (10,000 iterations over all 60 lines of an 8 KB C3 source): **91.3 µs O2 / 586 µs O0** per iteration (~6.4×); median per line ~1.5 µs O2 / ~9.8 µs O0.
- `editor::draw_text_highlighted` calls `highlighter.ensure_parsed()` every draw; `Highlighter.ensure_parsed()` copies the entire buffer (`table.slice(0, length, allocator)`) and deletes/fully reparses the tree whenever `mark_dirty()` was called (no incremental parse).
- Per visible line per frame, `draw_text_highlighted` calls `table.slice`, `runs_for_line` (which builds a `List{Span}` in tmem), then issues one `rl::draw_text_ex` per span; `Highlighter.runs_for_line` scans spans from `run_cursor` and loops over active spans for every output run. Highlight/span work scales with visible lines × spans per line and is paid every frame for awake/focused cards.
- Cached content bounds are ~0.02 µs vs ~1.0 µs uncached for 200 cards (O2); every `append_card` currently calls `invalidate_bounds()` (walks all folders), so 698 appends at open are O(cards × folders); batch invalidation after scanning/layout avoids this.

---

## 7. Top bottlenecks and recommended first experiments

1. **Fix benchmark methodology first (expected: makes all subsequent work measurable).** The default render benchmark is pinned at the 16.67 ms vsync/60 fps floor and includes raylib's 0.83 ms/frame busy-spin; it cannot see the O0/O2 ~2× open CPU gap or the dense-frame problem. Run CI/local trends with **O2 (`c3c build -O2`)** and capture spin-free CPU/frame (or an uncapped/offscreen path) in addition to the capped avg/min/max. Add a 698-card deck-layout fixture with saved camera (or `--benchmark` dense layout) because the synthetic grid path only shows a few cards at a time.
2. **Dense overlapping first frame / saved-workspace camera (largest wall impact seen).** In the real 698-card workspace, ~677 cards are in the saved viewport (deck stack overlap; 220 px wide cards > `CARD_DETAIL_MIN_PX=180`), and the first project frame blocks ~100–150 ms in `glXSwapBuffers` with only ~5 ms CPU submit; first visible frame ~361 ms O2. Experiment: overlap/spatial culling or force LOD/title-only draw when cards heavily overlap or zoom below a density threshold; avoid drawing full card bodies/placeholders for hundreds of occluded deck cards. Expected: remove most of the ~100–150 ms present wait and make steady-state pan/zoom at saved zoom viable; verify with a dense-workspace benchmark, not the current sparse camera path.
3. **Workspace restore is O(cards²) via `Project.find_card()` + per-card work.** O2 app trace apply+import-cache phase ~22 ms, O0 ~166 ms (and O0 probe `workspace::load` 207 ms vs O2 46 ms; probe range 28–64 ms O2 due test runtime). Replace linear `find_card` with a path→index hash (or reuse/rebuild `folder_index` style map) and batch `invalidate_bounds()` after restore/append; target restore apply <50 ms already on O2 but this removes the quadratic cliff for 10k files / 1–2k cards. Expected: O(1) lookup and ~5–10× restore apply improvement at 700 cards, much larger at 10k.
4. **Startup work before a project opens (~91–99 ms to root scan).** Fonts OS scan + bundled font loads + 3 thread pools prewarmed to 21 threads happen before argument/project handling; no-project startup is ~151 ms. Defer pool prewarm until first search/import/index use (or lazy-spawn on `add_task`), lazy-scan OS fonts or cache the mono font list, and avoid duplicate font reloads in `apply_settings` during `finish_open` (font TTF is opened/reloaded multiple times in the open trace). Expected: ~20–50 ms off every launch and fewer idle threads.
5. **Import cold-cache rebuild cost (+~5 s CPU, +44 MB RSS, +~220 ms wall).** Keep the warm cache path (430 records validated in ~10 ms O2); reduce cold scan allocations/per-file parser+query setup and worker memory (peak 115–119 MB vs 72 MB warm). Add 200/698/10k-file cold-cache baselines and measure per-file CPU; target 10k files <2 s needs lower per-file cost than current ~12 ms CPU/file.
6. **Highlight/editor hot path.** O0→O2 is 6.4× on `bench_runs_for_line`; `ensure_parsed` copies+full reparses on every dirty mark and `draw_text_highlighted` rebuilds per-line runs every frame/span. Experiment: incremental parse/spans, cache runs per line/paragraph, avoid per-frame `table.slice`/span allocations, and avoid re-drawing unchanged spans; benchmark with multi-card visible editors, not just one 8 KB buffer.
7. **Secondary cleanups:** `imports.load_cache` / `symbols.load_cache` call `file::get_size` + `file::last_modified` separately (two `stat` calls per record); combine into one stat. Workspace restore/cache logic is already below target on O2, but symbols only validate lazily (~2–3 ms O2 for 429 records). Release packaging: strip debug from release binaries (7.31 MB → 3.86 MB O2) and consider optional grammar packs (~69 MB uncompressed `.so` set).

---

## 8. Reproducibility / artifact index

All artifacts are under `/tmp/opencode/perf-baseline/` (nothing committed to the repo; no PR opened):

- `bin/yun-O0`, `bin/yun-O2`, `bin/yun-O0-stripped`, `bin/yun-O2-stripped`, `bin/micro-O0`, `bin/micro-O2`, `bin/probe-O0`, `bin/probe-O2`
- `fixtures/repo698-template/` (pristine copied workspace fixture) and `fixtures/run698/` (last disposable run copy)
- `grammars/` (symlinks to main checkout's 55 prebuilt grammar `.so` files)
- `home/` (clean runtime config; default config file created on first run)
- `tools/trace.c`, `trace.so` (LD_PRELOAD file/open/swap/CPU/sleep tracer; env `TRACE_LOG`, `TRACE_SLEEP=1`, `TRACE_SWAP=1`, `YUN_NO_SPIN=1`)
- `tools/measure.py`, `tools/run_all.py`, `tools/run_render_clean.py` (measurement drivers)
- `tools/xsend.c` (XTest helper; not needed for the final baseline numbers)
- `c3probe/` (temporary copy with `probe/perf_{workspace,imports,symbols}.c3` test probes)
- `results/*.json` (raw per-run metrics: `open.json`, `render_standard_gpu.json`, `render_standard_software.json`, `render_cpu_work.json`, `micro.json`, `selftest*.json`)
- `logs/` (per-run stdout/stderr and trace logs)

Key example environment prefix used for all runs:

```sh
export PERF=/tmp/opencode/perf-baseline
export YUN_GRAMMAR_DIR=$PERF/grammars
export HOME=$PERF/home
export XDG_CONFIG_HOME=$PERF/home/.config
export XDG_DATA_HOME=$PERF/home/.local/share
cd /tmp/opencode/wt-445-perf-baseline
```

Key commands:

```sh
# builds
c3c build; c3c build -O2

# microbenchmarks (build then run; 3 repeats per build)
c3c benchmark --suppress-run -O0   # or default O0
./build/benchmarkrun
c3c benchmark --suppress-run -O2

# render baseline (standard capped; software GL)
./build/yun --benchmark=200 --benchmark-frames=240
LIBGL_ALWAYS_SOFTWARE=1 ./build/yun --benchmark=698 --benchmark-frames=240

# project open (fresh disposable fixture each run)
cp -a $PERF/fixtures/repo698-template $PERF/fixtures/run698
./build/yun $PERF/fixtures/run698 --benchmark-frames=1

# temporary C3 probes
cd $PERF/c3probe
c3c test --test-noleak --suppress-run -O0   # or -O2
./build/testrun --test-show-output --test-noleak
```

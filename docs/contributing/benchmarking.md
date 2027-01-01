# Benchmarking and CI trends

Yun benchmarks are only comparable when the compiler, optimization level, build,
fixture, and display/GL stack match. Releases are built with `-O2`, so benchmark
runs use `-O2` as well.

- Microbenchmarks: `@benchmark` functions in `src/benchmarks.c3`.
- Render benchmark: `--benchmark[=cards]` and `--benchmark-frames` in the app
  loop, run against a synthetic canvas. Add `--benchmark-uncapped` (or
  `--benchmark-uncapped=cards`) to disable vsync/`SetTargetFPS` and report
  uncapped wall time plus workspace draw recording/submission and flush
  counters.
- Build defaults to `O2` in `project.json`, matching release builds as of 0.7.0;
  benchmark runs still pass `-O2` explicitly.
- Captured 0.6.0 numbers and hot-path findings:
  [performance baseline](performance-baseline.md).

## Quick start

Build the grammar libraries once per clone (they are loaded lazily at runtime),
then run the script:

```sh
scripts/build-tree-sitter.sh linux-x64
scripts/benchmark.sh micro --repeat 3
scripts/benchmark.sh render --cards 200 --frames 240
scripts/benchmark.sh all
```

`scripts/benchmark.sh` builds at `-O2`, runs the benchmark, validates that the
runner actually reported results, and writes logs plus metadata under
`build/benchmark-results/` (override with `--output DIR`). It does not modify the
repository `.yun` data: render mode uses a temporary `HOME`/`XDG` config.

Useful options and environment variables:

| Setting | Meaning |
| --- | --- |
| `--repeat N` | Run the microbenchmark binary `N` times (default 1). |
| `--cards N` | Synthetic cards for the render benchmark (default 200). |
| `--frames N` | Measured frames after 30 warmup frames (default 240). |
| `--benchmark-uncapped[=N]` | Run the synthetic render benchmark without vsync or the 60 fps cap, and print draw record/submit, command/glyph, and workspace flush/legacy counters. |
| `--no-build` | Reuse existing `build/benchmarkrun` and `build/yun`. |
| `C3C=/path/to/c3c` | Use a specific compiler. CI pins 0.8.7. |

The script requires `python3` to filter the benchmark runner's progress output.
Render mode uses the current `DISPLAY`; when none is set it wraps itself in
`xvfb-run -a`. Software GL is forced with `LIBGL_ALWAYS_SOFTWARE=1` unless that
variable is already set.

On a headless Linux box, install the native build dependencies and Xvfb/Mesa
first (the same packages CI uses):

```sh
sudo apt-get install -y libx11-dev libxrandr-dev libxinerama-dev libxi-dev \
  libxcursor-dev libgl1-mesa-dev libgl1-mesa-dri xvfb
```

Equivalent direct commands:

```sh
c3c benchmark -O2 --suppress-run
./build/benchmarkrun

c3c build -O2
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a ./build/yun \
  --benchmark=200 --benchmark-frames=240

# Uncapped CPU draw-path comparison (software GL):
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a ./build/yun \
  --benchmark=200 --benchmark-frames=240 --benchmark-uncapped
```

Add `--benchmark-panel` to the direct render benchmark command to open the
Settings panel over the synthetic canvas. It is used to compare the opt-in
glass material modes (`app.glass = "off"`, `"frosted"`, `"liquid"` in an
isolated config) on the same scene; measure each mode over repeated runs
because software GL and shared runners are noisy. Glass is opt-in and off by
default, so the standard render benchmark baseline is unchanged.

`c3c benchmark -O2` also runs the microbenchmarks directly. Use
`--suppress-run` plus the binary when you want repeat runs without rebuilding.

## Output and CI artifacts

The script keeps both readable and raw logs:

```text
build/benchmark-results/
  micro-O2.log             filtered result lines, one block per run
  micro-O2-raw.log         complete runner output
  micro-O2-runN-raw.log    raw output for run N
  metadata-micro.txt       commit, branch, c3c version, host, flags
  render-O2-200.log        filtered render summary
  render-O2-200-raw.log    complete app output
  metadata-render.txt      commit, branch, c3c version, host, flags
```

The `benchmark` job in `.github/workflows/ci.yml` runs the microbenchmarks with
`--repeat 3` and the software-GL render benchmark with `xvfb-run`, all at `-O2`.
It uploads `build/benchmark-results` as the `benchmark-results` artifact
(retained 14 days). Timings are **not** compared to numeric thresholds on shared
runners; the job fails on build or benchmark runtime errors and on missing
result lines so a broken benchmark cannot silently pass. Use the artifact logs
and `metadata-*.txt` to compare trends for the same runner class, compiler,
flags, and fixture. Local runs before/after a change remain the required
evidence for performance PRs (see the [verification
matrix](../../CONTRIBUTING.md#verification-matrix)).

## Caveats

- **The render benchmark is capped by default.** The default app loop is limited
  by vsync and a 60 fps frame cap, and raylib's `WaitTime` busy-spins the last
  ~5% of each frame (~0.8 ms). Averages/minima near 16.7 ms therefore hide
  sub-frame work differences; compare `max` and over-16.7 ms counts with care,
  and use `--benchmark-uncapped` (which disables both the cap and vsync), the
  microbenchmarks, F3 in-app timings, or the spin-free measurements in the
  [performance baseline](performance-baseline.md#43-spin-free-cpu-work-per-frame-gpu-display)
  when the work is below the cap. Uncapped output reports `draw avg/min/max`
  (including `record` and `submit` split), `commands/frame`, `glyphs/frame`,
  `flushes/frame`, `legacy/frame`, and `submit_errors`; `legacy/frame` measures
  explicit legacy-bridge blocks in the workspace (`skin` surfaces, markdown
  preview, findbar/Vim bar, and other remaining islands).
- **Software GL is not GPU performance.** CI uses Mesa llvmpipe under Xvfb.
  Rasterization dominates CPU and frame time, so CI numbers are useful for
  regressions in the same software stack, not as release GPU numbers.
- **Synthetic cards are not a saved workspace.** `--benchmark=N` builds a grid
  and moves the camera; it does not reproduce a dense saved-camera deck. Use F3
  or a disposable fixture copy for real workspace startup/frame work.
- **Shared runners are noisy.** Do not add numeric pass/fail thresholds. Record
  medians of repeated runs, keep the raw logs, and compare only like-for-like
  environments.
- **Warmup matters.** The render benchmark discards 30 warmup frames before
  sampling. Keep warmup and frame counts consistent between comparisons.

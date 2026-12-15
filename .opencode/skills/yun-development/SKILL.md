---
name: yun-development
description: Use when writing, reviewing, or refactoring C3 code in Yun, or when touching its architecture, modules, build, tests, or issue backlog. Covers C3 naming/style, allocators, optionals, modules, raylib rendering, tree-sitter highlighting, and Yun's project conventions.
---

# Yun development (C3)

## Non-negotiables
- C3, not C/C++. Verify with the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix): `c3c build`, `c3c test`, and `c3fmt --check $(git ls-files '*.c3')`, plus the conditional selftest/sanitizer/visual/benchmark/docs rows that apply. Run with `c3c run`; format with `c3fmt --in-place <file>` (`--check` to verify). A clean `c3c build` with no `no-unused` warnings is the bar.
- `project.json` is the single source of build truth. Add libraries as `.c3l` under `lib/` plus a `dependencies` entry.
- Never hand-edit vendored libraries: `lib/raylib6.c3l` is a packed zip; `lib/tree_sitter*.c3l` are directories whose grammar libraries are built (not committed) with `scripts/build-tree-sitter.sh [--static] [target]`; `lib/lua54.c3l` is the vendored Lua 5.4 runtime built with `scripts/build-lua.sh [target]`.
- The `no-unused` warning is on: leave no unused declarations.
- Tabs for indentation. Do not add comments unless asked.
- The roadmap is the flat GitHub issue backlog; work issue by issue and reference `#N`.
- Follow the branch/PR workflow in [`CONTRIBUTING.md`](../../../CONTRIBUTING.md): branch `<issue>-<slug>` off `development` in an issue-owned worktree, commit `#N ...`, open a PR into `development` with `Closes #N` only for issues it completes. The maintainer reviews and merges every PR; an authorized agent may merge only when the user explicitly asks. After cloning run `git submodule update --init --recursive`.
- Adversarial multi-agent workflow: one issue/branch/worktree per agent, absolute worktree paths, never edit the primary checkout or another agent's worktree; see [parallel agents and worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees).

## C3 conventions (from the bundled manual, 5_7)
- Naming is enforced by the grammar: types `PascalCase`; constants and enum members `SCREAMING_SNAKE_CASE`; functions, macros, variables, and members `snake_case`; modules lowercase (`<=31` chars per sub-path, `<=63` total).
- Style: Allman braces, tabs. Document APIs with `<* ... *>` doc comments and contracts where useful.
- Visibility: use `@private` (module-only) and `@local` (section-only); `import x @public` re-exports internals. Keep internals private by default.
- Zero-initialization is the default; use `@noinit` only when intentional.
- Errors use optionals and faults: `int?`, `!`, `catch`, `if (try ...)`, `faultdef`. Do not discard errors silently.
- Clean up with `defer`, placed immediately after acquiring the resource (files, mmaps).
- Prefer slices over pointers and `foreach` for iteration.
- Allocators: pass an `Allocator`; `mem` for heap, `tmem` for temporaries. Wrap temp usage in `@pool()` and never let temp memory escape the pool or cross threads.
- Stdlib naming: `new` allocates, `temp`/`t` uses the temp allocator, `free`/`destroy`/`close` release (destroy also releases non-memory resources).
- Prefer free functions unless the function acts on a specific type; methods take `self` first.
- Use macros for generics/overloads; keep them simple.
- C interop: `extern fn ... @cname("...")`; use `CInt`/`CChar`/`CLong` at the boundary.
- Concurrency: `std::threads` with channels for producer/consumer work instead of shared mutable state.
- Tests: `@test` functions under `test/**`; `@benchmark` for performance work (#45). Follow [yun-testing](../yun-testing/SKILL.md).

## Yun architecture (current)
- App shell: `src/main.c3` (`module yun;`, ~2.8k lines) owns `main()`, window/config setup, the `defer` teardown chain, the frame loop and phase order, input routing, overlays, the single draw block, benchmarks, and selftest/visual-suite/benchmark CLI flags. App-side helpers live in `src/app/` (same `module yun;`): `visual_suite.c3` (`VISUAL_STATE_NAMES`, manifest/snapshot capture, visual suite setup/capture), `settings.c3` (`apply_settings`, `finish_open`, chrome insets, fonts/DPI, loading draw, diagnostics), `commands.c3` (`run_command`, `close_overlays`, `poll_global`, context-menu helpers, run profiles, console sync, Vim command line), and `navigation.c3` (`enter_edit_mode`, `navigate_to_location`, hover/signature helpers, focus/selection navigation). Remaining `main.c3` extraction and the #444 core-file size target are deferred follow-ups; do not split ad hoc or create unplanned files.
- Project domain: `yun::project` in `src/project/`: `project.c3` (model/lifecycle/constants), `paths.c3` (path/name helpers), `clusters.c3` (folder index/bounds/visibility), `draw.c3` (folders/cards/snap-guide drawing), `layout.c3` (grid/deck/fan layout), `cards.c3` (file/folder card operations), `focus.c3` (selection/navigation/grab/focus), `update.c3` (pointer/update/hit-test/drag/poll), `keyboard.c3` (keyboard/Vim/snap), `open_job.c3` (incremental open scan/build), and `editor_ops.c3` (clipboard/undo/formatting/workspace-edit/editor commands). Planned `selection.c3`/`pointer.c3` slices are deferred under #444 and not present.
- Core domains: `yun::canvas` (`src/canvas.c3`), `yun::card` (`src/card.c3`), `yun::workspace` (`src/workspace.c3`), `yun::recovery` (`src/recovery.c3`), `yun::spatial` (`src/spatial.c3`), `yun::index_cache` (`src/index_cache.c3`), `yun::image` (`src/image.c3`), `yun::markdown` (`src/markdown.c3`), `yun::input` (`src/input.c3`), plus `yun::theme`, `yun::fonts`, `yun::icons`, `yun::keymap`, `yun::version`.
- Code intelligence: `yun::lsp` (`src/lsp/`: `jsonrpc`, `client`, `protocol`, `manager`, `requests`, `poll`, `config`, `features`, `text`), `yun::completion`, `yun::hover`, `yun::problems`, `yun::symbols`, `yun::find`/`yun::findbar`, `yun::search`.
- Editor/text: `yun::editor` (`src/editor/{editor,geometry,buffer,draw}.c3`: settings/editing helpers, metrics/layout/hit geometry, buffer load/save/reload, drawing), `yun::text` (`src/text/{piece_table,history}.c3`).
- Imports/Connections: `yun::imports` (`src/imports/{imports,cache,draw}.c3`: settings/state/extraction/resolution/index/scan/edges, cache I/O, arrow routing/hit-test/draw), `yun::connections`, `yun::connection_details`.
- Console/PTY: `yun::console` (`src/console/`: `manager`, `console`, `panel`, `panel_draw`, `buffer`, `input`, `pty`, `runner`, `terminal`).
- Mods: `yun::mods` (`src/mods/{mods,dispatch,draw}.c3`: sandboxed Lua host/runtime, API bindings/events/dispatch, render/input bindings and overlays). Git: `yun::git` (`src/git/`: `model`, `state`, `status`, `diff`, `diff_view`, `history`, `history_view`, `conflict`, `conflict_view`, `branch`, `patch`, `repo`, `executor`, `decorate`, `panel`, `panel_draw`), `yun::gitignore`.
- UI/commands: `yun::commands` (`src/commands/{commands,definitions,lookup}.c3`), `yun::settings` (`src/settings/{specs,settings,io}.c3`), `yun::skin` (`src/skin/{skin,model,assets,draw,budget}.c3`), `yun::settings_panel` (`src/settings_panel/{settings_panel,draw}.c3`), `yun::ui` (`src/ui/{ui,text,controls,layout}.c3`), plus `yun::context`, `yun::palette`, `yun::menu`, `yun::prompt`, `yun::notify`, `yun::topbar`, `yun::minimap`, `yun::browser`, `yun::image_picker`, `yun::vim`, `yun::vim_command`.
- UI foundation: `src/ui/{ui,text,controls,layout}.c3` provide shared control states/primitives, text layout/caret helpers, scroll lists, panels/headers/popovers, motion/easing, and the surface pipeline (`surface_draw`, `surface_draw_top`, `panel_surface`). `src/theme.c3` exposes semantic control/header/list/chip/tooltip/focus/scrim/shadow tokens. `app.animations = false` drives `ui::reduced_motion()` (steady caret, immediate tooltip/notification/topbar, snapped camera/no inertia, static GIF first frame). Consistent overlay enter/exit animation remains a deferred follow-up under #443.
- Implemented, not planned: LSP, Lua mods, and import arrows all ship; see `docs/lsp.md`, `docs/mods.md`, `docs/imports.md`. Focus mode fills the screen with the selected card (`Ctrl+Shift+Enter`). `--visual-suite=<dir>` clears stale output and writes deterministic screenshots with `manifest.json` and semantic `snapshots/<state>.json`; `scripts/visual-check.sh` validates the manifest/PNGs and compares Linux software-GL captures against `test/visual/golden/linux-x64/` via `scripts/visual-compare.py` (perceptual tolerance; defaults `--channel-tolerance 3`, `--max-diff-ratio 0.001`). Update baselines with `--update-golden` after intentional changes; manual screenshot review remains required (see [yun-visual-review](../yun-visual-review/SKILL.md)). The CI `visual` job runs this under Xvfb/Mesa with c3c 0.8.4.
- Layering: rendering/UI (raylib) -> commands/app -> domain (canvas, project, cards) -> text/io (piece table, filesystem). Dependencies point inward; no cycles.
- Rendering: raylib snake_case API, draw inside `rl::@drawing() { ... }`; world content via `rl::@mode2d(canvas.camera) { ... }`; screen-space UI after `end_mode2d`; clip editors with `begin_scissor_mode`/`end_scissor_mode`. Binding types: `RLVector2 = float[<2>]`, `RLColor = char[<4>]`, `Rect` comes from `std::math`.
- State ownership: `init`/`destroy` naming, explicit allocators, one owner per resource, avoid global mutable state.
- Text: piece table over a mmap'd original plus an append buffer; edits emit `Edit` records and maintain a line index; never copy the whole file per edit. Undo/redo via `yun::text` history.
- Highlighting: `yun::language` is the registry (enum + `LanguageSpec` table: extensions, library name/symbol, highlights path, import/module/symbols queries); `yun::grammar` lazily loads the grammar shared library (`dlopen`/`LoadLibraryA`). `yun::highlight` looks up the language by extension, lazily builds one `TSQuery` per language from the grammar's `queries/highlights.scm` (searched at CWD, then the executable dir), and keeps a per-card `Highlighter` (parser + tree + sorted `Span`s). The buffer is reparsed whole when dirty; captures map to `SyntaxRole`s and then to a dark palette, kept separate so themes can swap colors without reparsing. Unknown extensions render as plain text.
- Persistence: per-project `.yun/` (workspace, config, mods; ignored by the scanner) plus a global config directory for user settings.
- Background work (project scan, search, LSP reader) runs on worker threads and hands results to the main thread via channels; only the main thread renders.

## Workflow
- Branch model: `main` (release) <- `development` (integration) <- `<issue>-<slug>` features. Full process in [`CONTRIBUTING.md`](../../../CONTRIBUTING.md).
- Use the `start-issue` / `finish-issue` opencode commands to branch/worktree, verify, commit, push, and open a PR into `development`.
- Verification: run the applicable rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix); do not invent a shorter checklist. App/draw/UI changes also need `scripts/visual-check.sh` (manifest/semantic/Linux golden compare) and manual screenshot review; frame/perf work needs the benchmark rows (`scripts/benchmark.sh` O2 micro/render for repeatable runs; CI uploads non-gating `benchmark-results`); memory/lifecycle/threading work needs sanitizer; docs changes run `scripts/check-docs.sh` (and `--release <tag>` for release notes).
- Issue/PR closure: keep checklists current; `Closes #N` only for completed issues (`Refs #N` for related open issues); stop at the open PR unless the user explicitly asks to merge. See [issue and PR closure](../../../CONTRIBUTING.md#issue-and-pr-closure). Never push to `main`.
- Before moving or splitting files read [yun-safe-refactor](../yun-safe-refactor/SKILL.md) and the [move-only refactor rules](../../../CONTRIBUTING.md#move-only-refactors); for folder/module layout read [yun-module-organization](../yun-module-organization/SKILL.md); for `src/main.c3`, frame-loop, or overlay work read [yun-app-shell](../yun-app-shell/SKILL.md); for shared UI read [yun-ui-components](../yun-ui-components/SKILL.md).
- Add `@test` coverage for pure logic (piece table, config layering, fuzzy matching, JSON-RPC framing) and follow [yun-testing](../yun-testing/SKILL.md) for fixtures/isolation.
- Never edit generated/vendored files; document any needed binding change in the issue.
- Reference issue numbers in branches/commits (e.g. `#11 piece table insert`).
- Docs/wiki work follows [yun-docs-wiki](../yun-docs-wiki/SKILL.md); releases follow [yun-release](../yun-release/SKILL.md); backlog work follows [yun-issue-triage](../yun-issue-triage/SKILL.md).

## Pitfalls
- `lib/raylib6.c3l` ships prebuilt libs only for linux-x64, macos-aarch64, windows-x64, windows-aarch64, emscripten, wasm-32; there is no linux-aarch64 or macos-x64.
- `lib/tree_sitter*.c3l` grammar shared libraries are built with `scripts/build-tree-sitter.sh [--static] [target]` (other targets need a matching toolchain); they are not committed.
- `lib/lua54.c3l` is a git submodule wired into `project.json` as `lua54`; run `git submodule update --init --recursive` after cloning. Build the runtime with `scripts/build-lua.sh [target]` (the Linux static archive is committed; Windows ships a prebuilt import library/DLL), then load sandboxed mods from the global config directory and `<project>/.yun/mods`.
- `project.json`'s `langrev` is unrelated to the compiler version; `c3c` is external and unpinned in the repo (CI pins 0.8.4).
- `test/**` holds `@test` coverage (e.g. `test/canvas_test.c3`) plus `test/test_support.c3` helpers (unique `TempDir` with explicit cleanup, fail-fast/skip reporting, fixtures, singleton resets); grammar libraries must be built before `c3c test`.
- Large files remain after the split waves (`src/main.c3` ~2.8k lines, `src/settings_panel/settings_panel.c3` ~2.4k, `src/imports/imports.c3` ~2.6k, `src/console/panel.c3`, `src/git/panel.c3`, `src/settings/specs.c3`, etc.); the no-core-file-over-~800-line goal and `main.c3` target are deferred under #444, and consistent overlay enter/exit animation is deferred under #443. Do not split them ad hoc or create planned files (`src/project/selection.c3`/`pointer.c3`, etc.) speculatively; follow `yun-safe-refactor` and keep behavior-preserving moves separate from features.
- `c3fmt` uses defaults (no repo config).
- `scripts/visual-check.sh` clears stale output, writes `manifest.json`/semantic snapshots, and compares Linux software-GL captures against `test/visual/golden/linux-x64/` with perceptual tolerance via `scripts/visual-compare.py`; update baselines with `--update-golden` (after reviewing every changed PNG/snapshot) and still inspect screenshots manually. Cross-GPU/macOS/Windows captures are not golden-compatible; macOS/Windows visual coverage is best effort.
- Benchmarks: `scripts/benchmark.sh micro --repeat 3` / `render --cards 200 --frames 240` build at `-O2`, validate result lines, and write logs/metadata under `build/benchmark-results/`; CI's `benchmark` job runs both and uploads `benchmark-results` (non-gating numeric timings, fails on build/runtime/missing-result errors). See `docs/contributing/benchmarking.md` and `docs/contributing/performance-baseline.md`.

## C3 gotchas (observed in this repo)
- Functions from other modules must be prefixed (`tree_sitter::ts_query_new`), even when imported. Types and enum members may be used unqualified after `import` (e.g. `TSParser`, `TS_QUERY_ERROR_NONE`), though qualifying them is also fine.
- Use `Type::size` for a type's size (`Span::size`, `Path::size`); `$sizeof` does not exist in 0.8.4.
- Cross-module methods are called on a value (`card.highlight.mark_dirty()`), not as `module::method(value)`.
- Inside a `@test` module every function is a test and may not take parameters; put shared helpers in another module or use a `macro`.
- `List.len()` returns `sz`; comparisons/mixes with `usz` need explicit casts. There is no range `foreach (i : 0..n)` — use a `for` loop.
- `if` with an `else` requires braces. Method names cannot collide with field names. `extern fn` pointer parameters cannot be `const`; alias opaque C types with `typedef X = void;`.
- Only `uint`/`ushort`/`ulong` (no `uint32_t`); `String`/`Path` slices are `[start:len]` (length, not end index); `String` is not null-terminated — use `zstr_tcopy()` in `@pool()` before passing to C APIs.

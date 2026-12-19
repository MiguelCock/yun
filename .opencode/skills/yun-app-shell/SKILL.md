---
name: yun-app-shell
description: Use when changing src/main.c3, the frame loop, startup/teardown, input routing, overlays, settings application, run_command, the render pass, or the selftest/visual-suite/benchmark entry points. Covers ownership, frame phase order, App state, and overlay wiring.
---

# Yun app shell

## Ownership
- `main()` owns window creation/config, startup ordering, the frame loop, argument parsing, and LIFO `defer` teardown. Do not move teardown into helpers with a different ordering.
- `src/main.c3` (`module yun;`, ~300 lines) is the thin shell: it owns `main()`, window/config init, the LIFO `defer` teardown chain, the `Shell` state declaration/initialization, the frame-loop skeleton, and the single draw block. App-side helpers are in `src/app/` (same `module yun;`): `app_state.c3` (`UiMode`, `App`, `FONT_PATH`/speed constants, `Shell`, `init_app`), `lifecycle.c3` (`cli_preparse`, `parse_cli_options`, `startup_prepare_project`, `finish_session`), `frame.c3` (`@frame_begin`, `@frame_prepare`, `@frame_sync`, `@frame_settings`, `@frame_open_flow`), `overlays.c3` (`@overlay_dispatch` exclusive overlay `else if` chain), `overlay_actions.c3` (`run_context_action`), `workspace_input.c3` (`@workspace_input`), `workspace_update.c3` (`@workspace_update`), `lsp_drain.c3` (`@lsp_drain`), `draw.c3` (`@draw_frame`), `diagnostics.c3` (`@draw_diagnostics`, `@frame_profile`, `@frame_benchmark`), `visual_suite.c3` (`VISUAL_STATE_NAMES`, manifest/snapshot capture, suite setup/tick), `ui_matrix.c3` (`--ui-matrix` preset/theme/card/folder/zoom combination capture), `settings.c3` (`apply_settings`, `finish_open`, chrome insets, fonts/DPI, loading draw, diagnostics), `commands.c3` (`run_command`, `close_overlays`, `poll_global`, context-menu helpers, run profiles, console sync, Vim command line), `navigation.c3` (`enter_edit_mode`, `navigate_to_location`, hover/signature helpers, focus/selection navigation), and `input_script.c3` (`--input-script` parser/playback, virtual input bridge, deterministic snapshots/assertions). Phase macros capture the `Shell*` pointer at compile time so expansion adds no call overhead and keeps phase-local state in `Shell`; keep their call order in `main()` unchanged. The `src/main.c3` thin-shell target is met; the no-core-file-over-~800-line target is deferred under #444. Do not split ad hoc or create unplanned files.
- Project domain files under `src/project/` are `project.c3`, `paths.c3`, `clusters.c3`, `draw.c3`, `folder_geometry.c3`, `folder_draw.c3`, `card_draw.c3`, `layout.c3`, `cards.c3`, `file_ops.c3`, `selection.c3`, `nav.c3`, `grab.c3`, `camera_target.c3`, `focus_mode.c3`, `update.c3`, `pointer.c3`, `keyboard.c3`, `open_job.c3`, and `editor_ops.c3` (all `module yun::project;`); the #543 project/card split is complete.
- `Shell` (`src/app/app_state.c3`) holds the long-lived owners (project, canvas, config, menus, panels, views, and the lazy `ai::AiService`) plus session and per-frame scalars so `App` can keep stable pointers into `Shell` across the loop and teardown. Do not store per-frame values in `App` or copy `Shell`; pass the stable `Shell*` into the phase macros/functions. `main()` calls `s.ai.init(mem)` and registers `defer s.ai.destroy()`; `init_app` publishes `App.ai`; `apply_settings` (which receives `&s.ai`) syncs AI settings + project root, and `@workspace_update` calls `s.ai.pump(frame_now * 1000)` only when `s.ai.needs_pump()` (zero idle/disabled work).
- Shared mutable state has one owner. Overlays and views are created in `main()`, pointed to by `App`, destroyed by defers, and closed through `close_overlays`.
- `apply_settings` (`src/app/settings.c3`) takes explicit pointers and runs at startup (before `App` exists), every frame, and after a project opens. Keep it safe when project or console data is empty. It applies `app.animations` through `ui::set_animations`, which drives reduced motion across carets, tooltips, canvas, top bar, notifications, and animated GIF skins.
- Work in the issue-owned worktree; never edit the primary checkout or another agent's worktree. See [parallel agents and worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees).

## Preserve frame phase order
Current loop order (do not reorder casually):
1. Frame start: cursor reset, refresh console pointers, chrome insets, mode fallbacks, selftest exit, benchmark camera, `dt`, DPI.
2. Sync/pump: search, symbols, git state, diff sync, console manager, console notifications.
3. Settings/recovery: `apply_settings`, mods load/startup dispatch, diagnostics, recovery journal.
4. Open flow: `open_job.step`, `finish_open`, LSP root, import scan, recovery prompt, visual suite start.
5. Overlays (exclusive `else if` chain): browser -> palette -> settings -> problems -> definition menu -> vim command -> name prompt -> close/recovery/delete/reload/theme/profile/context menus -> search -> symbols -> find bar, then workspace.
6. Workspace input/update: edit grace, mouse/world, diff/conflict/history, console panel/manager, git panel, topbar, import hover, `project.update`, follow/layout, focus transitions, mods selection events, imports pump, `canvas.update`.
7. LSP drain: formatting, completion poll, hover, definition, references, rename, code actions, document/workspace symbols, semantic tokens, signature help; then `notifier.update`, `mods.frame`.
8. Draw: exactly one `rl::@drawing()`; background/focus backdrop, `@mode2d` world, screen UI, tooltip, `visual_suite_tick`.
9. Profiling/benchmark sampling; after the loop end focus and save workspace/recovery/caches.

- Overlays call `poll_global` when they did not consume input; keep that pattern so global shortcuts keep working.
- Draw app and editor content inside the existing drawing block; never open a second begin/end pair.
- Frame/update/render/input/overlay changes are behaviorally sensitive; follow [yun-safe-refactor](../yun-safe-refactor/SKILL.md) if moving code and [yun-performance](../yun-performance/SKILL.md) for frame/perf work.

## `run_command` and new features
- `run_command` (`src/app/commands.c3`) is a dispatcher: `CommandId` -> handler. Keep command definitions/metadata and keymaps in `src/commands/{definitions,commands,lookup}.c3`; put app-side handlers and orchestration in `src/app/` (with `module yun;`) only when scoped by an issue, and call them from the dispatcher. The AI command IDs (#571) are dispatched through `run_ai_command` safe stubs (disabled/unavailable notifications; `AI_STOP` stops the service) and have no default shortcuts. Do not create unplanned `src/app/*.c3` files speculatively.
- Do not grow the switch with feature logic that belongs in a domain module.
- New overlay wiring checklist:
  - Add a stable field to `App` and a local owner in `main()`.
  - Create/init with an allocator; `defer` destroy in the teardown block.
  - Close it in `close_overlays`.
  - Insert it in the exclusive input chain and call `poll_global` when not consumed.
  - Draw it in the drawing block (screen space unless it belongs in the world). Use the shared UI primitives/surface pipeline in `yun::ui` and theme tokens where applicable; respect `ui::reduced_motion()`. Consistent overlay enter/exit animation is a deferred follow-up under #443, so do not claim every overlay animates both ways.
  - Add its command, palette, and context-menu entries.
  - Add or update tests under `test/**` and a visual state.
- New visual states go in `VISUAL_STATE_NAMES` (`src/app/visual_suite.c3`) and the expected list in `scripts/visual-check.sh`; the suite writes `manifest.json` and semantic `snapshots/<state>.json`. Update goldens with `scripts/visual-check.sh --update-golden` after intentional changes, inspect every updated PNG/snapshot, and review screenshots manually per [yun-visual-review](../yun-visual-review/SKILL.md).

## Entry points and suites
- Keep `--selftest` (exits after a few frames), `--visual-suite=<dir>` (clears stale output, writes screenshots + `manifest.json` + semantic snapshots), `--benchmark`, `--benchmark=N`, and `--benchmark-frames=N` working.
- `scripts/visual-check.sh` builds, creates a deterministic fixture project, runs the suite, validates expected PNGs/manifest/snapshots, and compares captures against Linux software-GL goldens under `test/visual/golden/linux-x64/` via `scripts/visual-compare.py` (perceptual defaults `--channel-tolerance 3`, `--max-diff-ratio 0.001`; or updates them with `--update-golden`). Review screenshots manually; on headless Linux use `xvfb-run -a` with `LIBGL_ALWAYS_SOFTWARE=1`. CI's `visual` job runs this under Xvfb/Mesa with c3c 0.8.7; macOS/Windows captures are best effort and not golden-compatible.
- Benchmark suite: `scripts/benchmark.sh micro --repeat 3` and `scripts/benchmark.sh render --cards 200 --frames 240` build at `-O2`, validate result lines, and write logs/metadata under `build/benchmark-results/`. CI's `benchmark` job runs both and uploads `benchmark-results` (14 days); build/runtime/missing-result errors fail the job, numeric timings are non-gating. See `docs/contributing/benchmarking.md` and `docs/contributing/performance-baseline.md`.
- Required checks: run the applicable rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) — build, test, format for C3 changes; selftest and visual (`scripts/visual-check.sh` + manual review) for app/draw/UI changes; sanitizer for ownership/lifetime/threading changes; benchmark for frame/perf changes; docs checks (`scripts/check-docs.sh`, `--release` for tag notes) for docs/links.
- For large-file moves follow [yun-safe-refactor](../yun-safe-refactor/SKILL.md) and the [move-only refactor rules](../../../CONTRIBUTING.md#move-only-refactors); for new files/folders follow [yun-module-organization](../yun-module-organization/SKILL.md); for shared UI work follow [yun-ui-components](../yun-ui-components/SKILL.md).

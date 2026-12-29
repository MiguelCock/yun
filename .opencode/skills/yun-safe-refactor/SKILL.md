---
name: yun-safe-refactor
description: Use when moving or splitting long C3 files in Yun without changing behavior. Covers git mv, whole-function moves, module/import handling, protected regions, verification gates, and reviewable diffs.
---

# Yun safe refactor

## Contract
- Structural PR only: move code, do not change it. No renames, signature changes, formatting sweeps, bug fixes, or features in the same PR. File follow-up issues. See the canonical [move-only refactor rules](../../../CONTRIBUTING.md#move-only-refactors).
- One cohesive move per PR. If a split needs both a rename and a bug fix, ship the move first.
- Work in your issue-owned worktree; see [parallel agents and worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees). Baseline must build, test, and format clean before you start. If a target file (`src/main.c3`, `src/settings_panel/settings_panel.c3`, `src/theme/registry.c3`, etc.) already has uncommitted parallel edits, stop and coordinate.
- Current layout: `src/main.c3` (~300 lines) is the thin shell owning `main()`, defer teardown, the `Shell` declaration/initialization, loop skeleton, and the single `rl::@drawing()` block; `src/app/` contains `app_state.c3`, `lifecycle.c3`, `frame.c3`, `overlays.c3`, `overlay_actions.c3`, `workspace_input.c3`, `workspace_update.c3`, `explorer.c3`, `lsp_drain.c3`, `draw.c3`, `diagnostics.c3`, `visual_suite.c3`, `ui_matrix.c3`, `settings.c3`, `commands.c3`, `commands_vim.c3`, `commands_console.c3`, `commands_input.c3`, `commands_canvas.c3`, `commands_files.c3`, `commands_workspace.c3`, `commands_panels.c3`, `navigation.c3`, `input_script.c3`, `ai_inline.c3`, `ai_inline_actions.c3`, `ai_panel.c3`, `ai_panel_proposals.c3`, `ai_panel_submit.c3`, `ai_panel_visual.c3`, `ai_panel_input.c3`, `ai_panel_chips.c3`, `ai_panel_draw.c3`, and `ai_panel_view.c3` (all `module yun;`). `src/project/` contains `project.c3`, `paths.c3`, `clusters.c3`, `draw.c3`, `folder_geometry.c3`, `folder_draw.c3`, `card_draw.c3`, `layout.c3`, `cards.c3`, `file_ops.c3`, `selection.c3`, `nav.c3`, `grab.c3`, `camera_target.c3`, `focus_mode.c3`, `update.c3`, `pointer.c3`, `keyboard.c3`, `open_job.c3`, and `editor_ops.c3`; `src/card/` contains `model.c3`, `roles.c3`, `title.c3`, `surface.c3`, `frame.c3`, `draw.c3`, and `resize.c3`; `src/imports/` has `imports.c3`, `extract.c3`, `context.c3`, `paths.c3`, `resolve.c3`, `index.c3`, `scan.c3`, `cache.c3`, `draw.c3`; `src/mods/` has `mods.c3`, `dispatch.c3`, `draw.c3`; `src/lsp/` has `manager.c3` plus `requests.c3`, `poll.c3`, `config.c3`, and the existing `jsonrpc.c3`/`client.c3`/`protocol.c3`/`features.c3`/`text.c3` files; `src/commands/`, `src/settings/`, `src/editor/`, `src/skin/` (including `budget.c3`), `src/settings_panel/`, `src/topbar/`, `src/ui/`, `src/search/`, `src/symbols/`, and `src/vim/` are folders. `src/topbar/` contains `model.c3`, `layout.c3`, `status.c3`, `input.c3`, and `draw.c3`; `src/ui/` contains `ui.c3`, `motion.c3`, `surface.c3`, `overlay.c3`, `text.c3`, `controls.c3`, and `layout.c3`; `src/search/` contains `state.c3`, `scan.c3`, `results.c3`, `replace.c3`, `layout.c3`, `input.c3`, and `draw.c3`; `src/symbols/` contains `model.c3`, `cache.c3`, `scan.c3`, `query.c3`, `layout.c3`, `input.c3`, and `draw.c3`; `src/editor/` also has `actions.c3`, `inline.c3`, and `fold.c3`; `src/vim/` contains `state.c3`, `motions.c3`, `operators.c3`, `insert.c3`, `visual.c3`, `ex.c3`, `search.c3`, `text_objects.c3`, `repeat.c3`, `registers.c3`, `handle.c3`; `src/ai/` has `types.c3`, `registry.c3`, `redact.c3`, `queue.c3`, `http.c3`, `http_sse.c3`, `http_request.c3`, `http_stream.c3`, `http_error.c3`, `http_curl_config.c3`, `http_curl.c3`, `http_client.c3`, `config.c3`, `service.c3`, `inline.c3`, `ai_panel_model.c3`, `ai_panel_session.c3`, `ai_panel_prompt.c3`, `ai_panel_events.c3`, `ai_panel_permissions.c3`, `ai_panel_diff.c3`, `ai_panel_proposal_parse.c3`, `ai_panel_sanitize.c3`, `ai_panel_sanitize_stream.c3`, `acp_frame.c3`, `acp_protocol.c3`, `acp_permissions.c3`, `acp_updates.c3`, `acp_client.c3`, `acp_requests.c3`, `acp_process.c3`, `acp_handle.c3`, `acp_runtime.c3`; Git has `panel.c3` plus `panel_layout.c3`, `panel_actions.c3`, `panel_input.c3`, `panel_mouse.c3`, and `panel_draw.c3` slices, and Console has `manager.c3`, `console.c3`, `panel.c3` (state/layout/scroll) plus `panel_selection.c3`, `panel_find.c3`, `panel_input.c3`, `panel_terminal.c3`, `panel_mouse.c3`, and `panel_draw.c3` slices, `buffer.c3` (model/line ring), `buffer_ansi.c3` (ANSI color/SGR), `buffer_stream.c3` (UTF-8/stream append), `input.c3`, `pty.c3`, `runner.c3`, `terminal.c3` (state/model/lifecycle/cursor/UTF-8/copy) plus `terminal_grid.c3` (history/grid/resize/reflow), `terminal_scroll.c3` (scroll/alt-screen/screen edits), `terminal_parser.c3` (escape/CSI/feed), `terminal_sgr.c3` (SGR attributes/colors), and `terminal_osc.c3` (OSC/shell integration) slices, and `shell.c3`. The #543 project/card split, the `src/main.c3` thin-shell split, the `src/git/panel.c3` split, the #573 symbols split, and the #573 `src/imports/` split are complete; remaining #573 core-file splits stay open; remaining splits and core file size targets (the no-core-file-over-~800-lines target) are deferred under #444, the remaining console splits stay open under #544, and consistent overlay enter/exit animation is deferred under #443; create a target only when the issue explicitly scopes that split.

## Before moving
- Write down the unit: whole functions or a self-contained block. Record its public surface, callers, module, and the imports it uses.
- Confirm the target module and that the target path is either existing or explicitly authorized by the issue. Safe refactors keep the same declaration (`module yun::project;`, `module yun;`) so symbol names and call sites do not change.
- Choose the target file by responsibility (for example project layout or project file I/O), never "part 2".
- If another agent owns that file/area, coordinate before touching it; never move files another agent is actively editing.

## Mechanics
- Whole-file move: `git mv old.c3 new-folder/old.c3`. Directory split: create the target and move whole functions verbatim; use `git mv` where practical.
- Copy the header (`module ...;`) and every import the moved code needs. Remove imports the source no longer uses and add them to the target. C3 imports are file-local.
- Remove the originals from the source file. Duplicate definitions break the build; do not leave stubs, wrappers, or commented-out code.
- Keep function bodies, ordering, and call sites identical. Do not run `c3fmt` on untouched regions or reformat during the move.
- Same module means `@private` helpers keep working across files. Avoid introducing a new module during a safe move because it changes visibility.
- Moving a root module into a folder keeps the same module declaration and call sites; update the path and baseline entry.
- Sibling files never import each other; both repeat the module declaration.
- After the move, run `python3 scripts/check-file-sizes.py`; the baseline entry for a split file must be lowered or removed, never increased.
- Do not add planned files speculatively or claim they exist in docs/skills; update references to reflect actual paths only.

## Do not move yet
These areas encode behavior and ordering; move them only in a dedicated, reviewed change after state ownership is explicit:
- `main()` and its `defer` teardown chain (the LIFO order is deliberate).
- The single `rl::@drawing()` block and the frame phase order.
- Input polling order (`get_mouse_position`, wheel, char input, key presses) and the `Project.update` (`src/project/update.c3`) / `Project.handle_keyboard` (`src/project/keyboard.c3`) event order.
- The `Project` struct and its lifecycle (`init`, `destroy`, `open`, `reset`) in `src/project/project.c3`.
- `App` fields that are stable pointers to long-lived owners; never turn them into per-frame copies.
- The `run_command` dispatch (`src/app/commands.c3` plus the `commands_*.c3` handler slices) and the overlay `else if` chain in `src/app/overlays.c3` (`@overlay_dispatch`) until each command/overlay has an extraction plan. Consistent overlay enter/exit animation is a deferred follow-up under #443; do not mix it into a move-only split.

## Verification gates
Use the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) so commands and conditions stay consistent with the rest of the repo. For a structural move, run the rows that apply in this order:
1. Build, test, format, and file sizes (required for all C3 changes; `no-unused` is on; run `python3 scripts/check-file-sizes.py` and update the baseline only for the intended move).
2. Selftest (app shell, startup/teardown, frame loop, input, overlay, or draw paths).
3. Visual (`scripts/visual-check.sh` with manifest/semantic/Linux golden comparison plus manual screenshot review) for app, draw, or UI changes; update goldens with `--update-golden` only for intentional changes and review them.
4. Sanitizer when ownership, cleanup, lifetimes, or threading move.
5. Benchmark (`scripts/benchmark.sh` O2 micro/render; CI uploads non-gating `benchmark-results`) for frame/update hot paths.
6. Docs checks (`scripts/check-docs.sh`, plus `--release <tag>` for release notes) when docs/links change, and `git diff --check` before committing.

Remaining core file size targets (#444), other #573 core-file splits, and consistent overlay enter/exit animation (#443) are deferred follow-ups; do not claim a move PR completes them or quietly expand scope to include them.

If a gate cannot run, say so explicitly instead of implying it passed.

## Reviewable diff
- Exercise the moved unit through the UI or tests before and after when possible.
- `git diff --color-moved=zebra --stat` and `git diff --color-moved` should show moves, not rewrites.
- `git diff --numstat` should be deletion/addition balanced; large asymmetric deltas mean content changed.
- Keep the PR to the move plus import and file-size-baseline adjustments; commit as `#N <area> split: <file>`.
- Independent verification is required for structural moves: a verifier reviews the diff read-only and checks the move-only contract rather than rubber-stamping it; see [adversarial review](../../../CONTRIBUTING.md#parallel-agents-and-worktrees).
- Link [yun-module-organization](../yun-module-organization/SKILL.md) for folder/module decisions and [yun-app-shell](../yun-app-shell/SKILL.md) for `main.c3` constraints.

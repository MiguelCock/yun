---
name: yun-module-organization
description: Use when adding, moving, splitting, or naming C3 files in Yun, choosing folder/module boundaries, fixing imports, or adding tests. Covers one-module-per-domain folders, per-file imports, private/test access, file sizing, and when a new submodule is justified.
---

# Yun module organization

## Ground truth first
- `project.json` sources `src/**` and `test/**`; a new folder under either tree needs no manifest change.
- Check actual module names with `grep -rn '^module ' src test` before inventing a folder.
- Existing domain folders set the pattern: `src/console/*.c3` -> `module yun::console;`, `src/git/*.c3` -> `yun::git`, `src/lsp/*.c3` -> `yun::lsp`, `src/text/*.c3` -> `yun::text`, `src/project/*.c3` -> `yun::project`, `src/card/*.c3` -> `yun::card`, `src/imports/*.c3` -> `yun::imports`, `src/mods/*.c3` -> `yun::mods`, `src/commands/*.c3` -> `yun::commands`, `src/settings/*.c3` -> `yun::settings`, `src/settings_panel/*.c3` -> `yun::settings_panel`, `src/editor/*.c3` -> `yun::editor`, `src/skin/*.c3` -> `yun::skin`, `src/topbar/*.c3` -> `yun::topbar`, `src/ui/*.c3` -> `yun::ui`, `src/search/*.c3` -> `yun::search`, `src/symbols/*.c3` -> `yun::symbols`, and `src/vim/*.c3` -> `yun::vim`. `src/main.c3` and `src/app/*.c3` are `module yun;`.
- Current split folders: `src/project/` has `project.c3`, `paths.c3`, `clusters.c3`, `draw.c3`, `folder_geometry.c3`, `folder_draw.c3`, `card_draw.c3`, `layout.c3`, `cards.c3`, `file_ops.c3`, `selection.c3`, `nav.c3`, `grab.c3`, `camera_target.c3`, `focus_mode.c3`, `update.c3`, `pointer.c3`, `keyboard.c3`, `open_job.c3`, and `editor_ops.c3`; `src/card/` has `model.c3`, `roles.c3`, `title.c3`, `surface.c3`, `frame.c3`, `draw.c3`, and `resize.c3`; `src/app/` has `app_state.c3`, `lifecycle.c3`, `frame.c3`, `overlays.c3`, `overlay_actions.c3`, `workspace_input.c3`, `workspace_update.c3`, `explorer.c3`, `lsp_drain.c3`, `draw.c3`, `diagnostics.c3`, `visual_suite.c3`, `ui_matrix.c3`, `settings.c3`, `commands.c3`, `navigation.c3`, `input_script.c3`, `ai_inline.c3`, `ai_inline_actions.c3`, and `ai_panel.c3`/`ai_panel_proposals.c3`/`ai_panel_submit.c3`/`ai_panel_visual.c3`/`ai_panel_input.c3`/`ai_panel_chips.c3`/`ai_panel_draw.c3`/`ai_panel_view.c3` (#548); `src/imports/` has `imports.c3`, `extract.c3`, `context.c3`, `paths.c3`, `resolve.c3`, `index.c3`, `scan.c3`, `cache.c3`, `draw.c3`; `src/mods/` has `mods.c3`, `dispatch.c3`, `draw.c3`; `src/lsp/` has `manager.c3` plus `requests.c3`, `poll.c3`, `config.c3`, and the existing `jsonrpc.c3`/`client.c3`/`protocol.c3`/`features.c3`/`text.c3` files; `src/commands/` has `commands.c3`, `definitions.c3`, `lookup.c3`; `src/settings/` has `specs.c3`, `settings.c3`, `io.c3`; `src/editor/` has `editor.c3`, `geometry.c3`, `buffer.c3`, `draw.c3`, `actions.c3`, `inline.c3`, `fold.c3`; `src/skin/` has `skin.c3`, `model.c3`, `assets.c3`, `draw.c3`, `budget.c3`; `src/settings_panel/` has `settings_panel.c3`, `draw.c3`; `src/topbar/` has `model.c3`, `layout.c3`, `status.c3`, `input.c3`, `draw.c3`; `src/ui/` has `ui.c3`, `motion.c3`, `surface.c3`, `overlay.c3`, `text.c3`, `controls.c3`, `layout.c3`; `src/search/` has `state.c3`, `scan.c3`, `results.c3`, `replace.c3`, `layout.c3`, `input.c3`, `draw.c3`; `src/symbols/` has `model.c3`, `cache.c3`, `scan.c3`, `query.c3`, `layout.c3`, `input.c3`, `draw.c3`; `src/vim/` has `state.c3`, `motions.c3`, `operators.c3`, `insert.c3`, `visual.c3`, `ex.c3`, `search.c3`, `text_objects.c3`, `repeat.c3`, `registers.c3`, `handle.c3`; `src/ai/` has `types.c3`, `registry.c3`, `redact.c3`, `queue.c3`, `http.c3`, `http_sse.c3`, `http_request.c3`, `http_stream.c3`, `http_error.c3`, `http_curl_config.c3`, `http_curl.c3`, `http_client.c3`, `config.c3`, `service.c3`, `inline.c3`, `acp_frame.c3`, `acp_protocol.c3`, `acp_permissions.c3`, `acp_updates.c3`, `acp_client.c3`, `acp_requests.c3`, `acp_process.c3`, `acp_handle.c3`, `acp_runtime.c3`, `ai_panel_model.c3`, `ai_panel_session.c3`, `ai_panel_prompt.c3`, `ai_panel_events.c3`, `ai_panel_permissions.c3`, `ai_panel_diff.c3`, `ai_panel_proposal_parse.c3`, `ai_panel_sanitize.c3`, `ai_panel_sanitize_stream.c3`; `src/git/` has `diff_view.c3` (diff model/rows/highlight tables) plus `diff_view_update.c3` (sync/layout/patch/input) and `diff_view_draw.c3` (drawing) slices, and `panel.c3` (state/lifecycle/rows/message/pending) plus `panel_layout.c3`, `panel_actions.c3`, `panel_input.c3`, `panel_mouse.c3`, and `panel_draw.c3` slices, and `src/console/` has `manager.c3`, `console.c3`, `panel.c3` (state/layout/scroll) plus `panel_selection.c3`, `panel_find.c3`, `panel_input.c3`, `panel_terminal.c3`, `panel_mouse.c3`, and `panel_draw.c3` slices, `buffer.c3` (model/line ring), `buffer_ansi.c3` (ANSI color/SGR), `buffer_stream.c3` (UTF-8/stream append), `input.c3`, `pty.c3`, `runner.c3`, `terminal.c3` (state/model/lifecycle/cursor/UTF-8/copy) plus `terminal_grid.c3` (history/grid/resize/reflow), `terminal_scroll.c3` (scroll/alt-screen/screen edits), `terminal_parser.c3` (escape/CSI/feed), `terminal_sgr.c3` (SGR attributes/colors), and `terminal_osc.c3` (OSC/shell integration) slices, and `shell.c3`. The #543 project/card split, the `src/main.c3` thin-shell split, the `src/git/panel.c3` split, the `src/git/diff_view.c3` split, the #573 symbols split, and the #573 `src/imports/` split are complete; remaining #573 core-file splits stay open; remaining planned core file size targets are deferred follow-ups under #444, the remaining console splits stay open under #544, and consistent overlay enter/exit animation is deferred under #443 — do not claim or create them unless the issue explicitly scopes that split.
- Before editing, confirm worktree/branch ownership and do not touch paths owned by another agent/issue; see [parallel agents and worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees).

## Folder and module rules
- One module per domain folder. Every `.c3` file in a folder repeats the same module declaration; the folder is the namespace.
- File names describe responsibility (`layout.c3`, `open_job.c3`, `keyboard.c3`), not sequence or layer.
- One new file should hold one cohesive responsibility. Split at natural seams (model vs layout vs I/O vs draw vs keyboard), not at arbitrary line counts.
- Sibling files in the same module do not import each other. The shared module declaration is the visibility boundary.
- Moving a root module into a folder keeps the same `module ...;` declaration, so call sites and imports stay unchanged; only the file path moves.
- No module self-imports: never `import yun::project` inside `src/project/**`, or `import yun;` inside `src/app/**`.
- Imports are per-file in C3. Each file imports the modules its own code calls; copy imports with moved code and drop imports the file no longer uses.
- Keep layering: UI/rendering -> app/commands -> domain -> text/IO. Dependencies point inward; no cycles.

## Same-module splits and visibility
- Splitting inside the existing module preserves `@private` helpers and test access.
- Tests stay under `test/**` and declare the production module, e.g. `module yun::project @test;`; they can reach `@private` members of the same module.
- A new module ends that access: `@private` helpers are no longer reachable from the old module or its tests. Expose the deliberate API with `@public`, or keep the split in the same module.
- Do not widen visibility just to dodge a layout decision.

## Size budget and enforcement
- Target roughly 200-500 lines per new file; the hard ceiling for `src/**/*.c3` and `test/**/*.c3` is 800 lines.
- Run `python3 scripts/check-file-sizes.py` after any C3 change. CI and the pre-push hook enforce it.
- Existing oversized files live in `scripts/file-size-baseline.json` with their current maximum and a reason. Baseline entries must shrink or disappear with splits and match the current line count; growth and stale budgets both fail.
- A new file over 800 lines fails unless it is a deliberate declarative data table or another documented exception with a reason in the baseline.
- When touching an oversized file, prefer extracting one cohesive same-module slice into a sibling file or moving the module into its own folder. Do not add new behavior in the same move.
- `python3 scripts/check-file-sizes.py --update` rewrites the baseline from the current tree; review the diff and keep/change reasons deliberately. Do not use it to raise budgets for normal code growth.

## When a new submodule is justified
Create a new module only when all of these hold:
1. It owns state, a lifecycle, or a resource distinct from the current module.
2. It presents a small, intentional public API.
3. Keeping it in the current module would drag unrelated imports across the boundary.
4. It matches an existing domain pattern (console, git, lsp, text).

Do not create a module merely to shorten a file, hide a helper, or avoid learning the current module. Prefer a same-module file split first.

## Tests and style
- One test file per area under `test/**`; helper modules must omit `@test` because every function in a `@test` module is a parameterless test.
- Tabs, Allman braces, no comments unless asked; C3 enforces naming; leave no unused declarations.
- Follow [yun-safe-refactor](../yun-safe-refactor/SKILL.md) and the [move-only refactor rules](../../../CONTRIBUTING.md#move-only-refactors) before moving existing code; follow [yun-testing](../yun-testing/SKILL.md) for test isolation/fixtures.
- Required checks: run the applicable rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) (build, test, format, and file-size checks for C3 changes, plus selftest/visual/sanitizer/benchmark/docs checks when those paths apply; visual uses Linux software-GL goldens + manual review, benchmarks use `scripts/benchmark.sh` O2 workflows, docs use `scripts/check-docs.sh`), and run `git diff --check` before committing. Do not substitute a shorter ad hoc checklist.
- Read [yun-development](../yun-development/SKILL.md) for C3 language details and [yun-app-shell](../yun-app-shell/SKILL.md) for `src/main.c3` constraints. Docs process lives in [yun-docs-wiki](../yun-docs-wiki/SKILL.md).

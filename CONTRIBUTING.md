# Contributing to Yun

## Planning to issues

Work moves from discussion to tracked work in one repeatable loop:

1. **Validate the problem** against an up-to-date `development` (and the latest release when relevant): inspect the code/docs/tests, confirm current behavior, and search open and closed issues/PRs for duplicates.
2. **Plan before filing**: agree on the user problem, proposed behavior/constraints, testable acceptance criteria, explicit out-of-scope items, dependencies/blockers, file/path ownership, and the applicable [verification matrix](#verification-matrix) rows. Use Plan/discussion mode for open questions; do not create code changes in this step.
3. **Register the issue**: use the Story/Task/Bug template fields, apply existing `area:*`, `kind:*`, `size:*`, and `needs:*` labels, assign a milestone (`Future` for unprioritized work unless a release milestone is agreed), and record duplicate/superseded links. Split large work into independently testable tasks with non-overlapping ownership.
4. **Confirm and create**: show issue drafts to the maintainer before creating or bulk-editing issues. The `plan-issues` opencode command automates draft → dedupe → approve → create and can add new items to the YunIDE project board as `Todo`.
5. **Execute**: start from the issue with `start-issue`, keep its acceptance checklist current as PRs land, open scoped PRs into `development`, and create follow-up issues for out-of-scope gaps instead of hiding them in the current PR.
6. **Close with evidence**: close an issue only when its acceptance criteria and verification are satisfied, or when it is invalid/duplicate/superseded. Reference the implementing PR/commit/release in the closing comment. When the merging PR closes the issue, delete/confirm deletion of the merged branch and remove its dedicated worktree so closed work does not leave stale branches. Close epics only after their children and verification complete.

Use [`.opencode/command/plan-issues.md`](.opencode/command/plan-issues.md) for planning→issue creation and [`yun-issue-triage`](.opencode/skills/yun-issue-triage/SKILL.md) for labels, closures, and backlog hygiene.

## Branching model
- `main` is release-ready; only integrated, verified work lands here.
- `development` is the integration branch. All feature work targets it.
- Feature branches are named `<issue>-<slug>` (e.g. `1-canvas-foundation`) and branch off an up-to-date `development`.

Flow:

```
main  <-  (release PR)  <-  development  <-  (squash PR)  <-  <issue>-<slug>
```

## Commit convention
Prefix every commit with the issue number:

```
#1 canvas foundation: camera + adaptive grid
```

## Pull requests
1. Branch off `development` (see the `start-issue` opencode command). Use a dedicated worktree for the issue; see [Parallel agents and worktrees](#parallel-agents-and-worktrees).
2. Implement against the issue's acceptance criteria; keep its task checklist updated.
3. Verify locally using the applicable rows in the [verification matrix](#verification-matrix).
4. Push and open a PR into `development` using the template; link `Closes #N` only for issues the PR completes (see [Issue and PR closure](#issue-and-pr-closure)).
5. Wait for CI to be green. The maintainer reviews and merges with **Squash and merge**; the merged branch is deleted (auto-delete on merge is enabled, and merges may use `--delete-branch`). An authorized agent may also merge when the user explicitly asks.

Merging a PR auto-closes any issue referenced with a closing keyword in the PR body (`Closes #N`, `Fixes #N`, `Resolves #N`) via `.github/workflows/close-linked-issues.yml`, since feature PRs merge into `development` rather than the default branch.

The `start-issue` and `finish-issue` opencode commands automate steps 1 and 3-4.

## Verification matrix

This section is the single canonical source for local and PR verification. `AGENTS.md`, the repo skills, `.opencode/command/finish-issue.md`, and `.github/pull_request_template.md` point here instead of restating the matrix. Run the rows that apply to your change before pushing; CI is the backstop, not a substitute for local checks.

### Setup (once per clone)

- C3 compiler `c3c` 0.8.7 or newer; `c3fmt` ships alongside it. CI pins 0.8.7.
- Enable the repository pre-push hook (`c3fmt` and file-size checks): `git config core.hooksPath .githooks`.
- Clone with submodules, or initialize them in an existing clone:

```sh
git clone --recurse-submodules https://github.com/MiguelCock/yun.git
git submodule update --init --recursive
```

Submodules include `lib/lua54.c3l` and the tree-sitter `upstream/` sources under `lib/tree_sitter*.c3l/`.

- On Linux install the native dependencies from `.github/workflows/ci.yml`: `libx11-dev libxrandr-dev libxinerama-dev libxi-dev libxcursor-dev libgl1-mesa-dev`. The CI `visual` and `benchmark` jobs also install `libgl1-mesa-dri` and `xvfb` for headless software-GL runs.
- Build grammar shared libraries once after cloning (they are not committed and are loaded lazily at runtime, so `c3c test` needs them): `scripts/build-tree-sitter.sh linux-x64`. See [`docs/tree-sitter.md`](docs/tree-sitter.md).
- The Lua runtime is built with `scripts/build-lua.sh [target]`; the Linux static archive is committed, while CI and release builds rebuild it. See [`docs/mods.md`](docs/mods.md).

### Matrix

| Check | Command | Required when | CI / caveats |
| --- | --- | --- | --- |
| **Build** | `c3c build` | Every code, build, dependency, or build-script change. Must be clean with no `no-unused` warnings. | CI `build-test` job. |
| **Test** | `c3c test` | Every C3 change and any build-script change that can affect tests. Build the grammar libraries first. | CI `build-test` job. |
| **Format** | `c3fmt --check $(git ls-files '*.c3')` | Every PR touching C3 files. Fix with `c3fmt --in-place <files>`. | CI `build-test` job. |
| **File sizes** | `python3 scripts/check-file-sizes.py` | Every C3 change. New files over 500 lines fail; budgeted files may not grow, and any shrink requires lowering/removing `scripts/file-size-baseline.json` entries. Use `--update` only after intentional structural changes and review the baseline diff. | CI `build-test`/release `verify` jobs and the pre-push hook. |
| **Selftest** | `c3c run -- --selftest` or `./build/yun --selftest`. On headless Linux prefix `xvfb-run -a` and set `LIBGL_ALWAYS_SOFTWARE=1`. | App shell, startup/teardown, frame loop, input routing, overlays, draw/UI changes, and move-only refactors touching those paths. Exits after a few frames. | CI `sanitize` job runs the sanitized smoke; run locally for app changes. |
| **Sanitizer** | Tests: `ASAN_OPTIONS=detect_leaks=1 LSAN_OPTIONS=suppressions=scripts/asan-suppressions.txt c3c test --sanitize=address`. Build: `c3c build --sanitize=address`. Smoke: `ASAN_OPTIONS=detect_leaks=0 LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a ./build/yun --selftest`. | Memory ownership, allocator, cleanup/teardown, threading, PTY, mods, or LSP lifecycle changes. Recommended for app-shell refactors. | CI `sanitize` job. `scripts/asan-suppressions.txt` covers third-party allocators only; do not add Yun leaks. |
| **Visual** | `scripts/visual-check.sh [out-dir]`; on headless Linux prefix `xvfb-run -a` and set `LIBGL_ALWAYS_SOFTWARE=1`. Inspect the captured screenshots manually. Update Linux baselines after intentional visual changes with `scripts/visual-check.sh --update-golden` and review every updated PNG/snapshot. | App, draw, UI, shared component, theme/skin, settings, or overlay changes, new visual states, and visual-affecting refactors. | CI `visual` job (Xvfb/Mesa software GL, pinned c3c 0.8.7) runs the same check. The script builds the app, runs the deterministic fixture suite (clears stale output, writes `manifest.json` and semantic `snapshots/` for 92 states), replays `test/input/topbar.input` and `test/input/semantics.input` in isolated environments with sidecar checks plus a `--selftest --semantic-dump=<path>` CLI dump smoke, checks PNGs, and compares against `test/visual/golden/linux-x64/` via `scripts/visual-compare.py` with perceptual tolerance (defaults `--channel-tolerance 3`, `--max-diff-ratio 0.001`; missing/unexpected/dimension/manifest/semantic/pixel-ratio failures). Manual review is required; Linux-first software GL, macOS/Windows best effort. See `.opencode/skills/yun-visual-review/SKILL.md`. |
| **Input script** | With an isolated `HOME`/`XDG_CONFIG_HOME`, `LIBGL_ALWAYS_SOFTWARE=1 ./build/yun <fixture> --input-script=test/input/basic.input --input-script-out=<dir>` (prefix `xvfb-run -a` on headless Linux). | App shell/input routing, keymap, overlay/state transitions, or input-script harness changes. | Unit coverage in `test/input_test.c3` and `test/input_script_test*.c3`; playback exits nonzero on setup/parse/assertion failure and writes `manifest.json` + semantic snapshots. |
| **Benchmark** | Micro: `scripts/benchmark.sh micro --repeat 3` (or `c3c benchmark`). Render: `scripts/benchmark.sh render --cards 200 --frames 240` (O2; headless wraps `xvfb-run -a` and software GL), or directly `c3c build -O2 && LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a ./build/yun --benchmark=200 --benchmark-frames=240`. Locally `c3c run -- --benchmark`, `--benchmark=N`, and `--benchmark-frames=N` are also available. | Frame loop, update/render/draw, canvas, editor, highlighting, imports, search, allocator hot paths, or performance issues. Compare before/after on the same machine, build, fixture, and frame counts. | CI `benchmark` job runs O2 micro (`--repeat 3`) and headless software-GL render (200 cards, 240 frames) via `scripts/benchmark.sh`, and uploads `benchmark-results` (14 days). It fails on build/runtime errors or missing result lines; numeric timings are **not** gating thresholds. See [benchmarking and CI trends](docs/contributing/benchmarking.md) and the [performance baseline](docs/contributing/performance-baseline.md). |
| **Docs checks** | `scripts/check-docs.sh` (add `--release <tag>` when validating tag notes/index), and manually verify changed links, paths, anchors, navigation, release index entries, and stale claims. Run `git diff --check` before committing. | Any change to `docs/**`, `README.md`, `CONTRIBUTING.md`, `AGENTS.md`, `.opencode/**`, `.github/pull_request_template.md`, issue templates, release notes, or wiki source. | CI `docs` job and release `verify` job run `scripts/check-docs.sh`. It checks local Markdown links/anchors, docs index entries, release index entries, and tag release notes when `--release` is passed. |
| **Grammar/ABI** | `scripts/check-tree-sitter-grammars.sh` and `scripts/check-tree-sitter-abi.sh` | Adding or changing vendored tree-sitter grammars, language registry entries, or runtime bindings. | CI `build-test` runs both. |

### Reporting verification

- The PR template's Verification section lists the applicable rows; check off only commands actually run on the final tree. If a check could not run (no display, platform not available), leave it unchecked and explain why in Notes.
- Include docs checks in docs/process PRs, before/after numbers and commands/logs for benchmark changes, and the list of manually reviewed visual states (plus golden updates, if any) for UI changes.
- CI pins `c3c` 0.8.7; local compiler differences are not a reason to skip a failing gate.

## Parallel agents and worktrees

Yun development uses an adversarial multi-agent workflow: an author agent implements in a dedicated worktree, and an independent verifier tries to falsify the result before the maintainer reviews the PR.

### Worktree and branch ownership

- One issue/task gets one branch `<issue>-<slug>` in one dedicated git worktree off up-to-date `development`. Use absolute worktree paths; never edit the primary checkout or another agent's worktree.
- One writer per worktree. Only the owning agent stages, commits, and pushes that branch. Verifiers and other agents read it read-only (`git show`, `git diff`, file reads) or create their own worktree.
- Declare file/path ownership before starting. Do not edit paths owned by another issue or agent; coordinate interface changes in the issue instead. Release/CI work owns `.github/workflows/**`, `.github/ISSUE_TEMPLATE/**`, and `scripts/check-docs*`; unrelated docs/skills work points to those interfaces without editing them unless the issue explicitly scopes a change there.
- Stage explicit paths and review `git diff --cached`; never commit build output, generated fixture directories, or unrelated worktree setup changes. Run `git diff --check` before committing.
- Keep branches scoped to one issue. Do not force-push or rebase a shared branch someone else is reviewing unless the owner coordinates it.

### Adversarial review

- Author: implement against the issue's acceptance criteria, keep its checklist updated, run the applicable [verification matrix](#verification-matrix) rows, and inspect the diff for scope creep and stale claims.
- Verifier (a separate agent or a fresh review pass): assume the work is wrong until proven otherwise. Compare every acceptance item, inspect files and line numbers, verify that claimed files exist and planned paths are clearly marked as planned, check links/commands/documentation claims, audit required verification evidence, and look for unrelated edits. Do not accept "looks good" without evidence.
- Findings go back to the author with concrete `file:line` references and failing command output; the author fixes them in the owning worktree and the verifier rechecks. If author and verifier disagree, escalate to the maintainer or issue rather than merging on a split decision.
- Self-review never replaces independent verification for structural refactors, release changes, or UI/workflow work. Stop at the open PR unless the user explicitly authorizes a merge.

## Move-only refactors

Structural PRs move code without changing behavior. See [`.opencode/skills/yun-safe-refactor/SKILL.md`](.opencode/skills/yun-safe-refactor/SKILL.md) for the full procedure.

- One cohesive move per PR; no renames, signature changes, formatting sweeps, bug fixes, or features in the same PR. File follow-up issues.
- Start from a clean baseline (`c3c build`, `c3c test`, format) and coordinate if the source file has uncommitted edits in another worktree. Work in your own worktree; do not move files someone else is editing.
- Move whole functions/blocks verbatim with `git mv` where practical. Copy the file's `module` declaration and per-file imports; remove imports the source no longer uses; delete originals with no stubs, wrappers, or commented-out code. Keep the same module so `@private` helpers and tests remain reachable; sibling files never import each other. Moving a root module file into a folder keeps its module declaration and call sites unchanged; update `scripts/file-size-baseline.json` so split entries shrink or disappear, never grow.
- Current split layout: `src/connection_details/` has `model.c3`, `parse.c3`, `statement.c3`, `qualifiers.c3`, `extract.c3`, and `build.c3`; `src/ai/{acp_client,acp_client_lifecycle,acp_config_options,acp_frame,acp_handle,acp_handle_response,acp_jsonrpc,acp_permission_client,acp_permission_parse,acp_permissions,acp_process,acp_protocol,acp_requests,acp_runtime,acp_updates,ai_panel_agent,ai_panel_diff,ai_panel_diff_model,ai_panel_diff_patch,ai_panel_events,ai_panel_lifecycle,ai_panel_model,ai_panel_persist_build,ai_panel_persist_io,ai_panel_persist_model,ai_panel_persist_restore,ai_panel_permissions,ai_panel_prompt,ai_panel_prompt_insert,ai_panel_proposal_json,ai_panel_proposal_parse,ai_panel_proposal_patch,ai_panel_runtime,ai_panel_sanitize,ai_panel_sanitize_ansi,ai_panel_sanitize_core,ai_panel_sanitize_stream,ai_panel_session,ai_panel_session_tools,ai_panel_session_usage,ai_panel_transcript,config,events,http,http_client_events,http_client_model,http_client_request,http_curl,http_curl_config,http_curl_process,http_curl_state,http_error,http_request,http_request_body,http_request_prompt,http_sse,http_stream_parse,http_stream_state,inline,inline_completion,inline_context,queue,redact,registry,service,service_acp,types}.c3`; `src/app/{ai_inline,ai_inline_actions,ai_inline_request,ai_inline_update,ai_panel,ai_panel_chooser,ai_panel_chooser_actions,ai_panel_chooser_options,ai_panel_chips,ai_panel_context_menu,ai_panel_diff_input,ai_panel_draw,ai_panel_draw_geometry,ai_panel_draw_layout,ai_panel_draw_popups,ai_panel_input,ai_panel_prompt_input,ai_panel_persist,ai_panel_proposals,ai_panel_resume,ai_panel_slash,ai_panel_submit,ai_panel_rich_blocks,ai_panel_rich_flow,ai_panel_rich_markdown,ai_panel_rich_model,ai_panel_rich_transcript,ai_panel_view_approval,ai_panel_view_body,ai_panel_view_popups,ai_panel_view_prompt,ai_panel_visual,app_state,commands,commands_canvas,commands_console,commands_files,commands_input,commands_panels,commands_vim,commands_workspace,diagnostics,draw,explorer,explorer_draw,explorer_input,frame,input_script,input_script_assert,input_script_assert_ai,input_script_assert_helpers,input_script_assert_interaction,input_script_assert_state,input_script_fields,input_script_model,input_script_parse_assert,input_script_parse_commands,input_script_runtime,input_script_session,lifecycle,lsp_drain,navigation,overlay_actions,overlays,overlays_search,semantics,semantics_ai,semantics_ai_popups,semantics_docks,semantics_docks_console,semantics_inspector,semantics_overlays,semantics_panels,semantics_settings,settings,settings_diagnostics,settings_fonts,settings_open,ui_matrix,visual_suite,visual_suite_manifest,visual_suite_setup,visual_suite_setup_ai,visual_suite_setup_features,visual_suite_setup_styles,visual_suite_snapshot,visual_suite_state,visual_suite_components,workspace_input,workspace_update}.c3`; `src/canvas/{camera,camera_fit,draw,grid,model}.c3`; `src/card/{draw,frame,model,resize,roles,surface,title}.c3`; `src/commands/{commands,definitions,definitions_canvas,definitions_console,definitions_editor,definitions_general,definitions_navigation,definitions_panels,lookup}.c3`; `src/config/{apply,load,model,run,save}.c3`; `src/connections/{draw,identity,input,model,refresh,snippet,state}.c3`; `src/console/{buffer,buffer_ansi,buffer_stream,console,console_runtime,input,manager,panel,panel_draw,panel_draw_output,panel_draw_path,panel_draw_terminal,panel_find,panel_input,panel_layout,panel_mouse,panel_path,panel_selection,panel_terminal,pty,pty_io,pty_start,runner,shell,shell_commands,shell_paths,terminal,terminal_csi,terminal_grid,terminal_osc,terminal_output,terminal_parser,terminal_scroll,terminal_sgr}.c3`; `src/editor/{actions,actions_comments,actions_lines,buffer,draw,draw_chrome,draw_overlays,editor,editor_settings,editor_text,fold,fold_candidates,fold_model,fold_visibility,geometry,geometry_cursor,geometry_inlay,inline}.c3`; `src/findbar/{draw,input,model,search}.c3`; `src/git/{branch,conflict,conflict_view,conflict_view_draw,decorate,diff,diff_view,diff_view_draw,diff_view_update,executor,history,history_view,model,panel,panel_actions,panel_draw,panel_draw_branch,panel_draw_commit,panel_input,panel_layout,panel_mouse,patch,repo,state,state_actions,state_refresh,state_update,status}.c3`; `src/highlight/{highlighter,injections,model,queries,roles,runs}.c3`; `src/icons/{builtin,draw,lookup,model,render_cache}.c3`; `src/image_picker/{draw,model,path,state,update}.c3`; `src/imports/{cache,context,draw,extract,extract_cache,extract_expand,extract_text,imports,index,index_edges,index_resolve,paths,resolve,route,resolve_languages,resolve_targets,scan}.c3`; `src/input/{model,queries,state,clipboard}.c3`; `src/keymap/{build,chord,input,map,names}.c3`; `src/language/{language,languages,languages_markup,languages_programming,languages_shaders,lookup,lsp}.c3`; `src/lsp/{client,client_messages,client_process,config,diagnostics,documents,features,jsonrpc,manager,poll,protocol,protocol_parse,requests,requests_context,requests_edits,state,text}.c3`; `src/markdown/{layout,layout_inline,layout_table,model,parse,parse_inline,selection,view}.c3`; `src/mods/{api,api_host,dispatch,draw,input,loader,mods,runtime,textures}.c3`; `src/palette/{draw,model,update}.c3`; `src/menu.c3`/`src/menu_draw.c3`/`src/menu_targets.c3` (`yun::menu` state/update, style/draw, semantic targets; `menu_draw.c3` is a same-module 500-line split); `src/problems/{draw,input,layout,model,tooltip}.c3`; `src/project/{camera_target,card_draw,card_lod,card_occlusion,cards,clusters,draw,editor_ops,editor_ops_clipboard,editor_ops_edit,editor_ops_history,file_ops,focus_mode,folder_bounds,folder_draw,folder_geometry,grab,keyboard,keyboard_snap,keyboard_vim,keyboard_vim_input,layout,nav,open_job,paths,pointer,project,selection,update,update_poll}.c3`; `src/search/{draw,input,layout,replace,results,scan,state}.c3`; `src/settings/{io,settings,specs,specs_app,specs_canvas,specs_integrations,specs_panels}.c3`; `src/settings_panel/{actions,draw,draw_chrome,draw_keys,draw_rows,draw_skin,dropdown,geometry,input,model,mouse,rows,selection,semantic,settings_panel,skin_picker,skin_rows,skin_state}.c3`; `src/skin/{assets,asset_upload,budget,config,draw,json,layers,lifecycle,model}.c3`; `src/style/{blueprint,chrome,classic,contrast,look,paper,paper_card,paper_folder,shapes,terminal,terminal_motifs,types}.c3`; `src/symbols/{cache,draw,input,layout,model,query,scan}.c3`; `src/text/{history,piece_table,piece_table_index,piece_table_io}.c3`; `src/theme/{color,model,palettes_classic,palettes_community,palettes_core,palettes_darker,palettes_more,palettes_nord_catppuccin,registry}.c3`; `src/topbar/{draw,input,layout,model,status}.c3`; `src/ui/{button,chip,chooser,clipboard,component,component_registry,controls,interaction,interaction_focus,interaction_pointer,layout,layout_box,list_row,menu_item,motion,overlay,panel,primitives,scroll_list,selectable_text_draw,selectable_text_input,selectable_text_layout,selectable_text_selection,selectable_text_wrap,semantic_actions,semantic_dump,semantic_focus,semantic_model,semantic_state,semantic_targets,semantic_text,semantic_tree,surface,text,text_field,text_selection,ui}.c3`; `src/accessibility/{bridge,model}.c3`; `src/update/{check,fetch,model,notice}.c3`; `src/vim/{ex,handle,handle_await,handle_normal,handle_pending,handle_visual,insert,motions,operators,operators_normal,registers,repeat,search,state,status,text_objects,text_positions,visual}.c3`; `src/vim_command/{input,model,parse}.c3` (all `src/app/` files are `module yun;`; the `src/main.c3` thin-shell split is complete). The #543 project/card split and the applied #573 split waves covering these folders are complete; the #573 500-line file-size target is met; the remaining console splits stay open under #544; consistent overlay enter/exit animation is deferred under #443. Create planned files only when the issue explicitly scopes that split.
- Do not move protected ordering/ownership regions in a generic move: `main()` and its `defer` teardown chain, the single draw block and frame phase order, input/event order, the `Project` struct and lifecycle, stable `App` owner pointers, and the `run_command`/overlay chain require a dedicated reviewed change.
- Verify with the applicable rows in the [verification matrix](#verification-matrix): code rows plus selftest; visual for app/draw/UI; benchmark when frame/update paths move; sanitizer when lifetimes or cleanup move; docs checks when docs/links change.
- Review with `git diff --color-moved=zebra --stat` and `git diff --numstat`; deletions and additions should balance. Commit as `#N <area> split: <file>`.

## Issue and PR closure

- Keep the issue task checklist current as work lands. The PR body uses `Closes #N` (or `Fixes #N`/`Resolves #N`) only for issues the PR completes; use `Refs #N` or plain `#N` for related issues that stay open.
- `.github/workflows/close-linked-issues.yml` closes every closing-keyword issue when the PR merges, including PRs into `development`. Do not close issues manually while their PR is open unless the issue is invalid, duplicate, or superseded; record the resolution in a comment.
- Do not add `Closes` for an epic/parent issue until all its acceptance items and sub-issues are complete. Close epics after their children and verification.
- Open PRs into `development` using the template and stop there. The maintainer reviews and squash-merges; delete the merged branch and clean up its worktree once the PR/issue is closed (`gh pr merge --delete-branch`, or `git push origin --delete <branch>` plus `git branch -d <branch>` and `git worktree remove <path>`). Never delete an unmerged branch without coordination. An authorized agent may merge only when the user explicitly asks. Never push directly to `main`; release publishing is a separate tagged flow (see [`yun-release`](.opencode/skills/yun-release/SKILL.md)).
- If a PR is abandoned or rejected, leave linked issues open and record the findings. Triage duplicates or invalid issues with a comment and label per [`yun-issue-triage`](.opencode/skills/yun-issue-triage/SKILL.md).

## Ground rules
- Do not hand-edit vendored libraries (`lib/*.c3l`, `lib/lua54.c3l`); they are packed or submodules. The exception is the hand-maintained runtime binding `lib/tree_sitter.c3l/tree-sitter.c3i`, which may be extended when the runtime API is needed.
- Do not hand-edit `.github/workflows/**`, `.github/ISSUE_TEMPLATE/**`, or `scripts/check-docs*` outside the issue that owns them; coordinate through the owning issue.
- Keep a successful `c3c build` free of `no-unused` warnings.
- Match the C3 style in `.opencode/skills/yun-development/SKILL.md`.
- Do not claim planned files, templates, workflows, or checks exist before they land; mark them planned and link the owning issue. Consistent overlay enter/exit animation (#443), remaining core file size targets (#444), and other #573 core-file splits are deferred follow-ups, not complete.
- Documentation changes must keep links, paths, shortcuts, versions, and behavior claims accurate. See [`yun-docs-wiki`](.opencode/skills/yun-docs-wiki/SKILL.md).

## License
Yun is MIT-licensed (see [`LICENSE`](LICENSE)): use it freely, but any copy or fork must retain the copyright and license notice. By contributing you agree your changes are licensed under the same terms. Vendored libraries and assets keep their own licenses.

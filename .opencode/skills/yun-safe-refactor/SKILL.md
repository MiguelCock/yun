---
name: yun-safe-refactor
description: Use when moving or splitting long C3 files in Yun without changing behavior. Covers git mv, whole-function moves, module/import handling, protected regions, verification gates, and reviewable diffs.
---

# Yun safe refactor

## Contract
- Structural PR only: move code, do not change it. No renames, signature changes, formatting sweeps, bug fixes, or features in the same PR. File follow-up issues. See the canonical [move-only refactor rules](../../../CONTRIBUTING.md#move-only-refactors).
- One cohesive move per PR. If a split needs both a rename and a bug fix, ship the move first.
- Work in your issue-owned worktree; see [parallel agents and worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees). Baseline must build, test, and format clean before you start. If a target file (`src/main.c3`, `src/settings_panel/settings_panel.c3`, `src/theme/registry.c3`, etc.) already has uncommitted parallel edits, stop and coordinate.
- Current layout: `src/main.c3` (~300 lines) is the thin shell owning `main()`, defer teardown, the `Shell` declaration/initialization, loop skeleton, and the single `rl::@drawing()` block; `src/ai/{acp_client,acp_client_lifecycle,acp_config_options,acp_frame,acp_handle,acp_handle_response,acp_jsonrpc,acp_permissions,acp_process,acp_protocol,acp_requests,acp_runtime,acp_updates,ai_panel_agent,ai_panel_diff,ai_panel_events,ai_panel_lifecycle,ai_panel_model,ai_panel_permissions,ai_panel_prompt,ai_panel_prompt_insert,ai_panel_proposal_parse,ai_panel_runtime,ai_panel_sanitize,ai_panel_sanitize_stream,ai_panel_session,ai_panel_transcript,config,http,http_client_events,http_client_model,http_client_request,http_curl,http_curl_config,http_curl_process,http_curl_state,http_error,http_request,http_request_body,http_request_prompt,http_sse,http_stream,inline,queue,redact,registry,service,service_acp,types}.c3`; `src/app/{ai_inline,ai_inline_actions,ai_inline_request,ai_inline_update,ai_panel,ai_panel_chooser,ai_panel_chips,ai_panel_context_menu,ai_panel_diff_input,ai_panel_draw,ai_panel_input,ai_panel_prompt_input,ai_panel_proposals,ai_panel_slash,ai_panel_submit,ai_panel_view,ai_panel_visual,app_state,commands,commands_canvas,commands_console,commands_files,commands_input,commands_panels,commands_vim,commands_workspace,diagnostics,draw,explorer,explorer_draw,explorer_input,frame,input_script,input_script_assert,input_script_assert_ai,input_script_assert_helpers,input_script_assert_state,input_script_fields,input_script_model,input_script_parse_assert,input_script_parse_commands,input_script_runtime,input_script_session,lifecycle,lsp_drain,navigation,overlay_actions,overlays,overlays_search,settings,settings_diagnostics,settings_fonts,settings_open,ui_matrix,visual_suite,workspace_input,workspace_update}.c3`; `src/canvas/{camera,camera_fit,draw,grid,model}.c3`; `src/card/{draw,frame,model,resize,roles,surface,title}.c3`; `src/commands/{commands,definitions,lookup}.c3`; `src/config/{apply,load,model,run,save}.c3`; `src/connections/{draw,identity,model,refresh,snippet,state}.c3`; `src/console/{buffer,buffer_ansi,buffer_stream,console,input,manager,panel,panel_draw,panel_draw_output,panel_draw_path,panel_draw_terminal,panel_find,panel_input,panel_mouse,panel_selection,panel_terminal,pty,pty_io,pty_start,runner,shell,terminal,terminal_csi,terminal_grid,terminal_osc,terminal_parser,terminal_scroll,terminal_sgr}.c3`; `src/editor/{actions,buffer,draw,draw_chrome,draw_overlays,editor,fold,geometry,geometry_cursor,geometry_inlay,inline}.c3`; `src/findbar/{draw,input,model,search}.c3`; `src/git/{branch,conflict,conflict_view,conflict_view_draw,decorate,diff,diff_view,diff_view_draw,diff_view_update,executor,history,history_view,model,panel,panel_actions,panel_draw,panel_draw_branch,panel_draw_commit,panel_input,panel_layout,panel_mouse,patch,repo,state,state_actions,state_refresh,state_update,status}.c3`; `src/highlight/{highlighter,injections,model,queries,roles,runs}.c3`; `src/icons/{builtin,draw,lookup,model}.c3`; `src/image_picker/{draw,model,path,state,update}.c3`; `src/imports/{cache,context,draw,extract,imports,index,paths,resolve,scan}.c3`; `src/input/{model,queries,state}.c3`; `src/keymap/{build,chord,input,map,names}.c3`; `src/language/{language,languages,lookup,lsp}.c3`; `src/lsp/{client,client_messages,client_process,config,diagnostics,documents,features,jsonrpc,manager,poll,protocol,protocol_parse,requests,requests_context,requests_edits,state,text}.c3`; `src/markdown/{layout,model,parse,view}.c3`; `src/mods/{api,api_host,dispatch,draw,loader,mods,runtime}.c3`; `src/problems/{draw,input,layout,model,tooltip}.c3`; `src/project/{camera_target,card_draw,cards,clusters,draw,editor_ops,file_ops,focus_mode,folder_bounds,folder_draw,folder_geometry,grab,keyboard,keyboard_snap,keyboard_vim,keyboard_vim_input,layout,nav,open_job,paths,pointer,project,selection,update}.c3`; `src/search/{draw,input,layout,replace,results,scan,state}.c3`; `src/settings/{io,settings,specs}.c3`; `src/settings_panel/{draw,draw_chrome,draw_keys,draw_rows,draw_skin,settings_panel}.c3`; `src/skin/{assets,budget,config,draw,layers,lifecycle,model}.c3`; `src/style/{blueprint,chrome,classic,contrast,look,paper,paper_card,paper_folder,shapes,terminal,terminal_motifs,types}.c3`; `src/symbols/{cache,draw,input,layout,model,query,scan}.c3`; `src/text/{history,piece_table}.c3`; `src/theme/{color,model,palettes_classic,palettes_community,palettes_core,palettes_darker,palettes_more,palettes_nord_catppuccin,registry}.c3`; `src/topbar/{draw,input,layout,model,status}.c3`; `src/ui/{button,chip,controls,layout,list_row,motion,overlay,surface,text,text_field,ui}.c3`; `src/update/{check,fetch,model,notice}.c3`; `src/vim/{ex,handle,handle_await,handle_normal,handle_pending,handle_visual,insert,motions,operators,registers,repeat,search,state,status,text_objects,text_positions,visual}.c3`; `src/vim_command/{input,model,parse}.c3` (all `src/app/` files are `module yun;`; the `src/main.c3` thin-shell split is complete). The #543 project/card split, the `src/main.c3` thin-shell split, and the applied #573 split waves are complete; remaining #573 core-file splits stay open; remaining splits and core file size targets (the no-core-file-over-~800-lines target) are deferred under #444, the remaining console splits stay open under #544, and consistent overlay enter/exit animation is deferred under #443; create a target only when the issue explicitly scopes that split.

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

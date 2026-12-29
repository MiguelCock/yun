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
| **File sizes** | `python3 scripts/check-file-sizes.py` | Every C3 change. New files over 800 lines fail; budgeted files may not grow, and any shrink requires lowering/removing `scripts/file-size-baseline.json` entries. Use `--update` only after intentional structural changes and review the baseline diff. | CI `build-test`/release `verify` jobs and the pre-push hook. |
| **Selftest** | `c3c run -- --selftest` or `./build/yun --selftest`. On headless Linux prefix `xvfb-run -a` and set `LIBGL_ALWAYS_SOFTWARE=1`. | App shell, startup/teardown, frame loop, input routing, overlays, draw/UI changes, and move-only refactors touching those paths. Exits after a few frames. | CI `sanitize` job runs the sanitized smoke; run locally for app changes. |
| **Sanitizer** | Tests: `ASAN_OPTIONS=detect_leaks=1 LSAN_OPTIONS=suppressions=scripts/asan-suppressions.txt c3c test --sanitize=address`. Build: `c3c build --sanitize=address`. Smoke: `ASAN_OPTIONS=detect_leaks=0 LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a ./build/yun --selftest`. | Memory ownership, allocator, cleanup/teardown, threading, PTY, mods, or LSP lifecycle changes. Recommended for app-shell refactors. | CI `sanitize` job. `scripts/asan-suppressions.txt` covers third-party allocators only; do not add Yun leaks. |
| **Visual** | `scripts/visual-check.sh [out-dir]`; on headless Linux prefix `xvfb-run -a` and set `LIBGL_ALWAYS_SOFTWARE=1`. Inspect the captured screenshots manually. Update Linux baselines after intentional visual changes with `scripts/visual-check.sh --update-golden` and review every updated PNG/snapshot. | App, draw, UI, shared component, theme/skin, settings, or overlay changes, new visual states, and visual-affecting refactors. | CI `visual` job (Xvfb/Mesa software GL, pinned c3c 0.8.7) runs the same check. The script builds the app, runs the deterministic fixture suite (clears stale output, writes `manifest.json` and semantic `snapshots/` for 70 states), checks PNGs, and compares against `test/visual/golden/linux-x64/` via `scripts/visual-compare.py` with perceptual tolerance (defaults `--channel-tolerance 3`, `--max-diff-ratio 0.001`; missing/unexpected/dimension/manifest/semantic/pixel-ratio failures). Manual review is required; Linux-first software GL, macOS/Windows best effort. See `.opencode/skills/yun-visual-review/SKILL.md`. |
| **Input script** | With an isolated `HOME`/`XDG_CONFIG_HOME`, `LIBGL_ALWAYS_SOFTWARE=1 ./build/yun <fixture> --input-script=test/input/basic.input --input-script-out=<dir>` (prefix `xvfb-run -a` on headless Linux). | App shell/input routing, keymap, overlay/state transitions, or input-script harness changes. | Unit coverage in `test/input_test.c3` and `test/input_script_test.c3`; playback exits nonzero on setup/parse/assertion failure and writes `manifest.json` + semantic snapshots. |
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
- Current split layout: `src/style/` has `shapes.c3`, `contrast.c3`, `chrome.c3`, and `look.c3`; `src/canvas/` has `model.c3`, `camera.c3`, `grid.c3`, and `draw.c3`; `src/highlight/` has `model.c3`, `queries.c3`, `injections.c3`, and `highlighter.c3`; `src/language/` has `language.c3`, `languages.c3`, `lookup.c3`, and `lsp.c3`; `src/project/` contains `project.c3`, `paths.c3`, `clusters.c3`, `draw.c3`, `folder_geometry.c3`, `folder_draw.c3`, `card_draw.c3`, `layout.c3`, `cards.c3`, `file_ops.c3`, `selection.c3`, `nav.c3`, `grab.c3`, `camera_target.c3`, `focus_mode.c3`, `update.c3`, `pointer.c3`, `keyboard.c3`, `open_job.c3`, and `editor_ops.c3`; `src/app/` contains `app_state.c3`, `lifecycle.c3`, `frame.c3`, `overlays.c3`, `overlay_actions.c3`, `workspace_input.c3`, `workspace_update.c3`, `explorer.c3`, `lsp_drain.c3`, `draw.c3`, `diagnostics.c3`, `visual_suite.c3`, `ui_matrix.c3`, `settings.c3`, `commands.c3`, `navigation.c3`, `input_script.c3`, `ai_inline.c3`, `ai_inline_actions.c3`, `ai_panel.c3`, `ai_panel_proposals.c3`, `ai_panel_submit.c3`, `ai_panel_visual.c3`, `ai_panel_input.c3`, `ai_panel_chips.c3`, `ai_panel_draw.c3`, and `ai_panel_view.c3` (all `module yun;`); the `src/main.c3` thin-shell split is complete. `src/theme/` has `model.c3`, `palettes_core.c3`, `palettes_darker.c3`, `palettes_more.c3`, `color.c3`, and `registry.c3`; `src/imports/`, `src/mods/`, `src/lsp/`, `src/commands/`, `src/settings/`, `src/card/`, `src/editor/`, `src/skin/`, `src/settings_panel/`, `src/topbar/`, `src/ui/`, `src/search/`, `src/symbols/`, and `src/vim/` are folders (`src/imports/` has `imports.c3`, `extract.c3`, `context.c3`, `paths.c3`, `resolve.c3`, `index.c3`, `scan.c3`, `cache.c3`, and `draw.c3`; `src/lsp/` has `jsonrpc.c3`, `client.c3`, `protocol.c3`, `manager.c3`, `requests.c3`, `requests_context.c3`, `requests_edits.c3`, `poll.c3`, `config.c3`, `features.c3`, `text.c3`; `src/card/` has `model.c3`, `roles.c3`, `title.c3`, `surface.c3`, `frame.c3`, `draw.c3`, and `resize.c3`; `src/editor/` has `editor.c3`, `geometry.c3`, `buffer.c3`, `draw.c3`, `actions.c3`, `inline.c3`, `fold.c3`; `src/topbar/` has `model.c3`, `layout.c3`, `status.c3`, `input.c3`, `draw.c3`; `src/ui/` has `ui.c3`, `motion.c3`, `surface.c3`, `overlay.c3`, `text.c3`, `controls.c3`, `layout.c3`; `src/search/` has `state.c3`, `scan.c3`, `results.c3`, `replace.c3`, `layout.c3`, `input.c3`, `draw.c3`; `src/symbols/` has `model.c3`, `cache.c3`, `scan.c3`, `query.c3`, `layout.c3`, `input.c3`, `draw.c3`; `src/vim/` has `state.c3`, `motions.c3`, `operators.c3`, `insert.c3`, `visual.c3`, `ex.c3`, `search.c3`, `text_objects.c3`, `repeat.c3`, `registers.c3`, `handle.c3`; `src/ai/` has `types.c3`, `registry.c3`, `redact.c3`, `queue.c3`, `http.c3`, `http_sse.c3`, `http_request.c3`, `http_stream.c3`, `http_error.c3`, `http_curl_config.c3`, `http_curl.c3`, `http_client.c3`, `config.c3`, `service.c3`, `inline.c3`, `acp_frame.c3`, `acp_protocol.c3`, `acp_permissions.c3`, `acp_updates.c3`, `acp_client.c3`, `acp_requests.c3`, `acp_process.c3`, `acp_handle.c3`, `acp_runtime.c3`, `ai_panel_model.c3`, `ai_panel_session.c3`, `ai_panel_prompt.c3`, `ai_panel_events.c3`, `ai_panel_permissions.c3`, `ai_panel_diff.c3`, `ai_panel_proposal_parse.c3`, `ai_panel_sanitize.c3`, and `ai_panel_sanitize_stream.c3`; `src/skin/` also has `budget.c3`; Git has `panel.c3` plus `panel_layout.c3`, `panel_actions.c3`, `panel_input.c3`, `panel_mouse.c3`, and `panel_draw.c3` slices; Console has `manager.c3`, `console.c3`, `panel.c3` (state/layout/scroll) plus `panel_selection.c3`, `panel_find.c3`, `panel_input.c3`, `panel_terminal.c3`, `panel_mouse.c3`, and `panel_draw.c3` slices, `buffer.c3` (model/line ring), `buffer_ansi.c3` (ANSI color/SGR), `buffer_stream.c3` (UTF-8/stream append), `input.c3`, `pty.c3`, `runner.c3`, `terminal.c3` (state/model/lifecycle/cursor/UTF-8/copy) plus `terminal_grid.c3` (history/grid/resize/reflow), `terminal_scroll.c3` (scroll/alt-screen/screen edits), `terminal_parser.c3` (escape/CSI/feed), `terminal_sgr.c3` (SGR attributes/colors), and `terminal_osc.c3` (OSC/shell integration) slices, and `shell.c3`). The #543 project/card split, the `src/git/panel.c3` split, the #573 symbols split, and the #573 `src/imports/` split are complete; remaining #573 core-file splits stay open; remaining splits and the no-core-file-over-~800-lines target are deferred follow-ups under #444; the remaining console splits stay open under #544; consistent overlay enter/exit animation is deferred under #443. Create planned files only when the issue explicitly scopes that split.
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

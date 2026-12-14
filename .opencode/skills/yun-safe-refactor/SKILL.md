---
name: yun-safe-refactor
description: Use when moving or splitting long C3 files in Yun (especially src/main.c3 and src/project/project.c3) without changing behavior. Covers git mv, whole-function moves, module/import handling, protected regions, verification gates, and reviewable diffs.
---

# Yun safe refactor

## Contract
- Structural PR only: move code, do not change it. No renames, signature changes, formatting sweeps, bug fixes, or features in the same PR. File follow-up issues. See the canonical [move-only refactor rules](../../../CONTRIBUTING.md#move-only-refactors).
- One cohesive move per PR. If a split needs both a rename and a bug fix, ship the move first.
- Work in your issue-owned worktree; see [parallel agents and worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees). Baseline must build, test, and format clean before you start. If `src/main.c3` or `src/project/project.c3` already has uncommitted parallel edits, stop and coordinate.
- Current layout: `src/main.c3` is still the whole app shell; `src/project/` contains `project.c3`, `paths.c3`, and `clusters.c3`. Further project split files (`layout.c3`, `open_job.c3`, `draw.c3`, `cards.c3`, `selection.c3`, `focus.c3`, `pointer.c3`, `update.c3`) and the `src/app/` helper folder are **planned, not existing**; create a target only when the issue explicitly scopes that split.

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
- Sibling files never import each other; both repeat the module declaration.
- Do not add planned files speculatively or claim they exist in docs/skills; update references to reflect actual paths only.

## Do not move yet
These areas encode behavior and ordering; move them only in a dedicated, reviewed change after state ownership is explicit:
- `main()` and its `defer` teardown chain (the LIFO order is deliberate).
- The single `rl::@drawing()` block and the frame phase order.
- Input polling order (`get_mouse_position`, wheel, char input, key presses) and the `Project.update` / `Project.handle_keyboard` event order.
- The `Project` struct and its lifecycle (`init`, `destroy`, `open`, `reset`).
- `App` fields that are stable pointers to long-lived owners; never turn them into per-frame copies.
- The `run_command` dispatch and the overlay `else if` chain until each command/overlay has an extraction plan.

## Verification gates
Use the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) so commands and conditions stay consistent with the rest of the repo. For a structural move, run the rows that apply in this order:
1. Build, test, and format (required for all C3 changes; `no-unused` is on).
2. Selftest (app shell, startup/teardown, frame loop, input, overlay, or draw paths).
3. Visual (`scripts/visual-check.sh` with a fresh output dir plus manual screenshot review) for app, draw, or UI changes.
4. Sanitizer when ownership, cleanup, lifetimes, or threading move.
5. Benchmark for frame/update hot paths.
6. Docs checks when docs/links change, and `git diff --check` before committing.

If a gate cannot run, say so explicitly instead of implying it passed.

## Reviewable diff
- Exercise the moved unit through the UI or tests before and after when possible.
- `git diff --color-moved=zebra --stat` and `git diff --color-moved` should show moves, not rewrites.
- `git diff --numstat` should be deletion/addition balanced; large asymmetric deltas mean content changed.
- Keep the PR to the move plus import adjustments; commit as `#N <area> split: <file>`.
- Independent verification is required for structural moves: a verifier reviews the diff read-only and checks the move-only contract rather than rubber-stamping it; see [adversarial review](../../../CONTRIBUTING.md#parallel-agents-and-worktrees).
- Link [yun-module-organization](../yun-module-organization/SKILL.md) for folder/module decisions and [yun-app-shell](../yun-app-shell/SKILL.md) for `main.c3` constraints.

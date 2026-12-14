---
name: yun-module-organization
description: Use when adding, moving, splitting, or naming C3 files in Yun, choosing folder/module boundaries, fixing imports, or adding tests. Covers one-module-per-domain folders, per-file imports, private/test access, file sizing, and when a new submodule is justified.
---

# Yun module organization

## Ground truth first
- `project.json` sources `src/**` and `test/**`; a new folder under either tree needs no manifest change.
- Check actual module names with `grep -rn '^module ' src test` before inventing a folder.
- Existing domain folders set the pattern: `src/console/*.c3` -> `module yun::console;`, `src/git/*.c3` -> `yun::git`, `src/lsp/*.c3` -> `yun::lsp`, `src/text/*.c3` -> `yun::text`. `src/main.c3` is `module yun;`.
- `src/project/` is the first split project folder: actual files are `project.c3`, `paths.c3`, and `clusters.c3`, all `module yun::project;`. Additional project split files (`layout.c3`, `open_job.c3`, `draw.c3`, `cards.c3`, `selection.c3`, `focus.c3`, `pointer.c3`, `update.c3`) and `src/app/*.c3` (`module yun;`) are **planned, not existing**; do not claim or create them unless the issue explicitly scopes that split.
- Before editing, confirm worktree/branch ownership and do not touch paths owned by another agent/issue; see [parallel agents and worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees).

## Folder and module rules
- One module per domain folder. Every `.c3` file in a folder repeats the same module declaration; the folder is the namespace.
- File names describe responsibility (`layout.c3`, `open.c3`, `keyboard.c3`), not sequence or layer.
- One new file should hold one cohesive responsibility. Split at natural seams (model vs layout vs I/O vs draw vs keyboard), not at arbitrary line counts.
- Target roughly 200-500 lines per new file. Existing 1k+ files are legacy to shrink over time, not templates.
- Sibling files in the same module do not import each other. The shared module declaration is the visibility boundary.
- No module self-imports: never `import yun::project` inside `src/project/**`, or `import yun;` inside `src/app/**`.
- Imports are per-file in C3. Each file imports the modules its own code calls; copy imports with moved code and drop imports the file no longer uses.
- Keep layering: UI/rendering -> app/commands -> domain -> text/IO. Dependencies point inward; no cycles.

## Same-module splits and visibility
- Splitting inside the existing module preserves `@private` helpers and test access.
- Tests stay under `test/**` and declare the production module, e.g. `module yun::project @test;`; they can reach `@private` members of the same module.
- A new module ends that access: `@private` helpers are no longer reachable from the old module or its tests. Expose the deliberate API with `@public`, or keep the split in the same module.
- Do not widen visibility just to dodge a layout decision.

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
- Required checks: run the applicable rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) (build, test, format for C3 changes, plus selftest/visual/sanitizer/benchmark/docs checks when those paths apply), and run `git diff --check` before committing. Do not substitute a shorter ad hoc checklist.
- Read [yun-development](../yun-development/SKILL.md) for C3 language details and [yun-app-shell](../yun-app-shell/SKILL.md) for `src/main.c3` constraints. Docs process lives in [yun-docs-wiki](../yun-docs-wiki/SKILL.md).

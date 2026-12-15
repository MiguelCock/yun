---
name: yun-testing
description: Use when adding, fixing, or reviewing tests under test/**, test helpers/fixtures, bug reproductions, or deciding verification gates in Yun. Covers @test module rules, helper modules, deterministic temp fixtures, grammar prerequisites, visual/sanitizer/benchmark gates, and no silent skips.
---

# Yun testing

## Scope
- Tests and helpers: `test/**` (`*_test.c3`, `*_test_helpers.c3`, `lsp_fake.c3`), fixture project setup, and test-only utilities.
- Test entry points: `c3c test` (all tests), `c3c test --sanitize=address` (CI sanitizer job), `test/**` wired as `test-sources` in `project.json`.
- Canonical docs: [verification matrix](../../../CONTRIBUTING.md#verification-matrix), [development skill](../yun-development/SKILL.md), [module organization skill](../yun-module-organization/SKILL.md), [visual review skill](../yun-visual-review/SKILL.md), [performance skill](../yun-performance/SKILL.md), and [tree-sitter pipeline](../../../docs/tree-sitter.md).

## Test rules
- Use `@test` functions under `test/**`; tests for a production module declare that module, e.g. `module yun::project @test;`, which also allows access to its `@private` members. Every function in a `@test` module is a parameterless test; put shared helpers in a separate helper module without `@test` (e.g. `module yun::git_test_helpers;`).
- A test setup failure must fail loudly (`assert(false)`) or report an explicit, visible skip. Never silently `return`/`continue` from a guard so a test passes with zero assertions; missing fixtures, tools, or parse failures must be diagnosable.
- Use unique temporary directories and files per test and clean them up; do not add fixed `/tmp/...` or `/tmp/opencode/...` fixture paths that concurrent runs can delete or share. Existing fixed-path helpers are being replaced under #441; do not copy that pattern.
- Keep tests deterministic and isolated: reset global UI/theme/skin/settings/topbar/canvas/imports/LSP/mods state that a test mutates, avoid fixed sleeps/timing races (poll with bounded attempts where possible), avoid network/host-global dependencies, and do not depend on the caller's current working directory without an explicit setup. Skip or isolate tests that require host git/PTY projects with a clearly reported reason when prerequisites are missing.
- Build grammar shared libraries once per clone before running tests (`scripts/build-tree-sitter.sh linux-x64`); they are loaded lazily and not committed. Build/rebuild the Lua runtime only per [docs/mods.md](../../../docs/mods.md) / setup notes.
- Add a focused test for every bug fix and every new pure-logic branch; prefer assertion-rich tests over smoke-only coverage. Follow existing naming/domain split (`test/<area>_test.c3`), and keep helper modules free of `@test`.
- The suite includes unit and integration coverage; UI/app-shell and visual coverage is being expanded under #441. Do not claim a test/visual harness exists before its files do.
- If a test needs a new production API, follow [yun-module-organization](../yun-module-organization/SKILL.md): same-module splits preserve `@private` access; a new module requires a deliberate public API.

## Required checks
Run the rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) that apply; do not substitute a shorter list.
- Build, test, and format for all C3 test/production changes.
- Selftest for app shell, startup/teardown, frame, input, overlay, or draw changes.
- Sanitizer (address-sanitizer test/build/smoke) for memory ownership, lifetime, cleanup, threading, PTY, mods, or LSP lifecycle changes; CI runs the `sanitize` job with leak suppressions from `scripts/asan-suppressions.txt`.
- Visual (`scripts/visual-check.sh` with manifest/semantic/golden comparison + manual screenshot review) for UI/app/draw changes and new visual states; update Linux baselines with `scripts/visual-check.sh --update-golden` after intentional changes.
- Benchmark (`c3c benchmark` and render benchmark) for performance-sensitive changes.
- Docs checks when docs/commands/links change; answer `git diff --check` cleanly before committing.
- If a gate could not run, say so explicitly in the PR instead of implying it passed.

## Ownership
Work in the issue's worktree per [CONTRIBUTING.md#parallel-agents-and-worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees). Do not edit `.github/workflows/**`, `.github/ISSUE_TEMPLATE/**`, or `scripts/check-docs*` owned by #460.

---
name: yun-docs-wiki
description: Use when editing README, docs/**, AGENTS.md, CONTRIBUTING.md, .opencode/** skills/commands, release notes, user-guide pages, or wiki sync/publish behavior in Yun. Covers canonical vs mirrored docs, links and navigation, version/shortcut/path accuracy, docs checks, and wiki dry-run/sync procedure.
---

# Yun docs and wiki

## Scope
- Repository docs: `README.md`, `docs/**`, `AGENTS.md`, `CONTRIBUTING.md`, `.opencode/**`, and `.github/pull_request_template.md`.
- User guide and wiki source: `docs/guide/*.md` is canonical and is mirrored to the GitHub wiki by `scripts/publish-wiki.sh` / `.github/workflows/wiki.yml`.
- Technical references: `docs/imports.md`, `docs/git.md`, `docs/lsp.md`, `docs/markdown.md`, `docs/mods.md`, `docs/skin.md`, `docs/tree-sitter.md` (not mirrored, linked from the guide/index).
- Release notes: `docs/releases/<tag>.md` and `docs/releases/README.md` (see [yun-release](../yun-release/SKILL.md)).
- Canonical docs: [docs index](../../../docs/README.md), [CONTRIBUTING](../../../CONTRIBUTING.md), [AGENTS](../../../AGENTS.md), [verification matrix](../../../CONTRIBUTING.md#verification-matrix), [wiki script](../../../scripts/publish-wiki.sh), and [wiki workflow](../../../.github/workflows/wiki.yml).

## Documentation rules
- Keep canonical and mirrored copies straight: edit `docs/guide/*.md` in the repo; never hand-edit the wiki repository as the source of truth. `scripts/publish-wiki.sh` copies guide pages and generates `Home.md`/`_Sidebar.md`, so update its navigation lists, `docs/README.md`, and `README.md` when adding/removing guide pages.
- Verify every claim against the current code/config/scripts: shortcuts (`Ctrl+,` for Settings), file paths, module names, CLI flags, versions, limits, and behavior. The current split layout is listed in [AGENTS.md](../../../AGENTS.md) and [yun-development](../yun-development/SKILL.md); mark deferred/planned work clearly (consistent overlay enter/exit animation under #443; remaining core file size targets under #444; the #543 project/card split, `src/git/panel.c3` split, #573 symbols split, the #573 `src/imports/` split, and the #573 project layout split are complete; remaining #573 core-file splits stay open). Describe visual verification as deterministic `--visual-suite` manifest/semantic snapshots plus Linux-first software-GL golden/perceptual comparison via `scripts/visual-compare.py`; goldens are not portable across GPU/driver stacks and manual screenshot review is still required. Benchmark CI is non-gating numeric timings via `scripts/benchmark.sh` with uploaded `benchmark-results`, failing only on build/runtime/missing-result errors; link `docs/contributing/benchmarking.md` and `docs/contributing/performance-baseline.md`.
- Check that all relative links, anchors, images, and referenced paths resolve from the file that contains them. Keep the docs index, README tables, guide next/prev links, and release index updated. Every `docs/releases/vX.Y.Z.md` must have an entry in `docs/releases/README.md`.
- Release/wiki procedure: wiki sync runs on `release: published` or `workflow_dispatch` for a pinned ref, copying `docs/guide/*.md`; it requires the `WIKI_TOKEN` repository secret (maintainer-configured; never commit or print tokens) and fails early when missing. The wiki git repo must already exist (create the first page once if needed). For local dry runs use `WIKI_DRY_RUN=1 scripts/publish-wiki.sh MiguelCock/yun <ref>` and verify generated/changed pages and rewritten links; `scripts/publish-wiki.sh` rewrites relative screenshot/guide links to raw/blob URLs. Release publishing is gated by `.github/workflows/release.yml` on build+verify, tag/version match, versioned release note/index, and `scripts/check-docs.sh --release <tag>`; core archives and optional `-grammars` packs have per-archive SHA-256 checksums combined into `checksums.txt`.
- Release/CI work owns `.github/workflows/**`, `.github/ISSUE_TEMPLATE/**`, and `scripts/check-docs*`. Document their interfaces and report mismatches; do not edit those files from unrelated docs/skills issues.
- Keep agent/contributor docs pointing to the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix), [parallel agents/worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees), [move-only refactors](../../../CONTRIBUTING.md#move-only-refactors), and [issue/PR closure](../../../CONTRIBUTING.md#issue-and-pr-closure) rules instead of duplicating checklists.
- Preserve existing formatting, code fences, and front matter; run `git diff --check` before committing.

## Required checks
Run the rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) that apply.
- Docs checks: run `scripts/check-docs.sh` (and `scripts/check-docs.sh --release <tag>` when validating a release tag) for local Markdown links/anchors, docs index entries, and release index entries, then manually verify changed paths, images, navigation, and stale claims. CI's `docs` job and release verification run it.
- `git diff --check` must be clean.
- Wiki changes: dry-run `WIKI_DRY_RUN=1 scripts/publish-wiki.sh <repo> <ref>` when the wiki clone is available, or validate rewritten links/navigation manually; confirm pinned ref and `WIKI_TOKEN` requirements without exposing secrets.
- Release-notes changes: verify the note exists at `docs/releases/v<version>.md`, matches `project.json`/`APP_VERSION`/tag, is indexed in `docs/releases/README.md`, documents core + optional `-grammars` downloads/checksums and install extraction, and states deferred follow-ups accurately (#443/#444).
- Build/test/format/selftest/visual/benchmark/sanitizer rows only when the change also touches code, build files, or UI behavior; do not run or claim them unnecessarily for docs-only edits.
- Report any check that could not run (e.g. missing wiki remote) in Notes instead of checking it off.

## Ownership
Work in the issue's dedicated worktree; never edit the primary checkout or another agent's worktree. See [CONTRIBUTING.md#parallel-agents-and-worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees).

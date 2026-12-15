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
- Verify every claim against the current code/config/scripts: shortcuts (`Ctrl+,` for Settings), file paths, module names, CLI flags, versions, limits, and behavior. Mark planned files/workflows/checks clearly as planned with the owning issue; do not claim `src/app/` or planned `src/project/` splits exist, and describe visual comparison as Linux-first software-GL golden/perceptual comparison with manual review still required.
- Check that all relative links, anchors, images, and referenced paths resolve from the file that contains them. Keep the docs index, README tables, guide next/prev links, and release index updated. Every `docs/releases/vX.Y.Z.md` must have an entry in `docs/releases/README.md`.
- Release/wiki procedure: wiki sync runs on `release: published` or `workflow_dispatch` for a pinned ref, copying `docs/guide/*.md`; it requires the `WIKI_TOKEN` repository secret (maintainer-configured; never commit or print tokens). The wiki git repo must already exist (create the first page once if needed). For local dry runs use `WIKI_DRY_RUN=1 scripts/publish-wiki.sh MiguelCock/yun <ref>` and verify generated/changed pages and rewritten links; `scripts/publish-wiki.sh` rewrites relative screenshot/guide links to raw/blob URLs.
- The release/CI issue (#460) owns `.github/workflows/**`, `.github/ISSUE_TEMPLATE/**`, and `scripts/check-docs*`. Document their interfaces and report mismatches; do not edit those files from docs/skills issues.
- Keep agent/contributor docs pointing to the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix), [parallel agents/worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees), [move-only refactors](../../../CONTRIBUTING.md#move-only-refactors), and [issue/PR closure](../../../CONTRIBUTING.md#issue-and-pr-closure) rules instead of duplicating checklists.
- Preserve existing formatting, code fences, and front matter; run `git diff --check` before committing.

## Required checks
Run the rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) that apply.
- Docs checks: run repository docs link/navigation/release-index checks when present (`scripts/check-docs*`, being added under #460) and manually verify changed relative links, anchors, paths, images, and navigation indexes. State what you checked while the CI script is pending.
- `git diff --check` must be clean.
- Wiki changes: dry-run `WIKI_DRY_RUN=1 scripts/publish-wiki.sh <repo> <ref>` when the wiki clone is available, or validate rewritten links/navigation manually; confirm pinned ref and `WIKI_TOKEN` requirements without exposing secrets.
- Release-notes changes: verify the note exists at `docs/releases/v<version>.md`, matches `project.json`/tag, and is indexed in `docs/releases/README.md`.
- Build/test/format/selftest/visual/benchmark/sanitizer rows only when the change also touches code, build files, or UI behavior; do not run or claim them unnecessarily for docs-only edits.
- Report any check that could not run (e.g. missing wiki remote) in Notes instead of checking it off.

## Ownership
Work in the issue's dedicated worktree; never edit the primary checkout or another agent's worktree. See [CONTRIBUTING.md#parallel-agents-and-worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees).

---
name: yun-release
description: Use when preparing, tagging, publishing, or reviewing a Yun release, bumping the version, writing release notes, updating docs/releases or its index, or checking release packaging and wiki sync. Covers version sync, required notes/index entries, verification prerequisites, tag/version matching, and target artifacts.
---

# Yun release

## Scope
- Version sources: `project.json` (`version`) and `src/version.c3` (`APP_VERSION`, kept in sync by a test). `project.json`'s `langrev` is unrelated to the compiler version.
- Release notes and index: `docs/releases/<tag>.md` and `docs/releases/README.md`.
- Release and wiki automation: `.github/workflows/release.yml`, `.github/workflows/wiki.yml`, `scripts/publish-wiki.sh`, and the release section of `README.md`.
- Canonical docs: [README versioning and releases](../../../README.md#versioning-and-releases), [release notes index](../../../docs/releases/README.md), [verification matrix](../../../CONTRIBUTING.md#verification-matrix), [docs/wiki skill](../yun-docs-wiki/SKILL.md), and [issue/PR closure rules](../../../CONTRIBUTING.md#issue-and-pr-closure).

## Release rules
- Branch/release flow: integrate verified work through `development`, then a release PR into `main`; tag `v<version>` on the verified release commit. The tag must match `project.json` exactly (`v0.5.0` for `0.5.0`). Never tag a feature branch or push directly to `main`; an agent tags, merges, or publishes only when the user explicitly requests it.
- Before tagging/publishing, require both a user-facing release note at `docs/releases/v<version>.md` (highlights, fixes, downloads table, known limitations) and an index entry in `docs/releases/README.md`. Do not rely on the workflow's generic fallback body; release gating is being hardened in #460, so verify these artifacts manually until those gates land.
- Verification prerequisite: the release commit must pass every applicable row of the [verification matrix](../../../CONTRIBUTING.md#verification-matrix): Linux build/test/format, sanitizer, and docs checks, plus selftest/visual/benchmark where the release content applies. The cross-platform build matrix (Linux x64, macOS arm64, Windows x64) must be green for gating targets; macOS/Windows are best effort where the issue allows, and any not-run/red lane must be recorded. Do not publish on a red required check.
- Packaging targets are `linux-x64`, `macos-aarch64`, and `windows-x64` only; there is no `linux-aarch64` or `macos-x64` archive. Each archive must include the executable, `assets/`, grammar queries and shared libraries, the Lua runtime (DLL on Windows), `LICENSE`, and `README.md`; SHA-256 checksums are combined into `checksums.txt`.
- Wiki sync: publishing a GitHub Release triggers `.github/workflows/wiki.yml`, which mirrors `docs/guide/*.md` with `scripts/publish-wiki.sh` at the release tag. Ensure `WIKI_TOKEN` is configured by the maintainer (never commit tokens) and dry-run/validate wiki links before release when guide content changed; see [yun-docs-wiki](../yun-docs-wiki/SKILL.md).
- Update issue checklists and the release issue only after notes, index, checks, tag, and artifacts are verified. Normal PRs into `development` still use `Closes #N` only for issues they complete.
- Ownership: `.github/workflows/**`, `.github/ISSUE_TEMPLATE/**`, and `scripts/check-docs*` belong to the release/CI issue (#460). Coordinate workflow changes there; do not edit them from docs/skills issues.

## Required checks
Run the rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) that apply to the release commit; do not invent a separate checklist.
- Build, test (includes version sync), and format.
- Selftest and sanitizer (CI sanitize job parity) for release confidence.
- Visual when release changes UI/screenshots; benchmark to record non-gating numbers when performance is part of the release.
- Docs checks for release notes, `docs/releases/README.md`, links/navigation, and README version references; run `git diff --check`.
- `scripts/publish-wiki.sh` dry-run/link check when wiki content or guide navigation changes (`WIKI_DRY_RUN=1`; requires the wiki clone to exist).
- Confirm the tag matches `project.json`, release notes/index exist, and cross-platform build artifacts/checksums are present before announcing or closing the release issue.

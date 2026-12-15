---
name: yun-issue-triage
description: Use when triaging GitHub issues, reviewing the backlog, labeling, deduplicating, writing bug reports or acceptance criteria, splitting stories/tasks, tracking dependencies, or applying issue/PR closure conventions in Yun. Covers evidence, labels/milestones, template boundaries, and closure keywords.
---

# Yun issue triage

## Scope
- GitHub issues, labels, milestones, projects, sub-issues/blocking links, and PR references for `MiguelCock/yun`.
- Issue templates: `.github/ISSUE_TEMPLATE/story.md`, `bug_report.md`, and `triage.md` (present; do not edit `.github/ISSUE_TEMPLATE/**` from unrelated issues unless scoped).
- Workflow entry points: [CONTRIBUTING.md](../../../CONTRIBUTING.md), [AGENTS.md](../../../AGENTS.md), `start-issue`/`finish-issue` opencode commands, and `.github/workflows/close-linked-issues.yml` (read-only).
- Canonical docs: [branch/PR workflow](../../../CONTRIBUTING.md#branching-model), [issue and PR closure](../../../CONTRIBUTING.md#issue-and-pr-closure), [parallel agents/worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees), [verification matrix](../../../CONTRIBUTING.md#verification-matrix), and [docs/wiki skill](../yun-docs-wiki/SKILL.md).

## Triage workflow
- Search first for duplicates/related issues and PRs; group by area and link related issues. Confirm the report against the current `development`/latest release before accepting it as a bug.
- Use existing repository labels/milestones (inspect with `gh label list`/`gh milestone list`; do not invent labels). Current conventions include `area:*`, `kind:task`/`kind:story`, `size:S/M/L`, `needs:test`, and milestone versions; update labels/milestone/project deliberately.
- Every actionable issue needs context, clear acceptance criteria checkboxes, explicit out-of-scope items, dependencies/blocking links, and a testing/verification section that names the [verification matrix](../../../CONTRIBUTING.md#verification-matrix) rows that apply. Stories describe user-facing outcomes; tasks are scoped units with concrete file/area boundaries.
- Bug reports need enough reproduction evidence: commit/version, build source vs prebuilt archive, OS/arch, exact steps, expected vs actual behavior, logs/screenshots, and `YUN_DEBUG_UI=1` output for Windows/assets issues or F3 timings for slow-window reports (see [troubleshooting](../../../docs/guide/troubleshooting.md)). Never ask for tokens, credentials, or private file contents.
- Split large issues into independent tasks/sub-issues with declared file/path ownership so parallel agents do not collide. Note when an issue depends on another landing first and avoid claiming planned files/workflows exist.
- For implementation/tracking issues: keep the task checklist updated as PRs land; move work through the branch/PR flow. Stop PRs at review unless the user explicitly asks to merge; maintainers squash-merge.

## Closure conventions
- A PR body closes issues with `Closes #N` (or `Fixes #N`/`Resolves #N`) only for issues the PR actually completes. Use `Refs #N` or plain `#N` for related open issues; `close-linked-issues.yml` closes every closing-keyword issue when the PR merges, including into `development`.
- Do not close an issue manually while its PR is open unless it is invalid, duplicate, or superseded; explain why in a comment and link the duplicate/resolution. Leave an issue open if a merged PR only partially addresses it.
- Close epics/parent issues only after all acceptance items and sub-issues are complete and verified. Link implementation PRs and record any follow-up issues for remaining work rather than hiding them in the epic.
- Update the issue labels/status when closing: mark resolved/duplicate/invalid appropriately, reference the fixing PR/commit, and note anything the reporter must verify.

## Required checks
- Issue edits/content: verify referenced issue/PR numbers and links resolve, acceptance criteria are testable, labels/milestones exist, and no secrets/credentials are included. Keep deferred follow-ups explicit (consistent overlay enter/exit animation under #443; remaining core file size targets under #444) rather than implying they have shipped.
- Issues that prescribe code/doc changes: identify the applicable [verification matrix](../../../CONTRIBUTING.md#verification-matrix) rows (build/test/format/selftest/sanitizer/visual/benchmark/docs checks) so implementers know the bar.
- If a triage change edits docs/process files, run `scripts/check-docs.sh` (and `--release <tag>` for release notes) and `git diff --check`; if it edits code, follow the full matrix. Do not edit workflow/template/check-docs files owned by release/CI work from unrelated issues.
- When closing via PR, confirm the closing keyword is present and the PR is merged/merged by maintainer; use comments for manual triage closures.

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

## Planning to issues
- Start from an approved plan/discussion, not a raw idea: verify current behavior against up-to-date `development`/latest release, search open and closed issues/PRs, and confirm the user-visible problem before drafting.
- Every draft issue needs problem/context, proposed behavior/constraints, testable acceptance criteria, explicit out-of-scope items, dependencies/blockers, planned ownership/paths, and verification-matrix rows. Use the Story/Task/Bug templates; keep expected files clearly marked as planned.
- Show drafts (title/body/labels/milestone/links) for maintainer approval before creating or bulk-editing issues. Use `.opencode/command/plan-issues.md` for this loop.
- Current backlog conventions: use existing `area:*`/`kind:*`/`size:*`/`needs:*` labels (`area:ai` covers AI panel/session/ACP work), assign `Future` milestone for unprioritized work unless a release milestone is agreed, and add new scoped items to the `YunIDE` project board with `Status: Todo`. Close stale completed milestones and dedupe overlapping issues without inventing labels.
- Split large plans into independent testable issues with non-overlapping ownership and explicit dependencies; do not claim unimplemented files/workflows/checks exist.

## Closure conventions
- A PR body closes issues with `Closes #N` (or `Fixes #N`/`Resolves #N`) only for issues the PR actually completes. Use `Refs #N` or plain `#N` for related open issues; `close-linked-issues.yml` closes every closing-keyword issue when the PR merges, including into `development`.
- Do not close an issue manually while its PR is open unless it is invalid, duplicate, or superseded; explain why in a comment and link the duplicate/resolution. Leave an issue open if a merged PR only partially addresses it.
- Close epics/parent issues only after all acceptance items and sub-issues are complete and verified. Link implementation PRs and record any follow-up issues for remaining work rather than hiding them in the epic.
- Update the issue labels/status when closing: mark resolved/duplicate/invalid appropriately, reference the fixing PR/commit/release, and note anything the reporter must verify. When closing a feature issue whose core shipped, record concrete shipped evidence and file/link a scoped follow-up for any real remaining acceptance gaps instead of silently dropping them.
- When a merged PR closes an issue, clean up the branch/worktree too: delete the merged branch (`gh pr merge --delete-branch`, or `git push origin --delete <branch>`/`git branch -d <branch>`) and remove any dedicated worktree; never delete an unmerged branch without coordination.

## Required checks
- Issue edits/content: verify referenced issue/PR numbers and links resolve, acceptance criteria are testable, labels/milestones exist, and no secrets/credentials are included. Keep deferred follow-ups explicit (consistent overlay enter/exit animation under #443; remaining core file size targets under #444) rather than implying they have shipped.
- Issues that prescribe code/doc changes: identify the applicable [verification matrix](../../../CONTRIBUTING.md#verification-matrix) rows (build/test/format/selftest/sanitizer/visual/benchmark/docs checks) so implementers know the bar.
- If a triage change edits docs/process files, run `scripts/check-docs.sh` (and `--release <tag>` for release notes) and `git diff --check`; if it edits code, follow the full matrix. Do not edit workflow/template/check-docs files owned by release/CI work from unrelated issues.
- When closing via PR, confirm the closing keyword is present and the PR is merged/merged by maintainer; use comments for manual triage closures.

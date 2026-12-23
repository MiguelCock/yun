---
description: Turn an approved plan or discussion into deduplicated, well-scoped GitHub issues
agent: build
---
Turn the approved plan/discussion in `$ARGUMENTS` (or the current conversation context) into GitHub issues. Do not modify repository code or open a PR as part of this command.

Steps:
1. Inspect current `development`/latest release and search existing open and closed issues/PRs for duplicates or superseded work (`gh issue list --state all --search ...`). Confirm current behavior against code/docs/tests where relevant.
2. Draft each issue using the Story/Task/Bug template fields in `.github/ISSUE_TEMPLATE/`: problem/context, proposed behavior and constraints, testable acceptance criteria, explicit out-of-scope items, dependencies/blockers, planned ownership/paths, and the applicable rows of the [verification matrix](../../CONTRIBUTING.md#verification-matrix). Mark planned paths as planned and never claim unimplemented files/workflows exist.
3. Choose existing labels (`area:*`, `kind:*`, `size:*`, `needs:*`), a milestone (`Future` for unprioritized backlog unless the maintainer chooses a release milestone), and project placement (`YunIDE` project as `Todo` when requested). Split large plans into independently testable issues with non-overlapping ownership; link duplicates instead of creating near-duplicates.
4. Present the complete draft list (title, labels, milestone, dependencies, body summary) to the maintainer and wait for explicit approval before creating, editing, closing, or relabeling anything.
5. After approval: create issues with `gh issue create --body-file ...` (or update approved existing issues), verify every referenced issue/PR/label/milestone resolves, add new issues to the project board if requested, and report issue numbers/URLs plus the recommended `start-issue` order.
6. Do not close issues manually while their PR is open; record closure evidence (PR/commit/release) for triage closures and keep follow-ups linked.

Follow [CONTRIBUTING.md](../../CONTRIBUTING.md#planning-to-issues) and the `yun-issue-triage` skill.

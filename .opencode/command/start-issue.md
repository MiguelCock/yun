---
description: Create a feature branch for a GitHub issue and restate its acceptance criteria
agent: build
---
Create a feature branch for issue $ARGUMENTS.

Steps:
1. Start from an up-to-date `development` (fetch/update `origin/development` first) and use a dedicated git worktree for this issue (one issue, branch, and worktree; use absolute paths and never edit the primary checkout or another agent's worktree). Example: `git worktree add <path> -b $ARGUMENTS-<slug> origin/development`. Only use `git checkout -b` if this checkout is already the issue's dedicated worktree.
2. Read the issue (`gh issue view $ARGUMENTS`) and derive a short kebab-case slug from its title. Restate the problem, acceptance criteria, out-of-scope items, dependencies, planned ownership/paths, and verification-matrix rows; call out ambiguities before editing.
3. Confirm path ownership and dependencies before editing; do not touch paths owned by another issue/agent.
4. Report the branch/worktree and restate the issue's acceptance criteria, task list, and the applicable rows of the [verification matrix](../../CONTRIBUTING.md#verification-matrix). When the issue is closed by the merged PR, delete the merged branch and remove the dedicated worktree as part of cleanup.

Follow the planning/issue, branch/PR, worktree ownership, and closure conventions in [CONTRIBUTING.md](../../CONTRIBUTING.md) and keep the issue checklist current as work lands.

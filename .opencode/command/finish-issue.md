---
description: Verify, commit, push, and open a pull request for the current issue branch
agent: build
---
Finish the current issue branch. Argument: $ARGUMENTS, formatted as an issue-prefixed summary (e.g. `1 canvas foundation: camera + adaptive grid`).

Steps:
1. Run the applicable rows in the canonical verification matrix ([CONTRIBUTING.md](../../CONTRIBUTING.md#verification-matrix)): build, test, and format for C3 changes; selftest for app/draw/UI or move-only paths; sanitizer for memory/lifecycle/threading changes; visual (`scripts/visual-check.sh` with manifest/semantic/Linux golden comparison plus manual screenshot review; use `--update-golden` only after intentional changes and review them) for app/draw/UI changes; benchmark (`scripts/benchmark.sh` O2 micro/render, or direct `c3c benchmark`/render flags; CI uploads non-gating `benchmark-results`) for frame/perf changes; docs checks (`scripts/check-docs.sh`, add `--release <tag>` for release notes) and `git diff --check` for docs/process changes. Fix failures and format with `c3fmt --in-place`.
2. Inspect `git status --short` and stage only the intended files from this issue worktree; never commit generated artifacts or unrelated changes. Commit with message `#<issue> <summary>`.
3. `git push -u origin HEAD`.
4. Update the issue checklist with what landed and file follow-up issues for out-of-scope gaps instead of expanding this PR. Open a PR into `development` using the repo template, linking `Closes #<issue>` only for issues the PR completes (use `Refs #<issue>` for related open issues):
   `gh pr create --base development --title "#<issue> <summary>" --body-file <filled template>`
5. Report the PR URL and stop. **Do not merge the PR** — the maintainer reviews every PR before merging, and an independent verifier checks the work per [parallel agents and worktrees](../../CONTRIBUTING.md#parallel-agents-and-worktrees). When the PR is merged and the linked issue closes, delete the merged branch and remove its dedicated worktree (`gh pr merge --delete-branch`, or `git push origin --delete <branch>` / `git branch -d <branch>` / `git worktree remove <path>`); never delete an unmerged branch without coordination.

Follow the branch/PR, verification, move-only refactor, and closure conventions in [CONTRIBUTING.md](../../CONTRIBUTING.md).

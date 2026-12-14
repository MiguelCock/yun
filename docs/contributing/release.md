# Release and wiki process

## Release checklist

1. Bump the version in `project.json` and `yun::version.APP_VERSION`; the
   version-sync test must pass.
2. Add `docs/releases/vX.Y.Z.md` with the release highlights, downloads table,
   and known limitations.
3. Add the release link to `docs/releases/README.md` (for example
   `- [vX.Y.Z](vX.Y.Z.md)`).
4. Run the local checks:
   ```sh
   scripts/check-docs.sh
   c3c build
   c3c test
   c3fmt --check $(git ls-files '*.c3')
   ```
5. Tag the verified commit and push the tag:
   ```sh
   git tag vX.Y.Z
   git push origin vX.Y.Z
   ```

## Release workflow gates

`.github/workflows/release.yml` runs `build`, `verify (linux-x64)`, and
`publish` on `v*` tags:

- `verify (linux-x64)` runs the documentation check, tree-sitter grammar/ABI
  checks, `c3c build`, `c3c test`, and `c3fmt --check` on Linux.
- `build` produces the Linux x64, macOS arm64, and Windows x64 archives with
  SHA-256 checksums using a `fail-fast: false` matrix.
- `publish` depends on both `build` and `verify`. It fails if the tag does not
  match `project.json`, if `docs/releases/<tag>.md` is missing, or if
  `docs/releases/README.md` does not link the release notes. The release body is
  always copied from the versioned note; no generic fallback is generated.

Linux is the gating verification platform. macOS and Windows are build/package
targets only (no tests or format checks), run with `fail-fast: false`, and are
best effort on tag releases (`continue-on-error` for non-Linux targets on tags).
Current branch protection requires `build-test`, `build (linux-x64)`,
`build (macos-aarch64)`, and `build (windows-x64)` on PRs, so the release matrix
stays on `pull_request` to preserve those check names; the tag-only
`continue-on-error` expression does not affect PR checks.
Branch pushes (`push: branches`) are intentionally not triggers in
`release.yml` because PR runs already gate merges; keeping only `v*` tag pushes
separates publishing from development branch builds and avoids duplicate matrix
runs.

## Documentation check

`scripts/check-docs.sh` is a gating job in `.github/workflows/ci.yml` and also
runs in the release verification job. It checks:

- local Markdown links and heading anchors resolve;
- every guide/reference page under `docs/` is listed in `docs/README.md`;
- every `docs/releases/*.md` note is listed in `docs/releases/README.md`;
- `--release <tag>` additionally requires `docs/releases/<tag>.md` and its
  index link for tag publishing.

## Wiki sync

The wiki mirrors `docs/guide/` and is published by
`.github/workflows/wiki.yml` through `scripts/publish-wiki.sh`.

### Required secret: `WIKI_TOKEN`

Configure a repository secret named `WIKI_TOKEN` before the first release or
manual wiki sync:

1. Create a token that can push to `https://github.com/MiguelCock/yun.wiki.git`
   (a classic PAT with `repo` scope, or a fine-grained token with read/write
   repository contents access).
2. In the repository, open **Settings → Secrets and variables → Actions → New
   repository secret**, name it `WIKI_TOKEN`, and save the token value.
3. GitHub creates the wiki git repository only after the first page exists. If
   the wiki has never been initialized, open
   `https://github.com/MiguelCock/yun/wiki`, create a first page (title `Home`),
   and save it before syncing.

The workflow fails early with an explicit error when `WIKI_TOKEN` is missing.

### Running a sync

- Automatic: publishing a GitHub Release triggers `.github/workflows/wiki.yml`
  for the released tag.
- Manual: **Actions → Wiki → Run workflow** and optionally set `ref` (defaults
  to `main`).
- Dry run locally: `WIKI_DRY_RUN=1 scripts/publish-wiki.sh MiguelCock/yun <ref>`
  shows the pending diff without pushing.
- Local sync: `WIKI_TOKEN=<token> scripts/publish-wiki.sh MiguelCock/yun <ref>`.

The sync copies `docs/guide/*.md`, removes stale top-level wiki pages,
regenerates `Home.md` and `_Sidebar.md`, and rewrites guide links and images to
the pinned `ref`.

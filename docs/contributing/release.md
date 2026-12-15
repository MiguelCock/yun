# Release and wiki process

## Release checklist

1. Bump the version in `project.json` and `yun::version.APP_VERSION`; the
   version-sync test must pass.
2. Add `docs/releases/vX.Y.Z.md` with the release highlights, downloads table
   (core archive plus optional `-grammars` pack per platform), install notes
   (including `grammars/` extraction), verification summary, and known
   limitations/deferrals.
3. Add the release link to `docs/releases/README.md` (for example
   `- [vX.Y.Z](vX.Y.Z.md)`).
4. Run the local checks and applicable [verification matrix](../../CONTRIBUTING.md#verification-matrix)
   rows for release confidence:
   ```sh
   scripts/check-docs.sh --release vX.Y.Z
   c3c build
   c3c test
   c3fmt --check $(git ls-files '*.c3')
   ```
   Also confirm sanitizer (`c3c test --sanitize=address`), selftest, Linux visual
   goldens (`scripts/visual-check.sh`), and non-gating O2 benchmarks
   (`scripts/benchmark.sh`) are green for the release commit where applicable.
5. Tag the verified commit and push the tag:
   ```sh
   git tag vX.Y.Z
   git push origin vX.Y.Z
   ```

## Release workflow gates

`.github/workflows/release.yml` runs `build`, `verify (linux-x64)`, and
`publish` on `v*` tags:

- `verify (linux-x64)` runs the documentation check (`scripts/check-docs.sh`),
  tree-sitter grammar/ABI checks, `c3c build`, `c3c test`, and `c3fmt --check`
  on Linux. It does not run sanitize, selftest, visual, or benchmark; those are
  CI PR jobs (`sanitize`, `visual`, `benchmark`) and should be green for the
  release commit.
- `build` produces stripped core archives and separate optional grammar packs
  for Linux x64, macOS arm64, and Windows x64, with a SHA-256 checksum per
  archive, using a `fail-fast: false` matrix. Each core archive contains the
  executable, `assets/`, `lib/tree_sitter_*.c3l/queries/`, `LICENSE`,
  `README.md`, and the Lua runtime DLL on Windows. The matching
  `yun-<version>-<target>-grammars` archive contains the grammar shared
  libraries in a top-level `grammars/` directory.
- `publish` depends on both `build` and `verify`. It fails if the tag does not
  match `project.json`, if `docs/releases/<tag>.md` is missing, or if
  `docs/releases/README.md` does not link the release notes. It combines the
  core and grammar checksum files into `checksums.txt` and attaches both archive
  sets plus `checksums.txt` to the release. The release body is always copied
  from the versioned note; no generic fallback is generated.

## Packaging and weight targets

- Release executables are stripped during staging: `strip --strip-unneeded` on
  Linux, `strip -x -S` on macOS, and a best-effort `strip --strip-debug` on
  Windows when `strip` is available. Grammar shared libraries in the optional
  pack are stripped with the same tooling where supported.
- Keep the core raw install at most 35 MiB and the compressed core archive at
  most 10 MiB. Tree-sitter grammar shared libraries are excluded from the core
  archive and shipped as separate optional
  `yun-<version>-<target>-grammars.tar.gz` / `.zip` packs.
- Extract the grammar pack's `grammars/` directory next to the executable, or
  set `YUN_GRAMMAR_DIR` to point at it. Syntax queries remain in the core archive
  under `lib/tree_sitter_<name>.c3l/queries/`, which `yun::highlight` resolves
  relative to the executable directory, so they are found when the grammar pack
  is placed in `<exe dir>/grammars/`.
- A local Linux x64 packaging simulation (issue #445, not a published artifact)
  measured a 3.75 MiB raw core install / 1.56 MiB compressed core archive and a
  68.39 MiB raw / 6.37 MiB compressed optional grammar pack. Published archive
  sizes and hashes are produced by `release.yml` and listed in `checksums.txt`.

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
runs in the release verification and publish jobs. It checks:

- local Markdown links and heading anchors resolve;
- every guide/reference page under `docs/` is listed in `docs/README.md`;
- every `docs/releases/*.md` note is listed in `docs/releases/README.md`;
- `--release <tag>` additionally requires `docs/releases/<tag>.md` and its
  index link for tag publishing.

## CI jobs beyond release verification

PR CI (`.github/workflows/ci.yml`) also runs the `sanitize` job
(`c3c test --sanitize=address`, `c3c build --sanitize=address`, and headless
`--selftest` smoke), the `visual` job (Xvfb + Mesa software GL, c3c 0.8.7,
`scripts/visual-check.sh .yun/visual-out` comparing 32 deterministic states
against `test/visual/golden/linux-x64/`), and the `benchmark` job (O2 micro and
software-GL render via `scripts/benchmark.sh`, uploading `benchmark-results`
retained 14 days; build/runtime/missing-result errors fail, numeric timings are
non-gating). Keep these green for the release commit; see
[benchmarking and CI trends](benchmarking.md) and the
[visual review skill](../../.opencode/skills/yun-visual-review/SKILL.md).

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

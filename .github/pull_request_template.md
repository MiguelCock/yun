## Issue
Closes #

## Changes
-

## Verification
Follow the canonical [verification matrix](../CONTRIBUTING.md#verification-matrix) and check only rows run on this tree. If a check could not run, explain why in Notes.
- [ ] `c3c build` — clean, no `no-unused` warnings
- [ ] `c3c test` — passes
- [ ] `c3fmt --check $(git ls-files '*.c3')` — clean
- [ ] `python3 scripts/check-file-sizes.py` — clean, or baseline lowered only after intentional splits
- [ ] Selftest (`c3c run -- --selftest`) — app shell/startup/frame/input/overlay/draw or move-only changes
- [ ] Sanitizer (address-sanitizer test/build/smoke) — memory/lifecycle/threading changes or CI parity
- [ ] Visual (`scripts/visual-check.sh` with manifest/semantic/golden comparison + manual screenshot review) — app/draw/UI changes; update Linux baselines with `--update-golden` only after intentional visual changes
- [ ] Benchmark (`c3c benchmark` and/or render `--benchmark`) — frame/update/perf changes
- [ ] Docs checks (`scripts/check-docs.sh`; add `--release <tag>` for release notes; plus manual link/path review) — docs/process/release/wiki changes
- [ ] Not-applicable checks explained in Notes
- [ ] Submodules initialized if needed (`git submodule update --init --recursive`)

## Notes
-

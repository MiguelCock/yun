---
name: yun-visual-review
description: Use when changing or reviewing rendered UI, visual-suite states, screenshots/GIFs, or when a UI or draw change needs visual verification in Yun. Covers what scripts/visual-check.sh actually checks, fixture and state coverage, deterministic capture, manual screenshot review, and docs/demo media.
---

# Yun visual review

## Scope
- Harness: `--visual-suite=<dir>`, `VISUAL_STATE_NAMES`, and `visual_suite_*` in `src/main.c3`; fixture setup and expected-state list in `scripts/visual-check.sh`; captures default to `.yun/visual-out`.
- Media and docs: `docs/screenshots/`, `docs/guide/demos.md`, user-guide images, and README images/GIFs.
- Canonical docs: [verification matrix](../../../CONTRIBUTING.md#verification-matrix), [app shell skill](../yun-app-shell/SKILL.md), [UI components skill](../yun-ui-components/SKILL.md), [canvas guide](../../../docs/guide/canvas.md), [skins guide](../../../docs/guide/skins.md), and [docs/wiki skill](../yun-docs-wiki/SKILL.md).

## What the gate actually checks
- `scripts/visual-check.sh` builds `yun`, creates a temporary fixture project, runs `build/yun <fixture> --visual-suite=<out>`, and asserts that every expected visual state exists as a non-empty, valid PNG with positive dimensions.
- It does **not** compare pixels against golden images, detect stale output (it does not clear an existing output directory), or judge visual quality. Golden/perceptual comparison and determinism work is tracked in #441; do not claim it exists until it lands.
- Treat the script as a coverage/smoke gate: remove stale output (or pass a fresh output directory) before running, then manually inspect the images. On headless Linux prefix with `xvfb-run -a` and set `LIBGL_ALWAYS_SOFTWARE=1`.

## Visual state rules
- Add or update a state in `VISUAL_STATE_NAMES` and the `expected` list in `scripts/visual-check.sh` for new overlays, panels, modes, or layout surfaces.
- Keep `VISUAL_STATE_NAMES` and the script's expected list in sync. Use the fixture data and setup needed to exercise the state; initialize and reset state so captures do not leak between states.
- Captures should be deterministic: fixed fixture content, window size, DPI, and frame progression; avoid network, real home config, host git state, or wall-clock timing dependencies.
- Visual checks are Linux-first; macOS/Windows captures are best effort unless the issue says otherwise.
- When adding/updating demo media, capture from the current app and update all references in `docs/guide/demos.md` and user docs. Do not claim visuals show behavior that is not implemented.

## Manual review checklist
- Inspect all captured PNGs, especially every changed state, at full size. Record which states were reviewed in the PR.
- Check clipping, overlap, off-by-one layout, truncation, missing glyphs/icons, and text legibility/contrast over themes and skins.
- Check hover/focus/pressed/selected/disabled/empty/loading/error states where applicable, keyboard focus, tooltips/shortcut hints, and scrollbars.
- Check DPI-scaled rendering, panel/overlay z-order, backdrop dimming, and skin wallpaper scope (selected vs all).
- Compare against the previous capture or expected behavior when changing draw order/layout; report any intentional visual change in the PR.

## Required checks
Run the rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) that apply.
- Build, test, and format for C3/harness changes.
- Selftest for app shell, startup/teardown, frame loop, input, overlay, or draw changes.
- Visual: `scripts/visual-check.sh` with a fresh output directory plus manual screenshot review for any app/draw/UI change.
- Sanitizer when harness or UI ownership/lifetime/cleanup changes.
- Benchmark when frame/draw performance could change.
- Docs checks for media/docs/navigation changes; run `git diff --check` before committing.
- Report what the script verified (PNG coverage/dimensions) versus what you inspected manually.

## Ownership
- Work in your issue worktree and do not edit another agent's worktree or the primary checkout; see [CONTRIBUTING.md#parallel-agents-and-worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees). Workflow and docs-check scripts are owned by #460.

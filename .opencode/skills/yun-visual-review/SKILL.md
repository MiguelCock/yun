---
name: yun-visual-review
description: Use when changing or reviewing rendered UI, visual-suite states, screenshots/GIFs, or when a UI or draw change needs visual verification in Yun. Covers what scripts/visual-check.sh actually checks, fixture and state coverage, deterministic capture, golden/perceptual comparison, baseline updates, manual screenshot review, and docs/demo media.
---

# Yun visual review

## Scope
- Harness: `--visual-suite=<dir>`, `VISUAL_STATE_NAMES`, and `visual_suite_*` in `src/app/visual_suite*.c3`; fixture setup, validation, and golden orchestration in `scripts/visual-check.sh`; comparison/update tooling in `scripts/visual-compare.py`; Linux goldens under `test/visual/golden/linux-x64/`; captures default to `.yun/visual-out`.
- Combination matrix: `scripts/ui-matrix.sh <out-dir> [--no-build] [--ui-matrix-surface=canvas|settings|palette] [--ui-matrix-preset=...] [--ui-matrix-theme=...] [--ui-matrix-card=...] [--ui-matrix-folder=...] [--ui-matrix-zoom=far|close]` drives `--ui-matrix=<dir>` (`src/app/ui_matrix.c3`) over the dense fixture with long names and multi-digit counts. Canvas captures cover preset x card style x folder style x theme x zoom; `settings`/`palette` cover preset x theme. Output names follow `canvas__<preset>__<card>__<folder>__<theme>__<zoom>.png` and `settings__<preset>__<theme>.png` with a `manifest.json`. Use targeted filters while iterating and the full canvas matrix for UI consistency audits; matrix captures are review artifacts, not committed goldens.
- Media and docs: `docs/screenshots/`, `docs/guide/demos.md`, user-guide images, and README images/GIFs.
- Canonical docs: [verification matrix](../../../CONTRIBUTING.md#verification-matrix), [app shell skill](../yun-app-shell/SKILL.md), [UI components skill](../yun-ui-components/SKILL.md), [UI design review skill](../yun-ui-design/SKILL.md), [canvas guide](../../../docs/guide/canvas.md), [skins guide](../../../docs/guide/skins.md), and [docs/wiki skill](../yun-docs-wiki/SKILL.md).

## What the gate actually checks
- `scripts/visual-check.sh [out-dir]` builds `yun`, creates a fresh deterministic fixture project (`visual-fixture` basename, clean HOME/XDG config, `git` branch `main`, fixed files/images), runs `build/yun <fixture> --visual-suite=<out>`, and validates the emitted manifest and PNG headers/dimensions.
- The visual suite clears stale output files before capture, writes `manifest.json` with the expected state list and fixed window/dt metadata, captures 73 states after fixed frame stepping plus readiness conditions, and writes per-state semantic snapshots to `snapshots/<state>.json`; `ai-ghost` (index 53) uses an in-process fake HTTP transport/config and captures ghost text plus `ai_ghost` snapshot fields (`visible`, `text`, `cursor`), while `ai-chat-streaming`/`ai-permission`/`ai-diff-preview` (indices 54-56) capture the #548 docked panel, permission card, and diff preview, and `ai-slash-menu`/`ai-context-menu`/`ai-focus-resize` (indices 57-59) capture #580 slash autocomplete, panel context menus, and focus-mode panel inset, `ai-model-picker` (index 60) captures the searchable ACP model chooser, `ai-rich-transcript` (index 61) captures rich Markdown/ANSI/code/diff transcript formatting, and `color-tags`/`explorer`/`folded-code`/`arrows-overlay` (indices 62-65) capture preset card/folder color tags, the docked Explorer tree, a collapsed code fold placeholder/gutter marker, and a selected card's related arrow drawn above a neighboring card with the connected card outlined; `theme-dropdown` (index 66) captures the Appearance theme dropdown with preview swatches, `far-zoom-icons` (index 67) captures hidden far-zoom card labels with large square language icons (70% of the shortest body side) centered in the card body, and `editing-ring-clip` (index 68) captures a connected ring clipped against the active editing card; `update-notice` (index 69) captures the dismissible update-available notice with semantic `update_notice` fields (`visible`, `version`), `ai-resume-chooser` (index 70) captures the ACP resume chooser with persisted session rows and restored connection status, `ai-transcript-selection` (index 71) captures selected transcript text, and #676 `ai-transcript-selection-light` (index 72) captures selected transcript text in the light theme. Every state includes the `ai_panel` object (`slash_open`, `chooser_open`, `context_menu_open`, `renaming`, `model`, `variant` as well as open/sessions/entries/streaming/permission/proposal/diff fields), `overlays.ai_panel`, and `features` (`explorer_open`, `colored_cards`, `colored_folders`, `folded_ranges`).
- `scripts/visual-compare.py compare` then checks the capture against `test/visual/golden/linux-x64/`: missing/unexpected states/files, manifest mismatches, PNG decode and dimension mismatches, per-pixel channel tolerance/max differing-pixel ratio, and semantic snapshot mismatches.
- Default comparison thresholds are `--channel-tolerance 3` and `--max-diff-ratio 0.001` (0.1% of pixels). Goldens are Linux-first and generated from deterministic software-GL captures (`LIBGL_ALWAYS_SOFTWARE=1`); cross-GPU/driver differences are out of scope, and manual screenshot review is still required for UI changes.
- CI's `visual` job installs Xvfb + Mesa software GL (`libgl1-mesa-dri`), pins c3c 0.8.7, builds grammars/Lua, and runs `LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a scripts/visual-check.sh .yun/visual-out`. Matching the same compiler/GL stack locally is the best way to reproduce failures.
- macOS/Windows golden coverage is best effort; do not treat Linux goldens as portable across renderers. The suite disables animations for deterministic capture; consistent overlay enter/exit animation remains a deferred follow-up under #443.

## Golden workflow
- Normal check: `scripts/visual-check.sh [out-dir]` (headless Linux: `LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a scripts/visual-check.sh`). It clears `out-dir`, captures all states, and fails on golden mismatches.
- Update Linux baselines after an intentional visual change: `LIBGL_ALWAYS_SOFTWARE=1 scripts/visual-check.sh --update-golden` (or inside Xvfb). Inspect every updated PNG and snapshot under `test/visual/golden/linux-x64/` before committing; include the reviewed states and intentional visual changes in the PR.
- Generate baselines only on Linux with software GL; do not commit captures from macOS/Windows/hardware GPUs into the Linux golden directory. The compare script is self-contained Python 3 (zlib/struct PNG decoder) and does not require ImageMagick.
- To tune a documented review or investigate a drift, run `python3 scripts/visual-compare.py compare --golden test/visual/golden/linux-x64 --actual <out-dir>` directly; pass `--channel-tolerance`/`--max-diff-ratio` only when intentionally documenting tolerance changes.

## Visual state rules
- Add or update a state in `VISUAL_STATE_NAMES` (`src/app/visual_suite.c3`) and the `expected` list in `scripts/visual-check.sh` for new overlays, panels, modes, or layout surfaces.
- Keep `VISUAL_STATE_NAMES`, the manifest list, and the script's expected list in sync. Use the fixture data and setup needed to exercise the state; initialize and reset state between captures so notifications, console/Vim settings, skin surfaces, topbar state, and overlays do not leak.
- Captures must stay deterministic: fixed window size/DPI, fixed dt/frame stepping, disabled animations/canvas smoothing/caret blink for the harness, no host config, network, real home config, host git state, or wall-clock-dependent waits. Readiness conditions should assert the state actually finished loading/scanning before the fixed settle frames; state setup/capture failures must exit non-zero. `@frame_prepare` starts a parked `ui::interaction` frame for visual-suite/ui-matrix modes (#675), so migrated surfaces ignore physical pointer hover; new pointer-dependent UI must use that context and keep the parked-pointer behavior.
- Semantic snapshots (`snapshots/<state>.json`) record name/index/UI mode/topbar/card counts/selection/overlay flags/theme/skin metadata for assertions; update goldens when intentional snapshot fields change.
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
- Visual: `scripts/visual-check.sh` with golden comparison plus manual screenshot review for any app/draw/UI change.
- Sanitizer when harness or UI ownership/lifetime/cleanup changes.
- Benchmark when frame/draw performance could change.
- Docs checks for media/docs/navigation changes; run `git diff --check` before committing.
- Report what the script verified (PNG/manifest/golden comparison) versus what you inspected manually.

## Ownership
- Work in your issue worktree and do not edit another agent's worktree or the primary checkout; see [CONTRIBUTING.md#parallel-agents-and-worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees). Release/CI workflow and docs-check scripts are owned by release/CI work; coordinate instead of editing them from unrelated issues.

---
name: yun-ui-components
description: Use when adding, changing, or reviewing shared UI components, panels, overlays, settings/keymap controls, themes, skins, icons, fonts, or interaction states in Yun. Covers design tokens, ownership, hit-testing, focus/keyboard behavior, DPI/text layout, and visual verification.
---

# Yun UI components

## Scope
- Shared widgets and tokens: `src/ui.c3`, `src/theme.c3`, `src/skin.c3`, `src/fonts.c3`, `src/icons.c3`.
- Chrome and overlay UI: `src/topbar.c3`, `src/palette.c3`, `src/menu.c3`, `src/context.c3`, `src/prompt.c3`, `src/notify.c3`, `src/minimap.c3`, `src/browser.c3`, `src/image_picker.c3`, `src/settings.c3`, `src/settings_panel.c3`, `src/connections.c3`, `src/connection_details.c3`, `src/findbar.c3`, `src/console/panel.c3`, `src/git/panel.c3`, and overlay wiring in `src/main.c3`.
- Canonical docs: [settings guide](../../../docs/guide/settings.md), [skins guide](../../../docs/guide/skins.md), [skins reference](../../../docs/skin.md), [canvas guide](../../../docs/guide/canvas.md), [app shell skill](../yun-app-shell/SKILL.md), [development skill](../yun-development/SKILL.md), [visual review skill](../yun-visual-review/SKILL.md), and the [verification matrix](../../../CONTRIBUTING.md#verification-matrix).

## Component rules
- Reuse the shared widgets, theme colors, skin surfaces, fonts, icon helpers, text measurement, and scrollbar/tooltip/button patterns in `yun::ui` and related modules. Do not add one-off colors, metrics, hit boxes, or draw primitives when a shared token/helper exists.
- Draw order and hit-testing must agree: use the same rects/scales/clipping for layout, drawing, and input. Respect DPI scaling, canvas camera transforms, and scroll offsets.
- Keep one owner for each prefix/state. Use explicit allocators and `init`/`destroy` lifetimes with `defer` cleanup; do not store per-frame scalars in `App` (see [yun-app-shell](../yun-app-shell/SKILL.md)).
- Handle the full interaction state set consistently: normal, hover, pressed, focused, selected, disabled, empty/loading, and error. Provide keyboard navigation, visible focus, `Esc`/`Enter` behavior, and tooltips/shortcut hints where the surrounding UI does.
- Clip and truncate text so panels and cards stay legible at scaled sizes. Keep contrast and readability over skins/wallpapers; use the skin scrim/surface base rather than drawing directly over arbitrary backgrounds.
- Respect reduced-motion settings and avoid per-frame layout/allocation churn in HUD and overlay paths.
- Settings and commands: use layered config from `yun::config` and apply through `apply_settings` at startup, each frame, and after project open. Keep serialization/defaults/validation in sync, bind shortcuts through `yun::keymap`/`yun::commands` rather than hardcoded chords, and update command metadata/tooltips when shortcuts change.
- For new overlays, follow the overlay wiring checklist in [yun-app-shell](../yun-app-shell/SKILL.md): stable `App` owner field, init/defer destroy, close in `close_overlays`, exclusive input chain with `poll_global` when not consumed, draw in the single drawing block, command/palette/context entries, tests, and a visual state.
- Add or update a state in `VISUAL_STATE_NAMES` (`src/app/visual_suite.c3`) and the expected list in `scripts/visual-check.sh` for new panels/overlays/modes; update Linux goldens with `scripts/visual-check.sh --update-golden` after intentional changes and review screenshots manually per [yun-visual-review](../yun-visual-review/SKILL.md).
- Update `test/**` coverage for layout, hit-testing, settings, and state transitions, and update the relevant user guide/reference when behavior, keys, or settings change.

## Required checks
Run the rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) that apply; do not substitute a shorter list.
- Always for C3 changes: build, test, format.
- App/draw/UI changes: selftest and visual (`scripts/visual-check.sh` with a fresh output directory; on headless Linux use `xvfb-run -a` and `LIBGL_ALWAYS_SOFTWARE=1`), then inspect the captured screenshots manually.
- Sanitizer when ownership, lifetimes, cleanup, or threading are touched.
- Docs checks when docs, shortcuts, settings, skins, or navigation change; run `git diff --check` before committing.
- State any gate that could not run in the PR instead of checking it off.

## Ownership
- Another issue/agent owns `.github/workflows/**`, `.github/ISSUE_TEMPLATE/**`, and `scripts/check-docs*` (#460); point to them instead of editing them. Work in your own issue worktree per [CONTRIBUTING.md#parallel-agents-and-worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees).

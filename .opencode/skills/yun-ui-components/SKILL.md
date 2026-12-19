---
name: yun-ui-components
description: Use when adding, changing, or reviewing shared UI components, panels, overlays, settings/keymap controls, themes, skins, icons, fonts, or interaction states in Yun. Covers design tokens, ownership, hit-testing, focus/keyboard behavior, DPI/text layout, and visual verification.
---

# Yun UI components

## Scope
- Shared widgets and tokens: `src/ui/{ui,text,controls,layout}.c3` (`ui.c3` base helpers/control states/surface pipeline/motion, `text.c3` UTF-8/caret/text measurement/elision, `controls.c3` buttons/text fields/list rows/chips, `layout.c3` panels/headers/footers/sections/popovers/scroll lists), `src/theme.c3` semantic tokens, `src/skin/{skin,model,assets,draw,budget}.c3`, `src/fonts.c3`, `src/icons.c3`.
- Chrome and overlay UI: `src/topbar.c3`, `src/palette.c3`, `src/menu.c3`, `src/context.c3`, `src/prompt.c3`, `src/notify.c3`, `src/minimap.c3`, `src/browser.c3`, `src/image_picker.c3`, `src/settings/{specs,settings,io}.c3`, `src/settings_panel/{settings_panel,draw}.c3`, `src/connections.c3`, `src/connection_details.c3`, `src/findbar.c3`, `src/console/{panel,panel_selection,panel_find,panel_input,panel_terminal,panel_mouse,panel_draw}.c3`, `src/git/panel.c3` plus `src/git/panel_draw.c3`, and overlay wiring in `src/main.c3` plus `src/app/{commands,navigation,settings,visual_suite,ui_matrix,input_script}.c3`.
- Canonical docs: [settings guide](../../../docs/guide/settings.md), [skins guide](../../../docs/guide/skins.md), [skins reference](../../../docs/skin.md), [canvas guide](../../../docs/guide/canvas.md), [app shell skill](../yun-app-shell/SKILL.md), [development skill](../yun-development/SKILL.md), [design review skill](../yun-ui-design/SKILL.md), [visual review skill](../yun-visual-review/SKILL.md), and the [verification matrix](../../../CONTRIBUTING.md#verification-matrix).

## Component rules
- Reuse the shared widgets, theme semantic tokens, skin surfaces, fonts, icon helpers, text measurement, and scrollbar/tooltip/button patterns in `yun::ui` and related modules. Do not add one-off colors, metrics, hit boxes, or draw primitives when a shared token/helper exists. Use `ui::HoldRepeat` for held-key/held-button repeat timing and `ui::ScrollList` plus list-row/control states for overlay list hit testing, drawing, and scrolling.
- Draw panels, headers, menus, console, cards, and overlays through the shared surface pipeline (`surface_base`/`surface_draw`/`surface_draw_top`/`panel_surface` in `src/ui/ui.c3` and panel helpers in `src/ui/layout.c3`) so skin wallpapers composite consistently over theme-derived surface fills (defaults: 25% image opacity / 24 FPS, configurable per surface; check `skin::surface_ready` before treating a surface image as active). Standard panels use `SurfaceId.PANEL`, headers `PANEL_HEADER`, menus `MENU`, console `CONSOLE`; keep `docs/skin.md` in sync when surface mapping changes.
- Draw order and hit-testing must agree: use the same rects/scales/clipping for layout, drawing, and input. Respect DPI scaling, canvas camera transforms, and scroll offsets.
- Keep one owner for each prefix/state. Use explicit allocators and `init`/`destroy` lifetimes with `defer` cleanup; do not store per-frame scalars in `App` (see [yun-app-shell](../yun-app-shell/SKILL.md)).
- Handle the full interaction state set consistently: normal, hover, pressed, focused, selected, toggled, disabled, empty/loading, and error. Provide keyboard navigation, visible focus, `Esc`/`Enter` behavior, and tooltips/shortcut hints where the surrounding UI does.
- Clip and truncate text so panels and cards stay legible at scaled sizes. Keep contrast and readability over skins/wallpapers; use the skin scrim/surface base and the image-aware backdrop/contrast helpers rather than drawing directly over arbitrary backgrounds.
- Respect reduced motion (`ui::set_animations` / `ui::reduced_motion()`, driven by `app.animations = false`): use easing/duration tokens (`DURATION_FAST`/`DURATION_BASE`/`DURATION_SLOW`, `ease_apply`, `Motion`) and ensure gated paths snap or render immediately when reduced motion is active (caret steady, tooltips immediate, camera snaps and clears inertia, top bar expands instantly, notifications immediate, GIF skin uses first frame). Consistent overlay enter/exit animation is a deferred follow-up under #443; do not assume every overlay animates both ways. Avoid per-frame layout/allocation churn in HUD and overlay paths.
- Settings and commands: use layered config from `yun::config` and apply through `apply_settings` (`src/app/settings.c3`) at startup, each frame, and after project open. Keep specs/state/I/O in `src/settings/{specs,settings,io}.c3`, command definitions/lookup in `src/commands/{definitions,commands,lookup}.c3`, and app handlers in `src/app/commands.c3` in sync; bind shortcuts through `yun::keymap`/`yun::commands` rather than hardcoded chords, and update command metadata/tooltips when shortcuts change.
- For new overlays, follow the overlay wiring checklist in [yun-app-shell](../yun-app-shell/SKILL.md): stable `App` owner field, init/defer destroy, close in `close_overlays`, exclusive input chain with `poll_global` when not consumed, draw in the single drawing block, command/palette/context entries, tests, and a visual state.
- Add or update a state in `VISUAL_STATE_NAMES` (`src/app/visual_suite.c3`) and the expected list in `scripts/visual-check.sh` for new panels/overlays/modes. The suite writes `manifest.json` and semantic `snapshots/<state>.json`; update Linux software-GL goldens with `scripts/visual-check.sh --update-golden` after intentional changes, inspect every updated PNG/snapshot, and review screenshots manually per [yun-visual-review](../yun-visual-review/SKILL.md).
- Update `test/**` coverage for layout, hit-testing, settings, and state transitions, and update the relevant user guide/reference when behavior, keys, or settings change.

## Required checks
Run the rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) that apply; do not substitute a shorter list.
- Always for C3 changes: build, test, format.
- App/draw/UI changes: selftest and visual (`scripts/visual-check.sh` with manifest/semantic/Linux golden comparison; on headless Linux use `xvfb-run -a` and `LIBGL_ALWAYS_SOFTWARE=1`), then inspect the captured screenshots manually. CI's `visual` job runs under Xvfb/Mesa with c3c 0.8.7.
- Sanitizer when ownership, lifetimes, cleanup, or threading are touched.
- Benchmark (`scripts/benchmark.sh` O2 micro/render) when frame/draw/UI hot paths change; CI uploads non-gating `benchmark-results`.
- Docs checks (`scripts/check-docs.sh`, `--release <tag>` for release notes) when docs, shortcuts, settings, skins, or navigation change; run `git diff --check` before committing.
- State any gate that could not run in the PR instead of checking it off.

## Ownership
- Release/CI work owns `.github/workflows/**`, `.github/ISSUE_TEMPLATE/**`, and `scripts/check-docs*`; point to them instead of editing them from unrelated UI issues. Work in your own issue worktree per [CONTRIBUTING.md#parallel-agents-and-worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees).

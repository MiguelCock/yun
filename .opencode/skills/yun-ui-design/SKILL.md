---
name: yun-ui-design
description: Use when reviewing or polishing Yun UI design and visual consistency: layer/draw order, flush alignment and spacing, shadow direction/darkness, shape/corner/silhouette consistency across cards/folders/panels, zoom/DPI/contrast/state checks, or removing/migrating visual styles. Complements yun-ui-components (implementation) and yun-visual-review (capture harness).
---

# Yun UI design review

## Scope
- Visual systems: `src/project/{folder_geometry,folder_draw,folder_bounds,card_draw,card_lod,card_occlusion,draw}.c3` (folder geometry/header bands, body/title layering/fronts/shadow, card layer drawing, card LOD classification, card occlusion culling, snap-guide/marquee overlay drawing), `src/style/{shapes,contrast,chrome,look,types,classic,paper,paper_card,paper_folder,blueprint,terminal,terminal_motifs}.c3` (shape/shadow helpers, contrast utilities, chrome/content theme prep, style dispatch/geometry/looks, style themes, card/folder/panel motifs), `src/card/{model,roles,title,surface,frame,draw,resize}.c3` (card model/roles, title/content geometry, surfaces/frames/bars, drawing, resize handles), `src/ui/{ui,interaction,interaction_pointer,interaction_focus,primitives,motion,surface,overlay,text,controls,button,chip,list_row,text_field,layout,layout_box,panel,scroll_list,component,component_registry,component_style,chooser,dialog,icon_button,menu_item,state_view,tabs,text_field_edit,toggle}.c3` (base helpers, drawing primitives, motion, shared surfaces, overlays, widgets, panels), `src/skin/{config,layers,lifecycle,model,json,assets,draw,budget}.c3` (presets, card/folder styles, migration), and `src/app/{ui_matrix,visual_suite,visual_suite_manifest,visual_suite_setup,visual_suite_setup_ai,visual_suite_setup_features,visual_suite_setup_styles,visual_suite_snapshot,visual_suite_state,visual_suite_components}.c3` for deterministic review captures.
- Canonical docs and related skills: [UI interaction architecture](../../../docs/ui-architecture.md), [skins reference](../../../docs/skin.md), [skins guide](../../../docs/guide/skins.md), [canvas guide](../../../docs/guide/canvas.md), [UI components skill](../yun-ui-components/SKILL.md), [visual review skill](../yun-visual-review/SKILL.md), [verification matrix](../../../CONTRIBUTING.md#verification-matrix).

## Design review checklist
- **Layering and draw order:** Shell/body fill first, then inner wells or interiors and imagery, then body borders, then title/tab and header fill, then header motifs/ornaments, then labels/icons/controls, then selection/focus rings and overlays. A body outline must never cut across or paint over a title/tab band; clip or draw body borders before the header so the header covers the seam. Verify collapsed/expanded and every folder shape and style, not just the default.
- **Flush alignment and spacing:** Titles/tabs should sit flush to the intended outer edge with no accidental sibling-offset pixels from zoom-scaled margins (`bounds.x + margin`). Keep internal icon/label padding deliberate and consistent at all zooms and DPI scales. Check off-by-one gaps, clipped text, and collision between title controls, labels, counts, and icons.
- **Shadows:** Shadows must read as one light direction across cards, folders, panels, and styles: anchor every soft-shadow layer at `r.x + offset_x, r.y + offset_y` and expand only down/right (never `x - expand` / `y - expand`). Keep rounded and far-zoom/flat LOD fallback extents matched so the shadow does not jump or protrude above/left of items. Shadows should be visibly dark in light and dark themes without lifting the top edge; assert layer bounds in tests and inspect close and far captures. Avoid style-specific glints or backing offsets that imply another light direction.
- **Shape and silhouette consistency:** Cards, folders, panels, controls, and overlays should have coherent corner radii, border widths, insets, and material silhouettes within a style. Shared geometry belongs in `src/style/types.c3` and `src/style/{shapes,look}.c3` helpers rather than per-widget one-offs. Check folder tabs, wells, fronts, handles/plates, closed-card folds, and selection outlines at close, default, and far zoom.
- **Zoom, LOD, and DPI:** Screen-constant strokes, text, and shadow offsets must stay stable across zoom levels; far-zoom fallbacks must preserve the same silhouette/direction/contrast rules. Check `ui::set_ui_scale`/DPI so padding, radii, and hit rectangles agree with drawing. Selection/focus rings must stay outside content and visible at every zoom.
- **Contrast, readability, and states:** Verify text/icon contrast over every theme polarity, skin/wallpaper, and surface tint/scrim; check truncation/elision, empty/loading/error states, hover/pressed/focused/selected/toggled/disabled states, keyboard focus, and reduced motion (`ui::reduced_motion()`).
- **Style removal and migration:** When removing a preset/card/folder style, delete its source module and enum/name-table/switch entries, remove glass-only canvas/shader/backdrop paths, remove visual states and goldens and update counts/lists in `VISUAL_STATE_NAMES`, `scripts/visual-check.sh`, tests, and docs. Keep old saved configs loading cleanly by normalizing unknown/removed preset and `cards.style` names to `classic`/`flat`, and test that fallback. Update settings descriptions, `docs/skin.md`, `docs/guide/skins.md`, and AGENTS/skills claims.
- **Improvement review:** Call out concrete inconsistencies or polish improvements with file/state references and the expected visual result; avoid aesthetic-only churn without a testable or visible rationale.

## Review workflow
- Run targeted unit tests for geometry/layering/shadow bounds/style migration, then build and run the deterministic visual suite (`scripts/visual-check.sh`; headless Linux: `LIBGL_ALWAYS_SOFTWARE=1`, `xvfb-run -a`). Use `scripts/ui-matrix.sh` with preset/card/folder/theme/zoom filters for dense close/far coverage.
- Inspect full-size captures manually for changed states plus close-up and far/zoom captures across remaining styles; compare against previous goldens and report intentional visual changes in the PR.
- Update Linux goldens only after manual review with `scripts/visual-check.sh --update-golden`, and remove stale golden PNGs/snapshots when states are deleted.

## Required checks
Run the rows in the canonical [verification matrix](../../../CONTRIBUTING.md#verification-matrix) that apply; do not substitute a shorter list.
- Build, test, and format for C3 changes.
- Selftest and visual suite with manual screenshot review for app/draw/UI changes; include close and far zoom captures.
- Sanitizer when ownership/lifetimes/cleanup change; benchmark when frame/draw hot paths change.
- Docs checks (`scripts/check-docs.sh`) and `git diff --check` when docs/skills/settings/visual state lists change.
- State any gate that could not run in the PR instead of checking it off.

## Ownership
- Work in your issue worktree and do not edit another agent's worktree or the primary checkout; see [CONTRIBUTING.md#parallel-agents-and-worktrees](../../../CONTRIBUTING.md#parallel-agents-and-worktrees).

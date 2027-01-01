# UI interaction architecture

Status: #675 interaction core, the #676 selectable/copyable text primitive and
its AI transcript/Markdown preview migrations, and the #689 settings panel/skin
image picker migration are implemented. The shared
interaction core, deterministic pointer/focus state, initial Menu, Palette,
project canvas drag/selection, canvas camera pan, settings panel, and
image-picker migrations are in the tree. New interaction code uses `std::math`
(`Vec2`, `Rect`, geometry helpers, and scalar math) instead of duplicating
geometry/math types; the planned #626/#627 platform boundary reuses `std::gfx`
for window/input/surface ownership rather than adding a second window API. The
remaining panels and overlays still own some local hit tests and direct input
polling; see the migration map below and follow-ups #677-#679.

## Problem

Before #675, pointer and focus handling was spread across each surface:

- `src/app/frame.c3` prepared frame state; `src/app/overlays.c3` ran an
  exclusive overlay chain; `src/app/workspace_input.c3` and
  `src/app/workspace_update.c3` routed workspace input; each overlay, panel,
  and canvas module implemented its own hit tests and focus flags.
- `src/input/queries.c3` provided virtual input snapshots for input scripts and
  tests, but many surfaces called `rl::get_mouse_position`/`is_mouse_button_*`
  directly. `src/menu.c3` and `src/palette/` were examples. The visual suite
  parked the OS cursor with a direct GLFW call, so pointer hover could still
  leak into captured menu/palette rows on some systems.
- Overlay routing was exclusive by convention, not by a shared consumption
  contract. A click outside an open menu closed it, but there was no common way
  to assert that the click could not also reach the canvas or another layer.
- Focus was an ad hoc mix of `ui_mode`, per-panel `focused`/`selected` fields,
  and per-surface keymaps. Closing an overlay did not have a shared focus
  restoration contract.
- Clipping was a manual `begin_scissor_mode`/`end_scissor_mode` stack used for
  drawing only; hit testing against clipped lists and scrolled rows was
  duplicated per panel. World-space card/folder hits used direct camera
  conversions with no capture/drag ownership shared outside the project.

## Interaction model

The shared core lives in `src/ui/`:

- `interaction.c3`: stable widget IDs, layer stack/priorities, pointer input,
  clipping stack, pointer consumption, and the per-frame lifecycle.
- `interaction_pointer.c3`: pointer queries, hover/press/click/double-click,
  drag capture, cursor/tooltip hooks, and screen/world transform helpers.
- `interaction_focus.c3`: focus order registration, Tab/Shift+Tab traversal,
  Escape/overlay dismissal, Enter activation query, and overlay focus capture
  stacks with restoration.

### Per-frame lifecycle and deterministic input

1. `@frame_prepare` in `src/app/frame.c3` finishes input-script preparation and
   starts one interaction frame:
   - normal/input-script mode calls `ui::interaction_begin_frame_from_input(now)`,
     which snapshots pointer, delta, wheel, mouse buttons, and focus/activation
     keys from `src/input/queries.c3` (virtual snapshots work unchanged);
   - visual-suite/ui-matrix deterministic modes call
     `ui::interaction_begin_frame_parked(now)`, which reports an invalid
     pointer and no buttons/wheel. Migrated surfaces therefore ignore the
     physical cursor even if an OS event has not been processed yet; painting
     still keeps the OS cursor parked outside the window.
2. Per-frame state (hover, pointer consumption, layer/clip stacks, and
   per-frame focusable registrations) is reset at frame begin. Persistent state
   (capture, focus scope stack, last click, double-click tracking) survives
   across frames until released or explicitly reset.
3. `ui::reset()`/`test_support::reset_ui()` resets the interaction context for
   isolated tests and deterministic capture resets.
4. `interaction_begin_frame_parked` is not used for normal input-script mode;
   input scripts keep their virtual pointer/buttons so mouse assertions and
   scenarios remain deterministic.

### Identity, layers, and event consumption

- `WidgetId` is a 64-bit stable ID combining `InteractionLayer` and a local
  index (`ui::interaction_widget_id`). Layers are semantic priorities:
  `CANVAS < DOCK < PANEL < OVERLAY < POPUP < TOOLTIP`.
- Surfaces push their layer while processing input with
  `interaction_push_layer(id, order)` and pop it with `interaction_pop_layer()`.
  The stack is explicit; no implicit z-order is inferred from draw order.
- `interaction_consume_pointer()` records the current layer order. Lower or
  equal layers see `interaction_pointer_consumed() == true`; a higher layer
  processed later can still override a lower layer's consumption. Hit tests
  (`interaction_pointer_in`, `interaction_hover`, `interaction_press`,
  `interaction_click`) reject consumed pointers.
- Surfaces that close on an outside click consume that press (Menu and Palette
  do this) so no lower canvas/panel layer can reuse it. Overlay focus capture
  also cancels an active pointer capture/press, so opening an overlay cannot
  leave a canvas drag alive underneath it.
- Cursor requests and tooltips remain centralized in `src/ui/overlay.c3`;
  `interaction_hover_cursor`/`interaction_hover_tooltip` combine hover state
  with those sinks, and the tooltip anchor uses the interaction pointer.

### Pointer state, hover, press, click, drag

- `interaction_pointer_over(rect)` tests the logical pointer against a rect and
  the active clip intersection, ignoring consumption (for hover drawing/cursor
  affordances). `interaction_pointer_in(rect)` additionally rejects consumed
  pointers and is the default hit-test entry point.
- `interaction_hover(id, bounds)` records the current hovered widget; only the
  first eligible widget in a frame wins, captured widgets exclude other hover
  targets, and hover state clears automatically when the pointer leaves, the
  widget moves, or a frame no longer calls hover.
- `interaction_press(id, bounds, button)` records press-origin handoff;
  `interaction_click(id, bounds)` completes only when the release stays inside
  the same bounds and ownership was not lost. `interaction_click_count`
  provides deterministic single/double/triple-click counting with the same
  0.35 s / 6 px thresholds used by canvas cards.
- `interaction_capture_pointer(id, button)` owns a drag until released.
  `interaction_release_pointer_capture()` releases explicitly;
  `interaction_drag_active(id)` checks capture + held button. Capture survives
  the release frame so the owning surface can finish the drag, then
  auto-releases if the widget stops handling it (hidden/moved widget or invalid
  pointer). `interaction_focus_capture_overlay()` cancels capture and press
  origin.

### Clipping, world transforms, and DPI/UI scale

- `interaction_push_clip(rect)` intersects with the parent clip using
  `std::math::geometry::Rect.intersection` (with an explicit empty-clip result
  when there is no overlap) and `interaction_pop_clip()` restores it. Both
  pointer hit tests and palette row hit tests consult the current clip; scrolled
  list rows are resolved against the list bounds and clip (see `Palette.row_at`
  and the `Palette.list_bounds` tests). Rect/point tests use
  `Rect.contains_point_inclusive` and points are `std::math::vector::Vec2`
  values (`RLVector2` is the same `float[<2>]` alias at the raylib boundary).
- World-space helpers mirror the raylib camera convention using
  `Vec2.rotate` and `math::deg_to_rad` without calling raylib transform
  functions:
  `interaction_world_to_screen`, `interaction_screen_to_world`,
  `interaction_world_rect_to_screen`, `interaction_world_pointer`,
  `interaction_pointer_in_world`, and `interaction_push_world_clip`.
  `RLCamera2D` remains the compatibility camera struct until the #626/#627
  renderer transform boundary lands. `Project.update` uses the interaction
  world pointer; `workspace_update` pushes the canvas layer and the canvas
  usable-rect clip around project input.
- UI hit rects and drawing share logical screen coordinates built with
  `ui::px`/`ui::tpx`/layout helpers; `interaction` does not introduce a second
  DPI scale. The backend/UI boundary (#626/#627) keeps render-scale and logical
  coordinate conversion in the renderer/window layer; the exact-pixel font
  atlas and DPI updates remain in `src/ui/ui.c3`/`src/app/settings_fonts.c3`.

### Focus and overlay behavior

- `interaction_focus_set`, `interaction_focus_register`,
  `interaction_focus_next` (Tab/Shift+Tab), `interaction_focus_activation`
  (Enter), and `interaction_focus_handle_input` implement deterministic focus
  traversal within a scope. Focusables register in the current scope with an
  order; traversal wraps in explicit order and is reset per frame so hidden
  controls disappear from the order.
- `interaction_focus_capture_overlay()` pushes a focus scope and remembers the
  previous focused widget. `interaction_focus_release(token)` restores it and
  removes registrations belonging to that scope. Nested captures restore in
  LIFO order; Escape/overlay close can dismiss the top scope through
  `interaction_focus_handle_input`.
- Menu and Palette capture focus on open and release it on every close path
  (including selection, outside click, Escape, and destroy). Existing keymap
  shortcuts remain the owners of panel-specific navigation; the shared context
  owns focus scope capture/restoration and traversal semantics for future
  widgets.

## Migrated paths in this slice

| Surface | Migration |
| --- | --- |
| Menu (`src/menu.c3`) | Uses interaction pointer/pressed/over panel checks, pushes a `POPUP` layer, consumes outside/inside clicks, releases focus capture on every close path, and uses `defer` layer pop. Keyboard navigation and context/color-swatch rows are unchanged. |
| Palette (`src/palette/{model,update,draw}.c3`) | Uses interaction pointer, `OVERLAY` layer, press consumption, focus capture/restore, clipped/scrolled `row_at` with `list_bounds`, and interaction pointer for draw-time hover/pressed state. Deterministic visual mode now cannot hover rows from physical pointer drift. |
| Project canvas drag/selection (`src/project/{update,pointer}.c3`) | Uses interaction screen/world pointer, clipped canvas input in `workspace_update`, explicit press consumption for card/folder interactions, stable canvas widget IDs, and capture ownership for card drag, folder drag, resize, and editor text-selection drag. `edge_pan_during_drag` reads the interaction pointer. Existing hit-testing/grid logic is preserved. |
| Canvas camera pan/zoom (`src/canvas/camera.c3`) | Uses interaction pointer/delta/wheel/button queries, honors pointer consumption (so a handled card click cannot also start a canvas pan), and captures camera drags until release/cancel. |
| Settings panel and skin image picker (`src/settings_panel/*.c3`, `src/image_picker/*.c3`) | Settings pushes an explicit `PANEL` layer with stable widget IDs for pages, scope buttons, key filters, search field, and rows (key-chip presses reuse the command row ID and chip rect); pointer hover/press and draw-time hover/pressed states come from the interaction core, and row hits use the shared `list_bounds` clip with scrolled geometry. The theme/setting dropdown pushes `POPUP` and the skin image picker pushes `OVERLAY`; both push list clips for clipped row hits, ignore pointer input already consumed by a higher layer, consume presses inside/outside so lower layers cannot reuse them, and close on outside click without closing the settings panel. Opening the panel, dropdown, or picker captures nested focus scopes and close/destroy tears them down in stack order (LIFO, including reverse-order nested captures) while restoring focus; focus capture also cancels lower-layer pointer captures and press origins (the panel currently has no slider drag interaction). Keyboard shortcuts, keymap capture, query/text editing, and skin drop handling remain in their existing paths. |
| Deterministic visual capture | `@frame_prepare` starts parked interaction frames for `--visual-suite` and `--ui-matrix`; physical pointer events cannot affect migrated surfaces. |

Remaining direct raylib/input hit tests live in the other panels/overlays
(problems, search, symbols, connections, git, console, topbar, AI panel,
prompt, browser, other menus' call sites through `Menu` are covered), plus
editor/model internals. They continue to work through existing
keymaps/input wrappers and should be migrated in follow-up slices using the same
rules; new shared UI code must not add new direct raylib hit tests or focus
flags.

## Selectable and copyable text (#676)

### Shared text layer

The shared selectable-text slice lives in `src/ui/` and keeps the layout and
selection model independent of raylib/OpenGL:

- `text_selection.c3`: pure UTF-8 stepping/alignment, word and logical-line
  navigation, `TextSelection` bounds/set helpers, and
  `text_plain_sanitize`/`text_plain_sanitize_append` (ANSI escape, control,
  hidden/bidi, and invalid UTF-8 stripping with CRLF normalization and tab
  expansion for plain-text display/copy). Layout building always sanitizes runs
  through the append helper, so pre-wrapped builders cannot bypass it.
- `selectable_text_layout.c3` + `selectable_text_wrap.c3`: backend-neutral
  styled/wrapped layout. Text runs are sanitized into one logical plain-text
  buffer with style metadata per segment and wrapped visual lines (word wrap
  that preserves leading/trailing whitespace, whitespace-only lines, and
  monotonic UTF-8 byte ranges, with long-word/space splitting and explicit
  newlines). Pre-wrapped line insertion also sanitizes unconditionally and
  supports explicit line y positions for rendered preview layouts.
  `SelectableTextMetrics` carries an opaque `ctx` plus a
  `measure(ctx, text, size, bold)` callback; the model never names a font or
  renderer type. The layout supports both logical wrapped runs and pre-wrapped
  visual lines so existing rich builders can keep their line metadata while
  sharing hit mapping, copy, and selection geometry. Exact UTF-8 byte-offset
  hit tests (`selectable_text_offset_at`,
  `selectable_text_line_offset_at_x`, `selectable_text_line_for_offset`,
  `selectable_text_x_for_offset`) account for line offsets and measured
  prefixes; line heights drive vertical scrolling.
- `selectable_text_selection.c3`: pure selection state (`SelectableTextState`)
  with collapse/extend, word (double-click), line (triple-click), drag,
  Shift+arrows, Shift+Home/End, Ctrl+A, visual-line up/down with preferred x
  (non-extend Up/Down collapses a selection to its start/end, while
  out-of-range moves leave a selection untouched), capped selected-text
  extraction, and clipped selection rectangles. Selection rectangles are
  intersected with both the owning view rect and the supplied clip rect, so
  highlights cannot leak outside a scrolled panel or row even when the caller
  already has a fixed viewport clip.
- `selectable_text_input.c3`: #675 interaction adapter (raylib mouse/key enums
  plus `yun::input` keyboard queries, no direct mouse polling). It uses shared
  interaction hover/cursor/press/capture/click-count/consumption APIs for
  hover I-beam cursors, drag capture, click-vs-drag detection, Shift+click,
  double-click word, and triple-click line selection; clipboard copy runs
  through the capped plain-text extractor and the shared clipboard store;
  copy returns whether the clipboard actually accepted the text.
- `selectable_text_draw.c3`: the font-metric/draw bridge. It maps UI font
  metrics to `SelectableTextMetrics`, draws clipped selection rectangles, and
  can draw a layout generically. This seam is the replacement point for the
  planned `yun::render` text/font API; `text_selection.c3`,
  `selectable_text_layout.c3`, `selectable_text_wrap.c3`, and
  `selectable_text_selection.c3` do not import raylib.
- `clipboard.c3`: shared clipboard store/read wrapper (`clipboard_copy_text`,
  `clipboard_read_text`) around raylib until `std::gfx` owns clipboard. Copy
  returns a success boolean, and headless/no-window runs use a deterministic
  64 KiB in-process fallback reset by `ui::reset`; the AI panel keeps its
  bounded in-memory fallback for deterministic tests and stores through this
  helper.

Editable inputs reuse the shared primitives where practical:
`src/ui/text.c3` caret/UTF-8 helpers delegate to `text_selection.c3`, and the AI
prompt's word/vertical/Home/End navigation uses the shared navigation functions
(including logical-line `Home`/`End`) while retaining its own
editing/selection contract. `TextFieldView` is single-line editing chrome with
shared caret/UTF-8 helpers; it has no independent selection-highlight field.
Editor piece-table/Vim selection semantics stay in the editor.

### UX policy

Readable content text is selectable and copyable through the shared primitive,
or explicitly classified as transient/decorative chrome. Selection must never
be implemented by drawing a highlight from local span rectangles or by reading
pointer coordinates without the shared clip/scroll geometry; copy must extract
sanitized plain text (no ANSI/markup control bytes) through the shared clipboard
path.

Surface inventory (current slice):

| Surface | Classification | Notes |
| --- | --- | --- |
| AI transcript (`src/app/ai_panel_view_body.c3`, `ai_panel_selection.c3`) | Selectable now | Uses shared layout/hit-map/selection/clipboard; drag, double-click word, triple-click line, Shift+click/arrows/Home/End, Ctrl+A, Ctrl+C, and transcript context-menu `Copy selection`. Popups/menus/choosers/rename/slash handling take pointer priority; plain collapsed clicks do not retain keyboard selection focus. |
| AI prompt (`src/app/ai_panel_prompt_input.c3`) | Editable; shared navigation | Word/line/vertical/Home/End navigation reuses `text_selection.c3`; prompt editing/selection stays in the AI panel contract. |
| Text fields (`src/ui/text_field.c3`) | Editable; shared primitives | Single-line editing chrome uses shared caret/UTF-8 measurement helpers; callers own key handling and it has no independent selection-highlight field. |
| Markdown preview (`src/markdown/selection.c3`, `view.c3`) | Selectable now | Builds a shared positioned-run layout from sorted rendered runs (exact run/gap x positions, reconstructed spacing/indentation and ordered-list marker separators for copy); drag, double/triple/Shift-click, Shift+arrows/Home/End, Ctrl+A/Ctrl+C, clipped highlights, and plain-click return to source after the double-click interval. Preview is read-only while focused: Copy/Select All/Find/Replace/Save stay available, Cut/Paste/Undo/Redo/cursor/fold/LSP-mutating commands are blocked, and right-click preserves source cursor/selection. Copy routes through the shared clipboard helper. |
| Git diff/conflict/history views (`src/git/`) | Follow-up selectable | Modal read-only code/content surfaces; migrate with the shared primitive and preserve hunk controls. |
| Connections details, Search/Problems/Symbols results (`src/connections/`, `src/search/`, `src/problems/`, `src/symbols/`) | Follow-up selectable | Content rows/snippets currently own navigation/activation hit tests; add drag/copy without breaking row activation. |
| Console output/terminal (`src/console/`) | Follow-up | Existing selection contract remains; migrate its geometry/highlight/copy path to the shared primitive in a later slice. |
| Settings descriptions/help text (`src/settings_panel/`) | Follow-up selectable | Keep row click/keyboard activation; add copy/selection to details/help batches. |
| Buttons, tabs, selectors, menu/palette/chooser rows, headers/footers, shortcut hints | Decorative/chrome | Activation labels and shortcut chrome; not selectable (row activation owns clicks). |
| Tooltips, auto-dismiss notifications, status/top-bar labels, minimap/card titles, editor gutter, empty-state hints | Intentionally transient/decorative | Auto-dismissing or activation chrome; no selection state. Persistent detail views for these should migrate when added. |

Remaining surface migrations are explicit follow-ups: Git views, Connections
details, Search/Problems/Symbols result text, Console selection migration, and
Settings details/help batches. Add selection to these through
`selectable_text_layout` + `selectable_text_input` rather than re-implementing
geometry; keep editor/Vim copy semantics unchanged.

## Rules for new UI code

1. Give every interactive widget a stable `WidgetId` and push an explicit layer
   for its surface; do not rely on implicit draw order or global mouse state.
2. Use interaction pointer/hit/press/click/capture APIs (or `src/input/queries.c3`
   for keyboard/text input) instead of `raylib6::rl` mouse/key polling in UI
   surfaces. Keep keyboard shortcuts in `yun::keymap`/commands.
3. Push a clip for scrollable/clipped regions and test hits through the same
   geometry used to draw; do not duplicate scissor rect calculations.
4. Consume pointer events when a layer handles them; consume outside clicks
   when an overlay closes; release focus capture on every close/destroy path.
5. Capture pointer drags and release them on completion/cancel; opening a modal
   overlay/context cancels lower-layer captures via focus capture.
6. Use shared `ui::` control/row/surface helpers for visual states; keep hover,
   pressed, selected, focused, and disabled states consistent with existing
   themes/skins.
7. Add pure deterministic tests for new routing/state transitions and refresh
   visual states/goldens when drawing changes. Do not rely on physical pointer
   position in visual captures.

## Tests and verification

- `test/ui_interaction_test.c3` covers stable IDs/layers, click-through
  consumption and higher-layer override, hover/press/click/drag/capture
  transitions, deterministic hover exit, clip intersections, world/screen
  transforms and world clips, focus order/Tab/Shift+Tab/Escape/Enter, overlay
  focus capture/restore/nesting, double-click counts, and cursor hover.
- `test/menu_test.c3` verifies interaction hover/click/outside-close,
  `POPUP` consumption, and focus restoration;
  `test/palette_test.c3` verifies focus capture restore and scroll/clip-aware
  row hits; `test/settings_panel_test_interaction.c3` verifies settings
  click-through/layer consumption, parked-pointer determinism, scrolled/clipped
  row hits, hover/press page/scope/filter routing, dropdown `POPUP` and image
  picker `OVERLAY` outside-click consumption, nested focus restoration, and
  focus capture cancelling lower-layer drag capture;
  `test/settings_panel_test_interaction_modal.c3` covers higher-layer
  pre-consumed pointer dismissal, lower-layer override, same-frame wheel
  scrolling/click/cursor routing, scrolled-row `update` routing, and
  reverse-order focus-scope teardown;
  `test/project_test_selection_pointer.c3` verifies canvas
  click-through prevention and card drag capture lifecycle, and
  `test/project_test_editor_input.c3` drives editor pointer selection through
  an interaction frame.
- `test/ui_selectable_text_test.c3` and
  `test/ui_selectable_text_regression_test.c3` (with
  `test/ui_selectable_text_helpers.c3`) cover UTF-8 navigation/word/line
  primitives, ANSI/control sanitization and pre-wrapped sanitization, wrapped
  whitespace/monotonic range preservation, empty layouts, emoji/combining-mark
  hit mapping, selection moves and Up/Down collapse semantics, word/line/drag/
  Shift selection, keyboard selection/copy results, clipped/scrolled selection
  rectangles, deterministic headless clipboard copy/read, metric fallback, and
  DPI/scaled metrics. `test/ai_panel_app_test_selectable_text.c3`,
  `test/ai_panel_app_test_selection.c3`, and
  `test/ai_panel_app_test_selection_regressions.c3` cover the migrated AI
  transcript mouse/keyboard/context-menu copy path, popup/menu/chooser/slash
  pointer priority, focus blur/prompt keys, disabled-panel guards, and
  non-ASCII double/triple-click selection. `test/markdown_selection_test.c3`
  and `test/project_preview_selection_test.c3` cover Markdown preview layout/
  copy, hit testing, drag/double-click selection, keyboard copy, click-to-edit,
  and preview focus handling.
- Existing input scripts and visual-suite captures remain the integration
  gate. In particular `test/input/basic.input`, `multi_select.input`, visual
  states `menu-image`/`palette-image`, `ai-transcript-selection`/
  `ai-transcript-selection-light`, and the 73-state visual suite should be run
  on any interaction or selectable-text change.
- Follow-ups: migrate the remaining selectable-text surfaces listed above
  (Git views, Connections details, Search/Problems/Symbols results, Console
  selection, Settings details/help), #677 shared interactive
  components/layout, #678 semantics/accessibility/inspector, #679 deterministic
  interaction harness and visual-state coverage, and #626/#627 backend
  abstraction/rendering boundary.

## Follow-up migration map

1. Migrate the remaining overlays/panels to interaction pointer/layer/clip/press
   ownership in small vertical slices (problems/search/symbols,
   connections, git views, console/terminal, topbar, AI panel, prompt/browser).
2. Replace per-panel focus flags/double-click timers with shared focus scopes
   and click counting where behavior is equivalent; keep editor text selection
   and Vim input semantics in the editor.
3. Continue the remaining readable-surface migrations for selectable/copyable
   text (#676) over the same pointer/capture/clip model and shared semantics
   (#678); the shared primitive, AI transcript, and Markdown preview are done.
4. Add deterministic interaction script/visual coverage for hover/focus/pressed/
   selected/disabled overlay states (#679) once the remaining surfaces migrate.
5. Remove direct raylib input/window calls from UI modules as part of the #626
   backend boundary migration: `std::gfx` is the planned platform/window/input/
   surface owner and `yun::render` the renderer abstraction; the raylib/GLFW
   compatibility adapter remains until std::gfx event/DPI/clipboard/drop parity
   is verified.

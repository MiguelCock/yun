# UI interaction architecture

Status: #675 interaction foundation followed by the #689 settings panel and
skin image picker migration, the #699 search, symbols, problems, and find bar
migration, the #700 Git, Connections, and Explorer migration, the #705
console/terminal panel migration, the #679 deterministic interaction harness,
the #676 selectable/copyable text primitive with its AI transcript/Markdown
preview migrations, the #677 lean shared component/layout layer, the #678 semantic layer, inspector, and accessibility adapter boundary, the #625 minimal modern visual-system token pass, and the #629 optional glass/liquid material slice. The shared
interaction core, deterministic pointer/focus state, initial Menu, Palette,
project canvas drag/selection, canvas camera pan, settings panel, image-picker,
search, symbols, problems, find-bar, Git, Connections, Explorer, and
console/terminal panel migrations are in the tree, along with semantic
targeting, deterministic clipboard mocking,
interaction/selection/scroll snapshot fields, and focused interaction/
visual-state coverage. #677 adds layout helpers (insets/content bounds, scroll
clamp/reveal/wheel, nested draw-clip stack, UTF-8 start/middle/end elision), the
component state model (including drag/error/loading), a component update
contract with an accurate descriptor registry, overlay/chooser lists, shared
menu items, and unified focus/error/contrast handling for buttons, chips, list
rows, menu items, text fields, and loading glyphs. Representative migrations
cover settings dropdown/list scroll/key chips, palette rows/targets, menu and
context-menu rows, and AI chooser/slash/context-menu/loading controls, with
independent geometry/behavior/parity tests and the `component-states` visual
state. Unused test-only first-pass modules were removed rather than retained as
dead APIs. New interaction code uses `std::math`
(`Vec2`, `Rect`, geometry helpers, and scalar math) instead of duplicating
geometry/math types; the planned #626/#627 platform boundary reuses `std::gfx`
for window/input/surface ownership rather than adding a second window API. The
remaining panels and overlays still own some local hit tests and direct input
polling; see the migration map below and follow-ups #676-#679.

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
     `visual_suite_begin_input_frame(now)` (`src/app/visual_suite_state.c3`),
     which starts `input::virtual_begin_frame_parked()` and
     `ui::interaction_begin_frame_parked(now)` by default (empty input at
     `-4096`, virtual window focus, invalid interaction pointer). States that
     need a deterministic hover set a fixed virtual point with
     `visual_suite_set_pointer`; the same point feeds the virtual input
     snapshot, the interaction pointer, and the parked GLFW cursor so migrated
     and legacy surfaces agree and physical pointer/window-focus/clipboard
     state cannot leak into captures.
2. Per-frame state (hover, pointer consumption, layer/clip stacks, and
   per-frame focusable registrations) is reset at frame begin. Persistent state
   (capture, focus scope stack, last click, double-click tracking) survives
   across frames until released or explicitly reset.
3. `ui::reset()`/`test_support::reset_ui()` resets the interaction context for
   isolated tests and deterministic capture resets.
4. `interaction_begin_frame_parked` is not used for normal input-script mode;
   input scripts keep their virtual pointer/buttons so mouse assertions and
   scenarios remain deterministic. Deterministic visual-suite and input-script
   modes also mock the clipboard (`src/input/clipboard.c3`) and ignore host
   clipboard payloads.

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
- `interaction_hover(id, bounds)` records the current hovered widget with
  layer-aware resolution: higher explicit layer orders replace a lower hovered
  target regardless of call order, same-order first-wins prevents overlapping
  siblings from stealing hover, captured widgets exclude other hover targets,
  and hover state clears automatically when the pointer leaves, the widget
  moves, or a frame no longer calls hover. Surface target registration and
  hover calls run in update/layout (Palette, Menu, AI panel close target, and
  Settings/image-picker paths), never in draw, so draw order cannot affect
  hit resolution; the regression suite covers overlapping canvas/palette
  layers and topmost-wins ordering.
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
  previous focused widget. `interaction_focus_release(token)` removes the
  matching scope and all focus registrations belonging to it. Releasing the top
  scope restores its saved focused widget; releasing a buried scope
  (out-of-order close/destroy) leaves current focus unchanged and transfers its
  saved focus to the next scope above it, so later LIFO releases still restore
  the focus from before the removed scope. Nested captures restore in LIFO
  order; Escape/overlay close can dismiss the top scope through
  `interaction_focus_handle_input`.
- Menu and Palette capture focus on open and release it on every close path
  (including selection, outside click, Escape, and destroy). Existing keymap
  shortcuts remain the owners of panel-specific navigation; the shared context
  owns focus scope capture/restoration and traversal semantics for future
  widgets.

## Migrated paths in this slice

| Surface | Migration |
| --- | --- |
| Menu (`src/menu.c3`) | Uses interaction pointer/pressed/over panel checks, pushes a `POPUP` layer, consumes outside/inside clicks, releases focus capture on every close path, and uses `defer` layer pop. #677 routes row geometry/hit testing and row drawing through shared `ui::menu_list_*`/`ui::menu_item_draw` helpers with inset-aware horizontal hit testing and shared `menu_item_state` precedence (including focused/disabled); context-menu rows in the AI panel use the same helpers, while keyboard navigation and color-swatch rows are unchanged. |
| Palette (`src/palette/{model,update,draw}.c3`) | Uses interaction pointer, `OVERLAY` layer, press consumption, focus capture/restore, clipped/scrolled `row_at` with `list_bounds`, update-phase target registration/hover, and a dedicated focused `palette.field` widget; field/row presses use `interaction_press`, and draw only styles the resolved hover/pressed state. #677 routes list bounds/row hits/targets through `ui::OverlayList`, drives update-phase row hover/press/focus through `component_update_for(ComponentKind.LIST_ROW, ...)`, and uses `list_row_state` strict disabled>loading>error>drag>pressed>hover>selected precedence. Deterministic visual mode cannot hover rows from physical pointer drift. |
| Project canvas drag/selection (`src/project/{update,pointer}.c3`) | Uses interaction screen/world pointer, clipped canvas input in `workspace_update`, explicit press/focus/consumption for card/folder interactions, stable canvas widget IDs with `canvas.card.<index>` targets, and capture ownership for card drag, folder drag, resize, and editor text-selection drag; active drags keep consuming pointer frames until release. `edge_pan_during_drag` reads the interaction pointer. Existing hit-testing/grid logic is preserved. |
| Canvas camera pan/zoom (`src/canvas/camera.c3`) | Uses interaction pointer/delta/wheel/button queries, honors pointer consumption (so a handled card click cannot also start a canvas pan), and captures camera drags until release/cancel. |
| Settings panel and skin image picker (`src/settings_panel/*.c3`, `src/image_picker/*.c3`) | Settings pushes an explicit `PANEL` layer with stable widget IDs for pages, scope buttons, key filters, search field, and rows (key-chip presses reuse the command row ID and chip rect); pointer hover/press and draw-time hover/pressed states come from the interaction core, and row hits use the shared `list_bounds` clip with scrolled geometry. #677 routes pixel list scrolling through `ui::scroll_*`, dropdown geometry/scroll/hit/draw through `ui::OverlayList` with matching 3 px inset hit/draw geometry and `component_update_for(ComponentKind.CHOOSER_ROW, ...)` update routing, list/dropdown draw clipping through the nested `ui::clip_draw_push/pop` stack, and key-chip surfaces through `ui::chip_surface`. The theme/setting dropdown pushes `POPUP` and the skin image picker pushes `OVERLAY`; both push list clips for clipped row hits, ignore pointer input already consumed by a higher layer, consume presses inside/outside so lower layers cannot reuse them, and close on outside click without closing the settings panel. Opening the panel, dropdown, or picker captures nested focus scopes and close/destroy tears them down in stack order (LIFO, including reverse-order nested captures) while restoring focus; focus capture also cancels lower-layer pointer captures and press origins (the panel currently has no slider drag interaction). Keyboard shortcuts, keymap capture, query/text editing, and skin drop handling remain in their existing paths. |
| Search, symbols, problems, and find bar (`src/search/*.c3`, `src/symbols/*.c3`, `src/problems/*.c3`, `src/findbar/*.c3`) | Search, symbols, and problems push explicit `OVERLAY` layers with stable widget IDs for fields/chips/rows. Result rows are hit-tested through shared list clips and scrolled geometry (including wheel scrolling), hover/press/outside-click/wheel events route through interaction pointer APIs, presses are consumed so lower layers cannot reuse them, and show/close/destroy capture and release focus scopes, and close/destroy release their own scope even when it is buried (saved focus transfers to scopes above for later LIFO restoration). Update phase registers semantic targets (`search`, `symbols`, `problems`, `findbar` panels/lists/fields/chips and fully visible rows) cleared on close. Find bar pushes a `PANEL` layer, captures focus on open, maps card-space query/replacement fields and Case/Word chips to screen-space interaction widgets, consumes outside presses, and restores focus on close/destroy. Draw-time hover/pressed states come from the interaction core; keyboard shortcuts, query editing, find/replace navigation, Vim search, text input, and shared `input::clipboard_view` paste paths are unchanged. |
| Console/terminal panel (`src/console/panel*.c3`, `src/console/manager.c3`, `src/app/workspace_input.c3`, `src/app/commands_console.c3`) | Pushes an explicit `PANEL` layer with stable widget IDs for the panel/header, session tabs and close/new-tab controls, path bar, find field, Run/Kill/Clear/Copy buttons, output/terminal grid, input field, resize grab, and visible rows. Output and terminal history use shared `ui::ScrollList` geometry and ambient/clip-aware bounds for wheel/row/cell hit tests; hover pushes the output/terminal clip, while wheel/press routing checks the owning rect, active clip, and list bounds. Wheel scrolling runs before same-frame hover/click selection and consumes handled/outside presses. Selection drag, resize drag, and double-click word selection use pointer capture and shared `interaction_click_count`; focus is captured before pointer capture on unfocused panels, click tracking resets on session switches, and terminal mode omits hidden input/button targets and focuses `console.terminal`. Copy/paste use shared clipboard wrappers and keyboard reads use `input::` wrappers. Open/focus captures a focus scope with input/path/find focus widgets (terminal widget in terminal mode) and close/leave/destroy releases it (including buried/reverse-order teardown), outside clicks consume and leave console focus, and update-phase registration prioritizes core panel controls before bounded visible tab/row targets (`console.*`, including `console.find` only while open, cleared on close/deactivate/destroy; terminal mode omits hidden input/buttons). Draw-time hover/pressed button/tab states come from resolved interaction state; keyboard shortcuts, terminal input/alt-screen, PTY lifecycle, run profiles, cwd editing, find, clear, and session controls are unchanged. Intentional behavior changes from the interaction migration: selection drags clamp to the last visible row, and clicks in unused space below the last output row no longer start a selection. |
| Top bar (`src/topbar/*.c3`) | #624 migrates the top bar to the shared interaction core with an explicit `PANEL` layer, stable widget IDs, and refreshed update-phase targets (`topbar`, `topbar.action.<index>`, `topbar.zoom.out`/`pct`/`in`, `topbar.problems`); visible actions use `component_update_for(ComponentKind.BUTTON, ...)` for hover, press, click, tooltip/cursor, pointer consumption, and keyboard focus/Enter activation synced with `TopBar.selected`. Keyboard activation is restricted to the workspace input path (`allow_keyboard`), overlay polling suppresses it so Browser/Name Prompt keep `Enter`, and the top bar owns a dedicated interaction focus scope captured while `TOP_BAR` keyboard focus is active and released when leaving (restoring saved focus even when another scope such as Explorer is open; entries are registered only in the top bar's own scope and never pollute foreign scopes). Update computes shared status/zoom/counter geometry before interaction and draw (draw reuses it, or recomputes only when update was skipped), and skipped-update frames clear transient hover/press/zoom state and unregister all `topbar` targets in `finish_frame`. Actions render icon-only at rest with no filled box in top, bottom, left, and right positions; circular hover/focus/pressed/active backdrops on top/bottom bars and rounded capsule backdrops on side rails use semantic theme tokens, explicit focus rings, per-state contrast-checked icons, and active indicator dots placed outside the backdrop/focus ring with contrast checked against the actual top-bar background. Tooltip labels/shortcuts live in update phase; zoom/counter controls share the interaction targets/states and shared `ui::icon_button_surface`/focus-ring helpers; explicit `expand` slots are a static visual-fixture/test state (`topbar-labels`) with no production trigger, and hover/focus never resize buttons or shift hitboxes. |
| Git, Connections, and Explorer (`src/git/*.c3`, `src/connections/*.c3`, `src/app/explorer*.c3`) | Git/Connections/Explorer push explicit `DOCK` layers with stable widget IDs and refreshed semantic targets (`git.*`, `connections*`, `explorer.*`) over visible rows/controls; Connections consistently uses motion-offset `content_panel_rect` for list/detail scroll, row/definition hits, targets, and draw, and clips detail hit/target rects to `detail_clip_rect`. Git modals (branch picker, error, discard confirm) push `OVERLAY`, ConflictView abort confirm pushes `POPUP`, and Diff/Conflict/History views push `OVERLAY`. Modal pointer availability is evaluated after the modal layer is pushed (not at the dock layer), so lower-layer consumption can be overridden while same- or higher-layer consumption blocks modal input; only the active modal surface registers targets (base panel/button/row targets are absent while a modal is open), and `git.remote.*` targets are registered only when `is_repo`. Git panel target cleanup is scoped to panel target names so active Diff/Conflict/History targets survive panel close/destroy. Pointer hover/press/click and wheel scroll route through shared pointer/clip/consumption APIs using shared list/detail clip geometry (`list_clip_rect`, `detail_clip_rect`, view body rects) for hits and draw; settings/buttons/rows style resolved hover/pressed state in draw (no draw-time polling), outside clicks on modals consume the press, ESC modal dismissal consumes the same-frame press so it cannot fall through, higher-layer consumption blocks outside dismissal, and focus capture/restoration covers open/close/destroy including nested Git branch/confirm and Conflict abort scopes released in LIFO order (including buried-scope release via the shared focus core). HistoryView intentionally adds mouse commit/file selection and double-click-to-open-diff alongside its keyboard paths. Existing keyboard shortcuts, keymaps, query/text editing, staging/commit/diff/conflict/branch actions, caching, and Explorer selection/open/close behavior remain unchanged. |
| Deterministic visual capture | `@frame_prepare` starts parked virtual input and interaction frames for `--visual-suite` and `--ui-matrix` with virtual window focus and a mocked clipboard (#679); deterministic pointer coordinates are supplied only for states that request hover, and `visual_suite_set_pointer_button` supplies one-shot press plus held button state for drag coverage. Physical pointer/window-focus state cannot affect migrated surfaces, and #679 routes remaining legacy pointer reads through `input::` wrappers. The visual fixture display root masks the temporary project path in browser/image-picker and resume-chooser rows (`/yun/visual-fixture`) so repeated captures are byte-deterministic. |

Remaining direct raylib/input hit tests live in the other panels/overlays
(AI panel, prompt, browser, and other menus' call sites through `Menu` are
covered), plus editor/model internals. They continue to work through existing
keymaps/input wrappers and should be migrated in follow-up slices using the
same rules; #679 routed legacy pointer reads through `input::`
wrappers and new shared UI code must not add new direct raylib hit tests or
focus flags. #677 migrated AI panel popup geometry/rows, loading glyph
(`loading_glyph_for`/`loading_glyph` in `motion.c3`), nested scissor clips, and
shared button/chip drawing to shared component helpers; #624 migrated the top
bar to the same core and added shared `ui::icon_button_surface`/focus-ring
helpers; remaining AI prompt/transcript rendering stays custom.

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
  `clipboard_read_text`) over `src/input/clipboard.c3` (mock/host-authoritative
  clipboard) until `std::gfx` owns clipboard. Copy returns a success boolean
  (stored-view match in mock/windowless modes, host write in real-window mode)
  and `ui::reset` resets clipboard state; the
  AI panel and project retain bounded in-memory fallbacks for windowless tests
  and store through this helper.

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
| Console output/terminal (`src/console/`) | Follow-up | Interaction/clip geometry and shared clipboard copy migrated under #705; the ANSI/terminal selection highlighting still uses the console selection contract, and the shared selectable-text primitive migration remains a later slice. |
| Settings descriptions/help text (`src/settings_panel/`) | Follow-up selectable | Keep row click/keyboard activation; add copy/selection to details/help batches. |
| Buttons, tabs, selectors, menu/palette/chooser rows, headers/footers, shortcut hints | Decorative/chrome | Activation labels and shortcut chrome; not selectable (row activation owns clicks). |
| Tooltips, auto-dismiss notifications, status/top-bar labels, minimap/card titles, editor gutter, empty-state hints | Intentionally transient/decorative | Auto-dismissing or activation chrome; no selection state. Persistent detail views for these should migrate when added. |

Remaining surface migrations are explicit follow-ups: Git views, Connections
details, Search/Problems/Symbols result text, Console selection migration, and
Settings details/help batches. Add selection to these through
`selectable_text_layout` + `selectable_text_input` rather than re-implementing
geometry; keep editor/Vim copy semantics unchanged.

## Shared components and layout (#677)

The #677 layer is a lean shared layer in `src/ui/` over the #675 interaction
core. It covers reusable layout/scroll/clip/elision helpers, the component state
contract with a registry that drives real capability/state masking, overlay
lists, menu items, shared control surfaces, and shared loading glyphs. Custom
surfaces (scrollable AI tabs, settings key cards, pickers, modals, prompt/
transcript, cards/folders/canvas/editor) stay specialized and are not forced
through generic widgets.

### Layout and text helpers (`src/ui/layout_box.c3`, `layout.c3`, `scroll_list.c3`)

- `Insets` (`insets_all`, `insets_xy`, `insets_sides`) and `rect_content`/
  `rect_inset_sides` define padding/content bounds without hard-coded colors;
  `ai_inset_rect` in `src/app/ai_panel_draw_layout.c3` delegates to
  `rect_inset_sides`.
- Pure `scroll_clamp`, `scroll_by_wheel`, and `scroll_reveal` are used by
  settings list scrolling; #625 adds shared spacing/typography/border/focus/icon
  tokens in `primitives.c3`, `panel_insets()`/`header_insets()`/
  `control_insets()`/`row_insets()`/`text_center_y()` here, and panel elevation
  tokens in `panel.c3`;
  `OverlayList` in `chooser.c3` owns row-based
  overlay/dropdown/chooser geometry, clamp/reveal, fractional-wheel
  accumulation, clip-aware hit testing, semantic target registration, and
  scrollbar drawing.
- `clip_draw_push`/`clip_draw_pop` maintain a bounded 8-entry nested draw
  scissor wrapper around the shared `yun::render` `RenderClipStack` (#692):
  pushes/intersections, canonical empty fallback, current clip, reset, and
  raylib scissor conversion (`render_clip_to_scissor` clamping/empty handling)
  delegate to `yun::render` so draw and interaction/hit-test clips share one
  semantic source of truth, while the draw wrapper retains its `CLIP_DRAW_MAX`
  = 8 cap and overflow depth accounting so paired pops stay balanced and #677
  tests remain stable. Each effective push reapplies the scissor, pop restores
  the previous clip or ends the scissor, and
  `clip_draw_reset` (called by `ui::reset`/`test_support::reset_ui`) ends an
  active scissor and clears the stack. It guards raylib scissor calls when no
  window exists for tests. `clip_draw_depth` includes overflow and
  `clip_draw_current` exposes the top stored clip (or the canonical empty
  fallback at depth zero) for tests; settings, AI panel, and component
  showcase use it for draw clipping.
- `TextElideMode` and `elide_text_mode` implement UTF-8-safe end/start/middle
  elision; `ui::elide_text` delegates to the END path so all existing UI text
  elision uses the shared implementation. Tests use deterministic synthetic
  glyph metrics to verify START/MIDDLE/END output stays within the requested
  width and preserves UTF-8 boundaries.
- Existing `layout.c3` header/footer/popover/panel helpers, `scroll_list.c3`
  integer-row lists/hold-repeat, and `overlay.c3` tooltip placement
  (`tooltip_rect_for_anchor`) remain the shared bases for those surfaces.

### Component state contract and registry (`controls.c3`, `component.c3`, `component_registry.c3`)

- `ControlState` covers `NORMAL`, `HOVER`, `PRESSED`, `FOCUSED`, `SELECTED`,
  `TOGGLED`, `DISABLED`, `DRAG`, `ERROR`, and `LOADING`; precedence is disabled >
  loading > error > drag > pressed > hover > selected > toggled > focused >
  normal. Legacy `Control`/`ControlInput`/`ControlFlags` carry the flags.
  `ButtonStyle`/`ChipStyle`/`ListRowStyle` provide drag/error/loading colors and
  contrast-checked error/loading/selected text tokens; `TextFieldStyle` covers
  background/border/focus/text/placeholder/caret/disabled rendering (no
  drag/error/loading fields or states), and `MenuItemStyle` covers
  normal/hover/pressed/selected/disabled/text/focus (no drag/error/loading
  fields; its descriptor excludes those states).
- `component_update(id, bounds, ComponentOptions)` is the shared interaction
  binding for controls: it registers an optional semantic target and focus
  order, records hover/press/click through `interaction_*`, consumes pointer
  events as requested, captures pointer drags for draggable controls, focuses
  focusable interactive controls on pointer press (disabled/loading controls do
  not focus), requests cursors/tooltips, and handles keyboard Enter activation
  for the focused widget. `ComponentState` exposes the resolved state plus
  hovered/pressed/focused/selected/toggled/disabled/loading/error/dragging/
  pointer-pressed/activated flags.
- `component_update_for(kind, id, bounds, options)` reads the component
  descriptor and applies its real capabilities/state mask before updating:
  non-focusable kinds cannot register focus, non-togglable kinds ignore
  `toggled`, and unsupported selected/disabled/drag/error/loading flags are
  cleared. Production palette rows call it with `LIST_ROW` and settings
  dropdown rows with `CHOOSER_ROW`.
- `component_registry.c3` exposes the compact descriptor policy table
  (`ComponentKind`, `ComponentDescriptor`, `COMPONENT_DESCRIPTORS`,
  `component_descriptor`) for the interactive control kinds `BUTTON`, `CHIP`,
  `LIST_ROW`, `CHOOSER_ROW`, `MENU_ITEM`, and `TEXT_FIELD`: only fields
  consumed by `component_update_for` are stored (`kind`, `focusable`,
  `togglable`, supported state mask). Chooser rows are non-focusable and do not
  advertise focus/drag; list rows do not advertise toggled; menu items advertise
  only rest/hover/pressed/focused/selected/disabled; text fields advertise the
  base states. Tests check descriptor policies and state-mask consistency.

### Shared components and surfaces

| Module | Contract |
| --- | --- |
| `button.c3`, `chip.c3`, `list_row.c3`, `menu_item.c3` | Shared controls support hover/pressed/focused/selected/toggled/disabled/drag/error/loading where modeled, draw error borders and consistently contrast-checked loading/error/selected text, and accept an explicit `focused` flag. `control_focus_visible(state, focused)` draws rings whenever focused (or state FOCUSED) unless disabled, independent of state precedence; `button`/`chip`/`list_row` pass `Control.focused`. `button.c3` also exposes `icon_button_surface` with circular/pill backdrops and shared `focus_ring_radius`/`focus_ring_circle` helpers used by top-bar actions and zoom controls. Menu items use `menu_item_state` precedence (disabled > pressed > hover > selected > focused > normal) and inset-aware row hit testing. |
| `chooser.c3` | `OverlayList` shared overlay/dropdown/chooser row geometry, clamp/reveal, fractional-wheel accumulation (only consumes full notches), clip-aware hit testing, target registration, and scrollbar drawing. `handle_wheel` is used by the settings dropdown (persisted `dropdown_wheel_accum`) and AI chooser/slash popups (`chooser_wheel_accum`/`slash_wheel_accum`), so fractional trackpad input accumulates across frames instead of truncating per frame. |
| `text_field.c3` | Shared single-line text-field chrome, caret/scroll/clipping/placeholder rendering and disabled/focused states used by palette, settings, findbar, search, symbols, git branch rename, and AI tab rename; callers own text input, and no separate selection/edit/clipboard implementation is kept. |
| `motion.c3`, `primitives.c3` | Reduced-motion-aware `loading_glyph_for`/`loading_glyph` used by the AI panel, plus existing `empty_state`/`empty_state_styled`/`loading_state` for empty/loading/error styling. |

Contrast tests loop every built-in theme and all four skin presets
(`classic`, `paper`, `blueprint`, `terminal`) and check actual style coverage:
error/selected/toggled text >= 4.5:1 and loading text >= 3.2:1 against its fill
for the button, chip, and list-row styles (including error-border tokens);
menu-item selected text vs selected fill, menu text vs hover fill, and
text-field text/caret vs background >= 4.5:1 plus placeholder vs background
>= 3.2:1. Text fields and menu items do not claim drag/error/loading style
states. Disabled text remains intentionally subdued. DPI/UI-scale tests check
shared style padding/radius/spacing scaling; `component-states` is captured at
the default theme/preset and 100% UI scale, while existing
`interaction-scale-125` and `interaction-menu-light` cover scale and
light-theme interaction states.

Component drawing uses existing `src/ui/` primitives and raylib remains the
compatibility renderer until #627 M3; no new direct raylib draw/input loops were
added to feature modules for migrated controls. Existing overlay animation,
themes, skins, cards/folders, canvas grid/arrows, minimap, and editor content
remain out of scope for generic widgets. Custom-drawn exceptions stay explicit:
cards/folders/canvas grid/arrows/minimap/editor content, style preset motifs,
editor/terminal rendering, AI prompt/transcript, scrollable AI tabs, settings
key cards, pickers/modals, and the remaining panel/overlay surfaces listed in
the migration map. search/symbols/problems/findbar (#699),
Git/Connections/Explorer (#700), and console/terminal (#705) were migrated
separately and are not part of #677's component migration.

### Migrated surfaces and parity coverage

- Settings panel (`src/settings_panel/{dropdown,selection,draw,draw_keys,draw_skin}.c3`):
  dropdown visible rows/clamp/scroll/row rects/hit testing/scrollbar and draw
  clipping use `OverlayList`, the nested draw-clip stack, and
  `component_update_for(ComponentKind.CHOOSER_ROW, ...)`; hit testing and
  drawing share the 3 px horizontal row inset. Pixel list scrolling uses
  `scroll_clamp`/`scroll_reveal`/`scroll_by_wheel`; dropdown wheel input uses
  `OverlayList.handle_wheel` with persisted fractional accumulation; key-chip
  chrome uses `chip_surface`. Keyboard navigation, focus capture, outside-click
  consumption, and popup ordering are unchanged.
- Palette (`src/palette/{update,draw}.c3`): list bounds, row hit testing, row
  rects, semantic row targets, and target prefixes use `OverlayList`;
  update-phase row hover/press uses
  `component_update_for(ComponentKind.LIST_ROW, ...)`; draw state uses strict
  `list_row_state` precedence; keyboard text/paste reads use `input::` wrappers.
  Existing `palette.row.*` target names/ids and golden visuals are preserved.
- Menu and AI context menu (`src/menu.c3`, `src/menu_draw.c3`,
  `src/app/ai_panel_{context_menu,view_popups,draw_geometry}.c3`): row geometry,
  inset-aware hit testing, and row drawing use `menu_list_row_rect`/
  `menu_list_row_at`/`menu_item_draw`; drawing uses `menu_item_state` so a
  selected disabled row draws disabled. Menu selection, disabled-row skipping,
  color swatches, and `menu.row.*` targets are unchanged.
- AI panel popups (`src/app/ai_panel_{draw_geometry,chooser,slash,context_menu,view_popups,view_body,view_prompt,draw}.c3`):
  chooser/slash runtime rows, scrollbar/hit testing, and fractional wheel
  accumulation use `OverlayList.handle_wheel` with persisted per-popup
  accumulation; context-menu rows use shared menu-item drawing/hit testing;
  scissor clips use the nested `clip_draw_push/pop` stack; loading glyph uses
  `loading_glyph_for`/`loading_glyph`; shared button/chip drawing handles
  header/send/stop/retry/chips. AI prompt/transcript rendering and input
  routing stay specialized.

Parity evidence: migrator tests pin production wrappers to independent,
hardcoded legacy formulas/insets/stride rather than recomputing through the same
shared helper: `test/settings_panel_test_components.c3` checks explicit
dropdown clamp examples, visible/row height/strides (28 px row, 4 px padding,
3 px hit/draw inset), and clipping; `test/palette_components_test.c3` checks
explicit list bounds/row offsets/target rects and strict state precedence;
`test/menu_components_test.c3` checks explicit row geometry, horizontal inset
rejection, color mapping, and state precedence;
`test/ai_panel_components_test.c3` checks explicit chooser/slash/menu row
coordinates, insets, hit acceptance/rejection, independent clamp formulas, and
loading glyph; existing menu/palette/settings/AI tests and golden visual states
remain the integration gate. `test/input/components.input` exercises palette row
targeting/hover/clip, settings transition, and a second palette row hover end
to end.

Component tests: `test/ui_components_layout_test.c3` (insets/content bounds,
scroll helpers, nested clip intersection/depth/overflow/reset, synthetic-metric
START/MIDDLE/END elision with exact multibyte UTF-8 outputs and width checks,
tooltip placement, loading glyph/reduced motion, DPI scaling),
`test/ui_components_test.c3` (registry policy/state-mask consistency,
`component_update_for` masking, extended state precedence, focus ring visibility
helper, actual style contrast across all themes/presets, UI-scale style checks),
`test/ui_components_interaction_test.c3` (component hover/press/click/keyboard/
focus/drag/error/loading/clip/target flows, click-to-focus policy including
non-focusable/disabled cases, buried focus-scope release, `OverlayList`
geometry/fractional wheel/targets, menu item geometry/inset/state). Settings and
AI component tests also cover fractional wheel accumulation through the
production dropdown/chooser/slash paths. Text-field selection/edit/clipboard
helpers were removed after review because no production field used them;
`text_field.c3` remains shared rendering/input chrome.

Visual state: `component-states` is appended at index 80 and draws the shared
component showcase with semantic target `component.showcase`: buttons (all 10
states plus hover+focused and selected+focused), chips (all 10 states plus focus
combos), list rows (all 9 supported states plus selected+focused), menu items
(rest/hover/pressed/focused/selected/selected+focused/disabled), chooser/overlay
list with scrollbar, active and disabled text fields, shared empty/loading/error
views, tooltip placement, and nested draw clip plus scroll-area clipping. #625
adds a compact typography-scale strip (micro through heading) and refreshes
shared surface spacing/border/elevation styling while keeping the state count
unchanged. #624
appends top-bar states at indices 81-85 for hover, focus, pressed, selected
(light + active Explorer), and left-rail hover coverage, bringing the suite to
86 states; the pre-existing states refresh their top-bar chrome intentionally
and the new top-bar goldens/snapshots were reviewed manually. #629 later
appends six opt-in glass/fallback/liquid/skin-dpi states at indices 86-91 for
92 total while keeping the existing 86 states/goldens unchanged at the default
setting.

## Semantic layer, accessibility, and inspector (#678)

### Semantic node contract (`src/ui/semantic_*.c3`)

The semantic layer is a backend-neutral bounded registry in `yun::ui` layered
over the interaction core, shared components, app surfaces, and selectable text.
It lives in `semantic_model.c3` (roles/states/actions/options/node model),
`semantic_text.c3` (strict UTF-8 sanitizing/bounded fixed-string copying,
UTF-8-boundary excerpts, and fallback/indexed keys), `semantic_tree.c3`
(registration/update/unregister/count/state slices), `semantic_state.c3`
(finalization, live states, inert propagation, modal gating),
`semantic_focus.c3` (scope-aware focus order/apply), `semantic_actions.c3`
(bounded queued actions, identity validation, expiry), `semantic_dump.c3`
(deterministic JSON/text dump and tree signature), and `semantic_targets.c3`
(target lookup/unregister slices shared with the interaction target registry).
It does not own input or rendering.

- Every node has a stable `WidgetId` identity, captured focus-scope token,
  optional explicit key, role, name, value, hint, state/action masks, logical
  `Rect` bounds, a `world_space` flag, parent widget link, `order`, and optional
  `label_for`/`controls` relationships. Keys and text are stored in fixed-size
  sanitized buffers: a strict UTF-8 decoder validates lead/continuation bytes,
  overlong/surrogate/range limits and drops invalid bytes without OOB reads,
  strips ANSI/control bytes, and truncates on UTF-8 boundaries; bounded excerpts
  use `semantic_utf8_excerpt_len`. If no target/explicit key exists,
  registration assigns a deterministic `w:<layer>:<local>` fallback. Registered
  keys are expected to be unique; app collectors use the real interaction widget
  IDs for list/row nodes so generic target fallback does not duplicate them.
  Parent/child traversal is computed from parent links and sorted by
  `(order, id)`, so snapshots and length-separated tree signatures are
  deterministic independent of draw/registration order.
- Roles: `root`, `panel`, `dialog`, `list`, `list_item`, `button`, `checkbox`,
  `toggle`, `slider`, `tab`, `tab_list`, `menu`, `menu_item`, `text_field`,
  `text`, `document`, `card`, `folder`, `editor`, `canvas`, `toolbar`, `status`,
  `tree`, `tree_item`, `scroll_area`, `separator` (plus `none`/`count`).
  States: `focused`, `hovered`, `pressed`, `selected`, `toggled`, `disabled`,
  `expanded`, `editable`, `multiline`, `required`, `invalid`, `loading`,
  `read_only`, `modal`, `inert`, `hidden`, `active`, `dragging`. Actions:
  `activate`, `press`, `toggle`, `focus`, `copy`, `select`, `expand`,
  `collapse`, `set_value`, `dismiss`. `SemanticOptions.actions` is raw/explicit
  (`0` means non-actionable); callers that want role defaults set
  `default_actions = true` (component/app collectors compute actions explicitly,
  and preview/diff/text documents expose only copy/focus where appropriate).
- The semantic registry/action queue itself uses fixed pools (384 nodes/32
  queued actions) and does not allocate on the normal frame path. App
  collectors are on-demand (input-script mode, `--semantic-dump`, an attached
  bridge consumer, or F3) and may use temporary pool allocators for bounded
  formatting/excerpts; JSON/text/accessibility dumps allocate when requested.
  `semantic_begin_frame` (called from `interaction_begin_frame`) drops
  per-frame nodes and expires queued actions at the next frame begin after the
  one-frame delivery window; `semantic_finalize`, bridge sync, and dumps do not
  prune queued actions, so a consumer later in the delivery frame still
  receives them. `ui::reset`/`interaction_reset` clears nodes/pending; target
  unregister/prefix removes matching nodes (target refreshes do not cancel
  queued actions, which are validated at dispatch instead). Registration is
  update-by-id.
- `semantic_finalize` recomputes live states from interaction truth on every
  call (clearing prior `focused`/`hovered`/`pressed`/`dragging`, so stale
  multi-focus cannot persist), propagates `inert` to descendants (derived
  inert), and gates background nodes as inert whenever an active non-inert
  `modal` root exists. Blocking states (`disabled`, explicit/derived `inert`,
  `hidden`, `loading`) mask effective actions to zero; action dispatch rejects
  them, focus traversal skips them, and inspector output reports
  `actionable: false` with empty `actions`. Base panel/settings/AI roots stay
  non-inert while their active popup/dropdown/picker child remains actionable;
  background siblings (including canvas/cards/editor/console/Connections/
  Explorer under Git modals or overlays) are inert.

### Integration and emitted semantics

- Shared components: `component_update`/`component_update_for` map
  `ComponentKind` to roles/actions (`BUTTON`/`CHECKBOX`/`LIST_ITEM`/
  `MENU_ITEM`/`TEXT_FIELD`), emit label/value/hint/parent/order/state/action
  snapshots, clear focus actions for non-focusable kinds, clear toggle actions
  for non-togglable kinds, and expose `ComponentOptions` semantic overrides
  (`semantic_key` for identity keys without a hover target, label/value/hint/
  role/actions/parent/order, and explicit zero-action masks) for production
  callers. Palette row updates pass command label/description/shortcut.
  Palette/dropdown hovered-row `component_update_for` calls use the collector's
  indexed identity key so queued row actions consume through the component
  activated path, while non-hovered rows use the visible-row identity loop.
  Shared buttons/chips/list rows/choosers/menu items/text fields are covered by
  the component contract and tests; the visual `component-states` showcase is a
  draw-only style fixture (no semantic nodes are emitted for it).
- App collectors (`src/app/semantics*.c3`, invoked after update phases and before
  drawing only when input-script mode, `--semantic-dump`, an attached bridge
  consumer, or F3 diagnostics needs the tree; tests call them directly) emit
  representative custom-drawn UI without changing canvas/editor rendering or
  input:
  - Canvas/project: canvas region, visible folders/cards (bounded to 32/64,
    selected/expanded/invalid/inert states, path values, activate/press/focus/
    copy), and the focused open card editor/preview document with a
    UTF-8-boundary excerpt, editable/multiline/read-only states, focus/copy/
    set_value actions. In focus mode non-drawn folders/other cards are omitted;
    preview documents are read-only only (never editable). Canvas is inert
    whenever an exclusive overlay/modal owns input.
  - Palette, menus, settings: dialog/list/field/tabs/scope toggles/key filters/
    rows/dropdown popups (including settings image-picker dialog/rows) with
    labels, query/value text, descriptions, selected/disabled/inert states, and
    actions. Settings base content becomes inert while its dropdown/image picker
    is open; the settings dialog root stays active and popup rows are active
    children. Settings tabs/scopes/filters/rows/dropdown/picker rows expose
    focus actions where focusable. Tab select activates the page, scope/filter
    actions switch scope/filter, field press focuses the query field, settings
    rows expose activate/press/select/focus (INT/FLOAT activation steps the
    value) without advertising unsupported set_value, and image-picker rows
    consume select (selection/preview) and activate/press (navigate/choose).
  - AI panel: panel, close/diff/tab/new-tab/chip/add-chip controls, prompt text
    field (value exposed), transcript document (bounded sanitized value,
    copy/focus, selection state), diff document, selectors, send/stop/retry/
    permission/diff footer buttons, status node (permission/status use distinct
    IDs from new-tab/send), and context-menu/slash/chooser popups with unique
    indexed keys. Opening a popup marks base panel controls inert; the panel
    root and popup rows remain active. Permission titles/commands and diff
    titles are exposed as values/hints.
  - Top bar (#624): `topbar` toolbar panel, visible `topbar.action.<index>`
    buttons (labels/shortcuts/descriptions, parent/order, states, and focus
    actions while the top bar owns its focus scope) emitted through
    `component_update_for`, plus `topbar.zoom.out`/`pct`/`in` and
    `topbar.problems` controls. Semantic activation on top bar actions is
    honored by `TopBar.update_interaction` (returns the command id), and
    zoom/counter controls consume identity-validated semantic actions. Top bar
    focus sync preserves a semantically focused action widget once and adopts
    it as `TopBar.selected`, while generic focus traversal remains
    selected-driven; its status text remains non-interactive custom draw.
    Generic target fallback allows the `topbar` prefix as a safety net for
    remaining top bar targets.
  - Console/Git/Connections/Explorer plus search/symbols/problems/findbar/prompt
    overlays: panel/dialog containers, text fields with current values, document
    nodes with owned/sanitized bounded output/terminal/details values (owned
    fixed buffers, not closed temp-pool strings), explicit search list/rows
    with preview/path/selected state (starting from the visible scroll window
    without scanning all preceding matches each frame) and symbols list/rows,
    connections/explorer list nodes using the real interaction widget IDs, rows
    with selected/disabled/expanded/conflict states, and modal dialogs (Git
    branch/error/confirm, search/symbols/problems/findbar etc.). Git modal
    controls are explicit children of the active dialog (branch list/rows/
    switch/new or create/cancel field/buttons, discard/cancel, error dialog
    dismiss) with focus actions and queued-action dispatch in the Git modal
    update path; Git modals inert the whole workspace background (canvas/
    cards/editor/console/Connections/Explorer). Generic target fallback emits
    remaining registered targets with friendly labels and role/action
    heuristics, gated by the active surface prefix, skipping already-emitted
    IDs/keys.
- Focus and keyboard reachability stay on the existing interaction core:
  `semantic_focus_order` returns actionable nodes exposing `focus` ordered by
  `(order, id)`, restricted to the current `interaction_focus_scope()` (nodes
  capture their scope token at registration and focus entries for another scope
  are excluded); `semantic_focus_next` registers the chosen node in the current
  interaction focus entries when absent and sets interaction focus with
  wrap/backward traversal. Shared components keep using
  `interaction_focus_register`/`interaction_focus_handle_input` and visible
  focus rings. Production keymaps and text editing remain unchanged; semantics
  enriches and does not steal input. `focused` states come only from interaction
  truth during finalization so sidecar top-level focus and node focus agree.
  Semantic action dispatch maps back into existing paths: `focus` sets
  interaction focus (scope/entries aware), `copy` routes sanitized node values
  through shared clipboard, and `activate`/`press`/`toggle`/`select` queue
  bounded actions that deliver for one frame (expiring only at the following
  frame begin, not during finalize/dump/bridge sync) and carry the node key
  plus identity hash. Dispatch validates key/identity/actionability at the
  current node (or caller-supplied current row identity) and drops stale queued
  actions; shared components, palette rows, menu rows/swatches, settings
  panel controls/rows/dropdown/picker rows, top bar actions/zoom/counter, Git
  modal controls, and `component_update_for` activation are wired to existing
  command/input paths. Remaining custom surfaces keep existing activation paths
  and do not yet consume queued semantic actions (explicit follow-up).
- Readable/selectable text nodes expose sanitized bounded values (editor
  excerpt, AI transcript/diff document, console output/terminal line,
  connections details, Git commit message, fields/prompts); values are not
  persisted and are bounded by fixed node buffers.
- Explicit collector gaps (not yet emitted as semantic nodes): browser dialog,
  Vim `:` command line, Git diff/conflict/history views beyond the Git modal
  dialogs, Lua mod overlays, top bar status text (interactive top bar
  actions/zoom/counter are emitted), toasts/tooltips, and the draw-only
  `component-states` showcase. These remain follow-ups alongside custom-surface
  action consumption and browser/vim command-line focus wiring.

### Inspector and diagnostics

- `--semantic-dump=<path>` writes an opt-in accessibility report JSON
  (`accessibility_bridge_dump_json`) at session finish after starting a parked
  interaction frame and collecting the final tree. It includes platform,
  bridge status/capabilities/revision/update counts and the semantic tree, is
  read-only, escaped JSON, and reduced-motion-safe.
- Deterministic input scripts: `snapshot <name>` also writes
  `snapshots/<name>.semantic.json` (`ui::semantic_dump_json`) beside the
  existing visual snapshot without changing the visual snapshot schema or
  golden outputs. Scripts can assert semantics with
  `assert semantic <key> <field> <value>` (values may be quoted with `\n`/escape
  decoding) where field is one of `role`, `name`,
  `value`, `hint`, `focused`, `disabled`, `selected`, `editable`, `actionable`,
  `action`, `exists`, `count`, or `actionable_count` (for counts use any key,
  e.g. `-`; `exists` accepts the same on/off/true/false boolean forms everywhere).
  `test/input/semantics.input` is a keyboard-only palette/settings/editor
  scenario with semantic assertions and sidecar snapshots. `scripts/visual-check.sh`
  replays both `test/input/topbar.input` and `test/input/semantics.input` in
  isolated environments, checks the semantic sidecars, and runs a
  `--selftest --semantic-dump=<path>` smoke that validates the CLI dump file.
- F3 diagnostics shows semantic node/actionable counts and the bridge status;
  JSON/text dump APIs (`ui::semantic_dump_json`, `ui::semantic_dump_text`) back
  tests and issue reports (text dump quotes/escapes key/name/value/hint/control
  bytes). The visual suite has 92 states (86 pre-#629 states including #624
  top-bar states and intentional top-bar chrome refreshes, plus the six #629
  glass/fallback/liquid/skin-dpi states); the semantic layer adds no golden or snapshot
  changes; semantic sidecars/dumps are separate read-only outputs.

### Accessibility bridge boundary (`src/accessibility/`)

The first platform bridge path is an AccessKit-style adapter boundary with
capability detection and graceful fallback:

- `model.c3` defines platform/status/capability types, an
  `AccessibilityAdapter` callback interface (`connect`/`disconnect`/`update`/
  `announce`/`focus`), and injectable environment detection
  (`AccessibilityEnvironment`: `NO_AT_BRIDGE` and session-bus presence via
  `DBUS_SESSION_BUS_ADDRESS` or `XDG_RUNTIME_DIR/bus`). Capabilities separate
  `session_bus` (bus detected) from `atspi` (AT-SPI transport supported, currently
  false because no D-Bus transport is implemented); `native_transport` only
  reports true for a connected adapter.
- `bridge.c3` owns the state machine (`disabled`, `unsupported`, `unavailable`,
  `connected`), publishes the semantic tree through the adapter only when the
  deterministic tree signature changes (monotonic revision, bounded update
  counts), forwards focus-change and announcement events, and keeps the
  inspector working when no transport is available. Connecting or
  reconnecting/clearing an adapter resets published state so the current
  unchanged tree is sent to the new adapter; disabling disconnects the adapter
  and enabling reconnects the stored adapter (recording connect failure as
  unavailable with inspector fallback); failed `update` calls are counted and
  retried rather than marked published. Dump JSON escapes adapter/detail
  strings and reports actual capabilities. No native libraries are linked and no
  workflow/platform dependency is added.
- Honest scope: the built-in Linux path is capability detection + adapter
  boundary; a detected AT-SPI session bus reports `unavailable` with a detail
  that D-Bus transport is not implemented, and `session_bus`/`atspi`
  capabilities stay distinct. macOS AXUIElement and
  Windows UI Automation bridges are unsupported follow-ups, and Yun does not
  claim complete screen-reader support. Tests use deterministic injected
  environments and a recording adapter to verify connect/failure fallback,
  reconnect initial publish, enable-after-disable reconnection/failure,
  failed-update retry, revisioned updates, focus/announcement forwarding, JSON
  escaping, and dump capabilities.
- Follow-ups: implement the AT-SPI D-Bus transport behind this adapter
  (runtime-detect, sanitizer-clean), add macOS/Windows adapters, wire live
  screen-reader announcements and custom-surface action consumption, emit the
  documented unmigrated surfaces, and migrate remaining legacy panels/editor
  focus traversal into semantic order. The semantic layer draws nothing, so
  existing DPI/contrast behavior and visual goldens are unaffected; semantic
  bounds use the same logical/widget geometry and `world_space` flag as
  interaction targets, and the shared component DPI/contrast tests remain the
  rendering/accessibility gate.

## Minimal visual system (#625)

### Audit findings and applied pass

The pre-#625 audit found mixed scales rather than isolated bugs: Settings used
18-22 px headings/values next to 10-15 px panel text in AI/console/Git and 14-18 px
overlay titles (Problems 18, Connections 17, Search/Symbols 15, Palette/Menu 16);
row text ranged from 13 px to 20 px. Spacing/insets varied between 4, 6, 8, 10,
12, and 14 px with panel headers at 10 px and list rows/chips at 8 px. Shared
radii already followed the style profile (`row_radius` for controls/rows/fields,
`style_panel_radius` for overlays), but docked Git/Explorer/console panels mixed
profile-rounded corners with flush edges. Border/focus weights were duplicated
as raw 1.0/1.3/1.5/1.8 values. `panel_shadow_styled` expanded every soft-shadow
layer equally on all four sides, which contradicted the documented one-light
direction (down/right) and made floating panels look haloed. Selected-state
contrast was inconsistent in Search/Symbols (selected rows kept unselected text
colors), Connections always painted focus-colored borders/bars regardless of
focus level, and selected AI tabs used a full focus-colored outline instead of a
selection indicator. Icon boxes mixed 16/18/20 px call sites.

The pass defines shared semantic tokens in `src/ui/primitives.c3` and
`src/ui/panel.c3`, then applies them through existing `yun::ui`/style/theme APIs:

| Token group | Values / helpers |
| --- | --- |
| Spacing | `SPACE_2/4/6/8/10/12/16`; `PANEL_PAD=10`, `CONTROL_PAD_X=8`, `CONTROL_PAD_Y=4`, `ROW_PAD_X=8`, `ROW_GAP=8`, `HEADER_PAD_X=10`; `panel_insets()`, `header_insets()`, `control_insets()`, `row_insets()`, `text_center_y()` in `layout_box.c3` (used by shared button/chip/text-field/list-row padding, panel header/footer/section padding, and search popover content padding). |
| Typography | `TYPE_MICRO=10`, `TYPE_CAPTION=11`, `TYPE_SMALL=12`, `TYPE_BODY=13`, `TYPE_LABEL=14`, `TYPE_TITLE=16`, `TYPE_HEADING=18`; `type_micro()` ... `type_heading()` route through `tpx`, so UI scale/font size/DPI and exact-pixel font atlases keep working. |
| Radii / borders / focus | Style-profile radii stay authoritative (`row_radius`, `style_panel_radius`, `style_card_radius`); `BORDER_HAIRLINE=1`, `BORDER_STRONG=1.5`, `FOCUS_RING_WIDTH=1`, `FOCUS_RING_HALO_WIDTH=2` replace duplicated raw strokes in shared controls and focus rings. |
| Icons | `ICON_CHEVRON=10`, `ICON_INLINE=14`, `ICON_BODY=16`, `ICON_ACTION=18`; call sites still pass through `icons::icon_size`/`icon_stroke` for minimum optical sizing. |
| Elevation | `PanelElevation.LOW/MEDIUM`, `PanelElevationStyle` (`dx/dy/spread/min_alpha`), `panel_elevation_style()`, `ELEVATION_MIN_ALPHA=50`; `panel_shadow_layer()` computes the three shared down/right layers (`style::shadow_layer_rect`/right/bottom strips, flat small-radius fallback) and `panel_shadow_styled()` draws them with theme shadow tokens. Panels/menus use LOW and modals/overlays MEDIUM; tooltips remain border-only. |
| State surfaces | Existing semantic `Theme` tokens remain the single source (`control_*`, `list_*`, `chip_bg`, `focus_ring`, `panel_*`, `header_*`, `separator`, `shadow`, `tooltip_*`), synchronized by `style_prepare_chrome` and `style_prepare_content_theme` for every theme/preset/skin. No parallel theme system or hard-coded theme colors were added. |

Applied surfaces: Settings modal (sidebar/title/search/rows/keys/skin/dropdowns
and footer now share the type scale and alignment; events/actions/order and
shortcuts are unchanged, while text-derived Settings filter and key-chip hit
rects now follow the smaller `type_body`/`type_small` tokens and are pinned by
tests), Git/Connections/Explorer/Console/Search/Symbols/Problems/Findbar,
Palette/Menu/context menus/dropdown/chooser rows, AI panel (tokens keep the
configurable AI font scaling; selected tabs use an accent underline contrasted
against the composited selected-tab fill instead of a full focus outline;
panel/body borders use hairline tokens), top bar status and expanded-label
chrome, image picker/browser/update notice, diagnostics/loading overlays, hover/
completion text sizes, problems tooltip line height, and shared
button/chip/list-row/menu-item/text-field surfaces. Menu width is measured with
the same `ui::type_label()` used for drawing. Connections selected list/usage
rows draw the selection bar without a border when unfocused; the list row adds a
`BORDER_STRONG` focus border only when the list level is focused, the usage row
adds it only when the detail level is focused, and the detail card keeps a
hairline border when unfocused (`BORDER_STRONG` when detail-focused), with
shared directional LOW elevation for the detail card; row/detail title/meta
colors are contrasted against the actual row/card fill, and usage snippet base
text stays `panel_text`-contrasted so the import accent remains reserved for
emphasis. Search/Symbols selected rows use
`list_row_text_color` and route selected/hover/pressed state through tested
helpers; Search/Symbols/Problems rows center on their row geometry. Explorer
active-canvas files without an Explorer row selection use the same selected fill,
text, and icon colors as selected rows. Git and Explorer are flush, square
docked panels and the full-width console uses square docked corners, matching
their screen-edge placement.

### Intentional exceptions and follow-ups

- Cards, folders, canvas grid/arrows, minimap, editor content, terminal grid,
  rich AI transcript/prompt rendering, and style motifs remain custom-drawn.
  Card/folder radii, borders, and shadows stay style-owned (`classic`, `paper`,
  `blueprint`, `terminal`): Blueprint/Terminal intentionally use square corners
  and heavier/directional shadows; light direction remains down/right. The #625
  pass does not replace style motifs or wallpapers.
- Remaining raw typography metrics are explicit content/silhouette exceptions:
  card title/body/badge text (`src/card/{title,draw}.c3`), folder/canvas labels
  (`src/project/{draw,folder_geometry,folder_draw}.c3`), canvas import connector
  labels (`src/imports/draw.c3`), editor/terminal glyphs, AI prompt/rich
  transcript line heights and compact permission labels
  (`src/app/ai_panel_{style,view_prompt,view_approval}.c3`), hover line height
  (`HOVER_LINE_H * text_scale`; hover/completion text sizes use tokens), and
  style motifs. These keep specialized layout/parity contracts; Settings filter
  and key-chip hit rects intentionally follow the shared glyph scale rather than
  legacy 14/15 px chip metrics.
- Docked Git/Explorer/console panels intentionally keep square corners at
  screen edges; floating panels/menus/palette/modals use the style panel radius.
- Disabled text remains intentionally subdued (contrast policy documented in
  `yun-ui-components`); error/loading/focus states keep their existing
  contrast floors. Consistent overlay enter/exit animation remains deferred
  under #443; Vulkan/WebGPU backends remain out of scope for #621/#627 and the
#629 opt-in glass slice is implemented above (cards/folders and windowed
Vulkan backdrop capture remain follow-ups).

### Visual verification notes

`component-states` keeps its index/count and now includes a compact typography
scale strip (micro through heading) in the left column next to the existing
component state grids. The pre-#629 86-state count was unchanged by #625; #629
later appended six glass/fallback/liquid/skin-dpi states for 92 total. Goldens refreshed for the
intentional pass (45 states): `ai-chat-streaming`, `ai-context-menu`,
`ai-diff-preview`, `ai-focus-resize`, `ai-model-picker`, `ai-permission`,
`ai-resume-chooser`, `ai-rich-transcript`, `ai-slash-menu`,
`ai-transcript-selection`, `ai-transcript-selection-light`, `browser`,
`component-states`, `connections`, `connections-details`, `console`,
`console-shell`, `explorer`, `findbar-panned`, `focus-connections`,
`image-picker`, `interaction-hover`, `interaction-menu`,
`interaction-menu-light`, `interaction-palette-disabled`,
`interaction-palette-empty`, `interaction-scale-125`, `menu-image`,
`notifications`, `palette`, `palette-image`, `panel-blueprint`, `panel-paper`,
`panel-paper-light`, `panel-terminal`, `problems`, `search`, `settings`, `skin`,
`symbols`, `terminal`, `theme-dropdown`, `topbar-labels`, `topbar-selected`,
`update-notice`. Canvas/card/folder/style-only states stay byte-identical.
Before/after review covered dark/light settings and dropdowns, Paper/Blueprint/
Terminal panels, Connections list/detail focus, Explorer, console, AI
streaming/permission, palette/menu disabled/light states, narrowed menu width,
notification toast, image picker/browser, update notice, scale-125, and
`component-states`; repeated captures were checked for deterministic byte
output.

## Optional glass materials (#629)

Glass is opt-in through `app.glass` (**Appearance > Interface**; enum `off`
default, `frosted`, `liquid`), applied in `apply_settings` through
`ui::set_glass_mode`. The default `off` preserves the 86 pre-existing visual
states and goldens; six new states are appended at indices 86-91
(`glass-panel`, `glass-overlay`, `glass-panel-light`, `glass-fallback`,
`glass-liquid`, `glass-skin-dpi`) for 92 total.

### Supported surfaces and fallback

- Rounded `ui::surface_draw` calls for `skin::SurfaceId.PANEL` and
  `skin::SurfaceId.MENU` with radius above 0.5 px draw through
  `ui::glass_try_surface` into `render::render_glass_draw`: settings modal,
  palette, menus/context menus, tooltips (which use the panel radius), AI/
  Connections/browser/notifications/update notice, and docked panels using a
  rounded panel style. `blueprint` and `terminal` presets use
  `panel_radius = 0`, so their square panels/menus, flush zero-radius docked
  edges, headers (`surface_draw_top`), app background/topbar, cards/folders/
  editor content, and other custom-drawn surfaces fall back to their current
  surfaces (documented exceptions; glass tokens are still computed for every
  theme/preset, and card/folder/editor/square-surface glass adoption is a
  follow-up under later M3/#716/#702 work).
- Automatic fallback to the existing opaque/translucent fill + skin draw path
  happens when `app.glass` is off, the renderer/backend/capability/window is
  unavailable, shader setup fails, a rect is invalid/offscreen, the
  six-surface frame budget is exceeded, or `liquid` is selected while reduced
  motion is active (`app.animations = false`). Every attempted supported
  surface fallback is counted and its detailed reason is preserved (`shader_failed`,
  `backend_unsupported`, `capability_missing`, `no_window`, `invalid_rect`,
  `surface_budget`, `reduced_motion`, etc.); `glass_status` exposes that
  detail instead of masking it. `frosted` is static (no animation) and remains
  available under reduced motion; `glass-fallback` exercises `liquid` with
  reduced motion and asserts `configured = liquid`, `effective = off`,
  `reason = reduced_motion`, zero glass draws/captures, and counted
  `fallbacks`. `glass-liquid` captures active `liquid` with animations enabled
  (non-reduced motion) and `glass-skin-dpi` captures 125% scale with a panel
  skin image.
- Glass only paints the surface background before text/controls. Interaction
  layers, semantic nodes, focus rings, selections, DPI/logical coordinates,
  scrims, and text contrast policies are unchanged. Skin wallpapers/scrims
  still compose over glass through `skin::draw_screen` (glass backdrop, then
  skin image/scrim, then panel ornament/border and content).
- Per-surface fills are preserved: `theme::glass_surface_tint` starts from
  the passed fill (panel background/alternate, tooltip, notification
  `notice_bg`, AI opacity-scaled `panel_bg_alt`, or skin-panel alpha),
  preserves its color/alpha delta and scales requested strength by fill
  alpha/opacity, then raises alpha (or shifts toward polarity only if needed)
  until all contrast floors pass. Per-surface state/opacity therefore remains
  visible while low opacity/translucent fills are clamped to the contrast-safe
  floor rather than producing unreadable glass.
- Modes: `frosted` uses 12 px pre-blur, no refraction, edge highlight 0.6;
  `liquid` uses 16 px pre-blur, refraction 4, edge highlight 0.85 (a static
  stronger glass preset, no time-based animation, and falls back on reduced
  motion).
- Theme tokens: `Theme.glass_tint` and `Theme.glass_edge` are computed by
  `theme::prepare_glass_tokens` during theme build and `style::sync_chrome`,
  adapting to every theme and skin preset. `glass_tint` starts from the
  effective panel background and uses the smallest alpha >= 200 (with up to a
  full shift toward the theme's light/dark polarity extreme when needed)
  that keeps `panel_text >= 4.5:1`, `panel_dim >= 3.2:1`,
  `focus_ring >= 3.0:1`, `panel_header >= 4.5:1`, `panel_disabled >= 2.2:1`,
  and `selection_text >= 4.5:1` over worst-case composites (analytically over
  the full backdrop interval and in tests over a grid of pure black/white and
  representative midtone/saturated backdrops); `glass_edge` is
  contrast-ensured >= 2.0:1 over all such composites. The fallback candidate
  is also contrast-checked. `test/ui_glass_test.c3`/`test/ui_glass_helpers.c3`
  cover every built-in theme, all four skin presets (`classic`, `paper`,
  `blueprint`, `terminal`), and panel/menu/tooltip/notice/AI-opacity fills.
  With the setting off, these glass tokens are unused and existing surface
  rendering/goldens are unchanged.
- Performance/budget: at most one bounded screen capture every two frames
  (contiguous-frame cache reuse only; even/odd first draw covered; first glass
  after a gap or resize recaptures), bounded FBO blit/downsample to 320 px /
  65536 pixels and bounded readback (<= 256 KiB; no full-screen CPU copy),
  rect validated before capture, partial offscreen rects sampled with edge
  clamping rather than stretched, per-surface 128x128 bilinear crop +
  separable CPU box pre-blur (radius 1..3 derived from `blur_radius`), one
  reusable texture upload (<= 64 KiB) per surface, and at most six glass
  surfaces per frame. The `GLASS_BACKDROP` material shader has a bounded
  5-tap blur with a single-tap fast path; the production compatibility draw
  uses single-tap tint/edge/refraction after pre-blur. All cached buffers,
  capture target, texture, and shader release on shutdown/reset. Measured
  opt-in software-GL render-benchmark overhead with the full Settings panel
  open is recorded in `docs/rendering-backend.md`; the default render
  benchmark stays unchanged. See `docs/rendering-backend.md` for the
  material/backdrop pipeline and limits.
- Snapshot and harness: only glass-configured states include the optional
  `glass` snapshot object (`configured`, `effective`, `reason`, `supported`,
  `captured`, `frame_surfaces`, `max_surfaces`, `backdrop_width/height`,
  `surface_texture_size`, capture/upload/draw/fallback/shader counters), so
  existing 86 snapshot JSON files stay byte-identical. The shared settings
  panel visual states open **Appearance** with the glass filter so the new
  setting row is visible. `scripts/visual-check.sh` validates active frosted
  states (including `glass-skin-dpi` scale/skin), active liquid
  (`glass-liquid` non-reduced motion), and the reduced-motion fallback state
  (counted fallbacks). Tests:
  `test/ui_glass_test.c3`, `test/ui_glass_helpers.c3`,
  `test/glass_app_test.c3`, `test/render_glass_test.c3`,
  `test/render_glass_opengl_test.c3`,
  `test/render_glass_opengl_failure_test.c3`,
  `test/render_glass_opengl_backdrop_test.c3`,
  `test/render_glass_opengl_backdrop_pixels_test.c3`,
  `test/render_glass_opengl_ui_test.c3`,
  `test/render_glass_vulkan_test.c3`,
  `test/render_glass_vulkan_failure_test.c3`, shared
  `test/render_glass_helpers.c3`; smokes offscreen/Vulkan/OpenGL draw and
  pixel-check glass.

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
6. Use shared `ui::` control/row/surface helpers for visual states and the #625
   spacing/typography/border/focus/icon/elevation tokens instead of new raw
   metrics; keep hover, pressed, selected, focused, and disabled states
   consistent with existing themes/skins.
7. Add pure deterministic tests for new routing/state transitions and refresh
   visual states/goldens when drawing changes. Do not rely on physical pointer
   position in visual captures.

## Deterministic interaction harness (#679)

### Semantic targets

`interaction.c3` keeps a bounded target registry (`interaction_register_target`,
`interaction_register_target_indexed`, `interaction_unregister_target`,
`interaction_unregister_target_prefix`, `interaction_target_rect`,
`interaction_target_center`, `interaction_target_find`,
`interaction_widget_name`). Targets associate a stable `WidgetId` with a
semantic name and the current logical `Rect`; they persist across frames until
updated or unregistered and reset with `ui::interaction_reset()`.
`Palette.update` clears `palette.row.*` and re-registers `palette`,
`palette.field`, `palette.list`, and the currently visible
`palette.row.<index>` targets after filtering/scrolling; `menu_register_targets`
(`src/menu_targets.c3`) clears `menu.row.*`/`menu.swatch.*` and re-registers
`menu`, `menu.row.<index>`, and color `menu.swatch.<index>` targets for each
`Menu.update`; both unregister their prefixes on close. `Palette.update` also
focuses `palette.field` and resolves hover/press in update phase (draw only
styles the resolved row); the AI panel clears/registers `ai.close` and records
its close-button hover in the update phase (`ai_panel_sync_interaction_targets`,
cleared at the top of `@overlay_dispatch` when another overlay owns input);
`Project.update` registers the active drag/hover card as
`canvas.card.<index>`, records left press/focus on card clicks, and keeps
pointer consumption active across drag maintenance frames. Search, symbols,
problems, and find bar refresh `search.*`, `symbols.*`, `problems.*`, and
`findbar.*` panel/list/field/chip/visible-row targets in update and clear their
prefixes on close (#699). The console/terminal panel refreshes `console`,
`console.header`, `console.tab.*`, `console.tab.close.*`, `console.new-tab`,
`console.path`, `console.find` (while open), `console.run`/`kill`/`clear`/`copy`,
`console.output`/`console.terminal`, visible `console.row.<index>`,
`console.input`, and `console.resize` targets in update and clears its prefix
on close/deactivate/destroy (#705). Core controls register first, visible tabs
are capped at 16 and remaining row/tab targets only register within the 128
target registry budget (terminal mode omits hidden input/buttons and registers
`console.terminal`), so core controls are never displaced by tab rows. #700
adds Git (`git.panel`, `git.refresh`, `git.branch`, remote/commit buttons,
`git.list`, visible `git.row.<index>`, and modal-only branch/error/confirm
controls; `git.remote.*` is omitted when `!is_repo`), Connections
(`connections`, `connections.list`, visible `connections.row.<index>` from
motion-offset content geometry, `connections.detail`, clipped visible detail
row/definition targets), Explorer (`explorer`, `explorer.list`, visible
`explorer.row.<index>`), and Diff/Conflict/History view targets, refreshed on
scroll/selection/close. HistoryView mouse selection and double-click-to-open-
diff are intentional additions in this migration. Input scripts can target
these controls without hard-coded screen coordinates while coordinate targeting
remains for canvas/world scenarios; arbitrary tests can register their own
targets.

### Input scripts and clipboard

- `src/input/clipboard.c3` provides a deterministic in-memory clipboard with
  mock mode (`clipboard_set`/`clipboard_get`/`clipboard_view`/`clipboard_equals`,
  `clipboard_clear` clears the payload while preserving mock mode,
  `clipboard_mock_set`/`clipboard_mocked`, and `clipboard_reset` clears payload,
  mock mode, and any host test override). When mocked or in a virtual input
  frame, reads/writes stay in memory. Otherwise, when a raylib window is ready,
  the host clipboard is authoritative for reads: `clipboard_get` and
  `clipboard_sync_from_system` replace the internal mirror with the host text
  and clear it when the host clipboard is unavailable/empty (including a null
  pointer), so stale mirrored text is never returned. With no raylib window
  (headless/unit tests), the in-memory mirror remains the source;
  `Project.read_clipboard` and `ai_panel_clipboard_read` use their cached
  `Project.clipboard`/`AiPanel.clipboard` field as a fallback only in that
  windowless mode after the shared mirror is empty, and never in mocked, virtual,
  or real-window mode (a real empty host clipboard yields empty editor/AI paste).
  `clipboard_host_test_set` is the deterministic host read/write test seam.
  All UI clipboard sites use these helpers instead of calling raylib clipboard
  directly. `visual_suite_close` and `test_support::reset_ui` reset clipboard
  state consistently (visual close restores mocked mode for deterministic
  captures); `AiPanel.clipboard_set("")` clears only the panel's cached field
  and does not clear the global/system clipboard.
- Input scripts add `mouse move widget <name>`,
  `mouse click widget <name> [left|right|middle]`, `clipboard set <text>`,
  `clipboard clear`, and `assert clipboard <text>`. `mouse click widget`
  resolves the target center at runtime (unknown targets fail the script line).
- Snapshot JSON records `ui_scale` and `reduced_motion`. Deterministic config
  overrides (including `app.animations = false`) are re-applied after
  `finish_open` loads project config, so all visual captures report
  `reduced_motion = true`; `interaction-scale-125` records `ui_scale = 1.25`.
  `interaction` fields distinguish per-frame current observations from retained
  peak-per-frame summary: `focused_widget`, `hovered_widget`, `pressed_widget`,
  `captured_widget`, `press_origin_widget`, `pointer_valid`, `pointer_x/y`, and
  `target_count` reflect the current frame/registry at capture, with nonzero
  widget ids resolved through the target registry (`"none"` for zero,
  `"unnamed"` for an unregistered id); `pointer_consumed`,
  `layer_depth`, `clip_active`, and `clip_x/y/width/height` are peak values
  recorded while update/draw stacks are active and retained after layers/clips
  pop (reset at the next `interaction_begin_frame`). Peak depth/geometry only
  advance on a strictly deeper stack (`>`), so the first deepest layer/clip
  wins and sibling same-depth stacks do not overwrite it; clip geometry is the
  first clip at the deepest clip depth. Snapshots also record `selection`
  (`anchor`, `cursor`, `start`, `end`, `text` clamped to buffer bounds, capped
  at 255 bytes and repaired for leading/trailing incomplete UTF-8 sequences),
  `scroll` (palette/menu/settings selection/scroll), `clipboard`, and
  `last_notification`. Scripts assert these through `assert state` keys
  (`focused_widget`, `hovered_widget`, `pressed_widget`, `captured_widget`,
  `press_origin_widget`, `pointer_valid`, `pointer_consumed`, `focus_scope`,
  `clip_active`, `clip_x/y/width/height`, `layer_depth`, `target_count`,
  `selection_text/start/end/anchor/cursor`, `palette_scroll/selected`,
  `menu_selected/enabled`, `settings_scroll/selected`, `clipboard`,
  `clipboard_empty`, `last_notification`, `pointer_x/y`). `assert clipboard`
  compares the full clipboard payload.

### Visual states and regression coverage

- Visual states 72-78 and #676 `ai-transcript-selection-light` at index 79
  extend the suite with `interaction-menu`
  (selected + disabled rows), `interaction-menu-light` (light theme),
  `interaction-palette-disabled` (no focused buffer showing disabled commands),
  `interaction-palette-empty` (light-theme empty/error state),
  `interaction-scale-125` (1.25 UI scale with deterministic pointer hover over
  `palette.row.0` and `palette.field` focus, recording active clip/layer state;
  scale is reset by `visual_suite_close`), `interaction-hover` (AI panel close
  button hover via deterministic virtual pointer, reporting
  `hovered_widget = "ai.close"`), and `interaction-drag` (one-shot virtual press
  on the `README.md` card title followed by a held drag in the real update loop,
  recording `canvas.card.0` focus/press/press-origin/capture plus consumed
  pointer, active clip/layer; `visual_suite_set_pointer_button` supplies the
  one-shot press/held state), and #676 `ai-transcript-selection-light` (selected
  transcript text in the light theme). #677 appends `component-states` at index
  80, covering shared button/chip/list-row/menu-item states and explicit focus
  rings, overlay/chooser scrolling, active/disabled text fields, shared
  empty/loading/error views, tooltip placement, and nested clip/scroll clipping
  with semantic target `component.showcase` at the default theme/preset and 100%
  UI scale. #624 appends `topbar-hover`, `topbar-focus`, `topbar-pressed`,
  `topbar-selected` (light theme, Explorer active + focused), and
  `topbar-rail-hover` at indices 81-85 for 86 states total (pre-#629); existing
  states refresh their icon-only top-bar chrome intentionally. #629 appends
  `glass-panel`, `glass-overlay`, `glass-panel-light`, `glass-fallback`,
  `glass-liquid`, and `glass-skin-dpi` at indices 86-91 for 92 total
  (`glass-liquid` is the intentional non-reduced-motion active liquid capture;
  every other state runs reduced motion as enforced by snapshot validation);
  this suite now provides representative theme, UI-scale, hover, focus,
  press, capture, consumption, disabled, and empty-state captures.
- Deterministic captures ignore physical pointer/window-focus state: UI pointer
  reads go through `input::mouse_position`/`mouse_button_*`/`mouse_wheel_move`,
  the parked visual input snapshot drives them (and virtual window focus), and
  `visual_suite_set_pointer` supplies hover coordinates only when a state asks
  for them. This prevents the previous local-pointer menu/palette
  golden drift and fixes the same leak in remaining non-interaction legacy
  panel hover paths (settings and image picker are migrated via #689).
- `scripts/visual-check.sh` validates manifest entries (index/image/snapshot),
  PNG headers/dimensions, snapshot identity and required
  ui_scale/reduced_motion/interaction/selection/scroll fields with type/range
  checks, enforces `reduced_motion = true`, and asserts representative real
  captures report nonzero interaction state (`interaction-hover` reports
  `hovered_widget = "ai.close"`, `interaction-scale-125` reports
  `clip_active`/`layer_depth`/`palette.row.0` hover/`palette.field` focus,
  `interaction-menu` reports peak layer depth, and `interaction-drag` reports
  `canvas.card.0` focused/pressed/press-origin/captured fields plus
  `pointer_consumed`, active clip, and layer depth). Semantic snapshots and PNG
  goldens were refreshed for the reduced-motion config fix and schema/behavior
  changes; `scripts/visual-compare.py` still gates perceptual diffs.
- `test/ui_interaction_suite_test.c3` and `test/ui_interaction_suite_harness_test.c3`
  are the focused interaction suites covering semantic target
  registration/lookup/prefix removal and stale-row refresh across filter/scroll/
  reopen, parked virtual-frame and deterministic-pointer isolation for Menu,
  Palette, settings panel (#689), and legacy prompt paths, pointer-hover drift
  regressions, layer-aware hover ordering and first-sibling peak clip/layer
  retention, overlay focus capture/click-through/Escape restoration, drag
  capture release/cancel, disabled controls/menu rows/palette commands,
  scroll/clip/wheel geometry, deterministic selection copy/cut/paste through the
  clipboard mock, host-authoritative editor/AI paste and mirror clearing,
  snapshot selection clamping/leading+trailing UTF-8 repair, AI panel
  empty-clipboard semantics, palette field focus/press state, and input-script
  semantic/clipboard/state assertions. `test/visual_suite_test_capture.c3`
  drives `visual_capture_snapshot` from a real interaction frame and verifies
  nonzero widget/clip/layer/pointer fields; `test/input/interaction.input`
  exercises the end-to-end script flow; `input_test.c3` covers virtual parked
  frames and clipboard mock/reset/host-empty semantics.
- Manual review remains required for new/changed capture states (hover,
  disabled/empty contrast, scale clipping/alignment, light-theme readability);
  visual goldens are not a substitute for checking layout and legibility.

## Tests and verification

- `test/ui_interaction_test.c3` covers stable IDs/layers, click-through
  consumption and higher-layer override, hover/press/click/drag/capture
  transitions, deterministic hover exit, clip intersections, world/screen
  transforms and world clips, focus order/Tab/Shift+Tab/Escape/Enter, overlay
  focus capture/restore/nesting, out-of-order release of a middle scope in a
  three-scope chain with saved-focus inheritance and scope-owned focus-entry
  cleanup, double-click counts, and cursor hover.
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
  an interaction frame. `test/search_interaction_test.c3`,
  `test/symbols_interaction_test.c3`, and `test/problems_interaction_test.c3`
  cover overlay layers, click-through prevention, hover/press/outside-click
  routing, clipped/scrolled row hits and wheel clipping/clamping (including
  end-of-list and short/high-scale geometry), semantic target registration and
  activation, wheel-plus-click same-frame routing, empty result states, reverse-
  order/buried focus teardown, and text-input/clipboard preservation;
  `test/findbar_interaction_test.c3` covers panel-layer field/chip clicks,
  non-empty Case/Word re-search, hover/pressed state, outside-click
  consumption, focus restoration, and text input; `test/findbar_mapping_test.c3`
  covers panned/zoomed world-to-screen target/pointer mapping;
  `test/console_interaction_test.c3`, `test/console_interaction_output_test.c3`,
  `test/console_interaction_terminal_test.c3`, and
  `test/console_interaction_regression_test.c3` cover console/terminal
  panel-layer click-through and higher OVERLAY/POPUP precedence, hover/press
  controls, tabs/new-session controls (including new-tab activation), path/find
  focus, outside-click consumption, buried/reverse focus restoration and drag
  cancellation, clipped/scrolled output rows and terminal cells, wheel
  extent/clip/horizontal modifiers, same-frame wheel+press routing,
  drag/double-click selection/copy/clipboard, unfocused drag start/resize,
  cross-session double-click reset, bounded target registration with many
  sessions, terminal hidden-target/double-click coverage, and
  empty/disabled/error/resize states;
  `test/input/surface_targets.input` exercises semantic target widget clicks
  across find bar, search, symbols, and problems.
- `test/git_panel_interaction_test.c3`,
  `test/git_panel_interaction_modal_test.c3`,
  `test/git_views_interaction_test.c3`,
  `test/git_history_interaction_test.c3`,
  `test/connections_interaction_test.c3`,
  `test/connections_detail_interaction_test.c3`, and
  `test/explorer_interaction_test.c3` cover the #700 Git/Connections/Explorer
  migration: hover/press/click routing, click-through/higher-layer precedence,
  lower-layer CANVAS override across surfaces, motion-offset Connections
  row/detail geometry, clipped sliver detail targets, same-frame
  wheel/click/cursor routing, modal pointer semantics at OVERLAY plus modal
  button actions (branch create/switch/new/cancel, confirm discard/cancel),
  active-modal target gating and repo remote gating, panel close/destroy
  preserving active view targets, ESC+same-frame-click consumption,
  History pre-consumed/lower-layer routing and double-click commit-diff
  requests, nested LIFO and buried focus capture/restore for Diff/Conflict/
  History, empty/disabled/error states, and target refresh/unregistration.
  `test/input/panel_targets.input` is a manual deterministic input script whose
  expected target names are parsed by `test/panel_input_asset_test.c3`; its
  full playback is not part of `c3c test`/CI (run it against
  `test/input/find_replace_fixture` with an isolated `HOME`/`XDG_CONFIG_HOME`
  and `LIBGL_ALWAYS_SOFTWARE=1`). The migrated visual states
  (`problems`, `search`, `symbols`, `findbar-panned`, `console`, `terminal`,
  `console-shell`, `connections`, `source-control`, `connections-details`,
  `focus-git-panel`, `focus-connections`, `explorer`) record their active focus
  scope, layer, and semantic targets in semantic snapshots; those migrations
  did not change their PNG goldens (the later #624 top-bar chrome refresh
  updates top-bar pixels across the suite intentionally).
- `test/ui_interaction_suite_test.c3` and `test/input/interaction.input`
  provide the #679 harness coverage described above.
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
- `test/ui_components_layout_test.c3`, `test/ui_components_test.c3`,
  `test/ui_components_interaction_test.c3`,
  `test/palette_components_test.c3`, `test/menu_components_test.c3`,
  `test/settings_panel_test_components.c3`, and
  `test/ai_panel_components_test.c3` cover the #677 layout/component state
  contracts, registry capability masking, contrast across all themes/presets,
  focus ring/click-focus policy, nested clip stack, fractional wheel handling,
  hit/scroll/clip/focus/keyboard/drag behavior, and migrated-surface
  geometry/behavior parity against independent expected values.
- Existing input scripts and visual-suite captures remain the integration
  gate. In particular `test/input/basic.input`, `multi_select.input`,
  `components.input`, `interaction.input`, `topbar.input`, visual states
  `menu-image`/`palette-image`, `component-states`, `topbar-*`, and
  `ai-transcript-selection`/`ai-transcript-selection-light`, the #629 glass/
  fallback/liquid/skin-dpi states, and the 92-state visual suite should be run on any
  interaction, component, top-bar, glass, or selectable-text change. Semantic tests live in `test/ui_semantics_test.c3`,
  `test/ui_semantics_text_test.c3`, `test/ui_semantics_contract_test.c3`,
  `test/ui_semantics_app_test.c3`, `test/ui_semantics_app_actions_test.c3`,
  `test/ui_semantics_app_surfaces_test.c3`,
  `test/ui_semantics_settings_actions_test.c3`,
  `test/ui_semantics_git_actions_test.c3`, `test/ui_semantics_bridge_test.c3`
  (with `ui_semantics_bridge_helpers.c3`), `test/ui_semantics_script_test.c3`,
  and helper module `test/ui_semantics_test_helpers.c3`; they cover semantics,
  settings/picker/Git-modal dispatch, hovered-row component activation, bridge
  reconnect, search visible-window traversal, focus-mode folder hiding, and
  `--semantic-dump` CLI/file output. `test/topbar_test_interaction.c3` covers top-bar
  backdrop geometry/hitboxes in all dock positions/scales, interaction
  hover/press/click/targets, disabled states, tooltips and dynamic arrow labels,
  keyboard focus order/Enter activation/overlay focus restoration, dedicated
  focus scope ownership under foreign/Explorer scopes, overlay keyboard
  suppression, update-phase status/zoom geometry across first-frame, resize,
  label width, position, and DPI/scale changes, skipped-frame target cleanup,
  compact backdrop/dot clearance, zoom targets/hold state, static
  visual-fixture expanded labels (`topbar-labels`), reduced motion, and
  per-state icon contrast across every theme and skin preset. `test/topbar_test_regressions.c3`
  covers the review regressions, `test/topbar_test_helpers.c3` provides the
  deterministic font/frame fixture, and `test/input_script_test_commands.c3`
  covers overlay Enter suppression and `F6` activation under an Explorer focus
  scope.
- Follow-ups: migrate the remaining selectable-text surfaces listed above
  (Git views, Connections details, Search/Problems/Symbols results, Console
  selection, Settings details/help); continue migrating remaining feature
  panels/overlays to the shared component contracts and interaction core
  (#699 search/symbols/problems/findbar, #700 Git/Connections/Explorer, and
  #705 console/terminal panel are already migrated with their own interaction
  tests); #678 semantic layer/inspector/adapter boundary is implemented above
  with real AT-SPI D-Bus transport, macOS/Windows bridges, remaining
  custom-surface action wiring, and the explicit collector gaps (browser, Vim
  command line, Git diff/conflict/history views beyond modal dialogs, mod
  overlays, top-bar status text, toasts/tooltips, draw-only `component-states`
  showcase) as explicit follow-ups; and #626/#627 backend abstraction/rendering
  boundary.
  #677 shared components/layout, #679 deterministic interaction harness, and
  visual-state coverage are implemented above.

## Follow-up migration map

1. Migrate the remaining overlays/panels to interaction pointer/layer/clip/press
   ownership in small vertical slices (AI panel, prompt/browser; topbar landed
   in #624, search/symbols/problems/find bar in #699, Git views/Connections/
   Explorer in #700, and console/terminal in #705).
2. Replace per-panel focus flags/double-click timers with shared focus scopes
   and click counting where behavior is equivalent; keep editor text selection
   and Vim input semantics in the editor.
3. Continue the remaining readable-surface migrations for selectable/copyable
   text (#676) over the same pointer/capture/clip model and shared semantics
   (#678); the shared primitive, AI transcript, and Markdown preview are done.
4. Extend semantic-target registration to the remaining overlays/panels as they
   migrate, and add pressed/error node snapshots where useful; #679 established
   the registry, script commands/assertions, clipboard mock, visual states, and
   focused regression suite.
5. Remove direct raylib input/window calls from UI modules as part of the #626
   backend boundary migration: `std::gfx` is the planned platform/window/input/
   surface owner and `yun::render` the renderer abstraction; the raylib/GLFW
   compatibility adapter remains until std::gfx event/DPI/clipboard/drop parity
   is verified.

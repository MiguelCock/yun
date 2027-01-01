# Canvas and navigation

Yun's canvas is the project browser. Every file is a card, every folder is a
cluster, and arranging cards is part of arranging the project.

![Panning and selecting cards](../screenshots/overview.gif)

## Concepts

- **Card** — one file with an embedded editor and title controls.
- **Cluster** — a folder and its contents. Folders can collapse to a compact
  header and expand in place.
- **Workspace** — card positions, folder open/closed state, color tags, folded
  line ranges, camera, and console sessions saved in `.yun/workspace.json`
  (version 6; older workspaces migrate on load). Run
  **Project Data** from the palette to open `.yun` or reset it.

## Modes

The top bar shows the current mode:

- `MOVE` — select and organise cards/folders.
- `EDIT` — type in the focused file.
- `TOP BAR` — navigate the top bar with the keyboard after **Focus Top Bar**
  (`F6`): move with the arrow keys, activate with `Enter` or `Space`, and
  return to `MOVE` with `Esc` or `Tab`. The focused action shows a focus ring
  and backdrop, and hovering actions shows their label/shortcut tooltip. Mouse
  top-bar controls work without entering this mode.
- `GRAB` — move the selected card or cluster.

## Camera modes

The camera has two modes:

- **Locked** — the camera keeps the selected card or folder cluster centered in
  the usable canvas area. While editing, it tracks the focused card. If a target
  is larger than the usable area (excluding the top bar, side panels, and
  console), the camera zooms out to fit it; otherwise the current zoom is kept.
  Locked tracking adjusts automatically when side panels or the console open or
  close.
- **Free** — manual pan and zoom, with a crosshair fixed at the center of the
  usable canvas. Manual panning or zooming from locked mode switches to free
  mode automatically. `h` `j` `k` `l` or arrows pan the camera under the
  crosshair, and holding `Shift` gives fine movement. Mouse panning, zooming,
  and clicking continue to work. `Enter` selects the card or folder under the
  crosshair (or mouse clicks a card/folder) and returns to locked mode; empty
  crosshair/background leaves free mode active.

`0` fits the camera tightly to the current target (in locked mode the tracked
card/folder, in free mode the card/folder under the crosshair). `f` fits the
entire project and enters free mode. Both work while the pointer rests over the
top bar, minimap, side panels, or console. The top-bar `+`/`-` buttons zoom
immediately on press and repeat after a short hold while the pointer stays on
the same button; releasing the button or moving off it stops. Holding `=`/`-`
(or keypad `+`/`-`) repeats keyboard zoom, while the top-bar `%` control (and
`0`) fits the current target without repeating. Explicit zoom controls keep
working while the pointer is over the top bar, side panels, or minimap; mouse
wheel zoom still applies only over the canvas. `canvas.follow_selection`
initializes the camera as locked (`true`, default) or free (`false`).

## Move around

| Action | Keys |
| --- | --- |
| Select left/down/up/right | `h` `j` `k` `l` or arrow keys |
| Previous/next item | `[` / `]` |
| Open card or folder | `Enter` or `i` |
| Leave folder | `Backspace` or `Esc` (selects the folder in its parent) |
| Pan canvas | `Shift` + `h` `j` `k` `l` |
| Zoom | `=` / `-` or the top-bar `+`/`-` controls; hold to repeat |
| Fit current target | `0` or the top-bar `%` control |
| Fit entire project | `f` |
| Free-camera pan | `h` `j` `k` `l` or arrows; hold `Shift` for fine movement |
| Free-camera select | `Enter` or click the card/folder |
| Grab selected item | `Tab` |
| Move grabbed item | `h` `j` `k` `l`; hold `Shift` for fine movement |
| Release grabbed item | `Tab` (snaps if moved), `Enter`, or `Esc` |
| Focus top bar | `F6` or **Focus Top Bar** |
| Navigate/activate top bar | Arrow keys / `Enter` or `Space`; `Esc` or `Tab` returns to `MOVE` |
| Toggle card in multi-selection | `Shift`+click or `Ctrl`+click |
| Marquee-select cards | Right-drag on the canvas |
| Move selected group | Drag any selected card |
| Drop selected group into folder | Drag over the folder and release |
| Clear selection | Click empty canvas, or press `Esc`/`Backspace` in the project root |

Directional movement first casts the selected item's full perpendicular span in
that direction and chooses the nearest item or stack the band enters. If the
band misses, it falls back to the nearest item or stack in that direction, so
offset rows and folders remain reachable without weaving around the canvas.

In `deck` and `fan` layouts, left/right group cards into stacks only when they
overlap horizontally and are vertically overlapping or adjacent, and keep the
vertical slot where possible; cards arranged side by side stay individually
selectable, and folders above a row do not steal same-row movement. Up/down
continue through individual cards in the current stack. Grid layout keeps
card-by-card movement.

`Tab` grabs the selected item and `Tab` again releases it, snapping to the grid
when it moved; with no selection in `MOVE`, `Tab` does nothing. Top-bar keyboard
focus is not part of the `Tab` cycle; use `F6` (**Focus Top Bar**, rebindable in
the keymap) instead.

Mouse panning, wheel zoom, dragging, resizing, and title buttons work too. In
`MOVE`, clicking or dragging changes selection and arrangement only; text
cursor input is active only in `EDIT` (entered with `Enter` or `i`). Grid
snapping applies after intentional movement; selecting or cancelling a grab
does not move the card. Manual panning or zooming switches locked mode to free
mode for crosshair navigation.

### Multi-selection

In `MOVE`, `Shift`+click or `Ctrl`+click toggles a card in or out of the
selection without resetting the rest of the group; clicking a non-selected card
without a modifier selects only that card. Right-drag on the canvas draws a
marquee from the press point and selects every visible card it intersects;
right-click without dragging still opens the context menu. A right-drag with no
matching cards, a click on empty canvas, or toggling off the last selected card
clears the selection and keeps it empty until another card or target is
selected; empty click and empty marquee leave the current folder unchanged. In
the project root, `Esc` or `Backspace` also clears the selection and keeps it
empty; inside a folder, `Esc` or `Backspace` leaves the folder and selects that
folder in its parent instead (clearing the extra group selection).

Dragging any selected card moves the whole group with one snapped delta while
preserving relative positions and raising the dragged group; a click without
dragging collapses the selection to that card. Drops target the folder under
the pointer using folder bounds captured when the drag started, so dragging into
an empty folder or out of a folder to the root works even when the dragged card
is large; the target folder is outlined while dragging and a pointer label
shows `Move to <folder>` or `Move to project root`. Releasing over a folder
moves the file(s) into that folder with collision-safe names, expands a
collapsed target folder in place, and keeps the group selected at its relative
positions. A source folder left with no files shows an `Empty - drop files
here` hint, and empty folders accept drops anywhere inside their body. Failed moves are rolled back where possible and reported instead
of leaving a silent partial move. The primary selected card
remains the navigation and locked-camera target; entering or leaving a folder,
focus mode, keyboard navigation, and project resets clear the extra group
selection. Card context menus also offer **Move to Root** and (for nested
folders) **Move to Parent Folder**.

**New File** and **New Folder** accept dotfile names such as `.gitignore`,
`.env`, and `.editorconfig`, preserve collisions with numbered suffixes such as
`.gitignore (1)`, and reject empty, whitespace-edged, path-separator, control,
and Windows-reserved names.

Marquee selection and group dragging work under both locked and free camera
transforms, and right-dragging does not pan the canvas or open the context menu.

## Card layouts

`canvas.card_layout` controls how cards are arranged inside folders:

- `grid` — the original multi-column grid.
- `deck` — diagonal stacks; each title stays exposed.
- `fan` — a wider diagonal than `deck`.

Cards keep stable slots when the selection moves. The focused or editing card,
and any card being dragged or resized, is raised above its stack. Use
**Relayout Canvas** (`Ctrl+Alt+L`) after changing the setting in a running
session. The layout is saved with the workspace.

## Grid styles

`canvas.grid` toggles the background grid and `canvas.grid_style` selects its
pattern:

- `lines` — the default minor/major line grid.
- `dots` — circular dots at grid corners, with larger major dots every eight
  cells.
- `crosses` — pixel-centered, symmetric plus ticks at grid corners (drawn as
  snapped centered rectangles so arms stay equal at any DPI/zoom), with larger
  major ticks.
- `diamonds` — a 45° diagonal lattice.

`canvas.grid_cell` remains the base cell spacing in world units (default `64`,
range `16`–`512`); it does not change the size of grid elements.
`canvas.grid_min_px` and `canvas.grid_max_px` control how spacing adapts with
zoom, and snapping continues to use the same square grid step.

Grid element sizes are in screen pixels and stay constant while zooming:

- `canvas.grid_line_width` — line, diamond, and cross stroke width (default
  `1.0`, range `0.25`–`8.0`). Major crosses use `1.25×` this width; major lines
  and diamonds use the same width as minor ones.
- `canvas.grid_dot_radius` — dot radius (default `1.0`, range `0.25`–`8.0`);
  major dots use `2×` the radius.
- `canvas.grid_cross_size` — cross arm half-length (default `2.5`, range
  `0.5`–`16.0`); major crosses use `2×` the size.

Values outside these ranges are clamped when applied. Grid colors follow the
theme polarity: dark themes use a lighter minor/major grid and light themes use
a darker one (derived from the theme background/foreground mix).

## Explorer panel

`Ctrl+Shift+E` or the top-bar **Explorer** action opens a docked tree panel on
the left side of the canvas. It mirrors the project's folder hierarchy and
files with disclosure chevrons, file/folder icons, color and dirty markers, and
a count of project files. The canvas usable area shrinks to leave room for the
panel; clicking the action again closes it. Explorer and the Git panel share the
left dock, so opening either closes the other. In focus mode an open Explorer
panel shrinks the focused card just like the Git panel.

- Click or use `Up`/`Down` (hold to repeat), `PageUp`/`PageDown`, `Home`/`End`
  to move through visible rows and preview the matching card or folder on the
  canvas.
- Single-click a file to reveal and select it; double-click or press `Enter` on
  a file (or `Right` on a file, or `Space` for a non-editing jump) to open and
  edit it. Single-click a folder to select it; double-click its disclosure
  chevron, press `Enter`/`Space`, or use `Left`/`Right` to collapse or expand
  the tree branch. Folder expansion is shared with the canvas: collapsing or
  expanding a folder in the tree collapses/expands that folder on the canvas,
  and canvas folder state updates the tree rows.
- `Left` on a collapsed folder or child moves to its parent row; `Right` on an
  expanded folder moves to its first child. `Esc` returns keyboard focus to the
  canvas while keeping the panel open.
- Canvas selection changes from the canvas, kebab menu, or navigation are
  reflected in the tree; folder open/closed state persists in
  `.yun/workspace.json` and survives reopening the project.

## Color tags

Right-click a card or folder cluster to open the context menu with a compact
horizontal row of rounded-square swatches: **Red**, **Orange**, **Yellow**,
**Green**, **Teal**, **Blue**, **Purple**, **Pink**, and a hollow **None**
swatch to clear the tag. Tags use the active theme's preset palette: cards tint
their title, border, spine, and role/language accent while leaving the card and
editor background unchanged; folder clusters tint their body, panel, front,
border, and label; the Explorer repeats the tag as a colored dot on the row.
Color tags do not edit files or change skin/theme settings, and persist per
card/folder in the version 6 workspace.

## Folder clusters

Folders render as distinct objects rather than plain panels: `explorer` is a
tabbed file folder with a front pocket, `tray` is a desk letter tray with a
raised backplate, side rails, and front lip, and `box` is an archive/flat-file
box. Folder layout reserves visible shell space around cards, and the active
style profile changes the material, shadow, and ornamentation.
Collapsed folders keep a compact folder body with a name, file count, and a
preview, so they stay visible and grouped before the cards. Collapsed chips stay
at their packed layout origin so relayouts and new projects preserve folder/card
ordering, and hidden cards inside a collapsed folder are not outlined.
Selection/current-folder outlines follow the visible body/tab silhouette without
crossing the folder title. A freshly opened
project starts with every folder collapsed. Entering a folder (`Enter` or a
double-click) reveals its files and child folders while preserving each child
folder's open or collapsed state. The `+` tab expands or collapses a folder in
place. Expanding a folder or opening a card changes only visible extents and
keeps every other card and folder where it is; expanded content may overlap
neighbours until you run **Relayout Canvas** (`Ctrl+Alt+L`). Folder bounds and
explicit relayout use each card's visible size: closed cards contribute their
folded height, while open cards contribute their full height. Changing the
skin's closed-card height reflows the layout once. Folder bodies are saved in
the workspace, and older workspaces are re-laid out once when upgraded.

The camera fits visible content on first open, with a floor controlled by
`canvas.fit_min_zoom`; locked camera tracking then centers the selected target
and zooms out only when that target exceeds the usable area.

## Minimap

The canvas minimap stays visible when enabled, including while zoomed in, and
outlines the current viewport with a clamped marker (minimum 4 screen pixels)
so you can always see where you are on the canvas. Closed cards use their
compact folded bounds in the map. Set `minimap.zoom_threshold` above `0` only
if you want to hide the minimap at or above that zoom.

## Focus mode

Press `Ctrl+Shift+Enter` to focus the selected card, leaving a backdrop margin
around it so the focus backdrop surface remains visible. The top bar and a file
minimap remain visible. Opening the source-control or connections panel moves the
focused card next to that panel; the card keeps its size until it reaches the
opposite screen edge and is only then resized to fit. The same shortcut leaves
focus mode.

## Level of detail

At low zoom the canvas draws cards as simplified blocks with title-only detail,
then as plain cards, so a project with hundreds of open files stays responsive.
When card titles become too small to read, card names are hidden and a large
square language/file icon—70% of the card body/code area's shortest side—is
centered in that area in far-zoom LOD (and compact closed-card draws) so cards
remain identifiable. The icon is not drawn while an open card is rendering real
code or grey placeholder bars for unloaded content. Material and vscode-icons
file icons are rasterized at 256×256 for crisp large rendering. Title rule
thickness stays constant in screen space while zooming. Zoom back in to restore
full chrome, labels, and editor content. While editing a card, connected-card
outline rings are clipped where they overlap the active card.

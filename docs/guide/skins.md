# Skins

![Theme picker and live settings](../screenshots/settings.gif)

Yun can draw a PNG, JPG, JPEG, JFIF, GIF, or BMP image on each UI surface:
the app background, cards, card titles, editors, closed cards, folders, folder
titles, top bar, panels, minimap, focus backdrop, menus, and console.

Open **Settings > Skin** with `Ctrl+,` and then `Ctrl+9`, or use the command
palette. The Skin page edits presets, card/folder styles, closed height,
language colours, card layout, and every surface image, including opacity and
FPS.

## Image surfaces

For the selected surface you can edit:

| Field | Values | Meaning |
| --- | --- | --- |
| `Image` | path | Image or GIF to draw |
| `Fit` | `cover`, `contain`, `stretch`, `tile` | How the image fills the surface |
| `Opacity` | `0.0`–`1.0` | Image opacity (default `0.25`) |
| `Tint` | `#rrggbb` / `#rrggbbaa` | Multiplies the image colour |
| `Scrim` | `#rrggbbaa` | Readability overlay drawn above the image |
| `Speed` | number | GIF playback speed multiplier |
| `FPS` | `1`–`120` | GIF playback frame rate (default `24`) |

Surface images default to **25% opacity**, and animated images default to **24
FPS**. Both are configurable per surface on the Skin page or with `opacity` and
`fps` in `config.json`, clamped to `0.0`–`1.0` and `1`–`120`; project values
override global values. Images are composited over the surface fill; translucent
fills such as glass or image-backed overlays can blend with the canvas behind
them. A `card_editor` image replaces the generic `card` image while a card is
open, and `closed_card` replaces it while closed; `card_title` stays an
independent title overlay.

## Picking an image

Type or paste a path into `Image`, drag a file onto the field, or choose
**Browse for image…**. The picker starts in the images folder when present
(`<project>/images` for project scope, `<config dir>/yun/images` globally),
falls back to that scope's configured image folder, its base folder, or the
project root/config folder, lists folders first, and filters to supported image
extensions. Use the arrow keys or
the mouse wheel to move, `Enter` or double-click to choose, `Backspace` or the
`..` row to go up, and `Esc` to cancel.

The preview pane shows the selected image, its filename, and dimensions. GIF
previews show the first frame; the surface itself animates using `Speed` and
`FPS` (default 24 FPS).

## Performance and scope

`Skin > Wallpaper scope` defaults to **selected**:

- `selected` — app, top-bar, panel, menu, console, and minimap images always
  appear; card and folder images appear only for the selected, focused, or
  current item.
- `all` — every card and folder renders its wallpaper.

Use `selected` for large projects or GIF wallpapers. Switch to `all` when you
want the full theme everywhere.

## Config

Skins are stored under `"skin"` in the global config
(`<config dir>/yun/config.json`) or a project `.yun/config.json`. Project
values override global values field-by-field, and unset surface values use the
defaults of 0.25 opacity and 24 FPS. See the
[skins technical reference](../skin.md) for the full schema, presets, and
style options.

## Style profiles

Presets choose a complete visual language for the app chrome, Settings,
overlays, top bar, panels, controls, cards, and folders. Presets resolve their
colours from the active theme (light or dark) with readable text and selection
tokens instead of replacing the theme with fixed colours:

- `classic` — clean minimal flat cards and chrome using theme-native colours.
- `paper` — warm stationery chrome, manila folder boxes, paper cards, shadows,
  and role-specific closed covers derived from the theme palette.
- `glass` — theme-tinted translucent cards, folders, panels, and top bar over a
  blurred theme-derived backdrop.
- `blueprint` — blueprint-tinted drafting sheets and flat-file boxes with sharp
  corners, margin ticks, and title blocks.
- `clay` — soft neutral clay cards and folders with paired shadows, pill title
  bars, and borderless rounded chrome.
- `terminal` — green-tinted CRT boxes with subtle bezel motifs, terminal-panel
  folders, and theme-derived syntax.

Every preset follows the active theme's complete palette (nearest official
colors where a theme lacks a hue; presets may mix, tint, and contrast-adjust
palette roles for their material) and light/dark polarity for both UI chrome
and code content: light themes use light surfaces
with dark paired ink and dark themes use dark surfaces with light paired ink
throughout panels, cards, editors, syntax, diagnostics, Markdown, gutters,
selection, and language accents. Glass uses a blurred backdrop and frosted
panes outside focus mode, which uses the configured focus backdrop/app surface.
Card styles (`flat`, `paper`, `glass`, `blueprint`, `clay`, `terminal`),
folder silhouettes (`classic`, `explorer` file folder, `tray` desk tray, `box`
archive box), closed card height, folded closed-card treatments (dog-ear/crease
with a distinct material per card style), language colours for mapped code/document/config
cards, and card layout (`grid`,
`deck`, `fan`) are also on the Skin page. Card style overrides are independent
of the chrome preset, and folder material follows the preset while folders use
the selected silhouette. Folder shells reserve visible interior space, selected
items stay outlined at every zoom level, and file cards distinguish folders,
code, documents, images, configs, and secret-looking files with distinct glyphs
and covers. Secret styling is only a visual cue. Use **Relayout Canvas**
(`Ctrl+Alt+L`) after changing the card layout.

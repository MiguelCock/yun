# Skins

![Theme picker and live settings](../screenshots/settings.gif)

Yun can draw a PNG, JPG, JPEG, JFIF, GIF, or BMP image on each UI surface:
the app background, cards, card titles, editors, closed cards, folders, folder
titles, top bar, panels, minimap, focus backdrop, menus, and console.

Open **Settings > Skin** with `Ctrl+,` and then `Ctrl+9`, or use the command
palette. The Skin page edits presets, card/folder styles, closed height,
language colours, card layout, and every surface image.

## Image surfaces

For the selected surface you can edit:

| Field | Values | Meaning |
| --- | --- | --- |
| `Image` | path | Image or GIF to draw |
| `Fit` | `cover`, `contain`, `stretch`, `tile` | How the image fills the surface |
| `Opacity` | `0.0`–`1.0` | Blend against the surface base colour |
| `Tint` | `#rrggbb` / `#rrggbbaa` | Multiplies the image colour |
| `Scrim` | `#rrggbbaa` | Readability overlay drawn above the image |
| `Speed` | number | GIF playback speed multiplier |
| `FPS` | number | GIF playback frame rate |

Images are drawn over an opaque surface colour, so reducing opacity does not
expose cards or the grid behind the surface.

## Picking an image

Type or paste a path into `Image`, drag a file onto the field, or choose
**Browse for image…**. The picker starts in the images folder when present
(`<project>/images` for project scope, `<config dir>/yun/images` globally),
falls back to the current image folder or config folder, lists folders first,
and filters to supported image extensions. Use the arrow keys or
the mouse wheel to move, `Enter` or double-click to choose, `Backspace` or the
`..` row to go up, and `Esc` to cancel.

The preview pane shows the selected image, its filename, and dimensions. GIF
previews show the first frame; the surface itself animates using `Speed` and
`FPS`.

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
values override global values field-by-field. See the
[skins technical reference](../skin.md) for the full schema, presets, and
style options.

## Style profiles

Presets choose a complete visual language for the app chrome, Settings,
overlays, top bar, panels, controls, cards, and folders. Presets resolve their
colours from the active theme (light or dark) with readable text and selection
tokens instead of replacing the theme with fixed colours:

- `classic` — clean minimal flat cards and chrome using theme-native colours.
- `paper` — warm stationery chrome, manila folder boxes, paper cards, shadows,
  and role-specific closed covers.
- `glass` — theme-tinted translucent cards, folders, panels, and top bar over a
  blurred theme-derived backdrop.
- `blueprint` — blueprint-blue drafting sheets with sharp corners, margin
  ticks, title blocks, and flat-file boxes.
- `clay` — light soft-clay cards and folders with extruded/pressed shadows,
  pill title bars, and borderless rounded chrome.
- `terminal` — dark CRT cards with paired phosphor-green ink, subtle bezel
  motifs, and green-accented boxy chrome that follows light/dark theme polarity.

Paper and clay cards are genuinely light objects with paired dark ink; glass
uses a blurred backdrop and frosted panes; blueprint and terminal cards use
paired dark palettes. Card styles (`flat`, `paper`, `glass`, `blueprint`,
`clay`, `terminal`), folder silhouettes (`classic`, `explorer` file folder,
`tray` desk tray, `box` archive box), closed card height, language colours, and
card layout (`grid`, `deck`, `fan`) are also on the Skin page. Card style
overrides are independent of the chrome preset, and folder material follows the
preset while folders use the selected silhouette. Folder shells reserve visible
interior space, selected items stay outlined at every zoom level, and file cards
distinguish folders, code, documents, images, configs, and secret-looking files
with distinct glyphs and covers. Secret styling is only a visual cue. Use
**Relayout Canvas** (`Ctrl+Alt+L`) after changing the card layout.

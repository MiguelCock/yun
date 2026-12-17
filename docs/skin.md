# Skins and surfaces

Yun reads an optional `skin` section from `config.json`. The global file lives at
`~/.config/yun/config.json`; a project can override it with `.yun/config.json`.

Use the **Skin** page in Settings (`Ctrl+,`, then `Ctrl+9`) to edit presets,
card/folder styles, and each surface's image, fit, opacity, tint, scrim, speed,
and FPS without editing JSON. Image paths support typing and drag-and-drop;
relative paths resolve from the global config folder or `<project>/.yun`.

Saving settings now writes the explicit skin overrides for the selected scope.
Unknown skin keys and comments are normalized away; keep a separate copy if you
need them preserved verbatim.

## Example

```json
{
  "skin": {
    "preset": "paper",
    "surfaces": {
      "app": {
        "image": "wallpapers/space.gif",
        "fit": "cover",
        "opacity": 0.5,
        "speed": 1.0,
        "fps": 18
      },
      "card": {
        "image": "paper/plain.png",
        "fit": "tile",
        "opacity": 0.35,
        "scrim": "#00000055"
      },
      "card_title": { "image": "paper/leather.png", "tint": "#c9a77a" },
      "card_editor": { "image": "paper/ruled.png", "opacity": 0.2 },
      "closed_card": { "image": "paper/ruled.png" },
      "folder": { "image": "paper/manila.png", "fit": "cover" },
      "folder_title": { "image": "paper/tab.png", "tint": "#d8b27a" },
      "topbar": { "image": "glass/noise.png", "opacity": 0.25 },
      "panel": { "image": "glass/noise.png", "opacity": 0.18 },
      "minimap": { "image": "glass/noise.png", "opacity": 0.2 },
      "focus_backdrop": { "image": "wallpapers/space.gif", "fit": "cover" }
    },
    "cards": {
      "style": "paper",
      "closed_height": 112,
      "language_colors": true
    },
    "folders": { "style": "explorer" },
    "image_scope": "selected"
  },
  "canvas": { "card_layout": "deck" }
}
```

Relative image paths are resolved from the directory containing the config file.
Absolute paths are also accepted. PNG, JPG, JPEG, JFIF, GIF, and BMP files are supported.
On the Skin page, type or paste a path (`Ctrl+V` or `Shift+Insert`), drag a file
onto the field, or use **Browse for image…** to pick one. The browser starts in the
images folder when present (`<project>/images` for project scope,
`<config dir>/yun/images` for global scope), then falls back to that same scope's
configured image folder, its base folder, or the project root/config folder. It lists folders first and filters to supported
extensions. `Up`/`Down` move, `Enter` or a double-click selects,
`Backspace` or the `..` row goes up, and `Esc` cancels. The preview pane shows
the selected image after a short delay, with its filename and dimensions. GIF
previews show the first frame. GIFs are decoded into individual frames,
so each frame fills the surface at its full size and animates using `speed`
and `fps` (default 24 FPS).

## Surface fields

| Field | Values | Meaning |
| --- | --- | --- |
| `image` | path | Image or GIF to draw |
| `fit` | `cover`, `contain`, `stretch`, `tile` | How the image fills the surface |
| `opacity` | `0.0`–`1.0` | Image opacity (default `0.25`) |
| `tint` | `#rrggbb` / `#rrggbbaa` | Multiplies the image colour |
| `scrim` | `#rrggbbaa` | Readability overlay drawn over the image |
| `speed` | number | GIF playback speed multiplier |
| `fps` | `1`–`120` | GIF playback frame rate (default `24`) |

`image_scope` controls card and folder wallpapers:

- `selected` (default) — app, top-bar, panel, menu, console, and minimap images always render; card and folder images render only for the selected, focused, or current item.
- `all` — every surface renders its wallpaper.

Surface images default to **25% opacity**, and animated images default to
**24 FPS**. Both are configurable per surface on the Skin page (`Opacity` and
`FPS`) or with `opacity` and `fps` in JSON, clamped to `0.0`–`1.0` and `1`–`120`.
Project overrides take precedence over global overrides, and clearing an override
falls back to the inherited layer or the default. Images are composited over the
surface fill; translucent fills (such as glass or image-backed overlays) can blend
with the canvas behind them, and `scrim` remains an optional overlay.

Menus and the command palette choose text, selection, disabled, empty-state, and
query-match contrast against the worst-case composited backdrop: underlying app and
surface fills, the configured image layer (default 25% opacity; dark and bright
image extremes plus uncovered fill), `tint`, and `scrim`. If the theme ink cannot satisfy the target contrast on
both image extremes, the highest-contrast extreme ink is selected. Default
no-image visuals keep their derived theme colors except where the selected row or
query-match accent needs the same contrast correction. Tests cover dark and light
themes, all six presets, bright and dark tints and scrims, and palette shortcuts
with and without backdrop images.

## Surfaces

`app`, `card`, `card_title`, `card_editor`, `closed_card`, `folder`,
`folder_title`, `topbar`, `panel`, `panel_header`, `minimap`,
`focus_backdrop`, `menu`, `console`.

Standard panels use the `panel` surface, menus use `menu`, the console uses
`console`, and panel headers use `panel_header`. The minimap has its own
surface. The canvas and focus mode use `app` and `focus_backdrop`.
`card_editor` is drawn inside an open card, under the text. When configured,
`card_editor` replaces the generic `card` image in open cards and `closed_card`
replaces it in closed cards; `card_title` remains an independent title overlay.

## Style profiles / presets

Built-in presets set one complete visual language across cards, folders,
panels, menus, controls, overlays, Settings, and the top bar before per-key
overrides. Each preset resolves its palette from the active theme (light or
dark) and enforces text/selection contrast, rather than replacing the theme
with fixed colors:

- `classic` — minimal, crisp flat style with thin borders, compact square
  controls, and theme-native colours.
- `paper` — tactile stationery: warm-tinted chrome and paper cards derived from
  the theme palette, manila folder shapes with tabs and shadows, and
  role-specific closed covers.
- `glass` — liquid glass: theme-tinted translucent panels, cards, folders, and
  top bar with single rim highlights over a blurred, theme-derived backdrop.
- `blueprint` — drafting-table style: blueprint-tinted sheets with sharp
  corners, margin ticks, corner registration marks, title blocks, and
  flat-file boxes.
- `clay` — soft-clay / neumorphic style: soft neutral cards and folders with
  paired shadows, pressed editor wells, pill title bars, and borderless
  rounded chrome.
- `terminal` — CRT terminal style: green-tinted boxy surfaces with subtle
  bezel/scanline motifs, terminal-panel folders, and theme-derived code syntax.

Every preset follows the active theme's **complete official palette** (nearest
official colors where a theme lacks a hue; presets may mix, tint, and
contrast-adjust palette roles for their material) and light/dark polarity for
both UI chrome and code content: light themes use light
surfaces with dark paired ink across panels, cards, editors, syntax,
diagnostics, Markdown preview, gutters, selection, and language accents; dark
themes use dark surfaces with light paired ink. Presets change material,
geometry, elevation, and ornamentation, not the theme polarity. Glass cards and
folders sit over a blurred backdrop rendered to a screen texture from the
active theme, giving real frosted depth across light and dark themes; focus
mode uses the configured `focus_backdrop`/`app` surface instead. Images are not
bundled; choose your own files. Surface wallpapers still render inside the
active profile's chrome.

## Card and folder styles

Presets choose defaults for the independent `cards.style` and `folders.style`
overrides. `cards.style` accepts `flat`, `paper`, `glass`, `blueprint`, `clay`,
or `terminal`; it controls card material, content palette, closed covers, and
card geometry without changing the panel/chrome preset. `folders.style`
accepts `classic`, `explorer`, `tray`, or `box` and controls the folder
silhouette: `explorer` is a manila file folder with a labelled tab, interior
well, slanted front pocket, and paper edges; `tray` is a desk letter tray with
raised backplate, side rails, and front lip; `box` is an archive/flat-file box
with lid band, label plate, and drawer front. Folder materials come from the
active preset while the silhouette comes from `folders.style`. Folder content
insets reserve visible shell space, and a front pass draws the pocket/lip over
the card layer. Closed cards draw a compact folded-sheet silhouette
(`cards.closed_height`) with a dog-ear/crease and style-specific material:
crisp card stock for `classic`, layered stationery with rules for `paper`,
frosted bevels for `glass`, drafting grids/ticks for `blueprint`, soft rounded
creases for `clay`, and bezel/scanline folds for `terminal`. Folded bounds are
used consistently by arrows, selection outlines, minimap blocks, and hit
regions.

Selection outlines stay screen-constant at every zoom level (including far
zoom and collapsed folders). Surface borders are optional and style-driven:
material, shape, shadow, and spacing identify cards and folders instead of
nested outlines, while focus/selection rings remain high-contrast.

File cards are visually expressive by role: folders, code, documents, images,
configs, and sensitive/secret-looking files (`.env*`, `*.pem`, `*.key`, keys,
and credential names) get distinct glyphs, spines, and closed covers. Secret
markers are visual cues only; they do not restrict access or hide file text.
`cards.language_colors` controls the language accent on title bars, file icons,
and closed-page spines of mapped code, document, and config cards.

## Card layouts

`canvas.card_layout` is global:

- `grid` — the original three-column grid.
- `deck` — diagonal stacks of up to 10 cards, with every title exposed.
- `fan` — like `deck`, with a wider sideways fan.

Selected cards keep their stable slot; in deck/fan layouts the editing or
focus-mode card, dragged cards, and grabbed cards are raised so they stay
visible without reshuffling the stack. Use
**Relayout Canvas** (`Ctrl+Alt+L`) after changing the setting in a running
session. Old workspace versions are relaid out once when upgraded.

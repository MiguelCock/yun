# Yun

[![CI](https://github.com/MiguelCock/yun/actions/workflows/ci.yml/badge.svg?branch=development)](https://github.com/MiguelCock/yun/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/MiguelCock/yun?include_prereleases&sort=semver)](https://github.com/MiguelCock/yun/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**A canvas-first code IDE.** Yun turns a project into movable file cards and
folder clusters on an infinite pan/zoom canvas. Open, arrange, edit, search, and
review code without losing the shape of the project.

Built with [C3](https://c3-lang.org/) and raylib 6.

![Yun canvas with file cards, folder clusters, and an import arrow](docs/screenshots/overview.gif)

## Download

Prebuilt builds are on the [latest release](https://github.com/MiguelCock/yun/releases/latest).
Each platform has a core archive and an optional grammar pack:

| Platform | Core archive | Optional grammar pack |
| --- | --- | --- |
| Linux x64 | `yun-*-linux-x64.tar.gz` | `yun-*-linux-x64-grammars.tar.gz` |
| macOS arm64 | `yun-*-macos-aarch64.tar.gz` | `yun-*-macos-aarch64-grammars.tar.gz` |
| Windows x64 | `yun-*-windows-x64.zip` | `yun-*-windows-x64-grammars.zip` |

Extract the core archive and run `yun` (`yun.exe` on Windows). The core archive
contains the executable, `assets/`, syntax queries, `LICENSE`, `README.md`, and
the Lua runtime DLL on Windows. Tree-sitter grammar libraries are optional:
extract the matching `-grammars` archive's `grammars/` directory next to the
executable to enable lazy syntax highlighting, or set `YUN_GRAMMAR_DIR` to a
custom grammar directory. Without the pack, Yun runs with plain-text
highlighting.

Release packaging targets a core raw install of at most 35 MiB and a compressed
core archive of at most 10 MiB; grammar packs are separate and optional. There is
currently no Linux arm64 or macOS x64 build; use
[Build from source](#build-from-source).

## Why a canvas?

- **The project stays visible.** Files are places, not disappearing tabs.
- **Arrange the code the way you think about it.** Drag cards, group folders,
  zoom out for the whole system, zoom in to edit.
- **Dependencies become spatial.** Import arrows connect files; Connections
  explains the external imports that have no project card.

## Demos

### Arrange the project

![Moving a card with snap guides](docs/screenshots/organize.gif)

Move files between folders; snap guides keep the grid tidy while clusters resize
around them.

### See the dependencies

![Hovering an import arrow](docs/screenshots/imports.gif)

Select a file to draw its file-to-file import arrows. Hover an arrow for the
specifier, source line, and target card. External imports stay in Connections.

### Make it yours

![Theme dropdown and live settings](docs/screenshots/settings.gif)

Switch themes and change settings live. The top bar, icons, fonts, canvas, and
editor all restyle together. Skins can add an image or GIF to each surface
separately, from the app background to card, folder, panel, and top-bar chrome.
Open **Settings > Skin** (`Ctrl+,`, then `Ctrl+9`) to edit presets, styles,
surfaces, colours, and GIF playback in-app. Paste or type a path, drop a file,
or use **Browse for image…** to pick one and preview it. Card and folder
wallpapers render on the selection by default; switch **Wallpaper scope** to
**all** to show them everywhere.

### Review with context

![Staging and reviewing a diff](docs/screenshots/git.gif)

Stage changes, inspect inline or side-by-side diffs, and resolve Git work
without leaving the canvas.

More clips — editing, search, console, and top-bar chrome — are in the
[repo demo gallery](docs/guide/demos.md) and the
[GitHub wiki mirror](https://github.com/MiguelCock/yun/wiki).

## Features

- **Canvas** — infinite adaptive grid with centered pixel-snapped crosses and
  theme-polarity contrast, pan/zoom, inertial navigation, minimap,
  fit-to-content, focus mode, low-zoom card LOD that hides names and centers
  language/file icons, locked/free camera modes with a
  free-camera crosshair, and grid/deck/fan card layouts. Opening or closing a
  card leaves the rest of the project in place; folders keep compact bodies with
  file counts; the deck cascades diagonally. Right-click cards or folders to
  pick preset color tags (Red, Orange, Yellow, Green, Teal, Blue, Purple, Pink,
  or None) from a compact horizontal swatch row; tags tint card titles, borders,
  and accents without changing card backgrounds or the active theme, and tint
  folder bodies/surfaces. A docked Explorer tree (`Ctrl+Shift+E` or the top-bar
  Explorer action) mirrors folders and files beside the canvas with shared
  folder open/closed state, click/Enter jumps, keyboard navigation, color/dirty
  dots, and persisted expansion; opening it closes the left-docked Git panel and
  in focus mode it resizes the focused card like the Git panel. Multi-select cards with
  `Shift`/`Ctrl`+click or right-drag marquee, then drag the group together or
  drop it onto a folder (including empty folders, or out to root) to move files
  with target highlight/label feedback; card context menus add **Move to Root**
  and **Move to Parent Folder**.
- **Project** — folder clusters mirror disk folders; drag cards between folders
  to move files; workspace layout, camera, color tags, folder open/closed state
  (shared by the canvas and Explorer), and folded lines persist in
  `.yun/workspace.json` (version 6 with older
  workspace migration).
- **Editor** — piece-table buffers, undo/redo, line numbers, UTF-8 input,
  in-file find/replace, auto-pairs, line/block operations, Markdown preview,
  persistent syntax/delimiter code folding, full Vim modal editing with
  operators, motions, registers, Ex commands, and an in-card Vim
  status/command bar, external-edit reload, and a large-file highlighting
  limit. `:q` exits normal card editing cleanly.
- **Syntax highlighting** — lazy tree-sitter grammars for 50+ languages with
  embedded-language injections, including C3, C, C++, C#, Go, Rust, Zig, Odin,
  Python, JavaScript, TypeScript/TSX, JSON, YAML, TOML, SQL, Bash, HTML, Vue,
  HEEx, Lua, PHP, Ruby, R, Julia, Haskell, Gleam, SOL, Erlang, Elixir, Dart,
  LaTeX, GLSL, HLSL, WGSL, Slang, Metal, and Markdown.
- **Search** — in-file find/replace, project-wide search/replace, fuzzy symbol
  palette, definitions, and the Connections panel.
- **Imports** — language-aware extraction and resolution across the supported
  languages (including C3, Odin, Go, Rust, Python, JS/TS/TSX, PHP, Java/Kotlin/
  Scala/C#, HTML/CSS/SCSS/Sass/Less, Lua, Ruby, R, Julia, Haskell, Dart, and
  more), orthogonal file-to-file arrows, selected/focused arrows rendered above
  neighboring cards with connected cards outlined using their color tag or a
  distinct accent, related-only display, minimum-zoom threshold, and external
  imports in Connections. Connections groups used imports by language-aware
  module identity, hides unused imports/symbols, and shows syntax-highlighted
  usage snippets with emphasized reference tokens, keyboard navigation, and
  framed selected details. See [docs/imports.md](docs/imports.md).
- **Git** — status, stage/unstage, commit/amend, inline and side-by-side diffs,
  hunk staging, branches, fetch/pull/push/sync, conflict resolution, and history.
- **Console** — persistent interactive PTY terminal (ConPTY on Windows) with
  shell auto-detection, editable cwd path bar, OSC cwd/title tracking,
  scrollback/find/selection, sessions, run profiles, and a one-shot command
  runner fallback with ANSI output and history/completion.
- **LSP** — hover, definition, completion, diagnostics, symbols, references,
  rename, code actions, signature help, semantic tokens, and inlay hints.
- **AI assistant and inline completion** — optional, disabled-by-default AI features:
  a docked chat/agent panel with streaming model HTTP providers or external ACP
  agents, in-memory sessions/tabs, context chips, explicit permission cards,
  quick actions, sanitized output, and safe diff preview/apply/reject/undo; plus
  inline ghost text (explicit and debounced triggers, privacy-filtered bounded
  context, accept full/word, reject, Vim Insert/Normal) with Tab/Esc/Ctrl+Right
  and rebindable commands. See [docs/guide/ai.md](docs/guide/ai.md) and
  [docs/ai.md](docs/ai.md).
- **Mods** — sandboxed Lua 5.4 mods with lifecycle events, palette/context-menu
  commands, notifications, and optional render/input overlays.
- **App** — dockable top bar, command palette, customizable keybindings,
  notifications, built-in themes with darker variants and a scrollable theme
  dropdown, icons, crisp cached exact-pixel UI/code fonts, optical
  icon sizing/strokes, DPI scaling, crash recovery, layered config, and dense
  canvas rendering with opaque-card occlusion culling and batched drawing.
- **Skins** — per-surface PNG/JPG/JPEG/JFIF/GIF/BMP wallpapers, in-app Skin
  settings, image picker previews, paper cards, ruled closed pages, explorer
  folders, language colours, wallpaper scope, and grid/deck/fan layouts. See
  [docs/skin.md](docs/skin.md).

## Install

### Prebuilt

Download the core archive for your platform, extract it, and run the executable.
Keep `assets/` and `lib/` (syntax queries) beside it. For syntax highlighting,
extract the optional `-grammars` archive's `grammars/` directory next to the
executable, or point `YUN_GRAMMAR_DIR` at a grammar directory.

### Build from source

Requires the external `c3c` compiler (tested with **0.8.7**). On Linux install
`libx11-dev libxrandr-dev libxinerama-dev libxi-dev libxcursor-dev libgl1-mesa-dev`.

```sh
git clone --recurse-submodules https://github.com/MiguelCock/yun.git
cd yun

scripts/build-tree-sitter.sh linux-x64   # grammar libraries
c3c build                                # build/yun
c3c run                                  # run
c3c run -- /path/to/project              # open a project
c3c run -- --selftest                    # headless smoke test
c3c test                                 # test suite
```

Already cloned without submodules? Run `git submodule update --init --recursive`.

## Documentation

| Guide | What it covers |
| --- | --- |
| [Getting started](docs/guide/getting-started.md) | Download, build, first project |
| [Canvas and navigation](docs/guide/canvas.md) | Cards, folders, modes, pan/zoom, focus, grab |
| [Editing](docs/guide/editing.md) | Editor, highlighting, Markdown, Vim, files |
| [Search and connections](docs/guide/search.md) | Find/replace, symbols, Connections |
| [Import arrows](docs/guide/imports.md) | Arrow semantics, resolution, external imports |
| [Git](docs/guide/git.md) | Source Control, staging, diffs, branches |
| [Console](docs/guide/console.md) | Commands, PTY, sessions, run profiles |
| [LSP](docs/guide/lsp.md) | Server setup and features |
| [Mods](docs/guide/mods.md) | Lua mods and capabilities |
| [AI assistant](docs/guide/ai.md) | Panel, sessions, permissions, quick actions, diff apply/undo |
| [Settings and keybindings](docs/guide/settings.md) | Config, Keys page, themes, DPI |
| [Skins](docs/guide/skins.md) | Wallpapers, folder/card styles, image picker |
| [Troubleshooting](docs/guide/troubleshooting.md) | Missing grammars, LSP, fonts, recovery |

The same guide is mirrored on the
[GitHub wiki](https://github.com/MiguelCock/yun/wiki). Technical references live
in [`docs/`](docs/): AI, imports, Git, LSP, Markdown, mods, and tree-sitter.

## Quick keys

| Key | Action |
| --- | --- |
| `h` `j` `k` `l` / arrows | Select left/down/up/right |
| `Enter` / `i` | Open card or folder |
| `Esc` / `Backspace` | Leave editor or folder; in root, also clears selection |
| Click empty canvas | Clear selection without leaving the current folder |
| `Tab` | Grab selected card/folder; press again to release (snaps if moved) |
| `Tab` / `Esc` (AI ghost visible) | Accept full AI inline completion / reject ghost; normal editor/Vim behavior otherwise |
| `Ctrl+Right` (AI ghost visible) | Accept next word of AI inline completion |
| `Ctrl+Alt+A` | Toggle the Agents / AI assistant panel (also the top bar Agents button) |
| `F6` | Focus the top bar for keyboard navigation (arrows, `Enter`, `Esc` returns) |
| `Shift` + movement | Pan canvas or move grabbed item finely |
| `Shift`/`Ctrl` + click card | Toggle card in the multi-selection |
| Right-drag on canvas | Marquee-select visible cards |
| Drag a selected card | Move all selected cards together |
| Drop selected cards on a folder | Move every selected file into that folder |
| `=` / `-` | Zoom in / out (hold to repeat; top-bar `+`/`-` also hold-repeat) |
| `0` / `f` | Fit current target (or top-bar `%`) / fit entire project |
| `Ctrl+F` / `Ctrl+H` | Find / replace in file |
| `Ctrl+Z` / `Ctrl+Y` / `Ctrl+Shift+Z` | Undo / redo in editor |
| `Ctrl+C` / `Ctrl+X` / `Ctrl+V` / `Ctrl+A` | Copy / cut / paste / select all in editor |
| `Alt+Up` / `Alt+Down` | Move line(s) up / down |
| `Shift+Alt+Down` / `Ctrl+Shift+K` | Duplicate / delete line(s) |
| `Ctrl+/` / `Shift+Alt+A` | Toggle line / block comment |
| `Ctrl+Shift+[` / `Ctrl+Alt+[` / `Ctrl+Alt+]` | Toggle fold / fold all / unfold all |
| `Alt+J` | Join lines |
| `Ctrl+Home` / `Ctrl+End` | Start / end of document |
| `Ctrl+Shift+F` / `Ctrl+Shift+H` | Search / replace in project |
| `Ctrl+Shift+P` | Command palette |
| `Ctrl+Shift+O` | Symbols |
| `Ctrl+Shift+I` | Connections |
| `Ctrl+Shift+E` | Toggle Explorer panel |
| `Ctrl+Shift+G` | Source Control |
| `Ctrl+J` | Console |
| `Ctrl+Shift+T` | Theme dropdown (Settings → Appearance) |
| `Ctrl+Shift+Enter` | Focus mode |
| `F3` (hold) | Frame/update/draw/scan timings |

All bindings are rebindable from **Settings → Keys** or the `keymap` config
object.

## Configuration

Settings are layered:

```
built-in defaults < global config < project config
```

- Global: `<OS config dir>/yun/config.json` (Linux: `~/.config/yun/config.json`).
- Project: `.yun/config.json` at the project root.

Example:

```json
{
  "app": { "theme": "catppuccin_mocha" },
  "editor": { "font_size": 14, "vim_mode": false },
  "canvas": { "follow_selection": true },
  "arrows": { "related_only": true, "min_zoom": 0.05 },
  "keymap": { "save": "Ctrl+S" },
  "lsp": { "c3": "c3lsp" }
}
```

Unknown keys warn and are ignored. A missing config is valid. Project `.yun/`
also holds disposable import/symbol caches and the crash-recovery journal.

## Versioning and releases

Yun is pre-1.0:

- `0.0.x` — small patch releases.
- `0.x.0` — a large, stable batch of changes.
- `1.0.0` — first stable release.

The version lives in [`project.json`](project.json) and `yun::version.APP_VERSION`
(kept in sync by a test). Release builds are produced by
[`release.yml`](.github/workflows/release.yml) from a `v*` tag that must match
`project.json`.

```sh
git tag v0.7.1
git push origin v0.7.1
```

Tagging builds stripped Linux x64, macOS arm64, and Windows x64 core archives
plus optional `-grammars` packs with SHA-256 checksums and publishes a GitHub
Release. Core raw installs target ≤35 MiB and compressed core archives target
≤10 MiB, with grammars packaged separately. Merging a normal PR never publishes.

Release notes are kept in [`docs/releases/`](docs/releases/). See
[`docs/contributing/release.md`](docs/contributing/release.md) for release
gating, verification, and wiki sync (including the required `WIKI_TOKEN`
secret).

## Contributing

The branch model is `main` (release) ← `development` (integration) ←
`<issue>-<slug>` feature branches. Open PRs into `development`, keep CI green,
and reference the issue. See [CONTRIBUTING.md](CONTRIBUTING.md) and
[AGENTS.md](AGENTS.md).

## Known limitations

- Very large projects and full large-file indexing remain active work.
- LSP servers are user-supplied; Yun does not bundle them.
- Prebuilt targets are Linux x64, macOS arm64, and Windows x64.
- Windows runtime validation is still in progress.
- Consistent overlay enter/exit animations and remaining core file size targets
  are deferred follow-ups (#443, #444).

## License

MIT. See [LICENSE](LICENSE). Vendored libraries and assets keep their own
licenses; see the `LICENSE`/`OFL.txt` files inside `lib/*.c3l` and
`assets/fonts/`.

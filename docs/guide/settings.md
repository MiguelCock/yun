# Settings and keybindings

![Theme dropdown and live settings](../screenshots/settings.gif)

Open Settings with `Ctrl+,`, the top-bar settings icon, or the command
palette. Settings are grouped into General, Appearance, Editor, Canvas,
Integrations, Keys, Console, Advanced, and Skin. Every page scrolls with the
mouse wheel and shows a scrollbar when content overflows; section headings are
accent-colored and divided from the next section. `Page Up`/`Page Down` and
`Home`/`End` move through the selected list.

The Integrations page includes Git, Language servers, and an AI section (group
heading `AI`). See [AI assistant](ai.md) for enabling AI, inline completion,
panel sessions, permissions, quick actions, and diff apply/undo.

## Config layers

Settings are JSON with three layers:

```
built-in defaults < global config < project config
```

- Global: `<OS config dir>/yun/config.json` (for example
  `~/.config/yun/config.json` on Linux).
- Project: `.yun/config.json` under the project root.

Unknown keys warn and are ignored. Changes in the Settings panel apply live.
`Tab` switches the global/project scope; `Del` resets the selected value.
Global-only settings and sections (currently the entire `ai` section and
`app.updates_enabled`) are never applied from project config and always save to
the global layer.

Update checks are opt-in through `app.updates_enabled` (default `false`).
When enabled, Yun asks the GitHub Releases API for the latest release in the
background, compares it with the running version using semver, and shows a
dismissible notice with a **Release notes** link when a newer version exists.
Checks are throttled to once per 24 hours and back off for 1 hour, 6 hours,
then 24 hours after failures. Yun never downloads or installs updates
automatically. The global `updates` object in `config.json` stores
`last_update_check`, `failures`, `available_version`, `release_url`, and
`dismissed_version`; it is omitted from project config. The **Check for
Updates** command runs an explicit check when update checks are enabled and
the system `curl` executable is required for network access.

## Common sections

- `app` — theme, UI font/scale, corner radius, icon themes, top-bar position,
  animations, optional glass materials (`glass`: `off` default, `frosted`, or
  `liquid`), external reload, sleep-editors, submodule scanning, and opt-in
  update checks (`updates_enabled`, global-only).
- `editor` — font size/family, line height, padding, indentation, auto-indent,
  auto-closing pairs, caret blink, scroll margins, wheel lines, line numbers,
  Vim mode, autosave, undo budget, large-file highlighting limit.
- `canvas` — zoom limits/step, pan/zoom smoothing, inertia, drag threshold,
  grid spacing (`grid_cell`, default `64`, range `16`–`512`) and element sizes
  in screen pixels (`grid_line_width` default `1.0`, range `0.25`–`8.0`;
  `grid_dot_radius` default `1.0`, range `0.25`–`8.0`; `grid_cross_size`
  default `2.5`, range `0.5`–`16.0`), grid pattern (`lines`, `dots`, `crosses`,
  `diamonds`), snapping, fit-on-open, and initial camera lock
  (`follow_selection`, default `true`).
- `arrows` — enabled, related-only, draw-on-top, minimum zoom, labels, line/hover thickness,
  arrowhead size, hover tolerance, rescan debounce, workers, line style.
- `search` — file-size/match/result limits, workers, debounce, preview length.
- `console` — output/history limits, panel height, auto-scroll, ANSI colors,
  headers, clear-on-run, kill-on-close, notifications, persistence, interactive
  terminal (`pty`, enabled by default on supported platforms), and shell
  executable (`shell`, empty auto-detects `$SHELL` or a platform shell).
- `git` — binary, auto-refresh and debounce, discard confirmation, remote.
- `lsp` — language-id to server command mapping.
- `ai` — **global-only** and disabled by default (`ai.enabled = false`):
  grouped into **Agent (ACP)** (`ai.agent`, default `opencode`, plus optional
  `ai.agent_command` override for OpenCode's `opencode acp`), **Built-in model
  (optional)** (`ai.provider`, `ai.model`, `ai.endpoint`, `ai.secret_env`
  environment-variable name for built-in chat/inline completion, separate from
  agents), **Inline completion and limits** (`ai.inline_completion`, debounce,
  inline/chat token limits; inline completion requires a valid built-in provider
  and model id), **Context and permissions** (open files, diagnostics,
  imports — all off; auto-approve reads/writes/commands — all off), and
  **Sessions** (`ai.persist_sessions`, default `true`, saves sanitized project
  sessions to `.yun/ai-sessions.json`, restores them on reopen, and maintains
  the bounded global recent-session metadata catalog), and **Panel appearance**
  (`ai.panel_font_size` default `13`, `ai.panel_opacity` default `0.92`,
  `ai.panel_width` default `392`; all global-only).
  `ai.secret_env` is only an environment variable name, never a key value;
  API-key config keys are rejected with a warning and nothing is stored. Project
  `.yun/config.json` values under `ai` are ignored with a warning, project
  saves omit the section, and the Settings panel always edits/saves AI rows
  globally even when Project scope is selected. See
  [AI settings, trust, and commands](../ai.md#settings-config-and-project-trust-571)
  and [AI assistant](ai.md).
- `minimap` — enabled, size, and zoom threshold (`0.0` default keeps the minimap visible at every zoom; a positive value hides it at or above that zoom).
- `skin` — preset, card/folder styles, closed height, language colours,
  per-surface images, image scope, and GIF playback. Use the **Skin** page
  (`Ctrl+9` from Settings) to edit and preview them.
- `mods` — enable mods and grant render/input capabilities.
- `run` — named command profiles for `F5`.

Setting `app.animations` to `false` enables reduced motion: text carets stay
steady, tooltips and notifications appear immediately, canvas motion snaps
without inertia, top-bar hover/focus states apply immediately, animated GIF
skin surfaces stay on the first frame, and `app.glass = "liquid"` falls back to
the normal opaque/translucent surfaces. Consistent overlay enter/exit animations
are a deferred follow-up under #443.

## Glass materials

`app.glass` is opt-in and defaults to `off`. `frosted` adds a bounded backdrop
blur, theme-derived tint/scrim, and edge highlight to rounded
`PANEL`/`MENU` surfaces (settings, palette, menus/context menus, tooltips,
AI/Connections/browser/notifications/update notice, and rounded docked
panels). `liquid` uses a stronger blur/refraction/edge preset and falls back
to normal surfaces when reduced motion is enabled. Text, focus rings,
selection colors, skins, and interaction/semantics stay intact. Per-surface
fill and opacity are preserved and blended into the glass tint, then clamped
to contrast-safe strength. Theme tokens adapt tint strength/color across all
built-in themes and skin presets using worst-case (dark/light/midtone)
backdrop validation, keeping primary, dim, header, disabled, selected, and
focus-ring contrast floors.

Glass falls back automatically when disabled, unsupported (no active
OpenGL/window/capability or shader failure), invalid/offscreen, over the
bounded per-frame surface budget, or reduced-motion-blocked (`liquid`).
Fallback preserves the existing fill + skin surface and records detailed
reasons/counters for diagnostics. Boundaries: one deterministic throttled
capture per two frames using a bounded FBO downsample/readback (no full-screen
CPU copy), 320px/65536-pixel capture cap, 128x128 per-surface upload,
separable pre-blur radius 1–3, and at most six glass surfaces per frame.
It uses modest extra frame time when enabled (most noticeable on software
GL); leave it `off` on slow/software-rendered systems or use it selectively
with smaller surfaces. Rounded surfaces require a corner radius above 0.5 px,
so `blueprint`/`terminal` square panels/menus (panel radius 0), zero-radius
flush docked edges, headers, cards, folders, editor content, and topbar/app
backgrounds keep their existing surfaces (documented follow-up for later UI
migration). The setting is independent of the removed legacy `glass` skin
preset; see [skins](skins.md#style-profiles).

## Keybindings

The **Keys** page is a searchable card grid grouped by General, Canvas, Editor,
Console, Overlays, Settings, Top bar, and AI. Each row shows the command,
description, current chord, source badge, and conflict marker. `Toggle AI Panel`
defaults to `Ctrl+Alt+A`; the other AI commands start unbound to avoid
conflicting with existing editor/Vim/chords and can be assigned here or through
`keymap`.

- `Enter` or click a shortcut chip to capture a new chord.
- `Del` unbinds; `Backspace` resets the selected command.
- `Esc` cancels or clears search.
- Chords use `Ctrl`, `Shift`, `Alt`, `Super`, letters/digits, punctuation, named
  keys (`Enter`, `Esc`, `Tab`, `PageDown`, function keys, keypad keys), for
  example `Ctrl+Shift+P`.

Bindings can also be written directly under `keymap`:

```json
{
  "keymap": {
    "save": "Ctrl+S",
    "toggle_console": "Ctrl+J"
  }
}
```

## Appearance

Built-in themes are Yun Dark, Yun Light, Dracula, One Dark, Gruvbox
(Dark, Darker, Light), Nord, Catppuccin (Mocha, Mocha Darker, Latte), Tokyo
Night, Monokai, Solarized (Dark, Light), Kanagawa, Rose Pine, Everforest Dark,
GitHub (Dark, Light), plus darker variants of the dark themes: `yun_dark`,
`dracula`, `one_dark`, `gruvbox_dark`, `nord`, and `catppuccin_mocha` each have
a `*_darker` palette.

The **Theme** setting opens a scrollable dropdown with colour previews; `Enter`
or click opens it, `Up`/`Down`, `PageUp`/`PageDown`, `Home`/`End`, and the mouse
wheel navigate, `Enter` or click applies the highlighted theme live, and `Esc`
cancels. Other enum settings use the same dropdown. `Ctrl+Shift+T` opens
**Settings → Appearance** with the theme dropdown open. UI scale, UI font,
corner radius, and icon themes are under Appearance. File/language icon
overrides can be placed in `<config dir>/yun/icons/<theme>/<name>.png`.

## DPI

Text and layout scale with the display DPI and `app.ui_scale`. UI text is drawn
from cached exact-pixel font atlases per requested size (instead of scaling a
single bitmap atlas), and code/editor text loads at the matching physical atlas
size, keeping glyphs crisp across UI scales and focused/100% editing views. Icons
enforce a minimum optical size and consistent stroke weight, with clamped
toolbar, card-title, folder, and panel sizes. The render viewport and scissor
state are reset each frame to the current framebuffer size so resized or
high-DPI Windows windows paint the full client area. Set `YUN_DEBUG_UI=1` to
print window, render, monitor, DPI, theme, asset, and working-directory
diagnostics to stderr.

## Top bar

`app.topbar_position` can be `top`, `bottom`, `left`, or `right`. Top-bar
actions are icon-only in every dock position. Hover, focus, pressed, and active
states use circular backdrops on the top/bottom bars and compact rounded
capsules on the left/right rails, with theme-derived colors; keyboard focus also
shows a focus ring. Hovering an action shows a tooltip with its label and
shortcut, and active toggle actions keep an accent backdrop and indicator dot
clear of the focus ring. Hover and focus never resize buttons, expand labels, or
shift neighboring actions. When docked to `left` or `right`, the bar uses the
same compact thickness as the top/bottom bar height and shows an icon-only rail
with tooltips. It includes New, Open,
Save, Search, Git, Console, Connections, Explorer, Arrows, Settings, and Agents
actions. New File, Open, Search, Git, Console, Connections, and Explorer toggle
their prompt, browser, search, panel, or docked tree closed when clicked again.
The **Explorer** button (`Ctrl+Shift+E`) toggles the project tree panel beside
the canvas and stays highlighted while it is open; the **Agents** button opens
or closes the AI assistant panel (`Ctrl+Alt+A`), shows an active state while the
panel is visible, and still opens the panel when AI is disabled so it can display
the setup hint. Panels docked on the same side are mutually exclusive: opening
Explorer closes the Git panel (and vice versa), and opening Connections closes
the AI assistant panel (and vice versa).

Press `F6` (the rebindable `focus_top_bar` command) to enter `TOP BAR` keyboard
focus, move between actions with the arrow keys, activate with `Enter` or
`Space`, and return to `MOVE` with `Esc` or `Tab`. Mouse top-bar clicks and zoom
press-hold controls work without entering keyboard focus.

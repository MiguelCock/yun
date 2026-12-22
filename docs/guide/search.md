# Search, symbols, and connections

![Project-wide search](../screenshots/search.gif)

## Find in the current file

`Ctrl+F` opens the find bar for the focused card. `Ctrl+H` adds replace mode.
The query and replacement fields render inside the card at any canvas pan or
zoom, scroll horizontally for long text, accept UTF-8 input, and support
`Ctrl+V` paste. Matches update as you type, and the bar shows the current match
position (`1/2`, with `+` when results are capped).

`Tab` switches between the query and replacement fields. `Enter` moves to the
next match and `Shift+Enter` to the previous one. `Ctrl+H` replaces the current
match and `Ctrl+Enter` replaces all matches. Replacements update the card
buffer, syntax highlighting, Markdown preview, LSP document state, dirty
indicator, and match counts in place; each replacement is recorded in undo
history, so `Ctrl+Z` restores it. `Esc` closes the bar.

## Search the project

`Ctrl+Shift+F` opens project-wide search. `Ctrl+Shift+H` opens it in replace mode.

- Case-sensitive and whole-word toggles are in the search panel.
- Results are grouped by file and show line/column previews.
- `Up`/`Down` select a result and repeat while held; `PageUp`/`PageDown` scroll
  a page. Click a result to open it, or press `Enter` to open the selected match
  at its line.
- Replace writes closed matched files immediately. Open files become dirty and
  the change is undoable.
- Limits for file size, matches per file, total results, workers, and debounce
  are configurable under `search`.

The Open Project browser, project search, command palette, problems list,
symbols palette, and image picker use the shared hold-to-repeat list navigation.
Click rows to select or activate them where supported; the Open Project browser
also supports wheel scrolling plus `PageUp`/`PageDown` and `Home`/`End`.

## Symbols

`Ctrl+Shift+O` opens the project symbol palette. It indexes functions, types,
constants, and other declarations from tree-sitter and, when available, LSP
document symbols. Type a fuzzy query, navigate with `Up`/`Down` (hold to
repeat), and press `Enter` or click a symbol to jump.

`F12` requests go-to-definition for the symbol under the caret when an LSP
server is running.

## Connections

`Ctrl+Shift+I` or the top-bar Connections action opens the **Connections** panel for the focused card. It groups connections by module into two sections:

- **Imported / modules used** — outgoing modules or files the active card used, titled by target module/file (C3 module names, Python dotted modules, Go package paths, Rust modules, JS/TS package or file paths, Java/Kotlin/Scala/C# packages, PHP/Ruby/Elixir/etc. module paths, and C/C++/HTML/CSS/asset files);
- **Importing / used by** — incoming modules or files importing the active module, titled by source module/file rather than repeating the active file.

Only imports and symbols that are actually used are listed; unused imports and unused exports are omitted, while genuine file, asset, and side-effect dependencies are kept. A module row aggregates its member files and shows the selected destination in the right detail pane with a shadow/border frame. Used symbols list their aliases and usage sites; code snippets use tree-sitter syntax colors and the matched reference token is larger and accent-colored.

Use `Up`/`Down`, `Page Up`/`Page Down`, and `Home`/`End` to move through the module list. `Enter` or `Right` enters the right-hand reference list, where the selected reference is framed and can be activated with `Enter` to jump to its line. `Escape` returns from the reference list to the module list, and `Escape` again closes the panel. While Connections is focused, editor input is suppressed so keystrokes do not modify code behind the panel. The mouse wheel scrolls the module list or detail pane independently without snapping back to the selected row, and both lists update after code or import edits without closing the panel. Clicking a module row selects it, clicking a symbol jumps to its declaration, and clicking a usage jumps to that source line. Jumps expand collapsed folders, unfold code folds in the target range, open closed target cards, and briefly highlight the destination line. Hovering an import arrow also fills the panel; clicking the arrow navigates to its source or target.

External imports are not drawn as arrows. They are shown here because they have no project card to point at.

## Next

- [Import arrows](imports.md)

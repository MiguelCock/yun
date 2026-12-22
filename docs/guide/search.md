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

`Ctrl+Shift+I` or the top-bar Connections action opens the **Connections** panel for the focused card. It lists:

- outgoing imports and the files they resolve to;
- incoming importers;
- imported symbols, aliases, and usage sites when the language supports them;
- external packages that do not resolve inside the project.

Click a row to jump to the import or usage. Jumps expand collapsed folders,
unfold code folds in the target range, open closed target cards, and briefly
highlight the destination line. Hovering
an import arrow also fills the panel; clicking the arrow navigates to its source
or target.

External imports are not drawn as arrows. They are shown here because they have
no project card to point at.

## Next

- [Import arrows](imports.md)

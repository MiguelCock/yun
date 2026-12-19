# Editing

![Editing a C3 card](../screenshots/edit.gif)

Yun's editor is a piece-table text buffer with syntax highlighting from
tree-sitter. Each card keeps its own cursor, scroll position, undo history, and
highlighting state.

## Open and edit

Select a card and press `Enter` or `i`. The top bar changes to `EDIT` and the
caret appears in the card. Press `Esc` to return to `MOVE`; the card stays
selected.

The card title shows a dirty dot while the buffer has unsaved changes. Save with
`Ctrl+S` or the top-bar save action. When another program changes a file, Yun can
reload it or keep your buffer.

## Editing keys

- Caret: arrow keys, `Home`/`End`, `PageUp`/`PageDown`
- Word movement: `Ctrl+Left` / `Ctrl+Right`
- Selection: `Shift` + movement keys
- Word deletion: `Ctrl+Backspace` / `Ctrl+Delete`
- Indent/outdent: `Tab` / `Shift+Tab`
- Undo/redo: `Ctrl+Z` / `Ctrl+Y`
- Copy/cut/paste/select all: `Ctrl+C` / `Ctrl+X` / `Ctrl+V` / `Ctrl+A`
- Find/replace in file: `Ctrl+F` / `Ctrl+H`

## Syntax highlighting

Grammars are loaded lazily from the release's `grammars/` directory (install the
optional `-grammars` pack next to the executable, or set `YUN_GRAMMAR_DIR`; see
[Getting started](getting-started.md)). Yun supports C3, C, C++, C#, Go, Rust,
Zig, Odin, V, Nim, Python, JavaScript,
TypeScript, TSX, JSON, YAML, TOML, SQL, Bash, XML, Diff, Dockerfile, INI, CSV,
HCL, Nix, GraphQL, CSS, SCSS, Sass, Less, HTML, Vue, HEEx, Lua, PHP, Ruby, R,
Julia, Haskell, Gleam, SOL, Erlang, Elixir, Dart, LaTeX, GLSL, HLSL, WGSL,
Slang, Metal, and Markdown, including embedded-language injections.

Large files above `editor.highlight_max_mb` (4 MB by default) render as plain
text instead of being parsed.

## Markdown preview

Markdown cards can switch between source and a rendered preview with
`Ctrl+Shift+V`, the card title preview icon, or the command palette. The preview
supports headings, lists, tables, fenced code, blockquotes, links, and inline
emphasis.

## Vim mode

Enable `editor.vim_mode` in settings or config. Vim mode routes editing keys
through a modal engine with Normal, Insert, Visual character (`v`), Visual
line (`V`), and Replace (`R`) modes. Press `Esc` to cancel a pending command or
return from Insert/Visual/Replace to Normal; Insert `Esc` moves the caret left
one character within the line. The command palette and global shortcuts still
work outside the editor.

### Supported Vim matrix

- **Counts and repeat**: counts on motions, operators, and commands; `.`
  repeats the last change (a supplied count overrides the recorded count);
  undo `u` / redo `Ctrl+R` group each change or Insert session into one step;
  macros `q{a-z}`, `@{a-z}`, and `@@`.
- **Normal motions**: `h j k l`, `w W b B e E`, `ge`/`gE`, `0 ^ $`, `gg G`,
  `f/F/t/T` followed by `;`/`,`, `%` matching brackets, `/ ?` search request,
  `n N` repeat the last search, and `* #` keyword search under the cursor.
  `H`, `M`, and `L` are not implemented because the engine has no viewport
  geometry.
- **Operators**: `d c y p P x X s S D C Y r R ~ J > <`, linewise `dd cc yy`,
  `D/C/S/Y` line semantics, and case operators `g~`/`gu`/`gU` (motion or
  doubled line form). Pasting distinguishes characterwise and linewise
  registers and honors counts.
- **Text objects**: `iw aw`, `iW aW`, bracket pairs `i( a(`, `i) a)`, `i[ a[`,
  `i] a]`, `i{ a{`, `i} a}`, `i< a<`, `iB aB`, quote objects (`i"`, `a"`, `i'`,
  `a'`, and backtick variants), plus paragraphs `ip`/`ap`.
- **Registers**: unnamed register, named `a-z` (uppercase appends), yank
  register `"0`, black-hole `"_`, and system clipboard `"+`/`"*` via the
  raylib clipboard (linewise clipboard text uses a trailing newline). The
  unnamed register tracks the latest yank/delete; counts apply to pastes.
- **Insert/Replace editing**: printable UTF-8 input, `Backspace`/`Delete`,
  arrows, `Home`/`End`, `Enter`, `Tab`, `Ctrl+W` (delete word back),
  `Ctrl+U` (delete to line start), `Ctrl+H` (backspace), and `Ctrl+R
  {register}` (insert register text). Replace mode `R` overwrites characters
  on the line and extends at end of line.
- **Visual modes**: character and line selection, motions extend the
  selection, `o` swaps ends, `d`/`x`/`c`/`y` act on the selection, `p`/`P`
  replaces it with register text, `>`/`<` indent/outdent, `~`/`u`/`U` change
  case, `gv` reselects the last selection, and `Esc` exits.
- **Ex commands**: `:w`, `:q`, `:wq`/`:x`, `:q!`, and `:e path`/`:edit path`;
  literal substitutions `:s/old/new/[g]` with ranges `%`, `.`, `$`, line
  numbers, and `a,b` or `.,$`, for example `:%s/foo/bar/g`. The command line
  supports Left/Right/Home/End/Delete/Backspace editing and Up/Down history.
- **Insert Esc and failures**: empty buffers, failed motions, unmatched
  patterns, missing registers, and invalid commands are no-ops that keep the
  cursor within the buffer and on UTF-8 boundaries.

`test/input/vim.input` and `test/input/vim_fixture` provide a deterministic
input-script smoke scenario for Normal/Insert editing, undo/redo, `:s`, and
`:w`.

Out of scope: Vimscript, plugins, custom mappings, folding, windows/splits/
tabs, marks, visual block mode, `H`/`M`/`L`, full Vim regular expressions and
substitute flags, and the complete Ex command set.

## File handling

- New files and folders: top bar or context menu.
- Rename/duplicate/delete/copy path: context menu, card shortcuts, or command
  palette.
- Drag a card over a folder cluster to move the file on disk.
- Duplicate a card to create a copy beside it.

## Next

- [Search, symbols, and connections](search.md)
- [Settings and keybindings](settings.md)

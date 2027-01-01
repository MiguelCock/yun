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

- Caret: arrow keys, smart `Home` (toggles between column 0 and the first
  non-whitespace column; blank or whitespace-only lines go to column 0), `End`
  (line end), `Ctrl+Home`/`Ctrl+End` (document bounds), `PageUp`/`PageDown`
- Word movement: `Ctrl+Left` / `Ctrl+Right`
- Selection: `Shift` + movement keys, `Shift`+click in the editor, double-click
  for a word, triple-click for a line; dragging near an edge auto-scrolls
- Word deletion: `Ctrl+Backspace` / `Ctrl+Delete`
- Indent/outdent: `Tab` / `Shift+Tab` (single line or all selected lines)
- Undo/redo: `Ctrl+Z` / `Ctrl+Y` (or `Ctrl+Shift+Z`)
- Copy/cut/paste/select all: `Ctrl+C` / `Ctrl+X` / `Ctrl+V` / `Ctrl+A`
- Line operations: `Alt+Up` / `Alt+Down` move, `Shift+Alt+Down` duplicate,
  `Ctrl+Shift+K` delete, `Alt+J` join lines
- Comments: `Ctrl+/` toggles line comments using the language's token
  (`//`, `#`, `--`, `%`, or a block-comment fallback such as `<!-- -->`);
  `Shift+Alt+A` toggles block comments when the language has them
- Folding: `Ctrl+Shift+[` toggles the fold at the cursor, `Ctrl+Alt+[` folds
  all, and `Ctrl+Alt+]` unfolds all; click a gutter fold marker to toggle it
- Find/replace in file: `Ctrl+F` / `Ctrl+H` (replace current/all updates the card and is undoable)

`editor.auto_closing_pairs` (on by default) inserts matching `()` `[]` `{}`
`""` `''` and backticks, skips over an existing closer, wraps selections,
deletes adjacent pairs with `Backspace`, and expands an indented block when
pressing `Enter` between bracket pairs. Quotes only auto-close in opening
contexts, so apostrophes and escaped quotes stay literal. Toggle it in Settings
or config when you prefer raw typing. These editor conveniences (including
smart `Home`) apply to non-Vim editing; Vim Insert/Replace keep literal Vim
semantics while still sharing LSP completion triggers and refiltering.

Copying or cutting with no selection uses the current line. Pasting normalizes
`CRLF`/`CR` line endings to `LF`.

## Code folding

Foldable regions come from the active language's tree-sitter tree plus matched
`{}` `()` `[]` delimiters spanning multiple lines, so braces, brackets,
parentheses, and syntax blocks (for example Python `def`/`if`/`class` blocks
and Nim-style indented blocks) fold without matching delimiters inside comments
or strings. Gutter chevrons mark foldable headers; a collapsed fold draws a
triple-dot placeholder with the hidden line count next to the header line and
hides the covered lines from rendering, selection, diagnostics, find highlights,
minimap viewport, caret mapping, and vertical/page movement. Moving into a
hidden range clamps to its header; jumping to a folded line (find, symbols,
go-to-definition, LSP, search) expands the fold first. Edits before or inside a
fold shift its range, and invalidated folds are dropped safely.

Folded ranges are stored per card in `.yun/workspace.json` and restored when the
project reopens. In Vim Normal mode, `za` toggles the fold at the cursor, `zc`
closes it, `zo` opens it, `zM` folds all regions, and `zR` unfolds all.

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

Preview text is selectable and copyable: drag over rendered text, double-click a
word, triple-click a line, Shift-click or use Shift+arrows/Home/End to extend,
`Ctrl+A` to select all, and `Ctrl+C` to copy sanitized plain text (with spaces
and list/code indentation reconstructed). `Esc` clears a preview selection.
Clicking without dragging returns to the source editor at the clicked block
after the double-click interval, so double/triple-click selection and drag
selection can begin in the preview; the wheel scrolls the preview independently.
The preview is read-only while focused: Copy, Select All, Find/Replace (find
navigation only), and Save remain available, while source-mutating commands
(Cut, Paste, Undo, Redo, typing, formatting/code actions/rename, and find-bar
replace) are blocked. Right-clicking the preview does not move the source caret
or selection.

## AI inline completion

Enable AI (`ai.enabled`) and inline completion (`ai.inline_completion`) in
**Settings → Integrations → AI**, with a provider/model/endpoint (and the
required credential environment variable for Anthropic/OpenAI/Gemini). Both
switches are off by default, so no AI request or context is built until they
are configured; see [docs/ai.md](../ai.md#inline-completion-547) for settings,
privacy, and provider details.

- Trigger explicitly with the `ai_inline_trigger` command (command palette or a
  chord bound under **Settings → Keys**; inline completion commands have no
  default shortcut, while `Toggle AI Panel` defaults to `Ctrl+Alt+A`).
  When inline completion is enabled, edits in the editor (and Vim Insert)
  schedule an automatic request after `ai.inline_debounce_ms`; `0` means request
  immediately after edits. Vim Normal uses the explicit trigger.
- With ghost text visible: `Tab` accepts the full suggestion, `Esc` rejects it,
  and `Ctrl+Right` accepts through the first word (leaving any remainder as
  ghost text). `ai_inline_accept`, `ai_inline_accept_word`, and
  `ai_inline_reject` are rebindable commands for the same actions. With no
  ghost visible, Tab/Esc/Ctrl+Right keep their normal editor and Vim behavior.
- Typing, backspace, cursor/selection changes, switching or closing the card,
  mode changes, window blur, disabling AI, `ai_stop`, or rejecting cancels the
  pending request and clears ghost text. A suggestion only applies if the card,
  document version, cursor, and selection still match when it arrives.
- Accepting replaces the current selection and commits through the normal
  editor history path (dirty marker, highlighting, Markdown preview, LSP
  `didChange`, imports/symbols/find bar refresh, scroll reveal). Full accept is
  one undo/redo step. In Vim Insert, Esc rejects before leaving Insert, Tab
  accepts through literal Insert events so the insert session undoes as one step
  and `.` repeats it; Vim Normal accepts with undo support and stays Normal.
- Context includes the active buffer's language, project-relative path, cursor
  position, bounded surrounding/head text, selection, and — only when enabled —
  open/attached files, diagnostics, and imports. `.git/`, `.yun/`, secret files
  (`.env*`, keys, certs, credentials/tokens/passwords), and outside-project
  files unless attached are skipped; context is bounded (24 KiB default) with
  UTF-8-safe truncation and never logged.

## Vim mode

Enable `editor.vim_mode` in settings or config. Vim mode routes editing keys
through a modal engine with Normal, Insert, Visual character (`v`), Visual
line (`V`), and Replace (`R`) modes. Press `Esc` to cancel a pending command or
return from Insert/Visual/Replace to Normal; Insert `Esc` moves the caret left
one character within the line. The command palette and global shortcuts still
work outside the editor.

While Vim mode is enabled, the active open card editor (in-place or full-screen
focus) shows a bottom status and command bar inside its editor area. The bar is
clipped to the card and reserves vertical space above it so text and the
scrollbar stay clear. Its persistent statusline shows the mode badge
(`NORMAL`/`INSERT`/`VISUAL`/`VISUAL-LINE`/`REPLACE`), pending counts and
operators (for example `3d`, `di`, `2f`), pending `g`, register selection, and
transient Ex command messages. Pressing `:` shows the live Ex line with prefix,
caret, horizontal scrolling, history, and completion; `/` and `?` show the
live search line with the same caret/scroll behavior, synced with the find-bar
query and direction. The bar hides when there is no active open editor, the
card closes, or Vim mode is disabled.

### Supported Vim matrix

- **Counts and repeat**: counts on motions, operators, commands, and word text
  objects (`2diw` and `d2iw` both act on two words); `.` repeats the last change
  (a supplied count overrides the recorded count, including insert changes);
  `2D`/`2C` span lines and consume their count; pure inserts `i/a/I/A` repeat
  inserted text with a count, while `[count]o`/`[count]O` open counted lines;
  undo `u` / redo `Ctrl+R` group each change, Insert session, or Ex `:s`
  substitution into one step; macros `q{a-z}`, `@{a-z}`, and `@@`.
- **Normal motions**: `h j k l`, `w W b B e E`, `ge`/`gE`, `0 ^ $`, `gg G`,
  `f/F/t/T` followed by `;`/`,`, `%` matching brackets, `/ ?` search, `n N`
  repeat the last search (find-bar query or `*`/`#` keyword pattern), and
  `* #` keyword search under the cursor. Enter commits `/` forward to the next
  match at/after the cursor and `?` backward to the previous match (wrapping);
  Esc cancels without moving the cursor and restores the previous query and
  Vim search state, so `n`/`N` repeats the prior search or is a no-op if none.
  Adjacent `dt`/`dT` behaves like Vim's
  zero-motion delete and removes the character under the cursor. Arrows,
  `Home`/`End`, and `Backspace` act as motions, including with a pending
  operator; pending `g` cancels cleanly. `H`, `M`, and `L` are not implemented
  because the engine has no viewport geometry.
- **Operators**: `d c y p P x X s S D C Y r R ~ J > <`, linewise `dd cc yy`,
  `D/C/S/Y` line semantics, and case operators `g~`/`gu`/`gU` (motion or
  doubled line form). Pasting distinguishes characterwise and linewise
  registers, honors counts, and preserves blank lines in linewise registers
  and clipboard text. Register selection (`"a`) works in Normal and Visual
  modes and is cleared when a command does not consume a register.
- **Text objects**: `iw aw`, `iW aW` (with counts), bracket pairs `i( a(`,
  `i) a)`, `i[ a[`, `i] a]`, `i{ a{`, `i} a}`, `i< a<`, `iB aB`, quote objects
  (`i"`, `a"`, `i'`, `a'`, and backtick variants), plus paragraphs `ip`/`ap`.
- **Registers**: unnamed register, named `a-z` (uppercase appends), yank
  register `"0`, black-hole `"_`, and system clipboard `"+`/`"*` via the
  raylib clipboard (linewise clipboard text uses a trailing newline; a lone
  newline is a valid blank linewise register). The unnamed register tracks the
  latest yank/delete; counts apply to pastes (`2"aP` pastes twice); visual
  register prefixes such as `vl"ad` delete into register `a`.
- **Insert/Replace editing**: printable UTF-8 input, `Backspace`/`Delete`,
  arrows, `Home`/`End`, `Enter`, `Tab`, `Ctrl+W` (delete word back),
  `Ctrl+U` (delete to line start), `Ctrl+H` (backspace), and `Ctrl+R
  {register}` (insert register text). Vim Insert keeps the editor's LSP
  completion open and runs its trigger detection/refilter path. Standard
  editor shortcuts also work in Vim mode: `Ctrl+C` copies the visual selection
  or current line, `Ctrl+X` cuts it, `Ctrl+V` pastes clipboard text (encoded as
  Insert/Replace events for dot-repeat, or through the unnamed register /
  visual paste in Normal/Visual modes), and `Ctrl+A` selects the whole buffer
  (in Insert/Replace for replacement; in Normal/Visual by entering/expanding
  Visual selection and cancelling pending Vim input). The Normal/Visual
  selection is recorded for `.` repeat, so `Ctrl+A d` then `.` repeats the
  full-buffer delete without leaving pending input; `Ctrl+A` in Visual-Line
  keeps linewise mode so repeated `>`/`<` and linewise delete/register
  operations apply to all selected lines. `Ctrl+Z`/`Ctrl+Y`
  (`Ctrl+Shift+Z`) undo/redo in Normal/Insert/Replace alongside Vim
  `u`/`Ctrl+R`; `Ctrl+R` in Insert remains register insert. `Ctrl+H` stays a
  Vim key in Vim mode (backspace/register restore in Insert/Replace, left
  motion in Normal) and does not open the UI Replace bar; non-Vim `Ctrl+H`
  still opens Replace. Replace mode `R` overwrites characters on the line
  (extending at end of line); `Tab` overwrites the current cell with a tab.
  `Backspace` restores the immediately preceding Replace overwrite at its
  recorded position; Enter, Delete, arrow or other position-changing edits
  clear that replace history so Backspace never restores text at a stale
  offset. With no pending Replace edit, Backspace deletes a preceding line
  break (joining lines) or moves back; with an active selection (for example
  after `Ctrl+A`), Insert/Replace edits replace the selection.
- **Visual modes**: character and line selection, motions extend the
  selection, `o` swaps ends, `d`/`x`/`c`/`y` act on the selection, `p`/`P`
  replaces it with register text, `>`/`<` indent/outdent, `~`/`u`/`U` change
  case, `gv` reselects the last selection, and `Esc` exits.
- **Ex commands**: `:w` saves the current file; `:w path` writes a copy to an
  absolute path or a path relative to the project root; `:q` closes the card
  and exits editor mode (both in normal card editing and focused full-screen
  mode), prompting on unsaved changes; `:q!` force-discards, closes, and exits
  editor mode without a prompt; `:wq`/`:x` write and exit; `:e path`/`:edit path`
  (relative paths resolve from the project root, like `:w path`; absolute paths
  are unaffected); literal substitutions
  `:s/old/new/[g]` with ranges `%`, `.`, `$`, line numbers, and `a,b` or `.,$`
  (for example `:%s/foo/bar/g`). Substitutions are single undo groups and
  leave the cursor on a UTF-8 character boundary. The command line supports
  Left/Right/Home/End/Delete/Backspace editing, Up/Down history, and Tab
  completion for Ex commands and path arguments (relative paths complete
  from the project root, matching `:w path`; absolute paths are unaffected).
- **Insert Esc and failures**: empty buffers, failed motions, unmatched
  patterns, missing registers, and invalid commands are no-ops that keep the
  cursor within the buffer and on UTF-8 boundaries.

`test/input/vim.input` and `test/input/vim_fixture` provide a deterministic
input-script smoke scenario for Normal/Insert editing, undo/redo, `:s`, and
`:w`. `test/input/vim_bar.input` exercises the Vim bar with `:` typing, pending
operators, focus mode, `/`/`?` search prompts, transient messages, and hiding
while the console is focused.

Vim fold commands: `za` toggles the fold at the cursor, `zc` closes it, `zo`
opens it, `zM` folds all regions, and `zR` unfolds all.

Out of scope: Vimscript, plugins, custom mappings, windows/splits/tabs, marks,
visual block mode, `H`/`M`/`L`, full Vim regular expressions and substitute
flags, and the complete Ex command set.

## File handling

- New files and folders: top bar or context menu.
- Rename/duplicate/delete/copy path: context menu, card shortcuts, or command
  palette.
- Drag a card over a folder cluster (including an empty folder) to move the
  file on disk; the target folder is highlighted and dropping outside folders
  moves it to the project root. The card context menu also offers **Move to
  Root** and **Move to Parent Folder**.
- Duplicate a card to create a copy beside it.

## Next

- [Search, symbols, and connections](search.md)
- [Settings and keybindings](settings.md)

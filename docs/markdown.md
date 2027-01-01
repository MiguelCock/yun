# Markdown preview

Markdown files (`.md`, `.markdown`) get tree-sitter highlighting like any other
language (block grammar + the injected `markdown_inline` grammar), and a card can
additionally show a **rendered preview**.

## Toggling

Three ways to toggle the preview for a Markdown card:

- **Keybind**: `Ctrl+Shift+V` (rebindable via the `toggle_preview` command).
- **Command palette**: "Toggle Preview".
- **Card title**: the preview icon on the right of the title bar (drawn in the
  focus color and on a hover background while the preview is on).

The preview is off by default. It is only available for Markdown cards.

## Interaction

- The wheel scrolls the preview independently of the source scroll position.
- Rendered preview text is selectable and copyable: drag to select, double-click
  a word, triple-click a line, Shift-click or Shift+arrows/Home/End to extend,
  `Ctrl+A` to select all, and `Ctrl+C` to copy sanitized plain rendered text with
  reconstructed spaces/indentation. The selection highlight is clipped to the
  preview and cleared by `Esc` or when the layout/content changes.
- **A plain click returns to the source editor** and places the caret at the
  start of the block you clicked. Conversion waits for the double-click interval
  so double/triple-click selection and dragging can start in the preview; a drag
  selection keeps the preview open.
- The preview is read-only while focused. Copy, Select All, Find/Replace
  (find navigation; replacements are ignored), and Save remain available, while
  Cut, Paste, Undo, Redo, cursor edits, fold/LSP mutation commands, and other
  source-mutating editor commands are blocked. Right-clicking the preview keeps
  the source cursor/selection untouched and disables source-editing context
  actions. Copy uses the shared clipboard path/fallback.
- Card resize and the editor font size both reflow the preview.

## What is rendered

- ATX headings (`#`..`######`), scaled up and bold.
- Paragraphs (word-wrapped), unordered and ordered lists (indented, with
  bullets/numbers), single-level blockquotes (bar + indent), thematic breaks.
- GitHub-flavored tables with a header row, alignment (`:---`, `:--:`, `---:`),
  column separators, a header background/underline, and wrapped cells. Cell text
  supports the inline styles below, and escaped pipes (`\|`) stay in one cell.
- Fenced code blocks (no wrapping) on a code background; the fence body is
  syntax-highlighted by reusing the block highlighter's injected spans when the
  fence language is supported, otherwise drawn in the code color.
- Inline `**strong**`/`__strong__` (bold), `*em*`/`_em_` (accent color),
  `` `code` `` (code color), and `[text](url)` (link color + underline).

## Out of scope (v1)

Setext headings (`Title\n=====`), nested blockquotes (`> >`), images, math,
HTML passthrough, and true italic/bold font faces (the bundled font is
JetBrains Mono Regular, so bold is drawn twice with a 1px offset).

## Persistence

The per-card preview flag is stored in `.yun/workspace.json`. The current
workspace format is version 6; earlier workspaces migrate and re-layout
automatically. Use **Project Data** from the command palette to inspect or reset
`.yun` without leaving Yun.

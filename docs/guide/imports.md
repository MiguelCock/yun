# Import arrows

![Hovering an import arrow](../screenshots/imports.gif)

Yun parses each file's imports with tree-sitter and connects the actual importing
and imported cards.

## What the arrows mean

- An arrow starts at the importing file and ends at the resolved project file.
- Arrow paths are orthogonal: horizontal and vertical segments with 90-degree
  turns connected by rounded joins.
- Hovering an arrow shows the import specifier, source file/line, and target.
- Clicking an arrow jumps to its source or target.
- Imports that resolve outside the project — standard library, third-party
  packages — are **not** arrows. They are listed in Connections.

## Related arrows

The top-bar arrows button (or `Ctrl+Shift+A`) cycles connection display
through four states:

- **Off** — no arrows.
- **Related** — arrows touching the selected, focused, or hovered card only
  (default).
- **All** — every resolved file-to-file arrow, drawn beneath cards except the
  selected/focused card's related arrows, which render above neighboring cards.
- **All on top** — every resolved file-to-file arrow, drawn above cards and
  folders.

Related arrows for the selected, focused, or hovered card render above
neighboring cards and folder fronts in **Related** and **All** modes, so a
selected document's connections stay visible even when another card overlaps
their route. Cards connected to the active card also receive a contrasting
outline so endpoints are visible at a glance; the outline uses the referenced
card's own color tag when set, otherwise an accent color distinct from the
selected card's ring. The button uses a
muted, accent, or warning tint (All and All on top share the warning tint). The
same
states map onto the `arrows.enabled`, `arrows.related_only`, and
`arrows.draw_on_top` settings, so they persist across restarts. Closed cards
use their effective closed bounds for arrow endpoints.

## Zoom and density

`arrows.min_zoom` defaults to `0.05` (5% zoom), so arrows remain available at
far zoom. Labels appear at 50% zoom or closer. The arrow line style, thickness,
arrowhead size, hover tolerance, scan workers, and debounce are configurable in
the `arrows` settings section.

## Resolution

Resolution is language-aware and uses the nearest module root. For example:

- C3: module name or a path under `src/`.
- C/C++: relative include or search roots.
- GLSL, HLSL, and Metal: relative `#include` paths and source roots.
- Slang: `#include`, quoted imports, and dotted module imports
  (`util.math` → `util/math.slang`).
- WGSL: no `#include` support or import query, so no imports are extracted.
- TypeScript/JavaScript/TSX: relative paths (including `../`), directory index
  files, `baseUrl`/`paths` aliases, `require()`, dynamic `import()`, template
  specifiers, side-effect/`export ... from` imports, and `import = require`.
- Go: module prefix boundary from `go.mod`, raw/interpreted imports, and all
  project `.go` package files in the target directory.
- Rust: file `mod` declarations (inline modules excluded), crate/self/super
  relative paths, grouped `use` trees, and aliases.
- Python: dotted modules, relative imports (including `from . import name`),
  and package `__init__` fallback.
- HTML: `src`/`href` attributes (quoted, unquoted, case-insensitive, relative
  and root-relative); CSS/Sass/SCSS/Less `@import`, `url(...)`, `@use`, and
  `@forward`; Bash `source`/`.`; Lua `require`/`dofile`/`loadfile` with dotted
  names and long-bracket strings; Ruby/`require_relative`/`load`; R `source`;
  Julia `include`/`using`/`import` paths; Elixir multi-alias, import, require,
  and use forms; Dart `import`/`export`/conditional/deferred/`part` directives
  and raw strings; Java/Kotlin/Scala/C# single, wildcard, selector, alias,
  `global::`, and namespace forms; PHP `use`/group/`require`/`include` and
  `_once` forms; Haskell `hs-source-dirs` lists; Erlang includes with
  `include_lib` kept external. Relative paths are normalized (`.`/`..`) before
  lookup, and non-import calls/attributes are filtered out of extraction.
- Odin/V package directories, Nim multi-imports/includes, SCSS partials and
  index files, and stale/external manifest entries follow the same normalized
  candidate rules.

The automated per-language extraction/resolution matrix lives in
`test/imports_languages_test.c3` and `test/imports_fixtures_test.c3` (with its
`_resolution` and `_pipeline` slices), with a
full scan/resolve/edge pipeline test covering C3, Odin, Go, Rust, and JS-style
projects.

See the [technical import reference](../imports.md) for the per-language
resolution table, manifest readers, and extension point.

## Next

- [Search, symbols, and connections](search.md)

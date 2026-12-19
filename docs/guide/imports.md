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
- **All** — every resolved file-to-file arrow, drawn beneath cards.
- **All on top** — every resolved file-to-file arrow, drawn above cards and
  folders.

The button uses a muted, accent, or warning tint (All and All on top share the
warning tint). The same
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
- TypeScript/JavaScript: relative paths, index files, `baseUrl`/`paths`.
- Go: module prefix from `go.mod`.
- Rust: `mod` files and crate paths.
- Python, Ruby, PHP, Java, Kotlin, Scala, C#, Lua, and others: conventional
  source roots and manifest mappings.

See the [technical import reference](../imports.md) for the per-language
resolution table, manifest readers, and extension point.

## Next

- [Search, symbols, and connections](search.md)

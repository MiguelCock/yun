# Import arrows

Yun scans each card's file for its imports and draws an orthogonal arrow from
the importing card to the card that defines the import. Arrows only connect
project cards; imports that resolve outside the project (standard library,
third-party packages) are listed in the Connections panel instead of being
drawn to empty space.

By default, only arrows related to the selected, focused, or hovered card are
shown. Disable `arrows.related_only` to show every visible file-to-file arrow;
enable `arrows.draw_on_top` (the cycle's all-on-top mode) to draw all arrows
above cards. Arrow endpoints use closed-card effective bounds.

## How it works

1. On project scan, each file is parsed with its language grammar and the
   language's `import_query` (see `src/language.c3`). Each `@path` capture is an
   import specifier; an optional `@fn`/`@kind` capture records which import form
   it is (`require`, `require_relative`, `include`, `@import`, `src`, `href`, …).
2. An **`ImportContext`** is built once per project (`src/imports/context.c3`)
   using path/candidate helpers in `src/imports/paths.c3`. It reads the project
   manifests (see below) and captures the source roots and mappings used for
   resolution. Extraction and query caches live in `src/imports/extract.c3`;
   language-aware resolution lives in `src/imports/resolve.c3`; index state,
   resolution orchestration, queries, and edge building live in
   `src/imports/index.c3`; scanning, pumping, rescanning, and debounced edits
   live in `src/imports/scan.c3`; settings and shared import types live in
   `src/imports/imports.c3`. Cache persistence lives in `src/imports/cache.c3`;
   arrow routing, hit-testing, and drawing live in `src/imports/draw.c3`.
3. For each specifier, the resolver converts it to candidate paths, tries each
   source root (and the importing file's directory for relative imports), and
   resolves to the first candidate that is an existing project file.
4. If nothing matches, the import is **external**. External imports are kept in
   the import index for the Connections panel, but they do not produce canvas
   arrows.

Nothing outside the project is indexed, so standard-library and third-party
specifiers never resolve and stay external.

## Per-language resolution

| language | specifiers | roots / rules |
| --- | --- | --- |
| C3 | `module::path` | module name match, else path under `src/`, `.c3`/`.c3i` |
| C / C++ | `#include "x.h"` | file dir, then nearest-first source roots (`src/`, `lib/`, `include/`, …) (`<...>` is external) |
| GLSL / HLSL / Metal | `#include "x"` | file dir, then nearest-first source roots (`src/`, `lib/`, `include/`, …) (`<...>` is external) |
| Slang | `#include "x"`, `import a.b`, `import "x.slang"` | quoted `#include`/`import` paths use file dir then source roots; dotted `import` (including `__exported import`) maps `a.b` → `a/b.slang` under file dir/roots (`<...>` is external) |
| WGSL | — | no `#include` support or import query; no imports are extracted |
| Go | `import "pkg"` | strip the `go.mod` module prefix, then any `.go` in that dir |
| Rust | `mod x;`, `use a::b::C` | `mod` → `x.rs`/`x/mod.rs`; `use crate::a::b::C` → `src/a/b.rs`/`a/b/mod.rs` |
| Zig | `@import("x.zig")` | file dir / roots; `std` external |
| Odin | `import "x"` | directory package; `core:`/`vendor:` external |
| V | `import a.b` | dotted module → directory under the project |
| Nim | `import a/b` | file dir / roots; `std/…` external |
| Java | `import a.b.C;` | package → `src/main/java/a/b/C.java` (also `src/test/java`, `src/`) |
| Kotlin | `import a.b.C` | package → `src/main/kotlin/...`, `src/` |
| Scala | `import a.b.C` | package → `src/main/scala/...`, `src/` |
| C# | `using A.B;` | namespace → `A/B.cs` under the project / `src/` |
| TypeScript / TSX | `import ... from "x"` | relative + index, `tsconfig`/`jsconfig` `baseUrl` and `paths` aliases, `require()` |
| JavaScript | `import`/`require` | relative + index files |
| CSS | `@import "x.css"` | file dir / roots |
| HTML | `<script src>`, `<link href>` | file dir (only `src`/`href` attributes) |
| Lua | `require("a.b")` | file dir / roots → `a/b.lua`, `a/b/init.lua` |
| PHP | `use A\B;`, `require`/`include` | `composer.json` PSR-4 prefixes, else path under `src/` |
| Ruby | `require`, `require_relative` | relative for `require_relative`; `lib/`, project root for `require` |
| R | `source("x.R")` | file dir |
| Julia | `include("x.jl")`, `using A` | relative for `include`; package/file for `using` |
| Haskell | `import A.B` | module → `src/A/B.hs` (`hs-source-dirs` from the `.cabal`, plus `app/`, `test/`) |
| Gleam | `import a/b` | `src/a/b.gleam`; `gleam/*` external |
| SOL | `import a::b` | module-name match, else `src/a/b.sol`; `std::…` external |
| Erlang | `-include("x.hrl")` | file dir, `include/` (`-include_lib` external) |
| Elixir | `alias`/`import`/`require A.B` | module → snake_case path under `lib/` |
| Dart | `import 'x.dart'`, `package:n/…` | relative; `package:` → `lib/…` using `pubspec.yaml` `name` |

### Manifest readers

`ImportContext` reads, best-effort, from each file's **module root** (see below):

- `go.mod` (`module …`) — Go module prefix.
- `Cargo.toml` (`name = …`) — Rust crate name.
- `tsconfig.json` / `jsconfig.json` (`baseUrl`, `paths`) — TypeScript aliases.
- `composer.json` (`autoload.psr-4`) — PHP namespaces.
- `pubspec.yaml` (`name`) — Dart package name.
- `mix.exs` (`app: :name`) — Elixir app (informational).
- `*.cabal` (`hs-source-dirs`) — Haskell source roots.
- `sol.toml` — SOL package marker.

When a manifest is missing or unreadable, resolution falls back to the
conventional roots above and relative paths.

## Nested projects and monorepos

Each file resolves against its **nearest module root**: `find_module_root` walks
up from the importing file's directory toward the opened project root, and the
first ancestor containing the language's manifest/marker wins (`go.mod`,
`Cargo.toml`, `tsconfig.json`/`jsconfig.json` — `package.json` only as a JS/TS
fallback — `composer.json`, `pubspec.yaml`, `mix.exs`, `*.cabal`/`stack.yaml`,
`*.csproj`/`*.sln`, `pom.xml`/`build.gradle*`/`src/main/java`,
`build.gradle*`/`src/main/kotlin`, `build.sbt`/`src/main/scala`, `Gemfile`,
`v.mod`, `gleam.toml`, `sol.toml`, `*.nimble`). With no marker, the opened project root is
used, and single-project repos behave exactly as before.

Source roots are then searched **nearest-first** from the file's directory up to
that module root (`dir`, `src`, `lib`, `src/main/{java,kotlin,scala}`, `test`,
`app`, `include`), so a monorepo, a folder of projects, or the
`fixtures/imports/` tree resolves correctly when opened as one project. The
search never walks above the opened project root. Manifests are read once per
module root and cached.

## Extending a language

1. Add an `import_query` to its `LanguageSpec` in `src/language.c3` capturing the
   specifier as `@path` (and `@fn`/`@kind` when the import form matters).
2. Add a resolution case in `resolve_import_with_index`
   (`src/imports/resolve.c3`) using the shared helpers (`try_base`, `try_root`,
   `try_roots`, `try_module_drop`, `any_file_under`, `replace_seps`,
   `snake_path`).
3. Add a `symbols_query` if the language should feed the symbol palette.
4. Add a fixture case to `fixtures/imports/` and a `FixtureCase` entry in
   `test/imports_test.c3`.

## Code fence / mini project

`fixtures/imports/` is a small tree with one example per language (and the real
manifests). It is used by `test/imports_test.c3` and `test/symbols_test.c3`, and
can be opened in Yun **as a single project** to see arrows resolve across every
language (thanks to the ancestor-aware resolution above); opening an individual
`fixtures/imports/<lang>/` also works. It is listed in `.gitignore` (so it does
not clutter the Yun repo's own canvas) but committed with `git add -f`.

## Configuration

The `arrows` section of the settings/config controls rendering and scanning:
`enabled`, `related_only`, `draw_on_top`, `min_zoom`, `labels`, `line_thickness`,
`hover_thickness`, `arrowhead_size`, `hit_tolerance`, `rescan_debounce`, and
`scan_workers`.

Arrows remain visible down to `min_zoom` (default `0.05`, or 5% zoom) and labels
appear at 50% zoom or closer.

Arrows are routed as Manhattan paths: they leave a card edge horizontally or
vertically, turn at 90-degree corners with rounded joins, and enter the target
card edge. Adjacent or overlapping cards do not draw an arrow through their
content.

Arrow **line style** is configurable via `internal_style` (`solid`, `dashed`,
`dotted`, `long-dash`, `dash-dot`; default `solid`). `dash_length` and
`dash_gap` are in screen pixels, so the pattern stays constant at any zoom.
Card, selected, and cluster outlines also keep a constant on-screen thickness
(they are divided by the camera zoom), and the card under the cursor gets a
subtle hover outline.

Folder-level arrows were removed. Imports always connect the actual importing
and imported cards, even when their folders are expanded or collapsed.

Resolution runs on a thread pool; edits are debounced and only the edited file
is re-resolved unless a module name changed.

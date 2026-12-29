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
   language's `import_query` (see `src/language/languages_programming.c3`, `languages_markup.c3`, or `languages_shaders.c3`). Each `@path` capture is an
   import specifier; optional `@fn`/`@kind` captures record the import form
   (`require`, `require_relative`, `include`, `@import`, `src`, `href`, wildcard
   `*`, …) and `@prefix` captures merge grouped PHP/Elixir/Python forms. A
   language-aware filter drops non-import call/attribute matches (for example
   `foo("x")` in JS/PHP-like call queries, `@embedFile` in Zig, aliases in C#,
   non-`src`/`href` attributes in HTML, and `defmodule` in Elixir) while
   Python/Elixir/PHP prefix matches and Rust use trees/Scala selectors expand
   into individual specifiers.
2. An **`ImportContext`** is built once per project (`src/imports/context.c3`)
   using path/candidate helpers in `src/imports/paths.c3`. It reads the project
   manifests (see below) and captures the source roots and mappings used for
   resolution. Extraction and query caches live in `src/imports/extract_cache.c3`, core extraction in `src/imports/extract.c3`, with text helpers in `src/imports/extract_text.c3` and Rust/Scala import-list expansion in `src/imports/extract_expand.c3`;
   language-aware resolution lives in `src/imports/resolve.c3` with language cases in `src/imports/resolve_languages.c3` and target/path helpers in `src/imports/resolve_targets.c3`; index state,
   lifecycle, file table, and queries live in `src/imports/index.c3`; module
   indexing and resolution orchestration live in `src/imports/index_resolve.c3`;
   edge building and hit grouping live in `src/imports/index_edges.c3`;
   scanning, pumping, rescanning, and debounced edits
   live in `src/imports/scan.c3`; settings and shared import types live in
   `src/imports/imports.c3`. Cache persistence lives in `src/imports/cache.c3`;
   arrow routing and route caching live in `src/imports/route.c3`; arrow
   hit-testing and drawing live in `src/imports/draw.c3`.
3. Shared `push_if`/`try_root`/`try_base` helpers lexically normalize candidate
   paths (folded `.`/`..` and repeated separators) before map lookup, and
   package-directory languages enumerate the target directory's files via
   `push_files_in_dir`. For each specifier the resolver converts it to candidate
   paths, tries each source root (and the importing file's directory for
   relative imports), and resolves all matching project files.
4. If nothing matches, the import is **external**. External imports are kept in
   the import index for the Connections panel, but they do not produce canvas
   arrows.

Nothing outside the project is indexed, so standard-library and third-party
specifiers never resolve and stay external. Related arrows for the selected,
focused, or hovered card draw in a second pass above neighboring cards/folder
fronts, and cards connected to that active card get a contrasting outline that
uses the referenced card's color tag when set (otherwise a distinct accent from
the selected ring); all-on-top mode keeps the original all-above layer.

## Connections details

Connections groups used imports into module-centric sections: outgoing
modules used (titled by target module/file) and incoming modules that import the
active module (titled by source module/file). Module identity is
language-aware: C3/SOL module names, Python/Lua/Nim dotted modules, Go/Odin
package directories, Rust crate/module paths, Java/Kotlin/Scala/C# packages or
namespaces, JS/TS package or file modules, PHP/Ruby/Elixir/Julia/Haskell/etc.
module paths, and file paths for C/C++/HTML/CSS/assets. Selecting a module row
shows its aggregated sources and what the import actually brings in:

- Named imports list imported symbols with aliases and each use in the source.
- Module, package, namespace, and wildcard imports list only the target file's
  declarations that are actually referenced, with qualified use counts
  (`card::ColorTag`, `np.array`, `fmt.Println`, `ns.foo`, `module::symbol`).
  Unused imports and unused exports are omitted from the panel.
- Multi-line import statements are parsed as a whole, and comments/import lines
  are excluded from usage counts.
- File, asset, and side-effect dependencies (includes, stylesheet links,
  assets, scripts) are kept and show dependency metadata instead of misleading
  zero symbol/usage counts.
- Usage snippets are colored with tree-sitter syntax highlighting and the
  matched reference token is emphasized in a larger accent color and size. The
  right detail pane is framed with a shadow and border, and the selected
  reference row is framed while navigating it. Module-level fallback entries do
  not repeat the module name as a separate symbol header; their references are
  listed directly under the module title.
- Module-qualified references are counted only when the qualifier is used as a
  module/namespace (followed by `::`, `.`, `->`, or a path separator), so local
  variables or parameters with the same name are not mistaken for imports.
- Clicking a symbol jumps to its declaration in the target file; clicking a
  usage jumps to that source line. The keyboard walks the module list, `Enter`/
  `Right` enters the reference list, `Enter` jumps to the selected reference,
  and `Escape` steps back to the module list before closing the panel. Editor
  input is suppressed while Connections is focused. The mouse wheel scrolls the
  module list or detail pane without snapping back to the selected row. Open
  panels refresh after source/import edits without needing to close and reopen.

## Per-language resolution

| language | specifiers | roots / rules |
| --- | --- | --- |
| C3 | `module::path` | module name match, else path under `src/`, `.c3`/`.c3i` |
| C / C++ | `#include "x.h"` | normalized relative paths from file dir, then nearest-first source roots (`src/`, `lib/`, `include/`, …); `<...>` stays external |
| GLSL / HLSL / Metal | `#include "x"` | normalized file dir then source roots; `<...>` external |
| Slang | `#include "x"`, `import a.b`, `import "x.slang"` | includes/quoted imports use normalized file dir/roots; dotted imports map `a.b` → `a/b.slang` |
| WGSL | — | no import grammar/query; no imports extracted |
| Go | `import "pkg"`, raw ``import `pkg` `` | boundary-checked `go.mod` module prefix; targets all non-nested `.go` files in the package directory (including root package) |
| Rust | `mod x;`, `use ...` | external `mod` files only (inline modules excluded); `crate::`, `self::`, `super::`, nested module `x.rs`/`x/mod.rs`, grouped use trees and aliases normalized |
| Zig | `@import("x.zig")` | `@import` only (other builtins filtered); normalized file dir/roots; collection/package names remain external |
| Odin | `import "x"` | normalized relative/collection paths; package directories enumerate all `.odin` files; `core:`/`vendor:` external |
| V | `import a.b`, `import single` | dotted/single modules under project roots; multi-file module directories enumerated |
| Nim | `import a, b`, `include x` | each imported item split; relative `./`/`../` and includes normalized; `std/...` external |
| Python | `import a.b`, `from .pkg import x`, `from . import helper` | dotted modules converted to `/`, relative dots resolved from file dir, package `__init__.py` fallback |
| JavaScript | `import`/`export ... from`, `require()`, dynamic `import()` | static/dynamic/export/template literal forms; directory index files; normalized `./`/`../`; non-import calls filtered |
| TypeScript / TSX | JS forms plus `import x = require()` | same as JS plus `src/lib`/`baseUrl`/`paths` aliases, `.mts`/`.cts`, `.d.ts` extensions, compact JSON `tsconfig`/`jsconfig` |
| CSS | `@import "x.css"`, `@import url(...)` | quoted strings, `url("...")`, and unquoted `url(...)`; file dir then roots; remote URLs external |
| SCSS / Sass | `@import`, `@use`, `@forward` | quoted/plain/call forms; partial `_name`, directory `index`, relative normalization; `sass:` built-ins external |
| Less | `@import`, options, `url(...)` | file dir/roots with `.less`/`.css`; remote URLs external |
| HTML | `<script src>`, `<link href>`, quoted/unquoted attributes | case-insensitive `src`/`href` only; normalized file dir, roots, and project-root absolute `/...`; fragments/protocols external |
| Vue / HEEx | `src`/`href` attributes | same attribute extraction/resolution as HTML; inline SFC/HEEx script bodies remain injected-text highlighting, not import extraction |
| Lua | `require`, `dofile`, `loadfile` | dotted requires map to `/`, long-bracket strings unquoted, normalized paths, `init.lua`/`.lua` resolution; non-import calls filtered |
| PHP | `use`, group `use`, `require`/`include` and `_once` | namespace/PSR-4 prefixes, simple/group clauses, single/double-quoted and parenthesized files; functions that filter non-import strings include interpolation guard; `composer.json` PSR-4 |
| Ruby | `require`, `require_relative`, `load` | normalized relative/file dir for `require_relative`, roots for require/load with optional `.rb`; non-import calls filtered |
| R | `source`, `sys.source` | normalized file dir with `.R`/`.r`/extensionless; non-import calls filtered |
| Julia | `include`, `using`, `import`, `using A: b` | normalized includes, dotted modules, selected imports, and leading-dot relative imports under file dir/`src/`; non-import calls filtered |
| Bash | `source path`, `. path` | normalized file dir/roots with shell extensions; other commands filtered |
| Haskell | `import A.B` | module → `src/A/B.hs`; comma/space-separated `hs-source-dirs` from `.cabal` plus conventional roots |
| Gleam | `import a/b` | `src/a/b.gleam`; `gleam/*` external |
| SOL | `import a::b` | module-name match, else `src/a/b.sol`; `std::…` external |
| Erlang | `-include("x.hrl")`, `-include_lib(...)` | normalized include paths; `include_lib` kept external; module query reads `module_attribute` name |
| Elixir | `alias`/`import`/`require`/`use A.B` | multi-alias `Demo.{A, B}` expands each module; module → snake_case under `lib/`; `defmodule`/local calls filtered |
| Dart | `import`/`export`, conditional, deferred, `part`/`part of`, raw strings | relative/package URIs normalized, `package:<name>` compared with comment-trimmed `pubspec.yaml` name, raw string prefix stripped, all alternate/export/part URIs captured |
| Java | `import Single;`, `import a.b.*`, `import ...` | single/scoped identifiers, wildcard package directory expansion (static wildcard resolves owner class) |
| Kotlin | `import a.b.C`, `*`, backticks | wildcard package directory expansion; backtick identifiers stripped before path lookup; aliases excluded |
| Scala | `import a.b.C`, selectors `{A, B as C}`, `.*`, comma lists | selector/alias expansion, normalized paths, package wildcard directory expansion |
| C# | `using A.B;`, aliases, `global::`, `static` | alias declarations excluded, `global::` stripped, `System` boundary filter, namespace directory fallback |

### Manifest readers

`ImportContext` reads, best-effort, from each file's **module root** (see below):

- `go.mod` (`module …`) — Go module prefix.
- `Cargo.toml` (`name = …`) — Rust crate name.
- `tsconfig.json` / `jsconfig.json` (`baseUrl`, `paths`) — TypeScript aliases; compact one-line JSON and nested `paths` values are read, with directory index fallback.
- `composer.json` (`autoload.psr-4`) — PHP namespaces.
- `pubspec.yaml` (`name`) — Dart package name (trailing `#` comments stripped).
- `mix.exs` (`app: :name`) — Elixir app (informational).
- `*.cabal` (`hs-source-dirs`) — comma/space-separated Haskell source roots with leading `./` and trailing `/` normalized.
- `sol.toml` — SOL package marker.
- Generic manifest values strip trailing `#`/`//` comments.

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

1. Add an `import_query` to its `LanguageSpec` in the matching `src/language/languages_*.c3` slice capturing the
   specifier as `@path` (and `@fn`/`@kind`/`@prefix` when the form matters).
2. Add a resolution case in `resolve_import_with_index`
   (`src/imports/resolve.c3`) or a language helper in
   `src/imports/resolve_languages.c3` using the shared helpers (`try_base`, `try_root`,
   `try_roots`, `try_module_drop`, `push_files_in_dir`, `replace_seps`,
   `snake_path`). All candidate lookups normalize relative paths; use
   `push_files_in_dir` for package directories and keep external collections in
   mind.
3. Add language-specific extraction normalization/filtering in
   `src/imports/extract.c3` (with helpers in `src/imports/extract_text.c3` and
   `src/imports/extract_expand.c3`) when a query can match non-import calls,
   multiple paths, prefixes, or special quoting; keep `make_query` failures
   visible in tests.
4. Add a `symbols_query` if the language should feed the symbol palette.
5. Add extraction and resolution coverage in
   `test/imports_languages_test.c3` / `test/imports_fixtures_test.c3` (and its
   `test/imports_fixtures_test_resolution.c3` / `test/imports_fixtures_test_pipeline.c3`
   slices; exact specifier lists, unresolved gaps, relative paths, package
   directories), plus a `fixtures/imports/` entry when useful. `test/imports_test.c3` and its
   `test/imports_test_*.c3` slices retain the focused resolver, routing, cache,
   and edge tests.

## Code fence / mini project

`fixtures/imports/` is a small tree with one example per language (and the real
manifests). It is used by `test/imports_test.c3` and its slices and
`test/symbols_test.c3`, and
can be opened in Yun **as a single project** to see arrows resolve across every
language (thanks to the ancestor-aware resolution above); opening an individual
`fixtures/imports/<lang>/` also works. It is listed in `.gitignore` (so it does
not clutter the Yun repo's own canvas) but committed with `git add -f`.

## Configuration

The `arrows` section of the settings/config controls rendering and scanning:
`enabled`, `related_only`, `draw_on_top`, `min_zoom`, `labels`, `line_thickness`,
`hover_thickness`, `arrowhead_size`, `hit_tolerance`, `rescan_debounce`, and
`scan_workers`.

Related arrows for the selected/focused/hovered card render above neighboring
cards and folder fronts unless **All on top** is active; all other arrows draw
below cards. Connected cards are outlined in the import accent while arrows are
shown, and arrows remain visible down to `min_zoom` (default `0.05`, or 5% zoom)
with labels at 50% zoom or closer.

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

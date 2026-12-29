# tree-sitter grammars

Yun highlights code with [tree-sitter](https://github.com/tree-sitter/tree-sitter).
The runtime is vendored once and linked into the executable; each language is a
separate grammar library that is **loaded lazily at runtime** from a shared
library (`.so`/`.dylib`/`.dll`).

## Layout

Each grammar is a vendored C3L directory, `lib/tree_sitter_<name>.c3l/`:

```
lib/tree_sitter_<name>.c3l/
├── tree-sitter-<name>.c3i   # extern fn TSLanguage* tree_sitter_<name>(); (static builds)
├── manifest.json            # provides, linklib-dir, linked-libraries per target (static builds)
├── grammar.conf             # src/queries/lib options for the build scripts
├── queries/highlights.scm   # bundled highlight query
├── queries/injections.scm   # optional embedded-language query
├── README.md
├── LICENSE
├── linked-libs/<target>/    # built artifacts (not committed)
└── upstream/                # pinned grammar source (git submodule)
```

The runtime lives in `lib/tree_sitter.c3l/` and is linked statically
(`dependencies: ["tree_sitter"]`). Grammar libraries are **not** committed; build
them with the script below.

The `yun::language` registry (`src/language/languages_programming.c3`,
`src/language/languages_markup.c3`, and `src/language/languages_shaders.c3`, composed as
`LANGUAGES` in `src/language/languages.c3`) lists each language (extensions,
library name, symbol, query paths). See #151. Injection-only grammars
(`comment`, `regex`, `phpdoc`, `jsdoc`) have no file extensions, but
`language_for_name` still resolves them for fenced code and dynamic injections.

## Adding a grammar

Use the scaffold (run from the repo root):

```sh
scripts/add-tree-sitter-grammar.sh rust \
    --url https://github.com/tree-sitter/tree-sitter-rust \
    --module tree_sitter_rust --function tree_sitter_rust \
    --extensions .rs --rev v0.24.0
```

Options:

| flag | meaning |
| --- | --- |
| `--url` | upstream git URL (added as a submodule at `upstream/`) |
| `--module` / `--function` | C3 module name and the exported `TSLanguage*` symbol |
| `--extensions` | comma-separated file extensions for the registry entry |
| `--rev` | tag/commit to pin the submodule to |
| `--src` | source subdirectory inside upstream (default `src`) |
| `--queries` | queries subdirectory inside upstream (default `queries`) |
| `--license` | license file to copy (default: upstream `LICENSE`) |
| `--no-extensions` | injection-only grammar (no file extension; implies `--no-lsp`) |

It creates the C3L directory, registers the submodule (`.gitmodules`), copies the
highlight (and, when present, injections) query and license, generates the
README/manifest/`grammar.conf`, and adds the enum member + `LanguageSpec` stub
(`lib`/`symbol`/`injections_path`) in the matching `languages_programming.c3`, `languages_markup.c3`, or `languages_shaders.c3` slice. Then:

1. `scripts/build-tree-sitter.sh linux-x64 rust` — build the shared library.
2. Review the `LanguageSpec` entry (fill `import_query` / `module_query` /
   `symbols_query` if the language has them).
3. `c3c build && c3c test`.

## Building

```sh
scripts/build-tree-sitter.sh [--static] [target] [grammar...]
```

- The runtime is always built as a static library (`.a`, linked into the
  executable). Grammars build as shared libraries by default; `--static` builds
  grammar `.a` libraries for static linking instead.
- `target` defaults to `linux-x64`; `grammar...` filters by stem (`rust`, `c3`).
  With no filter, every `lib/tree_sitter_*.c3l` is built in one pass.
- The script compiles `parser.c` and, when present, `scanner.c` / `scanner.cc`
  (`$CXX` is used for `.cc`) into `linked-libs/<target>/`.
- `grammar.conf` overrides `src`, `queries`, and `lib` when a grammar's sources
  live in a subdirectory (e.g. TypeScript's `typescript/src`) or its library
  name differs from the default.
- `macos-aarch64` / `windows-x64` need a matching toolchain; the Windows script
  (`scripts/build-tree-sitter-windows.ps1`) mirrors the same logic with MSVC
  (`-Static` for static libraries).

Because nothing is committed, run the script after cloning (and in CI) before
`c3c test`:

```sh
scripts/build-tree-sitter.sh linux-x64
c3c test
```

## Lazy loading

`yun::grammar` (`src/grammar.c3`) loads a grammar the first time a file of that
language is opened, caches the `TSLanguage*`, and returns null (plain text) if the
library or symbol is missing. The registry stores the library base name and the
exported symbol; `language::grammar_language` caches per language.

Search order for `libtree-sitter-<stem>.so`:

1. `$YUN_GRAMMAR_DIR` (if set)
2. `<exe dir>/grammars/`
3. `<exe dir>/`
4. `lib/tree_sitter_<stem>.c3l/linked-libs/<target>/` (development, relative to CWD)

Loaders: `dlopen`/`dlsym` on POSIX, `LoadLibraryA`/`GetProcAddress` on Windows.
The Linux path is verified; macOS and Windows are best-effort. Grammar `parser.c`
is self-contained (it exports `tree_sitter_<lang>()` and calls no runtime
symbols), so a shared grammar needs no exported runtime symbols.

Core release archives include the queries under
`lib/tree_sitter_<name>.c3l/queries/`. The shared grammar libraries ship
separately in the matching `yun-<version>-<target>-grammars` archive (see
`.github/workflows/release.yml`); extract its top-level `grammars/` directory
next to the executable, or set `YUN_GRAMMAR_DIR` to override the search
location.

## Language ABI

Each generated `parser.c` declares `LANGUAGE_VERSION`. The runtime declares
`TREE_SITTER_LANGUAGE_VERSION` and `TREE_SITTER_MIN_COMPATIBLE_LANGUAGE_VERSION`.
A grammar must satisfy `min <= grammar <= runtime`.

```sh
scripts/check-tree-sitter-abi.sh
```

**Bumping the runtime** (when a grammar needs a newer ABI):

1. Update the runtime submodule: `git -C lib/tree_sitter.c3l/upstream fetch` then
   check out the newer tag/commit and `git add lib/tree_sitter.c3l/upstream`.
2. Rebuild the runtime and every grammar: `scripts/build-tree-sitter.sh linux-x64`.
3. `scripts/check-tree-sitter-abi.sh` — all grammars must report `ok`.
4. `c3c build && c3c test`.

## Static vs lazy loading

**Decision: load grammars lazily from shared libraries** (implemented in #163).
Static linking remains available via `scripts/build-tree-sitter.sh --static` plus
re-adding the grammar entries to `project.json` dependencies.

Measured on the dev machine (`linux-x64`, 4 grammars):

| | static | lazy |
| --- | --- | --- |
| executable | 8.22 MB (text 6.43 MB) | 5.56 MB (text 3.79 MB) |
| grammar code | linked into the exe | ~2.7 MB of shared libraries |
| first grammar load | — | ~40 µs (`dlopen` + `dlsym`) |

Lazy loading keeps the executable ~2.7 MB smaller and avoids loading grammars for
languages a session never opens; startup is dominated by raylib/GL init either
way. The tradeoff is that the shared libraries must be built (CI does this) and
shipped alongside the binary.

## Licenses

Vendored grammars and the runtime keep their own licenses (`LICENSE` in each
C3L). Most are MIT; the Nim grammar is MPL-2.0, and the Erlang, Elixir, Gleam,
HCL, and INI grammars are Apache-2.0.

| grammar | upstream | pinned | license |
| --- | --- | --- | --- |
| tree_sitter (runtime) | tree-sitter/tree-sitter | `d97971e` | MIT |
| tree_sitter_bash | tree-sitter/tree-sitter-bash | `v0.25.1` | MIT |
| tree_sitter_c | tree-sitter/tree-sitter-c | `v0.24.2` | MIT |
| tree_sitter_c3 | c3lang/tree-sitter-c3 | `56d7388` | MIT |
| tree_sitter_c_sharp | tree-sitter/tree-sitter-c-sharp | `v0.23.5` | MIT |
| tree_sitter_comment | stsewd/tree-sitter-comment | `v0.3.0` | MIT |
| tree_sitter_cpp | tree-sitter/tree-sitter-cpp | `v0.23.4` | MIT |
| tree_sitter_csv | tree-sitter-grammars/tree-sitter-csv | `v1.2.0` | MIT |
| tree_sitter_css | tree-sitter/tree-sitter-css | `v0.25.0` | MIT |
| tree_sitter_dart | UserNobody14/tree-sitter-dart | `be07cf711` | MIT |
| tree_sitter_diff | tree-sitter-grammars/tree-sitter-diff | `v0.2.0` | MIT |
| tree_sitter_dockerfile | camdencheek/tree-sitter-dockerfile | `v0.2.0` | MIT |
| tree_sitter_elixir | elixir-lang/tree-sitter-elixir | `v0.3.5` | Apache-2.0 |
| tree_sitter_erlang | WhatsApp/tree-sitter-erlang | `0.20` | Apache-2.0 |
| tree_sitter_gleam | gleam-lang/tree-sitter-gleam | `v1.1.0` | Apache-2.0 |
| tree_sitter_glsl | tree-sitter-grammars/tree-sitter-glsl | `v0.2.0` | MIT |
| tree_sitter_go | tree-sitter/tree-sitter-go | `v0.25.0` | MIT |
| tree_sitter_graphql | bkegley/tree-sitter-graphql | `5e66e961` | MIT |
| tree_sitter_haskell | tree-sitter-grammars/tree-sitter-haskell | `98aedbd` | MIT |
| tree_sitter_hcl | tree-sitter-grammars/tree-sitter-hcl | `v1.2.0` | Apache-2.0 |
| tree_sitter_heex | phoenixframework/tree-sitter-heex | `v0.9.0` | MIT |
| tree_sitter_hlsl | tree-sitter-grammars/tree-sitter-hlsl | `v0.2.0` | MIT |
| tree_sitter_html | tree-sitter/tree-sitter-html | `v0.23.2` | MIT |
| tree_sitter_ini | justinmk/tree-sitter-ini | `v1.4.0` | Apache-2.0 |
| tree_sitter_java | tree-sitter/tree-sitter-java | `v0.23.5` | MIT |
| tree_sitter_javascript | tree-sitter/tree-sitter-javascript | `44c892e` | MIT |
| tree_sitter_jsdoc | tree-sitter/tree-sitter-jsdoc | `v0.25.0` | MIT |
| tree_sitter_json | tree-sitter/tree-sitter-json | `v0.24.8` | MIT |
| tree_sitter_julia | tree-sitter/tree-sitter-julia | `v0.25.0` | MIT |
| tree_sitter_kotlin | fwcd/tree-sitter-kotlin | `0.3.8` | MIT |
| tree_sitter_latex | latex-lsp/tree-sitter-latex | `v0.3.0` | MIT |
| tree_sitter_less | mdovale/tree-sitter-less | `02988c76` | MIT |
| tree_sitter_lua | tree-sitter-grammars/tree-sitter-lua | `v0.5.0` | MIT |
| tree_sitter_markdown | tree-sitter-grammars/tree-sitter-markdown | `v0.5.3` | MIT |
| tree_sitter_markdown_inline | tree-sitter-grammars/tree-sitter-markdown | `v0.5.3` | MIT |
| tree_sitter_metal | Jack-Adam-Mwanzo/tree-sitter-metal | `53f57c1` | MIT |
| tree_sitter_nim | alaviss/tree-sitter-nim | `0.6.2` | MPL-2.0 |
| tree_sitter_nix | nix-community/tree-sitter-nix | `v0.3.0` | MIT |
| tree_sitter_odin | tree-sitter-grammars/tree-sitter-odin | `v1.3.0` | MIT |
| tree_sitter_php | tree-sitter/tree-sitter-php | `v0.25.0` | MIT |
| tree_sitter_phpdoc | claytonrcarter/tree-sitter-phpdoc | `v0.1.8` | MIT |
| tree_sitter_python | tree-sitter/tree-sitter-python | `293fdc0` | MIT |
| tree_sitter_r | r-lib/tree-sitter-r | `v1.3.0` | MIT |
| tree_sitter_regex | tree-sitter/tree-sitter-regex | `v1.0.0` | MIT |
| tree_sitter_ruby | tree-sitter/tree-sitter-ruby | `v0.23.1` | MIT |
| tree_sitter_rust | tree-sitter/tree-sitter-rust | `v0.24.2` | MIT |
| tree_sitter_sass | bajrangCoder/tree-sitter-sass | `fb280c41` | MIT |
| tree_sitter_scala | tree-sitter/tree-sitter-scala | `v0.26.2` | MIT |
| tree_sitter_scss | tree-sitter-grammars/tree-sitter-scss | `v1.0.0` | MIT |
| tree_sitter_slang | tree-sitter-grammars/tree-sitter-slang | `v0.3.1` | MIT |
| tree_sitter_sol | MiguelCock/sol (vendored) | `37feb74` | MIT |
| tree_sitter_sql | DerekStride/tree-sitter-sql | `gh-pages@2d08852` | MIT |
| tree_sitter_toml | tree-sitter-grammars/tree-sitter-toml | `v0.7.0` | MIT |
| tree_sitter_tsx | tree-sitter/tree-sitter-typescript | `v0.23.2` | MIT |
| tree_sitter_typescript | tree-sitter/tree-sitter-typescript | `v0.23.2` | MIT |
| tree_sitter_v | nedpals/tree-sitter-v | `fee18d64a5` | MIT |
| tree_sitter_vue | tree-sitter-grammars/tree-sitter-vue | `ce8011a4` | MIT |
| tree_sitter_wgsl | szebniok/tree-sitter-wgsl | `40259f3` | MIT |
| tree_sitter_xml | tree-sitter-grammars/tree-sitter-xml | `v0.7.0` | MIT |
| tree_sitter_yaml | tree-sitter-grammars/tree-sitter-yaml | `v0.7.2` | MIT |
| tree_sitter_zig | tree-sitter-grammars/tree-sitter-zig | `v1.1.2` | MIT |

The scaffold copies the upstream license into the new C3L; add a row here.
Upstream `tree-sitter-hlsl` and `tree-sitter-slang` ship no query files, so
their vendored `queries/highlights.scm` files are minimal Yun-authored queries
(HLSL inherits `cpp`; Slang inherits `c` and adds C++-style and Slang rules).
WGSL uses its upstream highlight query. Metal uses its upstream highlight query
with appended Yun-authored patterns for MSL qualifiers, address spaces,
built-in types, and attributes, and ships the upstream raw-string injection
query.

### Inherited queries

A grammar's `queries/highlights.scm` may begin with `; inherits: <lang>[,<lang>]`
(e.g. C++ inherits C). `yun::highlight` resolves each name via the registry and
prepends the parent query before compiling, so inherited captures apply. HLSL
inherits `cpp` (which inherits `c`), Slang inherits `c`, and Metal inherits `c`.
The GLSL query inlines C's base highlight rules directly, so its vendored copy
omits the stray `; inherits: c` line that upstream placed after those rules.
The C++ vendored query carries this directive even though the upstream 0.23.4 tree
declares the inheritance in `tree-sitter.json` instead. Vue is a special case:
upstream inherits the repo-local `html_tags` query, which is not a registry
language, so the vendored Vue query concatenates `html_tags` and `vue` directly.

### Injections

A grammar may ship `queries/injections.scm` to highlight embedded languages
(PHP's HTML body, HTML `<script>`/`<style>`, C++ raw string literals, JavaScript
tagged templates, ...). When a language's `injections_path` is set,
`yun::highlight` runs the query and re-parses each `@injection.content` capture
with the injected grammar, merging the resulting spans into the parent buffer
(nested/inner spans win). `LanguageSpec.injections_path` is empty for grammars
without one.

Supported query features:

- **Static language**: `(#set! injection.language "html")`.
- **Dynamic language**: a capture named `@injection.language` (or a `#set!`
  value that is a capture). The capture text is resolved through
  `language::language_for_name` with aliases (`js`→javascript, `ts`→typescript,
  `sh`/`shell`/`zsh`→bash, `psql`→sql, `yml`→yaml, `jsonc`→json, `svg`→xml,
  `tex`→latex, `terraform`/`tf`→hcl, `md`→markdown, ...). Unresolved names fall
  back to plain text.
- **Combined**: `(#set! injection.combined)` concatenates all content ranges
  captured for the same injected language (across every match, in document
  order) into one parse and maps spans back to the original ranges. PHP needs
  this: its markup is split into one `(text)` node per PHP block, so the stray
  closing tags only resolve when the fragments are parsed together.
- **Predicates**: `#eq?`, `#not-eq?`, `#any-of?`, `#not-any-of?` are evaluated
  (used by Lua's `cdef` and Julia's prefixed strings); `#set!` is treated as a
  property, and any other predicate (`#offset!`, `#match?`) makes the match be
  skipped rather than mis-inject.
- `(#set! injection.include-children)` needs no handling: the content node's
  byte range already includes its children.

Injections recurse with a depth limit of 3 and reuse a cached parser per
language. Rust's self-injection (`macro token_tree → rust`) is intentionally not
enabled. The injection targets covered by #181 resolve, including Markdown
fences and front matter (`json`, `yaml`, `toml`), PHP heredocs/nowdocs, Elixir
`~SQL`/`~H` sigils, Julia backtick commands and `r`/`md` strings, Haskell
quasiquotes, documentation comments (`@comment`→comment, PHP→phpdoc,
JavaScript→jsdoc), and HTML/Vue/HEEx templates.

The remaining upstream references are intentional no-ops:

- `haskell_persistent`: no usable maintained grammar; Persistent quasiquotes
  stay plain text.
- `glimmer`: JavaScript `hbs` tagged templates need `#offset!` range adjustment,
  which the engine does not implement (tracked outside #181).
- `diff` hunk contents and HEEx `<style>`/`<script>` blocks also rely on
  `#offset!`; those rules are skipped, though HEEx `<%= ... %>` Elixir
  expressions still inject.
- `asm` (Zig) and `coffeescript` (Haskell Shakespeare): the rules are commented
  out upstream and are not injected.
- `uri` (Sass `url(...)`) and `pug` (Vue templates): no usable maintained
  grammar is vendored, so the content stays plain.

PHP's vendored `injections.scm` adds a Yun-specific `(text) → html` rule because
the PHP grammar exposes markup outside `<?php ?>` as opaque `(text)` nodes (one
per PHP block), which upstream does not inject.

## Checks

- `scripts/check-tree-sitter-grammars.sh` — every grammar C3L has a c3i,
  manifest, highlight query, README, and LICENSE. Runs in CI
  (`.github/workflows/ci.yml`).
- `scripts/check-tree-sitter-abi.sh` — grammar ABI vs the runtime.

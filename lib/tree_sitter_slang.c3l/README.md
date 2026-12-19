# tree_sitter_slang (C3L)

Grammar for the [tree-sitter](https://github.com/tree-sitter/tree-sitter) runtime.

- **Upstream:** `https://github.com/tree-sitter-grammars/tree-sitter-slang`, pinned to `v0.3.1`
- **Language ABI:** 15
- **Module:** `tree_sitter_slang`
- **License:** see `LICENSE`

## Layout

- `tree-sitter-slang.c3i` — declares `tree_sitter_slang()` returning the `TSLanguage*`.
- `queries/highlights.scm` — bundled highlight query, consumed by the editor.
  Upstream ships no queries; this minimal query inherits `c` and adds C++-style declarations plus Slang attributes, semantics, qualifiers, and keywords.
- `queries/injections.scm` — optional embedded-language query (when upstream ships one).
- `linked-libs/<target>/` — built grammar library (shared by default; `.a` with `--static`).
- `grammar.conf` — build options (src/queries/lib) read by the build scripts.
- `upstream/` — the pinned grammar source (git submodule).

## Building

```sh
scripts/build-tree-sitter.sh <target> slang
```

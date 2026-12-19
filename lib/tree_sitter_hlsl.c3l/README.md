# tree_sitter_hlsl (C3L)

Grammar for the [tree-sitter](https://github.com/tree-sitter/tree-sitter) runtime.

- **Upstream:** `https://github.com/tree-sitter-grammars/tree-sitter-hlsl`, pinned to `v0.2.0`
- **Language ABI:** 14
- **Module:** `tree_sitter_hlsl`
- **License:** see `LICENSE`

## Layout

- `tree-sitter-hlsl.c3i` — declares `tree_sitter_hlsl()` returning the `TSLanguage*`.
- `queries/highlights.scm` — bundled highlight query, consumed by the editor.
  Upstream ships no queries; this minimal query inherits `cpp` and adds HLSL attributes, semantics, qualifiers, and keywords.
- `queries/injections.scm` — optional embedded-language query (when upstream ships one).
- `linked-libs/<target>/` — built grammar library (shared by default; `.a` with `--static`).
- `grammar.conf` — build options (src/queries/lib) read by the build scripts.
- `upstream/` — the pinned grammar source (git submodule).

## Building

```sh
scripts/build-tree-sitter.sh <target> hlsl
```

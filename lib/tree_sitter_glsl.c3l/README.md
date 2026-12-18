# tree_sitter_glsl (C3L)

Grammar for the [tree-sitter](https://github.com/tree-sitter/tree-sitter) runtime.

- **Upstream:** `https://github.com/tree-sitter-grammars/tree-sitter-glsl`, pinned to `v0.2.0`
- **Language ABI:** 14
- **Module:** `tree_sitter_glsl`
- **License:** see `LICENSE`

## Layout

- `tree-sitter-glsl.c3i` — declares `tree_sitter_glsl()` returning the `TSLanguage*`.
- `queries/highlights.scm` — bundled highlight query, consumed by the editor.
  Upstream concatenates tree-sitter-c's base highlights before the GLSL-specific
  rules; the base rules are inlined here, so the upstream `; inherits: c` marker
  (which appeared after the inlined base rules) was removed.
- `queries/injections.scm` — optional embedded-language query (when upstream ships one).
- `linked-libs/<target>/` — built grammar library (shared by default; `.a` with `--static`).
- `grammar.conf` — build options (src/queries/lib) read by the build scripts.
- `upstream/` — the pinned grammar source (git submodule).

## Building

```sh
scripts/build-tree-sitter.sh <target> glsl
```

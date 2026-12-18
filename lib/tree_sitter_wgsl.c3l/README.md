# tree_sitter_wgsl (C3L)

Grammar for the [tree-sitter](https://github.com/tree-sitter/tree-sitter) runtime.

- **Upstream:** `https://github.com/szebniok/tree-sitter-wgsl`, pinned to `40259f3`
- **Language ABI:** 13
- **Module:** `tree_sitter_wgsl`
- **License:** see `LICENSE`

## Layout

- `tree-sitter-wgsl.c3i` — declares `tree_sitter_wgsl()` returning the `TSLanguage*`.
- `queries/highlights.scm` — bundled highlight query, consumed by the editor.
- `queries/injections.scm` — optional embedded-language query (when upstream ships one).
- `linked-libs/<target>/` — built grammar library (shared by default; `.a` with `--static`).
- `grammar.conf` — build options (src/queries/lib) read by the build scripts.
- `upstream/` — the pinned grammar source (git submodule).

## Building

```sh
scripts/build-tree-sitter.sh <target> wgsl
```

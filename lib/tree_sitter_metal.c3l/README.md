# tree_sitter_metal (C3L)

Grammar for the [tree-sitter](https://github.com/tree-sitter/tree-sitter) runtime.

- **Upstream:** `https://github.com/Jack-Adam-Mwanzo/tree-sitter-metal`, pinned to `53f57c1`
- **Language ABI:** 15
- **Module:** `tree_sitter_metal`
- **License:** see `LICENSE`

## Layout

- `tree-sitter-metal.c3i` — declares `tree_sitter_msl()` returning the `TSLanguage*`.
- `queries/highlights.scm` — bundled highlight query, consumed by the editor.
  Combines the upstream query with appended Yun-authored patterns for MSL
  function qualifiers, address spaces, built-in types, and attributes.
- `queries/injections.scm` — optional embedded-language query (when upstream ships one).
- `linked-libs/<target>/` — built grammar library (shared by default; `.a` with `--static`).
- `grammar.conf` — build options (src/queries/lib) read by the build scripts.
- `upstream/` — the pinned grammar source (git submodule).

## Building

```sh
scripts/build-tree-sitter.sh <target> metal
```

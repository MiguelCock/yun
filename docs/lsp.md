# Language servers (LSP)

Yun drives hover, go-to-definition, context-aware completion, diagnostics,
document/workspace symbols, references, rename, code actions, signature help,
semantic tokens, and inline type hints through language servers. Servers are optional: if the binary is not installed,
the language just has no LSP features (no error, no crash). Each feature is
enabled only when the server advertises the corresponding capability.

## How it works

1. Yun detects a document's **language id** from its file extension.
2. It looks up a **default server command** for that id.
3. It starts the server once per language, rooted at the project folder, and
   sends `textDocument/didOpen` with the language id.

The id is also the key used to override the command in config.

## Supported languages

| id | extensions | default command |
| --- | --- | --- |
| `c3` | `.c3` `.c3i` | `c3lsp` |
| `c` | `.c` `.h` | `clangd` |
| `cpp` | `.cpp` `.cc` `.cxx` `.hpp` `.hh` `.hxx` | `clangd` |
| `python` | `.py` | `pyright-langserver --stdio` |
| `javascript` | `.js` `.mjs` `.cjs` `.jsx` | `typescript-language-server --stdio` |
| `typescript` | `.ts` `.tsx` `.mts` `.cts` | `typescript-language-server --stdio` |
| `css` | `.css` | `vscode-css-language-server --stdio` |
| `html` | `.html` `.htm` | `vscode-html-language-server --stdio` |
| `java` | `.java` | `jdtls` |
| `kotlin` | `.kt` `.kts` | `kotlin-language-server` |
| `scala` | `.scala` `.sc` `.sbt` | `metals` |
| `csharp` | `.cs` | `csharp-ls` |
| `go` | `.go` | `gopls` |
| `rust` | `.rs` | `rust-analyzer` |
| `zig` | `.zig` `.zon` | `zls` |
| `odin` | `.odin` | `ols` |
| `v` | `.v` | `v-analyzer` |
| `nim` | `.nim` `.nims` | `nimlangserver` |
| `lua` | `.lua` | `lua-language-server` |
| `php` | `.php` | `intelephense --stdio` |
| `ruby` | `.rb` | `ruby-lsp` |
| `r` | `.r` `.R` | `R --no-echo -e "languageserver::run()"` |
| `julia` | `.jl` | `julia --startup-file=no --history-file=no -e "using LanguageServer; LanguageServer.runserver()"` |
| `haskell` | `.hs` | `haskell-language-server-wrapper --lsp` |
| `gleam` | `.gleam` | `gleam lsp` |
| `sol` | `.sol` | `sol lsp` |
| `erlang` | `.erl` `.hrl` | `elp server` |
| `elixir` | `.ex` `.exs` | `elixir-ls` |
| `dart` | `.dart` | `dart language-server --protocol=lsp` |
| `markdown` | `.md` `.markdown` | `marksman server` |
| `glsl` | `.glsl` `.vert` `.frag` `.geom` `.tesc` `.tese` `.comp` | `glsl_analyzer` |
| `hlsl` | `.hlsl` `.hlsli` `.fx` `.fxh` | `shader-language-server --hlsl --stdio` |
| `wgsl` | `.wgsl` | `wgsl-analyzer` |
| `slang` | `.slang` | `slangd` |
| `metal` | `.metal` | `metal-analyzer` |

The defaults are best-effort. A language with no entry (and no override) is
ignored by the LSP.

## Requirements

A server only provides features when its toolchain is present and set up. A
server that starts but returns no completions is usually missing its toolchain,
a project file, or a matching version. Servers are external and are not bundled
with Yun.

| language | needs |
| --- | --- |
| C / C++ | `clangd` with compile flags (a `compile_commands.json` gives the best results). |
| Python | `pyright-langserver` (or another server via config). |
| JavaScript / TypeScript | `typescript-language-server` (needs Node). |
| CSS / HTML | `vscode-css-language-server` / `vscode-html-language-server` (from `vscode-langservers-extracted`). |
| Java | `jdtls` (needs a JDK); a build file (`pom.xml`/`build.gradle`) for project analysis. |
| Kotlin | `kotlin-language-server` (needs a JDK) and a Gradle/Maven project. |
| Scala | `metals` (needs a JDK) and a `build.sbt`/`build.sc` project. |
| C# | `csharp-ls` (needs the .NET SDK) and a project (`.csproj`/`.sln`). |
| Go | `gopls` and a Go module (`go.mod`) in the project. |
| Rust | `rust-analyzer` and a Cargo project (`Cargo.toml`). |
| Zig | `zls` **matching your `zig` version**, plus `build.zig` / `build.zig.zon` for project-wide results. |
| Odin | `ols` and the Odin toolchain. |
| V | `v-analyzer` and the V compiler; a `v.mod` for project analysis. |
| Nim | `nimlangserver` and the Nim toolchain. |
| Lua | `lua-language-server` (`lua-lsp`). |
| PHP | `intelephense` (or another server via config). |
| Ruby | `ruby-lsp` (or `solargraph`). |
| R | `R` with the `languageserver` package (`install.packages("languageserver")`). |
| Julia | `julia` with `LanguageServer.jl` installed in a Julia environment. |
| Haskell | `haskell-language-server-wrapper` (e.g. via GHCup) and a Cabal/Stack project. |
| Gleam | the Gleam toolchain (`gleam lsp` is built in) and a `gleam.toml` project. |
| SOL | the SOL compiler (`sol lsp`) on `PATH`, built from the SOL repository. |
| Erlang | `elp` (Erlang Language Platform) and a rebar3/OTP project. |
| Elixir | `elixir-ls` (or its `language_server.sh`) and a `mix.exs` project. |
| Dart / Flutter | `dart language-server` from the Dart or Flutter SDK (Flutter users may need `flutter/bin/dart` via the `lsp` override) and a `pubspec.yaml` project. |
| Markdown | `marksman` (or another server via config); a workspace folder for link/diagnostic resolution. |
| GLSL | `glsl_analyzer` on `PATH` (prebuilt binaries or built with Zig). |
| HLSL | `shader-language-server` from `antaalt/shader-sense` on `PATH`; started with `--hlsl --stdio`; diagnostics rely on its shader compiler backend (DirectX Shader Compiler for HLSL). |
| WGSL | `wgsl-analyzer` on `PATH` (prebuilt release binary or built from source). |
| Slang | `slangd` from the Slang compiler distribution on `PATH`. |
| Metal | Best-effort external `metal-analyzer` (from `computer-graphics-tools/metal-analyzer`) on `PATH`; diagnostics require Xcode's `xcrun metal` on macOS or Metal Developer Tools on Windows, and formatting uses `clang-format`. |

Command values are split on whitespace, honoring single/double quotes, so
commands with arguments (R, Julia) work as written.

In particular, **zls must be the release that matches your Zig compiler** — a
version mismatch starts the server but yields no completions.

## Configuration

Override the command for a language id under the `lsp` section of the config
(global or project scope; project wins):

```json
{
  "lsp": {
    "c3": "c3lsp",
    "python": "pylsp",
    "cpp": "clangd --background-index"
  }
}
```

- Keys are language ids (from the table above).
- Values are the full command; arguments are split on whitespace, honoring
  single/double quotes, so quote arguments that contain spaces.
- An override takes precedence over the default command.
- A key that is not a detected language id is accepted but unused (unless a
  future language uses that id).

## Features

| feature | Yun integration |
| --- | --- |
| hover | Tooltip on hover. |
| definition | `F12`; multiple results open a chooser. |
| completion | `Ctrl+Space` and completion trigger characters. |
| diagnostics | Problems panel and editor squiggles. |
| document symbols | Merged into the symbol palette when a document opens. |
| workspace symbols | Requested when the symbol palette opens. |
| references | `Shift+F12`; multiple results open a chooser. |
| rename | `F2`; `prepareRename` fills the prompt, then a `WorkspaceEdit` is applied to open cards. |
| code actions | `Ctrl+.`; quick fixes are listed and their edits applied. |
| signature help | Requested inside call parentheses after a short debounce. |
| semantic tokens | Identifier-only tokens augment tree-sitter; keywords, operators, strings, numbers, and comments keep their grammar colors. |
| inlay hints | Inferred types for `let` and `$` alias bindings, rendered inline after the binding name. |

Rename and code action edits apply only when every affected file has an open
card. Missing providers, empty results, and errors are reported without blocking
editing.

## Notes

- The server is spawned with the project root as its workspace; without an open
  project, no server is started.
- Diagnostics arrive via `textDocument/publishDiagnostics` and show in the
  problems panel and as squiggles in the editor.
- The language id sent in `didOpen` matches the table id, so servers that key
  behavior on `languageId` (e.g. `clangd` for `c` vs `cpp`) work as expected.
- Set `YUN_LSP_DEBUG=1` to log LSP requests/responses and the server's stderr to
  the terminal (useful when a server starts but returns nothing). Yun also logs
  each server's start/exit and its negotiated capabilities by default.
- Outgoing messages always include a `params` object (empty when there is none);
  some servers (e.g. Dart) require it on the `initialized` notification and
  otherwise reject every request with `ServerNotInitialized`.
- Type inlay hints (`: <type>` after a binding name) hide the first colon of the
  binding operator that follows, so an inferred local reads `x: T = value` (from
  `x := value`) and an alias reads `$io: Io : value` (from `$io :: value`).
  Explicit-typed declarations and constants get no type hint.

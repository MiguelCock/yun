# Troubleshooting

## Yun opens without syntax highlighting or import arrows

Grammar libraries are built separately from the executable. In a source build:

```sh
scripts/build-tree-sitter.sh linux-x64
```

The core release archive includes the syntax queries but not the optional
tree-sitter grammar shared libraries. Download the matching `-grammars` archive
for your platform and extract its `grammars/` directory next to the executable:

```sh
tar -xzf yun-<version>-linux-x64-grammars.tar.gz -C yun-<version>-linux-x64
```

On Windows, extract `yun-<version>-windows-x64-grammars.zip` into the extracted
core folder so `grammars/` sits next to `yun.exe`. `YUN_GRAMMAR_DIR` can point at
a custom grammar directory instead. Without grammars, editors fall back to
plain text.

## Language features are missing

- Confirm the language server binary is on `PATH`.
- Run the server command manually from the project root.
- Check the top-bar LSP status and the LSP output.
- Make sure the server version matches the compiler/toolchain (`zls` is a common
  source of version mismatches).
- Some servers need a manifest/build file to initialize the project.

## Assets or fonts are missing

Yun resolves bundled assets from the current directory first, then the executable
directory. Run the release binary from its extracted folder, or keep `assets/`
next to it. Set `YUN_DEBUG_UI=1` to see the paths it tries.

## The window feels slow

- Hold `F3` to show frame/update/draw/scan timings, awake/asleep editors, and
  card counts (in view, hidden by a collapsed folder, and culled).
- Zoom in; at very low zoom Yun deliberately uses simplified card drawing.
- Disable import arrows or use related-only mode for a dense canvas.
- Turn off external reload polling if the project is on a slow filesystem.
- Very large projects remain an active performance area; include the `F3`
  numbers and project size in an issue.

## Update checks

- Update checks are off until **Check for updates** is enabled in Settings
  (`app.updates_enabled`, global-only). Yun never downloads or installs
  releases automatically.
- The check requires the `curl` executable on `PATH` and respects `curl`'s
  proxy and CA settings. Offline, rate-limited, or missing-`curl` failures are
  non-fatal and back off for 1 hour, 6 hours, then 24 hours.
- **Check for Updates** in the command palette reports an explicit result;
  the opt-in startup check only shows a dismissible notice when a newer stable
  release exists. Use the notice's **Dismiss** button to hide that version.

## A file changed on disk

Yun watches open buffers and asks whether to reload or keep your version. This is
controlled by `app.external_reload` and `app.reload_poll`.

## Recover unsaved work

Yun journals dirty buffers under `.yun/recovery/`. If it exits unexpectedly,
reopen the project and choose **Restore unsaved work**. Choosing **Discard**
clears the journal.

## Reset the workspace

Close Yun, then remove or rename:

```
<project>/.yun/workspace.json
```

Yun will lay out the project again. The import/symbol caches are disposable and
can be removed with `.yun/cache/`.

## Windows notes

- Console fallback commands use `cmd /C`; interactive terminals use ConPTY and
  auto-detect PowerShell, `pwsh`, or `cmd.exe` (override with `console.shell`).
- The console code page is switched to UTF-8 (`chcp 65001`).
- DPI scaling follows the monitor; `YUN_DEBUG_UI=1` prints the resolved scale.
- Each frame resets scissor state and the GL viewport to the current framebuffer
  render size so window resizing/maximizing and high-DPI displays repaint the
  full client area.

Windows runtime validation is tracked in the issue backlog. Please include the
Windows version, GPU/driver, and `YUN_DEBUG_UI=1` output in reports.

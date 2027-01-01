# Console

![Running commands in the console](../screenshots/console.gif)

The bottom console opens a persistent interactive shell when a PTY is available
and keeps output in scrollable sessions. A one-shot command runner remains
available as a fallback. Open the panel with `Ctrl+J`, the top-bar Console
button, or focus it from the command palette; click the top-bar Console button
again to close it.

## Interactive terminal

Interactive terminal mode (`console.pty`, **Settings → Console → Interactive
terminal**) is enabled by default on Linux, macOS, and Windows. Opening or
focusing the console lazily starts a shell in the active session's working
directory. The panel displays the terminal grid and cursor, forwards keyboard
input and control keys, and tracks resizes.

Shell selection is controlled by `console.shell`:

- An empty value auto-detects `$SHELL` on POSIX when it names a supported
  shell, then tries `zsh`, `bash`, `fish`, and `sh`.
- On Windows it tries PowerShell, `pwsh`, and `cmd`.
- An explicit executable path or name overrides auto-detection. An invalid or
  missing shell falls back to auto-detection.

The shell runs with your permissions. Yun does not sandbox it. If a PTY cannot
be allocated or the shell exits, the failure is reported in the session and the
command runner fallback handles further input. Starting another session opens a
fresh shell.

Terminal keys and input:

- Type text directly into the shell; paste with `Ctrl+V` (bracketed paste is
  used when the shell enables mode `2004`).
- `Tab` inserts completion, `Ctrl+C` interrupts the foreground job, and other
  control chords are forwarded to the shell.
- `Ctrl+F` searches the terminal scrollback and screen; matches highlight in
  the terminal and `Enter`/`Up`/`Down` jump between them.
- `Ctrl+Shift+C` copies the terminal selection, or all scrollback and screen
  text when nothing is selected. Drag to select, double-click to select a word.
- The mouse wheel and `Shift+PageUp`/`Shift+PageDown` scroll through bounded
  scrollback history.
- `Esc` sends Escape to the shell. `Ctrl+Esc` leaves console focus without
  sending Escape.
- Terminal emulation handles ANSI SGR colors, cursor movement and save/restore,
  erase/insert/delete, scroll regions and scrollback, alternate screen, wide and
  combining UTF-8 cells, bracketed paste, and device status/attribute answers.
  Buffers and scrollback are bounded and resize keeps the grid safe.

Shell working-directory and title updates are read from OSC 7 (`file://` URL)
and OSC 633 (`Cwd` and `Title`) sequences, with a Linux `/proc/<pid>/cwd`
fallback when OSC reporting is not configured. Shell prompts do not need special
integration on Linux; other platforms rely on OSC-aware shell configuration or
the path bar.

## Working directory path bar

A path bar below the console header shows the active session's working
directory. It displays paths inside the project relative to the project root
(`.` for the project root, `src` for a subdirectory) and full paths outside the
project.

Click the path bar or press `Ctrl+Shift+L` (**Focus Console Path**) to edit it.
`Enter` validates the directory, updates the session working directory, sends a
quoted `cd` command (or `Set-Location` / `cd /D` on Windows shells) to a running
shell, and persists the value in the workspace. `Esc` cancels editing. Invalid
or missing paths keep the previous directory and show a clear error in the bar;
`Backspace`, arrow keys, `Home`/`End`, and paste edit the field. The path field
only receives keystrokes while it is focused; terminal input is not intercepted
otherwise. On `cmd` shells, paths containing shell metacharacters are rejected with an
error instead of being executed; ordinary non-ASCII paths are quoted and passed
with UTF-8 code page 65001. On Windows the one-shot runner starts in the project
root with `cmd /C` and `chcp 65001`, interactive cmd starts with
`/Q /K "chcp 65001 >nul"`, and killing a command tree uses
`taskkill /PID <pid> /T /F`. Windows runtime validation across shells, paths,
encoding, and kill behavior remains tracked in #310.

## Command runner fallback

Set `console.pty` to `false`, use a platform without PTY support, or let the
shell exit to use the one-shot command runner. Type a command and press `Enter`;
`Up`/`Down` walk history and a typed prefix shows matching history as ghost text
accepted with `Right`/`End`/`Tab`.

- `Ctrl+L` clears output.
- `Ctrl+C` kills the running command tree.
- `Ctrl+F` searches output.
- `Ctrl+Shift+C` copies the selection or all output.
- `Ctrl+Left`/`Ctrl+Right` move by word; `Ctrl+Backspace`/`Ctrl+Delete` delete
  words.
- `Esc` leaves console focus without closing the panel.

Selection drags clamp to the last visible output or terminal row, and clicks
in unused space below the last output row do not start a selection.

ANSI colors from compilers and test runners are rendered. Output and history
limits, panel height, auto-scroll, headers, clear-on-run, kill-on-close,
notifications, and persistence are configurable under `console`.

## Sessions and profiles

`Ctrl+T` starts a session, `Ctrl+W` closes it, and `Ctrl+Tab`/`Ctrl+Shift+Tab`
switch sessions. Each session keeps its own working directory, terminal title,
shell or fallback output, and command history. All sessions keep pumping in the
background, so inactive tabs retain output and shell cwd updates.

Visibility, height, active session, tab titles, cwd, parsed terminal titles, and
history are restored from `.yun/workspace.json`. Working directories inside the
project are stored relative to the project root (`.` or `src`), so moving the
project keeps sessions inside it; outside paths stay absolute. Older workspace
files without cwd or terminal-title fields load with the project root and an
empty title, while legacy absolute cwd values are still accepted.

`F5` runs a project profile from the `run` config section, or opens a picker when
several profiles exist:

```json
{
  "run": {
    "build": { "command": "c3c build", "cwd": "src" },
    "test": { "command": "c3c test" }
  }
}
```

An explicit profile `cwd` is resolved relative to the project root (or used
directly when absolute). A profile without `cwd` or with `"cwd": "."` runs in the
selected session's current directory. Profiles run in the active terminal shell
when one is running, or through the one-shot runner fallback.

Commands run with your permissions. Yun does not sandbox the shell.

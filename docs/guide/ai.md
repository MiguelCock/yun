# AI assistant

Yun includes optional AI features: inline completion ghost text in the editor
(`#547`) and a docked agent panel (`#548`/`#580`/`#588`) for talking to an
external ACP coding agent such as OpenCode, with optional built-in HTTP model
chat, reviewable edit proposals, and explicit agent permission requests. Agents
own their own login, models, and tools (the Zed-style boundary); built-in model
providers are a separate optional path mainly for inline completion and
non-agent chat. AI is **disabled by default**; nothing starts or allocates a
provider request, agent process, or worker thread until you enable it and
trigger a request, open the panel, or run a quick action.

The AI settings live under **Settings → Integrations → AI** in clearly separated
groups (`Agent (ACP)`, `Built-in model (optional)`, `Inline completion and
limits`, `Context and permissions`, `Sessions`) and are global-only (project
`.yun/config.json` values under `ai` are ignored with a warning). See
[AI settings, trust, and the provider matrix](../ai.md) for the complete
settings, provider, ACP, and security reference.

## Enabling AI

1. Open **Settings** (`Ctrl+,`) → **Integrations** → group `AI`.
2. Enable `ai.enabled`.
3. **Agent (ACP) — recommended:** choose `ai.agent` (default `opencode`) and
   optionally `ai.agent_command` (global only), and make sure the executable is
   on `PATH` (OpenCode default: `opencode acp`). The panel opens a session
   automatically and loads the agent's model/mode/effort options before your
   first prompt. The agent owns authentication/model billing; for OpenCode run
   `opencode auth login` in the console if login is required, then Retry.
   Agents are external processes running with your OS permissions; Yun does not
   bundle or sandbox them. Missing commands, login failures, and ACP errors are
   shown in the panel with actionable hints.
4. **Built-in model (optional):** choose `ai.provider` (`anthropic`, `openai`,
   `gemini`, or `openai-compatible` for local Ollama/LM Studio/vLLM), set
   `ai.model`, optionally `ai.endpoint` (global only), and set `ai.secret_env`
   to the **name** of an environment variable containing the API key (never the
   key value). `openai-compatible` local endpoints may leave the key unset.
   Model requests require the system `curl` executable on `PATH`. This path is
   separate from ACP agents and is required for inline completion.
5. Enable `ai.inline_completion` (with `ai.inline_debounce_ms` and
   `ai.inline_max_tokens`; see [Editing](editing.md#ai-inline-completion)) if you
   want ghost-text suggestions. It requires a valid built-in provider and model
   id; an incomplete provider/model does not block ACP agents.

When AI is disabled, toggling the panel shows a setup hint only; inline
accept/trigger commands, quick actions, and new-session commands notify that AI
is disabled, and no service resources are created.

## Opening the panel

The AI commands are in command group `AI`. `Toggle AI Panel` (`ai_toggle_panel`)
defaults to `Ctrl+Alt+A` and is also the top bar **Agents** button, and
`Cycle AI Mode` (`ai_cycle_mode`) defaults to `Ctrl+Shift+B` to cycle the active
ACP agent's advertised `build`/`plan` mode via `session/set_config_option`; the
other AI commands have **no default shortcuts**. Bind them from
**Settings → Keys** or `keymap`, or run them from the command palette
(`Ctrl+Shift+P`):

| command (keymap name) | action |
| --- | --- |
| `Toggle AI Panel` (`ai_toggle_panel`) | Open/close the right-docked assistant panel (default `Ctrl+Alt+A` and top bar **Agents** button with active state; works when AI is disabled; state persists while the app runs). |
| `New AI Session` (`ai_new_session`) | Create a new session tab and focus the panel. |
| `Resume AI Session` (`ai_resume_session`) | Open the ACP resume chooser: pick a persisted session for this project, a recent session from another project (auto-switches project), or type/load a session id with `session/load`. |
| `Cycle AI Mode` (`ai_cycle_mode`) | Cycle the active ACP agent session mode (for example `build`/`plan`) via `session/set_config_option`; rebindable, default `Ctrl+Shift+B`. |
| `Stop AI` (`ai_stop`) | Clear inline ghost/pending request and panel sessions/pending permissions/preview, cancel active HTTP/ACP work, stop the clients while keeping configuration, and notify `AI stopped` (when disabled, still clears pending UI/preview state and notifies that AI is disabled). |
| `Trigger AI Inline Completion` (`ai_inline_trigger`) | Request an inline ghost suggestion at the editor caret (also automatic after edits when enabled). |
| `Accept AI Inline Completion` (`ai_inline_accept`) | Accept the full visible inline ghost. |
| `Accept AI Inline Completion Word` (`ai_inline_accept_word`) | Accept through the first word of the visible inline ghost, leaving any remainder visible. |
| `Reject AI Inline Completion` (`ai_inline_reject`) | Reject the visible inline ghost and cancel its pending request. |
| `AI Explain Selection` (`ai_quick_explain`) | Explain the focused file/selection; no edit proposal. |
| `AI Fix Selection` (`ai_quick_fix`) | Propose a fix as a reviewable diff. |
| `AI Refactor Selection` (`ai_quick_refactor`) | Propose a refactor as a reviewable diff. |
| `AI Add Tests` (`ai_quick_add_tests`) | Propose test changes to existing project file(s) as a diff. |
| `AI Document Selection` (`ai_quick_document`) | Propose documentation changes as a diff. |

The panel is a compact docked overlay on the right side; opening it closes the
right-docked Connections panel (and opening Connections closes the AI panel).
It follows the theme surface tokens and appearance settings under
**Settings → Integrations → AI → Panel appearance**:
`ai.panel_font_size` (default `13`, range 9–20), `ai.panel_opacity` (default
`0.92`, range 0.35–1.0; applies to internal controls and component surfaces
such as the prompt, tabs, chips, buttons, popups, permission cards, and the
transcript/diff response surface and its backgrounds), and `ai.panel_width`
(default `392`, range 280–640). The outer panel, header, and skin backgrounds
stay opaque, so opacity blends the response area with the panel background
without revealing the canvas. The header has the title (`AGENTS`), Diff and
close controls, followed by tabs, context chips, and a themed chat body
surface. Selector values sit in the bottom-left of the prompt box as compact,
darker, value-only text without titles or button backgrounds: Agent, Model,
Mode, and Effort/Variant side by side in agent threads (Built-in threads show
Provider and Model). Long values elide with `...`; left- or right-clicking a
value opens the same chooser popup. The `+` button opens a **New thread**
chooser listing ACP agents (configured OpenCode first, with PATH availability
noted) and, when configured, the Built-in model. `Send`, `Stop`, and `Retry`
sit inline inside the prompt box at the bottom-right without overlapping
wrapped prompt text. Thought, tool,
plan, and status activity collapses by default into compact summary rows
(including active streaming activity); click a summary/header, use the
transcript context-menu **Toggle activity details**, or press `Ctrl+Shift+R` to
toggle, and expanded/collapsed state persists with the session. User/assistant/
error blocks stay expanded. A reduced-motion-safe loading indicator shows while
the agent works. The status/usage row only appears when there is status,
loading, usage, error, or disabled text, so idle sessions keep the maximum
transcript space. When focused it captures typing keys without affecting the
editor or canvas; pressing `Esc` leaves panel focus to the previous
editor/canvas mode, and the docked panel no longer steals keys. Clicking inside
the panel focuses it; clicking outside unfocuses it and lets that same click
reach the underlying workspace/topbar/editor; clicking its `x` closes it.
Opening Settings or other overlays keeps the AI panel open behind them, closes
only transient panel popups/releases focus, and restores the panel after the
overlay closes; sessions, proposals, and drafts remain in memory.

Agent threads start their ACP client and `session/new` eagerly when opened, so
the model/mode/effort selectors are populated before the first prompt. A prompt
typed while the session is still connecting is queued and sent once ready.
Empty-state hints show whether OpenCode is ready, starting, missing from `PATH`,
or needs login, and errors stay visible in the transcript with Retry.

When a full-screen focused card editor is open (`Ctrl+Shift+Enter`) and the panel
is visible, Yun reserves the panel's right-side width as a focus layout inset so
the focused editor card shrinks and recenters in the remaining workspace
(combined with Connections/minimap reservations). Closing the panel restores the
full focus layout; exiting focus mode restores the saved card rect/camera.

With `ai.persist_sessions` enabled (default), project sessions are saved to
`.yun/ai-sessions.json` at most every 2 seconds while changing and on
project close/switch/shutdown, then restored idle when the project reopens.
Persisted data is versioned, atomic, bounded (2 MiB file, 16 sessions, existing
transcript/entry caps, bounded history/chips/config metadata), redacted, and
sanitized on both write and restore: transcript/tool text, prompts, errors,
status, titles, history, and model/mode/variant options survive; secrets are
redacted; chip contents, proposal raw file/diff contents, pending permissions,
and attachment payloads are never persisted (restored chips keep metadata only
and restored proposal metadata adds a note to regenerate the proposal). Restored
sessions keep selection, scroll/pinned state, rename/title, history, usage, and
ready/error context; interrupted streaming sessions show `Interrupted`, and
sessions with missing agent/model metadata show a clear Error state and can be
deleted. Expanded/collapsed activity state and global recent-session metadata
also round-trip. Disabling `ai.persist_sessions` skips writes and restores
(leaving any existing file until Project Data reset). Project Data reset deletes `.yun` and
clears live AI panel sessions; corrupt, oversized, or unsupported-version files
fall back safely to an empty panel. Closing/reopening the panel or hiding it
behind another overlay keeps in-memory state while the app runs (`draft` prompt
text and pending permissions remain in-memory only). Persisted sessions can be
reconnected explicitly with `/resume` or the `Resume AI Session` command via
ACP `session/load` when the agent supports it; the restore flow itself stays
idle and never auto-attaches a remote session. Recent ACP session metadata (id,
agent, project root, title, updated timestamp; no transcripts/secrets) is also
kept in a bounded global catalog under the OS config directory. Other-project
entries appear after current-project sessions in the resume chooser; choosing
one (or `/resume <id>` (or `/resume <id> <project-path>` for an uncataloged id)) saves/detaches the current project, auto-opens the
target project, waits for ACP readiness, then sends `session/load` with the
target workspace root. Missing project paths, mismatched agents, unsupported
`loadSession`, invalid ids, and timeouts show clear errors without switching to
an unverified workspace. Resumed remote sessions with no local transcript show
a note that prior local history is unavailable while agent context continues.
Simultaneous multi-project/background agents remain a separate multi-window
design.

## Slash commands and context menus

Type `/` at the start of the prompt or after whitespace to open the slash
autocomplete popup above the prompt. It filters built-ins and ACP
`available_commands_update` commands (name, input hint, description):

| command | action |
| --- | --- |
| `/new` | Create a new session tab (inherits the active mode). |
| `/clear` | Clear the active transcript. |
| `/model` | Open the model chooser (ACP model options in agent threads; registered models in built-in threads). |
| `/mode` | Open the ACP session-mode chooser (agent threads). |
| `/variant` | Open the ACP effort/variant chooser (agent threads). |
| `/agent` | Open the ACP agent chooser (agent threads). |
| `/retry` | Retry the active session's last prompt. |
| `/stop` | Stop/cancel the active session's request. |
| `/diff` | Open the latest diff preview. |
| `/context` | Open the context-items chooser (file, selection, diagnostics, open files). |
| `/resume [session-id] [project-path]` | Open the ACP resume chooser, or load the given ACP session id with `session/load` when supported. |
| `/help` | Add a status entry listing slash commands. |

Use `Up`/`Down` to move (without sending or browsing prompt history), `Tab` to
accept/fill the selected command, `Enter` to execute a built-in or complete/send
an ACP command (ACP commands with an input hint first complete with a space when
no args are given; commands with args or no hint send through the normal prompt
path), `Esc` to dismiss the popup for that token, and mouse hover/click to
select/activate a row. The popup scrolls independently with the mouse wheel and
a scrollbar; wheel over it does not scroll the transcript. Built-ins also
execute when typed exactly and submitted.

Right-click inside the panel works even while unfocused and focuses the panel:

- **Session tab menu**: New session, Rename session (inline editable field:
  type, Backspace/Delete, Left/Right/Home/End, Enter commit, Esc cancel), Delete
  session (cancels only that session's active HTTP/ACP work, clears its pending
  permissions, removes its proposals, and selects the nearest remaining tab
  safely), Clear transcript, Close panel.
- **Transcript/diff body menu**: Copy selection, Copy transcript, Copy last
  message, Retry, Stop, Clear transcript, Scroll to top, Scroll to bottom,
  Toggle activity details.
- **Prompt menu**: Cut, Copy, Paste (sanitized UTF-8 at caret/selection,
  bounded to 16 KiB), Select all, Clear prompt, Add context items.
- **Selector right-click/left-click**: opens a chooser popup for ACP
  agent/provider, model, session mode, or effort/variant (or prompt context
  items). The model chooser (ACP and Built-in) includes a search field: type to
  filter by model name/provider/id, Backspace to edit the filter, Up/Down/
  PageUp/PageDown/Home/End to navigate, Enter to apply, Esc to close; mouse
  hover/click/wheel and a scrollbar/count are supported. The current option is
  highlighted; selector clicks no longer cycle one-by-one.

Drag across rendered transcript text to select it, double-click a word, or
triple-click a line; the selected range stays highlighted while scrolling
(clipped to the body), copies with `Ctrl+C` when the prompt has no selection,
and is available through the transcript menu's **Copy selection** action.
Start a selection with drag, double-click, triple-click, `Shift+click`, or
`Ctrl+A`; once text is selected, use `Shift+Left/Right/Up/Down/Home/End` to
extend it and `Ctrl+C` to copy sanitized plain text. `Up`/`Down` without
`Shift` collapse a selection to its start/end (or leave it unchanged at the
first/last line). A plain click on a collapsed activity summary still toggles
it instead of selecting, and plain transcript clicks do not retain keyboard
selection focus. Menus, choosers, slash suggestions, selectors, and session
rename fields receive clicks before transcript selection; clicking chrome, the
prompt, typing, or pressing `Esc` returns keyboard focus to the prompt.
Selection clears on session switch, transcript content or layout changes,
clicking the prompt, or pressing `Esc` (the first `Esc` clears selection while
keeping panel focus).

Menus and popups are modal while open (click outside or Esc closes them without
affecting unrelated panel state); closing/hiding the panel clears them. Clipboard
operations use the shared input clipboard: the host clipboard is authoritative
in a real window, deterministic scripts/visual captures use the clipboard mock,
and windowless tests use the bounded in-memory fallback.

## Sessions, threads, and selectors

Each tab has its own title, kind (`AGENT` ACP thread or `MODEL` built-in model
thread), provider/agent metadata, transcript, prompt history, context chips,
usage, and active request.

- **New thread (`+` in the tab row)**: opens the **New thread** chooser. It lists
  ACP agents (PATH check noted; OpenCode first) and, when the built-in provider
  validates for chat, **Built-in model**. Selecting an agent writes the global
  `ai.agent` setting, creates an agent session tab, and starts ACP eagerly.
  Selecting Built-in model creates a `MODEL` session tab.
- **New AI Session** (command) or `/new` creates a tab immediately: it inherits
  the active session's mode when one exists; with no active session it defaults
  to Model mode when the configured provider validates for chat, otherwise
  Agent mode when an agent is configured, otherwise Model.
- **Resume session** (`Resume AI Session` command or `/resume`) opens the ACP
  resume chooser listing persisted project sessions for the current agent first,
  followed by recent sessions from other projects with title, agent, workspace,
  and remote session id, or accepts a manual session id via `/resume <id>` (or
  `/resume <id> <project-path>` for an uncataloged id) or the chooser filter.
  Resuming selects/reuses an existing tab when possible (active sessions are not
  interrupted or duplicated) or adds a `Resumed: <id>` agent tab, sends
  `session/load` only when the agent advertises `loadSession`, updates loaded
  config options, and shows `Starting agent to resume session` / `Loading
  session` / `Session resumed` or an actionable Error with Retry/cleanup.
  Choosing another project's session saves/detaches the current project,
  auto-opens the target project, then resumes with that workspace root; missing
  projects, mismatched agents, unsupported `loadSession`, and timeouts fail
  clearly without attaching silently to externally owned processes.
- **Switch tabs**: click a visible tab, use the mouse wheel over the tab strip,
  or press `Ctrl+Tab` / `Ctrl+Shift+Tab` while the panel is focused. The tab
  strip scrolls horizontally to keep the selected tab visible so all 16
  sessions remain reachable; transcript scroll resets and status/usage update
  for that session. Each local session remembers its ACP remote session id when
  an agent thread is used. Agent threads start the ACP client and create/load
  their session eagerly; before sending, Yun reuses the active ACP session if it
  matches, calls `session/load` when the agent advertised `loadSession`, and
  otherwise creates a new ACP session. Each pending `session/prompt` records its
  session id, so concurrent Agent sessions complete, fail, time out, and cancel
  only their own prompts and pending permissions even when multiple
  `session/new`/`session/load` responses arrive together or out of order.
  Session creation/loading and explicit-session prompts are driven through the
  `AiService`/`AcpClient` foundation.
- **Selectors**: there is no separate Agent/Model mode toggle. Agent threads show
  compact value-only text for **Agent**, **Model**, **Mode**, and
  **Effort/Variant** side by side in the prompt box's bottom-left when the ACP
  session advertises them
  (for example OpenCode's `model`, `mode`, and `effort` `configOptions` such as
  `opencode-go/deepseek-v4.1-flash` with `build`/`plan` and `high`). Built-in
  threads show **Provider** and **Model** from `app.ai.registry`/
  `AiRuntimeConfig`. Defaults come from the ACP `session/new`/`session/load`
  `configOptions` (legacy `models` results are accepted too). Clicking either
  mouse button on a selector opens its list chooser (no one-by-one cycling);
  the model chooser is searchable over all advertised allowed models, showing
  friendly names and the raw id, with the current model highlighted and the
  selector displaying the friendly current name. ACP changes send
  `session/set_config_option` and update from the response or
  `config_option_update`; config errors appear clearly in that session without
  cancelling unrelated work. Registry selector changes update the **global** AI
  settings, save the global config, and reapply the runtime config; they are
  never read from project config. The built-in model registry is empty, so if
  no models are registered the Model selector reports that and you can set the
  Built-in model id in Settings.
- **Usage and status**: when non-empty, the compact status row shows the current
  action/state (`Streaming`, `Waiting for agent`, `Stopped`, errors, etc.),
  elapsed request duration, and token/context/cost usage when reported; idle
  rows collapse and no mode-description hint is drawn. Cost currency and all
  message text pass through secret redaction.
- **Retry**: `Retry` (or the button) resends the active session's last prompt;
  quick-action retries rebuild their focused-file context when possible. Retry
  is disabled while a request is active. **Stop** cancels the active request.
  Sending is disabled while a session is streaming; stop or wait before sending
  another prompt.

## Inline completion and coexistence

Inline completion shows model-suggested text as dim ghost text at the caret of
the focused editor buffer. It uses the same global AI settings/trust/redaction
and shared `AiService` HTTP transport as the panel, and is disabled unless both
`ai.enabled` and `ai.inline_completion` are enabled with a valid provider/model/
endpoint (and credential env var when required). See
[Editing](editing.md#ai-inline-completion) for the complete trigger/context/
privacy/Vim behavior.

- Trigger explicitly with `Ctrl+Alt+I` when bound (or run `ai_inline_trigger`),
  or enable post-edit automatic suggestions via `ai.inline_debounce_ms` (`0`
  requests immediately; disabled in Vim Normal/Replace). Context is
  privacy-filtered and tightly bounded; sensitive files refuse suggestions.
- With ghost text visible, `Tab` accepts the full suggestion, `Esc` rejects it,
  and `Ctrl+Right` accepts the next word; rebindable commands provide the same
  actions, including `ai_inline_accept_word` (remainder stays visible). With no
  ghost visible, Tab/Esc/Ctrl+Right retain their normal editor/Vim behavior.
- Accepting inserts through the shared editor/history path (one undo step,
  dirty/highlight/Markdown/LSP/findbar/imports/symbols updates); Vim Insert
  integrates with insert-session undo and `.` repeat, and Normal supports
  explicit trigger/accept/reject.
- **Coexistence with the panel**: opening/focusing the dock does not destroy an
  inline ghost, but panel-focused keys stay in the panel; returning to editor
  editing preserves accept/reject routing. Inline and panel share one HTTP
  request slot: if one has an active HTTP request, the other's HTTP prompt is
  rejected with a clear limit/overlap error instead of aborting the running
  request; panel ACP agents can run concurrently with inline HTTP and events are
  routed by session/request/generation. `AI_STOP` and settings/workspace
  teardown reset both inline and panel active state. Queue overflow/dropped
  events surface as a terminal error rather than a stuck request.

## Prompt input and context chips

The prompt box is multiline and UTF-8 aware with caret and selection support.
Keys while the panel is focused:

| key | action |
| --- | --- |
| `Enter` / `Ctrl+Enter` | Send the prompt (disabled visually while busy; no new request starts while streaming). |
| `Shift+Enter` | Insert a newline. |
| `Tab` | Insert a tab. |
| `Shift+Tab` | Cycle the active ACP session mode (same as `Cycle AI Mode`); notifies when the thread is model mode, has no advertised modes, or only one mode. |
| `Up` / `Down` | Move between wrapped logical lines; on the first/last line, browse prompt history. `Ctrl+Up`/`Ctrl+Down` browse history directly. |
| `Left` / `Right`, `Ctrl+Left`/`Right` | Move by character/word. Hold `Shift` to select. |
| `Home` / `End` | Start/end of the logical line. |
| `Ctrl+A` | Select all prompt text. |
| `Ctrl+C` / `Ctrl+X` / `Ctrl+V` / `Shift+Insert` | Copy selection (or all), cut, and paste through the system clipboard, stripping full CSI/OSC/DCS/APC/PM/SOS terminal sequences and filtering control/bidi characters. |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | Cycle to the next/previous session tab. |
| `Ctrl+Shift+D` | Open the latest pending proposal diff preview, cycle pending proposals while open, or reopen the latest resolved preview when none remain pending. |
| `Ctrl+Shift+R` | Toggle all collapsible activity (thought/tool/plan/status) expanded/collapsed in the active session. |
| `Backspace` / `Delete` | Delete UTF-8 character or selection. |
| `Esc` | Close an open menu/chooser/slash popup or the diff preview first; otherwise leave panel focus. |

When the slash popup is open, `Up`/`Down` move selection, `Tab` accepts/fills the
command, `Enter` executes or completes/sends it, and `Esc` dismisses the popup
without leaving panel focus (mouse hover/click also works). Context menus and
choosers use the same `Up`/`Down`/`Enter`/`Esc` and mouse interaction.

Prompt history stores up to 100 recent prompts per session. Prompt input is
bounded (16 KiB), control/bidi characters are filtered, and paste/newlines are
normalized with a complete ANSI/OSC/DCS/APC/PM/SOS/CSI state machine (so
`ESC[31mred` pastes as `red`, hyperlinks and string sequences are removed
entirely). Mouse click/drag in the prompt positions the caret/selection; the
mouse wheel scrolls the transcript or diff preview (over the tab strip it cycles
tabs). Click the panel to focus it from the canvas/editor. Hovering over a
focused panel does not consume input; only actual panel mouse actions/wheel and
handled panel keys consume input, so unhandled global shortcuts still work while
the pointer is over the panel.

Context chips select what the focused file/selection/diagnostics/open files send
with a prompt. Use the row under the tabs:

- `+ File` — add the focused file content (bounded).
- `+ Selection` — add the current selection with 1-based line range.
- `+ Diagnostics` — add LSP diagnostics for the focused file (requires
  `ai.context_diagnostics`; otherwise a clear notification is shown).
- `+ Open` — add each other open card's content (requires
  `ai.context_open_files`; otherwise a clear notification is shown).
- Click a chip (including its `x`) to remove it. Duplicate chips of the same
  kind/path/range are ignored; up to 16 chips per session.

Privacy toggles from the resolved runtime config are enforced again when a
prompt is built: diagnostics chips are omitted while `ai.context_diagnostics` is
off, open-file chips while `ai.context_open_files` is off. Quick actions also
include imports when `ai.context_imports` is on. The focused file and selection
you explicitly add are included. Context content is bounded (file 64 KiB,
selection 16 KiB, imports 16 KiB, diagnostics 16 KiB, open files 32 KiB each up
to 8) and sent only with the request; chips persist in memory for the session.

## Quick actions and edit proposals

Quick actions require a focused editor file (a card with an open buffer) and
use its current selection, or the file/current line when there is no selection:

- **Explain** streams an explanation without proposing edits.
- **Fix**, **Refactor**, **Add tests**, and **Document** send a tailored prompt
  requesting a deterministic edit proposal. The focused context includes the
  file content, selection range, language, imports and diagnostics when enabled,
  and other open cards when enabled (all respect the privacy toggles above).
  Quick actions run in the active session's mode; if no session exists a new one
  is created (Model preferred when the provider validates for chat, otherwise
  Agent). In Agent threads the tailored prompt and context are sent via
  `session/prompt`; in Model threads they are sent as a streaming HTTP chat
  request.

Edit proposals are never applied automatically. When the assistant response
finishes, Yun parses the response deterministically (bounded raw response) for
one of these fenced block formats:

1. **Full file** — a fenced code block whose info string contains
   `path=<relative-path>` or `file=<relative-path>`, for example
   ```` ```c3 path=src/demo.c3 ````, containing the complete new file content.
   The line break immediately before the closing fence is not part of the
   content.
2. **JSON** — a ```` ```json ```` block containing:
   - `{"files":[{"path":"...","content":"..."}]}`,
   - `{"files":[{"path":"...","edits":[{"oldText":"...","newText":"..."}]}]}`,
   - a root `{"edits":[{"path":"...","oldText":"...","newText":"..."}]}` array
     form, or
   - a single file object with `path` plus `content`, `edits`, or `patch`.
   Aliases `text` (content), `old`/`find` (oldText), and `new`/`replace`
   (newText) are accepted. Mixing `content`/`patch`/`edits` in one file entry
   is rejected.
3. **Unified diff** — a ```` ```diff ```` or ```` ```patch ```` block with
   `---`/`+++` file headers and `@@` hunks; multi-file patches are supported.
   Context and removal lines must match the current file exactly and hunk
   counts must be valid.

All paths must be relative, inside the workspace, and refer to an existing
project card (exact relative path, or a unique card basename); absolute paths,
`~`, drive/colon paths, control characters, and `..` traversal are rejected.
Limits: path 512 bytes, file content/patch 512 KiB, no NUL bytes. `oldText`
edits must match exactly once. Full-file replacement compares against the
current buffer captured when the proposal is built; a proposal that makes no
change is rejected as `makes no changes`. Malformed JSON/patch/path blocks,
patch context mismatches, unknown files, and stale proposals show an error and
create no applicable change.

Each accepted proposal opens a **diff preview** in the panel body with:

- a status heading (`PENDING`, `APPLIED`, `REJECTED`, `UNDONE`),
- file tabs for multi-file proposals (click or `Left`/`Right`/`Tab` to switch),
- the selected file name and line diff (`-` removals, `+` additions, context),
- bounded scrolling and `Apply`, `Reject`, `Undo`, `Close` buttons.
- a header `Diff N` button (and `Ctrl+Shift+D`) that opens the latest pending
  proposal preview when hidden, cycles through pending proposals while the
  preview is open, selects an older pending proposal after the latest is
  applied/rejected, and reopens the latest resolved proposal once none remain
  pending.

Diff preview keys while focused (all other editing keys are consumed while the
preview is open so they cannot type into the hidden prompt):

| key | action |
| --- | --- |
| `Enter` | Apply the pending proposal. |
| `R` | Reject the pending proposal (discard). |
| `U` | Undo an applied proposal. |
| `Esc` | Close the diff preview without applying/rejecting (proposals stay available via `Diff`/`Ctrl+Shift+D`). |
| `Left` / `Right` / `Tab` | Switch file in a multi-file proposal. |
| `Up` / `Down` | Scroll the diff. |

When AI is disabled, diff and permission keyboard/mouse actions are inactive
(hidden state cannot apply/undo or answer permissions); disabling AI or running
`Stop AI` clears pending permissions and closes the preview while retaining
proposals in memory.

Apply semantics:

- Validates every target file first: project card exists, file is not missing,
  proposal is pending, new content differs from old, and current buffer text
  still matches the proposal's captured base text (stale files are rejected
  with no changes).
- Applies each file as one whole-buffer replacement through the shared
  `Project` history transaction, breaking coalescing and syncing Vim external
  history groups for the focused card. Each file gets a single undo/redo step.
- Updates `dirty`, highlight/Markdown caches, LSP `didChange`, clamps
  cursor/selection to valid UTF-8 bounds, reveals the focused card, marks
  imports/symbols/find bar dirty, marks Git dirty, and flags content changed.
- Multi-file application is sequential and rollback-safe: if a later file fails
  to write, already-applied files are restored to their old content.
- `Reject` discards a pending proposal without touching buffers. `Undo` requires
  the applied content to still match the file (files changed since apply skip
  undo with an error), restores the old content through the history undo step
  (single undo, redo remains available), and marks the proposal `UNDONE`.
  Partial/ambiguous proposals are never applied.

ACP agents make their own edits through their tools and proceed only after the
explicit permission request described below; tool call updates with diffs are
rendered read-only in the transcript.

## Permissions (ACP)

When an ACP agent sends `session/request_permission`, Yun queues a permission
card in the panel (up to 16 pending requests; overflow is immediately answered
`cancelled` and reported). The card shows:

- heading and pending count plus keyboard hints,
- tool title/name and classification kind (`read`, `edit`/`write`, `delete`,
  `move`, `execute`, `search`, `fetch`, `think`, `other`),
- path/command and any diff path with bounded old/new preview lines,
- the offered option names and explicit buttons **Allow once**,
  **Allow session**, and **Deny**.

Buttons or keys while the panel is focused:

| action | key |
| --- | --- |
| Allow once | `Ctrl+1` or **Allow once** |
| Allow session | `Ctrl+2` or **Allow session** |
| Deny | `Ctrl+3` or **Deny** |

Decisions map strictly to offered option IDs:

- **Allow once** selects the offered `allow_once` option (no fallback).
- **Allow session** selects the offered `allow_always` option (no fallback) and
  remembers this approval **in memory only** for the rest of this app run using
  a SHA-256 digest over the full raw unsanitized/untruncated length-prefixed
  fields: remote session, classification, tool name/title/kind/path/command,
  diff path, and location paths/lines, including raw cached tool metadata used
  to enrich omitted fields before the key is computed. Display fields are
  separately sanitized/redacted/truncated, so long fields, stripped markup/
  control text, or delimiter lookalikes cannot collide or auto-approve a
  different request, and no raw secret is stored in the rule. Future identical
  requests in that session
  automatically receive the offered allow option (or fail closed cancelled if
  none is offered). The rule is cleared when the app exits; nothing is written
  to config.
- **Deny** selects the offered `reject_once` option, falling back to
  `reject_always` if only that reject option exists.
- If the requested option is absent or unknown, Yun fails closed by calling
  `respond_permission(rpc_id, "", true)` and removes/marks the request as
  cancelled. String and integer JSON-RPC ids are supported.
- Permission requests are never auto-approved from settings, project config, or
  defaults; the panel ignores `ai.auto_approve_*` flags and requires an explicit
  user choice. Requests are matched to a local session only by exact remote
  session id and matching ACP generation; stale/unmatched requests are answered
  cancelled fail-closed without displaying them. Prompt completion, prompt
  cancellation, `Stop AI`, ACP cancellation/timeouts, and transport errors clear
  pending panel requests (answering cancelled where still pending in the
  client). Multiple pending requests are queued FIFO/selected for the active
  session. Per-session Stop sends a targeted `session/cancel` for that
  session's remote id and clears only that session's pending permissions; other
  sessions' work and permissions are untouched.

## Safe rendering of untrusted output

Model/agent output is treated as untrusted display data and is never executed:

- The transcript renders safe rich text using theme tokens: Markdown headings,
  bold, italic, inline code, lists, blockquotes, horizontal rules, safe inert
  links (`label (url)`), fenced code blocks syntax-highlighted with Yun's
  existing language/highlight roles (colored `diff`/`patch` blocks show
  headers, hunks, and add/remove lines), and validated ANSI SGR colors/attributes
  from tool/agent output. There is no HTML rendering, script execution,
  Markdown auto-linking, remote image/resource loading, or link click action.
- Display sanitization strips terminal sequences except validated safe SGR in
  entry text (CSI/OSC/string/DCS/SOS, C0/C1 controls; CR/CRLF normalized, tabs
  expanded), strips raw HTML tags and script/style block contents, removes
  bidi/hidden controls (U+200B–200F, U+202A–202E, U+2060–206F, U+061C,
  U+FEFF, U+FFF9–FFFB), neutralizes dangerous links/schemes (`javascript:`,
  `vbscript:`, `file:`, `jar:`, `blob:`, `data:`), converts Markdown images to
  `[image: alt]`, shows safe links as inert styled `label (url)` text and unsafe
  links as `label ([blocked link])`, drops invalid UTF-8/control bytes, and
  caps lines at 2048 bytes with `...` without splitting an escape sequence.
  Plain metadata/labels still use the escape-stripping sanitizer. Streaming
  sanitization is stateful across chunk boundaries (split escape/HTML sequences
  and CSI parameters), preserves only validated SGR, and finalized entries are
  re-sanitized. Raw assistant text used only for proposal parsing is
  control-sanitized without stripping code/HTML characters needed for valid
  files. Copy selection copies the selected visible text; copy transcript/copy
  last message strip ANSI to readable plain text. Styled spans wrap within the
  panel preserving their formatting, rich bold spans use the bundled bold face,
  and scrolling clips by line height.
- Secret redaction (`ai_redact_text` / service secret redaction) is applied to
  transcript entries, tool metadata, errors, status, usage cost strings, and
  prompts/status; secret values are never logged or stored in config. Tool
  calls, plans, thought chunks, errors, usage, and tool diffs are displayed as
  readable bounded blocks; diffs and permission previews are sanitized and can
  be clipped/elided.
- Bounds: 16 sessions, 300 transcript entries / 512 KiB per session (oldest
  entries drop; all counted entry fields are tracked for eviction), 32 KiB per
  entry (tool fields have per-field caps: call id 256 B, title 512 B, kind 128 B,
  status 256 B, path 512 B, command 4 KiB, text 8 KiB, diff path 512 B, diff
  old/new 4 KiB each), 256 KiB raw response, 16 KiB prompt, 100 history entries,
  16 chips, 8 proposals, 16 pending permissions, 64 in-memory allow-session
  rules, and 4000 displayed transcript lines (plus at most 8 rendered tool
  diffs/120 lines each per frame; transcript/diff line strings are allocated
  from the frame temporary allocator and freed after drawing). Events route
  only to the exact matching session/generation; stale/unmatched events are
  ignored. A closed or disabled panel with no active work performs no pumping,
  draining, or allocations and draws nothing; a closed panel with active work
  continues pumping events so the session completes, without drawing, and a
  visible enabled panel with a running ACP client drains idle config/command
  notifications. If AI is disabled, active sessions are stopped to a clean idle
  status and pending permissions/preview are cleared.

## Stopping and errors

- `Stop AI` (`AI_STOP`) clears inline ghost/pending request and panel state:
  cancels active HTTP/ACP work (ACP cancel also auto-responds cancelled to
  pending permissions), marks panel sessions stopped and finalizes streaming
  entries, clears pending permission queue and closes the diff preview, calls
  `AiService.stop()` to stop clients/processes while keeping configuration, and
  notifies `AI stopped`. Partial/streaming text remains visible with status
  `Stopped`. When AI is disabled, `AI_STOP` still clears inline/panel pending
  state and notifies that AI is disabled (without starting service work).
- The per-session **Stop** button cancels just the active session, clears its
  pending permissions, and marks it `Stopped`: MODEL cancellation only cancels
  HTTP when that session owns the active request; AGENT cancellation sends a
  targeted `session/cancel` for that session's remote id and removes only that
  session's pending permissions.
- Missing curl, missing provider model/credential environment variable, missing
  ACP agent command/executable, protocol errors, timeouts, limit errors, and
  transport errors are reported in the transcript/status with redacted
  messages; non-cancel errors set a terminal `Error`/idle status and clear
  pending flags/prompt/context. ACP `session/prompt` requests have no hard
  wall-clock timeout by default so long-running agent/tool work can finish;
  `acp_prompt_timeout_ms` optionally enforces an inactivity timeout that resets
  on session updates and permission requests. Timed-out prompts cancel only
  their session and show a Retry hint; stale/unmatched error events do not
  interrupt unrelated sessions. Overlapping model prompts are rejected with a
  clear error instead of aborting the running request (this includes an inline
  request versus a panel model request); settings/workspace changes tear down
  clients and reset both inline and panel active state (panel sessions get a
  clean `Error`/`AI disabled` status and pending permissions/preview are
  cleared). Event-queue overflow/drops reported by the shared HTTP client are
  surfaced as errors, not stuck streaming.
  Initialization, create/load/send, limit, and disconnect failures clear pending
  state and report an error. If AI is disabled, commands notify
  `AI is disabled; enable it in Settings > Integrations` and perform no service
  work.

## Testing notes

Deterministic tests use fake HTTP and fake ACP transports (`test/ai_inline_test.c3`
and its `test/ai_inline_test_*.c3` slices with `ai_inline_test_helpers.c3`,
`test/ai_panel_test.c3` and its `test/ai_panel_test_*.c3` slices,
`test/ai_panel_app_test.c3` and its `test/ai_panel_app_test_*.c3` slices,
`test/ai_acp_test_failures.c3`, and `test/ai_acp_test_timeouts.c3`) with
no network or real agents, including long-running prompt inactivity/deadline
refresh, timeout/cancel isolation, inline/panel coexistence, shared-queue
routing/overflow, AI_STOP clearing both, and settings teardown resetting both;
`test/ai_panel_persist_test.c3` and `test/ai_panel_persist_app_test.c3` cover
project session persistence round-trip, redaction/caps/corruption/version
fallback, reopen/restore, project switch, reset, and the persistence setting;
`test/ai_panel_resume_test.c3` covers resume chooser discovery/filter/manual
id, `session/load` attach/error/timeout/unsupported-capability/conflict paths,
`/resume`, and reuse. `test/input_script_test_assets.c3` parses/
validates the command/assert schema for `test/input/ai_panel.input`,
`test/ai_panel_persist_app_test.c3` validates
`test/input/ai_panel_persist.input`, while
`test/ai_inline_test_integration.c3`
(`test_ai_inline_input_script_asset_parses`) parses/
validates `test/input/ai_inline.input`; full isolated script playback is a
manual/CI-style command, not part of the unit-test suite. Running
`test/input/ai_panel.input`
from the repo root with an isolated `HOME` and `XDG_CONFIG_HOME`, a copy of
`test/input/ai_panel_fixture/` (fixture project at
`test/input/ai_panel_fixture/project/`), and `test/input/ai_panel_fixture/bin/`
on `PATH` (fake `curl`) exercises opening the panel, a model chat reply, a quick
Fix proposal, apply/undo, Agent mode ACP `configOptions`/available commands,
slash autocomplete, model/variant choosers, right-click selectors/context menus,
transcript select/copy/paste/send, inline rename, `/new`, delete, and close; it
includes a deterministic fake ACP
agent (`test/input/ai_panel_fixture/bin/fake-acp`) and snapshots semantic
`ai_panel` fields (`slash_open`, `chooser_open`, `context_menu_open`,
`renaming`, `model`, `variant`). `test/input/ai_panel_persist.input` with
`test/input/ai_panel_persist_fixture/` exercises restoring a persisted project
session and its model/variant selectors; `test/input/ai_panel_resume.input`
reuses that fixture plus the fake ACP agent to resume the restored session by
`session/load` and verify updated model/variant options. `test/input/ai_inline.input` with
`ai_inline_config.json`, `ai_inline_fixture/demo.txt`, and
`ai_inline_fake_curl.sh` exercises explicit trigger/ghost/reject/Tab/word
accept/undo. Visual states `ai-ghost` (index 53), `ai-chat-streaming`,
`ai-permission`, `ai-diff-preview`, `ai-slash-menu`, `ai-context-menu`,
`ai-focus-resize`, `ai-model-picker`, and `ai-rich-transcript` cover inline
ghost text, streaming chat, a permission card, multi-file diff preview, slash
autocomplete, panel context menus, the focus-mode panel inset, the searchable
model chooser, rich Markdown/ANSI code/diff transcript formatting, and selected
transcript text (92 total visual states, including #679 interaction states, #677 `component-states`, #624 top-bar states, the #629 glass/fallback/liquid/skin-dpi states, the update notice,
`ai-resume-chooser`, `ai-transcript-selection`, and
`ai-transcript-selection-light`). Rich bold spans use the
bundled JetBrains Mono Bold face instead of a drawn offset copy. The
deterministic fake ACP reply also includes Markdown and SGR output.

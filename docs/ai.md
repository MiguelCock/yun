# AI core and ACP agents

Yun's AI foundation lives in `src/ai/` (`module yun::ai`). It provides provider/model
metadata, normalized message and streaming-event types, bounds, secret redaction,
and a stdio Agent Client Protocol (ACP) client for external coding agents. This
slice is standalone: the editor UI, settings/config wiring, inline completion, and
chat panel are follow-ups under #547 and #548.

There is no HTTP or TLS transport in this slice. The repository has no TLS/HTTP
stdlib dependency, so model-provider HTTP/SSE calls are intentionally deferred;
the core types and provider registry are ready for them.

## Architecture

| file | responsibility |
| --- | --- |
| `src/ai/types.c3` | Capability flags, provider/model/agent/storage types, messages/context, normalized events/usage/errors, cancellation generations, default limits. |
| `src/ai/registry.c3` | Default providers, models, and ACP agent profiles; lookups; command splitting; PATH-based executable detection. |
| `src/ai/redact.c3` | Secret redaction for logs, error messages, stderr, and emitted agent-authored event fields. |
| `src/ai/queue.c3` | Bounded event queue with drop accounting. |
| `src/ai/acp_frame.c3` | ACP stdio framing (newline-delimited JSON), UTF-8 validation, size limits. |
| `src/ai/acp_protocol.c3` | JSON-RPC builders, initialize capabilities, session/prompt/cancel params, result parsing. |
| `src/ai/acp_permissions.c3` | Permission request parsing/classification, pending permission and tool-call cache client helpers. |
| `src/ai/acp_updates.c3` | `session/update` streaming event normalization. |
| `src/ai/acp_client.c3` | `AcpClient` state and lifecycle: init, start/attach, stop/shutdown, restart, generators. |
| `src/ai/acp_requests.c3` | Outgoing request/response helpers and session/prompt/cancel calls. |
| `src/ai/acp_process.c3` | Process transport, reader/stderr threads, bounded channel plumbing. |
| `src/ai/acp_handle.c3` | Incoming JSON-RPC dispatch: responses, notifications, agent requests, permissions. |
| `src/ai/acp_runtime.c3` | Pump loop, timeouts, transport-loss detection, restart backoff, event access. |

Owned strings carry explicit `Allocator` parameters on allocation and cleanup.
The ACP client owns its strings, events, pending requests, permissions, and tool
cache; `AcpClient.destroy()` releases them and joins worker threads.

## Core API

- Capabilities: `AiCapabilities` (`chat`, `inline_completion`, `tools`,
  `streaming`), `AiCapabilities.has(AiCapability)`.
- Providers and models: `AiProviderInfo` (id, kind, capabilities, endpoint,
  `secret_env` name only, default model, requires-secret flag), `AiModelInfo`,
  `AiAgentProfile`, and `AiRegistry` with `register_defaults`, `add_*`,
  `find_*`, and `resolve_agent_command`.
- Storage/config types: `AiSettings` (disabled by default, provider/model/agent
  ids, command/endpoint/secret-env/workspace settings), `AiStoredSession`
  metadata. No config parser or file I/O is wired yet.
- Messages/context: `AiMessage` (`AiRole`), `AiContextItem` (`AiContextKind`),
  with explicit copy/destroy helpers.
- Normalized results: `AiUsage` (tokens, context use, cost amount/currency),
  `AiError` (`AiErrorKind`, JSON-RPC code, retryable flag, redacted message),
  `AiEvent` (`INITIALIZED`, `SESSION_READY`, text/thought/user deltas, tool call
  and update with optional `has_diff`/`diff_path`/`diff_old_text`/`diff_new_text`,
  `PLAN`, `USAGE`, `PERMISSION_REQUEST`, `PROMPT_DONE`, `ERROR`).
- Cancellation and queues: `AiCancellation` generations, `AiRequestRef`,
  `AiLimits` bounds, and `AiEventQueue`.
- Secret redaction: `ai_redact_text` and `ai_redact_with_secrets` mask common
  bearer/API-key patterns (`sk-`, `ghp_`, `github_pat_`, `xox*`, AWS/GCP key
  prefixes, `Bearer`/`Basic` tokens, sensitive `key=value`/header forms, and
  explicit secret values) with `[REDACTED]`. `AiError.set` redacts messages;
  emitted event text, plan text, tool titles/paths/commands/diff text, permission
  display fields, `last_error`, and stderr lines also pass through redaction.
  Opaque protocol identifiers (session/tool-call/option ids) are preserved so
  responses can still be correlated.

### Limits

Defaults in `ai_default_limits()`; all are configurable through
`AcpClient.set_limits`. Worker threads read synchronized limit snapshots, so
limits can be updated safely while a process/transport is running. Queue
capacities (`inbound_capacity`, `stderr_capacity`) are fixed when channels are
created by `start_threads()` on `start()`/restart; changes to them take effect on
the next start/restart, while message/pending/timeout/event bounds apply
immediately:

| limit | default |
| --- | --- |
| `max_message_bytes` | 4 MiB per ACP line/frame |
| `inbound_capacity` | 128 inbound messages |
| `event_capacity` | 1024 queued events |
| `max_pending_requests` | 128 outgoing requests |
| `max_pending_permissions` | 64 pending permission requests |
| `max_stderr_line_bytes` | 4096 bytes per stderr line |
| `stderr_capacity` | 64 queued stderr lines |
| `request_timeout_ms` | 120000; `0` disables timeouts |
| `max_restart_failures` | 5 initialize/spawn failures before stopping |

Exceeding a message size drops the line and reports an error event; the client
never buffers an unbounded partial line. The event queue drops new events when
full and increments `dropped_events()`. The tool-call cache is bounded to 128
entries. Pending permission overflow responds with `cancelled` immediately and
emits a limit error event.

## ACP support

The client targets **ACP protocol version 1** and speaks JSON-RPC 2.0 over stdio
using **newline-delimited JSON** (one compact JSON-RPC message per line, UTF-8,
no Content-Length headers, no batches). It validates each line's UTF-8 and size
before parsing. Incoming requests may use integer or string JSON-RPC ids; our
outgoing requests use integers. Children are spawned without a shell with
`stdin`/`stdout`/`stderr` captured. The ACP session `cwd` is passed in
`session/new` and `session/load`; it must be an absolute path.

### Supported subset

Client to agent:

- `initialize` with `protocolVersion: 1`, `clientInfo` (`Yun` + version), and
  `clientCapabilities` advertising `fs.readTextFile: false`,
  `fs.writeTextFile: false`, and `terminal: false`. The client does not serve
  agent file-system or terminal methods in this slice. Agents that need file or
  terminal work use their own tools and request permission.
- `session/new` with `cwd` and an empty `mcpServers` list.
- `session/load` only when the agent advertises `agentCapabilities.loadSession`;
  otherwise it fails locally with an `UNSUPPORTED` error event and sends no
  request. Replayed `session/update` notifications are emitted before
  `SESSION_READY`.
- `session/prompt` with text content blocks plus optional context blocks
  (`resource` when `embeddedContext` is advertised for file items with content,
  `resource_link` for file paths otherwise, and text blocks for non-file
  context).
- `session/cancel` notification for the active session. `cancel()` also
  auto-responds `cancelled` to all pending permission requests and increments the
  cancel generation. A prompt completion also cancels any lingering permission
  requests.

Agent to client:

- `session/update` notifications for text/thought/user chunks
  (`agent_message_chunk`, `agent_thought_chunk`, `user_message_chunk` with text
  content; non-text content blocks are ignored), `tool_call` and
  `tool_call_update` (id, title, kind, status, path, command, content text, and
  the first diff entry's path/oldText/newText captured into
  `has_diff`/`diff_path`/`diff_old_text`/`diff_new_text`), `plan` (entries
  normalized to `[status] content` lines), and `usage_update` (`used`, `size`,
  optional `cost.amount`/`currency`). Agent-authored event strings (deltas,
  plan text, tool titles/paths/commands/diff text, and permission display fields)
  are redacted before queueing; unknown update variants are ignored and counted.
- `session/request_permission`: parsed into `AcpPermissionRequest` with tool call
  id/title/kind/name, locations (bounded), raw input path/command extraction,
  diff content, options, and a normalized classification (`read_file`,
  `write_file`, `delete_file`, `move_file`, `execute_command`, `search`, `fetch`,
  `think`, `other`). Missing tool-call metadata is enriched from a bounded
  tool-call cache. Permission handling is either a synchronous
  `AcpPermissionHandler` callback returning a selected option (validated against
  the advertised options; invalid selections fail closed to `cancelled`) or, when
  no handler is set, an event queued for the host, which must call
  `respond_permission`/`respond_permission_number`. Requests are never
  auto-approved.
- Unsupported agent requests (for example `fs/read_text_file`, `fs/write_text_file`,
  `terminal/*`, or `elicitation/create`) receive JSON-RPC `-32601 Method not
  found`. Malformed permission requests receive `-32602 Invalid params`.

Agent capabilities parsed from `initialize`: `loadSession`, prompt capabilities
(`image`, `audio`, `embeddedContext`), MCP capabilities, session capabilities
(`resume`, `close`, `list`, `delete`), agent info, and auth method count. A
protocol version other than `1` is rejected with a clear error event and does not
auto-restart. Authentication flows are not implemented; `-32000` errors are
surfaced as `AUTH` errors without retry loops.

### Lifecycle, cancellation, restart

`AcpClient` exposes `start()` for a spawned process and `attach(transport)` for
an injected `AiTransport` (used by deterministic tests and custom transports).
Callers drive progress with `pump(now_ms)` and consume events with
`take_event(&event)`. Tests drive `handle_line` directly for deterministic
protocol coverage. `stop()`/`shutdown()` terminate and reap the child, close
channels, join threads, invoke the transport close callback (for both spawned
and attached transports), clear pending state, and increment the generation;
stale responses from older generations are ignored.

On process exit/EOF or transport failure the client marks `ERROR`, fails pending
requests with `TRANSPORT` error events, clears session/capability state, and
fails closed. With `auto_restart` enabled (default), retries use exponential
backoff from 1000 ms up to 8000 ms, up to 5 failed initialize/spawn attempts,
then stop. Restart clears session state and re-runs `initialize` under a new
generation; the host can then create or load a session. Request timeouts are
checked in `pump(now_ms)` and emit a `TIMEOUT` error event; a timed-out prompt
also sends `session/cancel` and cancels pending permissions. ACP defines no
shutdown RPC method: stopping is terminate/close-stdin based, as in the protocol
stdio guidance.

### Default agent commands

Built-in `AiRegistry` agent profiles are best-effort defaults verified against the
ACP agent directory/documentation at the time of implementation. Flags and
package names can change between CLI releases; install and update these tools
yourself (Yun does not bundle agents). The registry only checks whether the
command executable exists on `PATH`; it does not shell out just to probe flags.
Spawn or initialize failures are reported clearly in `last_error` and as error
events.

| id | agent | default command |
| --- | --- | --- |
| `opencode` | OpenCode | `opencode acp` |
| `copilot` | GitHub Copilot CLI | `copilot --acp --stdio` |
| `claude` | Claude Code via the Claude Agent SDK ACP adapter | `claude-agent-acp` |
| `codex` | Codex CLI via the `codex-acp` adapter | `codex-acp` |
| `gemini` | Gemini CLI | `gemini --acp` |
| `custom` | Generic configurable ACP agent | empty; caller supplies an override |

Notes:

- The ACP directory currently documents Copilot as `copilot --acp --stdio`;
  earlier notes mentioned `copilot --acp`. Override the command if your installed
  version differs.
- The Claude and Codex adapters are separate ACP adapters
  (`@agentclientprotocol/claude-agent-acp` / `claude-agent-acp` and
  `@agentclientprotocol/codex-acp` / `codex-acp`). If they are not installed
  globally, configure an override (for example an `npx` invocation) for the
  generic command path.
- `AiRegistry.resolve_agent_command` applies an explicit command override before
  the profile default and returns false when neither exists. `agent_available`
  reports PATH presence only.
- No reverse-engineered private agent APIs or undocumented flags are used.

Built-in model provider metadata covers `anthropic`, `openai`, `gemini`, and
`openai-compatible` (local Ollama/LM Studio/vLLM), each with capability flags,
default endpoint, and `secret_env` environment variable name. Model entries are
registered by callers via `AiRegistry.add_model`; the built-in list is empty to
avoid pinning model names that change frequently.

## Security, trust, and privacy

- **AI is off by default** in `AiSettings`; explicit settings/config wiring in
  #547/#548 must preserve that default and avoid startup cost when disabled.
- **Secrets**: only environment variable names are stored in registry/settings
  types (`secret_env`), never secret values. Errors, `last_error`, stderr lines,
  and agent-authored emitted event fields (message/thought/user deltas, plan
  text, tool titles/paths/commands/diff text, and permission titles/commands/
  paths/diff text/option names) pass through redaction before storage or
  queueing; opaque protocol IDs remain available for correlation. The client
  does not log protocol traffic or agent output by default.
- **Trust model**: ACP agents are external processes running with the user's OS
  permissions; the client does not sandbox them. ACP permission requests are
  advisory and the agent is responsible for honoring the user's decision. The
  client never auto-approves; without a handler, permission requests become
  explicit events; callback selections are validated against offered options and
  fail closed otherwise. Pending permissions are cancelled on prompt
  cancellation/completion or limit overflow.
- **No client-side fs/terminal authority**: this slice advertises neither `fs`
  nor `terminal` capabilities, so agents cannot use the client to read/write
  files or execute commands through ACP methods; it answers those unsupported
  requests with `-32601`.
- **Untrusted agent content**: messages, tool titles, paths, commands, plans,
  notices, and Markdown from agents must be treated as untrusted by UI code
  (#548): sanitize/disable raw HTML and scripts, avoid automatic link/remote
  resource activation, reveal bidirectionally-hidden characters, and neutralize
  terminal control sequences before display. None of that content is executed by
  the client in this slice.
- **Project trust (wiring requirement)**: when config/settings land, project
  config must not override executable paths/commands, endpoints, secret
  environment names, or auto-approval of writes/commands; those belong to global
  user settings. Permission policy remains user-controlled and default-deny.
  This rule is documented here and not yet enforced in config parsing because
  config wiring is out of scope for #546.
- **Workspace scope**: `cwd` is validated as absolute and passed per session;
  additional workspace directories are not supported in this slice. Agents can
  still access anything their OS permissions allow—only the client's own
  fs/terminal authority is bounded.

## Scope and follow-ups

Not implemented in #546:

- Inline completion/chat panel UI, settings/config parsing, keybindings,
  commands, and app-shell wiring (#547/#548).
- HTTP/SSE model provider transport, streaming retry/timeout handling for HTTP,
  and provider API calls (blocked on HTTP/TLS support).
- ACP client `fs/*` and `terminal/*` methods, MCP server configuration,
  elicitation, authentication flows, and session list/delete.
- ACP protocol v2 (preview) and session persistence storage I/O.
- Visual states/input scripts (no UI changes yet).

Next wiring expected from #547/#548: global settings keys and UI (disabled by
default), project-scope trust validation, provider HTTP transport and model
selection, inline completion request/cancel generations, chat panel consuming
`AcpClient` events and rendering permission cards, shared diff/edit/undo
transaction, Markdown/terminal-sanitized rendering, and app frame updates that
call `pump` only when AI is enabled.

## Tests

- `test/ai_test.c3`: core types, registry defaults/lookups/command splitting/PATH
  detection, redaction patterns, bounded queue, ACP framing/UTF-8/oversized
  frames, protocol builders/parsers, permission parsing/classification, and
  `session/update` normalization.
- `test/ai_acp_test.c3`: deterministic fake-transport client tests for initialize,
  sessions, load/replay and load-result validation, prompt streaming, tool calls/
  cache/diff capture, permission callback and event modes (including option-id
  validation), cancel, malformed/oversized input, message/pending/event/
  permission limits, timeouts, agent/event error redaction, write-failure cleanup,
  transport close callbacks, EOF/transport loss, restart backoff, synchronized
  limit updates, and threaded fake inbound framing. POSIX `sh` helper process
  tests exercise real spawn/stdio/stderr redaction, child reaping (waitpid
  ECHILD check), and are explicitly skipped on Windows with a reported reason.
  All tests run without network or real agents.

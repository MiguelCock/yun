# AI core, inline completion, panel, settings, runtime service, and ACP agents

Yun's AI support lives in `src/ai/` (`module yun::ai`) plus app-side inline
orchestration in `src/app/ai_inline*.c3` and the panel in
`src/app/ai_panel*.c3` (`module yun`). It provides provider/model metadata,
normalized message and streaming-event types, bounds, secret redaction,
a bounded event queue, a stdio Agent Client Protocol (ACP) client for external
coding agents, and an HTTP/SSE model-provider transport with adapters for
Anthropic, OpenAI, OpenAI-compatible local endpoints, and Google Gemini. Real
HTTPS/TLS is delegated to the system `curl` executable; the repository does not
link an HTTP or TLS library.

The shared foundation also includes the global-only AI settings/config section
(disabled by default), resolved runtime configuration, a lazy runtime service,
command IDs/handlers, inline completion ghost text (#547), and the docked
agent/chat panel with sessions, streaming transcript, context chips, explicit
ACP permission cards (#548), quick actions, and safe diff preview/apply/reject/
undo (#548). #580 adds a compact panel layout with Agent/Model/Variant selectors,
ACP `configOptions` model/variant/mode parsing and `session/set_config_option`,
`available_commands_update` slash autocomplete for built-ins and ACP commands,
right-click/context menus (session tabs, transcript, prompt, selector choosers),
and focus-mode right-side panel inset resizing. #588 makes ACP agents (OpenCode
first) the primary flow: new-thread chooser, eager ACP session startup that
populates model/mode/effort controls before the first prompt, `/mode`, grouped
settings (Agent (ACP), Built-in model (optional), Inline completion and limits,
Context and permissions), missing-command/auth/ACP error hints, and an increased
config-option value cap so OpenCode's full 96-model list (including OpenCode Go)
is retained. #592 makes selector clicks open list choosers and makes the model
chooser searchable over advertised allowed models with friendly current names.
#591 renders the panel transcript as safe rich text: Markdown headings, bold,
italic, inline code, lists, blockquotes, rules, safe inert links, fenced code
blocks highlighted with the existing syntax roles, colored diff blocks, and
validated ANSI SGR colors/attributes parsed from tool/agent output, with plain
copy output and bounded styled wrapping. No AI network request or agent process
runs at startup or while AI is disabled.

## Architecture

| file | responsibility |
| --- | --- |
| `src/ai/types.c3` | Default limits, string/case helpers, capability flags, provider/model/agent/storage types, settings, messages, and context items. |
| `src/ai/events.c3` | Normalized events, usage, errors, cancellation generations, and request references. |
| `src/ai/registry.c3` | Default providers, models, and ACP agent profiles; lookups; command splitting; PATH-based executable detection. |
| `src/ai/redact.c3` | Secret redaction for logs, error messages, stderr, and emitted model/agent event fields. |
| `src/ai/queue.c3` | Bounded event queue with terminal-event priority (newest DONE/ERROR retained within capacity), overflow/drop accounting, and targeted error-event removal. |
| `src/ai/http.c3` | HTTP request/response/transport types, URL/header/request validation, header parsing, status/error/retryable classification, explicit retry policy/state, and secret-aware redaction helper. |
| `src/ai/http_sse.c3` | Bounded SSE line/event parser with split UTF-8/CRLF support, multi-line data accumulation, comments, malformed/oversized accounting, and EOF flushing. |
| `src/ai/http_request.c3` | Provider request orchestration: input validation, provider/model capability checks, call-time secret environment lookup, endpoint/body dispatch, timeout and auth header assembly. |
| `src/ai/http_request_prompt.c3` | Provider request input model plus system/context prompt serialization for request messages. |
| `src/ai/http_request_body.c3` | Provider endpoint normalization/URL encoding and Anthropic, OpenAI/OpenAI-compatible, and Gemini JSON request body builders. |
| `src/ai/http_stream_state.c3` | Provider stream state (`AiProviderStreamState`): lifecycle, stop reason, usage/cost parsing and emission, text/error event helpers. |
| `src/ai/http_stream_parse.c3` | Provider SSE/JSON stream normalizers into `AiEvent`/`AiUsage`/`AiError` (Anthropic, OpenAI/OpenAI-compatible, and Gemini parsing, `[DONE]`, UTF-8/JSON validation, provider errors, EOF/finish handling). |
| `src/ai/http_error.c3` | HTTP error-status and provider error-object classification/redaction, including malformed error bodies. |
| `src/ai/http_curl_config.c3` | Curl config/argv construction, config value quoting/validation, strict 0600 POSIX temp file creation/writing, and idempotent temp removal. |
| `src/ai/http_curl.c3` | Curl transport model/API: `AiCurlTransport` state/configuration, limits/executable setup, output read, liveness, cancel/stop/restart/destroy, and `AiHttpTransport` callbacks. |
| `src/ai/http_curl_state.c3` | Curl secret capture/redaction, error set/clear, temp-file clearing, and bounded stderr line accumulation. |
| `src/ai/http_curl_process.c3` | Curl process transport: shell-free spawn, reader threads, bounded streamed stdout/stderr capture, cancellation/termination/reaping, and temp cleanup. |
| `src/ai/http_client_model.c3` | `AiHttpClient` model: pump constants, status enum, state/configuration fields, initialization, transport/limits/retry configuration, redaction helpers, and active-request cleanup. |
| `src/ai/http_client_events.c3` | `AiHttpClient` event/stream consumption: error and stream event emission, provider/SSE event consumption, response header/body parsing, EOF handling, and bounded event queue accessors. |
| `src/ai/http_client_request.c3` | `AiHttpClient` request lifecycle: provider request start/validation, streaming pump, request timeout, cancellation/stop/shutdown/destroy lifecycle. |
| `src/ai/config.c3` | `AiRuntimeConfig`: resolves effective settings and registry metadata with owned strings, call-time secret env lookup, validation errors, context/privacy and permission flags, and curl/agent availability helpers. |
| `src/ai/service.c3` | `AiService`: lazy shared runtime state and lifecycle, settings application, HTTP transport/request/pump/event/cancel/stop APIs, and accessors. |
| `src/ai/service_acp.c3` | `AiService` ACP methods: agent client setup, attach/start/restart, session/prompt/config-option requests, permission responses, and ACP cancel/event/client accessors. |
| `src/ai/ai_panel_model.c3` | AI panel limits/constants, panel/session/entry/chip/permission models, safe redacted/truncated copy helpers, entry byte accounting, entry/chip/session initialization/destruction (including config options/available commands state). |
| `src/ai/ai_panel_lifecycle.c3` | Panel initialization/destruction, open/close/toggle/focus, popup and inline rename state, session lookup/metadata/creation/selection/cycling/removal, chooser-filter and rename text editing. |
| `src/ai/ai_panel_transcript.c3` | Transcript clearing, bounded rich entry storage, ANSI-stripped plain transcript copy, clipboard, status/error entries and agent hints, session active-work queries. |
| `src/ai/ai_panel_session.c3` | Session history, raw response/delta streaming, streaming entry finalization, and context-chip/diff-proposal storage. |
| `src/ai/ai_panel_session_tools.c3` | Tool entry lookup/correlation keys, bounded candidate field capture, and tool event entry insert/replace/eviction. |
| `src/ai/ai_panel_session_usage.c3` | Session usage capture, presence checks, and compact token/context/cost/duration usage formatting. |
| `src/ai/ai_panel_prompt.c3` | Prompt editing helpers: UTF-8 caret/selection, bounded range replacement, backspace/delete, line/caret movement, history navigation. |
| `src/ai/ai_panel_prompt_insert.c3` | Prompt text/codepoint insertion: newline, tab, typed input, and paste sanitization stripping CSI/OSC/DCS/APC/PM/SOS terminal sequences, controls, and bidi/hidden code points. |
| `src/ai/ai_panel_permissions.c3` | Permission option mapping, in-memory session rules, pending queue add/remove/clear, permission response/shortcuts, permission event queue/fail-closed handling. |
| `src/ai/ai_panel_events.c3` | Panel event matching/routing (`handle_event`) for HTTP/ACP events, session/config request lookup, config option/available command dispatch, session-ready/error handling, and tool/plan/usage updates. |
| `src/ai/ai_panel_agent.c3` | ACP agent prompt/session lifecycle: immediate prompt send, session create/load startup, explicit resume-only `session/load` flow with unsupported-capability rejection, initialize completion advancing pending prompts/resume, and validated agent prompt/resume start. |
| `src/ai/ai_panel_runtime.c3` | Panel runtime/session actions: service reconciliation, HTTP drop cancellation, idle/active event pumps, session stop-state reset, proposal/session delete/cancel/stop-all cleanup, and proposal-ready flags. |
| `src/ai/ai_panel_persist_model.c3` | Versioned `.yun/ai-sessions.json` schema structs/constants and persisted caps. |
| `src/ai/ai_panel_persist_build.c3` | Bounded/redacted persisted-state snapshot builder (metadata, transcripts, history, chips, config options, safe proposal metadata). |
| `src/ai/ai_panel_persist_restore.c3` | Restore/clear logic enforcing session/entry/transcript/history caps, sanitizing untrusted file contents, interrupted/missing-agent states, and proposal metadata notes. |
| `src/ai/ai_panel_persist_io.c3` | Atomic project session-file save/load, corrupt/version/oversized fallback, and on-disk size pruning. |
| `src/ai/ai_session_catalog.c3` | Bounded/redacted global recent-session metadata catalog in the OS config directory (`yun/ai-sessions-catalog.json`), atomic-style JSON round-trip, sorting/pruning, lookup, upsert/remove. |
| `src/ai/ai_panel_diff_model.c3` | Proposal/diff models, constants, lifecycle helpers, and safe path validation. |
| `src/ai/ai_panel_diff_patch.c3` | Unified patch hunk parsing and application verification. |
| `src/ai/ai_panel_diff.c3` | Line splitting/joining helpers, old/new edit application, LCS line diff computation, draft application, and proposal file construction. |
| `src/ai/ai_panel_proposal_json.c3` | JSON proposal helpers and parsers for edit items, file entries, and object/array roots. |
| `src/ai/ai_panel_proposal_parse.c3` | Deterministic fenced code block scanner and top-level AI response proposal parser for JSON/diff/full-file blocks. |
| `src/ai/ai_panel_proposal_patch.c3` | Multi-file unified diff patch splitter and hunk validation. |
| `src/ai/ai_panel_sanitize.c3` | Public untrusted-output sanitizers: plain display (strips ANSI/OSC/controls, HTML/script/style, dangerous links, bidi/hidden controls, caps lines), rich display (preserves validated safe SGR and safe Markdown links), URL/link sanitization and line capping, ANSI stripping for plain copy, and control-only sanitizer for proposal parsing. |
| `src/ai/ai_panel_sanitize_ansi.c3` | Sanitizer limits/`AiSanitizer` escape state and `AiAnsiColor`/`AiAnsiStyle` types, plus ANSI SGR parameter validator/state parser (basic/256/truecolor fg/bg, bold, dim, underline, inverse, resets) and validated SGR sequence length scan. |
| `src/ai/ai_panel_sanitize_core.c3` | Core sanitizer helpers: UTF-8 decode/append, control/bidi checks, escape/HTML tag scanning, HTML/script/style stripping, plus shared core text pass and unsupported bundled-font glyph fallback (U+FFFD). |
| `src/ai/ai_panel_sanitize_stream.c3` | Stateful streaming sanitizer across escape/HTML/UTF-8 chunk boundaries (`AiSanitizer.feed_text`), buffering CSI parameters to preserve only validated safe SGR while terminating/dropping DCS/APC/PM/SOS/OSC/other CSI sequences. |
| `src/app/ai_panel.c3` | App orchestration: context building/privacy checks, event pump, close, panel toggle/new-session/stop/quick commands, visual reset. |
| `src/app/ai_panel_resume.c3` | ACP session resume by id/recent chooser, local/cross-project resolution, pending project-switch handoff, conflict/active checks, capability validation, connection status, and reuse of an already connected session. |
| `src/app/ai_panel_catalog.c3` | App catalog recording/query helpers (session metadata, other-project chooser entries), pending resume cancellation, and deferred project-switch open handoff. |
| `src/app/ai_panel_style.c3` | Panel appearance global style helpers for `panel_font_size`, `panel_opacity`, and `panel_width`, plus component-surface alpha helpers; panel backgrounds stay opaque. |
| `src/app/ai_panel_collapse.c3` | Collapsed activity summary hit-testing/toggle helpers for transcript entry headers. |
| `src/app/ai_panel_mode.c3` | Rebindable `AI_CYCLE_MODE` ACP mode cycling through advertised `mode` values (`session/set_config_option`). |
| `src/app/ai_panel_proposals.c3` | Proposal card resolution/build/process, shared card text replacement/apply/reject/undo transactions. |
| `src/app/ai_panel_submit.c3` | Model/ACP text submission, prompt input send, quick prompt construction/action, retry last. |
| `src/app/ai_panel_visual.c3` | Deterministic visual-suite scenario setup for the AI panel states (including the rich Markdown/ANSI/diff transcript state). |
| `src/app/ai_panel_persist.c3` | App project persistence orchestration: throttled dirty saves, project open restore, project switch save/detach, shutdown save, and Project Data reset clearing. |
| `src/app/ai_panel_input.c3` | Panel keyboard/mouse dispatch, modifier helpers, character drain, dock focus handling, permission shortcuts. |
| `src/app/ai_panel_prompt_input.c3` | Prompt editing helpers, prompt key handling, inline session rename key handling. |
| `src/app/ai_panel_context_menu.c3` | Clipboard helpers, prompt copy/paste, context-menu open/activate/key/mouse handling, right-click menu routing. |
| `src/app/ai_panel_slash.c3` | Slash command help, builtin execution, navigation/activation, slash popup mouse handling. |
| `src/app/ai_panel_chooser.c3` | Chooser navigation/activation/mouse handling, selector chooser opening. |
| `src/app/ai_panel_diff_input.c3` | Proposal focus/latest selection and diff preview keyboard shortcuts. |
| `src/app/ai_panel_chooser_actions.c3` | Selector changes, ACP model/mode/variant updates via `session/set_config_option`, agent session reset, and chooser open/apply actions. |
| `src/app/ai_panel_chooser_options.c3` | ACP config option lookup, built-in model readiness, and new-thread/agent/provider/model/config/context chooser option enumeration/filtering/current index. |
| `src/app/ai_panel_chips.c3` | Context chip add functions (file/selection/diagnostics/open). |
| `src/app/ai_panel_draw.c3` | Panel drawing: compact value-only selector text in the prompt footer, button/chip draw helpers, header/tabs/chips, main draw orchestration, screen hit test. |
| `src/app/ai_panel_draw_layout.c3` | Compact panel layout: width/height constants, `AiPanelLayout`/`AiLineSpan`/`AiDisplayLine` types, wrap/char-width helpers, panel rect/inset/status visibility, and full panel layout geometry. |
| `src/app/ai_panel_draw_geometry.c3` | Widget/popup geometry helpers: tab/chip/diff-file rects, context-menu rect/row, chooser visible rows/scroll/filter/rect/row, and slash popup/row rects. |
| `src/app/ai_panel_draw_popups.c3` | Slash builtin metadata/matching/visibility and context-menu menu spec/selection navigation. |
| `src/app/ai_panel_rich_model.c3` | Shared line sanitize/scroll helpers, rich transcript constants/types, builder init/free/owned text, ANSI palette/color resolution, and rich style construction. |
| `src/app/ai_panel_rich_flow.c3` | Rich transcript line/span flow: line flush/begin, spans/spacers/rules/bullets, tokenized word/character wrapping emission, ANSI escape skipping/plain-line preparation, and run scanning helpers. |
| `src/app/ai_panel_rich_markdown.c3` | Rich inline Markdown parser/emitter and block marker helpers (fenced code, headings, thematic breaks, blockquotes, list markers, trimming). |
| `src/app/ai_panel_rich_blocks.c3` | Rich code-block placement/emission with syntax highlighting and diff line styling, and the rich block text builder. |
| `src/app/ai_panel_rich_transcript.c3` | Rich entry/transcript assembly (roles, labels, attachments, diff lines, truncation marker), display-line cleanup, and wrapped plain display lines. |
| `src/app/ai_panel_selection.c3` | Transcript selection state/hash sync through the shared `yun::ui` selectable-text layout/hit-map/selection/copy primitive, pointer/keyboard updates, selected-text copy, and phrase-selection test helpers. |
| `src/app/ai_panel_view_body.c3` | Panel body surface, empty/disabled/setup hints, and transcript scrolling/rendering/scrollbar/selection highlight. |
| `src/app/ai_panel_view_approval.c3` | Permission approval card and proposal diff preview rendering/actions. |
| `src/app/ai_panel_view_prompt.c3` | Prompt wrapping/offset/hit-testing/selection/caret rendering and footer/status/button rendering. |
| `src/app/ai_panel_view_popups.c3` | Chooser title and chooser/context-menu/slash popup rendering plus popup draw dispatch. |
| `src/ai/acp_frame.c3` | ACP stdio framing (newline-delimited JSON), UTF-8 validation, size limits. |
| `src/ai/acp_jsonrpc.c3` | JSON-RPC id model, request/notification/result/error builders, and typed JSON object accessors. |
| `src/ai/acp_protocol.c3` | Initialize capabilities, session/prompt/cancel params, file URI/path helpers, result parsing, `session/set_config_option` params, and `availableCommands` parsing. |
| `src/ai/acp_config_options.c3` | Bounded `configOptions`/legacy `models` model, lifecycle, lookup, copy, and parsing, plus bounded/case-insensitive string helpers. |
| `src/ai/acp_permissions.c3` | Permission request types/lifecycle and classification/refresh helpers. |
| `src/ai/acp_permission_parse.c3` | Raw input extraction helpers, permission request parsing/cache merge/redaction, and outcome object. |
| `src/ai/acp_permission_client.c3` | Pending permission and tool-call cache client helpers. |
| `src/ai/acp_updates.c3` | `session/update` streaming event normalization including `config_option_update` and `available_commands_update`. |
| `src/ai/acp_client.c3` | `AcpClient` state: transport/status/permission/pending/tool-cache types, init, cleanup/event/error/limit/permission-handler helpers, destroy; stores bounded current config options and advertised commands. |
| `src/ai/acp_client_lifecycle.c3` | `AcpClient` lifecycle: initialize request, stop/shutdown, start/attach, restart, generators. |
| `src/ai/acp_requests.c3` | Outgoing request/response helpers, session/prompt/cancel calls, and `session/set_config_option` validation/request. |
| `src/ai/acp_process.c3` | ACP process transport, reader/stderr threads, bounded channel plumbing. |
| `src/ai/acp_handle.c3` | Incoming JSON-RPC dispatch: message parsing/dispatch, notifications (`config_option_update`, `available_commands_update`), agent requests, permissions. |
| `src/ai/acp_handle_response.c3` | Incoming JSON-RPC response handling (including session/new/load configOptions and set_config_option results). |
| `src/ai/acp_runtime.c3` | Pump loop, timeouts, transport-loss detection, restart backoff, event access. |
| `src/ai/inline.c3` | Inline completion constants, context/prompt models (`AiInlinePrompt`), and bounded deterministic prompt builder. |
| `src/ai/inline_context.c3` | Inline completion privacy/path skip rules, UTF-8-safe truncation, bounded append helpers, and open-file ordering/diagnostic formatting helpers. |
| `src/ai/inline_completion.c3` | Inline completion normalization, Markdown fence stripping, bounded size/line limits, status/error naming, and word-accept length helper. |
| `src/app/ai_inline.c3` | Inline completion app state/lifecycle (`AiInlineState`), target/config helpers, bounded stream/ghost text, ghost view/snapshot fields, reset, and safe error notifications. |
| `src/app/ai_inline_request.c3` | Inline completion context collection, prompt build start, request generations/validation, and explicit/command triggers. |
| `src/app/ai_inline_update.c3` | Inline completion streaming event pump (TEXT_DELTA/PROMPT_DONE/ERROR), tick/debounce handling, and edit/move observation after updates. |
| `src/app/ai_inline_actions.c3` | Inline accept/reject/word-accept commands and Tab/Esc/Ctrl+Right input routing, shared history/commit insertion, Vim Insert event path, and command-rebind handling. |
| `src/editor/inline.c3` | Ghost-text layout/origin geometry and clipped multi-line rendering in the editor text rect using the semantic `editor_ghost` theme token. |

Owned strings carry explicit `Allocator` parameters on allocation and cleanup.
The ACP client owns its strings, events, pending requests, permissions, and tool
cache; `AcpClient.destroy()` releases them and joins worker threads. `AiHttpClient`
owns its stream/SSE parser state, queued events, active secret copy, response
buffers, and error string; `AiHttpClient.destroy()` stops/closes the active
transport request and releases them. `AiCurlTransport` owns its process, reader
threads, bounded output queue, stderr tail, and temp file paths; its `destroy()`
stops/reaps and removes temp files.

## Core API

- Capabilities: `AiCapabilities` (`chat`, `inline_completion`, `tools`,
  `streaming`), `AiCapabilities.has(AiCapability)`.
- Providers and models: `AiProviderInfo` (id, kind, capabilities, endpoint,
  `secret_env` name only, default model, requires-secret flag), `AiModelInfo`,
  `AiAgentProfile`, and `AiRegistry` with `register_defaults`, `add_*`,
  `find_*`, and `resolve_agent_command`.
- Storage/config types: `AiSettings` (disabled by default, provider/model/agent
  ids, command/endpoint/secret-env/workspace settings), `AiStoredSession`
  metadata, and `AiRuntimeConfig` (`src/ai/config.c3`) resolving settings and
  registry metadata for #547/#548. Settings I/O goes through `yun::settings` and
  `yun::config` (global-only `ai` section).
- Messages/context: `AiMessage` (`AiRole`), `AiContextItem` (`AiContextKind`),
  with explicit copy/destroy helpers.
- Normalized results: `AiUsage` (tokens, context use, optional cost
  amount/currency), `AiError` (`AiErrorKind`, JSON-RPC/HTTP code, retryable flag,
  redacted message), `AiEvent` (`INITIALIZED`, `SESSION_READY` with optional
  parsed config options, text/thought/user deltas, tool call and update with
  optional `has_diff`/`diff_path`/`diff_old_text`/`diff_new_text`, `PLAN`,
  `USAGE`, `PERMISSION_REQUEST`, `PROMPT_DONE`, `ERROR`, `CONFIG_OPTIONS`, and
  `AVAILABLE_COMMANDS`).
- Cancellation and queues: `AiCancellation` generations, `AiRequestRef`,
  `AiLimits` bounds, and `AiEventQueue`.
- HTTP transport abstraction: `AiHttpTransport` callback table (`start`,
  `read`, `is_alive`, `cancel`, `close`, `last_error`, `last_error_kind`),
  `AiHttpIoStatus` (`DATA`, `WOULD_BLOCK`, `EOF`, `ERROR`, `CANCELLED`),
  `AiHttpRequest`/`AiHttpHeader`, `AiHttpResponseHead`, and request/header/URL
  validation helpers.
- Model requests: `AiProviderRequestInput` (registry, provider/model ids,
  endpoint/secret-env overrides, messages/context, required capability, output
  token/timeout hints), `ai_provider_build_request` (validates capability and
  serializes the provider payload, returning `AiHttpRequest` plus the transient
  secret for redaction/transport use), and `AiHttpClient` (`start_provider_request`,
  `pump`, `take_event`, `cancel`, `stop`/`shutdown`, `destroy`,
  `dropped_events`, `set_limits`, `set_transport`).
- Service/runtime API: `AiService` (`src/ai/service.c3`, `src/ai/service_acp.c3`) is the lazy shared
  controller used by the app shell and available to #547/#548; see
  [Settings, config, and project trust](#settings-config-and-project-trust-571),
  [Runtime configuration API](#runtime-configuration-api-571), and
  [Runtime service and app wiring](#runtime-service-and-app-wiring-571).
- Retry policy/state: `AiHttpRetryPolicy` and `AiHttpRetryState`
  (`record_failure`, `record_success`, `retry_ready`) plus client fields
  `retry_policy`/`retry_state` and `reset_retry`/`retry_allowed`/`retry_at_ms`.
  The client never retries on its own; it only classifies errors and records
  bounded backoff state for the host.
- Secret redaction: `ai_redact_text`, `ai_redact_with_secrets`, and
  `ai_http_redact_with_secret` mask common bearer/API-key patterns (`sk-`,
  `ghp_`, `github_pat_`, `xox*`, AWS/GCP key prefixes, `Bearer`/`Basic` tokens,
  sensitive `key=value`/header forms, and explicit secret values) with
  `[REDACTED]`. `AiError.set` redacts messages; HTTP error messages, emitted
  event text/thought/stop fields, `usage.cost_currency`, `last_error`, and curl
  stderr lines also pass through redaction with the active request secret.
  Provider/model/provider input identifiers are not logged. No token or
  request-config logging exists.

### Limits

Defaults in `ai_default_limits()`; ACP limits are configurable through
`AcpClient.set_limits`, HTTP limits through `AiHttpClient.set_limits` and
`AiCurlTransport.set_limits`. Worker threads read synchronized limit snapshots,
so limit updates are thread-safe. ACP queue capacities are fixed when channels
are created on start/restart, while ACP message/pending/timeout/event bounds are
read live. For HTTP, `set_limits` updates `event_capacity` immediately and
error-body/stderr caps use live snapshots, but the request body cap and SSE
line/event limits are captured when a request starts (the SSE parser is
initialized then), the request deadline is fixed at start, and each curl
stdout queue's capacity (`inbound_capacity`) is fixed when that request starts;
changing `max_message_bytes` or `request_timeout_ms` therefore affects
subsequent HTTP requests (curl stderr capture/stderr line caps continue to use
live snapshots).

| limit | default | use |
| --- | --- | --- |
| `max_message_bytes` | 4 MiB | ACP line/frame; HTTP request body cap, SSE line and SSE event data cap, HTTP error-body cap, and upper bound on curl stderr tail (also capped at 8 KiB). |
| `inbound_capacity` | 128 | ACP inbound messages; curl stdout chunk queue capacity (4 KiB chunks). |
| `event_capacity` | 1024 | Queued normalized `AiEvent`s; non-terminal overflow drops new events and increments `dropped_events()`; terminal events evict the oldest non-terminal slot (or oldest terminal when all queued events are terminal) so the queue stays bounded (HTTP surfaces overflow as a `LIMIT` error). |
| `max_pending_requests` | 128 | ACP pending outgoing requests. |
| `max_pending_permissions` | 64 | ACP pending permission requests. |
| `max_stderr_line_bytes` | 4096 | ACP stderr line cap; curl stderr line cap (longer lines are discarded, not buffered). |
| `stderr_capacity` | 64 | ACP stderr line queue; curl keeps a single bounded stderr tail instead (8 KiB max). |
| `request_timeout_ms` | 120000 | ACP handshake/control request timeout; HTTP total request deadline checked in `pump(now_ms)` (`0` disables HTTP timeout). |
| `acp_prompt_timeout_ms` | 0 | Optional ACP `session/prompt` inactivity timeout; `0` disables it so long-running agent work is not cut off. Inbound session updates and permission requests refresh an enabled prompt deadline. |
| `max_restart_failures` | 5 | ACP initialize/spawn failures before stopping. |

Additional HTTP bounds are constants: response header block 64 KiB and 256
header entries (`AI_HTTP_DEFAULT_MAX_HEADER_BYTES`/`AI_HTTP_MAX_HEADER_COUNT`),
HTTP error body 64 KiB, curl stderr tail 8 KiB, curl stdout read chunk 4 KiB, and
retry policy defaults (`AI_HTTP_DEFAULT_RETRY_MAX_ATTEMPTS = 3`,
`AI_HTTP_DEFAULT_RETRY_BASE_MS = 500`, `AI_HTTP_DEFAULT_RETRY_MAX_MS = 8000`).
ACP config options retain at most 32 options/256 values per option with id 128 B,
name 256 B, description 1024 B, category/type 64 B, value 512 B; available commands retain
at most 64 entries with name 128 B, description 1024 B, and input hint 512 B.
Panel transcripts keep up to 4000 displayed lines and 48,000 styled spans per
frame with pixel scrolling; fenced code blocks larger than 16 KiB/200 lines or
beyond 8 highlighted blocks per frame fall back to styled plain code. Clipboard
copies are bounded to 256 KiB; prompt edits/pastes are bounded to 16 KiB
(UTF-8-safe).

Exceeding a message/SSE line/event/header/error-body size or a malformed line
terminates the active HTTP request with a bounded `LIMIT`/`PROTOCOL` error
event rather than buffering without bound. The event queue bounds queued
non-terminal events and increments `dropped_events()` on overflow; terminal
`PROMPT_DONE`/`ERROR` events are prioritized (evicting the oldest non-terminal
slot, or the oldest queued terminal when all entries are terminal, so the queue
never exceeds `event_capacity`). HTTP queue overflow terminates the active HTTP
request with a `LIMIT` error instead of silently truncating or dropping the
terminal event.
The ACP tool-call cache is bounded to 128 entries. Pending permission overflow
responds with `cancelled` immediately and emits a limit error event.

## Model transport (HTTP/SSE)

`AiHttpTransport` abstracts a streaming request that returns raw HTTP response
bytes (status line, headers, and body) as chunks; `AiHttpClient` parses the
response head, then feeds `text/event-stream` body bytes to `AiSseParser` and
the selected provider stream adapter. A deterministic in-memory/scripted fake
transport is in `test/ai_http_fake.c3` for tests (chunks, terminal errors,
stall/timeout, cancellation, close, request recording). The real transport uses
the system `curl` process (`AiCurlTransport`).

### Provider matrix

Provider metadata comes from `AiRegistry` (`anthropic`, `openai`, `gemini`,
`openai-compatible`). `register_defaults` stores only default endpoints and
secret environment variable names. Capability checks require the requested
capability (`CHAT`, `INLINE_COMPLETION`, `TOOLS`, or `STREAMING`) and
`STREAMING` on both the provider and, when registered, the model entry.

| provider id | kind | default endpoint | resolved request URL | auth (secret env name) | streaming protocol |
| --- | --- | --- | --- | --- | --- |
| `anthropic` | `ANTHROPIC` | `https://api.anthropic.com` | base + `/v1/messages`; `/v1` -> `/v1/messages`; full `/v1/messages` preserved | `x-api-key` from `ANTHROPIC_API_KEY` (required), plus `anthropic-version: 2023-06-01` | Messages SSE: `content_block_delta` `text_delta` -> text, `thinking_delta` -> thought; `message_delta` stop/usage; `message_stop` -> done; `error` event/type errors. |
| `openai` | `OPENAI` | `https://api.openai.com/v1` | base + `/chat/completions`; `/v1` -> `/v1/chat/completions`; full `/chat/completions` preserved | `Authorization: Bearer <key>` from `OPENAI_API_KEY` (required) | Chat Completions SSE: `choices[].delta.content` -> text, `reasoning_content`/`reasoning` -> thought; `finish_reason`; `usage`; `[DONE]` -> done; error objects. |
| `openai-compatible` | `OPENAI_COMPATIBLE` | `http://127.0.0.1:11434/v1` | same normalization as OpenAI; a local base such as `http://localhost:1234` becomes `/v1/chat/completions` | optional `Authorization: Bearer <key>` from `OPENAI_COMPATIBLE_API_KEY`; when the env var is missing/empty the request is sent without auth for local Ollama/LM Studio/vLLM endpoints | Same OpenAI Chat Completions streaming protocol. |
| `gemini` | `GEMINI` | `https://generativelanguage.googleapis.com` | base + `/v1beta/models/<encoded model>:streamGenerateContent?alt=sse`; `/v1beta`, `/v1`, `/models`, and full `:streamGenerateContent` endpoints are normalized; `alt=sse` is added/preserved | `x-goog-api-key` from `GEMINI_API_KEY` (required) | `generateContent` SSE: `candidates[].content.parts[].text` -> text, `thought: true` -> thought; `finishReason` normalized (`STOP` -> `stop`, `MAX_TOKENS` -> `max_tokens`, etc.); `usageMetadata`; error objects. |

Headers on all model requests include `Content-Type: application/json` and
`Accept: text/event-stream`. Endpoint overrides in `AiProviderRequestInput`
replace the provider default and must be valid `http://` or `https://` URLs
without control characters, spaces, double quotes (`"`), or backslashes; invalid overrides
fail as `CONFIG` before transport start. Secret environment variables are read
with `env::get_var` at request-build time (never cached in registry/settings and
never passed to curl in argv); missing required credentials produce an explicit
non-retryable `CONFIG` error naming the environment variable. The returned
secret copy is kept only for the active request to redact event/error/stderr
text and is cleared on completion/cancel/stop/destroy.

### Message and context serialization

Request builders serialize `AiMessage[]` and `AiContextItem[]` into each
protocol's JSON shape:

- System messages and context items are combined into one system prompt:
  Anthropic top-level `system`, OpenAI/OpenAI-compatible leading `system`
  message, Gemini top-level `systemInstruction.parts[].text`.
- Non-system messages become Anthropic `messages` (`user`/`assistant`), OpenAI
  chat messages (`user`/`assistant`, optional `name`), or Gemini `contents`
  (`user`/`model`) with text parts. `AiRole.TOOL` is mapped to a user message in
  this slice (no provider tool-call schema is implemented yet).
- Context items format deterministically with headers:
  `File: <path> (lines a-b)`, `Selection: <path> (line n)`, `Diagnostics:`,
  `Open file: <path>`, and `Symbol: <path> (...)` followed by content when
  present, separated by blank lines.
- Anthropic always sends `max_tokens` (input override, then registered model max,
  else 4096). OpenAI sends `max_tokens` when an explicit/model limit exists and
  always sends `stream_options: {"include_usage": true}`. Gemini sends
  `generationConfig.maxOutputTokens` when a limit exists. `stream: true` is sent
  for Anthropic/OpenAI.

### Streaming normalization

`AiHttpClient.start_provider_request` returns an `AiRequestRef` (`id` and
cancellation `generation`); every emitted event carries that request id and
generation. `pump(now_ms)` drains the transport, parses the HTTP head (including
interim `1xx` blocks), accumulates bounded error bodies for non-2xx statuses,
feeds SSE events to `ai_provider_stream_parse`, and queues normalized events:

- Text/thought deltas become `TEXT_DELTA`/`THOUGHT_DELTA`.
- Usage becomes `USAGE` with `input_tokens`/`output_tokens`/total and optional
  cost. Cost is parsed independently from either the usage object/
  `usageMetadata` or the response root (`cost` object with `amount`/`currency`,
  or `cost_amount`/`cost_currency`); an empty or missing usage object does not
  suppress root cost fields, and a usage event is emitted when token fields or
  cost fields are present. `usage.cost_currency` is redacted like other provider
  strings before queueing. Standard provider APIs do not return cost.
- Completion becomes `PROMPT_DONE` with provider stop reason (`[DONE]` for
  OpenAI, `message_stop`/stop for Anthropic, `finishReason` for Gemini). An EOF
  with a recorded finish/stop reason completes; an empty stream or a truncated
  stream without a finish reason becomes a protocol error.
- API errors become `ERROR` events with `AiErrorKind`, retryable flag, and
  redacted message. Error bodies are parsed best-effort as provider JSON; if a
  non-empty body is malformed/non-UTF-8 the error message is
  `HTTP <status> error (malformed error response)` and the raw body is not
  emitted. Extracted messages are redacted/truncated.

### HTTP status/error classification

For HTTP error responses, the status-derived base is: `401`/`403` -> `AUTH`
non-retryable; `408`/`504` -> `TIMEOUT` retryable; `429` -> `LIMIT` retryable;
`425` -> `RPC` retryable; `400`/`405`/`406`/`409`/`410`/`413`/`414`/`415`/`422`
-> `PROTOCOL` non-retryable; `404` -> `UNSUPPORTED` non-retryable; other 3xx/4xx
-> `RPC` non-retryable; other `5xx` (including Anthropic 529 overloaded) -> `RPC`
retryable. Redirects are not followed (secrets are not forwarded to redirect
targets).

Parsed provider JSON error bodies (and stream error objects) refine that base
using type/status/code fields in this precedence order:

1. effective status `401`/`403` always stays `AUTH` non-retryable;
2. `insufficient_quota` -> `LIMIT` non-retryable;
3. authentication/permission types or `UNAUTHENTICATED`/`PERMISSION_DENIED` ->
   `AUTH` non-retryable;
4. rate-limit/`RESOURCE_EXHAUSTED` types -> `LIMIT` retryable;
5. `overloaded_error`/overloaded -> `RPC` retryable;
6. timeout/`DEADLINE_EXCEEDED` -> `TIMEOUT` retryable;
7. server/internal/service-unavailable types -> `RPC` retryable;
8. context-length/request-too-large -> `LIMIT` non-retryable;
9. invalid-request/invalid-argument/bad-request/failed-precondition ->
   `PROTOCOL` non-retryable;
10. not-found -> `UNSUPPORTED` non-retryable;
11. otherwise `429` -> `LIMIT` retryable; other statuses keep the base above.

Provider type fields therefore take precedence over the status-derived base:
for example `400` + `overloaded_error` is `RPC` retryable, while `500` +
`invalid_request_error` is `PROTOCOL` non-retryable; `425` with no refining
body error stays `RPC` retryable (`rpc_code` retains the HTTP status).
Malformed/non-UTF-8 error bodies keep the status-derived classification and
emit `HTTP <status> error (malformed error response)` without including the raw
body. A `429` with `insufficient_quota` is the non-retryable exception.

### Cancellation, timeouts, retries, cleanup

- `AiHttpClient` tracks one active request at a time with an `AiRequestRef` and
  an `AiCancellation` generation. Starting a new request aborts/closes the
  previous active request cleanly. `cancel()` increments the cancellation
  generation, invokes transport `cancel`/`close`, clears active state, sets
  status `CANCELLED`, and emits an `ERROR`/`CANCELLED` event for the cancelled
  request id with the new generation. Stale chunks/events from older
  generations are ignored and never parsed or queued.
- `pump` checks the request deadline before each read (and before processing
  buffered data), so an expired request emits `TIMEOUT` instead of completing a
  buffered response; each `pump` call is also bounded to
  `AI_HTTP_PUMP_MAX_CHUNKS` (256) chunks or `AI_HTTP_PUMP_MAX_BYTES` (1 MiB) so
  a continuously filled transport cannot monopolize the caller—remaining output
  is handled on later pumps. Timeout emits `TIMEOUT` (retryable),
  cancels/closes the transport, and cleans temporary files; transport
  loss/error emits `TRANSPORT` (retryable). Malformed headers, malformed
  SSE/JSON, oversized lines/events, and empty/truncated streams emit bounded
  `PROTOCOL`/`LIMIT` errors. `stop()`/`shutdown()` cancel and clean up without
  emitting a cancellation event; `destroy()` also frees owned strings, queues,
  mutexes, and parser state. `set_transport()` stops and cleans any active
  request (closing the old transport and returning status to `IDLE`) before
  swapping in the new transport; already queued events remain for the host.
- No hidden retries occur. Errors expose `error.retryable` and the client updates
  `AiHttpRetryState` (`failed_attempts`, `delay_ms`, `next_retry_at_ms`,
  `exhausted`, `retry_scheduled`) with exponential backoff capped at 8 s and at
  most 3 failed attempts (two scheduled retries). Hosts (#547/#548) decide
  whether/when to start a retry, must honor cancellation generations, and can
  call `reset_retry()`/`reset()` for a fresh request.

### Curl process transport: requirement, security, and temp handling

`AiCurlTransport` requires a `curl` executable on `PATH` (or an explicit
override via `set_executable`, used by tests with a fake script). If curl is
missing, `start_request` fails before writing temp files with a clear
non-retryable `CONFIG` error: `curl executable not found; install curl to enable
AI model HTTP requests`. HTTPS/TLS and proxy support come from the system curl
build; the repository links no HTTP/TLS dependency.

Security properties:

- **No shell**: curl is spawned with `process::spawn` and a fixed argv:
  `curl --disable --globoff --proto =http,https --silent --show-error
  --no-buffer --include --suppress-connect-headers --config <temp-config>`. No
  `sh`, no URL, headers, body, or secrets in argv; `--disable` ignores ambient
  `.curlrc`, and `--proto =http,https` restricts schemes.
- **Secrets only in the protected temp config (0600 POSIX, ACL-inherited Windows)**: URL, method, headers (including auth
  headers from the env var), timeouts, and `data-binary = "@<temp-body>"` are
  written to a unique curl config temp file. Request body (JSON/context) is
  written to a separate unique temp file. On POSIX both files are created with
  `open(O_CREAT|O_EXCL, 0600)` and `fchmod(0600)`; collisions retry a new
  candidate path. Temp filenames include the process id, an atomic counter,
  and a clock/secure-random entropy salt (using a fixed salt only in
  deterministic collision tests). On Windows files are created exclusively (`CreateFileW`
  `CREATE_NEW`) in the per-user temp directory and inherit that directory's
  ACLs; Windows has no POSIX 0600 mode and these files are not made read-only,
  so confidentiality relies on the user temp-directory ACL and prompt deletion.
  `ai_http_temp_remove` reports failure and retains the path when the file still
  exists; cleanup/stop retain failed paths and retry on later cleanup/stop/start
  (a failed stale-temp removal prevents starting another request), and
  `destroy` makes a final attempt before releasing path bookkeeping. Successful
  temp files are deleted promptly after the curl process is reaped (normal
  EOF/error, cancel, stop, destroy, or start failure) and records are reused
  across requests.
- **Validation/escaping**: URLs must be `http(s)` and reject CR/LF/controls,
  NUL, spaces, double quotes (`"`), and backslashes; header names/values reject
  CR/LF/NUL/control bytes. Request bodies reject only NUL: bodies are written
  verbatim to the temp body file referenced as `data-binary = "@<path>"`, never
  embedded in curl config/argv, so embedded newlines/tabs are safe. Curl config
  values escape `\` and `"` and reject control characters, so URL/header/
  body-path injection cannot break out of config quoting. Provider endpoints are
  normalized separately.
- **Bounded streaming capture**: curl stdout is read by a reader thread into a
  bounded channel of 4 KiB chunks (`inbound_capacity`), and stderr is captured
  line-by-line with a per-line cap (`max_stderr_line_bytes`) and a bounded tail
  (8 KiB or `max_message_bytes` if smaller) that never exceeds the cap even for
  a single longer line (it retains a UTF-8-safe suffix). Stderr lines are
  redacted with `ai_curl_redact`—pattern redaction via `ai_redact_text` plus the
  active request's captured auth-header secrets—before storage; client error
  messages redact again with the active request secret. Nothing is logged or
  written to disk by the transport.
- **Lifecycle/reaping**: `cancel()` terminates the child, waits/reaps it
  (`waitpid` `WNOHANG` polling on POSIX, process wait on Windows), joins both
  reader threads, drains/frees bounded queues, and removes temp files; `read`
  then returns `CANCELLED`. `stop()` is an idempotent reusable cleanup (returns
  `EOF` on subsequent reads); `restart(request)` stops and starts a new request;
  `destroy()` frees owned strings/queue/mutex. Normal EOF waits briefly for curl
  to exit, captures its exit code, reports curl failures (exit 28 -> `TIMEOUT`,
  other non-zero -> `TRANSPORT`) with bounded redacted stderr, and raises
  `ERROR` before cleanup.
- **No automatic redirects, no token logging**: `curl` does not follow redirects;
  provider scripts never print tokens, URLs with credentials, or config files.

## ACP support

The client targets **ACP protocol version 1** and speaks JSON-RPC 2.0 over stdio
using **newline-delimited JSON** (one compact JSON-RPC message per line, UTF-8,
no Content-Length headers, no batches). It validates each line's UTF-8 and size
before parsing. Incoming requests may use integer or string JSON-RPC ids; our
outgoing requests use integers. Children are spawned without a shell with
`stdin`/`stdout`/`stderr` captured. The ACP session `cwd` is passed in
`session/new` and `session/load`; it must be an absolute path.

`session/new` and `session/load` results may include ACP `configOptions`
(OpenCode 2 config options: e.g. `model` select with `currentValue`
`provider/model[/variant]`, `effort`/`thought_level` variants, and `mode`) plus
the optional legacy `models` (`currentModelId`/`availableModels`) field. Up to
32 options and 256 values per option are retained with bounded id/name/
description/category/type/value strings (enough for OpenCode 2.5's 96-model
model select including all OpenCode Go models); a legacy `models` field is mapped to a
synthetic `model` option when `configOptions` has no model option. Parsed
options are emitted on `SESSION_READY` and stored on `AcpClient`; updates copy
into the active client/session. Required configOption field values are passed
back to the agent as raw bounded strings (not display-sanitized), while the
panel sanitizes/redacts all display text and errors.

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
- `session/set_config_option` with `{sessionId, configId, value}` (validated
  non-empty session/config id and value; OpenCode 2 ACP has no `session/set_model`
  request, so advertised `configOptions` are preferred). The request is tracked
  per panel session; result `configOptions` (or an ack without them) emit
  `CONFIG_OPTIONS` events and errors route back to the requesting session with
  redacted messages.
- `session/prompt` with text content blocks plus optional context blocks
  (`resource` when `embeddedContext` is advertised for file items with content,
  `resource_link` for file paths otherwise, and text blocks for non-file
  context).
- `session/cancel` notification for the active session. `cancel()` also
  auto-responds `cancelled` to all pending permission requests and increments the
  cancel generation. Each `session/prompt` pending request records the prompt's
  session id; `PROMPT_DONE` and prompt error/malformed/timeout handling use that
  recorded id, and completion/error/timeout cancels pending permissions only for
  that prompt's session. `prompt_for_session` /
  `prompt_with_context_for_session` allow multiple ACP sessions to have
  concurrently pending prompts routed by their recorded session id; legacy
  `prompt`/`prompt_with_context` target the active `session_id`.

Agent to client:

- `session/update` notifications for text/thought/user chunks
  (`agent_message_chunk`, `agent_thought_chunk`, `user_message_chunk` with text
  content; non-text content blocks are ignored), `tool_call` and
  `tool_call_update` (id, title, kind, status, path, command, content text, and
  the first diff entry's path/oldText/newText captured into
  `has_diff`/`diff_path`/`diff_old_text`/`diff_new_text`), `plan` (entries
  normalized to `[status] content` lines), `usage_update` (`used`, `size`,
  optional `cost.amount`/`currency`), `config_option_update` (bounded
  `configOptions` select options; updates client and panel-session state even
  while idle while the panel is visible), and `available_commands_update`
  (bounded command names, descriptions, and `input.hint`; invalid/control/empty
  names are skipped). Agent-authored event strings (deltas, plan text, tool
  titles/paths/commands/diff text, permission display fields) are redacted
  before queueing or sanitized at display; unknown update variants are ignored
  and counted. Missing required `configOptions`/`availableCommands` arrays in
  those two update variants are reported as malformed/ignored protocol errors.
- `session/request_permission`: parsed into `AcpPermissionRequest` with tool call
  id/title/kind/name, locations (bounded), raw input path/command extraction,
  diff content, options, and a normalized classification (`read_file`,
  `write_file`, `delete_file`, `move_file`, `execute_command`, `search`, `fetch`,
  `think`, `other`). Missing tool-call metadata is enriched from a bounded
  tool-call cache that keeps separate redacted display fields and bounded raw
  pre-redaction metadata for permission rule-key computation; raw metadata is
  never emitted in events/display/errors and is freed with the cache. Permission
  handling is either a synchronous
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
also sends `session/cancel` for its recorded prompt session id and cancels
pending permissions only for that session. ACP defines no shutdown RPC method:
stopping is terminate/close-stdin based, as in the protocol stdio guidance.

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

## Settings, config, and project trust (#571)

AI settings live in the `ai` section of the global config
(`<OS config dir>/yun/config.json`) and under **Settings → Integrations → AI**
in groups `AI`, `Agent (ACP)`, `Built-in model (optional)`, `Inline completion
and limits`, `Context and permissions`, `Sessions`, and `Panel appearance`. They are disabled by
default and remain backward-compatible with configs that have no `ai` section.

| key | type | default | notes |
| --- | --- | --- | --- |
| `ai.enabled` | bool | `false` | Master switch; off by default. |
| `ai.provider` | enum | `"anthropic"` | `anthropic`, `openai`, `gemini`, `openai-compatible`. |
| `ai.model` | string | `""` | Provider model id; empty uses a registered provider default when available. |
| `ai.endpoint` | string | `""` | Endpoint override; empty uses the provider default. Global-only; description says project config cannot set it. |
| `ai.secret_env` | string | `""` | Environment variable **name** only, never the secret value; empty uses the provider default env name. Global-only. |
| `ai.agent` | enum | `"opencode"` | `opencode`, `copilot`, `claude`, `codex`, `gemini`, `custom`. |
| `ai.agent_command` | string | `""` | Command-line override for the ACP agent. Global-only. |
| `ai.inline_completion` | bool | `false` | Inline completion requests (explicit and automatic after edits) allowed when AI is enabled. |
| `ai.inline_debounce_ms` | int | `250` | 0–5000 ms delay before automatic requests after edits; `0` requests immediately (explicit trigger is always immediate). |
| `ai.inline_max_tokens` | int | `256` | 16–8192 inline token limit. |
| `ai.chat_max_tokens` | int | `4096` | 64–32768 chat/agent token limit. |
| `ai.context_open_files` | bool | `false` | Include other open/attached file contents. |
| `ai.context_diagnostics` | bool | `false` | Include language diagnostics. |
| `ai.context_imports` | bool | `false` | Include import relationships. |
| `ai.auto_approve_reads` | bool | `false` | Global-only auto-approval; off by default. |
| `ai.auto_approve_writes` | bool | `false` | Global-only auto-approval; off by default. |
| `ai.auto_approve_commands` | bool | `false` | Global-only auto-approval; off by default. |
| `ai.persist_sessions` | bool | `true` | Global-only; save sanitized panel sessions to `.yun/ai-sessions.json` per project and restore on reopen, and maintain the global recent-session metadata catalog. |
| `ai.panel_font_size` | int | `13` | Global-only; 9–20 base font size scaling panel transcript, controls, popups, and row geometry. |
| `ai.panel_opacity` | float | `0.92` | Global-only; 0.35–1.0 opacity applied to internal component/control fills and the transcript/diff response surface/backgrounds; outer panel/header/skin backgrounds stay opaque so the canvas is not revealed. |
| `ai.panel_width` | int | `392` | Global-only; 280–640 logical-pixel preferred dock width before screen limits. |

Trust and save rules:

- The **entire `ai` section is global-only**. Project config
  (`.yun/config.json`) entries under `ai` are ignored and produce the warning
  `Config "ai" is global-only; project values were ignored`. Project config
  cannot enable AI, set an endpoint/agent command/secret env name, or
  auto-approve reads/writes/commands.
- The settings layer (`Settings.set_*`, `Settings.clear`, `effective`, `source`)
  also refuses project-layer writes/reads for global-only settings, and project
  config serialization omits the `ai` section. The Settings panel always writes
  and resets AI rows in the global layer, even when the project scope button is
  active.
- **No API key values are stored or read from config.** There is no `api_key`
  setting; `ai.api_key`/`ai.key`/`ai.token`/`ai.secret` produce a clear warning
  that only `ai.secret_env` is allowed, without echoing the value. `secret_env`
  must be a valid environment variable identifier (letters, digits,
  underscores); a value such as `sk-...` is rejected with a warning and never
  stored. The Settings panel applies the same validation when editing
  `secret_env`.
- Global config round-trips preserve all AI settings. The default config and
  existing non-AI sections are unchanged.

## Runtime configuration API (#571)

`AiRuntimeConfig` (`src/ai/config.c3`) is the stable API for #547/#548:

- `AiRuntimeConfig.init(&self, Allocator)` / `destroy()` — owned strings are
  allocated with the explicit allocator and released cleanly.
- `AiRuntimeConfig.load(&self, settings::Settings* settings, AiRegistry* registry, AiError* out_error)`
  copies effective settings and resolves provider/model/agent metadata through
  `AiRegistry`. Empty endpoint/secret env/model fall back to provider defaults
  when present; agent command overrides use `resolve_agent_command`. It returns
  false and fills `out_error` for unknown provider/agent, invalid endpoint, or
  invalid `secret_env` shape; provider/model capability and missing-model checks
  are reported by `validate_provider`.
- Resolved fields include `enabled`, `provider_id`, `model_id`, `endpoint`,
  `secret_env`, `agent_id`, `agent_command`, override flags, provider kind/
  capabilities/requires-secret/display name/default model, model capabilities/
  context window/max output, agent display name, `inline_completion`,
  `inline_debounce_ms`, `inline_max_tokens`, `chat_max_tokens`,
  `context_open_files`, `context_diagnostics`, `context_imports`,
  `auto_approve_reads`, `auto_approve_writes`, and `auto_approve_commands`.
- `validate_provider(capability, out_error)` checks enabled state, provider/
  model/capability support, endpoint validity, and secret env name shape. It
  never reads the secret value.
- `validate_agent(require_available, out_error)` checks the agent id, resolved
  command, and optionally PATH availability; `agent_available()` reports PATH
  presence.
- `resolve_secret(allocator, &out_secret, out_error)` performs call-time env
  lookup of the effective `secret_env` name, returning an owned secret only on
  success. Missing required credentials report the variable name (never a
  value); optional OpenAI-compatible auth returns success with an empty secret.
- `ai_secret_lookup(allocator, env_name, &out_secret)` is the shared call-time
  env lookup helper (valid env names only), and `ai_curl_available()` reports
  whether `curl` is on PATH for HTTP transport. `AiService.curl_available()` is
  the service-level wrapper.
- `out_error` must be initialized (`AiError error = { };` or `error.init()`);
  config/host errors are allocated with the config or service allocator
  respectively and released with the matching allocator. Errors never include
  secret values.

## Runtime service and app wiring (#571)

`AiService` (`src/ai/service.c3`, `src/ai/service_acp.c3`) is the single lazy runtime owner shared by
#547/#548 and the app shell:

- Lifecycle: `init(allocator)` seeds zero state without allocating; `destroy()`
  is idempotent and releases config, registry, HTTP client/curl transport, ACP
  client/process/threads, workspace string, and error state. `apply_settings(settings, workspace_root)`
  consumes `ai` setting-change flags in both disabled and enabled paths: when
  disabled it releases runtime resources, clears pending AI changes, and returns
  without allocating; when enabled it lazily creates the registry (with
  defaults) and resolved config, and tears down active clients/config when
  settings or the workspace root change. Clients are never started at startup.
- No-work guarantee: with AI disabled, `init`, `apply_settings`, `needs_pump`,
  `pump`, `take_event`, `cancel`, and `stop` perform no allocations, and no
  HTTP/ACP/curl client, transport, thread, or process exists (explicit disabled
  request APIs may allocate a redacted error result). With AI enabled but before
  the first explicit request, only registry/config are allocated; no clients,
  transports, threads, or processes exist, and unchanged `apply_settings`,
  `needs_pump`, `pump`, and `take_event` are allocation-free. After an explicit
  request/start, client wrappers may remain initialized for reuse after `stop()`
  while active requests/processes/threads are stopped/closed; `needs_pump()` is
  false and `pump()`/`take_event()` do no work while disabled or idle, and
  `destroy()` releases everything. The app shell calls `s.ai.pump(...)` from
  `@workspace_update` only when `s.ai.needs_pump()` is true (`frame_now * 1000`
  ms).
- HTTP API: `set_http_transport(transport)` installs a caller-owned transport
  (for deterministic fakes/custom transports; returns false when disabled);
  otherwise the curl transport is initialized lazily on the first request.
  `start_http_request(messages, context, capability, max_tokens, now_ms, out_error)`
  validates the resolved provider and inline-completion toggle, fills provider/
  model/endpoint/secret env from config, applies `inline_max_tokens` or
  `chat_max_tokens` when `max_tokens == 0`, and starts the request. Validation
  failures fill `out_error`; client build/transport failures arrive on the
  event queue. `take_event`/`take_http_event`/`take_acp_event` drain events
  (HTTP first, then ACP); the caller owns and destroys each `AiEvent`.
  `cancel_http`/`cancel` cancel active requests; `stop` stops clients while
  keeping configuration.
- ACP API: `attach_acp(transport)` attaches a caller-owned fake/custom ACP
  transport without spawning; `start_acp(out_error)` explicitly validates and
  spawns the configured agent process; `restart_acp(out_error)` restarts it (or
  starts when no client exists), and for an attached transport does not require
  a non-empty agent command (custom/fake transports may supply none).
  `stop` stops the process/threads. `acp_create_session`, `acp_load_session`,
  `acp_prompt`, `acp_prompt_with_context`, `acp_prompt_for_session`,
  `acp_prompt_with_context_for_session`,
  `respond_permission(AcpRpcId rpc_id, option_id, cancelled)`
  (integer or string JSON-RPC ids, matching `AcpClient`), and
  `respond_permission_number(rpc_id, option_id, cancelled)` (numeric
  convenience) are thin wrappers. Invalid or unoffered options fail closed to
  `cancelled` via `AcpClient` validation. `runtime_config()`, `http_client()`,
  `acp_client()`, and `last_error()` return nullable pointers for children;
  `enabled()` reports the active switch. Counters (`http_requests_started`,
  `acp_start_attempts`, `config_resolve_count`) are exposed for tests/
  inspection.
- App shell wiring: `Shell.ai` owns `AiService`; `App.ai` is a stable pointer;
  `Shell.ai_inline`/`App.ai_inline` own the inline completion state;
  `main()` calls `s.ai.init(mem)`/`s.ai_inline.init(mem)` and
  `defer s.ai.destroy()`/`defer s.ai_inline.destroy()` in the LIFO cleanup
  chain; `apply_settings` passes `&s.ai` and the project root so settings
  changes apply live; `@frame_settings` runs the inline guard/pump tick and
  `@workspace_update` intercepts inline input before editor handling and pumps
  HTTP only when `needs_pump()` is true. For #548, `Shell.ai_panel`/`App.ai_panel`
  own the panel (initialized in `main`; defers are registered as
  `defer s.ai.destroy(); defer s.ai_panel.destroy(); defer s.ai_inline.destroy();`
  so LIFO destroys inline and panel before `ai`, and `apply_settings` receives
  `&s.ai_panel` to reconcile active sessions after service/client teardown);
  `@overlay_dispatch` pumps/drains panel events before input routing and focuses
  the panel while it is active, and `@draw_frame` draws inline ghost text
  through the editor draw path and the docked panel above canvas content.
  Settings/workspace teardown resets both inline and panel active request state
  through `config_resolve_count`/`runtime_epoch` reconciliation; disabled/idle
  paths remain lazy and allocation-free. When packing events into the shared
  queue, terminal DONE/ERROR events are retained over non-terminal events and
  overflow/dropped accounting is surfaced to both hosts.

## Inline completion (#547)

Inline completion shows model-suggested text as dim ghost text at the caret in
the focused editor buffer. Requests go through the same `AiService`/resolved
`AiRuntimeConfig` and HTTP/SSE/curl transport as the rest of the AI foundation;
the transport supports Anthropic, OpenAI, Gemini, and OpenAI-compatible local
endpoints (Ollama, LM Studio, vLLM). Fakes and fake curl scripts are used in
tests only.

### Enabling and triggers

- Requires global settings `ai.enabled = true` and
  `ai.inline_completion = true` plus a valid provider/model/endpoint (and the
  provider credential env var when required). With AI disabled,
  `ai.inline_completion` false, or an unconfigured provider, no request is
  started and the inline state stays idle.
- **Explicit trigger**: `AI_INLINE_TRIGGER` (`ai_inline_trigger`) is always
  immediate, clears any pending request/ghost, and starts a fresh request.
- **Automatic after edits**: when enabled, edits in non-Vim editing or Vim
  Insert schedule an automatic request after `ai.inline_debounce_ms`; further
  edits/cursor moves reset or cancel the pending timer. `0` means no debounce:
  the automatic request starts immediately after the edit. Automatic requests
  are disabled in Vim Normal (use the explicit trigger there) and in Vim
  Replace.
- **Cancel**: typing/backspace, cursor or selection change, card switch,
  opening/closing/previewing the focused card, mode change (including Vim
  mode boundaries), window blur, AI settings/config reloads (including model,
  provider, context, and max-token changes while a request is active), settings
  disabling AI/inline completion, `AI_STOP`, reject, and destroy cancel the
  active request/ghost/debounce. Stale response events are ignored by request
  id/generation/target checks; a missing/inactive HTTP client also clears the
  inline PENDING state.
- The ghost is bound to the card, buffer identity, edit count, length, cursor,
  and selection anchor captured when the request started; accepting applies
  only if all still match.

### Keys and commands

- `Tab` accepts the full visible ghost when a ghost is visible (normal editor
  indent/Tab behavior is unchanged when no ghost is visible). In Vim Insert it
  accepts through the Vim insert event path; normal Vim Tab insertion remains
  unchanged with no ghost.
- `Esc` rejects the visible ghost before normal editor/Vim Esc behavior; with no
  ghost, editor/Vim Esc keeps its existing behavior.
- `Ctrl+Right` accepts through the end of the first word while a ghost is
  visible (existing word movement is unchanged when no ghost is visible).
  `AI_INLINE_ACCEPT_WORD` (`ai_inline_accept_word`) exposes the same partial
  accept for rebinding/palette. It accepts the leading text through the end of
  the first contiguous word (including any leading whitespace/punctuation before
  that word); if no word remains it accepts the rest. Any remainder stays
  visible as ghost text for further accepts/reject.
- `AI_INLINE_ACCEPT` accepts the full suggestion; `AI_INLINE_REJECT` rejects the
  ghost and cancels any pending request. Inline completion commands remain
  unbound by default (the panel toggle defaults to `Ctrl+Alt+A`) and can be
  rebound from **Settings → Keys** or `keymap`; the input path honors bound
  chords in the `Editor` context. When AI is disabled all AI commands except
  `AI_TOGGLE_PANEL` notify the disabled message without starting requests.
- Accepting replaces the current selection if the captured selection still
  matches. Full accept is one undo/redo step inserted through the shared
  Project/editor commit path (dirty flag, highlight invalidation, Markdown
  preview invalidation, LSP `didChange`, preferred column, scroll reveal, and
  content-change hooks for find bar/imports/symbols). CRLF/CR in completions is
  normalized to LF; indentation, tabs, and newlines are preserved.
- **Vim**: Insert accepts via literal Insert key events so undo grouping,
  Insert-session capture, and `.` dot-repeat stay coherent (the whole insert
  session undoes as one step; dot repeat repeats the insert session including
  accepted ghost text). Normal mode supports explicit trigger/accept/reject via
  the shared external-history path (undoable with `u`, mode remains Normal);
  entering/leaving Insert cancels a ghost. Esc rejects before exiting Insert.
  Replace mode is unsupported and explicit trigger notifies safely.

### Context, privacy, and bounds

- Context is built deterministically for the active buffer: language id,
  project-relative path (absolute outside the root), 1-based cursor line/column,
  UTF-8-safe prefix/suffix windows around the cursor, first-file head window,
  optional selection, and optional imports (`ai.context_imports`), diagnostics
  (`ai.context_diagnostics`), and open/attached files
  (`ai.context_open_files`, off by default). All optional context is omitted
  unless its toggle is enabled.
- Privacy skip rules exclude `.git/`, `.yun/`, `.ssh/`, `.gnupg/`, `.aws/`,
  `.kube/`, `.env*`, keys/certs/credentials/tokens/passwords/secrets,
  `.netrc`, `.npmrc`, `.pypirc`, `auth.json`, `service-account.json`, and
  outside-project paths unless explicitly attached (current active buffer is
  the user's open buffer). Sensitive current paths refuse inline completion
  without sending context.
- Context is bounded to a 24 KiB byte budget with per-section caps (3 KiB
  prefix, 3 KiB suffix, 4 KiB/40 lines head, 2 KiB imports, 2 KiB selection,
  2 KiB/20 diagnostics, 2 KiB/8 open files, 512-byte paths) using UTF-8-safe
  truncation; prompt/payloads are transient and never logged or stored.
- Streamed events are bounded while accumulating (8 KiB completion + 128-byte
  fence allowance, 64 lines + fence allowance); oversized streams are cancelled
  and reported. Event-queue overflow is surfaced as a `LIMIT` error (never a
  silent truncated completion or stuck PENDING request). Normalization strips
  one Markdown code fence only when the entire response is wrapped in matching
  fences whose closing fence is at least as long as the opening fence, rejects
  empty/whitespace-only, invalid UTF-8/control, and oversized completions, and
  preserves internal indentation/tabs/newlines.

### Provider streaming and errors

`AiInlineState` calls
`AiService.start_http_request(messages, context, AiCapability.INLINE_COMPLETION, 0, now_ms, &error)`
(0 uses `ai.inline_max_tokens`), consumes only HTTP events (`take_http_event`)
matching the active request/generation, appends `TEXT_DELTA` text, ignores
thought/usage/other events, and finalizes on `PROMPT_DONE` or `ERROR`. No
automatic retry occurs on errors or timeouts; a later explicit trigger or later
edit may start a new request. Errors are redacted and shown via notifications as
`AI inline completion failed: <message>` with `(retryable)` when the provider/
transport error is retryable; cancellation is silent. Start failures retrieve
only the matching failed-start ERROR event by request id/generation, skip
`CANCELLED` without suppressing the real error, and leave unrelated queued
events intact. Timeout/cancel/limits/queue overflow are handled by the shared
HTTP client, and inline cancellation calls `cancel_http()` only for an active
inline request.

### Rendering and tests

Ghost text uses the semantic `editor_ghost` theme/style token (derived from
editor ink/background and contrast-checked across themes/styles), is clipped to
the editor text rect with camera transform/scroll offsets, expands tabs, draws
multi-line suggestions down from the caret, and never mutates the buffer,
layout, scroll, or dirty state. `ai-ghost` is visual state index 53 (54th
state; fake in-process transport in the visual suite; existing 53 baseline
states are unchanged); the #548 panel states follow at indices 54-56, #580 adds
`ai-slash-menu`/`ai-context-menu`/`ai-focus-resize` at indices 57-59, #592 adds
`ai-model-picker` at index 60, #591 adds `ai-rich-transcript` at index 61,
and #602 adds the feature states `color-tags`/`explorer`/`folded-code`/
`arrows-overlay` at indices 62-65, the UI refinements `theme-dropdown`,
`far-zoom-icons`, and `editing-ring-clip` at indices 66-68, `update-notice`
at index 69, #615 `ai-resume-chooser` at index 70, and the AI panel UX
follow-up `ai-transcript-selection` at index 71, #679 `interaction-menu`/`interaction-menu-light`/`interaction-palette-disabled`/`interaction-palette-empty`/`interaction-scale-125`/`interaction-hover`/`interaction-drag` at indices 72-78, and the #676 light-theme `ai-transcript-selection-light` at index 79, and #677 `component-states` at index 80, plus #624 `topbar-hover`/`topbar-focus`/`topbar-pressed`/`topbar-selected`/`topbar-rail-hover` at indices 81-85 for 86 pre-#629 states total (92 with the #629 glass/fallback/liquid/skin-dpi states). The visual `ai-resume-chooser` state masks the temporary fixture project root in chooser rows (`/yun/visual-fixture`) so repeated captures are deterministic; browser/image-picker rows use the same display root.
`test/ai_inline_test.c3` and its `test/ai_inline_test_*.c3` slices cover
skip/budget/UTF-8/normalize/geometry, state
machine/debounce/cancel/stale generations, errors/timeout/limits, context
toggles, command rebinding, Tab/Esc/Ctrl+Right/word accept, selection replace,
Vim Insert/Normal/undo/dot-repeat/reject, LSP/findbar commits, and idle
zero-allocation checks. `test/input/ai_inline.input` with
`test/input/ai_inline_config.json`, `test/input/ai_inline_fixture/demo.txt`, and
`test/input/ai_inline_fake_curl.sh` exercises trigger/ghost/reject/Tab/word
accept/undo through isolated global config and PATH.

## Agent/chat panel (#548)

`src/ai/ai_panel_*.c3` own the domain state/logic and `src/app/ai_panel*.c3`
own UI/wiring. The panel is a right-docked overlay (`Shell.ai_panel`,
`App.ai_panel`) using the shared `yun::ui` panel/control primitives and theme
tokens. With `ai.persist_sessions` enabled (default), project sessions persist
to `.yun/ai-sessions.json`; see [Project AI session persistence](#project-ai-session-persistence-614).
When AI is disabled, or when the panel is closed with no
active work, `ai_panel_pump_events` returns without pumping/draining or
allocating; a closed panel still does not draw. If a closed panel has active
work, events continue to be pumped/consumed in the background so the session
can complete (and proposals can be processed), while disabled reconcile clears
active state and pending permissions. A visible enabled panel with a running ACP
client drains idle ACP notifications (such as `config_option_update` and
`available_commands_update`) without requiring an active prompt; a pending
`session/set_config_option` request counts as active work. Toggling the panel
while disabled shows a static setup hint and creates no session/service
resources.

### Project AI session persistence (#614)

`ai.persist_sessions` is a global-only boolean (default `true`). When enabled,
the AI panel saves a versioned (`version: "1"`) `.yun/ai-sessions.json` file in
the project (atomic write through `ai-sessions.tmp` + rename) at most every 2
seconds while dirty, on project close/switch, and on shutdown; Project Data
reset deletes `.yun` and clears live panel sessions without re-saving. The file
is loaded on project open before the panel is used; missing, corrupt, oversized
(>2 MiB), or unsupported-version files fall back safely to no restored sessions.
Disabled persistence skips both writes and restores and leaves any existing file
until Project Data reset.

Persisted per-session data is bounded and sanitized/redacted on both write and
restore: local id, title, mode, agent/provider/model metadata, remote ACP
session id, last prompt, quick-action metadata, status/error (including ACP
failure context), usage/duration, bounded transcript entries (300 entries /
32 KiB each / 512 KiB per session including tool text/diff fields, with rich
Markdown/ANSI re-sanitized), prompt history (100 entries / 4 KiB each / 32 KiB
per session), context chip metadata only (kind/path/lines; chip content is
never persisted and restored chips have empty content), ACP model/mode/variant
`config_options` metadata (redacted, bounded to 32 KiB/session and 32 values
per option), and safe proposal metadata (title/status/file paths only—raw
proposal old/new content, diffs, and file contents are not persisted). Secret
patterns are redacted and control/HTML/ANSI/bidi display sanitization is applied
before writing; restored fields are sanitized again defensively. The whole file
is capped at 2 MiB; if needed, oldest non-selected sessions are pruned first,
then oldest entries/history/config metadata, preserving the selected session.
Saving with no sessions removes the project file.

Restored sessions are idle (no active requests or processes), preserve order,
selection, transcript scroll/pinned state, rename/title, history, chips
metadata, usage, redacted error/transcript context, config selectors, and
per-entry collapsed/expanded activity state (collapsible entries default
collapsed, older files restore as collapsed).
Sessions interrupted while streaming restore with status `Interrupted` and a
transcript note; sessions lacking agent metadata on an ACP remote session show
a clear Error state and can be removed; missing configured agent/model settings
also mark restored sessions with an actionable Error while keeping transcripts
available for cleanup. Persisted proposal metadata adds a transcript note that
previous proposals were not restored and should be regenerated.

### Session resume and external connection design (#615)

Resume supports both current-project sessions and **cross-project recent
sessions**. ACP has no standard session discovery/list or external attach API,
so sources are (1) persisted project sessions from `.yun/ai-sessions.json` whose
stored agent matches the current global ACP agent and whose remote session id is
present, (2) a bounded/redacted global recent-session metadata catalog in the
OS config directory (`yun/ai-sessions-catalog.json`; session id, agent id,
project root, title, updated timestamp — no transcript or secrets), and (3) a
user-entered session id (`/resume <id>` (or `/resume <id> <project-path>` for an uncataloged id) or the resume chooser's filter field).
The chooser lists current-project sessions first and other-project catalog
entries labeled with title, agent, project path, and remote id; filtering
matches those fields. A manual id or selected catalog entry resolves its target
project: the current project is saved/detached first, the target project opens
(when different from the current root), and resume is queued until project open
and the ACP client are ready. `session/load` then runs with the target project
root as `cwd`; missing project paths, missing/mismatched configured agents,
invalid ids, unsupported `loadSession`, and timeouts produce clear errors and
never switch to an unverified workspace. Resumed remote sessions with no local
transcript show an explicit note that prior local history is unavailable while
agent context continues. `session/load` uses the bounded ACP control-request
timeout and failures/timeouts stay in that session for Retry/settings/cleanup.
Parallel multi-project/background agents remain out of scope and require a
separate multi-window/per-project-service design.

The `AI_RESUME_SESSION` command (`ai_resume_session`, unbound by default) opens
or focuses the panel and the **Resume ACP session** chooser; `/resume` does the
same from slash autocomplete, while `/resume <session-id> [project-path]` loads directly.
Chooser rows show the session title, agent, workspace (current or other
project), and remote id; type-to-filter matches those fields, and an unmatched
non-empty filter offers "Use session id" to post a manual id. Invalid/empty/control-
containing ids over 256 bytes are rejected. If a matching local session already
exists it is selected rather than duplicated: an active/streaming one reports
that it is already active/loading (no interruption), an idle one already
connected in the current ACP client reuses the connection, and an idle restored
one runs `session/load`. A new id creates a new `AGENT` tab titled
`Resumed: <id-prefix>`. Connection status moves through `Starting agent to
resume session` -> `Loading session` -> `Session resumed` (or `Error` with
transcript entry). Resuming sends no prompt; loaded ACP config options update
that session and the next prompt continues with the loaded remote id. Closing
or deleting a panel session cancels/clears only Yun's local panel/request state
and never deletes the agent-side session; the current Yun-owned agent process
lifecycle still owns spawning/stopping the agent.

Out of scope (design spike only): attaching to an externally owned ACP
process/session from another terminal, another Yun window/process, or a shared
socket requires a transport/ownership protocol (who spawns, attaches, detaches,
and shuts down), authentication/local trust checks, and explicit conflict
handling; it is not implemented and Yun never silently connects to arbitrary
external agents. True simultaneous multi-project/background agents also require
a separate multi-window/per-project-service design; single-window cross-project
resume auto-switches and saves/stops the previous project's live AI work.
`AiStoredSession` metadata remains an internal hook for a future external
discovery source.

### Layout and body surface (#580)

The compact layout removes the duplicate header `+` (keeping the tab-row `+`,
which opens the New thread chooser), uses 4 px outer padding/2 px section gaps,
a 28 px header titled `AGENTS`, 26 px tabs, 40 px chips, an 88 px prompt area
with wrapped text above a single bottom row, 150 px permission card, 28 px diff
footer, and an 18 px status row only when status/loading/usage/disabled text
exists (empty status rows collapse, and idle Agent/Model description hints are
not drawn). `Send`/`Stop`/`Retry` sit inline at the prompt's bottom-right;
Agent/Model/Mode/Effort/Variant (or Provider/Model) selector values sit as
compact, darker, value-only text without titles or button backgrounds at the
bottom-left beside them. Long values elide with `...`; chooser clicks/right
clicks use the same slot rects, while chooser popups keep full prompt width.
Panel appearance settings scale this geometry and typography, apply
`ai.panel_opacity` to internal control/component fills and the transcript/diff
response surface plus its backgrounds while outer panel/header/skin
backgrounds remain opaque (so the canvas never shows through), and choose dock
width; overlays draw above the still-open panel and release only
focus/transient popups. Agent threads show value-only Agent, Model, Mode, and
Effort/Variant in the footer when advertised (for example `OpenCode`,
`opencode-go/deepseek-v4.1-flash`, `Build`, `High`); Built-in model threads show
Provider and Model. There is no Agent/Model mode toggle in the header. Selector
labels are sanitized/redacted and elided at narrow widths while hitboxes match
the drawn rects at 280 and 392 px widths and all themes.

Transcript, diff preview, and empty/disabled chat bodies share a theme-aware
`panel_bg_alt` surface with a separator border clipped to the body; transcript
and diff content use scissored interiors and scrollbars, and empty-state hints
wrap/elide inside the body instead of overflowing. Focus rings, permission
card footers, diff footers, tab/chip hitboxes, prompt wrapping/selection/caret,
and scrollbar tracks use the same layout rects for draw and input. Rich bold
spans/headings draw once with the bundled JetBrains Mono Bold face through the
weight-aware cached UI fonts. Transcript text uses the shared selectable-text layout/hit-map/selection
primitive with drag, double-click word, triple-click line, Shift+click, and
Shift+arrow/Home/End/Ctrl+A keyboard selection; `Ctrl+C`, the transcript
`Copy selection` menu action, `Esc`, prompt clicks, session switches, and
content/layout changes share the selection state. Menus, choosers, slash
suggestions, selectors, and session rename fields handle pointer presses before
transcript selection; plain collapsed clicks do not retain transcript keyboard
focus, and prompt/chrome interactions or disabled AI clear that focus.

Transcript layout sanitizes every rich span through
`text_plain_sanitize_append` and pre-wrapped line builders always sanitize too
(no bypass flag), so selected/copied text cannot contain ANSI/control/bidi
bytes. Selection state hashes the canonical layout; wrapping preserves leading/
trailing whitespace and monotonic UTF-8 offsets; Up/Down non-extend selection
collapses to start/end while out-of-range moves leave the selection intact.
Clipboard copy returns whether the shared clipboard accepted the text (with
deterministic mock/host-authoritative handling and a windowless fallback).

### ACP model, variant, and config options (#580)

In Agent mode the panel stores per-session ACP `configOptions` parsed from
Collapsible activity (Thought, Tool, Plan, Status) renders default-collapsed
compact summary rows (`> Thinking...`, active streaming included) with click,
context-menu (`Toggle activity details`), and `Ctrl+Shift+R` toggling; expanded
state persists with project sessions. User/assistant/error entries stay fully
visible. While an agent is working, a loading glyph (reduced-motion-safe static
ellipsis when animations are off) appears in the status row. Slash popups scroll
independently with the mouse wheel and a scrollbar while transcript wheel scroll
is suppressed. `session/new`/`session/load` and `config_option_update`. The selectors and
chooser read the `model` option (id/category), the `effort`/`thought_level`/
`reasoning` variant option, and any parsed `mode` option; defaults come from the
session result `currentValue` (the model value falls back to configured model
metadata before an ACP session exists). #588 starts the ACP client/session eagerly for
the active agent thread when the panel opens or a new agent thread is created,
queues a prompt submitted while connecting, and clears the status once session
ready so Model/Mode/Effort selectors populate before the first prompt.
Left-click or right-click opens a chooser listing allowed option labels and
descriptions (no one-by-one cycling; ACP changes call
`session/set_config_option` with `AiService.acp_set_config_option`). For model
choosers the list is searchable: typing filters by label, description, or raw
value, Backspace edits the filter, and Up/Down/PageUp/PageDown/Home/End/Enter/
Esc plus mouse hover/click/wheel and a scrollbar/count navigate/apply. The
current option is highlighted, the selector shows the friendly current model
name when advertised, and filtered-empty results keep the popup open with a
"No matching models" row. `/model`, `/mode`, `/variant`, and `/agent` open the
applicable chooser; `/mode` and `/variant` are agent-thread-only. ACP config changes are sent only
when the session has a remote id and the client is READY; one config request is
tracked per local session, ack/`configOptions` results or
`config_option_update` notifications update UI state, and errors/limits/timeouts
are routed to that session (transcript Error entry plus Error status) without
cancelling unrelated streaming work. Legacy `models` results remain supported
as a normalized model option when present. ACP is the only agent model/variant
path; no additional provider HTTP/API-key transport was added. ACP errors get
additional setup hints in `AiPanel.add_error` (missing command -> install/set
command; auth/login/credential -> `opencode auth login`, then Retry).

### Slash autocomplete (#580)

Typing `/` at the prompt start or after whitespace opens a filtered popup near
the prompt (above the input) with matched command names, argument/input hints,
and descriptions. Built-ins are `/new`, `/clear`, `/model`, `/mode`, `/variant`,
`/agent`, `/retry`, `/stop`, `/diff`, `/context`, `/resume`, and `/help`; ACP advertised
`available_commands_update` commands (name/description/`input.hint`) are included
per session and deduplicated against built-ins (built-ins win), with
case-insensitive prefix filtering and bounded 96 matches/6 visible rows.
Selection starts at 0 and wraps with `Up`/`Down` (never navigating prompt
history or sending while the popup is open). `Tab` accepts/fills the selected
command (adding a space for commands with an input hint); `Enter` executes a
built-in immediately, completes an ACP command that needs input with no args,
or sends an ACP command (with trailing args if present) through the normal
prompt path. `Esc` dismisses the popup for that token without leaving panel
focus; mouse hover selects and click activates a row, the popup has an
independent scroll offset/scrollbar, and the mouse wheel over it scrolls the
command list without scrolling the transcript behind it. Built-ins also execute
when typed exactly and submitted even without the popup (`/clear` clears the
active transcript, `/new` creates a session, `/model`/`/mode`/`/variant`/`/agent` open
choosers where applicable, `/retry`/`/stop`/`/diff` perform panel actions,
`/context` opens the context-add chooser, `/resume [session-id] [project-path]` opens the ACP
resume chooser or loads the given session id, `/help` appends a status entry
listing commands). Model-mode threads support all non-ACP-specific built-ins.

### Context menus, choosers, and inline rename (#580)

Right-clicking inside the panel works even while unfocused (the right click
focuses the panel and consumes the event):

- **Session tab**: `New session`, `Rename session` (editable inline text field
  over the tab with UTF-8 caret/Backspace/Delete/Home/End/Enter commit/Esc
  cancel/click-commit), `Delete session` (targeted HTTP/ACP cancel for that
  session, clears its pending permissions with fail-closed cancellation,
  finalizes streaming, removes that session's proposals, adjusts the active tab
  and tab scroll safely), `Clear transcript` (bounded entries/raw response/
  sanitizer reset), and `Close panel`.
- **Transcript/diff body**: `Copy selection` (drag-selected transcript text,
  enabled when a selection exists), `Copy transcript` (labeled bounded text),
  and `Copy last message` (latest user/assistant/fallback entry, or its text
  only), `Retry`, `Stop`, `Clear transcript`, `Scroll to top`, `Scroll to
  bottom`, and `Toggle activity details`.
- **Prompt**: `Cut`, `Copy`, `Paste` (sanitized UTF-8 paste at selection/caret,
  bounded to 16 KiB), `Select all`, `Clear prompt`, and `Add context items`
  (chooser for focused file, selection, diagnostics, or other open files using
  the existing chip add/privacy paths).
- **Selectors**: right-clicking Agent/Provider, Model, Mode, or Effort/Variant
  opens its chooser popup (`Choose ACP agent`, provider, HTTP model, ACP model,
  ACP session mode, ACP effort/variant, or context items) with keyboard/mouse
  navigation and current option selection; applying ACP options sends
  `session/set_config_option` and applying registry options updates global AI
  settings as usual. **New thread** chooser lists ACP agents (OpenCode first)
  and Built-in model when configured; selecting an agent updates global
  `ai.agent` and creates an agent tab, selecting Built-in model creates a
  `MODEL` tab.

Clipboard is stored in `AiPanel.clipboard` (bounded 256 KiB) and mirrored into
the shared input clipboard (`ai_panel_clipboard_store/read`), so host-window
reads stay authoritative, deterministic scripts/visual captures use the
clipboard mock, and windowless tests fall back to the panel's bounded in-memory
copy. Menus/popups are modal while open (Up/Down repeat/Enter/Esc, clicks
outside close and consume); opening other overlays/closing the panel clears
menus, choosers, and in-progress rename. Popup geometry is clamped inside the
panel and drawn above panel content.

### Focus-mode inset (#580)

Only while a full-screen focused card editor exists (`project.focus_card >= 0`)
and the AI panel is visible, `focus_layout_sync` (`src/app/workspace_update.c3`)
reserves the panel's left edge as a right-side focus obstacle (combined with an
open Connections panel by choosing the leftmost obstacle, and preserving the
minimap right reserve when the minimap is visible). The focused card shrinks
and recenters within the remaining workspace via `focus_right_reserve`/
`focus_right_obstacle`/`focus_layout_rect`/`update_focus_rect`; this sync also
runs every frame while the panel is focused so editor geometry/hit-testing and
panel hit-testing stay consistent. The project's saved focus rect/camera/target
are not modified by panel toggles; closing the panel restores the full focus
layout (and exiting focus mode restores the saved rect/camera/target exactly).

### Sessions and selectors

- Each session stores a local id, title, mode (`AGENT` or `MODEL`), resolved
  agent/provider/model metadata, ACP remote session id, request refs, streaming/
  awaiting flags, bounded entries (user/assistant/thought/tool/plan/error/
  status), bounded prompt history, context chips, usage, duration/status/error,
  bounded raw assistant response for proposal parsing, and an ACP stream
  sanitizer. Limits: 16 sessions, 300 entries and 512 KiB transcript per
  session (oldest entries dropped, `transcript_bytes` tracks every counted
  field per entry and never underflows on eviction), 32 KiB per entry, 256 KiB
  raw response, 16 KiB prompt, 100 history prompts, 16 chips, 8 proposals, 16
  pending permissions, 64 in-memory allow-session rules. Tool entries cap and
  sanitize all fields: call id 256 B, title 512 B, kind 128 B, status 256 B,
  path 512 B, command 4 KiB, text 8 KiB, diff path 512 B, diff old/new 4 KiB
  each, with the 32 KiB total entry budget enforced across all fields.
- `AI_NEW_SESSION` creates a tab; `AI_RESUME_SESSION` opens the ACP resume
  chooser; `AI_CYCLE_MODE` cycles the active agent mode; clicking tabs switches
  the active session
  (resetting scroll/history cursor/diff preview). Tab overflow is horizontally
  scrolled to keep the selected session visible; `Ctrl+Tab` / `Ctrl+Shift+Tab`
  cycle sessions when panel-focused (all 16 tabs are reachable), and mouse wheel
  over the tab strip also cycles. New sessions inherit the active session mode;
  when there is no active session they default to Model when the resolved
  provider validates for `CHAT`, else Agent when an agent is resolved, else
  Model. #588 removes the header Agent/Model mode toggle: clicking the tab-row
  `+` opens a New thread chooser (ACP agents plus Built-in model when the
  provider validates for chat); choosing an agent writes global `ai.agent` and
  creates/starts an agent tab eagerly. Header selector clicks open list
  choosers (from `AiService.registry` in Model mode or per-session ACP
  `configOptions` in Agent mode: Agent, Mode, Model, Effort/Variant); model
  choosers support type-to-filter search and friendly names. Registry selector
  changes write the corresponding **global** setting, save global config,
  reapply `AiService`, reconcile active sessions, and update displayed session
  metadata; ACP model/mode/effort changes send `session/set_config_option` and
  update from result/`config_option_update` notifications. The built-in
  registry has no built-in models, so model selection notifies when no models
  are registered for the provider; set the Built-in model id in settings
  instead.
- Model sessions build a bounded conversation (system message plus the last 20
  user/assistant entries and the new prompt) and call
  `AiService.start_http_request(..., AiCapability.CHAT, ...)` using resolved
  provider/model/endpoint/secret env. One global HTTP request is active at a
  time: overlapping MODEL prompts are rejected with a redacted error entry/status
  for the affected session (and `AiService.start_http_request` rejects an
  overlapping call with `AiErrorKind.LIMIT`) instead of silently aborting the
  running request; settings/workspace changes tear down clients and reconcile
  active panel sessions to a clean `Error`/`AI disabled` idle state. Streams
  consume TEXT/THOUGHT/USAGE/PROMPT_DONE/ERROR events via `take_http_event`; HTTP
  start failures are reported as a redacted error/status entry (using a
  per-request filtered error event, never draining other sessions' events).
  Agent sessions start or attach via `AiService` (`start_acp`/`restart_acp`),
  create/load sessions when needed (`acp_create_session`, `acp_load_session` only
  when `agentCapabilities.loadSession` is advertised), send prompts with
  `acp_prompt_with_context_for_session(session.remote_session_id, ...)` or
  `acp_prompt_for_session` (storing pending prompt/context while the session
  initializes or loads and clearing both on send/done/error/cancel), and consume
  `take_acp_event` events. Passing the local session's remote id explicitly keeps
  concurrent Agent prompts correct even when multiple `session/new`/`session/load`
  responses arrive in the same pump or complete out of order. Switching to an
  Agent tab with an existing remote id reuses it if current, loads it when
  supported, or creates a fresh ACP session when load is unsupported. Event
  routing is strict: events match exact remote session id/request id and
  request/ACP generation (no active/last-session or first-awaiting fallback);
  unmatched/stale events are ignored, including `INITIALIZED` events whose
  request id/generation do not match the awaiting session. Initialize failures,
  create/load/send failures, limits, disconnects, errors, and cancellations clear
  pending flags/prompt/context and set a terminal idle/error status. Cancelling a
  session does not drain global queues or cancel another session's work/
  permissions.
- ACP events render `INITIALIZED` (session handshake progression), `SESSION_READY`
  (remote id/pending prompt send), `TEXT_DELTA`, `THOUGHT_DELTA`, `USER_DELTA`
  (replayed/load chunks), `TOOL_CALL`/`TOOL_CALL_UPDATE` (keyed by tool call id,
  with title/kind/status/path/command and optional diff preview), `PLAN`,
  `USAGE` (tokens/context/cost merged, currency sanitized/redacted),
  `PERMISSION_REQUEST` (matched by exact remote session id and generation;
  stale/unmatched requests are answered cancelled fail-closed),
  `PROMPT_DONE` (stop reason, duration, permission cleanup, finalize stream,
  proposal parsing for quick edit actions), and `ERROR` (redacted message,
  status/stopped state, cleanup). Status/usage/footer displays durations and
  bounded token/context/cost values.

### Prompt input, history, and context chips

The prompt is a bounded multiline UTF-8 editor with caret/selection/history
(`prompt` helpers in `ai_panel_prompt.c3`), paste sanitization
(`ai_panel_prompt_insert.c3`), mouse click/drag caret/selection, History Up/Down
and Ctrl+Up/Down, and rendered caret/selection in
`ai_panel_draw.c3`/`ai_panel_view_prompt.c3`. Keys while panel-focused: `Enter`/`Ctrl+Enter` send;
`Shift+Enter` newline; `Tab` tab; arrows/`Home`/`End` move; `Ctrl+Left/Right`
word move; `Shift` selects; `Ctrl+A`/`Ctrl+C`/`Ctrl+X`/`Ctrl+V`/`Shift+Insert`
select/copy/cut/paste; `Shift+Tab` cycles the active ACP session mode;
`Ctrl+Tab`/`Ctrl+Shift+Tab` switch session tabs;
`Ctrl+Shift+D` opens/cycles pending proposal previews; `Backspace`/`Delete`;
`Esc` leaves focus or closes the diff preview. Paste strips full CSI/OSC/DCS/APC/PM/
SOS/string terminal sequences with a proper state machine (not just `ESC[`) and
filters control/bidi characters. Sending is disabled while a request is active
(no queuing); the per-session Stop button cancels only that session. `Retry`
resends `last_prompt` (rebuilding quick context when it was a quick action),
blocked while busy.

Context chips (`+ File`, `+ Selection`, `+ Diagnostics`, `+ Open`) snapshot
bounded context items (64 KiB file, 16 KiB selection with line range, 16 KiB
imports, 16 KiB diagnostics, 32 KiB per open card up to 8) on the active
session; clicking a chip removes it; duplicates are ignored; max 16. Additions
for diagnostics/open respect `ai.context_diagnostics`/`ai.context_open_files`
and notify when disabled; prompt building re-checks the resolved privacy flags
and omits disallowed chips. Quick actions automatically add the focused card
context (file, selection, language in prompt, imports, diagnostics, open cards)
respecting the same flags. Context items are sent only with explicit requests;
their contents are not persisted (session persistence keeps chip metadata only).

### Quick actions and edit proposals

`AI_QUICK_EXPLAIN`, `AI_QUICK_FIX`, `AI_QUICK_REFACTOR`, `AI_QUICK_ADD_TESTS`,
and `AI_QUICK_DOCUMENT` require a focused buffer, open/focus the panel and send
a tailored prompt in the active session (or a new session; Model preferred when
valid, else Agent). Explain is plain chat; edit actions set `quick_expect_edit`
so the finalized bounded response is parsed on `PROMPT_DONE`:

1. Fenced block info containing `path=<relative>`/`file=<relative>` → complete
   file content (one trailing line break before the closing fence removed).
2. ```json block with `files` entries (`content` or `edits`), a root `edits`
   array, or a single file object (`path` plus content/edits/patch). `edits`
   entries accept `oldText`/`old`/`find` and `newText`/`new`/`replace`.
3. ```diff/```patch unified diff blocks with `---`/`+++` headers and `@@` hunks;
   multi-file patches supported.

Paths must be relative inside the workspace and resolve to an existing project
card by exact relative path or unique basename; absolute/`~`/drive/colon/control
paths and `..` traversal are rejected (path ≤512 bytes, content/patch ≤512 KiB,
no NUL). Edits require `oldText` to occur exactly once; patches verify context/
removal lines and hunk counts; full content/new text must differ from the current
base. Parsing, validation, or draft-application failures (malformed JSON/diff,
missing file, context mismatch, no changes) add a redacted error/status entry and
create no proposal.

Proposals store per-file sanitized path, captured base text, new text, and
computed line diff (`ai_diff_compute` uses LCS for bounded sizes with
remove-then-add fallback for large inputs). The panel keeps up to 8 proposals
and opens a diff preview (status, file tabs, +/-/context lines, scroll,
Apply/Reject/Undo/Close). A header `Diff N` button and `Ctrl+Shift+D` open the
latest pending proposal when the preview is hidden, cycle through pending
proposals while the preview is open, and reopen the latest proposal when none
remain pending; after applying or rejecting the latest proposal they select an
older pending proposal instead of the resolved one. `Esc`/Close hides the
preview but keeps proposals available. While a diff preview is open, other
prompt-editing keys are consumed and cannot edit the hidden prompt. Diff keys:
`Enter` apply
pending, `R` reject pending, `U` undo applied, `Esc` close preview,
`Left`/`Right`/`Tab` file switch, `Up`/`Down` scroll. Proposals are never
applied automatically; multi-file preview switches files in place. When AI is
disabled, diff/permission keyboard/mouse actions are gated off and hidden state
cannot apply/undo; `AI_STOP`/disable reconciliation clears pending permissions
and closes the preview while retaining proposals.

Apply/Reject/Undo semantics:

- **Apply** (pending only): validates all target cards/files first (card exists,
  not missing, new text differs, current buffer equals captured base text);
  rejects stale/modified or no-op proposals without edits. Applies each file as
  a whole-buffer `History.replace` with coalescing broken and
  `Project.begin_external_history_edit`/`end` for Vim undo-group sync when the
  card is focused; calls `commit_card_edit` (dirty, highlight/Markdown dirty,
  LSP didChange, preferred column), clamps cursor/selection to UTF-8 bounds,
  reveals focused card, marks imports/symbols/find bar/Git dirty, and sets
  content-changed. Sequential rollback restores already-applied files if a later
  file write fails. Each file has one history undo/redo step.
- **Reject**: marks pending proposal rejected, hides diff, no buffer edits.
- **Undo** (applied only): refuses if any file content no longer matches the
  applied text; otherwise undoes the apply history step per file (focused card
  via `Project.editor_undo`, non-focused via `History.undo` with cursor clamp;
  fallback inverse replacement only if history undo does not match), updates
  caches/import/symbol/Git/findbar/content-changed, and marks proposal `UNDONE`.
  Redo remains available after a history undo.
- ACP agent edits are not applied locally through the panel; they require the
  agent's own tool flow plus explicit permission. Tool/permission diffs are
  shown read-only and sanitized.

### Permissions (ACP)

Permission requests are queued in `Panel.permissions` keyed by the parsed
`AcpRpcId` (integer or string) and linked to the local session only by exact
remote session id plus matching ACP generation; unmatched/stale requests (and
overflow beyond 16 pending) are answered cancelled fail-closed via
`respond_permission`. The card displays heading/pending count/key hints,
sanitized/redacted title/tool/kind/path/command and bounded sanitized diff
preview, offered sanitized option names, and explicit **Allow once** /
**Allow session** / **Deny** buttons; keys `Ctrl+1`/`Ctrl+2`/`Ctrl+3` invoke
them while panel-focused and AI is enabled. Selection mapping is fail-closed
strict: Allow once → offered `allow_once`; Allow session → offered
`allow_always` plus an in-memory-only rule keyed by a fixed-size SHA-256 digest
computed over the full raw unsanitized/untruncated length-prefixed fields
(session id, classification, tool name, title, kind, path, command, diff path,
and location paths/lines, including raw cache values used when missing request
metadata is enriched before key computation; display fields are separately
sanitized/truncated and redacted, and the digest contains no raw secret) so
identical future requests in
this app run auto-receive the offered allow option without truncation or markup
collisions (or fail closed cancelled); Deny → offered `reject_once`, falling back
to `reject_always`. Any absent/unknown option responds `cancelled`
through `AiService.respond_permission(rpc_id, "", true)`. No config/settings/
default auto-approval is consulted (including `ai.auto_approve_*`); prompt
done/cancel, ACP cancel/timeouts, transport errors, and Stop AI clear pending
requests (client already responds cancelled; panel removes/marks them).
Per-session cancel calls `AcpClient.cancel_session(remote_session_id)` (targeted
`session/cancel` + only that session's pending ACP permissions) and clears only
that local session's queue. Session allow rules are never written to disk.
String and integer rpc ids round-trip through `AcpRpcId`; protocol identifiers
(option ids, session/tool ids) are preserved for correlation, while all display
fields are redacted/sanitized on ingest and again at render.

### Safe rendering and sanitization

Untrusted text (model deltas, agent text/thoughts/tool/plan/errors/usage cost,
permission fields/diffs) is rendered through `ai_panel_sanitize.c3` with theme
tokens and no HTML rendering, script execution, remote image/resource loading,
or link auto-open. Entry text uses the rich sanitizer: it preserves validated
safe SGR sequences and safe Markdown only, while stripping all other
ANSI/CSI/OSC/string escapes, C0/C1 controls (newlines preserved, CR/CRLF
normalized, tabs expanded), raw HTML tags and script/style blocks, bidi/hidden
controls (U+200B–200F, U+202A–202E, U+2060–206F, U+061C, U+FEFF, U+FFF9–FFFB),
neutralizing dangerous link schemes (`javascript:`, `vbscript:`, `file:`, `jar:`,
`blob:`, `data:`), rewriting Markdown images to `[image: alt]`, preserving safe
Markdown links as inert styled `label (url)` text and unsafe links as
`label ([blocked link])`, dropping invalid UTF-8, capping lines at 2048
bytes (plus `...`) without splitting an escape sequence, and replacing
non-ASCII codepoints unsupported by the bundled icon/UI font with U+FFFD
(common Unicode punctuation/arrows/box-drawing glyphs are loaded into font
atlases so they no longer render as `?`). The plain
`ai_sanitize_display` path remains for labels/titles/tool metadata and still
strips all escapes/links. Safe SGR parsing covers basic/bright colors, 256-color,
24-bit truecolor, background colors, bold, dim, underline, inverse, and reset/
turn-off codes; other SGR/CSI codes are dropped. Streaming chunks use a stateful
`AiSanitizer` across escape/tag and UTF-8 chunk boundaries (partial multi-byte
sequences and CSI parameters are buffered across feeds) and preserve only
validated SGR; finalized entries are re-sanitized and redacted with
entry/transcript caps re-enforced (evicting or trimming when sanitization
expands text). The rich transcript layout renders headings, bold, italic,
inline code, lists, blockquotes, horizontal rules, safe links, fenced code
blocks (tree-sitter syntax roles when the language grammar is available, with
colored diff add/remove/hunk styling for diff/patch fences), and validated ANSI
spans over a theme-token panel surface with contrast adjustment, bounded
wrapping that preserves span styles, per-line heights/pixel clipping, scrollbar
and 4000-line/48,000-span caps; incomplete streaming fences render gracefully as
code. Rich bold spans use the bundled JetBrains Mono Bold face through the
weight-aware cached UI fonts instead of an offset second draw. Copy selection
extracts the selected rendered text; copy transcript/copy last message strips
ANSI SGR to readable plain text.
Transcript rendering allocates layout/owned strings from the frame temporary
allocator and frees them after drawing; tool diffs bound rendered entries and
text fields. Tool/entry fields, permission fields/options/locations,
proposal/file paths/titles, status/error, and usage cost currency are sanitized
and redacted on ingest (with bounded field caps/total entry accounting); tool-call
entries keep a separate bounded correlation key for update lookup using disjoint
tagged namespaces (`raw:<id>` for ids up to 4 KiB and `h:<sha256>` beyond) so
protocol ids containing secret patterns, HTML/bidi text, more than 256 bytes, or
crafted prefix values still correlate without namespace collisions while the
displayed tool id stays sanitized/redacted/truncated.
Raw response accumulation uses `ai_sanitize_controls` (strips escapes/controls/
bidi while preserving markup/code characters for proposal parsing) and is bounded
to 256 KiB. Secrets never appear in transcript/status/errors/usage; no wire/agent
content is executed.

### Stop, errors, and zero-work behavior

- `AI_STOP`: when enabled, cancels active HTTP/ACP clients (ACP cancel sends
  `session/cancel` and auto-responds cancelled to pending permissions), marks all
  panel sessions stopped/finalizes streams/durations, clears the panel
  permission queue and closes the diff preview, calls `AiService.stop()` (stops
  HTTP/agents while keeping config), and notifies `AI stopped`. When disabled it
  still clears pending permissions/preview state and then notifies the disabled
  message (no service work). Per-session Stop cancels just that session and its
  pending permissions: MODEL cancels HTTP only when that session owns the active
  request; AGENT sends a targeted `session/cancel` only for that session's
  remote id and clears only that session's pending permissions. Cancelling one
  session never drains/discards another session's queued events.
- `AI_TOGGLE_PANEL` while disabled opens the dock with a static disabled hint
  and allocates no sessions/requests; while enabled opens and creates an initial
  session if none exists. It is the top bar **Agents** button (active while the
  panel is visible) and defaults to `Ctrl+Alt+A`, including while the panel is
  focused so the shortcut closes it and returns focus to the prior mode.
  `AI_NEW_SESSION` disabled notifies without allocating;
  enabled opens/focuses and creates a tab (session limit notifies). Inline
  completion commands are implemented by #547 and coexist with the panel;
  inline and panel share the lazy service/single HTTP request slot, settings
  teardown reconciles both, and `AI_STOP` clears both inline ghost/requests and
  panel sessions/permissions/preview.
- Errors (missing curl, missing credential env name, missing ACP agent command,
  protocol/transport/limit/timeout errors, invalid permission option, event
  queue overflow/dropped events) are redacted and shown in transcript/status;
  missing curl/agent errors are clear and do not leak secret values/env
  contents. `AiHttpClient` retains terminal events under capacity pressure and
  reports overflow as a terminal `LIMIT` error; panel model sessions also check
  `dropped_events()` against the request baseline and stop with an error entry
  instead of staying `Streaming`.
- Coexistence with inline completion (#547): opening/focusing the dock does not
  destroy inline ghost state; editor keys still route to inline accept/reject
  only when the panel is unfocused and workspace editing handles input. Both
  features share `AiService`, global-only settings, trust/redaction, and the
  HTTP client's single active request slot: overlapping HTTP prompts (inline
  vs panel model) are rejected with a clear non-retryable/limit error rather
  than aborting the running request, while panel ACP agents and inline HTTP can
  be active concurrently and each drains only its matching events/generation.
- Closed/unfocused panel: disabled or idle closed panel pumps/consumes nothing
  and draws nothing; closed panel with active work keeps pumping/consuming so
  requests finish and proposals can apply/preview, without drawing. Unfocused
  dock does not consume editor/canvas keys and blocks canvas/editor pointer
  input only while the pointer is over the dock; clicking outside a focused
  panel unfocuses it and passes that click through to the underlying
  workspace/topbar/editor in the same frame. `close_overlays` keeps the panel
  visible behind overlays, releasing focus and closing transient panel popups
  while retaining sessions/proposals/drafts; overlays draw above and receive
  input first.

## AI commands (#571, #547, #548)

AI commands are in command group `AI`. `AI_TOGGLE_PANEL` defaults to
`Ctrl+Alt+A` and appears in the top bar as **Agents** with an active state while
the panel is visible; `AI_CYCLE_MODE` defaults to `Ctrl+Shift+B` and cycles the
active ACP agent session `mode` through advertised values via
`session/set_config_option`. All other AI commands are unbound by default to
avoid conflicts with existing editor/Vim/canvas bindings. Bind them from
**Settings → Keys** or `keymap` using the command names below. They are
available in the command palette (inline/quick commands require a focused
buffer). `Tab`, `Esc`, and `Ctrl+Right` are built-in ghost-text behavior only
while a ghost is visible, not keymap bindings (all AI commands are rebindable).

| command id | command name | context | current handler (#547/#548) |
| --- | --- | --- | --- |
| `AI_INLINE_TRIGGER` | `ai_inline_trigger` | Editor | Explicit immediate inline request; disabled/secret/unconfigured paths notify safely. |
| `AI_INLINE_ACCEPT` | `ai_inline_accept` | Editor | Accept full visible ghost via shared commit/history path; notify when none/disabled. |
| `AI_INLINE_ACCEPT_WORD` | `ai_inline_accept_word` | Editor | Accept through first word, leaving any remainder ghost; notify when none/disabled. |
| `AI_INLINE_REJECT` | `ai_inline_reject` | Editor | Cancel pending request/debounce and clear ghost; notify when nothing to reject. |
| `AI_TOGGLE_PANEL` | `ai_toggle_panel` | Global | Toggle/focus right-docked assistant panel (default `Ctrl+Alt+A`, top bar **Agents** button with active state); disabled opens static setup hint. |
| `AI_STOP` | `ai_stop` | Global | Clear both inline ghost/request and panel sessions/permissions/preview, cancel active clients, call `AiService.stop()`, notify `AI stopped`; disabled notifies while cleanup still clears pending UI/preview. |
| `AI_NEW_SESSION` | `ai_new_session` | Global | Open/focus panel and create a new session tab; disabled notifies. |
| `AI_RESUME_SESSION` | `ai_resume_session` | Global | Open/focus panel and the ACP resume chooser (current-project sessions, recent other-project catalog sessions with auto project-switch, or manual id via `session/load`); disabled notifies. |
| `AI_CYCLE_MODE` | `ai_cycle_mode` | Global | Cycle the active ACP session's advertised `mode` values through `session/set_config_option`; rebindable, default `Ctrl+Shift+B`; notifies when disabled/not agent/no modes/busy. |
| `AI_QUICK_EXPLAIN` | `ai_quick_explain` | Editor | Explain focused file/selection via active mode/session; disabled notifies. |
| `AI_QUICK_FIX` | `ai_quick_fix` | Editor | Propose fix as diff preview/apply/reject/undo; disabled notifies. |
| `AI_QUICK_REFACTOR` | `ai_quick_refactor` | Editor | Propose refactor diff; disabled notifies. |
| `AI_QUICK_ADD_TESTS` | `ai_quick_add_tests` | Editor | Propose test changes in existing project file(s); disabled notifies. |
| `AI_QUICK_DOCUMENT` | `ai_quick_document` | Editor | Propose documentation diff; disabled notifies. |


Disabled commands notify `AI is disabled; enable it in Settings > Integrations`
without allocating service resources or starting agents/requests.

## Security, trust, and privacy

- **AI is off by default** via settings (`ai.enabled = false`) and
  `AiSettings`/`AiService` disabled behavior; no startup request, process,
  thread, or transport allocation occurs while off. Inline completion (#547)
  and the docked panel (#548) both check enabled/configured gates before any
  request or context allocation and preserve the lazy disabled/idle zero-work
  behavior.
- **Secrets**: only environment variable names are stored in registry/settings
  types (`secret_env`), never secret values. Model request building reads the
  env var at call time; OpenAI-compatible local endpoints omit auth when the
  optional env var is unset. Secrets appear only in the in-memory request header
  and the protected temp curl config (0600 POSIX / ACL-inherited Windows; not
  argv, logs, error events, or stored events).
  Errors, `last_error`, curl stderr lines, HTTP error bodies, model stream event
  text/thought/stop fields, `usage.cost_currency`, and ACP event fields pass
  through redaction before
  storage or queueing (including explicit active-secret redaction for HTTP
  requests). Opaque protocol identifiers (session/tool-call/option ids) remain
  available for correlation. No token or wire-traffic logging exists.
- **Curl trust/temp model**: curl runs as a child process with the user's OS
  permissions; it handles TLS verification and proxy settings according to the
  system curl/environment. Request config/body files are created with restrictive
  permissions and deleted promptly; URLs must use http/https, and redirects are
  not followed automatically. Missing curl fails closed with a clear error.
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
- **Untrusted content (#548)**: panel rendering treats messages, tool titles,
  paths, commands, plans, notices, model/agent deltas, Markdown, and permission
  fields/diffs as untrusted display text. The sanitizer strips terminal escape/
  control sequences, HTML/script/style blocks, dangerous links/schemes, and
  bidi/hidden characters; Markdown images become inert text placeholders; no raw
  HTML, remote resource/image loading, link auto-open, or agent content
  execution occurs. See [Safe rendering and sanitization](#safe-rendering-and-sanitization).
- **Project trust (enforced in #571/#548)**: the entire `ai` config section is
  global-only. Project `.yun/config.json` values for `ai` are ignored with a
  clear warning, and project settings saves omit the section. Project config
  cannot override executable paths/commands, endpoints, secret environment
  names, or auto-approval of reads/writes/commands; those belong to global user
  settings. Panel permission handling always requires an explicit user decision
  and does not consult `ai.auto_approve_*` flags; Allow session is an in-memory
  user-created rule only. Panel selector changes edit global settings only.
- **Workspace scope**: ACP `cwd` is validated as absolute and passed per session;
  additional workspace directories are not supported in this slice. Agents can
  still access anything their OS permissions allow—only the client's own
  fs/terminal authority is bounded.

## Scope and follow-ups

Implemented by #546/#566:

- `src/ai/` core types, registry, redaction, bounded queue, ACP stdio client;
  HTTP/SSE transport abstraction and curl process transport with deterministic
  fake transport tests; Anthropic Messages, OpenAI Chat Completions
  (OpenAI-compatible Ollama/LM Studio/vLLM), and Gemini `generateContent`
  streaming request builders and SSE/JSON stream parsers; capability checks;
  call-time secret lookup; endpoint normalization; bounded SSE/header/error-body
  parsing; cancellation generations; timeouts; explicit retry classification
  and backoff state; security/temp cleanup; docs and tests.

Implemented by #571:

- Global-only `ai` settings specs under **Settings → Integrations → AI** (all
  auto-approve/permission flags off by default), config trust enforcement with
  project warnings, secret-env-name validation/no secret storage, and global
  config roundtrip.
- `AiRuntimeConfig` resolution/validation/env lookup helpers and `AiService`
  lazy runtime controller with fake HTTP/ACP transport test hooks, app shell
  lifecycle/settings/pump wiring, and AI command IDs with disabled/unavailable
  placeholders replaced by #547/#548 handlers, no default shortcut conflicts.

Implemented by #547:

- `src/ai/inline*.c3` deterministic bounded context builder/privacy skip rules/
  UTF-8-safe truncation/size-token planning and completion normalizer;
  `src/app/ai_inline*.c3` per-card target/generation state machine, explicit and
  debounced triggers, cancellation/stale-event handling, HTTP event streaming
  (TEXT_DELTA only), safe notifications, and shared-history acceptance including
  word-accept remainder handling and Vim Insert/Normal integration;
  `src/editor/inline.c3` clipped ghost rendering with the `editor_ghost` theme
  token; wired `AI_INLINE_TRIGGER`/`ACCEPT`/`ACCEPT_WORD`/`REJECT`; deterministic
  tests, input script with fake curl, and visual state index 53 `ai-ghost`.

Implemented by #548:

- Docked assistant panel (`src/ai/ai_panel_*.c3`,
  `src/app/ai_panel*.c3`)
  with in-memory sessions/tabs, Agent/Model modes, registry-backed selectors,
  streaming Markdown-safe transcript, prompt
  multiline editing/history/clipboard/selection/caret/scroll, context chips,
  retry/stop/status/usage/duration, missing curl/agent/provider errors, and
  disabled/idle zero-work behavior.
- ACP session creation/load/replay/prompt/cancel/tool/plan/usage/permission
  event handling and explicit permission card queue with Allow once/Allow
  session/Deny mapping, in-memory session rules, string/integer rpc ids,
  fail-closed absent options, and prompt/cancel cleanup.
- Quick actions Explain/Fix/Refactor/Add tests/Document with focused context
  building respecting privacy toggles, deterministic fenced code/JSON/diff
  proposal parsing, validation, multi-file diff preview, safe apply/reject/undo
  through shared history/edit transactions (Vim undo-group sync, cache/LSP/
  imports/symbols/Git/findbar updates, stale/no-op guards, rollback), and
  no-auto-apply security.
- Untrusted-output sanitization/redaction, three #548 visual states
  (`ai-chat-streaming`, `ai-permission`, `ai-diff-preview`), semantic snapshot
  `ai_panel` fields and input-script state keys/overlay assertions, fake-curl
  input-script fixture (`test/input/ai_panel.input` +
  `test/input/ai_panel_fixture/`), unit/app tests, and docs/guide/ai.md.

Implemented by #580:

- Compact panel layout (`ai_panel_draw_layout.c3`/`ai_panel_draw.c3`/`ai_panel_view_body.c3`): duplicate header `+` removed,
  tab-row `+` kept, reduced padding/gaps, idle footer hint/collapsed empty
  status row, `Send`/`Stop`/`Retry` above prompt, explicit clipped body surface
  for transcript/diff/empty states, wrapped/elided empty hints, selector rows
  displaying Agent/Model/Variant (or Provider/Model) with draw/input-aligned
  rects at 280/392 widths.
- ACP config options/variants: bounded `configOptions`/legacy `models` parsing
  on `session/new`/`session/load`, `config_option_update`, per-session model/
  effort/mode state, `session/set_config_option` request/result/error routing,
  `AiService.acp_set_config_option`, Agent-mode Agent/Model/Effort selectors,
  cycles, choosers, and idle-visible ACP notification draining; no new provider
  HTTP/API-key path.
- Slash autocomplete: built-ins (`/new`,`/clear`,`/model`,`/variant`,`/agent`,
  `/retry`,`/stop`,`/diff`,`/context`,`/help`) plus `available_commands_update`
  commands (description/input hint), filtered popup, Up/Down/Tab/Enter/Esc and
  mouse hover/click, no accidental send while navigating, `/help` status output.
- Context menus/choosers/rename: right-click session tab, transcript/diff body,
  prompt, and selectors even when unfocused; inline session rename; safe session
  delete cancelling that session's work and removing its permissions/proposals;
  transcript copy-selection/copy/copy-last/retry/stop/clear/scroll; prompt cut/copy/paste
  (UTF-8 sanitized/bounded)/select-all/clear/add-context; selector chooser lists
  and deterministic clipboard fallback.
- Focused-editor panel inset: `focus_layout_sync` combines visible-panel,
  Connections, minimap, and Git dock focus reservations, runs from workspace
  update and focused-panel frames, preserves saved focus rect/camera/target, and
  restores full focus layout when the panel closes.
- #580 tests/visual/fixture/docs: `ai-slash-menu`/`ai-context-menu`/
  `ai-focus-resize` visual states (indices 57-59; later states include `ai-model-picker` at index 60, `ai-rich-transcript` at index 61, and `update-notice` at index 69), `ai_panel` snapshot
  fields (`slash_open`, `chooser_open`, `context_menu_open`, `renaming`,
  `model`, `variant`), extended `test/input/ai_panel.input` with fake ACP agent
  (`test/input/ai_panel_fixture/bin/fake-acp`) exercising config options,
  commands, choosers, context menus, rename/delete/close, and focused/fake
  tests; updated docs/counts.


Implemented by #588:

- ACP-first panel UX: removed the Agent/Model mode toggle; the tab-row `+`
  opens a New thread chooser (ACP agents plus Built-in model when configured);
  Agent threads show Agent/Mode and Model/Effort selectors, with ACP session
  startup eager on panel open/new thread so config options load before the
  first prompt; prompts submitted while connecting are queued; `/mode` opens
  the ACP session-mode chooser; hints/errors cover missing commands and auth
  (`opencode auth login`).
- Settings organization: AI rows reordered/grouped into Agent (ACP), Built-in
  model (optional), Inline completion and limits, and Context and permissions,
  with clearer labels/descriptions (secret env renamed to API key environment
  variable; inline completion explicitly requires a valid built-in model).
- ACP config option value cap raised from 64 to 256 so OpenCode's 96-model
  select (including all OpenCode Go models) and current selection survive
  parsing; added large-list regression coverage plus eager-session/new-thread/
  mode-selector tests, updated deterministic `ai_panel.input` fixture with an
  `opencode acp` shim, docs, and AI visual goldens (62 states at that point with `ai-model-picker`
  and `ai-rich-transcript`; 66 states with the later #602 feature states, then
  69 with the theme-dropdown/far-zoom-icons/editing-ring-clip states, 70 with
  `update-notice`, 71 with #615 `ai-resume-chooser`, 72 with
  `ai-transcript-selection`, and 80 with the #679 interaction states and #676 `ai-transcript-selection-light`).

Implemented by #592:

- Selector clicks now open list choosers instead of cycling; the ACP/Built-in
  model chooser has type-to-filter search across label/description/value,
  Backspace editing, PageUp/PageDown/Home/End navigation, filtered count
  heading, scrollbar, current highlight, friendly selector label, and
  "No matching models" empty state. Added large-list/filter/keyboard tests,
  deterministic `ai_panel.input` search flow, and `ai-model-picker` visual
  state (index 60).

Implemented by #591:

- Rich transcript renderer (`src/app/ai_panel_rich*.c3`, `src/app/ai_panel_view*.c3`) and safe SGR support
  (`ai_panel_sanitize*.c3`): Markdown headings, bold/italic/inline code,
  lists (drawn bullet + ordered prefix, hanging indent), blockquotes, rules,
  safe inert links with blocked-scheme handling, fenced code blocks with
  tree-sitter syntax roles (bounded to 8 blocks/16 KiB/200 lines per frame),
  colored `diff`/`patch` blocks (headers, hunks, add/remove tool lines), and
  ANSI SGR basic/256/truecolor foreground/background, bold, dim, underline,
  inverse, reset/turn-off parsed into styled spans. Styled word/character
  wrapping preserves styles across lines; theme tokens go through contrast
  adjustment; per-line heights use pixel-based scrolled clipping; headings,
  inline code, code/diff backgrounds, blockquote bar, bullets, and underlines
  are drawn; copy transcript strips SGR to readable plain text. Incomplete
  streaming fences degrade to code blocks; dangerous links are blocked both at
  ingest/finalize and during streaming rendering. Added sanitizer/SGR/stream/
  renderer tests, `ai-rich-transcript` visual state (index 61; 92 total with later states including #629 glass/fallback/liquid/skin-dpi),
  rich Markdown/ANSI fake-ACP fixture reply and tool output, and deterministic
  script playback; updated docs/counts.

Implemented by #669:

- Panel appearance: initial component-only opacity pass applied to internal
  component/control fills (prompt, selector pills, tabs, chips, buttons, popups,
  permission cards, rows); #671 extended it to the transcript/diff response
  surface and backgrounds while panel/header/skin backgrounds stay opaque.
- Typography: bundled `assets/fonts/JetBrainsMono-Bold.ttf` (same OFL license)
  and weight-aware cached UI fonts replace the double-drawn offset bold pass in
  rich transcript spans/headings; custom UI font families fall back to regular.
- Composer layout: Agent/Model/Mode/Effort (or Provider/Model) selector controls
  initially moved from separate rows above tabs into the prompt box; #671
  compressed them into value-only footer text beside the inline action row.
- Transcript selection: drag selection over rendered rich transcript spans with
  clipped highlight rendering, `Ctrl+C` and transcript-menu `Copy selection`,
  selected-text extraction, and clearing on session switch, layout/content
  change, prompt click, or `Esc` (plain clicks still toggle collapsed activity).
  Added `ai_panel_selection.c3`, app geometry/copy tests, and the
  `ai-transcript-selection` visual state (index 71; 92 states total (86 pre-#629) with #679 interaction states, #676 `ai-transcript-selection-light`, #677 `component-states`, and #624 top-bar states). The #679 interaction states occupy indices 72-78, #676/#677 occupy 79-80, and #624 occupies 81-85.

Implemented by #676:

- AI transcript selection now uses the shared `src/ui/` selectable-text
  primitive (`text_selection.c3`, `selectable_text_layout.c3`,
  `selectable_text_wrap.c3`, `selectable_text_selection.c3`,
  `selectable_text_input.c3`, `selectable_text_draw.c3`): exact UTF-8
  hit mapping/selection offsets over
  wrapped styled transcript lines, mouse drag, double-click word, triple-click
  line, Shift+click, Shift+arrows/Home/End, Ctrl+A, Ctrl+C, clipped
  scroll-aware highlights, and shared clipboard store. Rich builder line
  metadata and drawing order are preserved; duplicate line/offset selection
  geometry was removed.
- Prompt/field navigation reuses shared UTF-8/word/line primitives (including
  prompt `Home`/`End` logical-line moves; the dead text-field selection
  highlight field/path was removed); the UI policy and surface inventory live in
  `docs/ui-architecture.md`. Added `ai-transcript-selection-light` (index 79;
  92 states total (86 pre-#629) with #677, #624, and #629 glass/fallback/liquid/skin-dpi states), primitive/app interaction tests for UTF-8, wrapping
  (including leading/trailing/all-whitespace and monotonic ranges), hit mapping,
  drag/double/triple-click, keyboard selection and non-extend Up/Down collapse,
  clipping/scroll/DPI, always-on layout sanitization, deterministic headless
  clipboard copy/read with success reporting, popup/menu/chooser/slash pointer
  priority, focus blur/prompt keys, disabled-panel guards, and copy
  sanitization. Also migrated the Markdown preview to a second readable surface
  using the shared layout/selection/clipboard primitives (rendered runs sorted
  into a whitespace-reconstructed layout, drag/double/triple/Shift-click,
  keyboard selection/copy, clipped highlights, while plain clicks still return
  to source at the clicked block).

Implemented by #671:

- Prompt footer selectors: Agent/Model/Mode/Effort (or Provider/Model) are now
  compact, darker, value-only text without titles or button backgrounds in the
  bottom-left of the prompt box beside Send/Stop/Retry; long values elide with
  `...`, chooser popups keep full width, and chooser click/right-click behavior
  is unchanged.
- Response opacity: `ai.panel_opacity` now also fades the transcript/diff
  response body surface and transcript line/span backgrounds, blending with the
  opaque panel background so the canvas never shows through.
- Updated selector helpers/tests, deterministic input-script coordinates,
  visual goldens, settings description, and docs.

Implemented by #673:

- Prompt-focused `Shift+Tab` cycles the active ACP session mode through the
  existing `AI_CYCLE_MODE` path and docs/tests cover it.
- Card body language icons use 256×256 Material/vscode-icons assets and are drawn
  only in far-zoom LOD/compact closed-card draws, not while an open card renders
  real code or grey placeholder bars; the `far-zoom-icons` visual state exercises
  the far-zoom LOD still.
- Folder selection/current outlines trace the visible body/tab silhouette
  without crossing the folder title; collapsed chips stay at their packed layout
  origin without hidden-card ghost outlines, preserving relayout/new-project
  ordering. Git/source-control commit editing handles initial delete keys,
  repeat, UTF-8 and selection replacement, dotfile names are validated and
  split safely, and Windows frame viewport/scissor reset and console UTF-8/shell
  command handling were hardened.
- Regression tests, `ai_mode` input-script assertion via Shift+Tab, and UI docs
  were updated; Windows-specific runtime verification for #640/#310 remains
  outstanding on the Linux host.

Not implemented yet (remaining follow-ups):

- Live attachment to externally owned sessions (other processes/windows/
  terminals) remains a design-only phase-2 follow-up; ACP has no standard
  discovery/attach API. Phase-1 resume-by-id via `session/load` and the project
  resume chooser are implemented in #615; `AiStoredSession` metadata remains a
  future hook for external discovery.
- Automatic retry scheduling/backoff loop (the panel Retry button resends the
  last prompt; inline retries on later explicit trigger/edit; `AiHttpRetryState`
  backoff is exposed for hosts). HTTP transport uses the system curl binary;
  there is no in-process HTTP/1.1 stack or bundled TLS.
- Provider tool-call/function-calling streaming, image/multimodal inputs,
  structured output schemas, prompt caching controls, and provider-specific
  headers beyond the defaults above. Provider cost fields are parsed when
  present in payloads; standard APIs do not return cost.
- ACP client `fs/*` and `terminal/*` methods, MCP server configuration,
  elicitation, authentication flows, session list/delete, ACP protocol v2
  (preview).
- Creating new files from AI proposals (proposals target existing project
  cards), partial hunk application, and ACP agent sandboxing (agents run with
  the user's OS permissions).

## Tests

- `test/ai_test.c3`: core types, registry defaults/lookups/command splitting/PATH
  detection, and redaction patterns.
- `test/ai_test_queue.c3`: bounded event queue and terminal-event overflow
  eviction.
- `test/ai_test_acp.c3`: ACP framing/UTF-8/oversized frames, protocol
  builders/parsers, permission parsing/classification, and initialize
  capabilities parsing.
- `test/ai_test_acp_updates.c3`: `session/update` normalization, update
  redaction/diff capture, and permission display-field redaction.
- `test/ai_acp_test.c3` + its `ai_acp_test_*.c3` slices: deterministic fake-transport client tests for initialize,
  sessions, load/replay and load-result validation, #580 `session/new`/`load`
  `configOptions` + legacy `models` parsing, `config_option_update`,
  `available_commands_update` descriptions/input hints, `session/set_config_option`
  params/result/ack/validation errors and client/session config updates, prompt
  streaming, tool calls/cache/diff capture, permission callback and event modes
  (including option-id validation), cancel, malformed/oversized input, message/
  pending/event/permission limits, timeouts, concurrent multi-session prompt
  routing/out-of-order completion, per-session timeout/error/malformed permission
  isolation, agent/event error redaction, write-failure cleanup, transport close
  callbacks, EOF/transport loss, restart backoff, synchronized limit updates, and
  threaded fake inbound framing. POSIX `sh` helper process
  tests exercise real spawn/stdio/stderr redaction, child reaping (waitpid
  ECHILD check), and are explicitly skipped on Windows with a reported reason.
- `test/ai_http_test_*.c3` slices: deterministic provider request payload tests for
  Anthropic, OpenAI, OpenAI-compatible endpoint normalization (Ollama/LM
  Studio/vLLM, optional local auth), and Gemini; context/message serialization
  including all context kinds, endpoint overrides, capability checks, call-time
  secret lookup/missing-secret errors, and invalid URL/header rejection. Canned
  SSE/JSON stream tests cover split UTF-8/SSE lines and arbitrary chunking,
  multiple text/thought deltas, usage tokens and optional cost (including
  root/empty-usage cost parsing), `[DONE]`/message_stop/finishReason completion,
  empty/truncated streams, malformed UTF-8 lines/JSON, oversized lines/events,
  malformed/oversized/too-many HTTP response headers, interim `1xx` response
  heads, HTTP 401/403/429/500/425 error bodies (JSON and malformed, including
  type-over-status precedence cases) with redaction/retryable flags, provider
  error events, `usage.cost_currency` redaction, SSE event-list cleanup on
  chunk/EOF parse failures under heap allocation/ASAN, cancellation mid-stream
  and generation mismatch, expired buffered deadlines and bounded `pump`
  chunks, `set_transport` cleanup while active, timeouts, transport
  loss/errors, start failure, bounded event queue/dropped accounting, request
  body limit and body newline/NUL validation, retry policy/backoff bounds, curl
  config/header/body quoting and validation, 0600 temp file
  permissions/cleanup/collision retry/removal-failure retention, small stderr
  tail caps, missing-curl error, and recordings from the deterministic fake
  transport in `test/ai_http_fake.c3`. POSIX-only fake curl helper scripts
  exercise real process spawn, argv/config/secret separation, temp cleanup,
  stderr bounded redaction, child reaping, cancellation, restart, stop, and
  exit-code errors; the test reports an explicit `[SKIP]` on Windows. All tests
  run without network or real credentials (only isolated test env vars and fake
  curl scripts are used).
- `test/ai_config_test.c3` and its `test/ai_config_test_*.c3` slices (#571): runtime config resolution overrides/defaults/
  validation (provider/model/agent/capabilities/context/privacy/permissions),
  env-var secret lookup and missing-secret reporting without value leakage,
  disabled lazy service lifecycle and tracking-allocator assertions (zero
  allocations for disabled init/apply/pump/take and enabled idle
  apply/pump/take; no clients/transports/threads/processes before explicit
  requests), fake HTTP request/pump/cancel/config-reload cleanup, fake ACP
  attach/session/prompt/integer-and-string-ID permission responses (including
  invalid-option fail-closed)/cancel/stop cleanup, attached empty-command
  restart, ACP validation and POSIX fake-agent process start/stop cleanup
  (explicit Windows skip).
- `test/ai_settings_test.c3` (#571): AI spec defaults/options/descriptions/page
  mapping (`Integrations`/group `AI`), global-only layer enforcement and change
  consumption (including `value_in` project-AI guard), project `ai` config
  ignored with warning while non-AI project values apply, secret value/env-name
  rejection and unsupported secret-key warnings without echoing values, global
  config roundtrip, and project save omitting `ai`.
- `test/ai_foundation_test.c3` (#547/#548): app command handlers for disabled AI
  and enabled inline/panel commands, leaving service lazy/idle. Existing
  `test/commands_test.c3`, `test/keymap_test.c3`,
  `test/settings_panel_test_keys.c3`, and `test/settings_panel_test_pages.c3`
  add AI command metadata/enabled/keymap-no-conflict, AI page rows/global-only
  settings-panel save scope, real edit/Enter `secret_env` rejection (warning, no
  secret stored, global routing) and valid env-name save, and updated
  command/group counts while preserving existing coverage.
- `test/ai_inline_test.c3` plus its `test/ai_inline_test_*.c3` slices and
  `test/ai_inline_test_helpers.c3` (#547): privacy
  skip patterns/outside-root/attached allow/toggles/budgets/UTF-8 truncation,
  completion normalization (fences, CRLF, empty/invalid/oversized/lines),
  ghost geometry/theme token, state machine/debounce 0 & >0/explicit trigger,
  cancellation on cursor/selection/card/type/mode/settings/blur/stop,
  settings reloads clearing active PENDING state with model/provider/context/
  max-token changes, stale-generation event filtering, chunked SSE streaming
  across pumps, event-queue overflow >1024 deltas clearing with `LIMIT` error,
  start-failure error selection preserving cancelled/unrelated events,
  timeout/retryable/redacted error/limit/empty errors, context request body
  gating/imports/diagnostics/open-files/secret exclusion, command metadata/
  rebind/input dispatch, Tab/Esc/Ctrl+Right/word partial accept, selection
  replacement, non-Vim parity, Vim Insert/Normal undo/redo/dot-repeat/Esc
  reject/Replace rejection, LSP didChange/highlight/findbar/content-change
  commit coverage, input-script snapshot keys, and disabled idle
  tracking-allocator zero-allocation coverage. `test/input/ai_inline.input`
  (with `ai_inline_config.json`, `ai_inline_fixture/demo.txt`, and
  `ai_inline_fake_curl.sh`) covers trigger/ghost/reject/Tab/word/undo
  deterministically using a fake curl executable and isolated config.
- `test/ai_panel_test.c3` and its `test/ai_panel_test_*.c3` slices (#548):
  untrusted-output sanitizer/streaming split
  escapes/HTML/script/links/bidi/line cap (including split UTF-8/terminal
  sequences and prompt paste CSI/OSC/DCS/APC/PM/SOS stripping); proposal parsing
  full file/JSON edits/unified patch/invalid path/malformed JSON/no proposal,
  malformed path leak checks, sanitized proposal paths/usage, patch/edit apply
  validation and line diff; panel state prompt/UTF-8/selection/history/
  chips/transcript bounds/tool field caps/accounted bytes/eviction/underflow/
  usage/redaction; permission key collision, full raw-field SHA-256 session rule
  key over long fields/markup/secret redaction, sanitized permission fields,
  deterministic fake ACP event flow (initialize/session/prompt/thought/text/
  tool diff/plan/usage, string and integer permission ids, allow once/session/
  deny/invalid fail-closed, remembered session rules, multiple pending queue,
  prompt-done/cancel cleanup, session switch/load, same-pump multi-session
  session/new and out-of-order prompts, long-request session rule prompting
  again); tool-call raw correlation keys for secret/HTML/bidi/>256-byte ids;
  finalized streaming transcript cap/eviction after expansion; strict event
  routing/generation validation including stale `INITIALIZED`, pending prompt/
  context clearing, idle no-work, ACP create/send/load/limit/disconnect failure
  cleanup, scoped cancel and queued event isolation.
- `test/ai_panel_persist_test.c3` (#614): session persistence round-trip
  (metadata, transcript entries/tool fields, history, chip metadata, config
  options, usage/duration, error/status, scroll/pinned), redaction of tampered
  and saved secrets, proposal metadata-only storage, corrupt/version/type
  fallback, oversized-file rejection, cap enforcement and on-disk pruning,
  interrupted and missing-agent restore states, and removal of the file when no
  sessions remain.
- `test/ai_panel_persist_app_test.c3` (#614): app-level throttled dirty tick,
  reopen restore, project switch save/detach, Project Data reset clearing,
  disabled setting behavior, and `test/input/ai_panel_persist.input` parse
  coverage for restored-session assertions.
- `test/ai_panel_resume_test.c3` (#615): resume chooser discovery/list/filter/
  manual id, `session/load` attach and config-option update, reuse of an
  already connected session, active-session conflict rejection, load error
  routing/cleanup, unsupported `loadSession` rejection without `session/new`
  fallback, invalid id rejection, `/resume <id>` (or `/resume <id> <project-path>` for an uncataloged id) slash path, bounded
  `session/load` timeout, and `test/input/ai_panel_resume.input` parse
  coverage.
- `test/ai_panel_app_test.c3` and its `test/ai_panel_app_test_*.c3` slices
  (#548/#591): app fake-HTTP model streaming
  sanitization/usage/retry; overlapping model request rejection; event-queue
  dropped/overflow error handling; settings/workspace client reset reconciliation
  and disabled cleanup; inline ghost + panel coexistence, AI_STOP clearing both,
  settings teardown resetting both; quick action
  context/flags/proposal diff preview/apply/undo via history + Vim undo group
  sync/markdown/highlight/cursor bounds/dirty; multi-file patch apply/undo;
  reject/stale/no-op/invalid diff/path/patch/unknown file; disabled hidden
  diff/permission actions and disabled AI_STOP cleanup; diff modal prompt-key
  blocking, Escape/reopen and pending-proposal cycle/older-pending selection
  (`Diff` button/`Ctrl+Shift+D`); hover-over-focused-panel not consuming global
  shortcuts while panel wheel/actions and handled keys do; tab overflow
  visibility/cycling for 16 sessions; outside-click unfocus/pass-through;
  transcript display-line allocator cleanup; agent quick action + ACP
  permission fail-closed UI; missing curl/agent errors/redaction; chips add/
  remove/privacy filtering. #580 adds slash matching/navigation/builtin actions,
  prompt/transcript/session context menus with deterministic clipboard
  cut/copy/paste/UTF-8/max-bytes, #676 transcript select/copy/paste/send,
  inline rename, selector right-click/open
  choosers, safe session delete cancelling work/removing permissions/proposals,
  fake ACP config-option cycle/chooser/`set_config_option`/update/error routing,
  idle notification draining, focus-list resize/restore checks, and #591 rich
  transcript layout coverage (Markdown headings/bold/italic/inline code/lists/
  quotes/rules/links/blocked links, highlighted c3/diff code blocks, ANSI SGR
  styles/background/inverse/dim/underline, unclosed streaming fence, styled
  wrapped spans/column bounds, and raw streaming unsafe-link blocking).
- `test/input_script_test_assets.c3` (#548/#580): parses `test/input/ai_panel.input`
  and validates the `ai-panel` overlay plus state keys (`ai_sessions`,
  `ai_active_session`, `ai_entries`, `ai_streaming`, `ai_permissions`,
  `ai_proposals`, `ai_diff`, and #580 `ai_slash_open`, `ai_chooser_open`,
  `ai_context_menu_open`, `ai_renaming`, `ai_model`, `ai_variant`).
  `test/ai_panel_persist_app_test.c3` parses
  `test/input/ai_panel_persist.input` and its
  `test/input/ai_panel_persist_fixture/` restored project session file
  (`ai-sessions.json`), validating restored session count, entries, model, and
  variant assertions/snapshot.
- `test/ai_inline_test_integration.c3` (#547):
  `test_ai_inline_input_script_asset_parses`
  parses `test/input/ai_inline.input` and validates its ghost state keys; these
  unit tests are parse/assertion coverage only. Full deterministic playback of
  `test/input/ai_panel.input` and `test/input/ai_inline.input` is a
  manual/CI-style command using isolated `HOME`/`XDG_CONFIG_HOME` and fake curl/
  ACP fixtures (`test/input/ai_panel_fixture/` with project `project/`, fake
  `curl`, and fake ACP agent `fake-acp`; `test/input/ai_inline_config.json` +
  `ai_inline_fixture/demo.txt` + `ai_inline_fake_curl.sh`), documented in
  `docs/guide/ai.md` and the script headers. The #580 fixture advertises
  `configOptions` (model/effort/mode), `available_commands_update`, and
  `session/set_config_option` responses so the extended script covers Agent
  config selectors/choosers and slash/context menus end to end. The #614
  fixture (`test/input/ai_panel_persist_fixture/`) seeds
  `.yun/ai-sessions.json` and `test/input/ai_panel_persist.input` asserts the
  restored session opens with its transcript and model/variant selectors.
  `test/input/ai_panel_resume.input` reuses that fixture plus the fake ACP
  agent on `PATH` to open `/resume`, choose the persisted session, and verify
  `session/load` connection/config-option update (`resume-chooser`/`resumed`
  snapshots).
- `test/visual_suite_test_manifest.c3` (#547/#548/#580/#591/#592/#615/#676/#677/#679/#624):
  asserts 92 visual states including `ai-ghost` (index 53) and #629 glass/fallback/liquid/skin-dpi states, `ai-chat-streaming`,
  `ai-permission`, `ai-diff-preview`, `ai-slash-menu`, `ai-context-menu`,
  `ai-focus-resize`, #615 `ai-resume-chooser` (index 70),
  `ai-transcript-selection` (index 71), #679 interaction states (indices 72-78),
  #676 `ai-transcript-selection-light` (index 79), #677 `component-states`
  (index 80), and #624 top-bar states (indices 81-85);
  `test/visual_suite_test.c3` snapshot JSON validates
  `overlays.ai_panel`, every `ai_panel` object field (including `slash_open`,
  `chooser_open`, `context_menu_open`, `renaming`, `model`, `variant`), and
  conditional `ai_ghost` fields (`visible`, `text`, `cursor`);
  `test/visual_suite_test_output.c3` covers stale-output cleanup and output
  path/string helpers.

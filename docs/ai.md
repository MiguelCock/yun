# AI core, settings, runtime service, and ACP agents

Yun's AI foundation lives in `src/ai/` (`module yun::ai`). It provides provider/model
metadata, normalized message and streaming-event types, bounds, secret redaction,
a bounded event queue, a stdio Agent Client Protocol (ACP) client for external
coding agents, and an HTTP/SSE model-provider transport with adapters for
Anthropic, OpenAI, OpenAI-compatible local endpoints, and Google Gemini. Real
HTTPS/TLS is delegated to the system `curl` executable; the repository does not
link an HTTP or TLS library.

The shared foundation also includes the global-only AI settings/config section
(disabled by default), resolved runtime configuration, a lazy runtime service,
command IDs/handlers, and inline completion ghost text (#547). The chat/agent
panel UI (#548) remains a follow-up built on this foundation. No AI network
request or agent process runs at startup or while AI is disabled.

## Architecture

| file | responsibility |
| --- | --- |
| `src/ai/types.c3` | Capability flags, provider/model/agent/storage types, messages/context, normalized events/usage/errors, cancellation generations, default limits. |
| `src/ai/registry.c3` | Default providers, models, and ACP agent profiles; lookups; command splitting; PATH-based executable detection. |
| `src/ai/redact.c3` | Secret redaction for logs, error messages, stderr, and emitted model/agent event fields. |
| `src/ai/queue.c3` | Bounded event queue with terminal-event priority (newest DONE/ERROR retained within capacity), overflow/drop accounting, and targeted error-event removal. |
| `src/ai/http.c3` | HTTP request/response/transport types, URL/header/request validation, header parsing, status/error/retryable classification, explicit retry policy/state, and secret-aware redaction helper. |
| `src/ai/http_sse.c3` | Bounded SSE line/event parser with split UTF-8/CRLF support, multi-line data accumulation, comments, malformed/oversized accounting, and EOF flushing. |
| `src/ai/http_request.c3` | Provider request builders for Anthropic, OpenAI/OpenAI-compatible, and Gemini: endpoint normalization, message/context serialization, capability checks, and call-time secret environment lookup. |
| `src/ai/http_stream.c3` | Provider SSE/JSON stream normalizers into `AiEvent`/`AiUsage`/`AiError` (text/thought deltas, usage/cost, stop reason, `[DONE]`, provider errors). |
| `src/ai/http_error.c3` | HTTP error-status and provider error-object classification/redaction, including malformed error bodies. |
| `src/ai/http_curl_config.c3` | Curl config/argv construction, config value quoting/validation, strict 0600 POSIX temp file creation/writing, and idempotent temp removal. |
| `src/ai/http_curl.c3` | Curl process transport: shell-free spawn, bounded streamed stdout/stderr capture, cancellation/termination/reaping, restart/stop/destroy, and temp cleanup. |
| `src/ai/http_client.c3` | `AiHttpClient`: request/cancel generations, response header parsing, streaming pump, SSE/provider parsing, bounded event queue, request timeout, retry state, and cleanup. |
| `src/ai/config.c3` | `AiRuntimeConfig`: resolves effective settings and registry metadata with owned strings, call-time secret env lookup, validation errors, context/privacy and permission flags, and curl/agent availability helpers. |
| `src/ai/service.c3` | `AiService`: lazy shared runtime controller wrapping `AiHttpClient`, `AiCurlTransport`, `AcpClient`, and the resolved config with request/take/cancel/stop/permission APIs. |
| `src/ai/acp_frame.c3` | ACP stdio framing (newline-delimited JSON), UTF-8 validation, size limits. |
| `src/ai/acp_protocol.c3` | JSON-RPC builders, initialize capabilities, session/prompt/cancel params, result parsing. |
| `src/ai/acp_permissions.c3` | Permission request parsing/classification, pending permission and tool-call cache client helpers. |
| `src/ai/acp_updates.c3` | `session/update` streaming event normalization. |
| `src/ai/acp_client.c3` | `AcpClient` state and lifecycle: init, start/attach, stop/shutdown, restart, generators. |
| `src/ai/acp_requests.c3` | Outgoing request/response helpers and session/prompt/cancel calls. |
| `src/ai/acp_process.c3` | ACP process transport, reader/stderr threads, bounded channel plumbing. |
| `src/ai/acp_handle.c3` | Incoming JSON-RPC dispatch: responses, notifications, agent requests, permissions. |
| `src/ai/acp_runtime.c3` | Pump loop, timeouts, transport-loss detection, restart backoff, event access. |
| `src/ai/inline.c3` | Inline completion privacy/path skip rules, UTF-8-safe truncation, bounded deterministic context/prompt builder (`AiInlinePrompt`), completion normalization/fence stripping, bounded size/line limits, and word-accept length helper. |
| `src/app/ai_inline.c3` | Inline completion app state/lifecycle (`AiInlineState`), request generations/target snapshot validation, auto-debounce after edits, explicit trigger, streaming event pump (TEXT_DELTA/PROMPT_DONE/ERROR), bounded stream/ghost text, and safe error notifications. |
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
  redacted message), `AiEvent` (`INITIALIZED`, `SESSION_READY`, text/thought/user
  deltas, tool call and update with optional `has_diff`/`diff_path`/
  `diff_old_text`/`diff_new_text`, `PLAN`, `USAGE`, `PERMISSION_REQUEST`,
  `PROMPT_DONE`, `ERROR`).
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
- Service/runtime API: `AiService` (`src/ai/service.c3`) is the lazy shared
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
| `request_timeout_ms` | 120000 | ACP request timeout; HTTP total request deadline checked in `pump(now_ms)` (`0` disables HTTP timeout). |
| `max_restart_failures` | 5 | ACP initialize/spawn failures before stopping. |

Additional HTTP bounds are constants: response header block 64 KiB and 256
header entries (`AI_HTTP_DEFAULT_MAX_HEADER_BYTES`/`AI_HTTP_MAX_HEADER_COUNT`),
HTTP error body 64 KiB, curl stderr tail 8 KiB, curl stdout read chunk 4 KiB, and
retry policy defaults (`AI_HTTP_DEFAULT_RETRY_MAX_ATTEMPTS = 3`,
`AI_HTTP_DEFAULT_RETRY_BASE_MS = 500`, `AI_HTTP_DEFAULT_RETRY_MAX_MS = 8000`).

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

## Settings, config, and project trust (#571)

AI settings live in the `ai` section of the global config
(`<OS config dir>/yun/config.json`) and under **Settings → Integrations → AI**
(the group heading is `AI`). They are disabled by default and remain
backward-compatible with configs that have no `ai` section.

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

`AiService` (`src/ai/service.c3`) is the single lazy runtime owner shared by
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
  `acp_prompt`, `acp_prompt_with_context`, `respond_permission(AcpRpcId rpc_id, option_id, cancelled)`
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
  HTTP only when `needs_pump()` is true. Disabled/idle inline completion does no
  work or allocation; inline ghost text is drawn through the normal editor draw
  path, and visual state `ai-ghost` is captured deterministically.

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
  ghost and cancels any pending request. Commands remain unbound by default and
  can be rebound from **Settings → Keys** or `keymap`; the input path honors
  bound chords in the `Editor` context. When AI is disabled all AI commands
  notify the disabled message without starting requests.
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
layout, scroll, or dirty state. `ai-ghost` is the 54th visual state (fake
in-process transport in the visual suite; existing 53 states are unchanged).
`test/ai_inline_test.c3` covers skip/budget/UTF-8/normalize/geometry, state
machine/debounce/cancel/stale generations, errors/timeout/limits, context
toggles, command rebinding, Tab/Esc/Ctrl+Right/word accept, selection replace,
Vim Insert/Normal/undo/dot-repeat/reject, LSP/findbar commits, and idle
zero-allocation checks. `test/input/ai_inline.input` with
`test/input/ai_inline_config.json`, `test/input/ai_inline_fixture/demo.txt`, and
`test/input/ai_inline_fake_curl.sh` exercises trigger/ghost/reject/Tab/word
accept/undo through isolated global config and PATH.

## AI commands (#571, #547)

AI commands are in command group `AI`. All default shortcuts are unbound to
avoid conflicts with existing editor/Vim/canvas bindings; bind them from
**Settings → Keys** or `keymap` using the command names below. They are
available in the command palette (inline/quick commands require a focused
buffer). `Tab`, `Esc`, and `Ctrl+Right` are built-in ghost-text behavior only
while a ghost is visible, not keymap bindings.

| command id | command name | context | current handler (#547/#571) |
| --- | --- | --- | --- |
| `AI_INLINE_TRIGGER` | `ai_inline_trigger` | Editor | Explicit immediate inline request; disabled/secret/unconfigured paths notify safely. |
| `AI_INLINE_ACCEPT` | `ai_inline_accept` | Editor | Accept full visible ghost via shared commit/history path; notify when none/disabled. |
| `AI_INLINE_ACCEPT_WORD` | `ai_inline_accept_word` | Editor | Accept through first word, leaving any remainder ghost; notify when none/disabled. |
| `AI_INLINE_REJECT` | `ai_inline_reject` | Editor | Cancel pending request/debounce and clear ghost; notify when nothing to reject. |
| `AI_TOGGLE_PANEL` | `ai_toggle_panel` | Global | Notify panel unavailable until #548; notify disabled when AI is off. |
| `AI_STOP` | `ai_stop` | Global | Clears inline state/cancels active request, calls `AiService.stop()`, and notifies “AI stopped”; disabled when AI is off. |
| `AI_NEW_SESSION` | `ai_new_session` | Global | Notify sessions unavailable until #548; notify disabled when AI is off. |
| `AI_QUICK_EXPLAIN` | `ai_quick_explain` | Editor | Notify quick actions unavailable until #548; disabled when AI is off. |
| `AI_QUICK_FIX` | `ai_quick_fix` | Editor | Notify quick actions unavailable until #548; disabled when AI is off. |
| `AI_QUICK_REFACTOR` | `ai_quick_refactor` | Editor | Notify quick actions unavailable until #548; disabled when AI is off. |
| `AI_QUICK_ADD_TESTS` | `ai_quick_add_tests` | Editor | Notify quick actions unavailable until #548; disabled when AI is off. |
| `AI_QUICK_DOCUMENT` | `ai_quick_document` | Editor | Notify quick actions unavailable until #548; disabled when AI is off. |

Disabled commands notify `AI is disabled; enable it in Settings > Integrations`
without allocating service resources or starting agents/requests.

## Security, trust, and privacy

- **AI is off by default** via settings (`ai.enabled = false`) and
  `AiSettings`/`AiService` disabled behavior; no startup request, process,
  thread, or transport allocation occurs while off. Inline completion (#547)
  checks the enabled/inline/configured gates before any request or context
  allocation; #548 must preserve this default too.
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
- **Untrusted content**: messages, tool titles, paths, commands, plans,
  notices, model deltas, and Markdown from remote providers/agents must be
  treated as untrusted by UI code (#548): sanitize/disable raw HTML and scripts,
  avoid automatic link/remote resource activation, reveal
  bidirectionally-hidden characters, and neutralize terminal control sequences
  before display. None of that content is executed by the client in this slice.
- **Project trust (enforced in #571)**: the entire `ai` config section is
  global-only. Project `.yun/config.json` values for `ai` are ignored with a
  clear warning, and project settings saves omit the section. Project config
  cannot override executable paths/commands, endpoints, secret environment
  names, or auto-approval of reads/writes/commands; those belong to global user
  settings. Permission policy remains user-controlled and default-deny (all
  auto-approve flags default to `false`).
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
  lifecycle/settings/pump wiring, and AI command IDs with safe disabled/
  unavailable stubs and no default shortcut conflicts.

Implemented by #547:

- `src/ai/inline.c3` deterministic bounded context builder/privacy skip rules/
  UTF-8-safe truncation/size-token planning and completion normalizer;
  `src/app/ai_inline*.c3` per-card target/generation state machine, explicit and
  debounced triggers, cancellation/stale-event handling, HTTP event streaming
  (TEXT_DELTA only), safe notifications, and shared-history acceptance including
  word-accept remainder handling and Vim Insert/Normal integration;
  `src/editor/inline.c3` clipped ghost rendering with the `editor_ghost` theme
  token; wired `AI_INLINE_TRIGGER`/`ACCEPT`/`ACCEPT_WORD`/`REJECT`; deterministic
  tests, input script with fake curl, and 54th visual state `ai-ghost`.

Not implemented yet (later slices):

- Chat/agent panel UI, sessions/persistence, context chips, permission cards,
  quick-action diff preview/apply/undo (#548); model/agent selectors and
  panel visual states/input scripts.
- Automatic retry scheduling/backoff loop (host uses `AiHttpRetryState` and
  decides retries; cancellation generations must be respected). HTTP
  transport uses the system curl binary; there is no in-process HTTP/1.1 stack
  or bundled TLS.
- Provider tool-call/function-calling streaming, image/multimodal inputs,
  structured output schemas, prompt caching controls, and provider-specific
  headers beyond the defaults above. Provider cost fields are parsed when
  present in payloads; standard APIs do not return cost.
- ACP client `fs/*` and `terminal/*` methods, MCP server configuration,
  elicitation, authentication flows, session list/delete, and session
  persistence I/O.
- ACP protocol v2 (preview).

Next wiring expected from #548: chat panel consuming
`AiService`/`AcpClient`/`AiHttpClient` events and rendering permission cards;
shared diff/edit/undo transaction; Markdown/terminal-sanitized rendering; retry
UX using the exposed retryable/backoff state; editor/panel change listeners that
keep the command IDs, settings keys, trust rules, and disabled-by-default
behavior. Inline completion (#547) already uses the shared HTTP client and
should be coordinated with #548 because both share the single `AiService` HTTP
request slot/event queue.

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
- `test/ai_http_test.c3`: deterministic provider request payload tests for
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
- `test/ai_config_test.c3` (#571): runtime config resolution overrides/defaults/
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
- `test/ai_foundation_test.c3` (#571): app command handlers for disabled AI and
  enabled unavailable stubs, leaving service lazy/idle. Existing
  `test/commands_test.c3`, `test/keymap_test.c3`, and
  `test/settings_panel_test.c3` add AI command metadata/enabled/keymap-no-
  conflict, AI page rows/global-only settings-panel save scope, real
  edit/Enter `secret_env` rejection (warning, no secret stored, global routing)
  and valid env-name save, and updated command/group counts while preserving
  existing coverage.
- `test/ai_inline_test.c3` + `test/ai_inline_test_helpers.c3` (#547): privacy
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

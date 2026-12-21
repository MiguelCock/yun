module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::os::env;
import yun::ai;
import yun::card;
import yun::editor;
import yun::imports;
import yun::input;
import yun::lsp;
import yun::project;
import yun::text;
import yun::vim;

enum InlineGhostPhase : int
{
	HIDDEN,
	PENDING,
	VISIBLE,
}

struct AiInlineState
{
	Allocator allocator;
	bool initialized;
	InlineGhostPhase phase;
	String ghost_text;
	DString stream;
	bool stream_initialized;
	int stream_lines;
	int target_card;
	usz target_identity;
	usz target_edit_count;
	usz target_length;
	usz target_cursor;
	usz target_anchor;
	long generation;
	long request_id;
	long request_generation;
	ulong request_dropped_base;
	ulong config_resolve_base;
	bool request_active;
	bool debounce_scheduled;
	long debounce_due_ms;
	bool error_notified;
	int last_error_kind;
	bool last_error_retryable;
	ulong requests_started;
	ulong completions_shown;
	ulong stale_events;
	ulong errors;
	ulong cancellations;
	bool obs_valid;
	int obs_card;
	usz obs_identity;
	usz obs_edit_count;
	usz obs_length;
	usz obs_cursor;
	usz obs_anchor;
	vim::Mode obs_vim_mode;
	bool obs_vim_valid;
}

fn void AiInlineState.init(&self, Allocator allocator)
{
	*self = { };
	self.allocator = allocator;
	self.initialized = true;
	self.phase = InlineGhostPhase.HIDDEN;
	self.target_card = -1;
	self.request_id = -1;
	self.last_error_kind = (int)AiErrorKind.NONE;
	self.obs_card = -1;
}

fn void AiInlineState.destroy(&self)
{
	if (!self.initialized) return;
	if (self.ghost_text.len > 0) self.ghost_text.free(self.allocator);
	self.ghost_text = "";
	if (self.stream_initialized)
	{
		self.stream.free();
		self.stream_initialized = false;
	}
	self.phase = InlineGhostPhase.HIDDEN;
	self.request_active = false;
	self.debounce_scheduled = false;
	self.initialized = false;
}

fn bool ai_inline_has_work(AiInlineState* st)
{
	return st != null
		&& (st.phase != InlineGhostPhase.HIDDEN || st.request_active || st.debounce_scheduled || st.ghost_text.len > 0);
}

fn void ai_inline_reset_target(AiInlineState* st)
{
	st.target_card = -1;
	st.target_identity = 0;
	st.target_edit_count = 0;
	st.target_length = 0;
	st.target_cursor = 0;
	st.target_anchor = 0;
}

fn void ai_inline_release_stream(AiInlineState* st)
{
	if (st.stream_initialized)
	{
		st.stream.free();
		st.stream_initialized = false;
	}
	st.stream_lines = 0;
}

fn void ai_inline_clear(App* app)
{
	if (!app || !app.ai_inline) return;
	AiInlineState* st = app.ai_inline;
	if (st.request_active)
	{
		st.request_active = false;
		st.cancellations++;
		if (app.ai) app.ai.cancel_http();
	}
	ai_inline_release_stream(st);
	if (st.ghost_text.len > 0)
	{
		st.ghost_text.free(st.allocator);
		st.ghost_text = "";
	}
	st.phase = InlineGhostPhase.HIDDEN;
	st.request_id = -1;
	st.request_generation = 0;
	st.request_dropped_base = 0;
	st.config_resolve_base = 0;
	st.debounce_scheduled = false;
	st.debounce_due_ms = 0;
	ai_inline_reset_target(st);
	st.generation++;
}

fn FileCard* ai_inline_focused_buffer_card(project::Project* project)
{
	if (!project) return null;
	int index = project.focused;
	if (index < 0 || index >= (int)project.cards.len()) return null;
	FileCard* card = &project.cards[index];
	if (!card.open || card.preview || !card.buffer) return null;
	return card;
}

fn bool ai_inline_ui_editing(App* app)
{
	if (!app || !app.project || !app.ui_mode || *app.ui_mode != UiMode.EDIT) return false;
	return ai_inline_focused_buffer_card(app.project) != null;
}

fn bool ai_inline_vim_ok(App* app)
{
	if (!editor::settings().vim_mode) return true;
	if (!app || !app.project) return false;
	vim::Mode mode = app.project.vim_state.mode;
	return mode == vim::Mode.INSERT || mode == vim::Mode.NORMAL;
}

fn ai::AiRuntimeConfig* ai_inline_active_config(App* app)
{
	if (!app || !app.ai || !app.ai.enabled()) return null;
	ai::AiRuntimeConfig* cfg = app.ai.runtime_config();
	if (!cfg || !cfg.enabled || !cfg.inline_completion) return null;
	return cfg;
}

fn bool ai_inline_env_present(String name)
{
	if (name.len == 0) return false;
	bool present = false;
	@pool()
	{
		String? value = env::get_var(tmem, name);
		if (try text = value)
		{
			if (text.len > 0) present = true;
		}
	};
	return present;
}

fn bool ai_inline_config_auto_ready(ai::AiRuntimeConfig* cfg)
{
	if (!cfg || !cfg.enabled || !cfg.inline_completion) return false;
	if (!cfg.has_provider || cfg.provider_id.len == 0 || cfg.model_id.len == 0 || cfg.endpoint.len == 0)
	{
		return false;
	}
	if (!cfg.provider_capabilities.has(
		AiCapability.INLINE_COMPLETION
	) || !cfg.provider_capabilities.has(AiCapability.STREAMING))
	{
		return false;
	}
	if (cfg.has_model && (!cfg.model_capabilities.has(
		AiCapability.INLINE_COMPLETION
	) || !cfg.model_capabilities.has(AiCapability.STREAMING)))
	{
		return false;
	}
	if (cfg.provider_requires_secret && !ai_inline_env_present(cfg.secret_env)) return false;
	return true;
}

fn bool ai_inline_target_matches(App* app, AiInlineState* st)
{
	if (!app || !app.project || !st) return false;
	int index = app.project.focused;
	if (index != st.target_card) return false;
	FileCard* card = ai_inline_focused_buffer_card(app.project);
	if (!card) return false;
	if (card.buffer.identity != st.target_identity) return false;
	if (card.buffer.edit_count != st.target_edit_count) return false;
	if (card.buffer.length() != st.target_length) return false;
	if (card.cursor != st.target_cursor || card.selection_anchor != st.target_anchor) return false;
	return true;
}

fn void ai_inline_snapshot_target(AiInlineState* st, project::Project* project, FileCard* card)
{
	st.target_card = project.focused;
	st.target_identity = card.buffer.identity;
	st.target_edit_count = card.buffer.edit_count;
	st.target_length = card.buffer.length();
	st.target_cursor = card.cursor;
	st.target_anchor = card.selection_anchor;
}

fn void ai_inline_observe_now(App* app, FileCard* card)
{
	if (!app || !app.ai_inline || !app.project || !card || !card.buffer) return;
	AiInlineState* st = app.ai_inline;
	st.obs_valid = true;
	st.obs_card = app.project.focused;
	st.obs_identity = card.buffer.identity;
	st.obs_edit_count = card.buffer.edit_count;
	st.obs_length = card.buffer.length();
	st.obs_cursor = card.cursor;
	st.obs_anchor = card.selection_anchor;
	st.obs_vim_mode = app.project.vim_state.mode;
	st.obs_vim_valid = true;
}

fn void ai_inline_report_error(
	App* app,
	AiInlineState* st,
	AiErrorKind kind,
	bool retryable,
	String message,
	bool force
)
{
	if (!st || kind == AiErrorKind.CANCELLED) return;
	st.last_error_kind = (int)kind;
	st.last_error_retryable = retryable;
	st.errors++;
	if (st.error_notified && !force) return;
	st.error_notified = true;
	if (!app || !app.notifier) return;
	@pool()
	{
		String base     = message.len > 0 ? message : ai::ai_inline_error_kind_name(kind);
		String redacted = ai::ai_redact_text(tmem, base);
		if (redacted.len == 0) redacted = ai::ai_inline_error_kind_name(kind);
		String suffix = retryable ? " (retryable)" : "";
		app.notifier.push(string::format(tmem, "AI inline completion failed: %s%s", redacted, suffix));
	};
}

fn bool ai_inline_start_request_now(App* app, bool explicit_action, long now_ms)
{
	if (!app || !app.ai_inline) return false;
	AiInlineState* st        = app.ai_inline;
	ai::AiRuntimeConfig* cfg = ai_inline_active_config(app);
	if (!cfg)
	{
		if (explicit_action)
		{
			ai_inline_report_error(app, st, AiErrorKind.CONFIG, false, "AI inline completion is disabled", true);
		}
		return false;
	}
	if (explicit_action)
	{
		AiError error = { };
		bool ok       = cfg.validate_provider(AiCapability.INLINE_COMPLETION, &error);
		if (!ok)
		{
			ai_inline_report_error(app, st, error.kind, error.retryable, error.message, true);
			error.destroy(app.ai.allocator);
			return false;
		}
		error.destroy(app.ai.allocator);
		if (cfg.provider_requires_secret && !ai_inline_env_present(cfg.secret_env))
		{
			@pool()
			{
				ai_inline_report_error(
					app,
					st,
					AiErrorKind.CONFIG,
					false,
					string::format(tmem, "missing AI credential environment variable: %s", cfg.secret_env),
					true
				);
			};
			return false;
		}
	}
	else if (!ai_inline_config_auto_ready(cfg))
	{
		return false;
	}
	if (!input::window_focused() || !ai_inline_ui_editing(app) || !ai_inline_vim_ok(app))
	{
		if (explicit_action)
		{
			ai_inline_report_error(
				app,
				st,
				AiErrorKind.CONFIG,
				false,
				"AI inline completion requires an active editor",
				true
			);
		}
		return false;
	}
	FileCard* card = ai_inline_focused_buffer_card(app.project);
	if (!card || !card.buffer)
	{
		if (explicit_action)
		{
			ai_inline_report_error(
				app,
				st,
				AiErrorKind.CONFIG,
				false,
				"AI inline completion requires an active editor",
				true
			);
		}
		return false;
	}
	if (ai::ai_inline_is_secret_path((String)card.path))
	{
		if (explicit_action)
		{
			ai_inline_report_error(
				app,
				st,
				AiErrorKind.CONFIG,
				false,
				"AI inline completion is not available for sensitive or excluded files",
				true
			);
		}
		return false;
	}
	ai_inline_release_stream(st);
	if (st.ghost_text.len > 0)
	{
		st.ghost_text.free(st.allocator);
		st.ghost_text = "";
	}
	ai_inline_snapshot_target(st, app.project, card);
	bool started = false;
	@pool()
	{
		List{ai::AiInlineOpenFile} open_files;
		open_files.init(tmem, 4);
		List{ai::AiInlineDiagnostic} diagnostics;
		diagnostics.init(tmem, 4);
		usz len    = card.buffer.length();
		usz cursor = card.cursor;
		if (cursor > len) cursor = len;
		usz line_count  = card.buffer.line_count();
		usz cursor_line = card.buffer.line_of(cursor);
		usz cursor_col  = editor::column_for_offset(card.buffer, cursor_line, cursor);
		usz pre_len     = cursor < (usz)ai::AI_INLINE_MAX_PREFIX_BYTES ? cursor : (usz)ai::AI_INLINE_MAX_PREFIX_BYTES;
		String prefix   = pre_len > 0 ? card.buffer.slice(cursor - pre_len, pre_len, tmem) : "";
		usz after_len   = len - cursor;
		usz suf_len     = after_len < (usz)ai::AI_INLINE_MAX_SUFFIX_BYTES
			? after_len
			: (usz)ai::AI_INLINE_MAX_SUFFIX_BYTES;
		String suffix   = suf_len > 0 ? card.buffer.slice(cursor, suf_len, tmem) : "";
		usz head_lines  = line_count < (usz)ai::AI_INLINE_MAX_HEAD_LINES
			? line_count
			: (usz)ai::AI_INLINE_MAX_HEAD_LINES;
		usz head_end    = head_lines < line_count ? card.buffer.line_start(head_lines) : len;
		if (head_end > (usz)ai::AI_INLINE_MAX_HEAD_BYTES) head_end = (usz)ai::AI_INLINE_MAX_HEAD_BYTES;
		String head   = head_end > 0 ? card.buffer.slice(0, head_end, tmem) : "";
		usz sel_start = 0;
		usz sel_end   = 0;
		editor::selection_range(card.selection_anchor, card.cursor, &sel_start, &sel_end);
		bool has_selection  = sel_start < sel_end;
		String selection    = "";
		uint sel_start_line = 0;
		uint sel_end_line   = 0;
		if (has_selection)
		{
			usz sel_len = sel_end - sel_start;
			if (sel_len > (usz)ai::AI_INLINE_MAX_SELECTION_BYTES) sel_len = (usz)ai::AI_INLINE_MAX_SELECTION_BYTES;
			selection = card.buffer.slice(sel_start, sel_len, tmem);
			sel_start_line = (uint)(card.buffer.line_of(sel_start) + 1);
			usz end_probe = sel_end > 0 ? sel_end - 1 : 0;
			sel_end_line = (uint)(card.buffer.line_of(end_probe) + 1);
		}
		String language = lsp::lsp_language_for_path((String)card.path);
		if (language.len == 0) language = "text";
		String imports_text = "";
		if (cfg.context_imports && app.import_index)
		{
			imports::ImportRef[] refs = app.import_index.imports_for((String)card.path);
			DString imp;
			imp.init(tmem, 128);
			usz count = refs.len < 64 ? refs.len : 64;
			for (usz i = 0; i < count; i++)
			{
				imports::ImportRef ref = refs[i];
				if (ref.specifier.len == 0) continue;
				if (imp.len() > 0) imp.append_char('\n');
				if (ref.line > 0) (void)imp.appendf("line %d: ", (long)ref.line);
				imp.append_string(ref.specifier);
				if (ref.target_path.len > 0)
				{
					imp.append_string(" . ");
					imp.append_string(ref.target_path);
				}
			}
			if (imp.len() > 0) imports_text = imp.str_view().copy(tmem);
			imp.free();
		}
		if (cfg.context_diagnostics)
		{
			lsp::LspDiagnostic[] file_diags = lsp::lsp_diagnostics_for((String)card.path);
			for (usz i = 0; i < file_diags.len && (int)i < ai::AI_INLINE_MAX_DIAGNOSTICS; i++)
			{
				lsp::LspDiagnostic diag = file_diags[i];
				diagnostics.push(
					{
						.line = diag.start_line + 1,
						.column = diag.start_character + 1,
						.severity = diag.severity,
						.message = diag.message,
					}
				);
			}
		}
		if (cfg.context_open_files)
		{
			for (sz i = 0; i < app.project.cards.len(); i++)
			{
				if ((int)i == app.project.focused) continue;
				FileCard* other = &app.project.cards[i];
				if (!other.open || !other.buffer) continue;
				usz content_len = other.buffer.length();
				if (content_len > (usz)ai::AI_INLINE_MAX_OPEN_FILE_BYTES)
				{
					content_len = (usz)ai::AI_INLINE_MAX_OPEN_FILE_BYTES;
				}
				String content = content_len > 0 ? other.buffer.slice(0, content_len, tmem) : "";
				open_files.push(
					{
						.path = (String)other.path,
						.content = content,
						.attached = false,
					}
				);
			}
		}
		ai::AiInlineContextInput input = {
			.language_id = language,
			.path = (String)card.path,
			.project_root = (String)app.project.root,
			.cursor_line = (uint)(cursor_line + 1),
			.cursor_column = (uint)(cursor_col + 1),
			.has_selection = has_selection,
			.selection = selection,
			.selection_start_line = sel_start_line,
			.selection_end_line = sel_end_line,
			.prefix = prefix,
			.suffix = suffix,
			.head = head,
			.imports = imports_text,
			.diagnostics = diagnostics.entries[0:diagnostics.len()],
			.open_files = open_files.entries[0:open_files.len()],
			.include_open_files = cfg.context_open_files,
			.include_diagnostics = cfg.context_diagnostics,
			.include_imports = cfg.context_imports,
			.byte_budget = (usz)ai::AI_INLINE_MAX_CONTEXT_BYTES,
		};
		ai::AiInlinePrompt prompt = { };
		AiError build_error       = { };
		bool built                = ai::ai_inline_build_prompt(tmem, &input, &prompt, &build_error);
		if (!built)
		{
			ai_inline_report_error(
				app,
				st,
				build_error.kind,
				build_error.retryable,
				build_error.message,
				explicit_action
			);
		}
		else
		{
			AiMessage[] messages = prompt.messages.entries[0:prompt.messages.len()];
			AiContextItem[] ctx  = { };
			if (prompt.context.len() > 0) ctx = prompt.context.entries[0:prompt.context.len()];
			AiError req_error = { };
			AiRequestRef ref = app.ai.start_http_request(
				messages,
				ctx,
				AiCapability.INLINE_COMPLETION,
				0,
				now_ms,
				&req_error
			);
			if (ref.active())
			{
				st.request_id = ref.id;
				st.request_generation = ref.generation;
				st.request_dropped_base = app.ai.http_client() != null ? app.ai.http_client().dropped_events() : 0;
				st.config_resolve_base = app.ai.config_resolve_count;
				st.request_active = true;
				st.phase = InlineGhostPhase.PENDING;
				st.debounce_scheduled = false;
				st.debounce_due_ms = 0;
				st.stream_lines = 1;
				st.requests_started++;
				st.generation++;
				started = true;
			}
			else
			{
				bool reported = false;
				if (req_error.kind != AiErrorKind.NONE)
				{
					ai_inline_report_error(
						app,
						st,
						req_error.kind,
						req_error.retryable,
						req_error.message,
						explicit_action
					);
					reported = true;
				}
				else
				{
					AiEvent event = { };
					if (app.ai && app.ai.take_http_start_error(&event))
					{
						if (event.kind == AiEventKind.ERROR && event.error.kind != AiErrorKind.CANCELLED)
						{
							ai_inline_report_error(
								app,
								st,
								event.error.kind,
								event.error.retryable,
								event.error.message,
								explicit_action
							);
							reported = true;
						}
						event.destroy(app.ai.allocator);
					}
				}
				if (!reported)
				{
					ai_inline_report_error(
						app,
						st,
						AiErrorKind.INTERNAL,
						false,
						"AI inline completion request was not started",
						explicit_action
					);
				}
				st.phase = InlineGhostPhase.HIDDEN;
				st.request_active = false;
				st.request_id = -1;
				st.request_generation = 0;
				ai_inline_reset_target(st);
			}
			req_error.destroy(app.ai.allocator);
			ai::ai_inline_prompt_destroy(tmem, &prompt);
		}
		if (build_error.kind != AiErrorKind.NONE) build_error.destroy(tmem);
	};
	ai_inline_release_stream(st);
	if (!started)
	{
		st.phase = InlineGhostPhase.HIDDEN;
		st.request_active = false;
		st.request_id = -1;
		st.request_generation = 0;
		st.request_dropped_base = 0;
		st.config_resolve_base = 0;
		ai_inline_reset_target(st);
		st.debounce_scheduled = false;
		st.debounce_due_ms = 0;
	}
	return started;
}

fn bool ai_inline_trigger_explicit(App* app, long now_ms)
{
	if (!app || !app.ai_inline) return false;
	AiInlineState* st = app.ai_inline;
	if (!ai_inline_active_config(app))
	{
		if (ai_inline_has_work(st)) ai_inline_clear(app);
		if (app.notifier) app.notifier.push("AI inline completion is disabled");
		return false;
	}
	if (!ai_inline_ui_editing(app))
	{
		if (ai_inline_has_work(st)) ai_inline_clear(app);
		if (app.notifier) app.notifier.push("AI inline completion requires an active editor");
		return false;
	}
	if (!ai_inline_vim_ok(app))
	{
		if (ai_inline_has_work(st)) ai_inline_clear(app);
		if (app.notifier) app.notifier.push("AI inline completion is unavailable in this Vim mode");
		return false;
	}
	FileCard* card = ai_inline_focused_buffer_card(app.project);
	if (!card) return false;
	if (ai::ai_inline_is_secret_path((String)card.path))
	{
		if (ai_inline_has_work(st)) ai_inline_clear(app);
		if (app.notifier) app.notifier.push("AI inline completion is not available for sensitive or excluded files");
		return false;
	}
	if (ai_inline_has_work(st)) ai_inline_clear(app);
	st.error_notified = false;
	st.last_error_kind = (int)AiErrorKind.NONE;
	st.last_error_retryable = false;
	return ai_inline_start_request_now(app, true, now_ms);
}

fn bool ai_inline_command_trigger(App* app)
{
	if (!app) return false;
	if (!app.ai_inline)
	{
		if (app.notifier) app.notifier.push("AI inline completion requires an active editor");
		return false;
	}
	long now_ms = (long)(rl::get_time() * 1000.0);
	return ai_inline_trigger_explicit(app, now_ms);
}

fn void ai_inline_handle_event(App* app, AiEvent* event)
{
	AiInlineState* st = app.ai_inline;
	bool matches      = st.request_active && st.phase == InlineGhostPhase.PENDING && event.request_id == st.request_id
		&& event.generation == st.request_generation;
	if (!matches)
	{
		st.stale_events++;
		return;
	}
	if (!ai_inline_target_matches(app, st))
	{
		ai_inline_clear(app);
		return;
	}
	switch (event.kind)
	{
		case AiEventKind.TEXT_DELTA:
			{
				if (event.text.len == 0) return;
				if (!st.stream_initialized)
				{
					st.stream.init(st.allocator, 64);
					st.stream_initialized = true;
					st.stream_lines = 1;
				}
				int newlines = 0;
				for (usz i = 0; i < event.text.len; i++)
				{
					if (event.text[i] == '\n') newlines++;
				}
				usz stream_len      = st.stream_initialized ? (usz)st.stream.len() : 0;
				bool too_big        = stream_len + event.text.len > (usz)ai::AI_INLINE_MAX_STREAM_BYTES;
				bool too_many_lines = st.stream_lines + newlines > ai::AI_INLINE_MAX_COMPLETION_LINES + 4;
				if (too_big || too_many_lines)
				{
					ai_inline_report_error(
						app,
						st,
						AiErrorKind.LIMIT,
						false,
						"AI inline completion exceeded the size limit",
						false
					);
					ai_inline_clear(app);
					return;
				}
				st.stream.append_string(event.text);
				st.stream_lines += newlines;
				return;
			}
		case AiEventKind.PROMPT_DONE:
			{
				st.request_active = false;
				st.request_id = -1;
				st.request_generation = 0;
				String normalized               = "";
				AiInlineCompletionStatus status = AiInlineCompletionStatus.EMPTY;
				if (st.stream_initialized)
				{
					status = ai::ai_inline_normalize_completion(st.allocator, st.stream.str_view(), &normalized);
				}
				ai_inline_release_stream(st);
				if (status == AiInlineCompletionStatus.OK)
				{
					if (st.ghost_text.len > 0) st.ghost_text.free(st.allocator);
					st.ghost_text = normalized;
					st.phase = InlineGhostPhase.VISIBLE;
					st.completions_shown++;
					st.error_notified = false;
					st.last_error_kind = (int)AiErrorKind.NONE;
					st.last_error_retryable = false;
					st.generation++;
				}
				else
				{
					if (normalized.len > 0) normalized.free(st.allocator);
					AiErrorKind kind = status == AiInlineCompletionStatus.OVERSIZED
						? AiErrorKind.LIMIT
						: AiErrorKind.PROTOCOL;
					String msg       = status == AiInlineCompletionStatus.OVERSIZED
						? "AI inline completion is too large"
						: (status == AiInlineCompletionStatus.INVALID
							? "AI inline completion returned invalid text"
							: "AI inline completion returned no text");
					ai_inline_report_error(app, st, kind, false, msg, false);
					ai_inline_clear(app);
				}
				return;
			}
		case AiEventKind.ERROR:
			{
				st.request_active = false;
				st.request_id = -1;
				st.request_generation = 0;
				if (event.error.kind != AiErrorKind.CANCELLED)
				{
					ai_inline_report_error(
						app,
						st,
						event.error.kind,
						event.error.retryable,
						event.error.message,
						false
					);
				}
				ai_inline_clear(app);
				return;
			}
		default:
			return;
	}
}

fn void ai_inline_tick(App* app, double frame_now)
{
	if (!app || !app.ai_inline) return;
	AiInlineState* st = app.ai_inline;
	if (!st.initialized) return;
	long now_ms              = (long)(frame_now * 1000.0);
	bool work                = ai_inline_has_work(st);
	ai::AiRuntimeConfig* cfg = ai_inline_active_config(app);
	bool gate                = cfg != null && input::window_focused() && ai_inline_ui_editing(
		app
	) && ai_inline_vim_ok(app);
	if (work && !gate)
	{
		ai_inline_clear(app);
		return;
	}
	if (work && !ai_inline_target_matches(app, st))
	{
		ai_inline_clear(app);
		return;
	}
	if (work && app.ai && st.config_resolve_base != app.ai.config_resolve_count)
	{
		ai_inline_clear(app);
		return;
	}
	if (st.phase == InlineGhostPhase.PENDING && st.debounce_scheduled)
	{
		if (now_ms >= st.debounce_due_ms)
		{
			st.debounce_scheduled = false;
			st.debounce_due_ms = 0;
			if (!cfg || !ai_inline_config_auto_ready(cfg))
			{
				ai_inline_clear(app);
				return;
			}
			if (!ai_inline_start_request_now(app, false, now_ms))
			{
				st.phase = InlineGhostPhase.HIDDEN;
				st.debounce_scheduled = false;
				ai_inline_reset_target(st);
				return;
			}
		}
	}
	if (st.request_active)
	{
		ai::AiHttpClient* client = app.ai ? app.ai.http_client() : null;
		if (!app.ai || !app.ai.enabled() || client == null)
		{
			ai_inline_clear(app);
			return;
		}
		while (st.request_active)
		{
			AiEvent event = { };
			if (!app.ai.take_http_event(&event)) break;
			ai_inline_handle_event(app, &event);
			event.destroy(app.ai.allocator);
		}
		if (st.request_active)
		{
			client = app.ai.http_client();
			if (!client || !app.ai.enabled())
			{
				ai_inline_clear(app);
				return;
			}
			if (client.dropped_events() > st.request_dropped_base)
			{
				ai_inline_report_error(
					app,
					st,
					AiErrorKind.LIMIT,
					false,
					"AI inline completion exceeded the event queue limit",
					false
				);
				ai_inline_clear(app);
				return;
			}
			if (client.status != AiHttpStatus.ACTIVE)
			{
				ai_inline_clear(app);
				return;
			}
		}
	}
}

fn void ai_inline_after_update(App* app, double frame_now)
{
	if (!app || !app.ai_inline || !app.project) return;
	AiInlineState* st = app.ai_inline;
	if (!st.initialized) return;
	project::Project* project = app.project;
	if (ai_inline_has_work(st) && !ai_inline_ui_editing(app)) ai_inline_clear(app);
	if (ai_inline_has_work(st) && !ai_inline_target_matches(app, st)) ai_inline_clear(app);
	vim::Mode vim_mode = project.vim_state.mode;
	if (st.obs_vim_valid && st.obs_vim_mode != vim_mode && ai_inline_has_work(st)) ai_inline_clear(app);
	st.obs_vim_mode = vim_mode;
	st.obs_vim_valid = true;
	FileCard* card = ai_inline_focused_buffer_card(project);
	if (!card || !card.buffer)
	{
		st.obs_valid = false;
		if (ai_inline_has_work(st)) ai_inline_clear(app);
		return;
	}
	int focused  = project.focused;
	usz identity = card.buffer.identity;
	usz edits    = card.buffer.edit_count;
	usz length   = card.buffer.length();
	if (!st.obs_valid || st.obs_card != focused || st.obs_identity != identity)
	{
		st.obs_valid = true;
		st.obs_card = focused;
		st.obs_identity = identity;
		st.obs_edit_count = edits;
		st.obs_length = length;
		st.obs_cursor = card.cursor;
		st.obs_anchor = card.selection_anchor;
		return;
	}
	bool edited = st.obs_edit_count != edits || st.obs_length != length;
	bool moved  = st.obs_cursor != card.cursor || st.obs_anchor != card.selection_anchor;
	if (edited)
	{
		if (ai_inline_has_work(st)) ai_inline_clear(app);
		st.obs_edit_count = edits;
		st.obs_length = length;
		st.obs_cursor = card.cursor;
		st.obs_anchor = card.selection_anchor;
		ai::AiRuntimeConfig* cfg = ai_inline_active_config(app);
		bool vim_on              = editor::settings().vim_mode;
		if (cfg && ai_inline_config_auto_ready(
			cfg
		) && ai_inline_ui_editing(
			app
		) && ai_inline_vim_ok(
			app
		) && input::window_focused() && (!vim_on || vim_mode == vim::Mode.INSERT) && !ai::ai_inline_is_secret_path(
			(String)card.path
		))
		{
			ai_inline_snapshot_target(st, project, card);
			st.config_resolve_base = app.ai.config_resolve_count;
			int debounce = cfg.inline_debounce_ms;
			if (debounce < 0) debounce = 0;
			long now_ms = (long)(frame_now * 1000.0);
			st.error_notified = false;
			if (debounce == 0)
			{
				st.phase = InlineGhostPhase.PENDING;
				st.generation++;
				(void)ai_inline_start_request_now(app, false, now_ms);
			}
			else
			{
				st.phase = InlineGhostPhase.PENDING;
				st.debounce_scheduled = true;
				st.debounce_due_ms = now_ms + (long)debounce;
				st.generation++;
			}
		}
		return;
	}
	if (moved)
	{
		if (ai_inline_has_work(st)) ai_inline_clear(app);
	}
	st.obs_cursor = card.cursor;
	st.obs_anchor = card.selection_anchor;
	st.obs_edit_count = edits;
	st.obs_length = length;
}

fn editor::InlineGhostView ai_inline_ghost_view(App* app, project::Project* project)
{
	editor::InlineGhostView view = { };
	if (!app || !app.ai_inline || !project) return view;
	AiInlineState* st = app.ai_inline;
	if (!st.initialized || st.phase != InlineGhostPhase.VISIBLE || st.ghost_text.len == 0) return view;
	if (!ai_inline_active_config(
		app
	) || !input::window_focused() || !ai_inline_ui_editing(app) || !ai_inline_vim_ok(app))
	{
		return view;
	}
	if (!ai_inline_target_matches(app, st)) return view;
	view.visible = true;
	view.text = st.ghost_text;
	view.cursor = st.target_cursor;
	return view;
}

fn bool ai_inline_ghost_visible(App* app)
{
	if (!app || !app.project) return false;
	editor::InlineGhostView view = ai_inline_ghost_view(app, app.project);
	return view.visible;
}

fn void ai_inline_reset(App* app)
{
	if (!app || !app.ai_inline) return;
	ai_inline_clear(app);
	AiInlineState* st = app.ai_inline;
	st.obs_valid = false;
	st.obs_card = -1;
	st.obs_vim_valid = false;
	st.error_notified = false;
	st.last_error_kind = (int)AiErrorKind.NONE;
	st.last_error_retryable = false;
}

fn void ai_inline_fill_snapshot(App* app, project::Project* project, VisualSnapshot* snap)
{
	if (!app || !project || !snap) return;
	snap.ai_ghost_visible = false;
	snap.ai_ghost_text_len = 0;
	snap.ai_ghost_cursor = 0;
	editor::InlineGhostView view = ai_inline_ghost_view(app, project);
	if (!view.visible || view.text.len == 0) return;
	snap.ai_ghost_visible = true;
	snap.ai_ghost_cursor = (int)view.cursor;
	usz copy_len = view.text.len > 255 ? 255 : view.text.len;
	if (copy_len > 0)
	{
		copy_len = ai::ai_inline_utf8_prefix_len(view.text, copy_len);
		for (usz i = 0; i < copy_len; i++) snap.ai_ghost_text[i] = view.text[i];
		snap.ai_ghost_text_len = (int)copy_len;
	}
}
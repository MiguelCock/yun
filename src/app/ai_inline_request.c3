module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import yun::ai;
import yun::card;
import yun::editor;
import yun::imports;
import yun::input;
import yun::lsp;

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
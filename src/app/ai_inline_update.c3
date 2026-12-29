module yun;

import yun::ai;
import yun::card;
import yun::editor;
import yun::input;
import yun::project;
import yun::vim;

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
module yun;

import std::core::dstring;
import std::os::env;
import yun::ai;
import yun::card;
import yun::editor;
import yun::input;
import yun::project;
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
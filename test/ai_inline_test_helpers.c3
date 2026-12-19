module yun::ai_inline_test_helpers;

import raylib6::rl;
import std::io::path;
import yun;
import yun::ai;
import yun::ai::http_fake;
import yun::ai::http_helpers;
import yun::config;
import yun::editor;
import yun::findbar;
import yun::input;
import yun::keymap;
import yun::notify;
import yun::project;
import yun::settings;
import yun::test_support;

struct InlineEnv
{
	test_support::TempDir tmp;
	project::Project project;
	settings::Settings settings;
	ai::AiService service;
	ai::http_fake::FakeHttpTransport transport;
	AiInlineState inline_state;
	notify::Notifier notifier;
	findbar::FindBar find_bar;
	config::Config config;
	keymap::Keymap keymap;
	bool content_changed;
	UiMode ui_mode;
	App app;
	editor::EditorMetrics metrics;
}

fn void inline_env_init(InlineEnv* env, Allocator allocator)
{
	*env = { };
	env.tmp = test_support::temp_dir(allocator, "ai-inline");
	test_support::init_project(&env.project, allocator, env.tmp.path);
	env.settings.init(allocator);
	env.settings.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
	env.settings.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
	env.settings.set_string(settings::SettingId.AI_MODEL, "inline-model", settings::SettingLayer.GLOBAL);
	env.settings.set_bool(settings::SettingId.AI_INLINE_COMPLETION, true, settings::SettingLayer.GLOBAL);
	env.settings.set_int(settings::SettingId.AI_INLINE_DEBOUNCE_MS, 0, settings::SettingLayer.GLOBAL);
	env.settings.set_int(settings::SettingId.AI_INLINE_MAX_TOKENS, 128, settings::SettingLayer.GLOBAL);
	env.notifier.init(allocator);
	env.notifier.configure(4.0f, 16, 2);
	env.find_bar.init(allocator);
	env.inline_state.init(allocator);
	env.service.init(allocator);
	env.service.apply_settings(&env.settings, (String)env.tmp.path);
	http_fake::fake_http_init(&env.transport, allocator);
	(void)env.service.set_http_transport(http_fake::fake_http_transport(&env.transport));
	env.config.init(allocator);
	env.config.reset();
	env.keymap.init(allocator);
	env.keymap.build(&env.config);
	env.metrics = editor::default_metrics();
	env.ui_mode = UiMode.EDIT;
	env.content_changed = false;
	env.app = {
		.project = &env.project,
		.notifier = &env.notifier,
		.find_bar = &env.find_bar,
		.ai = &env.service,
		.ai_inline = &env.inline_state,
		.metrics = env.metrics,
		.content_changed = &env.content_changed,
		.ui_mode = &env.ui_mode,
		.keymap = &env.keymap,
		.config = &env.config,
	};
}

fn void inline_env_destroy(InlineEnv* env)
{
	yun::ai_inline_reset(&env.app);
	env.service.destroy();
	http_fake::fake_http_free(&env.transport);
	env.keymap.destroy();
	env.config.destroy();
	env.find_bar.destroy();
	env.notifier.destroy();
	env.project.destroy();
	env.settings.destroy();
	env.inline_state.destroy();
	test_support::temp_dir_cleanup(&env.tmp);
}

fn int inline_env_add_card(InlineEnv* env, String relative, String content)
{
	int index = -1;
	@pool()
	{
		Path file = env.tmp.write_text(tmem, relative, content);
		index = env.project.append_card((String)file, { 0.0f, 0.0f });
	};
	assert(index >= 0);
	env.project.focus(index);
	env.project.editing = true;
	editor::ensure_buffer(&env.project.cards[index], env.project.allocator);
	if (env.project.cards[index].rect.width < 400.0f)
	{
		env.project.cards[index].rect.width = 400.0f;
		env.project.cards[index].rect.height = 300.0f;
	}
	return index;
}

fn void inline_env_reload_settings(InlineEnv* env)
{
	inline_env_reload_settings_raw(env);
	if (env.service.enabled())
	{
		inline_env_restore_http(env);
	}
}

fn void inline_env_reload_settings_raw(InlineEnv* env)
{
	env.service.apply_settings(&env.settings, (String)env.tmp.path);
}

fn void inline_env_restore_http(InlineEnv* env)
{
	if (env.service.enabled())
	{
		(void)env.service.set_http_transport(http_fake::fake_http_transport(&env.transport));
	}
}

fn void inline_env_set_setting_bool(InlineEnv* env, settings::SettingId id, bool value)
{
	env.settings.set_bool(id, value, settings::SettingLayer.GLOBAL);
	inline_env_reload_settings(env);
}

fn void inline_env_set_setting_int(InlineEnv* env, settings::SettingId id, long value)
{
	env.settings.set_int(id, value, settings::SettingLayer.GLOBAL);
	inline_env_reload_settings(env);
}

fn void inline_env_set_setting_string(InlineEnv* env, settings::SettingId id, String value)
{
	env.settings.set_string(id, value, settings::SettingLayer.GLOBAL);
	inline_env_reload_settings(env);
}

fn String inline_openai_sse(Allocator allocator, String content_json)
{
	return string::format(
		allocator,
		"data: {\"choices\":[{\"delta\":{\"content\":\"%s\"}}]}\n\n"
			"data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"
			"data: [DONE]\n\n",
		content_json
	);
}

fn void inline_env_push_chunk(InlineEnv* env, String chunk)
{
	ai::http_fake::fake_http_push_chunk(&env.transport, chunk);
}

fn void inline_env_clear_chunks(InlineEnv* env)
{
	for (sz i = 0; i < env.transport.chunks.len(); i++)
	{
		String chunk = env.transport.chunks.get(i);
		if (chunk.len > 0) chunk.free(env.transport.allocator);
	}
	env.transport.chunks.clear();
	env.transport.chunk_index = 0;
	env.transport.chunk_offset = 0;
}

fn void inline_env_push_sse_body(InlineEnv* env, String body)
{
	inline_env_clear_chunks(env);
	String response = http_helpers::http_response_sse(tmem, body);
	ai::http_fake::fake_http_push_chunk(&env.transport, response);
}

fn void inline_env_respond_sse(InlineEnv* env, String sse_body)
{
	inline_env_clear_chunks(env);
	String response = http_helpers::http_response_sse(tmem, sse_body);
	http_fake::fake_http_push_chunk(&env.transport, response);
}

fn void inline_env_respond_content(InlineEnv* env, String content_json)
{
	String sse = inline_openai_sse(tmem, content_json);
	inline_env_respond_sse(env, sse);
}

fn void inline_env_respond_http(InlineEnv* env, int status, String body)
{
	for (sz i = 0; i < env.transport.chunks.len(); i++)
	{
		String chunk = env.transport.chunks.get(i);
		if (chunk.len > 0) chunk.free(env.transport.allocator);
	}
	env.transport.chunks.clear();
	String response = http_helpers::http_response_error(tmem, status, body);
	http_fake::fake_http_push_chunk(&env.transport, response);
}

fn void inline_env_pump(InlineEnv* env, long now_ms)
{
	if (env.service.needs_pump()) (void)env.service.pump(now_ms);
}

fn void inline_env_tick(InlineEnv* env, double frame_now)
{
	yun::ai_inline_tick(&env.app, frame_now);
}

fn void inline_env_run(InlineEnv* env, long now_ms)
{
	for (int i = 0; i < 4; i++)
	{
		inline_env_pump(env, now_ms);
		inline_env_tick(env, (double)now_ms / 1000.0);
		if (!env.service.needs_pump() && !env.inline_state.request_active)
		{
			if (env.inline_state.phase == InlineGhostPhase.VISIBLE || env.inline_state.phase == InlineGhostPhase.HIDDEN)
			{
				break;
			}
		}
	}
}

fn bool inline_env_trigger(InlineEnv* env, long now_ms)
{
	return yun::ai_inline_trigger_explicit(&env.app, now_ms);
}

fn void inline_env_type(InlineEnv* env, String text, double frame_now)
{
	inline_env_observe(env);
	(void)env.project.editor_type_text(text, env.metrics);
	yun::ai_inline_after_update(&env.app, frame_now);
}

fn void inline_env_observe(InlineEnv* env)
{
	if (env.project.focused < 0 || env.project.focused >= (int)env.project.cards.len()) return;
	FileCard* card = &env.project.cards[env.project.focused];
	if (!card.buffer) return;
	yun::ai_inline_observe_now(&env.app, card);
}

fn void inline_env_go_to(InlineEnv* env, usz offset)
{
	if (env.project.focused < 0 || env.project.focused >= (int)env.project.cards.len()) return;
	FileCard* card = &env.project.cards[env.project.focused];
	if (!card.buffer) return;
	if (offset > card.buffer.length()) offset = card.buffer.length();
	card.cursor = offset;
	card.selection_anchor = offset;
	usz line = card.buffer.line_of(offset);
	card.preferred_column = editor::column_for_offset(card.buffer, line, offset);
}

fn String inline_env_buffer(InlineEnv* env, Allocator allocator)
{
	if (env.project.focused < 0 || env.project.focused >= (int)env.project.cards.len()) return "";
	FileCard* card = &env.project.cards[env.project.focused];
	if (!card.buffer) return "";
	return card.buffer.slice(0, card.buffer.length(), allocator);
}

fn void inline_env_press_key(InlineEnv* env, rl::RLKeyboardKey key, bool ctrl, bool shift, bool alt)
{
	(void)env;
	input::virtual_activate(false);
	input::InputState previous;
	previous.reset();
	input::InputState current;
	current.reset();
	if (ctrl) assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
	if (shift) assert(current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
	if (alt) assert(current.set_key(rl::RLKeyboardKey.LEFT_ALT, true));
	assert(current.set_key(key, true));
	input::InputSnapshot snapshot = input::input_snapshot_from_state(&current, &previous);
	input::virtual_begin_frame(snapshot);
}

fn bool inline_env_press_tab_accept(InlineEnv* env)
{
	inline_env_press_key(env, rl::RLKeyboardKey.TAB, false, false, false);
	return yun::ai_inline_handle_input(&env.app, env.metrics, 0.0);
}
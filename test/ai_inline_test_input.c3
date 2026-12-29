module yun @test;

import raylib6::rl;
import yun::ai_inline_test_helpers;
import yun::card;
import yun::commands;
import yun::editor;
import yun::input;
import yun::settings;
import yun::vim;

fn void test_ai_inline_no_ghost_editor_parity_and_input_paths()
{
	@pool()
	{
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		defer input::virtual_activate(false);
		ai_inline_test_helpers::inline_env_add_card(&env, "parity.c3", "abc\n");
		ai_inline_test_helpers::inline_env_observe(&env);
		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.TAB, false, false, false);
		assert(!ai_inline_handle_input(&env.app, env.metrics, 0.0));
		bool changed = false;
		env.project.handle_keyboard(&env.keymap, false, env.metrics, &changed);
		assert(changed);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("\tabc\n") == 0);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(env.service.http_requests_started == 0);

		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.ESCAPE, false, false, false);
		assert(!ai_inline_handle_input(&env.app, env.metrics, 0.0));
		env.project.handle_keyboard(&env.keymap, false, env.metrics, &changed);
		assert(env.project.focused == -1);
	};
}

fn void test_ai_inline_disabled_inline_off_unconfigured_rebind()
{
	@pool()
	{
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		ai_inline_test_helpers::inline_env_add_card(&env, "off.c3", "abc\n");
		ai_inline_test_helpers::inline_env_observe(&env);
		ai_inline_test_helpers::inline_env_set_setting_bool(&env, settings::SettingId.AI_INLINE_COMPLETION, false);
		assert(!ai_inline_trigger_explicit(&env.app, 1000));
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(env.service.http_requests_started == 0);
		assert(env.notifier.items.len() == 1);
		assert(env.notifier.items.get(0).text.contains("disabled"));
		run_command(commands::CommandId.AI_INLINE_TRIGGER, &env.app);
		assert(env.service.http_requests_started == 0);
		assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("inline completion"));
		run_command(commands::CommandId.AI_INLINE_ACCEPT, &env.app);
		assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("inline completion is disabled"));
		run_command(commands::CommandId.AI_INLINE_ACCEPT_WORD, &env.app);
		assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("inline completion is disabled"));
		run_command(commands::CommandId.AI_INLINE_REJECT, &env.app);
		assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("No AI inline completion to reject"));

		ai_inline_test_helpers::inline_env_set_setting_bool(&env, settings::SettingId.AI_ENABLED, false);
		assert(!env.service.enabled());
		run_command(commands::CommandId.AI_INLINE_TRIGGER, &env.app);
		assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("AI is disabled"));
		assert(env.service.http_requests_started == 0);

		ai_inline_test_helpers::inline_env_set_setting_bool(&env, settings::SettingId.AI_ENABLED, true);
		ai_inline_test_helpers::inline_env_set_setting_bool(&env, settings::SettingId.AI_INLINE_COMPLETION, true);
		env.settings.set_string(settings::SettingId.AI_PROVIDER, "openai", settings::SettingLayer.GLOBAL);
		env.settings.set_string(settings::SettingId.AI_MODEL, "model-x", settings::SettingLayer.GLOBAL);
		env.settings.set_string(
			settings::SettingId.AI_SECRET_ENV,
			"YUN_INLINE_MISSING_KEY_547",
			settings::SettingLayer.GLOBAL
		);
		ai_inline_test_helpers::inline_env_reload_settings(&env);
		assert(env.service.enabled());
		assert(!ai_inline_trigger_explicit(&env.app, 1000));
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(env.service.http_requests_started == 0);
		assert(env.notifier.items.get(
			env.notifier.items.len() - 1
		).text.contains("missing AI credential environment variable"));
		assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("YUN_INLINE_MISSING_KEY_547"));

		sz notice_count = env.notifier.items.len();
		ai_inline_test_helpers::inline_env_observe(&env);
		(void)env.project.editor_type_text("q", env.metrics);
		ai_inline_after_update(&env.app, 2.0);
		assert(env.service.http_requests_started == 0);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(env.notifier.items.len() == notice_count);
	};
}

fn void test_ai_inline_command_rebinding_and_input_dispatch()
{
	@pool()
	{
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		defer input::virtual_activate(false);
		ai_inline_test_helpers::inline_env_add_card(&env, "rebind.c3", "abc");
		ai_inline_test_helpers::inline_env_observe(&env);
		assert(env.config.apply_json(
			"{\"keymap\":{\"ai_inline_trigger\":\"Ctrl+Alt+I\",\"ai_inline_accept\":\"Ctrl+Alt+E\",\"ai_inline_accept_word\":\"Ctrl+Alt+W\",\"ai_inline_reject\":\"Ctrl+Alt+R\"}}",
			"",
			settings::SettingLayer.GLOBAL
		));
		env.keymap.build(&env.config);
		assert(env.keymap.warnings.len() == 0);
		assert(env.keymap.shortcut(commands::CommandId.AI_INLINE_TRIGGER).compare_to("Ctrl+Alt+I") == 0);
		assert(env.keymap.shortcut(commands::CommandId.AI_INLINE_ACCEPT).compare_to("Ctrl+Alt+E") == 0);
		assert(env.keymap.shortcut(commands::CommandId.AI_INLINE_ACCEPT_WORD).compare_to("Ctrl+Alt+W") == 0);
		assert(env.keymap.shortcut(commands::CommandId.AI_INLINE_REJECT).compare_to("Ctrl+Alt+R") == 0);

		ai_inline_test_helpers::inline_env_respond_content(&env, "XY");
		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.I, true, false, true);
		assert(ai_inline_handle_input(&env.app, env.metrics, 1.0));
		assert(env.inline_state.request_active);
		long pump_now = (long)(rl::get_time() * 1000.0) + 1000;
		ai_inline_test_helpers::inline_env_run(&env, pump_now);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.E, true, false, true);
		assert(ai_inline_handle_input(&env.app, env.metrics, (double)pump_now / 1000.0));
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYabc") == 0);

		ai_inline_test_helpers::inline_env_respond_content(&env, "foo bar");
		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.I, true, false, true);
		assert(ai_inline_handle_input(&env.app, env.metrics, 1.5));
		long pump_now2 = (long)(rl::get_time() * 1000.0) + 1000;
		ai_inline_test_helpers::inline_env_run(&env, pump_now2);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.W, true, false, true);
		assert(ai_inline_handle_input(&env.app, env.metrics, (double)pump_now2 / 1000.0));
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to(" bar") == 0);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYfooabc") == 0);
		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.R, true, false, true);
		assert(ai_inline_handle_input(&env.app, env.metrics, 1.6));
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(env.inline_state.ghost_text.len == 0);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYfooabc") == 0);
	};
}

fn void test_ai_inline_vim_insert_normal_reject_and_dot()
{
	editor::reset_settings();
	defer editor::reset_settings();
	editor::EditorSettings es = editor::settings();
	es.vim_mode = true;
	editor::set_settings(es);
	@pool()
	{
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "vim_insert.c3", "abc");
			ai_inline_test_helpers::inline_env_observe(&env);
			FileCard* card = env.project.focused_card();
			(void)env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = 'i' }, 0.0);
			assert(env.project.vim_state.mode == vim::Mode.INSERT);
			ai_inline_test_helpers::inline_env_respond_content(&env, "XY");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.TAB, false, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.2));
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.project.vim_state.mode == vim::Mode.INSERT);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYabc") == 0);
			assert(card.cursor == 2);
			bool typed = env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = '!' }, 1.3);
			assert(typed);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XY!abc") == 0);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.ESCAPE, false, false, false);
			assert(!ai_inline_handle_input(&env.app, env.metrics, 1.4));
			bool changed = false;
			env.project.handle_keyboard(&env.keymap, false, env.metrics, &changed);
			assert(env.project.vim_state.mode == vim::Mode.NORMAL);
			bool undone = env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = 'u' }, 1.5);
			assert(undone);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("abc") == 0);
			bool redone = env.project.vim_send_key(card, { .kind = vim::KeyKind.CTRL_R, .codepoint = 0 }, 1.6);
			assert(redone);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XY!abc") == 0);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "vim_dot.c3", "abc");
			ai_inline_test_helpers::inline_env_observe(&env);
			FileCard* card = env.project.focused_card();
			(void)env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = 'i' }, 0.0);
			ai_inline_test_helpers::inline_env_respond_content(&env, "XY");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.TAB, false, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.2));
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYabc") == 0);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.ESCAPE, false, false, false);
			assert(!ai_inline_handle_input(&env.app, env.metrics, 1.3));
			bool changed = false;
			env.project.handle_keyboard(&env.keymap, false, env.metrics, &changed);
			assert(env.project.vim_state.mode == vim::Mode.NORMAL);
			assert(env.project.vim_state.repeat_valid);
			usz before    = card.buffer.length();
			bool repeated = env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = '.' }, 2.0);
			assert(repeated);
			assert(card.buffer.length() == before + 2);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).contains("XY"));
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "vim_esc.c3", "abc");
			ai_inline_test_helpers::inline_env_observe(&env);
			FileCard* card = env.project.focused_card();
			(void)env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = 'i' }, 0.0);
			ai_inline_test_helpers::inline_env_respond_content(&env, "ZZ");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.ESCAPE, false, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.2));
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.inline_state.ghost_text.len == 0);
			assert(env.project.vim_state.mode == vim::Mode.INSERT);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("abc") == 0);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.ESCAPE, false, false, false);
			assert(!ai_inline_handle_input(&env.app, env.metrics, 1.3));
			bool changed = false;
			env.project.handle_keyboard(&env.keymap, false, env.metrics, &changed);
			assert(env.project.vim_state.mode == vim::Mode.NORMAL);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "vim_normal.c3", "abc");
			ai_inline_test_helpers::inline_env_observe(&env);
			FileCard* card = env.project.focused_card();
			assert(env.project.vim_state.mode == vim::Mode.NORMAL);
			ai_inline_test_helpers::inline_env_respond_content(&env, "XY");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.TAB, false, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.2));
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.project.vim_state.mode == vim::Mode.NORMAL);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYabc") == 0);
			bool undone = env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = 'u' }, 1.5);
			assert(undone);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("abc") == 0);
			env.project.vim_state.mode = vim::Mode.REPLACE;
			ulong requests = env.service.http_requests_started;
			assert(!ai_inline_trigger_explicit(&env.app, 3000));
			assert(env.service.http_requests_started == requests);
			assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("Vim mode"));
		}
	};
}

fn void test_ai_inline_tab_esc_ctrl_right_input()
{
	@pool()
	{
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "tab.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai_inline_test_helpers::inline_env_respond_content(&env, "foo bar");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(ai_inline_test_helpers::inline_env_press_tab_accept(&env));
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("foo barabc\n") == 0);
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			FileCard* card = env.project.focused_card();
			assert(card.cursor == 7 && card.selection_anchor == 7);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "esc.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai_inline_test_helpers::inline_env_respond_content(&env, "ZZ");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.ESCAPE, false, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.2));
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.inline_state.ghost_text.len == 0);
			assert(env.ui_mode == UiMode.EDIT);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("abc\n") == 0);
			assert(env.notifier.items.len() == 0);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "word.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai_inline_test_helpers::inline_env_respond_content(&env, "print_value(x)");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.RIGHT, true, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.2));
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			assert(env.inline_state.ghost_text.compare_to("(x)") == 0);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("print_valueabc\n") == 0);
			FileCard* card = env.project.focused_card();
			assert(card.cursor == 11 && env.inline_state.target_cursor == 11);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.TAB, false, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.3));
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("print_value(x)abc\n") == 0);
		}
	};
}
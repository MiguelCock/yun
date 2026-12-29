module yun @test;

import std::collections::object;
import std::encoding::json;
import std::os::env;
import yun::ai::http_fake;
import yun::ai_inline_test_helpers;
import yun::card;
import yun::commands;
import yun::lsp;
import yun::settings;
import yun::test_support;

fn void test_ai_inline_accept_commits_lsp_highlight_and_findbar()
{
	@pool()
	{
		lsp::Lsp lsp_state;
		lsp_state.init(tmem, null);
		defer lsp_state.destroy();
		lsp::lsp_set_active(&lsp_state);
		defer lsp::reset_globals();
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		ai_inline_test_helpers::inline_env_add_card(&env, "lsp_accept.c3", "abc\n");
		FileCard* card =  env.project.focused_card();
		int doc_index  = -1;
		long version   =  0;
		for (sz i = 0; i < lsp_state.docs.len(); i++)
		{
			if (lsp_state.docs.get(i).path.compare_to((String)card.path) == 0)
			{
				doc_index = (int)i;
				version = lsp_state.docs.get(i).version;
				break;
			}
		}
		assert(doc_index >= 0);
		ai_inline_test_helpers::inline_env_observe(&env);
		ai_inline_test_helpers::inline_env_respond_content(&env, "XY");
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
		ai_inline_test_helpers::inline_env_run(&env, 1100);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		run_command(commands::CommandId.AI_INLINE_ACCEPT, &env.app);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYabc\n") == 0);
		assert(lsp_state.docs.get(doc_index).version == version + 1);
		assert(lsp_state.docs.get(doc_index).table == card.buffer);
		assert(card.dirty);
		assert(card.highlight != null && card.highlight.dirty);
		assert(env.content_changed);
		assert(env.find_bar.needs_search);
	};
}

fn void test_ai_inline_input_script_snapshot_keys()
{
	@pool()
	{
		VisualSnapshot snap = { .name = "ghost", .index = 0, .ui_mode = "edit" };
		snap.ai_ghost_visible = true;
		snap.ai_ghost_cursor = 12;
		String ghost = "ghost";
		for (usz i = 0; i < ghost.len; i++) snap.ai_ghost_text[i] = ghost[i];
		snap.ai_ghost_text_len = (int)ghost.len;
		String source = "assert state ai_ghost on\n"
			"assert state ai_ghost off\n"
			"assert state ai_ghost_cursor 12\n"
			"assert state ai_ghost_text \"ghost\"\n"
			"assert state ai_ghost_text \"nope\"\n";
		InputScriptParseResult parsed = input_script_parse(tmem, source);
		defer parsed.script.destroy();
		assert(parsed.ok);
		assert(parsed.script.commands.len() == 5);
		for (sz i = 0; i < 4; i++)
		{
			String error = "";
			bool matched = input_script_assert_matches(tmem, &snap, &parsed.script.commands[i], &error);
			if (i == 1)
			{
				assert(!matched);
				assert(error.contains("ai_ghost"));
			}
			else
			{
				if (!matched) test_support::fail(error);
			}
		}
		String error = "";
		assert(!input_script_assert_matches(tmem, &snap, &parsed.script.commands[4], &error));
		assert(error.contains("ai_ghost_text"));
		InputScriptParseResult bad_bool = input_script_parse(tmem, "assert state ai_ghost maybe\n");
		assert(!bad_bool.ok);
		assert(bad_bool.error.contains("on or off"));
		InputScriptParseResult bad_int = input_script_parse(tmem, "assert state ai_ghost_cursor nope\n");
		assert(!bad_int.ok);
		assert(bad_int.error.contains("integer"));
		String json_text     = visual_snapshot_json(tmem, &snap);
		Object*? parsed_json = json::parse(tmem, json_text);
		if (catch parse_err = parsed_json)
		{
			assert(false);
		}
		else
		{
			Object*? ghost_obj = parsed_json.get("ai_ghost");
			if (catch ghost_err = ghost_obj)
			{
				assert(false);
			}
			else
			{
				bool? visible = ghost_obj.get_bool("visible");
				String? text  = ghost_obj.get_string("text");
				int? cursor   = ghost_obj.get_int("cursor");
				if (catch err_visible = visible) assert(false);
				if (catch err_text = text) assert(false);
				if (catch err_cursor = cursor) assert(false);
				assert(visible);
				assert(text.compare_to("ghost") == 0);
				assert(cursor == 12);
			}
		}
		VisualSnapshot hidden = snap;
		hidden.ai_ghost_visible = false;
		String hidden_json = visual_snapshot_json(tmem, &hidden);
		assert(!hidden_json.contains("ai_ghost"));
	};
}

fn void test_ai_inline_input_script_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/ai_inline.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		int snapshots     = 0;
		bool saw_ghost    = false;
		bool saw_accepted = false;
		bool saw_word     = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand command = parsed.script.commands.get(i);
			if (command.kind != InputScriptCommandKind.SNAPSHOT) continue;
			snapshots++;
			if (command.name.compare_to("ghost-visible") == 0) saw_ghost = true;
			if (command.name.compare_to("accepted") == 0) saw_accepted = true;
			if (command.name.compare_to("word-accepted") == 0) saw_word = true;
		}
		assert(snapshots == 3);
		assert(saw_ghost && saw_accepted && saw_word);
	};
}

fn void test_ai_inline_settings_reload_clears_pending_request()
{
	@pool()
	{
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		ai_inline_test_helpers::inline_env_add_card(&env, "reload.c3", "abc\n");
		ai_inline_test_helpers::inline_env_observe(&env);

		ai::http_fake::fake_http_set_stall(&env.transport, true);
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
		assert(env.inline_state.phase == InlineGhostPhase.PENDING);
		assert(env.inline_state.request_active);
		env.settings.set_string(settings::SettingId.AI_MODEL, "inline-model-2", settings::SettingLayer.GLOBAL);
		ai_inline_test_helpers::inline_env_reload_settings_raw(&env);
		assert(env.service.http_client() == null);
		assert(!env.service.needs_pump());
		ai_inline_test_helpers::inline_env_tick(&env, 1.1);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(!env.inline_state.request_active);
		assert(env.inline_state.request_id == -1);
		assert(env.inline_state.request_generation == 0);
		assert(env.inline_state.request_dropped_base == 0);
		assert(env.inline_state.config_resolve_base == 0);
		assert(env.inline_state.target_card == -1);
		assert(!env.inline_state.debounce_scheduled);
		assert(env.inline_state.cancellations >= 1);
		assert(env.inline_state.errors == 0);
		assert(env.notifier.items.len() == 0);
		assert(env.service.runtime_config() != null);
		assert(env.service.runtime_config().model_id.compare_to("inline-model-2") == 0);

		ai::http_fake::fake_http_set_stall(&env.transport, false);
		ai_inline_test_helpers::inline_env_restore_http(&env);
		ai_inline_test_helpers::inline_env_respond_content(&env, "M1");
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 2000));
		ai_inline_test_helpers::inline_env_run(&env, 2100);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to("M1") == 0);
		assert(env.service.http_requests_started == 2);
		run_command(commands::CommandId.AI_INLINE_REJECT, &env.app);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);

		ai::http_fake::fake_http_set_stall(&env.transport, true);
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 3000));
		assert(env.inline_state.request_active);
		env.settings.set_int(settings::SettingId.AI_INLINE_MAX_TOKENS, 321, settings::SettingLayer.GLOBAL);
		env.settings.set_bool(settings::SettingId.AI_CONTEXT_OPEN_FILES, true, settings::SettingLayer.GLOBAL);
		ai_inline_test_helpers::inline_env_reload_settings_raw(&env);
		assert(env.service.http_client() == null);
		ai_inline_test_helpers::inline_env_tick(&env, 3.1);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(!env.inline_state.request_active);
		assert(env.inline_state.request_id == -1);
		assert(env.inline_state.errors == 0);
		assert(env.service.runtime_config().inline_max_tokens == 321);
		assert(env.service.runtime_config().context_open_files);
		ai::http_fake::fake_http_set_stall(&env.transport, false);
		ai_inline_test_helpers::inline_env_restore_http(&env);
		ai_inline_test_helpers::inline_env_respond_content(&env, "M2");
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 4000));
		ai_inline_test_helpers::inline_env_run(&env, 4100);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to("M2") == 0);
		run_command(commands::CommandId.AI_INLINE_REJECT, &env.app);

		const String KEY_ENV = "YUN_AI_INLINE_TEST_OPENAI_KEY_547";
		(void)env::clear_var(KEY_ENV);
		defer (void)env::clear_var(KEY_ENV);
		assert(env::set_var(KEY_ENV, "test-key"));
		ai::http_fake::fake_http_set_stall(&env.transport, true);
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 5000));
		assert(env.inline_state.request_active);
		env.settings.set_string(settings::SettingId.AI_PROVIDER, "openai", settings::SettingLayer.GLOBAL);
		env.settings.set_string(settings::SettingId.AI_MODEL, "gpt-4o-mini", settings::SettingLayer.GLOBAL);
		env.settings.set_string(settings::SettingId.AI_SECRET_ENV, KEY_ENV, settings::SettingLayer.GLOBAL);
		ai_inline_test_helpers::inline_env_reload_settings_raw(&env);
		assert(env.service.http_client() == null);
		ai_inline_test_helpers::inline_env_tick(&env, 5.1);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(!env.inline_state.request_active);
		assert(env.inline_state.request_id == -1);
		assert(env.service.runtime_config().provider_id.compare_to("openai") == 0);
		ai::http_fake::fake_http_set_stall(&env.transport, false);
		ai_inline_test_helpers::inline_env_restore_http(&env);
		ai_inline_test_helpers::inline_env_respond_content(&env, "M3");
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 6000));
		ai_inline_test_helpers::inline_env_run(&env, 6100);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to("M3") == 0);
		assert(env.service.http_requests_started == 6);
	};
}
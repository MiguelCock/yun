module yun @test;

import std::io::path;
import yun::ai;
import yun::canvas;
import yun::config;
import yun::notify;
import yun::project;
import yun::settings;
import yun::input;
import yun::test_support;

fn void test_ai_panel_persist_app_reopen_tick_switch_reset_setting()
{
	@pool()
	{
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-persist-app");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		config::Config config;
		config.init(mem);
		defer config.destroy();
		config.settings.set_bool(settings::SettingId.AI_PERSIST_SESSIONS, true, settings::SettingLayer.GLOBAL);
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		bool project_open    = true;
		bool content_changed = false;
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		App app = {
			.project = &project,
			.config = &config,
			.notifier = &notifier,
			.project_open = &project_open,
			.content_changed = &content_changed,
			.ai_panel = &panel,
		};
		assert(panel.new_session(null, AiPanelMode.AGENT, "Persisted chat") == 0);
		AiPanelSession* session = panel.active_session();
		ai::ai_str_set(&session.agent_id, panel.allocator, "custom");
		ai::ai_str_set(&session.remote_session_id, panel.allocator, "remote-app-1");
		(void)ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.USER, "persist this prompt");
		(void)ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.ASSISTANT, "persisted answer");
		panel.persist_dirty = true;
		ai_panel_persist_tick(&app, 1.0);
		assert(!panel.persist_dirty);
		assert(path::exists(tmp.child(tmem, ".yun/ai-sessions.json")));

		AiPanel reopened;
		reopened.init(mem);
		defer reopened.destroy();
		App reopened_app = {
			.project = &project,
			.config = &config,
			.notifier = &notifier,
			.project_open = &project_open,
			.ai_panel = &reopened,
		};
		ai_panel_persist_restore_project(&reopened_app, 2.0);
		assert(reopened.sessions.len() == 1);
		AiPanelSession* restored = reopened.session_at(0);
		assert(restored.title.compare_to("Persisted chat") == 0);
		assert(restored.remote_session_id.compare_to("remote-app-1") == 0);
		assert(restored.entries.len() == 2);
		assert(restored.entries.get(0).text.compare_to("persist this prompt") == 0);
		assert(restored.entries.get(1).text.compare_to("persisted answer") == 0);

		// Periodic saves are throttled until the interval elapsed.
		ai::ai_str_set(&restored.title, reopened.allocator, "Renamed chat");
		reopened.persist_dirty = true;
		ai_panel_persist_tick(&reopened_app, 2.5);
		assert(reopened.persist_dirty);
		ai_panel_persist_tick(&reopened_app, 4.0);
		assert(!reopened.persist_dirty);
		String saved = (String)test_support::read_file(tmem, tmp.child(tmem, ".yun/ai-sessions.json"));
		assert(saved.contains("Renamed chat"));

		// Switching projects saves and detaches live sessions.
		ai_panel_persist_before_switch(&reopened_app, 5.0);
		assert(reopened.sessions.len() == 0);
		assert(path::exists(tmp.child(tmem, ".yun/ai-sessions.json")));

		// Project Data reset removes the persisted file and clears live sessions.
		assert(reopened.new_session(null, AiPanelMode.AGENT, "Reset me") == 0);
		reopened.persist_dirty = true;
		assert(reopened.save_sessions((String)project.root));
		assert(path::exists(tmp.child(tmem, ".yun/ai-sessions.json")));
		reset_project_data(&reopened_app);
		assert(reopened.sessions.len() == 0);
		assert(!path::exists(tmp.child(tmem, ".yun/ai-sessions.json")));
		assert(notifier.items.get(notifier.items.len() - 1).text.compare_to("Project data reset") == 0);

		// Disabling persistence skips both saves and restores.
		reopened_app.suppress_workspace_save = false;
		config.settings.set_bool(settings::SettingId.AI_PERSIST_SESSIONS, false, settings::SettingLayer.GLOBAL);
		assert(reopened.new_session(null, AiPanelMode.MODEL, "Not saved") == 0);
		reopened.persist_dirty = true;
		ai_panel_persist_tick(&reopened_app, 6.0);
		assert(!path::exists(tmp.child(tmem, ".yun/ai-sessions.json")));
		AiPanel disabled;
		disabled.init(mem);
		defer disabled.destroy();
		App disabled_app = {
			.project = &project,
			.config = &config,
			.notifier = &notifier,
			.project_open = &project_open,
			.ai_panel = &disabled,
		};
		ai_panel_persist_restore_project(&disabled_app, 7.0);
		assert(disabled.sessions.len() == 0);
	};
}

fn void test_ai_panel_persist_input_script_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/ai_panel_persist.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_panel    = false;
		bool saw_model    = false;
		bool saw_variant  = false;
		bool saw_snapshot = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands.get(i);
			if (cmd.kind == InputScriptCommandKind.ASSERT_OVERLAY && cmd.name.compare_to("ai-panel") == 0)
			{
				saw_panel = true;
			}
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE && cmd.name.compare_to(
				"ai_model"
			) == 0 && cmd.value.compare_to("model-b") == 0) saw_model = true;
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE && cmd.name.compare_to(
				"ai_variant"
			) == 0 && cmd.value.compare_to("high") == 0) saw_variant = true;
			if (cmd.kind == InputScriptCommandKind.SNAPSHOT && cmd.name.compare_to("restored-session") == 0)
			{
				saw_snapshot = true;
			}
		}
		assert(saw_panel && saw_model && saw_variant && saw_snapshot);
	};
}
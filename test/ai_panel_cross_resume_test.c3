module yun @test;

import std::io::path;
import std::os::env;
import yun::ai;
import yun::ai::fake;
import yun::config;
import yun::notify;
import yun::project;
import yun::settings;
import yun::test_support;

fn void test_ai_panel_cross_project_resume_chooser_switch_and_errors()
{
	@pool()
	{
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir cfg_tmp = test_support::temp_dir(tmem, "ai-cross-cfg");
		defer test_support::temp_dir_cleanup(&cfg_tmp);
		test_support::TempDir a_tmp = test_support::temp_dir(tmem, "ai-cross-a");
		defer test_support::temp_dir_cleanup(&a_tmp);
		test_support::TempDir b_tmp = test_support::temp_dir(tmem, "ai-cross-b");
		defer test_support::temp_dir_cleanup(&b_tmp);
		(void)env::clear_var("XDG_CONFIG_HOME");
		assert(env::set_var("XDG_CONFIG_HOME", (String)cfg_tmp.path));
		defer (void)env::clear_var("XDG_CONFIG_HOME");

		project::Project project_a;
		test_support::init_project(&project_a, mem, a_tmp.path);
		defer project_a.destroy();
		project::Project project_b;
		test_support::init_project(&project_b, mem, b_tmp.path);
		defer project_b.destroy();

		config::Config config;
		config.init(tmem);
		defer config.destroy();
		config.settings.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		config.settings.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		config.settings.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		config.settings.set_bool(settings::SettingId.AI_PERSIST_SESSIONS, true, settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&config.settings, (String)project_a.root);
		fake::FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		assert(service.attach_acp(fake::fake_transport(&transport)));
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		bool project_open = true;
		App app = {
			.project = &project_a,
			.config = &config,
			.notifier = &notifier,
			.project_open = &project_open,
			.ai = &service,
			.ai_panel = &panel,
		};
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Project A thread") == 0);
		AiPanelSession* session_a = panel.active_session();
		ai::ai_str_set(&session_a.remote_session_id, panel.allocator, "sess-a");
		(void)ai::ai_panel_session_add_entry(panel.allocator, session_a, AiPanelEntryKind.USER, "A prompt");
		panel.persist_dirty = true;
		assert(ai_panel_persist_save_now(&app, 1.0));
		assert(path::exists(a_tmp.child(tmem, ".yun/ai-sessions.json")));
		assert(path::exists(cfg_tmp.child(tmem, "yun/ai-sessions-catalog.json")));

		// Seed a recent session from project B and one with a missing project path.
		panel.session_catalog.ensure_loaded();
		panel.session_catalog.upsert("sess-b", "custom", (String)project_b.root, "Project B thread", 5000);
		panel.session_catalog.upsert(
			"sess-missing",
			"custom",
			"/definitely/missing/yun-project",
			"Missing project thread",
			4000
		);
		panel.session_catalog.upsert(
			"sess-other-agent",
			"other-agent",
			(String)project_b.root,
			"Other agent thread",
			3000
		);
		assert(panel.session_catalog.save());

		ai_panel_open_resume_chooser(&app);
		assert(panel.chooser_open && panel.chooser_kind == AiPanelChooserKind.RESUME);
		assert(ai_panel_chooser_count(&app, &panel, session_a, AiPanelChooserKind.RESUME) == 4);
		String label       = "";
		String description = "";
		String value       = "";
		assert(ai_panel_chooser_option(
			tmem,
			&app,
			&panel,
			session_a,
			AiPanelChooserKind.RESUME,
			0,
			&label,
			&description,
			&value
		));
		assert(label.compare_to("Project A thread") == 0 && value.compare_to("sess-a") == 0);
		assert(ai_panel_chooser_option(
			tmem,
			&app,
			&panel,
			session_a,
			AiPanelChooserKind.RESUME,
			1,
			&label,
			&description,
			&value
		));
		assert(label.compare_to("Project B thread") == 0);
		assert(description.contains(
			(String)project_b.root
		) && description.contains("custom") && description.contains("sess-b"));
		assert(value.compare_to("sess-b") == 0);

		// Filter matches another project's path/agent/id and resolves the catalog entry.
		ai::ai_panel_chooser_filter_insert_text(&panel, panel.allocator, "other-agent");
		assert(ai_panel_chooser_count(&app, &panel, session_a, AiPanelChooserKind.RESUME) == 1);
		assert(ai_panel_chooser_option(
			tmem,
			&app,
			&panel,
			session_a,
			AiPanelChooserKind.RESUME,
			0,
			&label,
			&description,
			&value
		));
		assert(value.compare_to("sess-other-agent") == 0);
		panel.close_popups();

		assert(!ai_panel_resume_session(&app, "sess-missing", 2.0));
		assert(panel.sessions.len() == 1 && panel.active_session().remote_session_id.compare_to("sess-a") == 0);
		bool saw_missing_error = false;
		for (sz i = 0; i < session_a.entries.len(); i++)
		{
			AiPanelEntry* entry = session_a.entries.get_ref(i);
			if (entry.kind == AiPanelEntryKind.ERROR && entry.text.contains(
				"no longer exists"
			) && entry.text.contains("/definitely/missing/yun-project")) saw_missing_error = true;
		}
		assert(saw_missing_error);
		assert(!panel.pending_resume_project_switch);

		assert(!ai_panel_resume_session(&app, "sess-other-agent", 2.1));
		assert(panel.sessions.len() == 1);
		bool saw_agent_error = false;
		for (sz i = 0; i < session_a.entries.len(); i++)
		{
			AiPanelEntry* entry = session_a.entries.get_ref(i);
			if (entry.kind == AiPanelEntryKind.ERROR && entry.text.contains(
				"belongs to ACP agent"
			)) saw_agent_error = true;
		}
		assert(saw_agent_error);

		fake::fake_clear_written(&transport);
		long loads_before = fake::fake_written_count(&transport, "\"session/load\"");
		assert(ai_panel_resume_session(&app, "sess-b", 3.0));
		assert(panel.pending_resume_project_switch);
		assert(panel.pending_resume_id.compare_to("sess-b") == 0);
		assert(panel.pending_resume_project.compare_to((String)project_b.root) == 0);
		assert(panel.pending_resume_agent.compare_to("custom") == 0);
		assert(panel.pending_resume_title.compare_to("Project B thread") == 0);
		assert(panel.sessions.len() == 0);
		assert(panel.visible && panel.focused);
		assert(path::exists(a_tmp.child(tmem, ".yun/ai-sessions.json")));
		assert(fake::fake_written_count(&transport, "\"session/load\"") == loads_before);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("Switching to project"));

		// An uncataloged id with an explicit project path queues the same switch.
		panel.prompt_set(string::format(tmem, "/resume slash-cross-id %s", (String)project_b.root));
		assert(ai_panel_send_input(&app, 3.4));
		assert(panel.pending_resume_project_switch);
		assert(panel.pending_resume_id.compare_to("slash-cross-id") == 0);
		assert(panel.pending_resume_project.compare_to((String)project_b.root) == 0);
		assert(ai_panel_resume_session_in_project(&app, "manual-cross-id", (String)project_b.root, 3.5));
		assert(panel.pending_resume_project_switch);
		assert(panel.pending_resume_id.compare_to("manual-cross-id") == 0);
		assert(panel.pending_resume_project.compare_to((String)project_b.root) == 0);
		assert(panel.pending_resume_title.contains("Resumed: manual-cross-id"));
		// Re-queue the catalog entry used by the handoff assertions below.
		assert(ai_panel_resume_session(&app, "sess-b", 3.9));
		assert(panel.pending_resume_id.compare_to("sess-b") == 0);

		// Simulate the completed project open and pending resume handoff.
		app.project = &project_b;
		service.apply_settings(&config.settings, (String)project_b.root);
		fake::fake_clear_written(&transport);
		assert(service.attach_acp(fake::fake_transport(&transport)));
		long init_id = service.acp_client().init_request_id;
		assert(ai_panel_resume_pending_after_open(&app, 4.0));
		assert(!panel.pending_resume_id.len && !panel.pending_resume_project_switch);
		assert(panel.sessions.len() == 1);
		AiPanelSession* resumed = panel.session_at(0);
		assert(resumed.title.compare_to("Project B thread") == 0);
		assert(resumed.remote_session_id.compare_to("sess-b") == 0);
		assert(resumed.awaiting_acp_init || resumed.awaiting_session);
		@pool()
		{
			String response = string::format(
				tmem,
				"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}",
				init_id
			);
			service.acp_client().handle_line(response);
		};
		ai_panel_pump_events(&app, 5.0);
		resumed = panel.session_at(0);
		assert(resumed.awaiting_session && resumed.resume_only);
		assert(fake::fake_written_count(&transport, "\"session/load\"") == 1);
		assert(transport.written.get(transport.written.len() - 1).contains((String)project_b.root));
		long load_id = resumed.session_request.id;
		@pool()
		{
			String response = string::format(
				tmem,
				"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"configOptions\":[]}}",
				load_id
			);
			service.acp_client().handle_line(response);
		};
		ai_panel_pump_events(&app, 6.0);
		assert(!resumed.awaiting_session && !resumed.streaming);
		assert(resumed.status.compare_to("Session resumed") == 0);
		bool saw_history_note = false;
		for (sz i = 0; i < resumed.entries.len(); i++)
		{
			if (resumed.entries.get(i).text.contains("prior local transcript is unavailable")) saw_history_note = true;
		}
		assert(saw_history_note);
		assert(fake::fake_written_count(&transport, "\"session/prompt\"") == 0);

		// Missing project path error before switching leaves the current project untouched.
		assert(!ai_panel_resume_pending_after_open(&app, 7.0));
	};
}
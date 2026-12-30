module yun @test;

import yun::ai;
import yun::ai::fake;
import yun::notify;
import yun::project;
import yun::settings;
import yun::test_support;

fn void test_ai_panel_resume_recent_chooser_attach_conflict_and_manual_id()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-resume");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, (String)project.root);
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
		App app = { .project = &project, .notifier = &notifier, .ai = &service, .ai_panel = &panel };
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Persisted thread") == 0);
		AiPanelSession* session = panel.session_at(0);
		ai::ai_str_set(&session.remote_session_id, panel.allocator, "sess-old");
		ai::ai_str_set(&session.status, panel.allocator, "Interrupted");
		(void)ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.USER, "earlier prompt");
		(void)ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.ASSISTANT, "earlier answer");

		ai_panel_open_resume_chooser(&app);
		assert(panel.chooser_open && panel.chooser_kind == AiPanelChooserKind.RESUME);
		assert(ai_panel_chooser_count(&app, &panel, session, AiPanelChooserKind.RESUME) == 1);
		String label       = "";
		String description = "";
		String value       = "";
		assert(ai_panel_chooser_option(
			tmem,
			&app,
			&panel,
			session,
			AiPanelChooserKind.RESUME,
			0,
			&label,
			&description,
			&value
		));
		assert(label.compare_to("Persisted thread") == 0);
		assert(description.contains((String)project.root));
		assert(description.contains("sess-old"));
		assert(value.compare_to("sess-old") == 0);
		assert(ai_panel_chooser_apply(&app, 0, 1.0));
		assert(!panel.chooser_open);
		session = panel.session_at(0);
		assert(panel.sessions.len() == 1);
		assert(session.awaiting_acp_init);
		assert(session.status.contains("Starting agent to resume"));
		assert(fake::fake_written_count(&transport, "\"session/load\"") == 0);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		ai_panel_pump_events(&app, 2.0);
		session = panel.session_at(0);
		assert(session.awaiting_session && session.resume_only);
		assert(session.status.compare_to("Loading session") == 0);
		assert(fake::fake_written_count(&transport, "\"session/load\"") == 1);
		assert(transport.written.get(transport.written.len() - 1).contains((String)project.root));
		assert(fake::fake_written_count(&transport, "\"session/prompt\"") == 0);
		assert(session.session_request.active());
		long load_id = session.session_request.id;
		@pool()
		{
			String response = string::format(
				tmem,
				"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"resumed-model\",\"options\":[{\"value\":\"resumed-model\",\"name\":\"Resumed Model\"}]}]}}",
				load_id
			);
			service.acp_client().handle_line(response);
		};
		ai_panel_pump_events(&app, 3.0);
		assert(!session.awaiting_session && !session.streaming);
		assert(session.status.compare_to("Session resumed") == 0);
		assert(session.remote_session_id.compare_to("sess-old") == 0);
		assert(session.entries.len() == 2);
		ai::AcpConfigOption* model = ai::acp_config_options_find_model(&session.config_options);
		assert(model != null && model.current_value.compare_to("resumed-model") == 0);
		assert(fake::fake_written_count(&transport, "\"session/prompt\"") == 0);

		// Same loaded session in the current ACP client reuses the connection.
		long load_count = fake::fake_written_count(&transport, "\"session/load\"");
		assert(ai_panel_resume_session(&app, "sess-old", 4.0));
		assert(panel.sessions.len() == 1);
		assert(fake::fake_written_count(&transport, "\"session/load\"") == load_count);
		assert(session.status.compare_to("Session resumed") == 0);

		// An active session is not duplicated or interrupted by a resume request.
		session.streaming = true;
		long written = transport.written.len();
		assert(!ai_panel_resume_session(&app, "sess-old", 5.0));
		assert(panel.sessions.len() == 1);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("already active"));
		assert(transport.written.len() == written);
		session.streaming = false;

		// Typing an unmatched id into the resume chooser loads that manual id.
		ai_panel_open_resume_chooser(&app);
		assert(panel.chooser_open);
		ai::ai_panel_chooser_filter_insert_text(&panel, panel.allocator, "manual-id-123");
		assert(ai_panel_chooser_count(&app, &panel, session, AiPanelChooserKind.RESUME) == 1);
		assert(ai_panel_chooser_apply(&app, 0, 6.0));
		assert(panel.sessions.len() == 2);
		AiPanelSession* manual = panel.session_at(1);
		assert(manual.remote_session_id.compare_to("manual-id-123") == 0);
		assert(manual.title.compare_to("Resumed: manual-id-123") == 0);
		assert(manual.awaiting_session);
		assert(fake::fake_written_count(&transport, "manual-id-123") >= 1);
		long manual_load_id = manual.session_request.id;
		@pool()
		{
			String response = string::format(
				tmem,
				"{\"jsonrpc\":\"2.0\",\"id\":%d,\"error\":{\"code\":-32602,\"message\":\"unknown session\"}}",
				manual_load_id
			);
			service.acp_client().handle_line(response);
		};
		ai_panel_pump_events(&app, 7.0);
		assert(!manual.awaiting_session && !manual.streaming);
		assert(manual.status.compare_to("Error") == 0);
		assert(manual.error.contains("session/load failed"));
		assert(manual.error.contains("unknown session"));
		bool saw_error = false;
		for (sz i = 0; i < manual.entries.len(); i++)
		{
			if (manual.entries.get(
				i
			).kind == AiPanelEntryKind.ERROR && manual.entries.get(
				i
			).text.contains("unknown session")) saw_error = true;
		}
		assert(saw_error);
		panel.remove_session(1);
		assert(panel.sessions.len() == 1);

		// Prompting the resumed session continues using the loaded session id.
		panel.select_session(0);
		panel.prompt_set("continue work");
		assert(ai_panel_send_input(&app, 8.0));
		session = panel.session_at(0);
		assert(session.streaming);
		assert(fake::fake_written_count(&transport, "\"session/prompt\"") == 1);
		assert(transport.written.get(transport.written.len() - 1).contains("sess-old"));
	};
}

fn void test_ai_panel_resume_unsupported_and_invalid()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-resume-unsupported");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, (String)project.root);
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
		App app = { .project = &project, .notifier = &notifier, .ai = &service, .ai_panel = &panel };
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Unsupported") == 0);
		AiPanelSession* session = panel.session_at(0);
		ai::ai_str_set(&session.remote_session_id, panel.allocator, "sess-unsupported");
		assert(ai_panel_resume_session(&app, "sess-unsupported", 1.0));
		service.acp_client()
			.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
		ai_panel_pump_events(&app, 2.0);
		session = panel.session_at(0);
		assert(!session.awaiting_acp_init && !session.awaiting_session && !session.streaming);
		assert(!session.resume_only);
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("does not support session/load"));
		assert(session.error.contains("start a new thread"));
		assert(fake::fake_written_count(&transport, "\"session/new\"") == 0);
		assert(fake::fake_written_count(&transport, "\"session/load\"") == 0);
		bool saw_error = false;
		for (sz i = 0; i < session.entries.len(); i++)
		{
			if (session.entries.get(
				i
			).kind == AiPanelEntryKind.ERROR && session.entries.get(
				i
			).text.contains("does not support session/load")) saw_error = true;
		}
		assert(saw_error);
		panel.remove_session(0);
		assert(panel.sessions.len() == 0);
		assert(!ai_panel_resume_session(&app, "   ", 3.0));
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("valid ACP session id"));

		ai_panel_open_resume_chooser(&app);
		assert(panel.chooser_open && panel.chooser_kind == AiPanelChooserKind.RESUME);
		assert(ai_panel_chooser_count(&app, &panel, null, AiPanelChooserKind.RESUME) == 0);
		panel.close_popups();
		ai_panel_open_chooser(&app, AiPanelChooserKind.RESUME);
		assert(panel.chooser_open && panel.chooser_kind == AiPanelChooserKind.RESUME);
		assert(!ai_panel_chooser_apply(&app, 0, 4.0));
		panel.close_popups();
	};
}

fn void test_ai_panel_resume_slash_and_bounded_timeout()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-resume-timeout");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, (String)project.root);
		fake::FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		assert(service.attach_acp(fake::fake_transport(&transport)));
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		App app = { .project = &project, .notifier = &notifier, .ai = &service, .ai_panel = &panel };
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Timeout") == 0);
		AiPanelSession* session = panel.session_at(0);
		ai::ai_str_set(&session.remote_session_id, panel.allocator, "sess-timeout");
		ai_panel_pump_events(&app, 1.0);
		AiLimits limits = ai::ai_default_limits();
		limits.request_timeout_ms = 100;
		service.acp_client().set_limits(limits);
		panel.prompt_set("/resume sess-timeout");
		assert(ai_panel_send_input(&app, 2.0));
		session = panel.session_at(0);
		assert(session.awaiting_session);
		assert(panel.prompt.len == 0);
		assert(fake::fake_written_count(&transport, "\"session/load\"") == 1);
		ai_panel_pump_events(&app, 1.2);
		assert(!session.awaiting_session && !session.streaming);
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("timed out"));
		panel.remove_session(0);
		assert(panel.sessions.len() == 0);
	};
}

fn void test_ai_panel_resume_input_script_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/ai_panel_resume.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_chooser = false;
		bool saw_model   = false;
		bool saw_resumed = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands.get(i);
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE && cmd.name.compare_to("ai_chooser_open") == 0)
			{
				saw_chooser = true;
			}
			if (cmd.kind == InputScriptCommandKind.ASSERT_STATE && cmd.name.compare_to(
				"ai_model"
			) == 0 && cmd.value.compare_to("opencode-go/deepseek-v4.1-flash") == 0) saw_model = true;
			if (cmd.kind == InputScriptCommandKind.SNAPSHOT && cmd.name.compare_to("resumed") == 0)
			{
				saw_resumed = true;
			}
		}
		assert(saw_chooser && saw_model && saw_resumed);
	};
}
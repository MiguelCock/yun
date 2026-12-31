module yun @test;

import raylib6::rl;
import yun::ai;
import yun::ai::fake;
import yun::commands;
import yun::input;
import yun::notify;
import yun::settings;
import yun::test_support;

fn void test_ai_panel_mode_cycle_command_and_states()
{
	@pool()
	{
		ai::fake::FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		AiEvent init_event;
		assert(service.take_acp_event(&init_event));
		init_event.destroy(service.allocator);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		App app = { .notifier = &notifier, .ai = &service, .ai_panel = &panel };
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Agent") == 0);
		AiPanelSession* session = panel.active_session();
		session.service_epoch = service.runtime_epoch;
		session.acp_generation = service.acp_client().generation;
		ai::ai_str_set(&session.remote_session_id, panel.allocator, "sess-mode");
		assert(!ai_panel_cycle_mode(&app, 1.0));
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("No ACP mode options"));
		assert(fake::fake_written_count(&transport, "session/set_config_option") == 0);

		ai::AcpConfigOption* mode = ai::acp_config_options_add(
			&session.config_options,
			"mode",
			"Mode",
			"ACP mode",
			"mode",
			"select",
			"build"
		);
		ai::acp_config_option_add_value(mode, panel.allocator, "build", "Build", "");
		ai::acp_config_option_add_value(mode, panel.allocator, "plan", "Plan", "");
		fake::fake_clear_written(&transport);
		assert(ai_panel_cycle_mode(&app, 1.1));
		assert(fake::fake_last_written(&transport).contains("\"configId\":\"mode\""));
		assert(fake::fake_last_written(&transport).contains("\"value\":\"plan\""));
		assert(session.config_request.active());
		long request_id = session.config_request.id;
		assert(!ai_panel_cycle_mode(&app, 1.2));
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("already in progress"));
		@pool()
		{
			String response = string::format(
				tmem,
				"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"configOptions\":[{\"id\":\"mode\",\"name\":\"Mode\",\"category\":\"mode\",\"type\":\"select\",\"currentValue\":\"plan\",\"options\":[{\"value\":\"build\",\"name\":\"Build\"},{\"value\":\"plan\",\"name\":\"Plan\"}]}]}}",
				request_id
			);
			service.acp_client().handle_line(response);
		};
		ai_panel_pump_events(&app, 2.0);
		assert(!session.config_request.active());
		mode = ai::acp_config_options_find_mode(&session.config_options);
		assert(mode != null && mode.current_value.compare_to("plan") == 0);
		fake::fake_clear_written(&transport);
		assert(ai_panel_cycle_mode(&app, 2.1));
		assert(fake::fake_last_written(&transport).contains("\"value\":\"build\""));
		@pool()
		{
			String response = string::format(
				tmem,
				"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"configOptions\":[{\"id\":\"mode\",\"name\":\"Mode\",\"category\":\"mode\",\"type\":\"select\",\"currentValue\":\"build\",\"options\":[{\"value\":\"build\",\"name\":\"Build\"},{\"value\":\"plan\",\"name\":\"Plan\"}]}]}}",
				session.config_request.id
			);
			service.acp_client().handle_line(response);
		};
		ai_panel_pump_events(&app, 3.0);
		mode = ai::acp_config_options_find_mode(&session.config_options);
		assert(mode != null && mode.current_value.compare_to("build") == 0);

		fake::fake_clear_written(&transport);
		test_support::input_press_key(rl::RLKeyboardKey.TAB, false, true, false);
		assert(ai_panel_handle_keyboard(&app, 3.1));
		assert(session.config_request.active());
		assert(fake::fake_last_written(&transport).contains("\"configId\":\"mode\""));
		assert(fake::fake_last_written(&transport).contains("\"value\":\"plan\""));
		@pool()
		{
			String response = string::format(
				tmem,
				"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"configOptions\":[{\"id\":\"mode\",\"name\":\"Mode\",\"category\":\"mode\",\"type\":\"select\",\"currentValue\":\"plan\",\"options\":[{\"value\":\"build\",\"name\":\"Build\"},{\"value\":\"plan\",\"name\":\"Plan\"}]}]}}",
				session.config_request.id
			);
			service.acp_client().handle_line(response);
		};
		ai_panel_pump_events(&app, 3.2);
		assert(!session.config_request.active());
		mode = ai::acp_config_options_find_mode(&session.config_options);
		assert(mode != null && mode.current_value.compare_to("plan") == 0);

		ai::AcpConfigOption* single = ai::acp_config_options_add(
			&session.config_options,
			"mode_single",
			"Mode",
			"Single mode",
			"mode",
			"select",
			"only"
		);
		ai::acp_config_option_add_value(single, panel.allocator, "only", "Only", "");
		// The legacy mode option is preferred; mark its values temporarily empty by clear
		// and verify the single-value path through a fresh session.
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Single") == 1);
		AiPanelSession* one = panel.active_session();
		one.service_epoch = service.runtime_epoch;
		one.acp_generation = service.acp_client().generation;
		ai::ai_str_set(&one.remote_session_id, panel.allocator, "sess-one");
		ai::AcpConfigOption* one_mode = ai::acp_config_options_add(
			&one.config_options,
			"mode",
			"Mode",
			"ACP mode",
			"mode",
			"select",
			"only"
		);
		ai::acp_config_option_add_value(one_mode, panel.allocator, "only", "Only", "");
		fake::fake_clear_written(&transport);
		assert(!ai_panel_cycle_mode(&app, 4.0));
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("No other ACP modes"));
		assert(fake::fake_written_count(&transport, "session/set_config_option") == 0);

		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "Model") == 2);
		assert(!ai_panel_cycle_mode(&app, 4.1));
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("only available in agent threads"));

		panel.select_session(0);
		run_command(commands::CommandId.AI_CYCLE_MODE, &app);
		assert(session.config_request.active());
	};
}
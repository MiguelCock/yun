module yun @test;

import raylib6::rl;
import std::collections::list;
import yun::ai;
import yun::ai::fake;
import yun::ai::http_fake;
import yun::commands;
import yun::config;
import yun::editor;
import yun::notify;
import yun::project;
import yun::settings;
import yun::test_support;

fn void test_ai_panel_app_agent_quick_and_permission_flow()
{
	@pool()
	{
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-agent");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		int idx = test_support::project_add_file(
			&project,
			&tmp,
			"src/demo.c3",
			"module demo;\nfn int add(int a, int b) { return a + b; }\n"
		);
		editor::ensure_buffer(&project.cards[idx], project.allocator);
		project.focus(idx);
		project.cards[idx].open = true;
		config::Config config;
		config.init(mem);
		defer config.destroy();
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
		ai::fake::FakeTransport transport;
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
		bool content_changed = false;
		App app = {
			.project = &project,
			.config = &config,
			.notifier = &notifier,
			.metrics = editor::default_metrics(),
			.content_changed = &content_changed,
			.ai = &service,
			.ai_panel = &panel,
		};
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Agent") == 0);
		assert(ai_panel_quick_action(&app, commands::CommandId.AI_QUICK_EXPLAIN, 1.0));
		AiPanelSession* session = panel.active_session();
		assert(session.awaiting_acp_init || session.awaiting_session);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		ai_panel_pump_events(&app, 2.0);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"remote-1\"}}");
		ai_panel_pump_events(&app, 3.0);
		assert(session.remote_session_id.compare_to("remote-1") == 0);
		assert(session.streaming);
		assert(fake::fake_written_count(&transport, "\"session/prompt\"") == 1);
		assert(fake::fake_written_count(&transport, "src/demo.c3") == 1);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"remote-1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"The helper adds two numbers.\"}}}}"
			);
		ai_panel_pump_events(&app, 4.0);
		assert(session.entries.get(session.entries.len() - 1).text.contains("adds two numbers"));
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-1\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"remote-1\",\"toolCall\":{\"toolCallId\":\"call-1\",\"title\":\"Edit file\",\"kind\":\"edit\",\"rawInput\":{\"path\":\"src/demo.c3\"}},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"reject-once\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]}}"
			);
		ai_panel_pump_events(&app, 5.0);
		assert(panel.permissions.len() == 1);
		assert(panel.respond_selected_permission(&service, AiPermissionChoice.ALLOW_SESSION, 6000));
		assert(panel.permissions.len() == 0);
		assert(fake::fake_written_count(&transport, "\"outcome\":\"cancelled\"") == 1);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"stopReason\":\"end_turn\"}}");
		ai_panel_pump_events(&app, 7.0);
		assert(!session.streaming);
	};
}

fn void test_ai_panel_app_errors_chips_privacy_and_agent_missing()
{
	@pool()
	{
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-errors");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		int a_idx = test_support::project_add_file(&project, &tmp, "a.c3", "module a;\nfn int one() { return 1; }\n");
		int b_idx = test_support::project_add_file(&project, &tmp, "b.md", "# Doc\n");
		editor::ensure_buffer(&project.cards[a_idx], project.allocator);
		editor::ensure_buffer(&project.cards[b_idx], project.allocator);
		project.cards[a_idx].open = true;
		project.cards[b_idx].open = true;
		project.focus(a_idx);
		project.cards[a_idx].selection_anchor = 0;
		project.cards[a_idx].cursor = project.cards[a_idx].buffer.length();
		config::Config config;
		config.init(mem);
		defer config.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(
			settings::SettingId.AI_AGENT_COMMAND,
			"definitely-missing-yun-acp-agent",
			settings::SettingLayer.GLOBAL
		);
		s.set_bool(settings::SettingId.AI_CONTEXT_OPEN_FILES, true, settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_CONTEXT_DIAGNOSTICS, false, settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_CONTEXT_IMPORTS, true, settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, (String)project.root);
		FakeHttpTransport transport;
		http_fake::fake_http_init(&transport, mem);
		defer http_fake::fake_http_free(&transport);
		http_fake::fake_http_fail_start(
			&transport,
			"curl executable not found; token=sk-secret-abc",
			AiErrorKind.CONFIG
		);
		assert(service.set_http_transport(http_fake::fake_http_transport(&transport)));
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		bool content_changed = false;
		App app = {
			.project = &project,
			.config = &config,
			.notifier = &notifier,
			.metrics = editor::default_metrics(),
			.content_changed = &content_changed,
			.ai = &service,
			.ai_panel = &panel,
		};
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "Chat") == 0);
		panel.prompt_set("hello");
		assert(!ai_panel_send_input(&app, 1.0));
		AiPanelSession* session = panel.active_session();
		assert(!session.streaming);
		bool saw_curl_error = false;
		for (sz i = 0; i < session.entries.len(); i++)
		{
			if (session.entries.get(
				i
			).kind == AiPanelEntryKind.ERROR && session.entries.get(i).text.contains("curl executable not found"))
			{
				saw_curl_error = true;
				assert(!session.entries.get(i).text.contains("sk-secret"));
				assert(session.entries.get(i).text.contains("[REDACTED]"));
			}
		}
		assert(saw_curl_error);
		assert(session.error.contains("curl executable not found"));
		assert(!session.error.contains("sk-secret"));

		ai_panel_chip_add_file(&app);
		ai_panel_chip_add_selection(&app);
		ai_panel_chip_add_diagnostics(&app);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("Diagnostics context is disabled"));
		ai_panel_chip_add_open(&app);
		assert(session.chips.len() == 3);
		List{AiContextItem} context;
		context.init(panel.allocator);
		ai_panel_add_chip_context(&app, session, &context);
		assert(context.len() == 3);
		bool saw_open_chip = false;
		for (sz i = 0; i < context.len(); i++)
		{
			if (context.get(i).kind == AiContextKind.OPEN_FILE) saw_open_chip = true;
		}
		assert(saw_open_chip);
		for (sz i = 0; i < context.len(); i++) context.get_ref(i).destroy(panel.allocator);
		context.clear();
		s.set_bool(settings::SettingId.AI_CONTEXT_OPEN_FILES, false, settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, (String)project.root);
		ai_panel_add_chip_context(&app, session, &context);
		for (sz i = 0; i < context.len(); i++)
		{
			assert(context.get(i).kind != AiContextKind.OPEN_FILE);
			context.get_ref(i).destroy(panel.allocator);
		}
		context.free();
		panel.remove_chip(session, 0);
		assert(session.chips.len() == 2);

		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Agent") == 1);
		panel.prompt_set("run agent");
		assert(!ai_panel_send_input(&app, 2.0));
		assert(!panel.active_session().streaming);
		bool saw_agent_error          = false;
		AiPanelSession* agent_session = panel.active_session();
		for (sz i = 0; i < agent_session.entries.len(); i++)
		{
			if (agent_session.entries.get(
				i
			).kind == AiPanelEntryKind.ERROR && agent_session.entries.get(
				i
			).text.contains("ACP agent command not found"))
			{
				saw_agent_error = true;
			}
		}
		assert(saw_agent_error);
		assert(service.acp_start_attempts == 0);
		assert(service.acp_client() == null);
	};
}

fn void test_ai_panel_app_delete_session_and_chooser_config_fake()
{
	@pool()
	{
		ai::fake::FakeTransport transport;
		ai::fake::fake_init(&transport, mem);
		defer ai::fake::fake_free(&transport);
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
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
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Agent A") == 0);
		AiPanelSession* session = panel.active_session();
		session.service_epoch = service.runtime_epoch;
		session.acp_generation = service.acp_client().generation;
		ai::ai_str_set(&session.remote_session_id, panel.allocator, "sess-1");
		ai::AcpConfigOption* model = ai::acp_config_options_add(
			&session.config_options,
			"model",
			"Model",
			"Model",
			"model",
			"select",
			"model-a"
		);
		ai::acp_config_option_add_value(model, panel.allocator, "model-a", "Model A", "");
		ai::acp_config_option_add_value(model, panel.allocator, "model-b", "Model B", "");
		ai::AcpConfigOption* effort = ai::acp_config_options_add(
			&session.config_options,
			"effort",
			"Effort",
			"Effort",
			"reasoning",
			"select",
			"high"
		);
		ai::acp_config_option_add_value(effort, panel.allocator, "low", "Low", "");
		ai::acp_config_option_add_value(effort, panel.allocator, "high", "High", "");
		assert(ai_session_selector_a(session).contains("Custom"));
		assert(ai_session_selector_b(session).contains("Model A"));
		assert(ai_session_selector_d(session).compare_to("Effort: high") == 0);

		ai_panel_open_chooser(&app, ai::AiPanelChooserKind.ACP_MODEL);
		assert(panel.chooser_open && panel.chooser_kind == ai::AiPanelChooserKind.ACP_MODEL);
		assert(panel.chooser_filter.len == 0);
		assert(ai_panel_chooser_count(&app, &panel, session, ai::AiPanelChooserKind.ACP_MODEL) == 2);
		test_support::input_type_text("b");
		assert(ai_panel_handle_keyboard(&app, 0.5));
		assert(panel.chooser_open && panel.chooser_filter.compare_to("b") == 0);
		assert(ai_panel_chooser_count(&app, &panel, session, ai::AiPanelChooserKind.ACP_MODEL) == 1);
		String filtered_label       = "";
		String filtered_description = "";
		String filtered_value       = "";
		assert(ai_panel_chooser_option(
			tmem,
			&app,
			&panel,
			session,
			ai::AiPanelChooserKind.ACP_MODEL,
			0,
			&filtered_label,
			&filtered_description,
			&filtered_value
		));
		assert(filtered_label.contains("Model B") && filtered_value.compare_to("model-b") == 0);
		fake::fake_clear_written(&transport);
		test_support::input_press_key(rl::RLKeyboardKey.ENTER);
		assert(ai_panel_handle_keyboard(&app, 0.6));
		assert(!panel.chooser_open);
		assert(fake::fake_written_count(&transport, "\"session/set_config_option\"") == 1);
		assert(fake::fake_last_written(&transport).contains("\"configId\":\"model\""));
		assert(fake::fake_last_written(&transport).contains("\"value\":\"model-b\""));
		assert(session.config_request.active());
		long config_id = session.config_request.id;
		@pool()
		{
			String response = string::format(
				tmem,
				"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"model-b\",\"options\":[{\"value\":\"model-a\",\"name\":\"Model A\"},{\"value\":\"model-b\",\"name\":\"Model B\"}]},{\"id\":\"effort\",\"name\":\"Effort\",\"category\":\"reasoning\",\"type\":\"select\",\"currentValue\":\"high\",\"options\":[{\"value\":\"low\",\"name\":\"Low\"},{\"value\":\"high\",\"name\":\"High\"}]}]}}",
				config_id
			);
			service.acp_client().handle_line(response);
		};
		ai_panel_pump_events(&app, 2.0);
		assert(!session.config_request.active());
		model = ai::acp_config_options_find_model(&session.config_options);
		assert(model != null && model.current_value.compare_to("model-b") == 0);
		assert(ai_session_selector_b(session).contains("Model B"));

		ai_panel_open_chooser(&app, ai::AiPanelChooserKind.ACP_MODEL);
		assert(panel.chooser_filter.len == 0 && panel.chooser_selected == 1);
		panel.close_popups();
		ai_panel_open_chooser(&app, ai::AiPanelChooserKind.ACP_VARIANT);
		assert(panel.chooser_open && panel.chooser_kind == ai::AiPanelChooserKind.ACP_VARIANT);
		assert(panel.chooser_selected == 1);
		test_support::input_press_key(rl::RLKeyboardKey.UP);
		assert(ai_panel_handle_keyboard(&app, 2.1));
		assert(panel.chooser_selected == 0);
		test_support::input_press_key(rl::RLKeyboardKey.ENTER);
		assert(ai_panel_handle_keyboard(&app, 2.2));
		assert(!panel.chooser_open);
		assert(fake::fake_last_written(&transport).contains("\"configId\":\"effort\""));
		assert(fake::fake_last_written(&transport).contains("\"value\":\"low\""));
		assert(session.config_request.active());
		config_id = session.config_request.id;
		@pool()
		{
			String response = string::format(
				tmem,
				"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"model-b\",\"options\":[{\"value\":\"model-a\",\"name\":\"Model A\"},{\"value\":\"model-b\",\"name\":\"Model B\"}]},{\"id\":\"effort\",\"name\":\"Effort\",\"category\":\"reasoning\",\"type\":\"select\",\"currentValue\":\"low\",\"options\":[{\"value\":\"low\",\"name\":\"Low\"},{\"value\":\"high\",\"name\":\"High\"}]}]}}",
				config_id
			);
			service.acp_client().handle_line(response);
		};
		ai_panel_pump_events(&app, 3.0);
		effort = ai::acp_config_options_find_variant(&session.config_options);
		assert(effort != null && effort.current_value.compare_to("low") == 0);
		assert(ai_session_selector_d(session).compare_to("Effort: low") == 0);

		AiPanelLayout layout = ai_panel_layout(&app);
		RLVector2 variant_point = {
			layout.selector_d.x + layout.selector_d.width * 0.5f,
			layout.selector_d.y + layout.selector_d.height * 0.5f,
		};
		assert(ai_panel_handle_right_click(&app, &layout, variant_point));
		assert(panel.chooser_open && panel.chooser_kind == ai::AiPanelChooserKind.ACP_VARIANT);
		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		assert(ai_panel_handle_keyboard(&app, 3.2));
		assert(!panel.chooser_open);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"config_option_update\",\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"model-c\",\"options\":[{\"value\":\"model-c\",\"name\":\"Model C\"}]},{\"id\":\"effort\",\"name\":\"Effort\",\"category\":\"reasoning\",\"type\":\"select\",\"currentValue\":\"high\",\"options\":[{\"value\":\"low\",\"name\":\"Low\"},{\"value\":\"high\",\"name\":\"High\"}]}]}}}"
			);
		ai_panel_pump_events(&app, 4.0);
		model = ai::acp_config_options_find_model(&session.config_options);
		effort = ai::acp_config_options_find_variant(&session.config_options);
		assert(model != null && model.current_value.compare_to("model-c") == 0);
		assert(effort != null && effort.current_value.compare_to("high") == 0);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"available_commands_update\",\"availableCommands\":[{\"name\":\"review\",\"description\":\"Review the diff\",\"input\":{\"hint\":\"[path]\"}}]}}}"
			);
		ai_panel_pump_events(&app, 4.1);
		assert(session.available_commands.commands.len() == 1);
		assert(session.available_commands.commands.get(0).name.compare_to("review") == 0);
		assert(session.available_commands.commands.get(0).description.compare_to("Review the diff") == 0);
		assert(session.available_commands.commands.get(0).input_hint.compare_to("[path]") == 0);

		fake::fake_clear_written(&transport);
		assert(ai_panel_apply_acp_config(&app, 0, "effort", "high"));
		assert(session.config_request.active());
		config_id = session.config_request.id;
		@pool()
		{
			String response = string::format(
				tmem,
				"{\"jsonrpc\":\"2.0\",\"id\":%d,\"error\":{\"code\":-32000,\"message\":\"boom\"}}",
				config_id
			);
			service.acp_client().handle_line(response);
		};
		ai_panel_pump_events(&app, 5.0);
		assert(!session.config_request.active());
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("boom"));
		assert(session.error.contains("session/set_config_option"));

		// Delete session closes pending permissions and proposals and keeps remaining tabs valid.
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Agent B") == 1);
		panel.select_session(0);
		int deleted_id = session.id;
		ai::AiProposal proposal;
		proposal.init(panel.allocator);
		ai::ai_proposal_add_file(panel.allocator, &proposal, "a.c3", "one", "two");
		panel.add_proposal(deleted_id, "Pending", proposal);
		ai::AcpPermissionRequest* request = ai::acp_permission_new(panel.allocator);
		ai::ai_str_set(&request.session_id, panel.allocator, "sess-1");
		ai::ai_str_set(&request.title, panel.allocator, "Run");
		panel.permissions.push({ .id = 1, .request = request, .session_id = deleted_id });
		session.streaming = true;
		ai::ai_str_set(&session.last_prompt, panel.allocator, "pending");
		fake::fake_clear_written(&transport);
		assert(panel.delete_session(0, &service, 6000));
		assert(panel.sessions.len() == 1);
		assert(panel.selected_session == 0);
		assert(panel.permissions.len() == 0);
		assert(panel.proposals.len() == 0);
		assert(!panel.show_diff);
		assert(fake::fake_written_count(&transport, "\"session/cancel\"") == 1);
		AiPanelSession* remaining = panel.active_session();
		assert(remaining != null && remaining.title.compare_to("Agent B") == 0);
		assert(!remaining.streaming);
		assert(remaining.config_options.options.len() == 0);
	};
}
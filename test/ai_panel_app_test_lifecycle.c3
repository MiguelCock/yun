module yun @test;

import yun::input;
import yun::ai;
import yun::ai::fake;
import yun::ai::http_fake;
import yun::ai::http_helpers;
import yun::commands;
import yun::config;
import yun::editor;
import yun::notify;
import yun::project;
import yun::settings;
import yun::test_support;

fn void test_ai_panel_app_model_overlap_service_reset_and_disabled_cleanup()
{
	@pool()
	{
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-overlap");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		String base = "module a;\nfn int one() { return 1; }\n";
		String next = "module a;\nfn int one() { return 2; }\n";
		int a_idx   = test_support::project_add_file(&project, &tmp, "a.c3", base);
		project.focus(a_idx);
		project.cards[a_idx].open = true;
		editor::ensure_buffer(&project.cards[a_idx], project.allocator);
		project.set_editor_metrics(editor::default_metrics());
		config::Config config;
		config.init(mem);
		defer config.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, (String)project.root);
		FakeHttpTransport transport;
		http_fake::fake_http_init(&transport, mem);
		defer http_fake::fake_http_free(&transport);
		http_fake::fake_http_set_stall(&transport, true);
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
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "one") == 0);
		panel.prompt_set("first");
		assert(ai_panel_send_input(&app, 1.0));
		AiPanelSession* first = panel.session_at(0);
		assert(first.streaming && first.request.active());
		assert(transport.start_count == 1);
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "two") == 1);
		panel.prompt_set("second");
		assert(!ai_panel_send_input(&app, 1.5));
		AiPanelSession* second = panel.session_at(1);
		assert(!second.streaming && !second.request.active());
		assert(second.status.compare_to("Error") == 0);
		assert(second.error.contains("already running"));
		assert(first.streaming);
		assert(transport.start_count == 1);

		AiMessage[1] message = { ai::ai_message_make(mem, AiRole.USER, "x") };
		defer message[0].destroy(mem);
		AiContextItem[] no_context = { };
		AiError overlap            = { };
		AiRequestRef overlap_ref = service.start_http_request(
			message[0:1],
			no_context,
			AiCapability.CHAT,
			0,
			2000,
			&overlap
		);
		assert(!overlap_ref.active());
		assert(overlap.kind == AiErrorKind.LIMIT);
		assert(overlap.message.contains("another AI HTTP request"));
		overlap.destroy(mem);
		assert(transport.start_count == 1);
		assert(service.http_busy());

		s.set_string(settings::SettingId.AI_MODEL, "other-model", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, (String)project.root);
		ai_panel_after_service_update(&panel, &service, 3000);
		first = panel.session_at(0);
		assert(!first.streaming && !first.request.active());
		assert(first.status.compare_to("Error") == 0);
		assert(first.error.contains("settings changed"));
		assert(!service.http_busy());

		assert(service.set_http_transport(http_fake::fake_http_transport(&transport)));
		panel.select_session(0);
		panel.prompt_set("workspace");
		assert(ai_panel_send_input(&app, 4.0));
		first = panel.session_at(0);
		assert(first.streaming && service.http_busy());
		service.apply_settings(&s, "/different/workspace");
		ai_panel_after_service_update(&panel, &service, 5000);
		assert(!first.streaming && !first.request.active());
		assert(first.status.compare_to("Error") == 0);
		assert(first.error.contains("settings changed"));
		assert(!service.http_busy());
		assert(service.set_http_transport(http_fake::fake_http_transport(&transport)));
		panel.select_session(0);
		panel.prompt_set("disable");
		assert(ai_panel_send_input(&app, 5.5));
		first = panel.session_at(0);
		assert(first.streaming);

		AiProposal proposal;
		proposal.init(panel.allocator);
		ai::ai_proposal_add_file(panel.allocator, &proposal, "a.c3", base, next);
		int proposal_index = panel.add_proposal(first.id, "Proposal", proposal);
		assert(proposal_index >= 0);
		assert(panel.show_diff);
		AcpPermissionRequest* request = ai::acp_permission_new(panel.allocator);
		request.rpc_id.number = 77;
		ai::ai_str_set(&request.title, panel.allocator, "Edit a.c3");
		panel.permissions.push({ .id = 77, .request = request, .session_id = first.id });
		panel.permission_selected = 0;
		s.set_bool(settings::SettingId.AI_ENABLED, false, settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/different/workspace");
		ai_panel_after_service_update(&panel, &service, 6000);
		assert(!service.enabled());
		assert(panel.permissions.len() == 0);
		assert(!panel.show_diff);
		assert(first.status.compare_to("AI disabled") == 0);
		assert(!panel.has_active_work());
		assert(panel.proposals.len() >= 1);
		assert(!ai_panel_apply_proposal(&app, proposal_index, 6.5));
		assert(panel.proposals.get((sz)proposal_index).status == AiProposalStatus.PENDING);

		AcpPermissionRequest* leftover = ai::acp_permission_new(panel.allocator);
		leftover.rpc_id.number = 78;
		ai::ai_str_set(&leftover.title, panel.allocator, "Leftover");
		panel.permissions.push({ .id = 78, .request = leftover, .session_id = first.id });
		panel.permission_selected = 0;
		panel.show_diff = true;
		ai_panel_command_stop(&app, 7.0);
		assert(panel.permissions.len() == 0);
		assert(!panel.show_diff);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("AI is disabled"));
		assert(panel.proposals.len() >= 1);
	};
}

fn void test_ai_panel_app_inline_coexistence_and_teardown()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-coexist");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		int idx = test_support::project_add_file(&project, &tmp, "src/demo.c3", "abc\n");
		project.focus(idx);
		project.cards[idx].open = true;
		editor::ensure_buffer(&project.cards[idx], project.allocator);
		project.set_editor_metrics(editor::default_metrics());
		project.editing = true;
		config::Config config;
		config.init(mem);
		defer config.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_INLINE_COMPLETION, true, settings::SettingLayer.GLOBAL);
		s.set_int(settings::SettingId.AI_INLINE_DEBOUNCE_MS, 0, settings::SettingLayer.GLOBAL);
		s.set_int(settings::SettingId.AI_INLINE_MAX_TOKENS, 128, settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, (String)project.root);
		FakeHttpTransport transport;
		http_fake::fake_http_init(&transport, mem);
		defer http_fake::fake_http_free(&transport);
		assert(service.set_http_transport(http_fake::fake_http_transport(&transport)));
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		AiInlineState inline_state;
		inline_state.init(mem);
		defer inline_state.destroy();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		bool content_changed = false;
		UiMode ui_mode       = UiMode.EDIT;
		App app = {
			.project = &project,
			.config = &config,
			.notifier = &notifier,
			.metrics = editor::default_metrics(),
			.content_changed = &content_changed,
			.ui_mode = &ui_mode,
			.ai = &service,
			.ai_panel = &panel,
			.ai_inline = &inline_state,
		};
		ai_inline_observe_now(&app, &project.cards[idx]);
		String sse = "data: {\"choices\":[{\"delta\":{\"content\":\"INS\"}}]}\n\n"
			"data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"
			"data: [DONE]\n\n";
		http_fake::fake_http_push_chunk(&transport, http_helpers::http_response_sse(tmem, sse));
		assert(ai_inline_trigger_explicit(&app, 1000));
		assert(inline_state.request_active);
		for (int i = 0; i < 4 && inline_state.phase != InlineGhostPhase.VISIBLE; i++)
		{
			if (service.needs_pump()) (void)service.pump((long)(1100 + i));
			ai_inline_tick(&app, 1.1 + (double)i * 0.01);
		}
		assert(inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(ai_inline_ghost_visible(&app));
		run_command(commands::CommandId.AI_TOGGLE_PANEL, &app);
		assert(panel.visible && panel.sessions.len() == 1);
		assert(ai_inline_ghost_visible(&app));
		AcpPermissionRequest* request = ai::acp_permission_new(panel.allocator);
		request.rpc_id.number = 55;
		ai::ai_str_set(&request.title, panel.allocator, "Pending");
		panel.permissions.push({ .id = 55, .request = request, .session_id = panel.active_session().id });
		panel.permission_selected = 0;
		panel.show_diff = true;
		run_command(commands::CommandId.AI_STOP, &app);
		assert(inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(!ai_inline_has_work(&inline_state));
		assert(!ai_inline_ghost_visible(&app));
		assert(panel.permissions.len() == 0);
		assert(!panel.show_diff);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("AI stopped"));

		http_fake::fake_http_set_stall(&transport, true);
		assert(ai_inline_trigger_explicit(&app, 2000));
		assert(inline_state.request_active);
		panel.prompt_set("panel overlap");
		assert(!ai_panel_send_input(&app, 2.1));
		assert(!panel.active_session().streaming);
		assert(panel.active_session().error.contains("already running"));
		run_command(commands::CommandId.AI_STOP, &app);
		assert(!inline_state.request_active && inline_state.phase == InlineGhostPhase.HIDDEN);

		http_fake::fake_http_set_stall(&transport, false);
		http_fake::fake_http_clear_chunks(&transport);
		http_fake::fake_http_push_chunk(&transport, http_helpers::http_response_sse(tmem, sse));
		assert(ai_inline_trigger_explicit(&app, 3000));
		for (int i = 0; i < 4 && inline_state.phase != InlineGhostPhase.VISIBLE; i++)
		{
			if (service.needs_pump()) (void)service.pump((long)(3100 + i));
			ai_inline_tick(&app, 3.1 + (double)i * 0.01);
		}
		assert(ai_inline_ghost_visible(&app));
		http_fake::fake_http_clear_chunks(&transport);
		http_fake::fake_http_set_stall(&transport, true);
		panel.clear_session_status(panel.selected_session);
		panel.prompt_set("disable panel");
		assert(ai_panel_send_input(&app, 3.5));
		assert(panel.active_session().streaming);
		s.set_bool(settings::SettingId.AI_ENABLED, false, settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, (String)project.root);
		ai_panel_after_service_update(&panel, &service, 4000);
		ai_inline_tick(&app, 4.0);
		assert(inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(!ai_inline_has_work(&inline_state));
		assert(!ai_inline_ghost_visible(&app));
		assert(!panel.active_session().streaming);
		assert(panel.active_session().status.compare_to("AI disabled") == 0);
		assert(!panel.show_diff);
		assert(!service.enabled());
	};
}

fn void test_ai_panel_app_model_queue_overflow_reports_error()
{
	@pool()
	{
		defer test_support::reset_ui();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, "/workspace");
		FakeHttpTransport transport;
		http_fake::fake_http_init(&transport, mem);
		defer http_fake::fake_http_free(&transport);
		assert(service.set_http_transport(http_fake::fake_http_transport(&transport)));
		AiLimits limits = ai::ai_default_limits();
		limits.event_capacity = 1;
		service.http_client().set_limits(limits);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		App app = { .notifier = &notifier, .ai = &service, .ai_panel = &panel };
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "queue") == 0);
		panel.prompt_set("overflow");
		assert(ai_panel_send_input(&app, 1.0));
		AiPanelSession* session = panel.active_session();
		assert(session.streaming);
		http_fake::fake_http_push_chunk(
			&transport,
			http_helpers::http_response_sse(
				tmem,
				"data: {\"choices\":[{\"delta\":{\"content\":\"partial\"}}]}\n\n"
					"data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"
					"data: [DONE]\n\n"
			)
		);
		ai_panel_pump_events(&app, 2.0);
		assert(!session.streaming);
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("queue"));
		assert(!panel.has_active_work());
	};
}

fn void test_ai_panel_app_shared_service_routes_inline_and_agent_events()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-shared-routes");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		int idx = test_support::project_add_file(&project, &tmp, "src/demo.c3", "abc\n");
		project.focus(idx);
		project.cards[idx].open = true;
		editor::ensure_buffer(&project.cards[idx], project.allocator);
		project.set_editor_metrics(editor::default_metrics());
		project.editing = true;
		config::Config config;
		config.init(mem);
		defer config.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_INLINE_COMPLETION, true, settings::SettingLayer.GLOBAL);
		s.set_int(settings::SettingId.AI_INLINE_DEBOUNCE_MS, 0, settings::SettingLayer.GLOBAL);
		s.set_int(settings::SettingId.AI_INLINE_MAX_TOKENS, 128, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, (String)project.root);
		FakeHttpTransport http_transport;
		http_fake::fake_http_init(&http_transport, mem);
		defer http_fake::fake_http_free(&http_transport);
		assert(service.set_http_transport(http_fake::fake_http_transport(&http_transport)));
		ai::fake::FakeTransport acp_transport;
		fake::fake_init(&acp_transport, mem);
		defer fake::fake_free(&acp_transport);
		assert(service.attach_acp(fake::fake_transport(&acp_transport)));
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		AiInlineState inline_state;
		inline_state.init(mem);
		defer inline_state.destroy();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		bool content_changed = false;
		UiMode ui_mode       = UiMode.EDIT;
		App app = {
			.project = &project,
			.config = &config,
			.notifier = &notifier,
			.metrics = editor::default_metrics(),
			.content_changed = &content_changed,
			.ui_mode = &ui_mode,
			.ai = &service,
			.ai_panel = &panel,
			.ai_inline = &inline_state,
		};
		ai_inline_observe_now(&app, &project.cards[idx]);
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Agent") == 0);
		panel.prompt_set("route");
		assert(ai_panel_send_input(&app, 1.0));
		AiPanelSession* session = panel.active_session();
		assert(session.awaiting_acp_init || session.awaiting_session);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		ai_panel_pump_events(&app, 2.0);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"remote-route\"}}");
		ai_panel_pump_events(&app, 3.0);
		assert(session.streaming && session.remote_session_id.compare_to("remote-route") == 0);

		String sse = "data: {\"choices\":[{\"delta\":{\"content\":\"INLINE\"}}]}\n\n"
			"data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"
			"data: [DONE]\n\n";
		http_fake::fake_http_push_chunk(&http_transport, http_helpers::http_response_sse(tmem, sse));
		assert(ai_inline_trigger_explicit(&app, 1200));
		assert(inline_state.request_active);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"remote-route\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"ACP-ROUTE\"}}}}"
			);
		ai_panel_pump_events(&app, 4.0);
		assert(session.streaming);
		bool panel_route = false;
		for (sz i = 0; i < session.entries.len(); i++)
		{
			if (session.entries.get(i).text.contains("ACP-ROUTE")) panel_route = true;
		}
		assert(panel_route);
		assert(inline_state.request_active);
		ai_inline_tick(&app, 4.0);
		assert(inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(ai_inline_ghost_visible(&app));
		assert(inline_state.ghost_text.compare_to("INLINE") == 0);
		assert(session.streaming);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"stopReason\":\"end_turn\"}}");
		ai_panel_pump_events(&app, 5.0);
		assert(!session.streaming);
		assert(ai_inline_ghost_visible(&app));
		assert(inline_state.ghost_text.compare_to("INLINE") == 0);
	};
}

fn void test_ai_panel_app_survives_overlay_open_and_closes_transient_state()
{
	@pool()
	{
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.MODEL, "Chat") == 0);
		assert(panel.new_session(null, AiPanelMode.MODEL, "Other") == 1);
		panel.select_session(0);
		panel.open();
		panel.chooser_open = true;
		panel.chooser_kind = ai::AiPanelChooserKind.MODEL;
		panel.context_menu_open = true;
		panel.prompt_drag = true;
		panel.prompt_set("draft");
		panel.transcript_scroll = 42.0f;
		App app = { .ai_panel = &panel };
		ai_panel_hold_for_overlay(&app);
		assert(panel.visible);
		assert(!panel.focused);
		assert(!panel.chooser_open && panel.context_menu_open == false);
		assert(!panel.prompt_drag);
		assert(panel.sessions.len() == 2);
		assert(panel.selected_session == 0);
		assert(panel.prompt.compare_to("draft") == 0);
		assert(panel.transcript_scroll == 42.0f);
		panel.open();
		assert(panel.visible && panel.focused);
	};
}
module yun @test;

import std::collections::list;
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

fn void test_ai_panel_app_model_stream_and_quick_diff_apply_undo_reject()
{
	@pool()
	{
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-app");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		String base_a = "module demo;\n\nfn int f()\n{\n\treturn 1;\n}\n";
		int a_idx     = test_support::project_add_file(&project, &tmp, "src/a.c3", base_a);
		int b_idx     = test_support::project_add_file(&project, &tmp, "docs/b.md", "# Notes\n");
		assert(a_idx >= 0 && b_idx >= 0);
		project.cards[a_idx].open = true;
		project.cards[b_idx].open = true;
		editor::ensure_buffer(&project.cards[a_idx], project.allocator);
		editor::ensure_buffer(&project.cards[b_idx], project.allocator);
		project.focus(a_idx);
		usz sel_start = 0;
		usz sel_end   = project.cards[a_idx].buffer.length();
		project.cards[a_idx].selection_anchor = sel_start;
		project.cards[a_idx].cursor = sel_end;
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
		s.set_bool(settings::SettingId.AI_CONTEXT_OPEN_FILES, true, settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_CONTEXT_IMPORTS, true, settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_CONTEXT_DIAGNOSTICS, true, settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, (String)project.root);
		assert(service.enabled());
		FakeHttpTransport transport;
		http_fake::fake_http_init(&transport, mem);
		defer http_fake::fake_http_free(&transport);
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

		int session_index = panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "Chat");
		assert(session_index == 0);
		panel.prompt_set("Hello");
		assert(ai_panel_send_input(&app, 1.0));
		AiPanelSession* session = panel.active_session();
		assert(session.streaming);
		assert(transport.start_count == 1);
		assert(transport.last_request.url.contains("/chat/completions"));
		assert(transport.last_request.body.contains("Hello"));
		http_fake::fake_http_push_chunk(
			&transport,
			http_helpers::http_response_sse(
				tmem,
				"data: {\"choices\":[{\"delta\":{\"content\":\"Hello \\u001b[31mred <b>bold</b> done\"}}]}\n\n"
					"data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":12,\"completion_tokens\":5}}\n\n"
					"data: [DONE]\n\n"
			)
		);
		ai_panel_pump_events(&app, 2.0);
		assert(!session.streaming);
		bool found_assistant = false;
		for (sz i = 0; i < session.entries.len(); i++)
		{
			AiPanelEntry entry = session.entries.get(i);
			if (entry.kind == AiPanelEntryKind.ASSISTANT)
			{
				found_assistant = true;
				assert(entry.text.compare_to("Hello red bold done") == 0);
				assert(!entry.text.contains("<b>"));
				assert(!entry.text.contains("\x1b"));
			}
		}
		assert(found_assistant);
		assert(session.has_usage && session.usage.input_tokens == 12 && session.usage.output_tokens == 5);

		http_fake::fake_http_clear_chunks(&transport);
		http_fake::fake_http_push_chunk(
			&transport,
			http_helpers::http_response_sse(
				tmem,
				"data: {\"choices\":[{\"delta\":{\"content\":\"Retry reply\"}}]}\n\n"
					"data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"
					"data: [DONE]\n\n"
			)
		);
		int retry_starts = transport.start_count;
		assert(ai_panel_retry_last(&app, 2.5));
		assert(transport.start_count == retry_starts + 1);
		assert(transport.last_request.body.contains("Hello"));
		ai_panel_pump_events(&app, 2.6);
		assert(!session.streaming);
		assert(session.entries.get(session.entries.len() - 1).kind == AiPanelEntryKind.ASSISTANT);
		assert(session.entries.get(session.entries.len() - 1).text.contains("Retry reply"));

		http_fake::fake_http_clear_chunks(&transport);
		http_fake::fake_http_push_chunk(
			&transport,
			http_helpers::http_response_sse(
				tmem,
				"data: {\"choices\":[{\"delta\":{\"content\":\"Suggested fix:\\n```c3 path=src/a.c3\\nmodule demo;\\n\\nfn int f()\\n{\\n\\treturn 2;\\n}\\n```\\n\"}}]}\n\n"
					"data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"
					"data: [DONE]\n\n"
			)
		);
		int starts_before = transport.start_count;
		assert(ai_panel_quick_action(&app, commands::CommandId.AI_QUICK_FIX, 3.0));
		assert(transport.start_count == starts_before + 1);
		assert(panel.active_session().quick_expect_edit);
		assert(transport.last_request.body.contains("src/a.c3"));
		assert(transport.last_request.body.contains("return 1;"));
		assert(transport.last_request.body.contains("docs/b.md"));
		assert(transport.last_request.body.contains("Fix the bug"));
		ai_panel_pump_events(&app, 4.0);
		assert(panel.proposals.len() == 1);
		AiProposal* proposal = panel.active_proposal();
		assert(proposal != null);
		assert(proposal.status == AiProposalStatus.PENDING);
		assert(proposal.files.len() == 1);
		assert(proposal.files.get(0).path.compare_to("src/a.c3") == 0);
		assert(panel.show_diff);
		usz group_before = project.vim_state.undo_group_total();
		assert(ai_panel_apply_proposal(&app, 0, 5.0));
		assert(proposal.status == AiProposalStatus.APPLIED);
		FileCard* card = &project.cards[a_idx];
		assert(card.dirty);
		assert(card.buffer.slice(0, card.buffer.length(), tmem)
			.compare_to("module demo;\n\nfn int f()\n{\n\treturn 2;\n}") == 0);
		assert(card.highlight != null && card.highlight.dirty);
		assert(project.cards[b_idx].view != null);
		assert(card.cursor <= card.buffer.length());
		assert(card.selection_anchor <= card.buffer.length());
		assert(project.vim_state.undo_group_total() > group_before);
		assert(content_changed);
		assert(card.history.can_undo());
		usz merged_cursor = card.cursor;
		assert(card.history.undo(card.buffer, &merged_cursor));
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to(base_a) == 0);
		assert(card.history.can_redo());
		assert(card.history.redo(card.buffer, &merged_cursor));
		assert(card.buffer.slice(0, card.buffer.length(), tmem).contains("return 2;"));
		assert(ai_panel_undo_proposal(&app, 0, 6.0));
		assert(proposal.status == AiProposalStatus.UNDONE);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to(base_a) == 0);
	};
}

fn void test_ai_panel_app_multi_file_stale_noop_invalid_and_reject()
{
	@pool()
	{
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-multi");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		String base_a = "module a;\nfn int one() { return 1; }";
		String base_b = "module b;\nfn int two() { return 2; }";
		int a_idx     = test_support::project_add_file(&project, &tmp, "a.c3", base_a);
		int b_idx     = test_support::project_add_file(&project, &tmp, "b.c3", base_b);
		editor::ensure_buffer(&project.cards[a_idx], project.allocator);
		editor::ensure_buffer(&project.cards[b_idx], project.allocator);
		project.cards[a_idx].open = true;
		project.cards[b_idx].open = true;
		project.focus(a_idx);
		editor::ensure_buffer(&project.cards[a_idx], project.allocator);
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
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "Multi") == 0);
		assert(ai_panel_quick_action(&app, commands::CommandId.AI_QUICK_FIX, 1.0));
		http_fake::fake_http_push_chunk(
			&transport,
			http_helpers::http_response_sse(
				tmem,
				"data: {\"choices\":[{\"delta\":{\"content\":\"```diff\\n--- a/a.c3\\n+++ b/a.c3\\n@@ -1,2 +1,2 @@\\n module a;\\n-fn int one() { return 1; }\\n+fn int one() { return 10; }\\n--- a/b.c3\\n+++ b/b.c3\\n@@ -1,2 +1,2 @@\\n module b;\\n-fn int two() { return 2; }\\n+fn int two() { return 20; }\\n```\"}}]}\n\n"
					"data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"
					"data: [DONE]\n\n"
			)
		);
		ai_panel_pump_events(&app, 2.0);
		assert(panel.proposals.len() == 1);
		AiProposal* proposal = panel.active_proposal();
		assert(proposal != null && proposal.files.len() == 2);
		assert(proposal.files.get(0).path.compare_to("a.c3") == 0);
		assert(proposal.files.get(1).path.compare_to("b.c3") == 0);
		ai_panel_pump_events(&app, 2.0);
		assert(ai_panel_apply_proposal(&app, 0, 3.0));
		assert(project.cards[a_idx].buffer.slice(0, project.cards[a_idx].buffer.length(), tmem).contains("return 10;"));
		assert(project.cards[b_idx].buffer.slice(0, project.cards[b_idx].buffer.length(), tmem).contains("return 20;"));
		assert(ai_panel_undo_proposal(&app, 0, 4.0));
		assert(project.cards[a_idx].buffer.slice(0, project.cards[a_idx].buffer.length(), tmem)
			.compare_to(base_a) == 0);
		assert(project.cards[b_idx].buffer.slice(0, project.cards[b_idx].buffer.length(), tmem)
			.compare_to(base_b) == 0);

		panel.clear_proposal_ready(0);
		AiPanelSession* session = panel.active_session();
		ai::ai_panel_session_reset_response(session, panel.allocator);
		ai::ai_str_set(
			&session.raw_response,
			panel.allocator,
			"```c3 path=a.c3\nmodule a;\nfn int one() { return 1; }\n```"
		);
		session.proposal_ready = true;
		session.quick_expect_edit = true;
		int proposals_before = (int)panel.proposals.len();
		ai_panel_process_proposals(&app);
		assert(panel.proposals.len() == proposals_before);

		ai::ai_panel_session_reset_response(session, panel.allocator);
		ai::ai_str_set(&session.raw_response, panel.allocator, "```c3 path=../outside.c3\nbad\n```");
		session.proposal_ready = true;
		session.quick_expect_edit = true;
		ai_panel_process_proposals(&app);
		assert(panel.proposals.len() == proposals_before);

		ai::ai_panel_session_reset_response(session, panel.allocator);
		ai::ai_str_set(
			&session.raw_response,
			panel.allocator,
			"```diff\n--- a/a.c3\n+++ b/a.c3\n@@ -1,2 +1,2 @@\n module a;\n-fn int one() { return 999; }\n+fn int one() { return 3; }\n```"
		);
		session.proposal_ready = true;
		session.quick_expect_edit = true;
		ai_panel_process_proposals(&app);
		assert(panel.proposals.len() == proposals_before);

		ai::ai_panel_session_reset_response(session, panel.allocator);
		ai::ai_str_set(
			&session.raw_response,
			panel.allocator,
			"```c3 path=a.c3\nmodule a;\nfn int one() { return 1; }\n```"
		);
		session.proposal_ready = true;
		session.quick_expect_edit = true;
		ai_panel_process_proposals(&app);
		assert(panel.proposals.len() == proposals_before);

		ai::ai_panel_session_reset_response(session, panel.allocator);
		ai::ai_str_set(
			&session.raw_response,
			panel.allocator,
			"```c3 path=a.c3\nmodule a;\nfn int one() { return 7; }\n```"
		);
		session.proposal_ready = true;
		session.quick_expect_edit = true;
		ai_panel_process_proposals(&app);
		assert((int)panel.proposals.len() == proposals_before + 1);
		AiProposal* stale = panel.active_proposal();
		assert(stale != null);
		usz old_len = project.cards[a_idx].buffer.length();
		project.cards[a_idx].history.replace(project.cards[a_idx].buffer, 0, old_len, "changed\n", 5.0);
		assert(!ai_panel_apply_proposal(&app, panel.selected_proposal, 6.0));
		assert(stale.status == AiProposalStatus.PENDING);
		assert(project.cards[a_idx].buffer.slice(0, project.cards[a_idx].buffer.length(), tmem)
			.compare_to("changed\n") == 0);
		assert(ai_panel_reject_proposal(&app, panel.selected_proposal));
		assert(stale.status == AiProposalStatus.REJECTED);
	};
}

fn void test_ai_panel_app_commands_disabled_and_stop()
{
	@pool()
	{
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		config::Config config;
		config.init(mem);
		defer config.destroy();
		settings::Settings disabled;
		disabled.init(mem);
		defer disabled.destroy();
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&disabled, "/test/project");
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		App app = {
			.notifier = &notifier,
			.config = &config,
			.ai = &service,
			.ai_panel = &panel,
		};
		run_command(commands::CommandId.AI_TOGGLE_PANEL, &app);
		assert(panel.visible);
		assert(panel.focused);
		assert(panel.sessions.len() == 0);
		assert(!service.http_initialized && !service.acp_initialized);
		assert(service.http_requests_started == 0);
		assert(service.acp_start_attempts == 0);
		run_command(commands::CommandId.AI_QUICK_FIX, &app);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("AI is disabled"));
		assert(panel.sessions.len() == 0);
		run_command(commands::CommandId.AI_NEW_SESSION, &app);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("AI is disabled"));
		assert(panel.sessions.len() == 0);
		run_command(commands::CommandId.AI_STOP, &app);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("AI is disabled"));
		run_command(commands::CommandId.AI_INLINE_TRIGGER, &app);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("AI is disabled"));
		run_command(commands::CommandId.AI_TOGGLE_PANEL, &app);
		assert(!panel.visible && !panel.focused);
		assert(service.pump(1000) == 0);
		AiEvent event = { };
		assert(!service.take_event(&event));
		assert(panel.sessions.len() == 0 && panel.permissions.len() == 0);

		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/test/project");
		assert(service.enabled());
		FakeHttpTransport transport;
		http_fake::fake_http_init(&transport, mem);
		defer http_fake::fake_http_free(&transport);
		http_fake::fake_http_set_stall(&transport, true);
		assert(service.set_http_transport(http_fake::fake_http_transport(&transport)));
		run_command(commands::CommandId.AI_TOGGLE_PANEL, &app);
		assert(panel.visible);
		assert(panel.sessions.len() == 1);
		run_command(commands::CommandId.AI_NEW_SESSION, &app);
		assert(panel.sessions.len() == 2);
		assert(panel.active_session() != null);
		assert(panel.active_session().mode == AiPanelMode.MODEL);
		assert(service.runtime_config() != null);
		assert(service.runtime_config().model_id.compare_to("local-test") == 0);
		panel.prompt_set("stalled");
		assert(panel.prompt.compare_to("stalled") == 0);
		assert(ai_panel_send_input(&app, 1.0));
		assert(panel.active_session().streaming);
		run_command(commands::CommandId.AI_STOP, &app);
		assert(!panel.active_session().streaming);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("AI stopped"));
		assert(service.http_requests_started == 1);
		assert(service.pump(2000) == 0);
		ulong before = service.http_requests_started;
		run_command(commands::CommandId.AI_QUICK_EXPLAIN, &app);
		assert(service.http_requests_started == before);
	};
}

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
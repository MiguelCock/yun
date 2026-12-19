module yun @test;

import raylib6::rl;
import std::collections::list;
import std::math::geometry;
import yun::input;
import yun::keymap;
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

fn void test_ai_panel_app_diff_modal_prompt_block_and_reopen()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-diff-modal");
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
		AiPanelSession* session = panel.active_session();
		AiProposal proposal;
		proposal.init(panel.allocator);
		ai::ai_proposal_add_file(panel.allocator, &proposal, "a.c3", base, next);
		assert(panel.add_proposal(session.id, "Fix", proposal) == 0);
		assert(panel.show_diff);
		panel.prompt_set("base");
		InputState previous;
		InputState current;
		previous.reset();
		current.reset();
		current.push_text_utf8("z");
		InputSnapshot snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		assert(ai_panel_handle_keyboard(&app, 1.0));
		assert(panel.prompt.compare_to("base") == 0);
		assert(panel.show_diff);
		assert(panel.proposals.get(0).status == AiProposalStatus.PENDING);

		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.ESCAPE, true);
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		assert(ai_panel_handle_keyboard(&app, 1.1));
		assert(!panel.show_diff);
		assert(panel.proposals.len() == 1);
		assert(panel.proposals.get(0).status == AiProposalStatus.PENDING);
		assert(!project.cards[a_idx].dirty);

		previous.reset();
		current.reset();
		current.push_text_utf8("q");
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		assert(ai_panel_handle_keyboard(&app, 1.2));
		assert(panel.prompt.compare_to("baseq") == 0);

		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true);
		current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true);
		current.set_key(rl::RLKeyboardKey.D, true);
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		assert(ai_panel_handle_keyboard(&app, 1.3));
		assert(panel.show_diff);
		assert(panel.selected_proposal == 0);

		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.ESCAPE, true);
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		assert(ai_panel_handle_keyboard(&app, 1.4));
		assert(!panel.show_diff);
		s.set_bool(settings::SettingId.AI_ENABLED, false, settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, (String)project.root);
		ai_panel_after_service_update(&panel, &service, 1500);
		assert(!service.enabled());
		panel.show_diff = true;
		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.ENTER, true);
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		assert(!ai_panel_handle_keyboard(&app, 2.0));
		assert(!panel.show_diff);
		assert(panel.proposals.get(0).status == AiProposalStatus.PENDING);
		assert(project.cards[a_idx].buffer.slice(0, project.cards[a_idx].buffer.length(), tmem).compare_to(base) == 0);
		assert(!ai_panel_apply_proposal(&app, 0, 2.1));
		assert(!ai_panel_undo_proposal(&app, 0, 2.2));
		assert(panel.proposals.get(0).status == AiProposalStatus.PENDING);

		AcpPermissionRequest* request = ai::acp_permission_new(panel.allocator);
		request.rpc_id.number = 123;
		ai::ai_str_set(&request.title, panel.allocator, "Disabled permission");
		panel.permissions.push({ .id = 123, .request = request, .session_id = session.id });
		panel.permission_selected = 0;
		assert(!panel.respond_selected_permission(&service, AiPermissionChoice.ALLOW_ONCE, 2300));
		assert(panel.permissions.len() == 1);
		ai_panel_command_stop(&app, 2.4);
		assert(panel.permissions.len() == 0);
		assert(!panel.show_diff);
		assert(panel.proposals.len() == 1);
	};
}

fn void test_ai_panel_app_tabs_scroll_visibility()
{
	@pool()
	{
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		for (int i = 0; i < 16; i++)
		{
			assert(panel.new_session(null, AiPanelMode.AGENT, "") == i);
		}
		AiPanelLayout layout = { };
		layout.tabs = { .x = 0.0f, .y = 0.0f, .width = 360.0f, .height = 28.0f };
		layout.tab_new = { .x = 334.0f, .y = 0.0f, .width = 26.0f, .height = 28.0f };
		int visible = ai_panel_tab_visible_count(layout.tabs, layout.tab_new, 16);
		assert(visible >= 1 && visible < 16);
		int mask = 0;
		for (int i = 0; i < 16; i++)
		{
			panel.select_session(i);
			ai_panel_tabs_update_scroll(&panel, &layout);
			Rect tab = ai_panel_tab_rect(layout.tabs, layout.tab_new, i, 16, panel.tabs_scroll);
			assert(tab.width > 0.0f);
			assert(tab.x >= layout.tabs.x);
			assert(tab.x + tab.width <= layout.tab_new.x + 0.5f);
			mask |= 1 << i;
		}
		assert(mask == 0xFFFF);
		panel.select_session(0);
		for (int i = 0; i < 16; i++)
		{
			panel.cycle_session(1);
			assert(panel.selected_session == (i + 1) % 16);
		}
		panel.cycle_session(-1);
		assert(panel.selected_session == 15);
	};
}

fn void test_ai_panel_app_outside_click_unfocuses_without_consuming()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_ui();
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.visible = true;
		panel.focused = true;
		App app = { .ai_panel = &panel };
		InputState previous;
		InputState current;
		previous.reset();
		current.reset();
		assert(current.move_mouse(500.0f, 500.0f));
		assert(current.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		ai_panel_update_focused(&app, 1.0);
		assert(!panel.focused);
		assert(!panel.consumed);
	};
}

fn void test_ai_panel_app_display_lines_allocator_cleanup()
{
	@pool()
	{
		List{AiDisplayLine} lines;
		lines.init(mem);
		RLColor color = { 255, 255, 255, 255 };
		ai_panel_append_wrapped(mem, &lines, "one two three four\nsecond line", color, 13.0f, 4);
		assert(lines.len() >= 3);
		for (sz i = 0; i < lines.len(); i++)
		{
			assert(lines.get(i).text.len > 0);
		}
		ai_panel_display_lines_free(&lines, mem);
		assert(lines.len() == 0);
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
fn void test_ai_panel_app_hover_does_not_consume_global_input()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_ui();
		defer test_support::reset_topbar();
		config::Config config;
		config.init(mem);
		defer config.destroy();
		config.reset();
		keymap::Keymap keys;
		keys.init(mem);
		defer keys.destroy();
		keys.build(&config);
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
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "Chat") == 0);
		panel.prompt_set("draft");
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		App app = {
			.config = &config,
			.notifier = &notifier,
			.ai = &service,
			.ai_panel = &panel,
		};
		AiPanelLayout layout = ai_panel_layout(&app);
		float x              = layout.panel.x + layout.panel.width * 0.5f;
		float y              = layout.panel.y + layout.panel.height * 0.5f;
		InputState previous;
		InputState current;
		previous.reset();
		current.reset();
		assert(current.move_mouse(x, y));
		InputSnapshot hover = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(hover);
		ai_panel_update_focused(&app, 1.0);
		assert(panel.focused && !panel.consumed);
		assert(panel.prompt.compare_to("draft") == 0);

		previous.reset();
		current.reset();
		assert(current.move_mouse(x, y));
		assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
		assert(current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
		assert(current.set_key(rl::RLKeyboardKey.P, true));
		InputSnapshot shortcut = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(shortcut);
		ai_panel_update_focused(&app, 1.1);
		assert(panel.focused && !panel.consumed);
		assert(panel.prompt.compare_to("draft") == 0);
		assert(keys.poll(commands::CTX_GLOBAL) == (int)commands::CommandId.SHOW_PALETTE);

		previous.reset();
		current.reset();
		assert(current.move_mouse(x, y));
		assert(current.add_wheel(0.0f, -1.0f));
		InputSnapshot wheel = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(wheel);
		ai_panel_update_focused(&app, 1.2);
		assert(panel.focused && panel.consumed);
		assert(panel.transcript_scroll > 0.0f);
	};
}
fn void test_ai_panel_app_pending_proposal_cycle_and_reopen()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-cycle");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		String base = "module a;\nfn int one() { return 1; }\n";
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
		AiPanelSession* session = panel.active_session();
		AiProposal first;
		first.init(panel.allocator);
		ai::ai_proposal_add_file(panel.allocator, &first, "a.c3", base, "module a;\nfn int one() { return 2; }\n");
		assert(panel.add_proposal(session.id, "First", first) == 0);
		AiProposal second;
		second.init(panel.allocator);
		ai::ai_proposal_add_file(panel.allocator, &second, "a.c3", base, "module a;\nfn int one() { return 3; }\n");
		assert(panel.add_proposal(session.id, "Second", second) == 1);
		assert(panel.selected_proposal == 1);
		assert(panel.show_diff);

		InputState previous;
		InputState current;
		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.ESCAPE, true);
		InputSnapshot snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		assert(ai_panel_handle_keyboard(&app, 1.0));
		assert(!panel.show_diff);
		assert(panel.selected_proposal == 1);

		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true);
		current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true);
		current.set_key(rl::RLKeyboardKey.D, true);
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		assert(ai_panel_handle_keyboard(&app, 1.1));
		assert(panel.show_diff && panel.selected_proposal == 1);
		assert(panel.active_proposal().title.compare_to("Second") == 0);

		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true);
		current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true);
		current.set_key(rl::RLKeyboardKey.D, true);
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		assert(ai_panel_handle_keyboard(&app, 1.2));
		assert(panel.show_diff && panel.selected_proposal == 0);
		assert(panel.active_proposal().title.compare_to("First") == 0);

		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true);
		current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true);
		current.set_key(rl::RLKeyboardKey.D, true);
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		assert(ai_panel_handle_keyboard(&app, 1.3));
		assert(panel.show_diff && panel.selected_proposal == 1);

		assert(ai_panel_reject_proposal(&app, 1));
		assert(panel.proposals.get(1).status == AiProposalStatus.REJECTED);
		assert(!panel.show_diff);
		previous.reset();
		current.reset();
		current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true);
		current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true);
		current.set_key(rl::RLKeyboardKey.D, true);
		snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		assert(ai_panel_handle_keyboard(&app, 1.4));
		assert(panel.show_diff && panel.selected_proposal == 0);
		assert(panel.active_proposal().status == AiProposalStatus.PENDING);

		assert(ai_panel_apply_proposal(&app, 0, 1.5));
		assert(panel.proposals.get(0).status == AiProposalStatus.APPLIED);
		assert(ai_panel_undo_proposal(&app, 0, 1.6));
		assert(panel.proposals.get(0).status == AiProposalStatus.UNDONE);
		panel.show_diff = false;
		ai_panel_open_latest_proposal(&panel);
		assert(panel.show_diff && panel.active_proposal() != null);
		assert(panel.selected_proposal == 1);
		assert(panel.proposals.get(panel.selected_proposal).status == AiProposalStatus.REJECTED);
	};
}
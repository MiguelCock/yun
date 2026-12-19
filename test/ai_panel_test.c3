module yun::ai @test;

import std::collections::list;
import yun::ai::fake;
import yun::settings;
import yun::test_support;

fn void test_ai_panel_sanitize_untrusted_output()
{
	@pool()
	{
		String input = "hello \x1b[31mred\x1b[0m \x1b]0;title\x07<script>alert('x')</script><img src=x onerror=1>"
			" [click](javascript:alert(1)) [ok](https://example.test/a) ![pic](https://example.test/p.png)"
			"\xE2\x80\xAEevil\xE2\x80\x8B \x01\x7F end\r\nline2";
		String safe = ai_sanitize_display(tmem, input);
		assert(!safe.contains("red\x1b"));
		assert(!safe.contains("[31m"));
		assert(!safe.contains("alert('x')"));
		assert(!safe.contains("<script"));
		assert(!safe.contains("<img"));
		assert(!safe.contains("javascript:"));
		assert(safe.contains("[blocked link]"));
		assert(safe.contains("[ok] (https://example.test/a)"));
		assert(safe.contains("[image: pic]"));
		assert(!safe.contains("\xE2\x80\xAE"));
		assert(!safe.contains("\xE2\x80\x8B"));
		assert(!safe.contains("\x01"));
		assert(!safe.contains("\x7F"));
		assert(safe.contains("line2"));
		assert(!safe.contains("\r"));

		String long_line = "";
		for (int i = 0; i < 3000; i++) long_line = string::format(tmem, "%sa", long_line);
		String capped = ai_sanitize_display(tmem, long_line);
		assert(capped.len <= AI_SANITIZE_MAX_LINE_BYTES + 3);

		AiSanitizer stream;
		stream.init();
		String a      = stream.feed_text(tmem, "abc\x1b[3");
		String b      = stream.feed_text(tmem, "1mdef\x1b]0;ti");
		String c      = stream.feed_text(tmem, "tle\x07ghi<scr");
		String d      = stream.feed_text(tmem, "ipt>bad</script>ok");
		String joined = string::format(tmem, "%s%s%s%s", a, b, c, d);
		assert(joined.compare_to("abcdefghiok") == 0);

		String control_only = ai_sanitize_controls(tmem, "<b>keep</b>\x1b[2J\n");
		assert(control_only.contains("<b>keep</b>"));
		assert(!control_only.contains("\x1b"));
	};
}

fn void test_ai_panel_proposal_parse_and_diff_apply()
{
	@pool()
	{
		String full = "Explain done.\n```c3 path=src/demo.c3\nmodule demo;\nfn int x() { return 2; }\n```\n";
		List{AiProposalDraftFile} drafts;
		drafts.init(tmem);
		defer ai_proposal_draft_files_destroy(&drafts, tmem);
		String error = "";
		assert(ai_proposal_parse_response(tmem, full, &drafts, &error));
		assert(drafts.len() == 1);
		assert(drafts.get(0).kind == AiProposalDraftKind.FULL_FILE);
		assert(drafts.get(0).path.compare_to("src/demo.c3") == 0);
		assert(drafts.get(0).content.contains("return 2;"));
		String base        = "module demo;\nfn int x() { return 1; }\n";
		String new_text    = "";
		String apply_error = "";
		assert(ai_proposal_draft_apply(tmem, drafts.get_ref(0), base, &new_text, &apply_error));
		assert(new_text.contains("return 2;"));
		ai_proposal_draft_files_destroy(&drafts, tmem);

		String json = "```json\n{\"edits\":[{\"path\":\"src/a.c3\",\"oldText\":\"old\",\"newText\":\"new\"}]}\n```\n";
		drafts.init(tmem);
		assert(ai_proposal_parse_response(tmem, json, &drafts, &error));
		assert(drafts.len() == 1 && drafts.get(0).kind == AiProposalDraftKind.EDITS);
		String edited = "";
		assert(ai_proposal_draft_apply(tmem, drafts.get_ref(0), "one old two", &edited, &apply_error));
		assert(edited.compare_to("one new two") == 0);
		assert(!ai_proposal_draft_apply(tmem, drafts.get_ref(0), "old old", &edited, &apply_error));
		assert(apply_error.contains("not unique"));
		ai_proposal_draft_files_destroy(&drafts, tmem);

		String patch = "```diff\n--- a/src/demo.c3\n+++ b/src/demo.c3\n@@ -1,2 +1,2 @@\n module demo;\n-fn int x() { return 1; }\n+fn int x() { return 2; }\n```\n";
		drafts.init(tmem);
		assert(ai_proposal_parse_response(tmem, patch, &drafts, &error));
		assert(drafts.get(0).kind == AiProposalDraftKind.PATCH);
		String patched = "";
		assert(ai_proposal_draft_apply(
			tmem,
			drafts.get_ref(0),
			"module demo;\nfn int x() { return 1; }\n",
			&patched,
			&apply_error
		));
		assert(patched.compare_to("module demo;\nfn int x() { return 2; }\n") == 0);
		assert(!ai_proposal_draft_apply(
			tmem,
			drafts.get_ref(0),
			"module demo;\nfn int x() { return 9; }\n",
			&patched,
			&apply_error
		));
		assert(apply_error.contains("patch"));
		ai_proposal_draft_files_destroy(&drafts, tmem);

		String bad_path = "```c3 path=../escape.c3\nbad\n```\n";
		drafts.init(tmem);
		assert(!ai_proposal_parse_response(tmem, bad_path, &drafts, &error));
		ai_proposal_draft_files_destroy(&drafts, tmem);

		String bad_json = "```json\n{\"files\":[\n```\n";
		drafts.init(tmem);
		assert(!ai_proposal_parse_response(tmem, bad_json, &drafts, &error));
		ai_proposal_draft_files_destroy(&drafts, tmem);

		String no_proposal = "Here is an explanation with no fenced edits.";
		drafts.init(tmem);
		assert(!ai_proposal_parse_response(tmem, no_proposal, &drafts, &error));
		ai_proposal_draft_files_destroy(&drafts, tmem);

		List{AiDiffLine} diff;
		diff.init(tmem);
		defer diff.free();
		ai_diff_compute(tmem, "a\nb\nc\n", "a\nB\nc\nd\n", &diff);
		bool has_remove_b = false;
		bool has_add_b    = false;
		bool has_add_d    = false;
		for (sz i = 0; i < diff.len(); i++)
		{
			if (diff.get(i).kind == AiDiffLineKind.REMOVE && diff.get(i).text.compare_to("b") == 0) has_remove_b = true;
			if (diff.get(i).kind == AiDiffLineKind.ADD && diff.get(i).text.compare_to("B") == 0) has_add_b = true;
			if (diff.get(i).kind == AiDiffLineKind.ADD && diff.get(i).text.compare_to("d") == 0) has_add_d = true;
		}
		assert(has_remove_b && has_add_b && has_add_d);
		for (sz i = 0; i < diff.len(); i++) ai_str_clear(&diff.get_ref(i).text, tmem);
	};
}

fn void test_ai_panel_state_prompt_chips_history_and_redaction()
{
	@pool()
	{
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "m", settings::SettingLayer.GLOBAL);
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiRuntimeConfig cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		AiError cfg_error = { };
		assert(cfg.load(&s, &registry, &cfg_error));
		cfg_error.destroy(tmem);
		int first = panel.new_session(&cfg, AiPanelMode.AGENT, "");
		assert(first == 0);
		int second = panel.new_session(&cfg, AiPanelMode.MODEL, "Model chat");
		assert(second == 1);
		assert(panel.sessions.len() == 2);
		assert(panel.active_session().mode == AiPanelMode.MODEL);
		assert(panel.active_session().title.compare_to("Model chat") == 0);
		panel.select_session(0);
		assert(panel.active_session().mode == AiPanelMode.AGENT);
		assert(panel.active_session().agent_id.compare_to("custom") == 0);

		panel.prompt_set("hello");
		panel.prompt_insert_text(" world");
		assert(panel.prompt.compare_to("hello world") == 0);
		panel.prompt_select_all();
		panel.prompt_insert_text("abc");
		assert(panel.prompt.compare_to("abc") == 0);
		panel.prompt_backspace();
		assert(panel.prompt.compare_to("ab") == 0);
		panel.prompt_insert_text("\xE2\x82\xAC");
		assert(panel.prompt.len == 5);
		panel.prompt_backspace();
		assert(panel.prompt.compare_to("ab") == 0);
		panel.prompt_move_left(true);
		panel.prompt_move_left(true);
		String selected = panel.prompt_selected_text(tmem);
		assert(selected.compare_to("ab") == 0);
		panel.prompt_insert_text("xy");
		assert(panel.prompt.compare_to("xy") == 0);

		panel.add_history(panel.active_session(), "first prompt");
		panel.add_history(panel.active_session(), "second prompt");
		panel.prompt_set("draft");
		assert(panel.prompt_history_previous());
		assert(panel.prompt.compare_to("second prompt") == 0);
		assert(panel.prompt_history_previous());
		assert(panel.prompt.compare_to("first prompt") == 0);
		assert(panel.prompt_history_next());
		assert(panel.prompt.compare_to("second prompt") == 0);
		assert(panel.prompt_history_next());
		assert(panel.prompt.compare_to("draft") == 0);
		assert(!panel.prompt_history_next());

		AiContextItem item = {
			.kind = AiContextKind.FILE,
			.path = "src/a.c3".copy(tmem),
			.content = "module a;".copy(tmem),
			.start_line = 0,
			.end_line = 0,
		};
		panel.add_chip(panel.active_session(), "File: a.c3", item);
		assert(panel.active_session().chips.len() == 1);
		panel.remove_chip(panel.active_session(), 0);
		assert(panel.active_session().chips.len() == 0);

		AiPanelSession* session = panel.active_session();
		ai_panel_session_add_entry(tmem, session, AiPanelEntryKind.USER, "token sk-secret-1234567890");
		assert(session.entries.get(0).text.contains("[REDACTED]"));
		assert(!session.entries.get(0).text.contains("sk-secret"));
		ai_panel_session_append_delta(session, tmem, AiPanelEntryKind.ASSISTANT, "hi \x1b[31mred");
		ai_panel_session_append_delta(session, tmem, AiPanelEntryKind.ASSISTANT, "\x1b[0m ok");
		AiPanelEntry* last = session.entries.get_ref(session.entries.len() - 1);
		assert(last.kind == AiPanelEntryKind.ASSISTANT);
		assert(last.text.contains("hi red ok"));
		assert(!last.text.contains("\x1b"));
		ai_panel_session_finalize_streaming(session, tmem);
		AiUsage usage = {
			.input_tokens = 10,
			.output_tokens = 5,
			.total_tokens = 15,
			.context_used = 100,
			.context_size = 200,
			.cost_amount = 0.25,
			.cost_currency = "token=sk-secret-xyz".copy(tmem),
		};
		ai_panel_session_set_usage(session, tmem, &usage);
		String usage_text = ai_panel_session_usage_text(tmem, session);
		assert(usage_text.contains("tokens 10/5"));
		assert(usage_text.contains("context 100/200"));
		assert(usage_text.contains("[REDACTED]"));
		assert(!usage_text.contains("sk-secret"));
	};
}

fn void test_ai_panel_permissions_and_acp_events_fake()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));

		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		AiRuntimeConfig* cfg = service.runtime_config();
		int session_index    = panel.new_session(cfg, AiPanelMode.AGENT, "");
		assert(session_index == 0);
		List{AiContextItem} context;
		context.init(tmem);
		context.push(
			{
				.kind = AiContextKind.SELECTION,
				.path = "src/demo.c3".copy(tmem),
				.content = "return 1;".copy(tmem),
				.start_line = 2,
				.end_line = 2,
			}
		);
		AiContextItem[] ctx_slice = context.entries[0:context.len()];
		AiError error             = { };
		assert(panel.begin_agent_prompt(&service, 0, "fix it", &context, 1000, &error));
		error.destroy(mem);
		AiPanelSession* session = panel.active_session();
		assert(session.awaiting_acp_init);
		assert(session.has_pending_prompt);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true,\"promptCapabilities\":{\"embeddedContext\":true}}}}"
			);
		panel.pump_and_consume(&service, 1001);
		assert(session.remote_session_id.len == 0);
		assert(session.awaiting_session);
		assert(fake::fake_written_count(&transport, "\"session/new\"") == 1);

		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
		panel.pump_and_consume(&service, 1002);
		assert(session.remote_session_id.compare_to("sess-1") == 0);
		assert(session.streaming);
		assert(fake::fake_written_count(&transport, "\"session/prompt\"") == 1);
		assert(fake::fake_written_count(&transport, "return 1;") == 1);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"agent_thought_chunk\",\"content\":{\"type\":\"text\",\"text\":\"thinking\"}}}}"
			);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"hello \\u001b[31mredworld\"}}}}"
			);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-1\",\"title\":\"Write file\",\"kind\":\"edit\",\"status\":\"pending\",\"content\":[{\"type\":\"diff\",\"path\":\"src/demo.c3\",\"oldText\":\"return 1;\",\"newText\":\"return 2;\"}]}}}"
			);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"plan\",\"entries\":[{\"content\":\"Edit\",\"status\":\"in_progress\"}]}}}"
			);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"usage_update\",\"used\":100,\"size\":200,\"cost\":{\"amount\":0.5,\"currency\":\"USD\"}}}}"
			);
		panel.pump_and_consume(&service, 1003);
		bool saw_thought = false;
		bool saw_text    = false;
		bool saw_tool    = false;
		bool saw_plan    = false;
		for (sz i = 0; i < session.entries.len(); i++)
		{
			AiPanelEntry entry = session.entries.get(i);
			if (entry.kind == AiPanelEntryKind.THOUGHT && entry.text.contains("thinking")) saw_thought = true;
			if (entry.kind == AiPanelEntryKind.ASSISTANT && entry.text.contains("hello redworld")) saw_text = true;
			if (entry.kind == AiPanelEntryKind.TOOL && entry.has_diff && entry.diff_new.len > 0) saw_tool = true;
			if (entry.kind == AiPanelEntryKind.PLAN && entry.text.contains("Edit")) saw_plan = true;
		}
		if (!saw_thought) test_support::fail("missing thought");
		if (!saw_text) test_support::fail(
			string::format(
				tmem,
				"missing text entries=%d last=%s",
				(long)session.entries.len(),
				session.entries.get(session.entries.len() - 1).text
			)
		);
		if (!saw_tool) test_support::fail("missing tool diff");
		if (!saw_plan) test_support::fail("missing plan");
		assert(saw_thought && saw_text && saw_tool && saw_plan);
		assert(session.has_usage);
		assert(session.usage.context_used == 100 && session.usage.context_size == 200);
		assert(session.usage.cost_currency.compare_to("USD") == 0);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-1\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-1\",\"title\":\"Write file\",\"kind\":\"edit\",\"rawInput\":{\"path\":\"src/demo.c3\"},\"content\":[{\"type\":\"diff\",\"path\":\"src/demo.c3\",\"oldText\":\"return 1;\",\"newText\":\"return 2;\"}]},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"allow-always\",\"name\":\"Allow session\",\"kind\":\"allow_always\"},{\"optionId\":\"reject-once\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]}}"
			);
		panel.pump_and_consume(&service, 1004);
		assert(panel.permissions.len() == 1);
		AiPendingPermission pending = panel.permissions.get(0);
		assert(pending.request.rpc_id.is_string);
		assert(pending.request.rpc_id.text.compare_to("perm-1") == 0);
		assert(pending.request.has_diff);
		fake::fake_clear_written(&transport);
		assert(panel.respond_permission(&service, 0, AiPermissionChoice.ALLOW_ONCE, 1005));
		assert(panel.permissions.len() == 0);
		assert(fake::fake_written_count(&transport, "\"id\":\"perm-1\"") == 1);
		assert(fake::fake_written_count(&transport, "\"optionId\":\"allow-once\"") == 1);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":42,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-2\",\"title\":\"Run tests\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"c3c test\"}},\"options\":[{\"optionId\":\"yes-once\",\"name\":\"Yes\",\"kind\":\"allow_once\"},{\"optionId\":\"yes-session\",\"name\":\"Yes session\",\"kind\":\"allow_always\"},{\"optionId\":\"no\",\"name\":\"No\",\"kind\":\"reject_once\"}]}}"
			);
		panel.pump_and_consume(&service, 1006);
		assert(panel.permissions.len() == 1);
		fake::fake_clear_written(&transport);
		assert(panel.respond_permission(&service, 0, AiPermissionChoice.ALLOW_SESSION, 1007));
		assert(fake::fake_written_count(&transport, "\"id\":42") == 1);
		assert(fake::fake_written_count(&transport, "\"optionId\":\"yes-session\"") == 1);
		assert(panel.allowed_rules.len() == 1);

		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-3\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-3\",\"title\":\"Run tests\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"c3c test\"}},\"options\":[{\"optionId\":\"yes-once\",\"name\":\"Yes\",\"kind\":\"allow_once\"},{\"optionId\":\"yes-session\",\"name\":\"Yes session\",\"kind\":\"allow_always\"},{\"optionId\":\"no\",\"name\":\"No\",\"kind\":\"reject_once\"}]}}"
			);
		panel.pump_and_consume(&service, 1008);
		assert(panel.permissions.len() == 0);
		assert(fake::fake_written_count(&transport, "\"id\":\"perm-3\"") == 1);
		assert(fake::fake_written_count(&transport, "\"optionId\":\"yes-session\"") == 1);

		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-4\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-4\",\"title\":\"Unknown action\",\"kind\":\"other\"},\"options\":[{\"optionId\":\"mystery\",\"name\":\"Mystery\",\"kind\":\"unknown_option_kind\"}]}}"
			);
		panel.pump_and_consume(&service, 1009);
		assert(panel.permissions.len() == 1);
		fake::fake_clear_written(&transport);
		assert(panel.respond_permission(&service, 0, AiPermissionChoice.ALLOW_ONCE, 1010));
		assert(panel.permissions.len() == 0);
		assert(fake::fake_written_count(&transport, "\"id\":\"perm-4\"") == 1);
		assert(fake::fake_written_count(&transport, "\"outcome\":\"cancelled\"") == 1);

		fake::fake_clear_written(&transport);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"stopReason\":\"end_turn\"}}");
		panel.pump_and_consume(&service, 1011);
		assert(!session.streaming);
		assert(session.has_duration);
		assert(session.entries.get(session.entries.len() - 1).kind != AiPanelEntryKind.USER);

		assert(panel.begin_agent_prompt(&service, 0, "next", &context, 2000, &error));
		assert(session.streaming);
		fake::fake_clear_written(&transport);
		assert(panel.cancel_active(&service, 2001));
		assert(!session.streaming);
		assert(fake::fake_written_count(&transport, "\"session/cancel\"") == 1);
		assert(session.status.compare_to("Stopped") == 0);

		for (sz i = 0; i < context.len(); i++) context.get_ref(i).destroy(tmem);
		context.free();
	};
}

fn void test_ai_panel_session_switch_load_deny_and_permission_cleanup()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "First") == 0);
		List{AiContextItem} no_context;
		no_context.init(tmem);
		AiError error = { };
		assert(panel.begin_agent_prompt(&service, 0, "one", &no_context, 1000, &error));
		error.destroy(mem);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		panel.pump_and_consume(&service, 1001);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
		panel.pump_and_consume(&service, 1002);
		AiPanelSession* first = panel.active_session();
		assert(first.streaming);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-a\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"c1\",\"title\":\"Edit\",\"kind\":\"edit\",\"rawInput\":{\"path\":\"a.c3\"}},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow\",\"kind\":\"allow_once\"},{\"optionId\":\"reject-once\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]}}"
			);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":7,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"c2\",\"title\":\"Run\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo hi\"}},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow\",\"kind\":\"allow_once\"},{\"optionId\":\"reject-once\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]}}"
			);
		panel.pump_and_consume(&service, 1003);
		assert(panel.permissions.len() == 2);
		fake::fake_clear_written(&transport);
		assert(panel.respond_permission(&service, 0, AiPermissionChoice.DENY, 1004));
		assert(panel.permissions.len() == 1);
		assert(fake::fake_written_count(&transport, "\"optionId\":\"reject-once\"") == 1);
		assert(fake::fake_written_count(&transport, "\"id\":\"perm-a\"") == 1);
		fake::fake_clear_written(&transport);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"stopReason\":\"end_turn\"}}");
		panel.pump_and_consume(&service, 1005);
		assert(!first.streaming);
		assert(panel.permissions.len() == 0);
		assert(fake::fake_written_count(&transport, "\"outcome\":\"cancelled\"") == 1);

		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Second") == 1);
		assert(panel.begin_agent_prompt(&service, 1, "two", &no_context, 2000, &error));
		error.destroy(mem);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":4,\"result\":{\"sessionId\":\"sess-2\"}}");
		panel.pump_and_consume(&service, 2001);
		AiPanelSession* second = panel.active_session();
		assert(second.remote_session_id.compare_to("sess-2") == 0);
		assert(second.streaming);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":5,\"result\":{\"stopReason\":\"end_turn\"}}");
		panel.pump_and_consume(&service, 2002);
		assert(!second.streaming);

		panel.select_session(0);
		assert(panel.begin_agent_prompt(&service, 0, "again", &no_context, 3000, &error));
		error.destroy(mem);
		assert(fake::fake_written_count(&transport, "\"method\":\"session/load\"") == 1);
		assert(fake::fake_written_count(&transport, "\"sessionId\":\"sess-1\"") >= 1);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":6,\"result\":{}}");
		panel.pump_and_consume(&service, 3001);
		assert(first.streaming);
		assert(service.acp_client().session_id.compare_to("sess-1") == 0);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-b\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"c3\",\"title\":\"Delete\",\"kind\":\"delete\",\"rawInput\":{\"path\":\"a.c3\"}},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow\",\"kind\":\"allow_once\"},{\"optionId\":\"reject-once\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]}}"
			);
		panel.pump_and_consume(&service, 3002);
		assert(panel.permissions.len() == 1);
		fake::fake_clear_written(&transport);
		assert(panel.cancel_active(&service, 3003));
		assert(panel.permissions.len() == 0);
		assert(!first.streaming);
		assert(fake::fake_written_count(&transport, "\"method\":\"session/cancel\"") == 1);
		assert(fake::fake_written_count(&transport, "\"id\":\"perm-b\"") == 1);
		assert(fake::fake_written_count(&transport, "\"outcome\":\"cancelled\"") == 1);
		no_context.free();
	};
}
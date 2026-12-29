module yun::ai @test;

import std::collections::list;
import yun::ai::fake;
import yun::settings;
import yun::test_support;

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
			if (entry.kind == AiPanelEntryKind.ASSISTANT)
			{
				String plain = ai_sanitize_strip_ansi(tmem, entry.text);
				if (plain.contains("hello redworld")) saw_text = true;
				assert(entry.text.contains("\x1b[31m"));
			}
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

fn void test_ai_panel_permissions_sanitized_and_key_collision()
{
	@pool()
	{
		AcpPermissionRequest* req_a = acp_permission_new(tmem);
		defer acp_permission_destroy(req_a);
		AcpPermissionRequest* req_b = acp_permission_new(tmem);
		defer acp_permission_destroy(req_b);
		req_a.classification = AcpPermissionKind.EXECUTE_COMMAND;
		req_a.session_id = "s".copy(tmem);
		req_a.tool_name = "bash".copy(tmem);
		req_a.title = "tests".copy(tmem);
		req_a.path = "foo".copy(tmem);
		req_a.command = "ls|rm".copy(tmem);
		req_b.classification = AcpPermissionKind.EXECUTE_COMMAND;
		req_b.session_id = "s".copy(tmem);
		req_b.tool_name = "bash|tests".copy(tmem);
		req_b.title = "foo".copy(tmem);
		req_b.path = "ls".copy(tmem);
		req_b.command = "rm".copy(tmem);
		String key_a = ai_permission_rule_key(tmem, req_a);
		String key_b = ai_permission_rule_key(tmem, req_b);
		assert(key_a.compare_to(key_b) != 0);
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.remember_rule(key_a);
		assert(panel.rule_allowed(key_a));
		assert(!panel.rule_allowed(key_b));

		AcpPermissionRequest* req = acp_permission_new(mem);
		defer acp_permission_destroy(req);
		String bad = "\x1b[31m<b>Title</b></script>\x1b]0;x\x07\xE2\x80\xAE javascript:alert(1) sk-secret-1234567890";
		ai_str_set(&req.title, mem, bad);
		ai_str_set(&req.kind, mem, bad);
		ai_str_set(&req.tool_name, mem, bad);
		ai_str_set(&req.path, mem, bad);
		ai_str_set(&req.command, mem, bad);
		ai_str_set(&req.diff_path, mem, bad);
		ai_str_set(&req.diff_old_text, mem, bad);
		ai_str_set(&req.diff_new_text, mem, bad);
		AcpPermissionOption option = {
			.option_id = "allow|once".copy(mem),
			.name = bad.copy(mem),
			.kind = AcpPermissionOptionKind.ALLOW_ONCE,
		};
		req.options.push(option);
		AcpPermissionLocation location = { .path = bad.copy(mem), .line = 3 };
		req.locations.push(location);
		ai_panel_permission_sanitize_request(mem, req);
		String[8] fields = {
			req.title,
			req.kind,
			req.tool_name,
			req.path,
			req.command,
			req.diff_path,
			req.diff_old_text,
			req.diff_new_text,
		};
		for (int i = 0; i < 8; i++)
		{
			assert(!fields[i].contains("\x1b"));
			assert(!fields[i].contains("<b>"));
			assert(!fields[i].contains("</script>"));
			assert(!fields[i].contains("\xE2\x80\xAE"));
			assert(!fields[i].contains("javascript:"));
			assert(!fields[i].contains("sk-secret"));
		}
		assert(req.options.get(0).option_id.compare_to("allow|once") == 0);
		assert(!req.options.get(0).name.contains("\x1b"));
		assert(!req.options.get(0).name.contains("<b>"));
		assert(!req.locations.get(0).path.contains("\x1b"));
		assert(!req.locations.get(0).path.contains("sk-secret"));
	};
}
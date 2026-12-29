module yun::ai @test;

import std::core::dstring;
import yun::ai::fake;
import yun::settings;

fn void test_ai_panel_tool_call_key_correlates_sanitized_ids()
{
	@pool()
	{
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.AGENT, "tools") == 0);
		AiPanelSession* session = panel.active_session();
		DString builder;
		builder.init(mem, 600);
		builder.append_string("sk-secret-1234567890-<b>\x1b[31m\xE2\x80\xAE-");
		for (int i = 0; i < 320; i++) builder.append_char('x');
		String prefix = builder.str_view().copy(mem);
		builder.free();
		String raw1 = string::format(mem, "%s-one", prefix);
		String raw2 = string::format(mem, "%s-two", prefix);
		assert(raw1.len > AI_PANEL_TOOL_ID_BYTES && raw2.len > AI_PANEL_TOOL_ID_BYTES);

		AiEvent first = ai_event_make(AiEventKind.TOOL_CALL);
		first.tool_call_id = raw1.copy(mem);
		first.tool_title = "First".copy(mem);
		first.tool_kind = "execute".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &first);
		first.destroy(mem);
		assert(session.entries.len() == 1);
		AiPanelEntry* entry = session.entries.get_ref(0);
		assert(entry.tool_call_id.len <= AI_PANEL_TOOL_ID_BYTES);
		assert(!entry.tool_call_id.contains("sk-secret"));
		assert(!entry.tool_call_id.contains("<b>"));
		assert(!entry.tool_call_id.contains("\x1b"));
		assert(!entry.tool_call_id.contains("\xE2\x80\xAE"));
		assert(entry.tool_call_key.compare_to(string::format(tmem, "raw:%s", raw1)) == 0);

		AiEvent update1 = ai_event_make(AiEventKind.TOOL_CALL_UPDATE);
		update1.tool_call_id = raw1.copy(mem);
		update1.tool_status = "done".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &update1);
		update1.destroy(mem);
		assert(session.entries.len() == 1);
		entry = session.entries.get_ref(0);
		assert(entry.tool_status.compare_to("done") == 0);
		assert(entry.tool_call_key.compare_to(string::format(tmem, "raw:%s", raw1)) == 0);

		AiEvent second = ai_event_make(AiEventKind.TOOL_CALL);
		second.tool_call_id = raw2.copy(mem);
		second.tool_title = "Second".copy(mem);
		second.tool_kind = "execute".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &second);
		second.destroy(mem);
		assert(session.entries.len() == 2);
		AiPanelEntry* second_entry = session.entries.get_ref(1);
		assert(second_entry.tool_call_key.compare_to(string::format(tmem, "raw:%s", raw2)) == 0);
		AiEvent update2 = ai_event_make(AiEventKind.TOOL_CALL_UPDATE);
		update2.tool_call_id = raw2.copy(mem);
		update2.tool_status = "completed".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &update2);
		update2.destroy(mem);
		assert(session.entries.len() == 2);
		assert(session.entries.get_ref(1).tool_status.compare_to("completed") == 0);
		assert(session.entries.get_ref(0).tool_status.compare_to("done") == 0);

		AiEvent secret_a = ai_event_make(AiEventKind.TOOL_CALL);
		secret_a.tool_call_id = "sk-secret-1111111111".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &secret_a);
		secret_a.destroy(mem);
		AiEvent secret_b = ai_event_make(AiEventKind.TOOL_CALL);
		secret_b.tool_call_id = "sk-secret-2222222222".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &secret_b);
		secret_b.destroy(mem);
		assert(session.entries.len() == 4);
		AiEvent secret_update = ai_event_make(AiEventKind.TOOL_CALL_UPDATE);
		secret_update.tool_call_id = "sk-secret-2222222222".copy(mem);
		secret_update.tool_status = "done".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &secret_update);
		secret_update.destroy(mem);
		assert(session.entries.len() == 4);
		assert(session.entries.get_ref(3).tool_status.compare_to("done") == 0);
		assert(session.entries.get_ref(2).tool_status.len == 0);
		assert(!session.entries.get_ref(2).tool_call_id.contains("sk-secret"));
		assert(!session.entries.get_ref(3).tool_call_id.contains("sk-secret"));
		usz total = 0;
		for (sz i = 0; i < session.entries.len(); i++)
		{
			AiPanelEntry* item = session.entries.get_ref(i);
			assert(item.counted_bytes == ai_panel_entry_byte_total(item));
			total += item.counted_bytes;
		}
		assert(total == session.transcript_bytes);
		assert(panel.new_session(null, AiPanelMode.AGENT, "huge") == 1);
		AiPanelSession* huge = panel.active_session();
		DString huge_builder;
		huge_builder.init(mem, 5200);
		for (int i = 0; i < 5000; i++) huge_builder.append_char('h');
		String huge_prefix = huge_builder.str_view().copy(mem);
		huge_builder.free();
		String huge1       = string::format(mem, "%s-one", huge_prefix);
		String huge2       = string::format(mem, "%s-two", huge_prefix);
		AiEvent huge_first = ai_event_make(AiEventKind.TOOL_CALL);
		huge_first.tool_call_id = huge1.copy(mem);
		ai_panel_session_tool_event(huge, panel.allocator, &huge_first);
		huge_first.destroy(mem);
		assert(huge.entries.len() == 1);
		assert(huge.entries.get_ref(0).tool_call_key.len == 66);
		assert(huge.entries.get_ref(0).tool_call_key.starts_with("h:"));
		AiEvent huge_update = ai_event_make(AiEventKind.TOOL_CALL_UPDATE);
		huge_update.tool_call_id = huge1.copy(mem);
		huge_update.tool_status = "done".copy(mem);
		ai_panel_session_tool_event(huge, panel.allocator, &huge_update);
		huge_update.destroy(mem);
		assert(huge.entries.len() == 1);
		assert(huge.entries.get_ref(0).tool_status.compare_to("done") == 0);
		AiEvent huge_second = ai_event_make(AiEventKind.TOOL_CALL);
		huge_second.tool_call_id = huge2.copy(mem);
		ai_panel_session_tool_event(huge, panel.allocator, &huge_second);
		huge_second.destroy(mem);
		assert(huge.entries.len() == 2);
		assert(huge.entries.get_ref(0).tool_call_key.compare_to(huge.entries.get_ref(1).tool_call_key) != 0);
		String hashed_key = huge.entries.get_ref(0).tool_call_key.copy(mem);
		AiEvent crafted   = ai_event_make(AiEventKind.TOOL_CALL);
		crafted.tool_call_id = hashed_key.copy(mem);
		ai_panel_session_tool_event(huge, panel.allocator, &crafted);
		crafted.destroy(mem);
		assert(huge.entries.len() == 3);
		assert(huge.entries.get_ref(0).tool_call_key.compare_to(huge.entries.get_ref(2).tool_call_key) != 0);
		assert(huge.entries.get_ref(2).tool_call_key.compare_to(string::format(tmem, "raw:%s", hashed_key)) == 0);
		AiEvent crafted_update = ai_event_make(AiEventKind.TOOL_CALL_UPDATE);
		crafted_update.tool_call_id = hashed_key.copy(mem);
		crafted_update.tool_status = "crafted".copy(mem);
		ai_panel_session_tool_event(huge, panel.allocator, &crafted_update);
		crafted_update.destroy(mem);
		assert(huge.entries.len() == 3);
		assert(huge.entries.get_ref(2).tool_status.compare_to("crafted") == 0);
		assert(huge.entries.get_ref(0).tool_status.compare_to("done") == 0);
		hashed_key.free(mem);
		prefix.free(mem);
		raw1.free(mem);
		raw2.free(mem);
		huge_prefix.free(mem);
		huge1.free(mem);
		huge2.free(mem);
	};
}

fn void test_ai_panel_permission_cache_enrichment_raw_keys_prompt_again()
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
		service.acp_client()
			.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
		AiEvent ignored = { };
		assert(service.take_acp_event(&ignored));
		ignored.destroy(mem);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "A") == 0);
		AiPanelSession* session = panel.session_at(0);
		session.remote_session_id = "sess-1".copy(mem);
		session.acp_generation = service.acp_client().generation;
		session.service_epoch = service.runtime_epoch;
		session.streaming = true;

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-cache-a\",\"title\":\"Run sk-title1111111111\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo sk-aaaa1111111111\"}}}}"
			);
		panel.pump_and_consume(&service, 1000);
		assert(service.acp_client().tool_cache.len() == 1);
		AcpToolCacheEntry* cached = service.acp_client().tool_cache_find("sess-1", "call-cache-a");
		assert(cached != null);
		assert(cached.raw_title.contains("sk-title1111111111"));
		assert(cached.raw_command.contains("sk-aaaa1111111111"));
		assert(!cached.title.contains("sk-title1111111111"));
		assert(cached.title.contains("[REDACTED]"));
		assert(!cached.command.contains("sk-aaaa1111111111"));
		assert(cached.command.contains("[REDACTED]"));

		String options = "\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"allow-session\",\"name\":\"Allow session\",\"kind\":\"allow_always\"},{\"optionId\":\"deny\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]";
		String first = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":20,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-cache-a\",\"rawInput\":{\"command\":\"echo sk-aaaa1111111111\"}},%s}}",
			options
		);
		service.acp_client().handle_line(first);
		panel.pump_and_consume(&service, 1001);
		assert(panel.permissions.len() == 1);
		AcpPermissionRequest* first_req = panel.permissions.get(0).request;
		assert(!first_req.title.contains("sk-title1111111111"));
		assert(first_req.title.contains("[REDACTED]"));
		assert(!first_req.command.contains("sk-aaaa1111111111"));
		assert(first_req.command.contains("[REDACTED]"));
		assert(first_req.classification == AcpPermissionKind.EXECUTE_COMMAND);
		fake::fake_clear_written(&transport);
		assert(panel.respond_selected_permission(&service, AiPermissionChoice.ALLOW_SESSION, 1002));
		assert(panel.permissions.len() == 0);
		assert(panel.allowed_rules.len() == 1);
		assert(fake::fake_written_count(&transport, "\"optionId\":\"allow-session\"") == 1);

		fake::fake_clear_written(&transport);
		String second = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":21,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-cache-a\",\"rawInput\":{\"command\":\"echo sk-bbbb2222222222\"}},%s}}",
			options
		);
		service.acp_client().handle_line(second);
		panel.pump_and_consume(&service, 1003);
		assert(panel.permissions.len() == 1);
		assert(panel.allowed_rules.len() == 1);
		assert(transport.written.len() == 0);
		AcpPermissionRequest* second_req = panel.permissions.get(0).request;
		assert(!second_req.command.contains("sk-bbbb2222222222"));
		assert(second_req.command.contains("[REDACTED]"));
		assert(second_req.rule_key.compare_to(panel.allowed_rules.get(0)) != 0);
		assert(panel.respond_selected_permission(&service, AiPermissionChoice.DENY, 1004));

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-cache-c\",\"title\":\"Tool C sk-title3333333333\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo sk-cccc3333333333\"}}}}"
			);
		panel.pump_and_consume(&service, 1005);
		String cached_third = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":22,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-cache-c\"},%s}}",
			options
		);
		service.acp_client().handle_line(cached_third);
		panel.pump_and_consume(&service, 1006);
		assert(panel.permissions.len() == 1);
		AcpPermissionRequest* third_req = panel.permissions.get(0).request;
		assert(!third_req.title.contains("sk-title3333333333"));
		assert(third_req.title.contains("[REDACTED]"));
		assert(!third_req.command.contains("sk-cccc3333333333"));
		assert(third_req.command.contains("[REDACTED]"));
		fake::fake_clear_written(&transport);
		assert(panel.respond_selected_permission(&service, AiPermissionChoice.ALLOW_SESSION, 1007));
		assert(panel.allowed_rules.len() == 2);

		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-cache-d\",\"title\":\"Tool D sk-title4444444444\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo sk-dddd4444444444\"}}}}"
			);
		panel.pump_and_consume(&service, 1008);
		String cached_fourth = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":23,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-cache-d\"},%s}}",
			options
		);
		service.acp_client().handle_line(cached_fourth);
		panel.pump_and_consume(&service, 1009);
		assert(panel.permissions.len() == 1);
		assert(panel.allowed_rules.len() == 2);
		assert(transport.written.len() == 0);
		AcpPermissionRequest* fourth_req = panel.permissions.get(0).request;
		assert(!fourth_req.title.contains("sk-title4444444444"));
		assert(fourth_req.title.contains("[REDACTED]"));
		assert(!fourth_req.command.contains("sk-dddd4444444444"));
		assert(fourth_req.command.contains("[REDACTED]"));
		assert(fourth_req.rule_key.compare_to(panel.allowed_rules.get(0)) != 0);
		assert(fourth_req.rule_key.compare_to(panel.allowed_rules.get(1)) != 0);
	};
}
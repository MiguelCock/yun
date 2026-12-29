module yun::ai @test;

import std::core::dstring;
import yun::ai::fake;
import yun::settings;

fn void test_ai_panel_permission_event_ingest_sanitizes_and_fails_closed()
{
	@pool()
	{
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.AGENT, "A") == 0);
		AiPanelSession* session = panel.session_at(0);
		session.remote_session_id = "remote-1".copy(mem);
		session.acp_generation = 9;
		session.service_epoch = 0;
		AcpPermissionRequest* request = acp_permission_new(mem);
		request.rpc_id = { .is_string = true, .number = 0, .text = "perm-bad".copy(mem) };
		request.session_id = "remote-1".copy(mem);
		String bad = "\x1b[31m<b>Title</b>\x1b]0;x\x07\xE2\x80\xAE javascript:alert(1) sk-secret-1234567890";
		ai_str_set(&request.title, mem, bad);
		ai_str_set(&request.kind, mem, "execute");
		ai_str_set(&request.command, mem, bad);
		request.options.push(
			{
				.option_id = "allow|once".copy(mem),
				.name = bad.copy(mem),
				.kind = AcpPermissionOptionKind.ALLOW_ONCE,
			}
		);
		AiEvent event = ai_event_make(AiEventKind.PERMISSION_REQUEST);
		event.generation = 9;
		event.permission = request;
		panel.handle_event(null, &event, 1000);
		event.destroy(mem);
		assert(panel.permissions.len() == 1);
		AiPendingPermission pending = panel.permissions.get(0);
		assert(pending.session_id == session.id);
		AcpPermissionRequest* queued = pending.request;
		assert(!queued.title.contains("\x1b"));
		assert(!queued.title.contains("<b>"));
		assert(!queued.title.contains("\xE2\x80\xAE"));
		assert(!queued.title.contains("javascript:"));
		assert(!queued.title.contains("sk-secret"));
		assert(queued.title.contains("[REDACTED]"));
		assert(!queued.command.contains("\x1b"));
		assert(queued.options.get(0).option_id.compare_to("allow|once") == 0);
		assert(!queued.options.get(0).name.contains("\x1b"));
		assert(!queued.options.get(0).name.contains("sk-secret"));

		AcpPermissionRequest* stale = acp_permission_new(mem);
		stale.rpc_id = { .is_string = true, .number = 0, .text = "perm-stale".copy(mem) };
		stale.session_id = "remote-1".copy(mem);
		ai_str_set(&stale.title, mem, "Stale request");
		AiEvent stale_event = ai_event_make(AiEventKind.PERMISSION_REQUEST);
		stale_event.generation = 8;
		stale_event.permission = stale;
		panel.handle_event(null, &stale_event, 1001);
		stale_event.destroy(mem);
		assert(panel.permissions.len() == 1);
	};
}

fn void test_ai_panel_permission_rule_full_raw_key_and_display()
{
	@pool()
	{
		DString big;
		big.init(tmem, 5200);
		for (int i = 0; i < 5000; i++) big.append_char('a');
		String long_suffix_a = string::format(tmem, "%s-A", big.str_view());
		String long_suffix_b = string::format(tmem, "%s-B", big.str_view());
		DString title_big;
		title_big.init(tmem, 700);
		for (int i = 0; i < 650; i++) title_big.append_char('t');
		String title_a = string::format(tmem, "%s-A", title_big.str_view());
		String title_b = string::format(tmem, "%s-B", title_big.str_view());
		title_big.free();

		AcpPermissionRequest* req_a = acp_permission_new(mem);
		defer acp_permission_destroy(req_a);
		AcpPermissionRequest* req_b = acp_permission_new(mem);
		defer acp_permission_destroy(req_b);
		req_a.classification = AcpPermissionKind.EXECUTE_COMMAND;
		req_a.session_id = "sess-1".copy(mem);
		req_a.tool_name = "bash".copy(mem);
		req_a.title = string::format(mem, "sk-secret-1234567890 %s", title_a);
		req_a.command = string::format(mem, "echo sk-secret-1234567890 %s", long_suffix_a);
		req_b.classification = AcpPermissionKind.EXECUTE_COMMAND;
		req_b.session_id = "sess-1".copy(mem);
		req_b.tool_name = "bash".copy(mem);
		req_b.title = string::format(mem, "sk-secret-1234567890 %s", title_b);
		req_b.command = string::format(mem, "echo sk-secret-1234567890 %s", long_suffix_b);
		String raw_key_a = ai_permission_rule_key(tmem, req_a);
		String raw_key_b = ai_permission_rule_key(tmem, req_b);
		assert(raw_key_a.len == 64 && raw_key_b.len == 64);
		assert(raw_key_a.compare_to(raw_key_b) != 0);
		ai_panel_permission_sanitize_request(mem, req_a);
		ai_panel_permission_sanitize_request(mem, req_b);
		assert(req_a.title.len <= 512 && req_b.title.len <= 512);
		assert(req_a.command.len <= 4096 && req_b.command.len <= 4096);
		assert(!req_a.title.contains("sk-secret") && !req_a.command.contains("sk-secret"));
		assert(req_a.title.contains("[REDACTED]") && req_a.command.contains("[REDACTED]"));
		String key_a = ai_permission_rule_key(tmem, req_a);
		String key_b = ai_permission_rule_key(tmem, req_b);
		assert(key_a.compare_to(raw_key_a) == 0);
		assert(key_b.compare_to(raw_key_b) == 0);
		assert(key_a.compare_to(key_b) != 0);

		AcpPermissionRequest* req_c = acp_permission_new(mem);
		defer acp_permission_destroy(req_c);
		AcpPermissionRequest* req_d = acp_permission_new(mem);
		defer acp_permission_destroy(req_d);
		req_c.classification = AcpPermissionKind.EXECUTE_COMMAND;
		req_c.session_id = "sess-1".copy(mem);
		req_c.title = "\x1b[31m<b>Build</b>\x1b[0m".copy(mem);
		req_c.command = "echo <b>same</b>".copy(mem);
		req_d.classification = AcpPermissionKind.EXECUTE_COMMAND;
		req_d.session_id = "sess-1".copy(mem);
		req_d.title = "<i>Build</i>".copy(mem);
		req_d.command = "echo <i>same</i>".copy(mem);
		String raw_key_c = ai_permission_rule_key(tmem, req_c);
		String raw_key_d = ai_permission_rule_key(tmem, req_d);
		assert(raw_key_c.compare_to(raw_key_d) != 0);
		ai_panel_permission_sanitize_request(mem, req_c);
		ai_panel_permission_sanitize_request(mem, req_d);
		assert(req_c.title.compare_to("Build") == 0);
		assert(req_d.title.compare_to("Build") == 0);
		assert(req_c.title.compare_to(req_d.title) == 0);
		String key_c = ai_permission_rule_key(tmem, req_c);
		String key_d = ai_permission_rule_key(tmem, req_d);
		assert(key_c.compare_to(raw_key_c) == 0 && key_d.compare_to(raw_key_d) == 0);
		assert(key_c.compare_to(key_d) != 0);
	};
}

fn void test_ai_panel_permission_event_long_raw_keys_prompt_again()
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

		DString big;
		big.init(tmem, 5200);
		for (int i = 0; i < 5000; i++) big.append_char('a');
		String long_a = string::format(tmem, "%s-A", big.str_view());
		String long_b = string::format(tmem, "%s-B", big.str_view());
		DString title_big;
		title_big.init(tmem, 700);
		for (int i = 0; i < 650; i++) title_big.append_char('t');
		String title_a = string::format(tmem, "%s-A", title_big.str_view());
		String title_b = string::format(tmem, "%s-B", title_big.str_view());
		title_big.free();
		big.free();

		String first_request = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":10,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-10\",\"title\":\"sk-secret-1234567890 %s\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo sk-secret-1234567890 %s\"}},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"allow-session\",\"name\":\"Allow session\",\"kind\":\"allow_always\"},{\"optionId\":\"deny\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]}}",
			title_a,
			long_a
		);
		service.acp_client().handle_line(first_request);
		panel.pump_and_consume(&service, 1000);
		assert(panel.permissions.len() == 1);
		AcpPermissionRequest* shown = panel.permissions.get(0).request;
		assert(shown.title.len <= 512 && shown.command.len <= 4096);
		assert(!shown.title.contains("sk-secret") && !shown.command.contains("sk-secret"));
		assert(shown.title.contains("[REDACTED]") && shown.command.contains("[REDACTED]"));
		fake::fake_clear_written(&transport);
		assert(panel.respond_selected_permission(&service, AiPermissionChoice.ALLOW_SESSION, 1001));
		assert(panel.permissions.len() == 0);
		assert(panel.allowed_rules.len() == 1);
		assert(panel.allowed_rules.get(0).len == 64);
		assert(!panel.allowed_rules.get(0).contains("sk-secret"));
		assert(fake::fake_written_count(&transport, "\"optionId\":\"allow-session\"") == 1);

		fake::fake_clear_written(&transport);
		String second_request = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":11,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-11\",\"title\":\"sk-secret-1234567890 %s\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo sk-secret-1234567890 %s\"}},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"allow-session\",\"name\":\"Allow session\",\"kind\":\"allow_always\"},{\"optionId\":\"deny\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]}}",
			title_b,
			long_b
		);
		service.acp_client().handle_line(second_request);
		panel.pump_and_consume(&service, 1002);
		assert(panel.permissions.len() == 1);
		assert(panel.allowed_rules.len() == 1);
		assert(transport.written.len() == 0);
		AcpPermissionRequest* second_shown = panel.permissions.get(0).request;
		assert(second_shown.title.len <= 512 && second_shown.command.len <= 4096);
		assert(!second_shown.title.contains("sk-secret") && !second_shown.command.contains("sk-secret"));
	};
}

fn void test_ai_panel_permission_cache_diff_path_enrichment()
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
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-diff-a\",\"title\":\"Diff sk-title1111111111\",\"kind\":\"edit\",\"content\":[{\"type\":\"diff\"},{\"type\":\"diff\",\"path\":\"/workspace/sk-diffpath1111111111\"}]}}}"
			);
		panel.pump_and_consume(&service, 1000);
		assert(service.acp_client().tool_cache.len() == 1);
		AcpToolCacheEntry* cached = service.acp_client().tool_cache_find("sess-1", "call-diff-a");
		assert(cached != null);
		assert(cached.raw_path.compare_to("/workspace/sk-diffpath1111111111") == 0);
		assert(!cached.path.contains("sk-diffpath1111111111"));
		assert(cached.path.contains("[REDACTED]"));
		assert(session.entries.len() >= 1);
		assert(session.entries.get(session.entries.len() - 1).path.compare_to(cached.path) == 0);

		String options = "\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"allow-session\",\"name\":\"Allow session\",\"kind\":\"allow_always\"},{\"optionId\":\"deny\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]";
		String first = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":30,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-diff-a\"},%s}}",
			options
		);
		service.acp_client().handle_line(first);
		panel.pump_and_consume(&service, 1001);
		assert(panel.permissions.len() == 1);
		AcpPermissionRequest* first_req = panel.permissions.get(0).request;
		assert(first_req.classification == AcpPermissionKind.WRITE_FILE);
		assert(!first_req.path.contains("sk-diffpath1111111111"));
		assert(first_req.path.contains("[REDACTED]"));
		assert(first_req.path.compare_to(cached.path) == 0);
		fake::fake_clear_written(&transport);
		assert(panel.respond_selected_permission(&service, AiPermissionChoice.ALLOW_SESSION, 1002));
		assert(panel.allowed_rules.len() == 1);
		assert(fake::fake_written_count(&transport, "\"optionId\":\"allow-session\"") == 1);

		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-diff-b\",\"title\":\"Diff sk-title2222222222\",\"kind\":\"edit\",\"content\":[{\"type\":\"diff\"},{\"type\":\"diff\",\"path\":\"/workspace/sk-diffpath2222222222\"}]}}}"
			);
		panel.pump_and_consume(&service, 1003);
		AcpToolCacheEntry* cached_b = service.acp_client().tool_cache_find("sess-1", "call-diff-b");
		assert(cached_b != null);
		assert(cached_b.raw_path.compare_to("/workspace/sk-diffpath2222222222") == 0);
		assert(session.entries.get(session.entries.len() - 1).path.compare_to(cached_b.path) == 0);
		String second = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":31,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-diff-b\"},%s}}",
			options
		);
		service.acp_client().handle_line(second);
		panel.pump_and_consume(&service, 1004);
		assert(panel.permissions.len() == 1);
		assert(panel.allowed_rules.len() == 1);
		assert(transport.written.len() == 0);
		AcpPermissionRequest* second_req = panel.permissions.get(0).request;
		assert(!second_req.path.contains("sk-diffpath2222222222"));
		assert(second_req.path.compare_to(cached_b.path) == 0);
		assert(second_req.rule_key.compare_to(panel.allowed_rules.get(0)) != 0);
	};
}
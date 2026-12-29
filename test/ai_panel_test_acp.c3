module yun::ai @test;

import std::collections::list;
import std::collections::object;
import std::encoding::json;
import yun::ai::fake;
import yun::settings;

fn void test_ai_panel_acp_create_failure_clears_state()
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
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "A") == 0);
		List{AiContextItem} context;
		context.init(tmem);
		AiError error = { };
		assert(panel.begin_agent_prompt(&service, 0, "hello", &context, 1000, &error));
		error.destroy(mem);
		transport.fail_write = true;
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		panel.pump_and_consume(&service, 1001);
		AiPanelSession* session = panel.active_session();
		assert(!session.awaiting_acp_init && !session.awaiting_session && !session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(!panel.has_active_work());
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("failed to write"));
		bool saw_error = false;
		for (sz i = 0; i < session.entries.len(); i++)
		{
			if (session.entries.get(
				i
			).kind == AiPanelEntryKind.ERROR && session.entries.get(i).text.contains("failed to write"))
			{
				saw_error = true;
			}
		}
		assert(saw_error);
		context.free();
	};
}

fn void test_ai_panel_acp_prompt_send_disconnect_and_load_failures()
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
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "A") == 0);
		List{AiContextItem} context;
		context.init(tmem);
		AiError error = { };
		assert(panel.begin_agent_prompt(&service, 0, "hello", &context, 1000, &error));
		error.destroy(mem);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		panel.pump_and_consume(&service, 1001);
		AiPanelSession* session = panel.active_session();
		assert(session.awaiting_session && session.pending_prompt.compare_to("hello") == 0);
		transport.fail_write = true;
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
		panel.pump_and_consume(&service, 1002);
		assert(!session.awaiting_session && !session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(!panel.has_active_work());
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("failed to write"));
		context.free();

		FakeTransport transport2;
		fake::fake_init(&transport2, mem);
		defer fake::fake_free(&transport2);
		AiService service2;
		service2.init(mem);
		defer service2.destroy();
		service2.apply_settings(&s, "/workspace");
		assert(service2.attach_acp(fake::fake_transport(&transport2)));
		AiPanel panel2;
		panel2.init(mem);
		defer panel2.destroy();
		panel2.open();
		assert(panel2.new_session(service2.runtime_config(), AiPanelMode.AGENT, "B") == 0);
		List{AiContextItem} context2;
		context2.init(tmem);
		AiError error2 = { };
		assert(panel2.begin_agent_prompt(&service2, 0, "hello", &context2, 2000, &error2));
		error2.destroy(mem);
		service2.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		panel2.pump_and_consume(&service2, 2001);
		service2.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-2\"}}");
		panel2.pump_and_consume(&service2, 2002);
		session = panel2.active_session();
		assert(session.streaming);
		transport2.alive = false;
		panel2.pump_and_consume(&service2, 2003);
		assert(!session.streaming && !session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(!panel2.has_active_work());
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("exited"));
		context2.free();

		FakeTransport transport3;
		fake::fake_init(&transport3, mem);
		defer fake::fake_free(&transport3);
		AiService service3;
		service3.init(mem);
		defer service3.destroy();
		service3.apply_settings(&s, "/workspace");
		assert(service3.attach_acp(fake::fake_transport(&transport3)));
		service3.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		AiLimits limits = ai_default_limits();
		limits.max_pending_requests = 1;
		service3.acp_client().set_limits(limits);
		AiRequestRef extra = service3.acp_create_session();
		assert(extra.active());
		AiPanel panel3;
		panel3.init(mem);
		defer panel3.destroy();
		panel3.open();
		assert(panel3.new_session(service3.runtime_config(), AiPanelMode.AGENT, "C") == 0);
		List{AiContextItem} context3;
		context3.init(tmem);
		AiError error3 = { };
		assert(!panel3.begin_agent_prompt(&service3, 0, "hello", &context3, 3000, &error3));
		error3.destroy(mem);
		session = panel3.active_session();
		assert(!session.awaiting_acp_init && !session.awaiting_session && !session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(!panel3.has_active_work());
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("too many pending"));
		context3.free();

		FakeTransport transport4;
		fake::fake_init(&transport4, mem);
		defer fake::fake_free(&transport4);
		AiService service4;
		service4.init(mem);
		defer service4.destroy();
		service4.apply_settings(&s, "/workspace");
		assert(service4.attach_acp(fake::fake_transport(&transport4)));
		service4.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		AiPanel panel4;
		panel4.init(mem);
		defer panel4.destroy();
		panel4.open();
		assert(panel4.new_session(service4.runtime_config(), AiPanelMode.AGENT, "D") == 0);
		session = panel4.active_session();
		session.remote_session_id = "sess-old".copy(mem);
		transport4.fail_write = true;
		List{AiContextItem} context4;
		context4.init(tmem);
		AiError error4 = { };
		assert(!panel4.begin_agent_prompt(&service4, 0, "hello", &context4, 4000, &error4));
		error4.destroy(mem);
		assert(!session.awaiting_session && !session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(!panel4.has_active_work());
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("failed to write"));
		context4.free();
	};
}

fn void test_ai_panel_multi_session_create_and_out_of_order_prompts()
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
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "A") == 0);
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "B") == 1);
		List{AiContextItem} context;
		context.init(tmem);
		AiError error = { };
		assert(panel.begin_agent_prompt(&service, 0, "for-A", &context, 1000, &error));
		error.destroy(mem);
		assert(panel.begin_agent_prompt(&service, 1, "for-B", &context, 1001, &error));
		error.destroy(mem);
		AiPanelSession* a = panel.session_at(0);
		AiPanelSession* b = panel.session_at(1);
		assert(a.awaiting_acp_init && b.awaiting_acp_init);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		panel.pump_and_consume(&service, 1002);
		assert(a.awaiting_session && b.awaiting_session);
		assert(fake::fake_written_count(&transport, "\"session/new\"") == 2);
		fake::fake_clear_written(&transport);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-A\"}}");
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"sessionId\":\"sess-B\"}}");
		panel.pump_and_consume(&service, 1003);
		assert(a.remote_session_id.compare_to("sess-A") == 0);
		assert(b.remote_session_id.compare_to("sess-B") == 0);
		assert(a.streaming && b.streaming);
		assert(service.acp_client().session_id.compare_to("sess-B") == 0);
		bool saw_a = false;
		bool saw_b = false;
		@pool()
		{
			for (sz i = 0; i < transport.written.len(); i++)
			{
				String frame = transport.written[i];
				if (!frame.contains("\"session/prompt\"")) continue;
				Object*? parsed = json::parse(tmem, frame, JsonFlavor.JSON);
				if (catch err = parsed)
				{
					assert(false);
					continue;
				}
				Object* params = acp_obj_map(parsed, "params");
				String session = "";
				assert(params != null && acp_obj_string(params, "sessionId", &session));
				if (session.compare_to("sess-A") == 0 && frame.contains("for-A")) saw_a = true;
				if (session.compare_to("sess-B") == 0 && frame.contains("for-B")) saw_b = true;
			}
		};
		assert(saw_a && saw_b);

		service.acp_client()
			.handle_line(
				string::format(
					tmem,
					"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"stopReason\":\"end_turn\"}}",
					b.request.id
				)
			);
		panel.pump_and_consume(&service, 1004);
		assert(!b.streaming && a.streaming);
		service.acp_client()
			.handle_line(
				string::format(
					tmem,
					"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"stopReason\":\"end_turn\"}}",
					a.request.id
				)
			);
		panel.pump_and_consume(&service, 1005);
		assert(!a.streaming && !b.streaming);
		assert(!panel.has_active_work());
		context.free();
	};
}
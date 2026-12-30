module yun::ai @test;

import std::collections::list;
import yun::ai::fake;
import yun::settings;

fn void test_ai_panel_long_prompt_survives_default_timeout()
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
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "A") == 0);
		List{AiContextItem} context;
		context.init(tmem);
		AiError error = { };
		assert(panel.begin_agent_prompt(&service, 0, "change project data", &context, 1000, &error));
		error.destroy(mem);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-long\"}}");
		panel.pump_and_consume(&service, 1001);
		AiPanelSession* session = panel.active_session();
		assert(session.streaming);
		assert(session.error.len == 0);
		long start = 1000;
		for (long step = 1; step <= 5; step++)
		{
			long now = start + step * (AI_DEFAULT_REQUEST_TIMEOUT_MS + 5000);
			service.acp_client()
				.handle_line(
					"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-long\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"working\"}}}}"
				);
			panel.pump_and_consume(&service, now);
			assert(session.streaming);
			assert(session.status.len >= 0);
		}
		assert(session.streaming);
		assert(service.acp_client().pending.len() == 1);
		service.acp_client()
			.handle_line(
				string::format(
					tmem,
					"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"stopReason\":\"end_turn\"}}",
					session.request.id
				)
			);
		panel.pump_and_consume(&service, start + 6 * AI_DEFAULT_REQUEST_TIMEOUT_MS);
		assert(!session.streaming);
		assert(session.error.len == 0);
		assert(session.entries.len() >= 1);
		assert(session.entries.get(session.entries.len() - 1).text.contains("working"));
		context.free();
	};
}

fn void test_ai_panel_error_fallback_and_timeout_hint()
{
	@pool()
	{
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.AGENT, "a") == 0);
		AiPanelSession* session = panel.session_at(0);
		session.acp_generation = 4;
		session.streaming = true;
		AiEvent transport = ai_event_make(AiEventKind.ERROR);
		transport.request_id = -1;
		transport.generation = 4;
		transport.error.set(mem, AiErrorKind.TRANSPORT, 0, true, "ACP agent process exited");
		panel.handle_event(null, &transport, 1000);
		transport.destroy(mem);
		assert(!session.streaming);
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("ACP agent process exited"));
		assert(session.entries.len() == 1);

		AiEvent stale = ai_event_make(AiEventKind.ERROR);
		stale.request_id = -1;
		stale.generation = 3;
		stale.error.set(mem, AiErrorKind.TRANSPORT, 0, true, "stale");
		panel.handle_event(null, &stale, 1001);
		stale.destroy(mem);
		assert(session.error.contains("ACP agent process exited"));
		assert(session.entries.len() == 1);

		session.streaming = true;
		panel.add_error(0, "ACP request timed out: session/prompt (1000 ms without activity)");
		assert(session.error.contains("timed out"));
		assert(session.error.contains("Retry"));
		AiPanelEntry* last = session.entries.get_ref(session.entries.len() - 1);
		assert(last.kind == AiPanelEntryKind.ERROR);
		assert(last.text.contains("session/prompt"));
		assert(last.text.contains("Retry"));
		(void)session;
	};
}
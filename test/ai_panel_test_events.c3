module yun::ai @test;

import std::collections::list;
import yun::ai::fake;
import yun::settings;

fn void test_ai_panel_pending_cleared_and_idle_sessions_inactive()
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
		context.push(
			{
				.kind = AiContextKind.SELECTION,
				.path = "a.c3".copy(tmem),
				.content = "return 1;".copy(tmem),
				.start_line = 1,
				.end_line = 1,
			}
		);
		AiError error = { };
		assert(panel.begin_agent_prompt(&service, 0, "hello", &context, 1000, &error));
		error.destroy(mem);
		AiPanelSession* session = panel.active_session();
		assert(session.awaiting_acp_init && session.has_pending_prompt);
		assert(session.pending_prompt.compare_to("hello") == 0);
		assert(session.pending_context.len() == 1);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		panel.pump_and_consume(&service, 1001);
		assert(session.awaiting_session && session.has_pending_prompt);
		assert(session.pending_prompt.compare_to("hello") == 0);
		assert(session.pending_context.len() == 1);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
		panel.pump_and_consume(&service, 1002);
		assert(session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0);
		assert(session.pending_context.len() == 0);
		long prompt_id = session.request.id;
		service.acp_client()
			.handle_line(
				string::format(
					tmem,
					"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"stopReason\":\"end_turn\"}}",
					prompt_id
				)
			);
		panel.pump_and_consume(&service, 1003);
		assert(!session.streaming);
		assert(!panel.has_active_work());
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"late\"}}}}"
			);
		assert(!panel.has_active_work());
		panel.pump_and_consume(&service, 1004);
		AiEvent queued = { };
		assert(service.take_acp_event(&queued));
		assert(queued.kind == AiEventKind.TEXT_DELTA);
		assert(queued.text.compare_to("late") == 0);
		queued.destroy(mem);

		assert(panel.begin_agent_prompt(&service, 0, "again", &context, 2000, &error));
		error.destroy(mem);
		session = panel.active_session();
		assert(session.streaming && session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(panel.cancel_active(&service, 2001));
		assert(!session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(session.status.compare_to("Stopped") == 0);
		assert(!panel.has_active_work());

		assert(panel.begin_agent_prompt(&service, 0, "err", &context, 3000, &error));
		error.destroy(mem);
		session = panel.active_session();
		assert(session.streaming && session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		service.acp_client()
			.handle_line(
				string::format(
					tmem,
					"{\"jsonrpc\":\"2.0\",\"id\":%d,\"error\":{\"code\":-32603,\"message\":\"boom\"}}",
					session.request.id
				)
			);
		panel.pump_and_consume(&service, 3001);
		assert(!session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(!panel.has_active_work());
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("boom"));
		assert(!panel.mark_all_stopped(&service, 4000));
		for (sz i = 0; i < context.len(); i++) context.get_ref(i).destroy(tmem);
		context.free();
	};
}

fn void test_ai_panel_strict_event_routing_and_generations()
{
	@pool()
	{
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.AGENT, "a") == 0);
		assert(panel.new_session(null, AiPanelMode.AGENT, "b") == 1);
		AiPanelSession* a = panel.session_at(0);
		AiPanelSession* b = panel.session_at(1);
		a.remote_session_id = "sess-a".copy(mem);
		a.acp_generation = 5;
		a.streaming = true;
		a.request = { .id = 10, .generation = 7 };
		b.remote_session_id = "sess-b".copy(mem);
		b.acp_generation = 5;
		b.streaming = true;
		b.request = { .id = 11, .generation = 7 };
		panel.selected_session = 0;

		AiEvent ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.session_id = "sess-a".copy(mem);
		ev.generation = 5;
		assert(panel.session_index_for_event(&ev) == 0);
		ev.destroy(mem);
		ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.session_id = "missing".copy(mem);
		ev.generation = 5;
		assert(panel.session_index_for_event(&ev) == -1);
		ev.destroy(mem);
		ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.session_id = "sess-a".copy(mem);
		ev.generation = 4;
		assert(panel.session_index_for_event(&ev) == -1);
		ev.destroy(mem);
		ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.request_id = 11;
		ev.generation = 7;
		assert(panel.session_index_for_event(&ev) == 1);
		ev.destroy(mem);
		ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.request_id = 11;
		ev.generation = 6;
		assert(panel.session_index_for_event(&ev) == -1);
		ev.destroy(mem);
		ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.request_id = 99;
		ev.generation = 7;
		assert(panel.session_index_for_event(&ev) == -1);
		ev.destroy(mem);
		ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.session_id = "sess-a".copy(mem);
		ev.request_id = 11;
		ev.generation = 7;
		assert(panel.session_index_for_event(&ev) == -1);
		ev.destroy(mem);

		ev = ai_event_make(AiEventKind.ERROR);
		ev.request_id = 99;
		ev.generation = 7;
		ev.error.set(mem, AiErrorKind.TRANSPORT, 0, false, "late");
		panel.handle_event(null, &ev, 1000);
		assert(a.streaming && a.request.id == 10);
		assert(a.error.len == 0);
		ev.destroy(mem);

		AiPanel p2;
		p2.init(tmem);
		defer p2.destroy();
		assert(p2.new_session(null, AiPanelMode.AGENT, "w") == 0);
		AiPanelSession* w = p2.session_at(0);
		w.awaiting_session = true;
		w.session_request = { .id = 20, .generation = 3 };
		w.has_pending_prompt = true;
		w.pending_prompt = "pending".copy(tmem);
		ev = ai_event_make(AiEventKind.SESSION_READY);
		ev.request_id = 21;
		ev.generation = 3;
		ev.session_id = "wrong".copy(tmem);
		p2.handle_event(null, &ev, 0);
		ev.destroy(tmem);
		assert(w.awaiting_session && w.remote_session_id.len == 0 && w.pending_prompt.compare_to("pending") == 0);
		ev = ai_event_make(AiEventKind.SESSION_READY);
		ev.request_id = 20;
		ev.generation = 2;
		ev.session_id = "wrong".copy(tmem);
		p2.handle_event(null, &ev, 0);
		ev.destroy(tmem);
		assert(w.awaiting_session && w.remote_session_id.len == 0 && w.pending_prompt.compare_to("pending") == 0);
	};
}

fn void test_ai_panel_cancel_isolated_events_and_scoped_permissions()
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
		AiEvent event = { };
		while (service.take_acp_event(&event)) event.destroy(mem);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "a") == 0);
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "b") == 1);
		AiPanelSession* a = panel.session_at(0);
		AiPanelSession* b = panel.session_at(1);
		long gen          = service.acp_client().generation;
		a.remote_session_id = "sess-a".copy(mem);
		a.acp_generation = gen;
		a.streaming = true;
		a.service_epoch = service.runtime_epoch;
		b.remote_session_id = "sess-b".copy(mem);
		b.acp_generation = gen;
		b.streaming = true;
		b.service_epoch = service.runtime_epoch;

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-a\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-a\",\"toolCall\":{\"toolCallId\":\"ca\",\"title\":\"Run A\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo a\"}},\"options\":[{\"optionId\":\"yes\",\"name\":\"Yes\",\"kind\":\"allow_once\"},{\"optionId\":\"no\",\"name\":\"No\",\"kind\":\"reject_once\"}]}}"
			);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-b\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-b\",\"toolCall\":{\"toolCallId\":\"cb\",\"title\":\"Run B\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo b\"}},\"options\":[{\"optionId\":\"yes\",\"name\":\"Yes\",\"kind\":\"allow_once\"},{\"optionId\":\"no\",\"name\":\"No\",\"kind\":\"reject_once\"}]}}"
			);
		panel.pump_and_consume(&service, 1000);
		assert(panel.permissions.len() == 2);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-b\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"keep\"}}}}"
			);
		panel.select_session(0);
		fake::fake_clear_written(&transport);
		assert(panel.cancel_active(&service, 2000));
		assert(!a.streaming && a.status.compare_to("Stopped") == 0);
		assert(b.streaming);
		assert(panel.permissions.len() == 1);
		assert(panel.permissions.get(0).session_id == b.id);
		assert(fake::fake_written_count(&transport, "\"method\":\"session/cancel\"") == 1);
		assert(fake::fake_written_count(&transport, "sess-a") >= 1);
		assert(fake::fake_written_count(&transport, "sess-b") == 0);
		assert(fake::fake_written_count(&transport, "\"outcome\":\"cancelled\"") == 1);
		AiEvent queued = { };
		assert(service.take_acp_event(&queued));
		assert(queued.session_id.compare_to("sess-b") == 0);
		assert(queued.text.compare_to("keep") == 0);
		queued.destroy(mem);

		panel.select_session(1);
		fake::fake_clear_written(&transport);
		assert(panel.cancel_active(&service, 3000));
		assert(!b.streaming && b.status.compare_to("Stopped") == 0);
		assert(panel.permissions.len() == 0);
		assert(fake::fake_written_count(&transport, "\"method\":\"session/cancel\"") == 1);
		assert(fake::fake_written_count(&transport, "sess-b") >= 1);
		assert(fake::fake_written_count(&transport, "\"outcome\":\"cancelled\"") == 1);
	};
}

fn void test_ai_panel_stale_initialized_event_ignored()
{
	@pool()
	{
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.AGENT, "a") == 0);
		AiPanelSession* session = panel.session_at(0);
		session.awaiting_acp_init = true;
		session.acp_generation = 5;
		session.init_request_id = 7;
		session.has_pending_prompt = true;
		session.pending_prompt = "pending".copy(tmem);
		AiEvent stale_id = ai_event_make(AiEventKind.INITIALIZED);
		stale_id.request_id = 8;
		stale_id.generation = 5;
		panel.handle_event(null, &stale_id, 1000);
		stale_id.destroy(tmem);
		assert(session.awaiting_acp_init && session.has_pending_prompt);
		assert(session.pending_prompt.compare_to("pending") == 0);
		AiEvent stale_gen = ai_event_make(AiEventKind.INITIALIZED);
		stale_gen.request_id = 7;
		stale_gen.generation = 4;
		panel.handle_event(null, &stale_gen, 1001);
		stale_gen.destroy(tmem);
		assert(session.awaiting_acp_init && session.has_pending_prompt);
		assert(session.pending_prompt.compare_to("pending") == 0);
	};
}
module yun::ai @test;

import std::collections::object;
import std::core::mem;
import std::encoding::json;
import yun::ai::fake;

fn void test_ai_acp_client_malformed_and_limits()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	AiEvent event;
	client.handle_line("not json");
	assert(client.protocol_errors == 1);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.PROTOCOL);
	event.destroy(client.allocator);
	client.handle_line("[]");
	assert(client.protocol_errors == 2);
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	client.handle_line("{\"id\":1,\"result\":{}}");
	assert(client.protocol_errors == 3);
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	client.handle_line("{\"jsonrpc\":\"1.0\",\"id\":1,\"result\":{}}");
	assert(client.protocol_errors == 4);
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":5}");
	assert(client.protocol_errors == 5);
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"session/request_permission\",\"params\":{}}");
	assert(client.protocol_errors == 6);
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(ft.written.len() == 2);
	@pool()
	{
		Object*? parsed = json::parse(tmem, fake::fake_last_written(&ft), JsonFlavor.JSON);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			Object* error = acp_obj_map(parsed, "error");
			assert(error != null);
			long code = 0;
			assert(acp_obj_long(error, "code", &code) && code == -32602);
		}
	};

	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":\"abc\",\"result\":{}}");
	assert(client.ignored_messages == 1);
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":999,\"result\":{}}");
	assert(client.ignored_messages == 2);
	assert(!client.take_event(&event));
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{},\"error\":{\"code\":-32603,\"message\":\"bad\"}}");
	assert(client.pending.len() == 0);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.PROTOCOL);
	event.destroy(client.allocator);
	client.destroy();
	fake::fake_free(&ft);

	fake::fake_init(&ft, mem);
	client.init(mem, "fake-agent", "/workspace");
	AiLimits limits = ai_default_limits();
	limits.max_message_bytes = 20;
	client.set_limits(limits);
	assert(!client.attach(fake::fake_transport(&ft)));
	assert(client.status == AcpStatus.ERROR);
	assert(ft.written.len() == 0);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.LIMIT);
	event.destroy(client.allocator);
	client.destroy();
	fake::fake_free(&ft);

	fake::fake_init(&ft, mem);
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	limits = ai_default_limits();
	limits.event_capacity = 1;
	client.set_limits(limits);
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"s\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"one\"}}}}"
	);
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"s\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"two\"}}}}"
	);
	assert(client.events.len() == 1);
	assert(client.dropped_events() == 1);
	assert(client.take_event(&event));
	assert(event.text.compare_to("one") == 0);
	event.destroy(client.allocator);
	assert(!client.take_event(&event));

	limits = ai_default_limits();
	limits.max_pending_requests = 1;
	client.set_limits(limits);
	assert(client.create_session().active());
	assert(!client.create_session().active());
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.LIMIT);
	event.destroy(client.allocator);
	assert(client.pending.len() == 1);
	client.destroy();
	fake::fake_free(&ft);
}

fn void test_ai_acp_client_timeouts()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	AiLimits limits = ai_default_limits();
	limits.request_timeout_ms = 100;
	limits.acp_prompt_timeout_ms = 100;
	client.set_limits(limits);
	assert(client.attach(fake::fake_transport(&ft)));
	assert(client.pump(1000) == 0);
	AiEvent event;
	assert(!client.take_event(&event));
	assert(client.pump(1099) == 0);
	assert(!client.take_event(&event));
	(void)client.pump(1100);
	assert(client.pending.len() == 0);
	assert(client.status == AcpStatus.ERROR);
	assert(client.init_failures == 1);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.TIMEOUT);
	assert(event.request_id == 1);
	event.destroy(client.allocator);
	client.destroy();
	fake::fake_free(&ft);

	fake::fake_init(&ft, mem);
	client.init(mem, "fake-agent", "/workspace");
	client.set_limits(limits);
	assert(client.attach(fake::fake_transport(&ft)));
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.pump(1000) == 0);
	assert(client.create_session().active());
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.prompt("hello").active());
	assert(client.pump(1050) == 0);
	assert(!client.take_event(&event));
	fake::fake_clear_written(&ft);
	(void)client.pump(1100);
	assert(client.pending.len() == 0);
	assert(client.status == AcpStatus.READY);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.TIMEOUT);
	assert(event.request_id == 3);
	event.destroy(client.allocator);
	assert(fake::fake_written_count(&ft, "\"method\":\"session/cancel\"") == 1);
	client.destroy();
	fake::fake_free(&ft);
}

fn void test_ai_acp_client_error_redaction()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
	AiEvent event;
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.create_session().active());
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":2,\"error\":{\"code\":-32000,\"message\":\"login required OPENAI_API_KEY=sk-secret999\"}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.AUTH);
	assert(event.error.rpc_code == -32000);
	assert(!event.error.message.contains("sk-secret999"));
	assert(event.error.message.contains("[REDACTED]"));
	assert(!client.last_error.contains("sk-secret999"));
	assert(client.last_error.contains("[REDACTED]"));
	event.destroy(client.allocator);
	assert(client.pending.len() == 0);
	assert(client.status == AcpStatus.READY);
	client.destroy();
	fake::fake_free(&ft);
}

fn void test_ai_acp_client_event_redaction()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	AiEvent event;
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"hello OPENAI_API_KEY=sk-textsecret111\"}}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.TEXT_DELTA);
	assert(!event.text.contains("sk-textsecret111"));
	assert(event.text.contains("[REDACTED]"));
	event.destroy(client.allocator);
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-1\",\"title\":\"Run sk-titlesecret222\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo sk-commandsecret333\"},\"locations\":[{\"path\":\"/workspace/sk-pathsecret444\"}]}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.TOOL_CALL);
	assert(!event.tool_title.contains("sk-titlesecret222"));
	assert(!event.command.contains("sk-commandsecret333"));
	assert(!event.path.contains("sk-pathsecret444"));
	assert(event.tool_title.contains("[REDACTED]"));
	assert(event.command.contains("[REDACTED]"));
	assert(event.path.contains("[REDACTED]"));
	event.destroy(client.allocator);
	client.destroy();
	fake::fake_free(&ft);
}

fn void test_ai_acp_client_prompt_write_failure_clears_state()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true},\"agentInfo\":{\"name\":\"fake-agent\",\"version\":\"1\"}}}"
	);
	AiEvent event;
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.create_session().active());
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-1\",\"title\":\"Run\",\"kind\":\"execute\"}}}"
	);
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.session_id.compare_to("sess-1") == 0);
	assert(client.caps.agent_name.compare_to("fake-agent") == 0);
	assert(client.initialized && client.handshake_done);
	assert(client.tool_cache.len() == 1);

	ft.fail_write = true;
	AiRequestRef request = client.prompt("hello");
	assert(!request.active());
	assert(client.status == AcpStatus.ERROR);
	assert(client.session_id.len == 0);
	assert(client.caps.agent_name.len == 0);
	assert(client.caps.protocol_version == 0);
	assert(!client.initialized);
	assert(!client.handshake_done);
	assert(client.init_request_id == -1);
	assert(client.tool_cache.len() == 0);
	assert(client.pending.len() == 0);
	bool saw_error = false;
	while (client.take_event(&event))
	{
		if (event.kind == AiEventKind.ERROR && event.error.kind == AiErrorKind.TRANSPORT) saw_error = true;
		event.destroy(client.allocator);
	}
	assert(saw_error);
	client.destroy();
	fake::fake_free(&ft);
}

fn void test_ai_acp_client_prompt_failures_cancel_permissions()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
	AiEvent event;
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.create_session().active());
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.prompt("first").active());
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":20,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-20\",\"title\":\"Read\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
	);
	assert(client.pending_permissions.len() == 1);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.PERMISSION_REQUEST);
	event.destroy(client.allocator);
	fake::fake_clear_written(&ft);
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"error\":{\"code\":-32603,\"message\":\"agent failed\"}}");
	assert(client.pending_permissions.len() == 0);
	assert(ft.written.len() == 1);
	@pool()
	{
		Object*? parsed = json::parse(tmem, fake::fake_last_written(&ft), JsonFlavor.JSON);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			long id = 0;
			assert(acp_obj_long(parsed, "id", &id) && id == 20);
			Object* result  = acp_obj_map(parsed, "result");
			Object* outcome = acp_obj_map(result, "outcome");
			String decision = "";
			assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("cancelled") == 0);
		}
	};
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	event.destroy(client.allocator);

	assert(client.prompt("second").active());
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":21,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-21\",\"title\":\"Read\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
	);
	assert(client.pending_permissions.len() == 1);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.PERMISSION_REQUEST);
	event.destroy(client.allocator);
	fake::fake_clear_written(&ft);
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":4,\"result\":null}");
	assert(client.pending_permissions.len() == 0);
	assert(ft.written.len() == 1);
	@pool()
	{
		Object*? parsed = json::parse(tmem, fake::fake_last_written(&ft), JsonFlavor.JSON);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			long id = 0;
			assert(acp_obj_long(parsed, "id", &id) && id == 21);
			Object* result  = acp_obj_map(parsed, "result");
			Object* outcome = acp_obj_map(result, "outcome");
			String decision = "";
			assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("cancelled") == 0);
		}
	};
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.PROTOCOL);
	event.destroy(client.allocator);

	assert(client.prompt("third").active());
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":22,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-22\",\"title\":\"Read\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
	);
	assert(client.pending_permissions.len() == 1);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.PERMISSION_REQUEST);
	event.destroy(client.allocator);
	fake::fake_clear_written(&ft);
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":5,\"result\":{},\"error\":{\"code\":-32603,\"message\":\"bad envelope\"}}"
	);
	assert(client.pending_permissions.len() == 0);
	assert(ft.written.len() == 1);
	@pool()
	{
		Object*? parsed = json::parse(tmem, fake::fake_last_written(&ft), JsonFlavor.JSON);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			long id = 0;
			assert(acp_obj_long(parsed, "id", &id) && id == 22);
			Object* result  = acp_obj_map(parsed, "result");
			Object* outcome = acp_obj_map(result, "outcome");
			String decision = "";
			assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("cancelled") == 0);
		}
	};
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.PROTOCOL);
	event.destroy(client.allocator);
	client.destroy();
	fake::fake_free(&ft);
}

fn void test_ai_acp_client_session_load_result_validation()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
	);
	AiEvent event;
	assert(client.take_event(&event));
	event.destroy(client.allocator);

	assert(client.load_session("sess-a").active());
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":null}");
	assert(client.session_id.len == 0);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.PROTOCOL);
	event.destroy(client.allocator);

	assert(client.load_session("sess-b").active());
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":[]}");
	assert(client.session_id.len == 0);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.PROTOCOL);
	event.destroy(client.allocator);

	assert(client.load_session("sess-c").active());
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":4,\"result\":{}}");
	assert(client.session_id.compare_to("sess-c") == 0);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.SESSION_READY);
	assert(event.session_id.compare_to("sess-c") == 0);
	event.destroy(client.allocator);
	assert(!client.take_event(&event));
	client.destroy();
	fake::fake_free(&ft);
}
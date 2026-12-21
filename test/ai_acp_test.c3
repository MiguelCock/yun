module yun::ai @test;

import std::collections::object;
import std::core::mem;
import std::core::dstring;
import std::encoding::json;
import std::io::path;
import std::os::posix;
import std::thread;
import std::time::clock;
import yun::ai::fake;
import yun::test_support;

fn void test_ai_acp_client_initialize_fake()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	AcpClient client;
	client.init(mem, "fake-agent --stdio", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	assert(client.status == AcpStatus.STARTING);
	assert(client.pending.len() == 1);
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
			String method = "";
			assert(acp_obj_string(parsed, "method", &method));
			assert(method.compare_to("initialize") == 0);
			long id = 0;
			assert(acp_obj_long(parsed, "id", &id));
			assert(id == 1);
			Object* params = acp_obj_map(parsed, "params");
			assert(params != null);
			long version = 0;
			assert(acp_obj_long(params, "protocolVersion", &version));
			assert(version == 1);
			Object* caps = acp_obj_map(params, "clientCapabilities");
			assert(caps != null);
			bool terminal = true;
			assert(acp_obj_bool(caps, "terminal", &terminal));
			assert(!terminal);
			Object* info = acp_obj_map(params, "clientInfo");
			assert(info != null);
			String name = "";
			assert(acp_obj_string(info, "name", &name));
			assert(name.compare_to("Yun") == 0);
		}
	};

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true,\"promptCapabilities\":{\"embeddedContext\":true},\"sessionCapabilities\":{\"resume\":{}}},\"agentInfo\":{\"name\":\"fake\",\"title\":\"Fake\",\"version\":\"2\"}}}"
	);
	assert(client.status == AcpStatus.READY);
	assert(client.initialized && client.handshake_done);
	assert(client.pending.len() == 0);
	assert(client.caps.load_session);
	assert(client.caps.prompt_embedded_context);
	assert(client.caps.session_resume);
	assert(client.caps.agent_name.compare_to("fake") == 0);
	AiEvent event;
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.INITIALIZED);
	assert(event.request_id == 1);
	event.destroy(client.allocator);
	assert(!client.take_event(&event));
	client.destroy();
	fake::fake_free(&ft);
}

fn void test_ai_acp_client_session_and_prompt_events()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
	AiEvent event;
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.INITIALIZED);
	event.destroy(client.allocator);
	fake::fake_clear_written(&ft);

	AiRequestRef session_request = client.create_session();
	assert(session_request.active());
	assert(session_request.id == 2);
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
			String method = "";
			assert(acp_obj_string(parsed, "method", &method));
			assert(method.compare_to("session/new") == 0);
			Object* params = acp_obj_map(parsed, "params");
			assert(params != null);
			String cwd = "";
			assert(acp_obj_string(params, "cwd", &cwd));
			assert(cwd.compare_to("/workspace") == 0);
			Object* mcp = acp_obj_array(params, "mcpServers");
			assert(mcp != null && mcp.get_len() == 0);
		}
	};
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
	assert(client.session_id.compare_to("sess-1") == 0);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.SESSION_READY);
	assert(event.session_id.compare_to("sess-1") == 0);
	event.destroy(client.allocator);
	fake::fake_clear_written(&ft);

	AiRequestRef prompt_request = client.prompt("hello");
	assert(prompt_request.active());
	assert(prompt_request.id == 3);
	@pool()
	{
		Object*? parsed = json::parse(tmem, fake::fake_last_written(&ft), JsonFlavor.JSON);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			String method = "";
			assert(acp_obj_string(parsed, "method", &method));
			assert(method.compare_to("session/prompt") == 0);
			Object* params = acp_obj_map(parsed, "params");
			assert(params != null);
			String session = "";
			assert(acp_obj_string(params, "sessionId", &session));
			assert(session.compare_to("sess-1") == 0);
			Object* blocks = acp_obj_array(params, "prompt");
			assert(blocks != null && blocks.get_len() == 1);
			Object* block = blocks.get_at(0);
			String text   = "";
			assert(acp_obj_string(block, "text", &text));
			assert(text.compare_to("hello") == 0);
		}
	};

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"hel\"}}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.TEXT_DELTA);
	assert(event.text.compare_to("hel") == 0);
	assert(event.session_id.compare_to("sess-1") == 0);
	event.destroy(client.allocator);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"agent_thought_chunk\",\"content\":{\"type\":\"text\",\"text\":\"think\"}}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.THOUGHT_DELTA);
	assert(event.text.compare_to("think") == 0);
	event.destroy(client.allocator);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-1\",\"title\":\"Run\",\"kind\":\"execute\",\"status\":\"pending\",\"rawInput\":{\"command\":\"echo hi\"},\"locations\":[{\"path\":\"/workspace/a.c3\"}]}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.TOOL_CALL);
	assert(event.tool_call_id.compare_to("call-1") == 0);
	assert(event.tool_title.compare_to("Run") == 0);
	assert(event.tool_kind.compare_to("execute") == 0);
	assert(event.command.compare_to("echo hi") == 0);
	assert(event.path.compare_to("/workspace/a.c3") == 0);
	event.destroy(client.allocator);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call_update\",\"toolCallId\":\"call-1\",\"status\":\"in_progress\"}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.TOOL_CALL_UPDATE);
	assert(event.tool_status.compare_to("in_progress") == 0);
	assert(event.tool_title.compare_to("Run") == 0);
	assert(event.tool_kind.compare_to("execute") == 0);
	event.destroy(client.allocator);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"usage_update\",\"used\":100,\"size\":200,\"cost\":{\"amount\":0.5,\"currency\":\"USD\"}}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.USAGE);
	assert(event.has_usage);
	assert(event.usage.context_used == 100);
	assert(event.usage.context_size == 200);
	assert(event.usage.cost_currency.compare_to("USD") == 0);
	event.destroy(client.allocator);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"image\",\"mimeType\":\"image/png\",\"data\":\"AA\"}}}}"
	);
	assert(!client.take_event(&event));
	assert(client.unknown_updates == 1);

	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"stopReason\":\"end_turn\"}}");
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.PROMPT_DONE);
	assert(event.stop_reason.compare_to("end_turn") == 0);
	assert(event.request_id == 3);
	event.destroy(client.allocator);
	assert(client.pending.len() == 0);
	client.destroy();
	fake::fake_free(&ft);
}

fn void test_ai_acp_client_session_load()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":false}}}"
	);
	AiEvent event;
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	fake::fake_clear_written(&ft);

	AiRequestRef unsupported = client.load_session("sess-9");
	assert(!unsupported.active());
	assert(ft.written.len() == 0);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.UNSUPPORTED);
	event.destroy(client.allocator);
	client.destroy();
	fake::fake_free(&ft);

	fake::fake_init(&ft, mem);
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.INITIALIZED);
	event.destroy(client.allocator);
	fake::fake_clear_written(&ft);

	AiRequestRef load = client.load_session("sess-9");
	assert(load.active());
	assert(load.id == 2);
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
			String method = "";
			assert(acp_obj_string(parsed, "method", &method));
			assert(method.compare_to("session/load") == 0);
			Object* params = acp_obj_map(parsed, "params");
			assert(params != null);
			String session = "";
			assert(acp_obj_string(params, "sessionId", &session));
			assert(session.compare_to("sess-9") == 0);
			String cwd = "";
			assert(acp_obj_string(params, "cwd", &cwd));
			assert(cwd.compare_to("/workspace") == 0);
		}
	};

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-9\",\"update\":{\"sessionUpdate\":\"user_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"old\"}}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.USER_DELTA);
	assert(event.session_id.compare_to("sess-9") == 0);
	assert(event.text.compare_to("old") == 0);
	event.destroy(client.allocator);

	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{}}");
	assert(client.session_id.compare_to("sess-9") == 0);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.SESSION_READY);
	assert(event.session_id.compare_to("sess-9") == 0);
	event.destroy(client.allocator);
	client.destroy();
	fake::fake_free(&ft);
}

fn void test_ai_acp_client_permission_callback_and_events()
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
	fake::fake_clear_written(&ft);

	fake::PermissionProbe probe = { };
	client.set_permission_handler(&fake::permission_allow_once, &probe);
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":9,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-1\",\"title\":\"Run tests\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"cargo test\"},\"locations\":[{\"path\":\"/workspace/src/lib.rs\"}]},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"reject-once\",\"name\":\"Reject\",\"kind\":\"reject_once\"}]}}"
	);
	assert(probe.calls == 1);
	assert(probe.kind == AcpPermissionKind.EXECUTE_COMMAND);
	assert(probe.has_title && probe.has_command && probe.has_path);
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
			assert(acp_obj_long(parsed, "id", &id) && id == 9);
			Object* result = acp_obj_map(parsed, "result");
			assert(result != null);
			Object* outcome = acp_obj_map(result, "outcome");
			assert(outcome != null);
			String decision = "";
			String option   = "";
			assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("selected") == 0);
			assert(acp_obj_string(outcome, "optionId", &option) && option.compare_to("allow-once") == 0);
		}
	};
	assert(!client.take_event(&event));
	assert(client.pending_permissions.len() == 0);

	fake::fake_clear_written(&ft);
	client.set_permission_handler(&fake::permission_bogus, &probe);
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":10,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-2\",\"title\":\"Write\",\"kind\":\"edit\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
	);
	assert(probe.calls == 2);
	assert(probe.kind == AcpPermissionKind.WRITE_FILE);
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
			Object* result  = acp_obj_map(parsed, "result");
			Object* outcome = acp_obj_map(result, "outcome");
			String decision = "";
			assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("cancelled") == 0);
		}
	};
	assert(!client.take_event(&event));

	client.clear_permission_handler();
	fake::fake_clear_written(&ft);
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":11,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-3\",\"title\":\"Read file\",\"kind\":\"read\",\"locations\":[{\"path\":\"/workspace/a.c3\"}]},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"reject-once\",\"name\":\"Reject\",\"kind\":\"reject_once\"}]}}"
	);
	assert(ft.written.len() == 0);
	assert(client.pending_permissions.len() == 1);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.PERMISSION_REQUEST);
	assert(event.permission != null);
	assert(event.permission.classification == AcpPermissionKind.READ_FILE);
	assert(event.permission.path.compare_to("/workspace/a.c3") == 0);
	assert(event.permission.options.len() == 2);
	assert(client.respond_permission_number(11, "allow-once", false));
	assert(ft.written.len() == 1);
	assert(client.pending_permissions.len() == 0);
	@pool()
	{
		Object*? parsed = json::parse(tmem, fake::fake_last_written(&ft), JsonFlavor.JSON);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			Object* result  = acp_obj_map(parsed, "result");
			Object* outcome = acp_obj_map(result, "outcome");
			String decision = "";
			String option   = "";
			assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("selected") == 0);
			assert(acp_obj_string(outcome, "optionId", &option) && option.compare_to("allow-once") == 0);
		}
	};
	event.destroy(client.allocator);
	assert(!client.respond_permission_number(11, "allow-once", false));

	fake::fake_clear_written(&ft);
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":12,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-4\",\"title\":\"Run command\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"ls\"}},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.PERMISSION_REQUEST);
	client.cancel();
	assert(event.permission != null);
	event.destroy(client.allocator);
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
			Object* result  = acp_obj_map(parsed, "result");
			Object* outcome = acp_obj_map(result, "outcome");
			String decision = "";
			assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("cancelled") == 0);
		}
	};
	assert(client.pending_permissions.len() == 0);
	client.destroy();
	fake::fake_free(&ft);
}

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

fn void test_ai_acp_client_cancel_and_tool_cache()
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
	assert(event.kind == AiEventKind.SESSION_READY);
	event.destroy(client.allocator);
	assert(client.prompt("work").active());
	fake::fake_clear_written(&ft);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-7\",\"title\":\"Write file\",\"kind\":\"edit\",\"status\":\"pending\",\"rawInput\":{\"path\":\"/workspace/a.c3\"}}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.TOOL_CALL);
	event.destroy(client.allocator);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":25,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-7\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
	);
	assert(client.pending_permissions.len() == 1);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.PERMISSION_REQUEST);
	assert(event.permission != null);
	assert(event.permission.title.compare_to("Write file") == 0);
	assert(event.permission.kind.compare_to("edit") == 0);
	assert(event.permission.path.compare_to("/workspace/a.c3") == 0);
	assert(event.permission.classification == AcpPermissionKind.WRITE_FILE);
	client.cancel();
	assert(client.cancel_generation == 1);
	assert(client.pending_permissions.len() == 0);
	event.destroy(client.allocator);
	assert(ft.written.len() == 2);
	bool saw_cancel            = false;
	bool saw_cancelled_outcome = false;
	@pool()
	{
		for (sz i = 0; i < ft.written.len(); i++)
		{
			Object*? parsed = json::parse(tmem, ft.written[i], JsonFlavor.JSON);
			if (catch err = parsed)
			{
				assert(false);
			}
			else
			{
				String method = "";
				if (acp_obj_string(parsed, "method", &method) && method.compare_to("session/cancel") == 0)
				{
					Object* params = acp_obj_map(parsed, "params");
					assert(params != null);
					String session = "";
					assert(acp_obj_string(params, "sessionId", &session));
					assert(session.compare_to("sess-1") == 0);
					saw_cancel = true;
				}
				Object* result = acp_obj_map(parsed, "result");
				if (result)
				{
					Object* outcome = acp_obj_map(result, "outcome");
					String decision = "";
					if (outcome && acp_obj_string(
						outcome,
						"outcome",
						&decision
					) && decision.compare_to("cancelled") == 0)
					{
						saw_cancelled_outcome = true;
					}
				}
			}
		}
	};
	assert(saw_cancel);
	assert(saw_cancelled_outcome);
	assert(!client.respond_permission_number(25, "allow-once", false));

	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"stopReason\":\"cancelled\"}}");
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.PROMPT_DONE);
	assert(event.stop_reason.compare_to("cancelled") == 0);
	event.destroy(client.allocator);
	client.destroy();
	fake::fake_free(&ft);
}

fn void test_ai_acp_client_permission_limit_and_unsupported_request()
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
	AiLimits limits = ai_default_limits();
	limits.max_pending_permissions = 1;
	client.set_limits(limits);
	fake::fake_clear_written(&ft);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":20,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-20\",\"title\":\"Read\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
	);
	assert(client.pending_permissions.len() == 1);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.PERMISSION_REQUEST);
	assert(event.permission != null);
	event.destroy(client.allocator);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":21,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-21\",\"title\":\"Read\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
	);
	assert(client.pending_permissions.len() == 1);
	assert(ft.written.len() == 1);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.LIMIT);
	event.destroy(client.allocator);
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

	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":30,\"method\":\"fs/read_text_file\",\"params\":{}}");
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
			long id = 0;
			assert(acp_obj_long(parsed, "id", &id) && id == 30);
			Object* error = acp_obj_map(parsed, "error");
			long code     = 0;
			assert(error != null && acp_obj_long(error, "code", &code) && code == -32601);
		}
	};
	assert(!client.take_event(&event));

	client.cancel();
	assert(client.pending_permissions.len() == 0);
	assert(ft.written.len() == 3);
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

fn void test_ai_acp_client_transport_loss_and_backoff()
{
	AcpClient client;
	client.init(mem, "yun-missing-acp-agent-546-does-not-exist", "/workspace");
	assert(!client.start());
	assert(client.status == AcpStatus.ERROR);
	assert(client.init_failures == 1);
	assert(client.last_error.contains("failed to start"));
	assert(client.pending.len() == 0);
	AiEvent event;
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.TRANSPORT);
	event.destroy(client.allocator);

	assert(client.pump(1000) == 0);
	assert(client.status == AcpStatus.ERROR);
	assert(client.backoff_ms == 1000);
	assert(client.restart_at_ms == 2000);
	assert(client.restart_scheduled);
	assert(client.pump(1500) == 0);
	assert(client.init_failures == 1);
	assert(client.restart_at_ms == 2000);

	(void)client.pump(2000);
	assert(client.init_failures == 2);
	assert(client.backoff_ms == 2000);
	assert(client.restart_at_ms == 4000);
	assert(client.restart_scheduled);
	while (client.take_event(&event))
	{
		assert(event.kind == AiEventKind.ERROR);
		event.destroy(client.allocator);
	}

	(void)client.pump(4000);
	assert(client.init_failures == 3);
	assert(client.backoff_ms == 4000);
	assert(client.restart_at_ms == 8000);
	while (client.take_event(&event)) event.destroy(client.allocator);

	(void)client.pump(8000);
	assert(client.init_failures == 4);
	assert(client.backoff_ms == 8000);
	assert(client.restart_at_ms == 16000);
	while (client.take_event(&event)) event.destroy(client.allocator);

	(void)client.pump(16000);
	assert(client.init_failures == 5);
	assert(client.status == AcpStatus.STOPPED);
	assert(!client.restart_scheduled);
	assert(client.restart_at_ms == 0);
	while (client.take_event(&event)) event.destroy(client.allocator);
	assert(client.pump(30000) == 0);
	assert(client.status == AcpStatus.STOPPED);
	assert(!client.take_event(&event));
	client.destroy();

	FakeTransport ft;
	fake::fake_init(&ft, mem);
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.create_session().active());
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.generation == 1);

	ft.alive = false;
	(void)client.pump(100);
	assert(client.status == AcpStatus.ERROR);
	assert(client.session_id.len == 0);
	assert(client.backoff_ms == 1000);
	assert(client.restart_at_ms == 1100);
	assert(client.restart_scheduled);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.error.kind == AiErrorKind.TRANSPORT);
	event.destroy(client.allocator);

	ft.alive = true;
	fake::fake_clear_written(&ft);
	assert(client.pump(1099) == 0);
	assert(client.restart_scheduled);
	(void)client.pump(1100);
	assert(client.status == AcpStatus.STARTING);
	assert(client.generation == 2);
	assert(client.pending.len() == 1);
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
			String method = "";
			assert(acp_obj_string(parsed, "method", &method));
			assert(method.compare_to("initialize") == 0);
			long id = 0;
			assert(acp_obj_long(parsed, "id", &id) && id == 3);
		}
	};
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
	assert(client.status == AcpStatus.READY);
	assert(client.init_failures == 0);
	assert(client.backoff_ms == 0);
	assert(!client.restart_scheduled);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.INITIALIZED);
	event.destroy(client.allocator);
	client.destroy();
	fake::fake_free(&ft);
}

fn void test_ai_acp_client_threaded_fake_eof()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	fake::fake_clear_written(&ft);
	AiLimits limits = ai_default_limits();
	limits.max_message_bytes = 256;
	client.set_limits(limits);
	DString big;
	big.init(tmem);
	for (int i = 0; i < 5000; i++) big.append_char('x');
	big.append_char('\n');
	big.append_string(
		"not-json\n\n{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}\n"
	);
	fake::fake_set_input(&ft, big.str_view());
	assert(client.start_threads());
	bool saw_initialized = false;
	bool saw_protocol    = false;
	bool saw_lost        = false;
	bool saw_oversized   = false;
	for (int attempt = 0; attempt < 2000; attempt++)
	{
		limits.max_message_bytes = 256;
		client.set_limits(limits);
		(void)client.pump(1000);
		AiEvent event;
		while (client.take_event(&event))
		{
			if (event.kind == AiEventKind.INITIALIZED) saw_initialized = true;
			if (event.kind == AiEventKind.ERROR)
			{
				if (event.error.kind == AiErrorKind.PROTOCOL) saw_protocol = true;
				if (event.error.kind == AiErrorKind.TRANSPORT) saw_lost = true;
				if (event.error.kind == AiErrorKind.LIMIT) saw_oversized = true;
			}
			event.destroy(client.allocator);
		}
		if (saw_initialized && saw_protocol && saw_lost && saw_oversized) break;
		thread::sleep_ms(1);
	}
	assert(saw_initialized);
	assert(saw_protocol);
	assert(saw_lost);
	assert(saw_oversized);
	assert(client.protocol_errors >= 2);
	assert(client.status == AcpStatus.ERROR);
	client.destroy();
	fake::fake_free(&ft);
}

fn void test_ai_acp_client_process_helper()
{
	$if env::WIN32:
		test_support::skip("ACP process helper test uses POSIX sh");
		return;
	$endif
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-acp-proc");
		defer test_support::temp_dir_cleanup(&tmp);
		String script = "#!/bin/sh\n"
			"echo '{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":false},\"agentInfo\":{\"name\":\"fake-acp\",\"version\":\"1\"}}}'\n"
			"echo 'OPENAI_API_KEY=sk-secret123' >&2\n"
			"while IFS= read -r line; do\n"
			"  case $line in\n"
			"    *session/new*) echo '{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}' ;;\n"
			"    *session/prompt*)\n"
			"      echo '{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"hello from fake\"}}}}'\n"
			"      echo '{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"stopReason\":\"end_turn\"}}' ;;\n"
			"  esac\n"
			"done\n";
		Path script_path = tmp.write_text(tmem, "fake_acp.sh", script);
		String command   = string::format(tmem, "sh \"%s\"", (String)script_path);
		AcpClient client;
		client.init(mem, command, "/workspace");
		defer client.destroy();
		assert(client.start());
		bool initialized   = false;
		bool session_sent  = false;
		bool session_ready = false;
		bool prompt_sent   = false;
		bool text_seen     = false;
		bool done          = false;
		bool stderr_seen   = false;
		long started       = (long)(clock::now() / 1_000_000);
		while (true)
		{
			long now = (long)(clock::now() / 1_000_000);
			(void)client.pump(now);
			AiEvent event;
			while (client.take_event(&event))
			{
				if (event.kind == AiEventKind.INITIALIZED) initialized = true;
				if (event.kind == AiEventKind.SESSION_READY) session_ready = true;
				if (event.kind == AiEventKind.TEXT_DELTA)
				{
					if (event.text.contains("hello from fake")) text_seen = true;
				}
				if (event.kind == AiEventKind.PROMPT_DONE)
				{
					if (event.stop_reason.compare_to("end_turn") == 0) done = true;
				}
				event.destroy(client.allocator);
			}
			if (initialized && !session_sent)
			{
				session_sent = true;
				assert(client.create_session().active());
			}
			if (session_ready && !prompt_sent)
			{
				prompt_sent = true;
				assert(client.prompt("hello").active());
			}
			if (client.last_error.contains("[REDACTED]") && !client.last_error.contains("sk-secret123"))
			{
				stderr_seen = true;
			}
			if (initialized && session_ready && text_seen && done && stderr_seen) break;
			assert(now - started < 5000);
			thread::sleep_ms(5);
		}
		assert(client.status == AcpStatus.READY);
		assert(client.session_id.compare_to("sess-1") == 0);
	};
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
fn void test_ai_acp_client_string_rpc_id_permission()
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
	fake::fake_clear_written(&ft);
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":\"req-1\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-str\",\"title\":\"Read\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.PERMISSION_REQUEST);
	assert(event.permission != null);
	assert(event.permission.rpc_id.is_string);
	assert(event.permission.rpc_id.text.compare_to("req-1") == 0);
	assert(client.pending_permissions.len() == 1);
	assert(client.respond_permission(event.permission.rpc_id, "allow-once", false));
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
			Object*? id_opt = parsed.get("id");
			if (try id_obj = id_opt)
			{
				String id = "";
				assert(id_obj.is_string() && id_obj.s.compare_to("req-1") == 0);
				(void)id;
			}
			else
			{
				assert(false);
			}
			Object* result  = acp_obj_map(parsed, "result");
			Object* outcome = acp_obj_map(result, "outcome");
			String decision = "";
			assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("selected") == 0);
		}
	};
	event.destroy(client.allocator);
	assert(client.pending_permissions.len() == 0);
	assert(!client.respond_permission_number(1, "allow-once", false));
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

fn void test_ai_acp_client_attach_close_callback()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	client.stop();
	assert(ft.close_count == 1);
	client.destroy();
	assert(ft.close_count == 1);
	fake::fake_free(&ft);

	fake::fake_init(&ft, mem);
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	assert(ft.close_count == 0);
	client.destroy();
	assert(ft.close_count == 1);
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

fn void test_ai_acp_client_respond_permission_validates_option()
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
	fake::fake_clear_written(&ft);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":30,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-30\",\"title\":\"Read\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"reject-once\",\"name\":\"Reject\",\"kind\":\"reject_once\"}]}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.PERMISSION_REQUEST);
	assert(client.pending_permissions.len() == 1);
	assert(client.respond_permission_number(30, "not-offered", false));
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
			assert(acp_obj_long(parsed, "id", &id) && id == 30);
			Object* result  = acp_obj_map(parsed, "result");
			Object* outcome = acp_obj_map(result, "outcome");
			String decision = "";
			assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("cancelled") == 0);
		}
	};
	event.destroy(client.allocator);

	fake::fake_clear_written(&ft);
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":31,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-31\",\"title\":\"Read\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"reject-once\",\"name\":\"Reject\",\"kind\":\"reject_once\"}]}}"
	);
	assert(client.take_event(&event));
	assert(client.respond_permission_number(31, "reject-once", false));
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
			assert(acp_obj_long(parsed, "id", &id) && id == 31);
			Object* result  = acp_obj_map(parsed, "result");
			Object* outcome = acp_obj_map(result, "outcome");
			String decision = "";
			String option   = "";
			assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("selected") == 0);
			assert(acp_obj_string(outcome, "optionId", &option) && option.compare_to("reject-once") == 0);
		}
	};
	event.destroy(client.allocator);
	assert(client.pending_permissions.len() == 0);
	client.destroy();
	fake::fake_free(&ft);
}

fn void test_ai_acp_process_reaped_posix()
{
	$if env::WIN32:
		test_support::skip("process reaping test uses POSIX waitpid");
		return;
	$endif
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-acp-reap");
		defer test_support::temp_dir_cleanup(&tmp);
		String script = "#!/bin/sh\n"
			"echo $$ > \"$1\"\n"
			"echo '{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}'\n"
			"while IFS= read -r line; do :; done\n";
		Path script_path = tmp.write_text(tmem, "reap_acp.sh", script);
		Path pid_path    = tmp.child(tmem, "agent.pid");
		String command   = string::format(tmem, "sh \"%s\" \"%s\"", (String)script_path, (String)pid_path);
		AcpClient client;
		client.init(mem, command, "/workspace");
		defer client.destroy();
		assert(client.start());
		bool initialized = false;
		bool pid_ready   = false;
		long started     = (long)(clock::now() / 1_000_000);
		while (!initialized || !pid_ready)
		{
			long now = (long)(clock::now() / 1_000_000);
			(void)client.pump(now);
			AiEvent event;
			while (client.take_event(&event))
			{
				if (event.kind == AiEventKind.INITIALIZED) initialized = true;
				event.destroy(client.allocator);
			}
			if (path::exists(pid_path))
			{
				long? size_opt = path::file_size(pid_path);
				if (try size = size_opt)
				{
					if (size > 0) pid_ready = true;
				}
			}
			if (initialized && pid_ready) break;
			assert(now - started < 5000);
			thread::sleep_ms(2);
		}
		char[] pid_data = test_support::read_file(tmem, pid_path);
		String pid_text = ((String)pid_data).trim();
		long? pid_opt   = pid_text.to_long();
		if (catch err = pid_opt)
		{
			assert(false);
		}
		else
		{
			int pid = (int)pid_opt;
			client.stop();
			assert(client.status == AcpStatus.STOPPED);
			int status = 0;
			int result = (int)posix::waitpid(pid, &status, posix::WNOHANG);
			assert(result == -1);
		}
	};
}
fn void test_ai_acp_client_attach_restart_survives_close()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	ft.invalidate_on_close = true;
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	assert(ft.close_count == 0);
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
	AiEvent event;
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.create_session().active());
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
	assert(client.take_event(&event));
	event.destroy(client.allocator);

	ft.alive = false;
	(void)client.pump(100);
	while (client.take_event(&event))
	{
		assert(event.kind == AiEventKind.ERROR);
		event.destroy(client.allocator);
	}
	assert(client.status == AcpStatus.ERROR);
	assert(client.restart_scheduled);
	assert(ft.close_count == 0);

	ft.alive = true;
	fake::fake_clear_written(&ft);
	(void)client.pump(1100);
	assert(client.status == AcpStatus.STARTING);
	assert(client.restart_scheduled == false);
	assert(client.pending.len() == 1);
	assert(ft.close_count == 0);
	assert(!ft.fail_write);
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
			String method = "";
			assert(acp_obj_string(parsed, "method", &method));
			assert(method.compare_to("initialize") == 0);
			long id = 0;
			assert(acp_obj_long(parsed, "id", &id) && id == 3);
		}
	};
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
	assert(client.status == AcpStatus.READY);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.INITIALIZED);
	event.destroy(client.allocator);

	client.destroy();
	assert(ft.close_count == 1);
	assert(ft.fail_write);
	fake::fake_free(&ft);
}
fn void test_ai_acp_client_multi_session_prompt_routing()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	defer fake::fake_free(&ft);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	defer client.destroy();
	assert(client.attach(fake::fake_transport(&ft)));
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
	);
	AiEvent event;
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.INITIALIZED);
	event.destroy(client.allocator);
	assert(client.create_session().active());
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-A\"}}");
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.SESSION_READY && event.session_id.compare_to("sess-A") == 0);
	event.destroy(client.allocator);
	assert(client.create_session().active());
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"sessionId\":\"sess-B\"}}");
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.SESSION_READY && event.session_id.compare_to("sess-B") == 0);
	event.destroy(client.allocator);
	assert(client.session_id.compare_to("sess-B") == 0);
	fake::fake_clear_written(&ft);

	AiRequestRef prompt_a = client.prompt_for_session("sess-A", "for-A");
	assert(prompt_a.active());
	assert(client.pending.get(client.pending.len() - 1).session_id.compare_to("sess-A") == 0);
	AiRequestRef prompt_b = client.prompt_for_session("sess-B", "for-B");
	assert(prompt_b.active());
	assert(client.pending.get(client.pending.len() - 1).session_id.compare_to("sess-B") == 0);
	assert(ft.written.len() == 2);
	bool saw_a = false;
	bool saw_b = false;
	@pool()
	{
		for (sz i = 0; i < ft.written.len(); i++)
		{
			Object*? parsed = json::parse(tmem, ft.written[i], JsonFlavor.JSON);
			if (catch err = parsed)
			{
				assert(false);
				continue;
			}
			String method = "";
			assert(acp_obj_string(parsed, "method", &method) && method.compare_to("session/prompt") == 0);
			Object* params = acp_obj_map(parsed, "params");
			assert(params != null);
			String session = "";
			assert(acp_obj_string(params, "sessionId", &session));
			Object* blocks = acp_obj_array(params, "prompt");
			assert(blocks != null && blocks.get_len() > 0);
			String text = "";
			assert(acp_obj_string(blocks.get_at(0), "text", &text));
			if (session.compare_to("sess-A") == 0 && text.compare_to("for-A") == 0) saw_a = true;
			if (session.compare_to("sess-B") == 0 && text.compare_to("for-B") == 0) saw_b = true;
		}
	};
	assert(saw_a && saw_b);

	client.handle_line(
		string::format(tmem, "{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"stopReason\":\"end_turn\"}}", prompt_b.id)
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.PROMPT_DONE);
	assert(event.request_id == prompt_b.id);
	assert(event.session_id.compare_to("sess-B") == 0);
	event.destroy(client.allocator);
	client.handle_line(
		string::format(tmem, "{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"stopReason\":\"end_turn\"}}", prompt_a.id)
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.PROMPT_DONE);
	assert(event.request_id == prompt_a.id);
	assert(event.session_id.compare_to("sess-A") == 0);
	event.destroy(client.allocator);
	assert(client.session_id.compare_to("sess-B") == 0);
}

fn void test_ai_acp_client_multi_session_permission_isolation()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	defer fake::fake_free(&ft);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	defer client.destroy();
	assert(client.attach(fake::fake_transport(&ft)));
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
	AiEvent event;
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.create_session().active());
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-A\"}}");
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.create_session().active());
	client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"sessionId\":\"sess-B\"}}");
	assert(client.take_event(&event));
	event.destroy(client.allocator);

	AiLimits limits = ai_default_limits();
	limits.request_timeout_ms = 100;
	client.set_limits(limits);
	assert(client.pump(0) == 0);
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":10,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-A\",\"toolCall\":{\"toolCallId\":\"call-a\",\"title\":\"A\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow\",\"kind\":\"allow_once\"}]}}"
	);
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":11,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-B\",\"toolCall\":{\"toolCallId\":\"call-b\",\"title\":\"B\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow\",\"kind\":\"allow_once\"}]}}"
	);
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.pending_permissions.len() == 2);

	fake::fake_clear_written(&ft);
	AiRequestRef prompt_a = client.prompt_for_session("sess-A", "slow");
	assert(prompt_a.active());
	assert(client.pump(50) == 0);
	AiRequestRef prompt_b = client.prompt_for_session("sess-B", "later");
	assert(prompt_b.active());
	fake::fake_clear_written(&ft);
	(void)client.pump(101);
	assert(client.pending.len() == 1);
	assert(client.pending.get(0).id == prompt_b.id);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.request_id == prompt_a.id);
	assert(event.error.kind == AiErrorKind.TIMEOUT);
	event.destroy(client.allocator);
	assert(client.pending_permissions.len() == 1);
	assert(client.pending_permissions.get(0).session_id.compare_to("sess-B") == 0);
	bool cancel_a     = false;
	bool cancel_b     = false;
	bool cancelled_10 = false;
	bool cancelled_11 = false;
	@pool()
	{
		for (sz i = 0; i < ft.written.len(); i++)
		{
			Object*? parsed = json::parse(tmem, ft.written[i], JsonFlavor.JSON);
			if (catch err = parsed)
			{
				assert(false);
				continue;
			}
			String method = "";
			if (acp_obj_string(parsed, "method", &method) && method.compare_to("session/cancel") == 0)
			{
				Object* params = acp_obj_map(parsed, "params");
				String session = "";
				if (params && acp_obj_string(params, "sessionId", &session))
				{
					if (session.compare_to("sess-A") == 0) cancel_a = true;
					if (session.compare_to("sess-B") == 0) cancel_b = true;
				}
			}
			long id         = 0;
			Object* result  = acp_obj_map(parsed, "result");
			Object* outcome = result ? acp_obj_map(result, "outcome") : null;
			String decision = "";
			if (acp_obj_long(
				parsed,
				"id",
				&id
			) && outcome && acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("cancelled") == 0)
			{
				if (id == 10) cancelled_10 = true;
				if (id == 11) cancelled_11 = true;
			}
		}
	};
	assert(cancel_a && !cancel_b);
	assert(cancelled_10 && !cancelled_11);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":12,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-A\",\"toolCall\":{\"toolCallId\":\"call-a2\",\"title\":\"A2\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow\",\"kind\":\"allow_once\"}]}}"
	);
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.pending_permissions.len() == 2);
	fake::fake_clear_written(&ft);
	client.handle_line(
		string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":%d,\"error\":{\"code\":-32603,\"message\":\"boom\"}}",
			prompt_b.id
		)
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR && event.request_id == prompt_b.id);
	event.destroy(client.allocator);
	assert(client.pending_permissions.len() == 1);
	assert(client.pending_permissions.get(0).session_id.compare_to("sess-A") == 0);
	bool cancelled_11_error = false;
	bool cancelled_12_error = false;
	@pool()
	{
		for (sz i = 0; i < ft.written.len(); i++)
		{
			Object*? parsed = json::parse(tmem, ft.written[i], JsonFlavor.JSON);
			if (catch err = parsed)
			{
				assert(false);
				continue;
			}
			long id         = 0;
			Object* result  = acp_obj_map(parsed, "result");
			Object* outcome = result ? acp_obj_map(result, "outcome") : null;
			String decision = "";
			if (acp_obj_long(
				parsed,
				"id",
				&id
			) && outcome && acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("cancelled") == 0)
			{
				if (id == 11) cancelled_11_error = true;
				if (id == 12) cancelled_12_error = true;
			}
		}
	};
	assert(cancelled_11_error && !cancelled_12_error);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":13,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-B\",\"toolCall\":{\"toolCallId\":\"call-b2\",\"title\":\"B2\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow\",\"kind\":\"allow_once\"}]}}"
	);
	assert(client.take_event(&event));
	event.destroy(client.allocator);
	assert(client.pending_permissions.len() == 2);
	fake::fake_clear_written(&ft);
	AiRequestRef prompt_a2 = client.prompt_for_session("sess-A", "malformed");
	assert(prompt_a2.active());
	client.handle_line(string::format(tmem, "{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":null}", prompt_a2.id));
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR);
	assert(event.request_id == prompt_a2.id);
	event.destroy(client.allocator);
	assert(client.pending_permissions.len() == 1);
	assert(client.pending_permissions.get(0).session_id.compare_to("sess-B") == 0);
	bool cancelled_12_malformed = false;
	bool cancelled_13_malformed = false;
	@pool()
	{
		for (sz i = 0; i < ft.written.len(); i++)
		{
			Object*? parsed = json::parse(tmem, ft.written[i], JsonFlavor.JSON);
			if (catch err = parsed)
			{
				assert(false);
				continue;
			}
			long id         = 0;
			Object* result  = acp_obj_map(parsed, "result");
			Object* outcome = result ? acp_obj_map(result, "outcome") : null;
			String decision = "";
			if (acp_obj_long(
				parsed,
				"id",
				&id
			) && outcome && acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("cancelled") == 0)
			{
				if (id == 12) cancelled_12_malformed = true;
				if (id == 13) cancelled_13_malformed = true;
			}
		}
	};
	assert(cancelled_12_malformed && !cancelled_13_malformed);
}

fn void test_ai_acp_client_tool_cache_raw_metadata_and_cleanup()
{
	@pool()
	{
		FakeTransport ft;
		fake::fake_init(&ft, mem);
		defer fake::fake_free(&ft);
		TrackingAllocator tracker;
		tracker.init(mem);
		defer tracker.free();
		Allocator tracked = &tracker;
		{
			AcpClient client;
			client.init(tracked, "fake-agent", "/workspace");
			assert(client.attach(fake::fake_transport(&ft)));
			client.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}"
			);
			AiEvent event;
			assert(client.take_event(&event));
			assert(event.kind == AiEventKind.INITIALIZED);
			event.destroy(client.allocator);
			fake::fake_clear_written(&ft);
			client.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-raw\",\"title\":\"Run sk-title1111111111\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo sk-command1111111111\"},\"locations\":[{\"path\":\"/workspace/sk-path1111111111\"}]}}}"
			);
			assert(client.take_event(&event));
			assert(event.kind == AiEventKind.TOOL_CALL);
			assert(!event.tool_title.contains("sk-title1111111111"));
			assert(!event.command.contains("sk-command1111111111"));
			assert(!event.path.contains("sk-path1111111111"));
			assert(event.tool_title.contains("[REDACTED]"));
			assert(event.command.contains("[REDACTED]"));
			assert(event.path.contains("[REDACTED]"));
			event.destroy(client.allocator);
			assert(client.tool_cache.len() == 1);
			AcpToolCacheEntry* cached = client.tool_cache_find("s1", "call-raw");
			assert(cached != null);
			assert(cached.raw_title.contains("sk-title1111111111"));
			assert(cached.raw_kind.compare_to("execute") == 0);
			assert(cached.raw_path.contains("sk-path1111111111"));
			assert(cached.raw_command.contains("sk-command1111111111"));
			assert(!cached.title.contains("sk-title1111111111"));
			assert(cached.title.contains("[REDACTED]"));
			assert(!cached.command.contains("sk-command1111111111"));
			assert(cached.command.contains("[REDACTED]"));
			assert(!cached.path.contains("sk-path1111111111"));
			assert(cached.path.contains("[REDACTED]"));
			assert(cached.raw_title.len + cached.raw_kind.len + cached.raw_path.len
				+ cached.raw_command.len <= AI_TOOL_CACHE_RAW_BYTES);

			client.clear_tool_cache();
			assert(client.tool_cache.len() == 0);
			client.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-raw-2\",\"title\":\"Run sk-title2222222222\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo sk-command2222222222\"}}}}"
			);
			assert(client.take_event(&event));
			event.destroy(client.allocator);
			assert(client.tool_cache.len() == 1);
			client.stop();
			assert(client.tool_cache.len() == 0);
			client.destroy();
		}
		assert(!tracker.has_leaks());
	};
}

fn void test_ai_acp_client_cancel_session_permissions_write_failure_safe()
{
	@pool()
	{
		FakeTransport ft;
		fake::fake_init(&ft, mem);
		defer fake::fake_free(&ft);
		TrackingAllocator tracker;
		tracker.init(mem);
		defer tracker.free();
		Allocator tracked = &tracker;
		{
			AcpClient client;
			client.init(tracked, "fake-agent", "/workspace");
			assert(client.attach(fake::fake_transport(&ft)));
			client.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}"
			);
			AiEvent event;
			assert(client.take_event(&event));
			assert(event.kind == AiEventKind.INITIALIZED);
			event.destroy(client.allocator);
			client.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":10,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-other\",\"toolCall\":{\"toolCallId\":\"call-a\",\"title\":\"A\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow\",\"kind\":\"allow_once\"}]}}"
			);
			assert(client.take_event(&event));
			assert(event.kind == AiEventKind.PERMISSION_REQUEST);
			event.destroy(client.allocator);
			client.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":11,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-b\",\"title\":\"B\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow\",\"kind\":\"allow_once\"}]}}"
			);
			assert(client.take_event(&event));
			assert(event.kind == AiEventKind.PERMISSION_REQUEST);
			event.destroy(client.allocator);
			assert(client.pending_permissions.len() == 2);
			fake::fake_clear_written(&ft);
			ft.fail_write = true;
			client.cancel_pending_permissions_for_session("sess-1");
			assert(client.pending_permissions.len() == 0);
			assert(client.status == AcpStatus.ERROR);
			assert(client.take_event(&event));
			assert(event.kind == AiEventKind.ERROR);
			assert(event.error.kind == AiErrorKind.TRANSPORT);
			event.destroy(client.allocator);
			client.destroy();
		}
		assert(!tracker.has_leaks());
	};
}
fn void test_ai_acp_client_timeout_two_prompts_write_failure_safe()
{
	@pool()
	{
		FakeTransport ft;
		fake::fake_init(&ft, mem);
		defer fake::fake_free(&ft);
		TrackingAllocator tracker;
		tracker.init(mem);
		defer tracker.free();
		Allocator tracked = &tracker;
		{
			AcpClient client;
			client.init(tracked, "fake-agent", "/workspace");
			assert(client.attach(fake::fake_transport(&ft)));
			client.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}"
			);
			AiEvent event;
			assert(client.take_event(&event));
			assert(event.kind == AiEventKind.INITIALIZED);
			event.destroy(client.allocator);
			assert(client.create_session().active());
			client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-A\"}}");
			assert(client.take_event(&event));
			event.destroy(client.allocator);
			assert(client.create_session().active());
			client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"sessionId\":\"sess-B\"}}");
			assert(client.take_event(&event));
			event.destroy(client.allocator);
			AiLimits limits = ai_default_limits();
			limits.request_timeout_ms = 100;
			client.set_limits(limits);
			assert(client.pump(0) == 0);
			AiRequestRef prompt_a = client.prompt_for_session("sess-A", "a");
			AiRequestRef prompt_b = client.prompt_for_session("sess-B", "b");
			assert(prompt_a.active() && prompt_b.active());
			assert(client.pending.len() == 2);
			fake::fake_clear_written(&ft);
			ft.fail_write = true;
			(void)client.pump(150);
			assert(client.pending.len() == 0);
			assert(client.pending_permissions.len() == 0);
			assert(client.tool_cache.len() == 0);
			assert(client.status == AcpStatus.ERROR);
			bool saw_timeout_b       = false;
			bool saw_remaining_error = false;
			int errors               = 0;
			while (client.take_event(&event))
			{
				if (event.kind == AiEventKind.ERROR)
				{
					errors++;
					if (event.error.kind == AiErrorKind.TIMEOUT && event.request_id == prompt_b.id)
					{
						saw_timeout_b = true;
					}
					if (event.request_id == prompt_a.id) saw_remaining_error = true;
				}
				event.destroy(client.allocator);
			}
			assert(errors >= 2);
			assert(saw_timeout_b);
			assert(saw_remaining_error);
			client.destroy();
		}
		assert(!tracker.has_leaks());
	};
}

fn void test_ai_acp_client_timeout_multiple_prompts_expire()
{
	@pool()
	{
		FakeTransport ft;
		fake::fake_init(&ft, mem);
		defer fake::fake_free(&ft);
		AcpClient client;
		client.init(mem, "fake-agent", "/workspace");
		defer client.destroy();
		assert(client.attach(fake::fake_transport(&ft)));
		client.handle_line(
			"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}"
		);
		AiEvent event;
		assert(client.take_event(&event));
		event.destroy(client.allocator);
		assert(client.create_session().active());
		client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-A\"}}");
		assert(client.take_event(&event));
		event.destroy(client.allocator);
		assert(client.create_session().active());
		client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"sessionId\":\"sess-B\"}}");
		assert(client.take_event(&event));
		event.destroy(client.allocator);
		AiLimits limits = ai_default_limits();
		limits.request_timeout_ms = 100;
		client.set_limits(limits);
		assert(client.pump(0) == 0);
		AiRequestRef prompt_a = client.prompt_for_session("sess-A", "a");
		AiRequestRef prompt_b = client.prompt_for_session("sess-B", "b");
		assert(prompt_a.active() && prompt_b.active());
		fake::fake_clear_written(&ft);
		(void)client.pump(150);
		assert(client.pending.len() == 0);
		assert(client.status == AcpStatus.READY);
		assert(fake::fake_written_count(&ft, "\"method\":\"session/cancel\"") == 2);
		assert(fake::fake_written_count(&ft, "sess-A") == 1);
		assert(fake::fake_written_count(&ft, "sess-B") == 1);
		bool saw_a = false;
		bool saw_b = false;
		while (client.take_event(&event))
		{
			if (event.kind == AiEventKind.ERROR && event.error.kind == AiErrorKind.TIMEOUT)
			{
				if (event.request_id == prompt_a.id) saw_a = true;
				if (event.request_id == prompt_b.id) saw_b = true;
			}
			event.destroy(client.allocator);
		}
		assert(saw_a && saw_b);
	};
}
fn void test_ai_acp_config_options_commands_and_set_option()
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
	assert(event.kind == AiEventKind.INITIALIZED);
	event.destroy(client.allocator);
	fake::fake_clear_written(&ft);

	AiRequestRef session_ref = client.create_session();
	assert(session_ref.active());
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-opt\",\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"description\":\"Select model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"opencode-go/deepseek-v4.1-flash\",\"options\":[{\"value\":\"opencode-go/deepseek-v4.1-flash\",\"name\":\"DeepSeek V4.1 Flash\",\"description\":\"Fast\"},{\"value\":\"opencode-go/deepseek-v4.1-reasoner\",\"name\":\"DeepSeek V4.1 Reasoner\"}]},{\"id\":\"effort\",\"name\":\"Effort\",\"category\":\"reasoning\",\"type\":\"select\",\"currentValue\":\"high\",\"options\":[{\"value\":\"low\",\"name\":\"Low\"},{\"value\":\"high\",\"name\":\"High\"}]},{\"id\":\"mode\",\"name\":\"Mode\",\"category\":\"mode\",\"type\":\"select\",\"currentValue\":\"build\",\"options\":[{\"value\":\"build\",\"name\":\"Build\"},{\"value\":\"plan\",\"name\":\"Plan\"}]}]}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.SESSION_READY);
	assert(event.session_id.compare_to("sess-opt") == 0);
	assert(event.config_options != null);
	assert(event.config_options.options.len() == 3);
	assert(client.config_options.options.len() == 3);
	AcpConfigOption* model = acp_config_options_find_model(&client.config_options);
	assert(model != null && model.current_value.compare_to("opencode-go/deepseek-v4.1-flash") == 0);
	assert(model.values.len() == 2 && model.values.get(0).name.compare_to("DeepSeek V4.1 Flash") == 0);
	AcpConfigOption* effort = acp_config_options_find_variant(&client.config_options);
	assert(effort != null && effort.current_value.compare_to("high") == 0 && effort.values.len() == 2);
	AcpConfigOption* mode = acp_config_options_find_mode(&client.config_options);
	assert(mode != null && mode.current_value.compare_to("build") == 0);
	event.destroy(client.allocator);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-opt\",\"update\":{\"sessionUpdate\":\"config_option_update\",\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"opencode-go/deepseek-v4.1-reasoner\",\"options\":[{\"value\":\"opencode-go/deepseek-v4.1-flash\",\"name\":\"DeepSeek V4.1 Flash\"},{\"value\":\"opencode-go/deepseek-v4.1-reasoner\",\"name\":\"DeepSeek V4.1 Reasoner\"}]},{\"id\":\"effort\",\"name\":\"Effort\",\"category\":\"reasoning\",\"type\":\"select\",\"currentValue\":\"low\",\"options\":[{\"value\":\"low\",\"name\":\"Low\"},{\"value\":\"high\",\"name\":\"High\"}]}]}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.CONFIG_OPTIONS);
	assert(event.session_id.compare_to("sess-opt") == 0);
	assert(event.config_options != null);
	model = acp_config_options_find_model(event.config_options);
	assert(model != null && model.current_value.compare_to("opencode-go/deepseek-v4.1-reasoner") == 0);
	event.destroy(client.allocator);
	model = acp_config_options_find_model(&client.config_options);
	assert(model != null && model.current_value.compare_to("opencode-go/deepseek-v4.1-reasoner") == 0);
	effort = acp_config_options_find_variant(&client.config_options);
	assert(effort != null && effort.current_value.compare_to("low") == 0);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-opt\",\"update\":{\"sessionUpdate\":\"available_commands_update\",\"availableCommands\":[{\"name\":\"compact\",\"description\":\"Compact context\",\"input\":{\"hint\":\"[focus]\"}},{\"name\":\"/init\",\"description\":\"Initialize project\"}]}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.AVAILABLE_COMMANDS);
	assert(event.session_id.compare_to("sess-opt") == 0);
	assert(event.available_commands != null);
	assert(event.available_commands.commands.len() == 2);
	assert(event.available_commands.commands.get(0).name.compare_to("compact") == 0);
	assert(event.available_commands.commands.get(0).description.compare_to("Compact context") == 0);
	assert(event.available_commands.commands.get(0).input_hint.compare_to("[focus]") == 0);
	assert(event.available_commands.commands.get(1).name.compare_to("init") == 0);
	assert(client.available_commands.commands.len() == 2);
	assert(client.available_commands_session.compare_to("sess-opt") == 0);
	event.destroy(client.allocator);

	fake::fake_clear_written(&ft);
	AiRequestRef config_ref = client.set_config_option("sess-opt", "effort", "low");
	assert(config_ref.active());
	@pool()
	{
		Object*? parsed = json::parse(tmem, fake::fake_last_written(&ft), JsonFlavor.JSON);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			String method = "";
			assert(acp_obj_string(parsed, "method", &method));
			assert(method.compare_to("session/set_config_option") == 0);
			Object* params = acp_obj_map(parsed, "params");
			assert(params != null);
			String session   = "";
			String config_id = "";
			String value     = "";
			assert(acp_obj_string(params, "sessionId", &session) && session.compare_to("sess-opt") == 0);
			assert(acp_obj_string(params, "configId", &config_id) && config_id.compare_to("effort") == 0);
			assert(acp_obj_string(params, "value", &value) && value.compare_to("low") == 0);
		}
	};
	@pool()
	{
		String response = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"opencode-go/deepseek-v4.1-reasoner\",\"options\":[{\"value\":\"opencode-go/deepseek-v4.1-reasoner\",\"name\":\"DeepSeek V4.1 Reasoner\"}]},{\"id\":\"effort\",\"name\":\"Effort\",\"category\":\"reasoning\",\"type\":\"select\",\"currentValue\":\"low\",\"options\":[{\"value\":\"low\",\"name\":\"Low\"},{\"value\":\"high\",\"name\":\"High\"}]}]}}",
			config_ref.id
		);
		client.handle_line(response);
	};
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.CONFIG_OPTIONS);
	assert(event.request_id == config_ref.id);
	assert(event.config_options != null);
	effort = acp_config_options_find_variant(event.config_options);
	assert(effort != null && effort.current_value.compare_to("low") == 0);
	event.destroy(client.allocator);
	effort = acp_config_options_find_variant(&client.config_options);
	assert(effort != null && effort.current_value.compare_to("low") == 0);

	fake::fake_clear_written(&ft);
	config_ref = client.set_config_option("sess-opt", "effort", "high");
	assert(config_ref.active());
	@pool()
	{
		String response = string::format(tmem, "{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{}}", config_ref.id);
		client.handle_line(response);
	};
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.CONFIG_OPTIONS);
	assert(event.request_id == config_ref.id);
	assert(event.config_options == null);
	event.destroy(client.allocator);

	assert(!client.set_config_option("", "effort", "high").active());
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR && event.error.kind == AiErrorKind.CONFIG);
	event.destroy(client.allocator);
	assert(!client.set_config_option("sess-opt", "", "high").active());
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR && event.error.kind == AiErrorKind.CONFIG);
	event.destroy(client.allocator);
	assert(!client.set_config_option("sess-opt", "effort", "").active());
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR && event.error.kind == AiErrorKind.CONFIG);
	event.destroy(client.allocator);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
	);
	client.destroy();
	fake::fake_free(&ft);

	@pool()
	{
		Object*? parsed = json::parse(
			tmem,
			"{\"sessionId\":\"legacy\",\"models\":{\"currentModelId\":\"m2\",\"availableModels\":[{\"modelId\":\"m1\",\"name\":\"M1\"},{\"modelId\":\"m2\",\"name\":\"M2\"}]}}",
			JsonFlavor.JSON
		);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			AcpConfigOptions* options = acp_parse_result_config_options(tmem, parsed);
			assert(options != null);
			AcpConfigOption* option = acp_config_options_find_model(options);
			assert(option != null && option.current_value.compare_to("m2") == 0);
			assert(option.values.len() == 2);
			assert(option.values.get(0).value.compare_to("m1") == 0);
			assert(option.values.get(0).name.compare_to("M1") == 0);
			acp_config_options_free(options);
		}
		Object*? malformed = json::parse(
			tmem,
			"{\"sessionId\":\"s\",\"update\":{\"sessionUpdate\":\"config_option_update\"}}",
			JsonFlavor.JSON
		);
		if (catch err = malformed)
		{
			assert(false);
		}
		else
		{
			AiEvent bad = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, malformed, &bad) == AcpUpdateStatus.MALFORMED);
			bad.destroy(tmem);
		}
	};
}

fn void test_ai_acp_config_options_keep_large_model_list()
{
	@pool()
	{
		DString doc;
		doc.init(tmem, 4096);
		doc.append_string(
			"{\"sessionId\":\"large\",\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"opencode-go/deepseek-v4.1-flash\",\"options\":["
		);
		for (int i = 0; i < 96; i++)
		{
			if (i > 0) doc.append_string(",");
			String value = i == 67 ? "opencode-go/deepseek-v4.1-flash" : string::format(tmem, "model-%d", (long)i);
			(void)doc.appendf(
				"{\"value\":\"%s\",\"name\":\"Model %d\",\"description\":\"entry %d\"}",
				value,
				(long)i,
				(long)i
			);
		}
		doc.append_string("]}]}");
		Object*? parsed = json::parse(tmem, doc.str_view(), JsonFlavor.JSON);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			AcpConfigOptions* options = acp_parse_result_config_options(tmem, parsed);
			assert(options != null);
			AcpConfigOption* option = acp_config_options_find_model(options);
			assert(option != null);
			assert(option.values.len() == 96);
			assert(option.current_value.compare_to("opencode-go/deepseek-v4.1-flash") == 0);
			assert(option.values.get(67).value.compare_to("opencode-go/deepseek-v4.1-flash") == 0);
			assert(option.values.get(95).value.compare_to("model-95") == 0);
			acp_config_options_free(options);
		}
		doc.free();
	};
}
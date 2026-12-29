module yun::ai @test;

import std::collections::object;
import std::core::mem;
import std::encoding::json;
import yun::ai::fake;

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
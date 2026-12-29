module yun::ai @test;

import std::collections::object;
import std::core::mem;
import std::encoding::json;
import yun::ai::fake;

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
module yun::ai @test;

import std::collections::object;
import std::core::mem;
import std::encoding::json;
import yun::ai::fake;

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
	limits.acp_prompt_timeout_ms = 100;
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
			limits.acp_prompt_timeout_ms = 100;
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
		limits.acp_prompt_timeout_ms = 100;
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
module yun::ai @test;

import std::collections::object;
import std::core::mem;
import std::core::dstring;
import std::encoding::json;
import std::thread;
import yun::ai::fake;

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
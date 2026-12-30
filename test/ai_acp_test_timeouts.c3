module yun::ai @test;

import std::core::mem;
import yun::ai::fake;

fn void test_ai_acp_prompt_default_no_timeout()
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
		client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
		assert(client.take_event(&event));
		event.destroy(client.allocator);

		AiLimits limits = ai_default_limits();
		assert(limits.acp_prompt_timeout_ms == AI_DEFAULT_ACP_PROMPT_TIMEOUT_MS);
		client.set_limits(limits);
		assert(client.pump(0) == 0);
		AiRequestRef prompt = client.prompt_for_session("sess-1", "change some data");
		assert(prompt.active());
		assert(client.pending.len() == 1);
		assert(client.pump(AI_DEFAULT_REQUEST_TIMEOUT_MS * 10) == 0);
		assert(client.pending.len() == 1);
		assert(client.status == AcpStatus.READY);
		assert(!client.take_event(&event));
	};
}

fn void test_ai_acp_prompt_inactivity_timeout_refreshes_on_progress()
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
		client.handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
		assert(client.take_event(&event));
		event.destroy(client.allocator);

		AiLimits limits = ai_default_limits();
		limits.acp_prompt_timeout_ms = 1000;
		client.set_limits(limits);
		assert(client.pump(0) == 0);
		AiRequestRef prompt = client.prompt_for_session("sess-1", "long task");
		assert(prompt.active());
		assert(client.pump(900) == 0);
		assert(client.pending.len() == 1);
		client.handle_line(
			"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"working\"}}}}"
		);
		assert(client.take_event(&event));
		assert(event.kind == AiEventKind.TEXT_DELTA);
		event.destroy(client.allocator);
		assert(client.pump(1899) == 0);
		assert(client.pending.len() == 1);
		assert(!client.take_event(&event));
		fake::fake_clear_written(&ft);
		(void)client.pump(1900);
		assert(client.pending.len() == 0);
		assert(client.status == AcpStatus.READY);
		assert(client.take_event(&event));
		assert(event.kind == AiEventKind.ERROR);
		assert(event.error.kind == AiErrorKind.TIMEOUT);
		assert(event.request_id == prompt.id);
		assert(event.method.compare_to("session/prompt") == 0);
		assert(event.error.message.contains("session/prompt"));
		assert(event.error.message.contains("timed out"));
		event.destroy(client.allocator);
		assert(fake::fake_written_count(&ft, "\"method\":\"session/cancel\"") == 1);
	};
}
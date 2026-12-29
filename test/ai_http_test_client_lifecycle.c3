module yun::ai @test;

import std::collections::list;
import std::os::env;
import yun::ai::http_fake;
import yun::ai::http_helpers;

fn void test_ai_http_client_cancel_generation_and_timeout()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_CANCEL_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "sk-cancel-secret-566"));
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiMessage[1] messages;
		messages[0] = ai_message_make(tmem, AiRole.USER, "hello");
		defer http_helpers::destroy_messages(messages[0:1], tmem);
		AiProviderRequestInput input = http_helpers::provider_input(
			&registry,
			"anthropic",
			"claude-cancel",
			ENV,
			messages[0:1]
		);
		FakeHttpTransport fake;
		AiHttpClient client;
		http_helpers::setup_fake_client(&client, &fake, tmem);
		String body     = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"partial\"}}\n\n";
		String response = http_helpers::http_response_sse(tmem, body);
		http_fake::fake_http_push_chunk(&fake, response);
		http_fake::fake_http_set_stall(&fake, true);
		AiRequestRef ref = client.start_provider_request(&registry, &input, 1000);
		assert(ref.active());
		assert(client.pump(1000) > 0);
		List{AiEvent} events;
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.TEXT_DELTA);
		assert(events.get(0).text.compare_to("partial") == 0);
		http_helpers::destroy_events(&events, tmem);
		assert(client.status == AiHttpStatus.ACTIVE);
		client.cancel();
		assert(client.status == AiHttpStatus.CANCELLED);
		assert(fake.cancel_count == 1);
		assert(fake.close_count == 1);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.ERROR);
		assert(events.get(0).error.kind == AiErrorKind.CANCELLED);
		assert(!events.get(0).error.retryable);
		assert(events.get(0).request_id == ref.id);
		assert(events.get(0).generation == client.cancellation.generation);
		assert(events.get(0).generation != ref.generation);
		http_helpers::destroy_events(&events, tmem);
		http_fake::fake_http_push_chunk(
			&fake,
			"data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"late\"}}\n\n"
		);
		http_fake::fake_http_set_stall(&fake, false);
		assert(client.pump(1010) == 0);
		assert(client.events.len() == 0);
		http_helpers::teardown_fake_client(&client, &fake);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		String partial_response = http_helpers::http_response_sse(
			tmem,
			"data: {\"type\":\"message_start\",\"message\":{}}\n\n"
		);
		http_fake::fake_http_push_chunk(&fake, partial_response);
		http_fake::fake_http_set_stall(&fake, true);
		AiRequestRef stale_ref = client.start_provider_request(&registry, &input, 2000);
		assert(stale_ref.active());
		(void)client.cancellation.cancel();
		assert(client.pump(2000) == 0);
		assert(client.status == AiHttpStatus.CANCELLED);
		assert(fake.cancel_count == 1);
		assert(fake.close_count == 1);
		assert(client.events.len() == 0);
		http_helpers::teardown_fake_client(&client, &fake);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		AiLimits limits = ai_default_limits();
		limits.request_timeout_ms = 50;
		client.set_limits(limits);
		http_fake::fake_http_push_chunk(&fake, http_helpers::http_response_sse(tmem, ""));
		http_fake::fake_http_set_stall(&fake, true);
		AiRequestRef timeout_ref = client.start_provider_request(&registry, &input, 3000);
		assert(timeout_ref.active());
		assert(client.pump(3000) > 0);
		assert(client.status == AiHttpStatus.ACTIVE);
		assert(client.pump(3100) == 0);
		assert(client.status == AiHttpStatus.ERROR);
		assert(fake.cancel_count == 1);
		assert(fake.close_count == 1);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.ERROR);
		assert(events.get(0).error.kind == AiErrorKind.TIMEOUT);
		assert(events.get(0).error.retryable);
		assert(client.last_error.contains("timed out"));
		assert(!client.last_error.contains("sk-cancel-secret-566"));
		assert(client.retry_state.failed_attempts == 1);
		assert(client.retry_allowed());
		assert(client.retry_state.next_retry_at_ms == 3100 + AI_HTTP_DEFAULT_RETRY_BASE_MS);
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		http_helpers::push_chunked(
			&fake,
			http_helpers::http_response_sse(
				tmem,
				"data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"x\"}}\n\n"
			),
			8
		);
		http_fake::fake_http_set_stall(&fake, true);
		assert(client.start_provider_request(&registry, &input, 4000).active());
		assert(client.pump(4000) > 0);
		http_fake::fake_http_set_alive(&fake, false);
		assert(client.pump(4010) == 0);
		assert(client.status == AiHttpStatus.ERROR);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) >= 1);
		bool saw_transport_loss = false;
		for (sz i = 0; i < events.len(); i++)
		{
			if (events.get(
				i
			).kind == AiEventKind.ERROR && events.get(
				i
			).error.kind == AiErrorKind.TRANSPORT && events.get(i).error.retryable)
			{
				saw_transport_loss = true;
			}
		}
		assert(saw_transport_loss);
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);
	};
}

fn void test_ai_http_client_deadline_buffered_and_pump_budget()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_DEADLINE_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "deadline-secret-566"));
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiMessage[1] messages;
		messages[0] = ai_message_make(tmem, AiRole.USER, "hi");
		defer http_helpers::destroy_messages(messages[0:1], tmem);
		AiProviderRequestInput input = http_helpers::provider_input(&registry, "anthropic", "m", ENV, messages[0:1]);
		FakeHttpTransport fake;
		AiHttpClient client;
		http_helpers::setup_fake_client(&client, &fake, tmem);
		AiLimits limits = ai_default_limits();
		limits.request_timeout_ms = 50;
		client.set_limits(limits);
		String body = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"late\"}}\n\n"
			"data: {\"type\":\"message_stop\"}\n\n";
		http_helpers::push_chunked(&fake, http_helpers::http_response_sse(tmem, body), 9);
		assert(client.start_provider_request(&registry, &input, 1000).active());
		assert(client.pump(2000) == 0);
		assert(client.status == AiHttpStatus.ERROR);
		assert(fake.cancel_count == 1);
		assert(fake.close_count == 1);
		List{AiEvent} events;
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.ERROR);
		assert(events.get(0).error.kind == AiErrorKind.TIMEOUT);
		assert(events.get(0).error.retryable);
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		client.set_limits(limits);
		String partial_body = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"early\"}}\n\n";
		http_helpers::push_chunked(&fake, http_helpers::http_response_sse(tmem, partial_body), 11);
		http_fake::fake_http_set_stall(&fake, true);
		assert(client.start_provider_request(&registry, &input, 1000).active());
		assert(client.pump(1000) > 0);
		assert(client.status == AiHttpStatus.ACTIVE);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.TEXT_DELTA);
		assert(events.get(0).text.compare_to("early") == 0);
		http_helpers::destroy_events(&events, tmem);
		String late_body = "data: {\"type\":\"message_stop\"}\n\n";
		http_fake::fake_http_push_chunk(&fake, http_helpers::http_response_sse(tmem, late_body));
		http_fake::fake_http_set_stall(&fake, false);
		assert(client.pump(1200) == 0);
		assert(client.status == AiHttpStatus.ERROR);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.ERROR);
		assert(events.get(0).error.kind == AiErrorKind.TIMEOUT);
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		String header = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n";
		http_fake::fake_http_push_chunk(&fake, header);
		for (int i = 0; i < 600; i++) http_fake::fake_http_push_chunk(&fake, "abc");
		assert(client.start_provider_request(&registry, &input, 1000).active());
		sz first = client.pump(1000);
		assert(first == AI_HTTP_PUMP_MAX_CHUNKS);
		assert(first < 600);
		assert(client.status == AiHttpStatus.ACTIVE);
		sz second = client.pump(1000);
		assert(second == AI_HTTP_PUMP_MAX_CHUNKS);
		assert(client.status == AiHttpStatus.ACTIVE);
		http_helpers::teardown_fake_client(&client, &fake);
	};
}

fn void test_ai_http_client_set_transport_while_active()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_SWAP_TRANSPORT_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "swap-secret-566"));
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiMessage[1] messages;
		messages[0] = ai_message_make(tmem, AiRole.USER, "hi");
		defer http_helpers::destroy_messages(messages[0:1], tmem);
		AiProviderRequestInput input = http_helpers::provider_input(&registry, "anthropic", "m", ENV, messages[0:1]);
		FakeHttpTransport fake_a;
		FakeHttpTransport fake_b;
		http_fake::fake_http_init(&fake_a, tmem);
		http_fake::fake_http_init(&fake_b, tmem);
		defer http_fake::fake_http_free(&fake_a);
		defer http_fake::fake_http_free(&fake_b);
		AiHttpClient client;
		client.init(tmem);
		defer client.destroy();
		client.set_transport(http_fake::fake_http_transport(&fake_a));
		String partial_body = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"partial\"}}\n\n";
		http_helpers::push_chunked(&fake_a, http_helpers::http_response_sse(tmem, partial_body), 11);
		http_fake::fake_http_set_stall(&fake_a, true);
		assert(client.start_provider_request(&registry, &input, 1000).active());
		assert(client.pump(1000) > 0);
		assert(client.status == AiHttpStatus.ACTIVE);
		client.set_transport(http_fake::fake_http_transport(&fake_b));
		assert(fake_a.close_count == 1);
		assert(fake_a.closed);
		assert(client.status == AiHttpStatus.IDLE);
		assert(!client.active_request.active());
		assert(!client.stream_initialized);
		assert(!client.sse_initialized);
		assert(client.active_secret.len == 0);
		assert(!client.transport_engaged);
		assert(client.pump(1010) == 0);
		List{AiEvent} events;
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.TEXT_DELTA);
		http_helpers::destroy_events(&events, tmem);

		String new_body = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"new\"}}\n\n"
			"data: {\"type\":\"message_stop\"}\n\n";
		http_helpers::push_chunked(&fake_b, http_helpers::http_response_sse(tmem, new_body), 13);
		assert(client.start_provider_request(&registry, &input, 1020).active());
		assert(fake_b.start_count == 1);
		assert(client.pump(1020) > 0);
		assert(client.status == AiHttpStatus.DONE);
		assert(fake_b.close_count == 1);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 2);
		assert(events.get(0).text.compare_to("new") == 0);
		assert(events.get(1).kind == AiEventKind.PROMPT_DONE);
		http_helpers::destroy_events(&events, tmem);
	};
}

fn void test_ai_http_client_full_terminal_queue_preserves_limit_failure()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_QUEUE_TERMINAL_547";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "queue-terminal-secret"));
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiMessage[1] messages;
		messages[0] = ai_message_make(tmem, AiRole.USER, "hello");
		defer http_helpers::destroy_messages(messages[0:1], tmem);
		AiProviderRequestInput input = http_helpers::provider_input(
			&registry,
			"anthropic",
			"claude-queue",
			ENV,
			messages[0:1]
		);
		FakeHttpTransport fake;
		AiHttpClient client;
		http_helpers::setup_fake_client(&client, &fake, tmem);
		AiLimits limits = ai_default_limits();
		limits.event_capacity = 2;
		client.set_limits(limits);
		AiEvent old_one = ai_event_make(AiEventKind.ERROR);
		old_one.request_id = 1;
		old_one.error.set(tmem, AiErrorKind.RPC, 0, false, "old terminal one");
		assert(client.events.push(old_one));
		AiEvent old_two = ai_event_make(AiEventKind.ERROR);
		old_two.request_id = 2;
		old_two.error.set(tmem, AiErrorKind.RPC, 0, false, "old terminal two");
		assert(client.events.push(old_two));
		assert(client.events.len() == 2);
		http_helpers::push_chunked(
			&fake,
			http_helpers::http_response_sse(tmem, "data: {\"type\":\"message_stop\"}\n\n"),
			17
		);
		AiRequestRef ref = client.start_provider_request(&registry, &input, 1000);
		assert(ref.active());
		assert(client.pump(1000) > 0);
		assert(client.status == AiHttpStatus.ERROR);
		assert(client.events.len() == 2);
		assert(client.dropped_events() == 1);
		List{AiEvent} events;
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 2);
		assert(client.events.len() == 0);
		assert(events.get(0).kind == AiEventKind.ERROR);
		assert(events.get(0).request_id == 2);
		assert(events.get(0).error.message.compare_to("old terminal two") == 0);
		assert(events.get(1).kind == AiEventKind.ERROR);
		assert(events.get(1).request_id == ref.id);
		assert(events.get(1).generation == ref.generation);
		assert(events.get(1).error.kind == AiErrorKind.LIMIT);
		assert(events.get(1).error.message.contains("queue"));
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);
	};
}

fn void test_ai_http_heap_allocator_ownership_cleanup()
{
	const String ENV = "YUN_AI_TEST_HEAP_566";
	(void)env::clear_var(ENV);
	defer (void)env::clear_var(ENV);
	assert(env::set_var(ENV, "heap-secret-566"));
	AiRegistry registry;
	registry.init(mem);
	defer registry.destroy();
	registry.register_defaults();
	AiMessage[1] messages;
	messages[0] = ai_message_make(mem, AiRole.USER, "heap");
	defer http_helpers::destroy_messages(messages[0:1], mem);
	FakeHttpTransport fake;
	AiHttpClient client;
	http_helpers::setup_fake_client(&client, &fake, mem);
	defer http_helpers::teardown_fake_client(&client, &fake);
	String body = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"heap ok\"}}\n\n"
		"data: {\"type\":\"message_stop\"}\n\n";
	String response = http_helpers::http_response_sse(mem, body);
	http_helpers::push_chunked(&fake, response, 6);
	response.free(mem);
	AiProviderRequestInput input = http_helpers::provider_input(
		&registry,
		"anthropic",
		"heap-model",
		ENV,
		messages[0:1]
	);
	AiRequestRef ref = client.start_provider_request(&registry, &input, 1000);
	assert(ref.active());
	assert(client.pump(1000) > 0);
	assert(client.status == AiHttpStatus.DONE);
	List{AiEvent} events;
	events.init(mem);
	assert(http_helpers::drain_events(&client, &events) == 2);
	assert(events.get(0).text.compare_to("heap ok") == 0);
	assert(events.get(1).kind == AiEventKind.PROMPT_DONE);
	http_helpers::destroy_events(&events, mem);

	AiHttpRequest missing_request;
	AiError error;
	error.init();
	String secret       = "";
	AiProviderKind kind = AiProviderKind.OPENAI;
	input.provider_id = "missing";
	assert(!ai_provider_build_request(mem, &registry, &input, &missing_request, &secret, &kind, &error));
	assert(error.kind == AiErrorKind.CONFIG);
	http_helpers::cleanup_request_result(&missing_request, &secret, &error, mem);

	input.provider_id = "anthropic";
	input.model_id = "heap-model-2";
	AiHttpRequest other_request;
	error.init();
	assert(ai_provider_build_request(mem, &registry, &input, &other_request, &secret, &kind, &error));
	assert(secret.compare_to("heap-secret-566") == 0);
	http_helpers::cleanup_request_result(&other_request, &secret, &error, mem);
}
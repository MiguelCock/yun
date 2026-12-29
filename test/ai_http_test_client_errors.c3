module yun::ai @test;

import std::collections::list;
import std::core::dstring;
import std::os::env;
import yun::ai::http_fake;
import yun::ai::http_helpers;

fn void test_ai_http_client_transport_errors_and_start_failure()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_TRANSPORT_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "plainsecretvalue566"));
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiMessage[1] messages;
		messages[0] = ai_message_make(tmem, AiRole.USER, "hello");
		defer http_helpers::destroy_messages(messages[0:1], tmem);
		AiProviderRequestInput input = http_helpers::provider_input(
			&registry,
			"openai",
			"gpt-transport",
			ENV,
			messages[0:1]
		);
		FakeHttpTransport fake;
		AiHttpClient client;
		http_helpers::setup_fake_client(&client, &fake, tmem);
		http_fake::fake_http_set_terminal(
			&fake,
			AiHttpIoStatus.ERROR,
			"tls failed plainsecretvalue566 sk-abc123",
			AiErrorKind.TRANSPORT
		);
		AiRequestRef ref = client.start_provider_request(&registry, &input, 1000);
		assert(ref.active());
		assert(client.pump(1000) > 0);
		assert(client.status == AiHttpStatus.ERROR);
		assert(fake.close_count == 1);
		assert(fake.cancel_count == 0);
		List{AiEvent} events;
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		AiEvent error = events.get(0);
		assert(error.kind == AiEventKind.ERROR);
		assert(error.error.kind == AiErrorKind.TRANSPORT);
		assert(error.error.retryable);
		assert(!error.error.message.contains("plainsecretvalue566"));
		assert(!error.error.message.contains("sk-abc123"));
		assert(error.error.message.contains("[REDACTED]"));
		assert(client.last_error.compare_to(error.error.message) == 0);
		assert(client.retry_state.failed_attempts == 1);
		assert(client.retry_allowed());
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		http_fake::fake_http_fail_start(&fake, "failed to start plainsecretvalue566", AiErrorKind.CONFIG);
		AiRequestRef failed = client.start_provider_request(&registry, &input, 2000);
		assert(!failed.active());
		assert(fake.start_count == 1);
		assert(client.status == AiHttpStatus.ERROR);
		assert(fake.close_count == 0);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		AiEvent start_error = events.get(0);
		assert(start_error.kind == AiEventKind.ERROR);
		assert(start_error.error.kind == AiErrorKind.CONFIG);
		assert(!start_error.error.retryable);
		assert(!start_error.error.message.contains("plainsecretvalue566"));
		assert(start_error.error.message.contains("[REDACTED]"));
		assert(!client.retry_allowed());
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);
	};
}

fn void test_ai_http_client_http_status_errors()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_HTTP_ERR_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "http-error-secret-566"));
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiMessage[1] messages;
		messages[0] = ai_message_make(tmem, AiRole.USER, "hello");
		defer http_helpers::destroy_messages(messages[0:1], tmem);
		AiProviderRequestInput input = http_helpers::provider_input(
			&registry,
			"openai",
			"gpt-errors",
			ENV,
			messages[0:1]
		);
		int[4] statuses = { 401, 403, 429, 500 };
		AiErrorKind[4] kinds = {
			AiErrorKind.AUTH,
			AiErrorKind.AUTH,
			AiErrorKind.LIMIT,
			AiErrorKind.RPC,
		};
		bool[4] retryable = { false, false, true, true };
		String[4] bodies = {
			"{\"error\":{\"type\":\"authentication_error\",\"message\":\"bad http-error-secret-566\"}}",
			"{\"error\":{\"type\":\"permission_error\",\"message\":\"denied\"}}",
			"{\"error\":{\"type\":\"rate_limit_error\",\"message\":\"slow down\"}}",
			"<html>bad gateway http-error-secret-566</html>",
		};
		for (int i = 0; i < 4; i++)
		{
			FakeHttpTransport fake;
			AiHttpClient client;
			http_helpers::setup_fake_client(&client, &fake, tmem);
			String response = http_helpers::http_response_error(tmem, statuses[i], bodies[i]);
			http_helpers::push_chunked(&fake, response, 6);
			AiRequestRef ref = client.start_provider_request(&registry, &input, 1000 + (long)i);
			assert(ref.active());
			assert(client.pump(1000 + (long)i) > 0);
			assert(client.status == AiHttpStatus.ERROR);
			assert(fake.close_count == 1);
			assert(client.retry_state.failed_attempts == 1);
			assert(client.retry_allowed() == retryable[i]);
			if (retryable[i])
			{
				assert(client.retry_state.delay_ms == AI_HTTP_DEFAULT_RETRY_BASE_MS);
			}
			List{AiEvent} events;
			events.init(tmem);
			assert(http_helpers::drain_events(&client, &events) == 1);
			AiEvent event = events.get(0);
			assert(event.kind == AiEventKind.ERROR);
			assert(event.error.kind == kinds[i]);
			assert(event.error.retryable == retryable[i]);
			assert(event.error.rpc_code == statuses[i]);
			assert(!event.error.message.contains("http-error-secret-566"));
			if (statuses[i] == 500)
			{
				assert(event.error.message.contains("malformed error response"));
			}
			assert(client.last_error.compare_to(event.error.message) == 0);
			http_helpers::destroy_events(&events, tmem);
			http_helpers::teardown_fake_client(&client, &fake);
		}
	};
}

fn void test_ai_http_client_malformed_oversized_and_limits()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_MALFORMED_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "malformed-secret-566"));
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
			"claude-malformed",
			ENV,
			messages[0:1]
		);
		FakeHttpTransport fake;
		AiHttpClient client;
		List{AiEvent} events;
		events.init(tmem);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		http_helpers::push_chunked(&fake, http_helpers::http_response_sse(tmem, ""), 4);
		assert(client.start_provider_request(&registry, &input, 1000).active());
		assert(client.pump(1000) > 0);
		assert(client.status == AiHttpStatus.ERROR);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).error.kind == AiErrorKind.PROTOCOL);
		assert(!events.get(0).error.retryable);
		assert(events.get(0).error.message.contains("empty model response stream"));
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		events.init(tmem);
		http_helpers::setup_fake_client(&client, &fake, tmem);
		http_helpers::push_chunked(&fake, "NOT HTTP\r\n\r\n", 3);
		assert(client.start_provider_request(&registry, &input, 2000).active());
		assert(client.pump(2000) > 0);
		assert(client.status == AiHttpStatus.ERROR);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).error.kind == AiErrorKind.PROTOCOL);
		assert(events.get(0).error.message.contains("malformed HTTP response headers"));
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		events.init(tmem);
		http_helpers::setup_fake_client(&client, &fake, tmem);
		char[] bad_line     = { 'd', 'a', 't', 'a', ':', ' ', (char)0xC3, '\n', '\n' };
		String bad_response = http_helpers::http_response_sse(tmem, "");
		http_fake::fake_http_push_chunk(&fake, bad_response);
		http_fake::fake_http_push_chunk(&fake, (String)bad_line);
		assert(client.start_provider_request(&registry, &input, 3000).active());
		assert(client.pump(3000) > 0);
		assert(client.status == AiHttpStatus.ERROR);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).error.kind == AiErrorKind.PROTOCOL);
		assert(events.get(0).error.message.contains("malformed model stream line"));
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		events.init(tmem);
		http_helpers::setup_fake_client(&client, &fake, tmem);
		http_helpers::push_chunked(&fake, http_helpers::http_response_sse(tmem, "data: {\"type\":\n\n"), 4);
		assert(client.start_provider_request(&registry, &input, 4000).active());
		assert(client.pump(4000) > 0);
		assert(client.status == AiHttpStatus.ERROR);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).error.kind == AiErrorKind.PROTOCOL);
		assert(events.get(0).error.message.contains("malformed model stream JSON"));
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		events.init(tmem);
		http_helpers::setup_fake_client(&client, &fake, tmem);
		AiLimits limits = ai_default_limits();
		limits.max_message_bytes = 256;
		client.set_limits(limits);
		DString long_payload;
		long_payload.init(tmem);
		long_payload.append_string("data: ");
		for (int x = 0; x < 300; x++)
		{
			long_payload.append_char('x');
		}
		long_payload.append_string("\n\n");
		String big_response = http_helpers::http_response_sse(tmem, long_payload.str_view());
		http_helpers::push_chunked(&fake, big_response, 17);
		assert(client.start_provider_request(&registry, &input, 5000).active());
		assert(client.pump(5000) > 0);
		assert(client.status == AiHttpStatus.ERROR);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).error.kind == AiErrorKind.LIMIT);
		assert(!events.get(0).error.retryable);
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		events.init(tmem);
		http_helpers::setup_fake_client(&client, &fake, tmem);
		limits.max_message_bytes = 8;
		client.set_limits(limits);
		AiRequestRef rejected = client.start_provider_request(&registry, &input, 6000);
		assert(!rejected.active());
		assert(client.status == AiHttpStatus.ERROR);
		assert(fake.start_count == 0);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).error.kind == AiErrorKind.LIMIT);
		assert(events.get(0).error.message.contains("body exceeds size limit"));
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		events.init(tmem);
		http_helpers::setup_fake_client(&client, &fake, tmem);
		limits = ai_default_limits();
		limits.max_message_bytes = 512;
		limits.event_capacity = 2;
		client.set_limits(limits);
		String many = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"a\"}}\n\n"
			"data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"b\"}}\n\n"
			"data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"c\"}}\n\n"
			"data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"d\"}}\n\n"
			"data: {\"type\":\"message_stop\"}\n\n";
		http_helpers::push_chunked(&fake, http_helpers::http_response_sse(tmem, many), 11);
		assert(client.start_provider_request(&registry, &input, 7000).active());
		assert(client.pump(7000) > 0);
		assert(client.status == AiHttpStatus.ERROR);
		assert(client.events.len() == 2);
		assert(client.dropped_events() == 2);
		assert(http_helpers::drain_events(&client, &events) == 2);
		assert(events.get(0).kind == AiEventKind.TEXT_DELTA);
		assert(events.get(0).text.compare_to("b") == 0);
		assert(events.get(1).kind == AiEventKind.ERROR);
		assert(events.get(1).error.kind == AiErrorKind.LIMIT);
		assert(events.get(1).error.message.contains("queue"));
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);
	};
}

fn void test_ai_http_client_interim_and_oversized_headers()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_HEADERS_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "headers-secret-566"));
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
		String body = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"after100\"}}\n\n"
			"data: {\"type\":\"message_stop\"}\n\n";
		String interim = string::format(
			tmem,
			"HTTP/1.1 100 Continue\r\nX-Interim: 1\r\n\r\nHTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n%s",
			body
		);
		http_helpers::push_chunked(&fake, interim, 13);
		assert(client.start_provider_request(&registry, &input, 1000).active());
		assert(client.pump(1000) > 0);
		assert(client.status == AiHttpStatus.DONE);
		List{AiEvent} events;
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 2);
		assert(events.get(0).kind == AiEventKind.TEXT_DELTA);
		assert(events.get(0).text.compare_to("after100") == 0);
		assert(events.get(1).kind == AiEventKind.PROMPT_DONE);
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		DString big_header;
		big_header.init(tmem);
		big_header.append_string("HTTP/1.1 200 OK\r\nX-Big: ");
		for (usz i = 0; i < AI_HTTP_DEFAULT_MAX_HEADER_BYTES + 64; i++) big_header.append_char('x');
		big_header.append_string("\r\n\r\n");
		String big_response = big_header.str_view().copy(tmem);
		big_header.free();
		http_helpers::push_chunked(&fake, big_response, 4096);
		assert(client.start_provider_request(&registry, &input, 2000).active());
		assert(client.pump(2000) > 0);
		assert(client.status == AiHttpStatus.ERROR);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.ERROR);
		assert(events.get(0).error.kind == AiErrorKind.LIMIT);
		assert(events.get(0).error.message.contains("HTTP response headers exceed size limit"));
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		DString many_headers;
		many_headers.init(tmem);
		many_headers.append_string("HTTP/1.1 200 OK\r\n");
		for (int i = 0; i < (int)AI_HTTP_MAX_HEADER_COUNT + 4; i++)
		{
			String line = string::format(tmem, "X-H%d: v\r\n", i);
			many_headers.append_string(line);
		}
		many_headers.append_string("\r\n");
		String many_response = many_headers.str_view().copy(tmem);
		many_headers.free();
		http_helpers::push_chunked(&fake, many_response, 256);
		assert(client.start_provider_request(&registry, &input, 3000).active());
		assert(client.pump(3000) > 0);
		assert(client.status == AiHttpStatus.ERROR);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.ERROR);
		assert(events.get(0).error.kind == AiErrorKind.PROTOCOL);
		assert(events.get(0).error.message.contains("malformed HTTP response headers"));
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);
	};
}
module yun::ai @test;

import std::collections::list;
import std::core::dstring;
import std::os::env;
import yun::ai::http_fake;
import yun::ai::http_helpers;

fn void test_ai_http_validation_headers_retry_status()
{
	@pool()
	{
		assert(ai_http_valid_url("https://example.test/v1/messages"));
		assert(ai_http_valid_url("http://127.0.0.1:11434/v1"));
		assert(!ai_http_valid_url(""));
		assert(!ai_http_valid_url("file:///etc/passwd"));
		assert(!ai_http_valid_url("ftp://example.test"));
		assert(!ai_http_valid_url("https://"));
		assert(!ai_http_valid_url("https://example.test/\r\nX: y"));
		assert(!ai_http_valid_url("https://example.test/a b"));
		assert(!ai_http_valid_url("https://example.test/\"quote"));

		assert(ai_http_valid_method("POST"));
		assert(ai_http_valid_method("GET"));
		assert(!ai_http_valid_method(""));
		assert(!ai_http_valid_method("POST\r\n"));
		assert(ai_http_valid_header_name("x-api-key"));
		assert(!ai_http_valid_header_name("bad name"));
		assert(!ai_http_valid_header_name("x:y"));
		assert(ai_http_valid_header_value("Bearer secret"));
		assert(!ai_http_valid_header_value("with\ttab"));
		assert(!ai_http_valid_header_value("bad\r\nvalue"));
		assert(!ai_http_valid_header_value("bad\0value"));

		AiHttpRequest request;
		request.init(tmem);
		request.set_method(tmem, "POST");
		request.set_url(tmem, "https://example.test/v1/messages");
		request.add_header(tmem, "Content-Type", "application/json");
		request.add_header(tmem, "Authorization", "Bearer token");
		request.set_body(tmem, "{\"ok\":true}");
		request.timeout_ms = 5000;
		assert(ai_http_validate_request(&request));
		assert(http_fake::request_header(&request, "content-type").compare_to("application/json") == 0);
		assert(http_fake::request_header(&request, "MISSING").len == 0);
		request.set_method(tmem, "BAD METHOD");
		assert(!ai_http_validate_request(&request));
		request.set_method(tmem, "POST");
		request.set_url(tmem, "https://example.test/\r\n");
		assert(!ai_http_validate_request(&request));
		request.set_url(tmem, "https://example.test/");
		request.add_header(tmem, "X-Bad", "line1\nline2");
		assert(!ai_http_validate_request(&request));
		request.destroy(tmem);

		AiHttpRequest body_request;
		body_request.init(tmem);
		body_request.set_method(tmem, "POST");
		body_request.set_url(tmem, "https://example.test/");
		body_request.set_body(tmem, "line1\nline2\ttab");
		assert(ai_http_validate_request(&body_request));
		body_request.set_body(tmem, "bad\0body");
		assert(!ai_http_validate_request(&body_request));
		body_request.destroy(tmem);

		AiHttpResponseHead head;
		assert(ai_http_parse_head(
			tmem,
			"HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nX-Test: value\r\n",
			&head
		));
		assert(head.status == 200);
		assert(ai_http_response_header(&head, "content-type").compare_to("text/event-stream") == 0);
		assert(ai_http_response_header(&head, "x-test").compare_to("value") == 0);
		head.destroy(tmem);

		assert(ai_http_parse_head(tmem, "HTTP/2 204\r\n\r\n", &head));
		assert(head.status == 204);
		assert(head.headers.len() == 0);
		head.destroy(tmem);

		assert(!ai_http_parse_head(tmem, "NOT HTTP 200\r\n\r\n", &head));
		assert(head.status == 0);
		head.destroy(tmem);
		assert(!ai_http_parse_head(tmem, "HTTP/1.1 200 OK\r\nBadHeader\r\n\r\n", &head));
		head.destroy(tmem);
		assert(!ai_http_parse_head(tmem, "HTTP/1.1 200 OK\r\nBad Name: x\r\n\r\n", &head));
		head.destroy(tmem);
		assert(!ai_http_parse_head(tmem, "HTTP/1.1 999999\r\n\r\n", &head));
		head.destroy(tmem);

		usz end    = 0;
		String raw = "HTTP/1.1 200 OK\r\nA: b\r\n\r\nbody";
		assert(ai_http_find_head_end(raw, &end));
		assert(end == 25);
		String lf = "HTTP/1.1 200 OK\nA: b\n\nbody";
		assert(ai_http_find_head_end(lf, &end));
		assert(lf[end - 2:2].compare_to("\n\n") == 0);
		assert(!ai_http_find_head_end("HTTP/1.1 200 OK\r\nA: b\r\n", &end));

		AiHttpRetryPolicy policy = ai_http_default_retry_policy();
		policy.max_attempts = 3;
		policy.base_delay_ms = 100;
		policy.max_delay_ms = 250;
		AiHttpRetryState state;
		state.init();
		assert(state.record_failure(1000, true, policy));
		assert(state.failed_attempts == 1);
		assert(state.delay_ms == 100);
		assert(state.next_retry_at_ms == 1100);
		assert(!state.retry_ready(1099));
		assert(state.retry_ready(1100));
		assert(state.record_failure(1200, true, policy));
		assert(state.failed_attempts == 2);
		assert(state.delay_ms == 200);
		assert(state.next_retry_at_ms == 1400);
		assert(!state.record_failure(1500, true, policy));
		assert(state.exhausted);
		assert(!state.retry_scheduled);
		assert(!state.retry_ready(99999));
		state.reset();
		assert(!state.exhausted);
		assert(!state.record_failure(0, false, policy));
		assert(state.exhausted);
		state.reset();
		assert(state.record_failure(0, true, policy));
		state.record_success();
		assert(state.failed_attempts == 0);
		assert(!state.exhausted);
		assert(!state.retry_scheduled);

		assert(ai_http_status_retryable(408));
		assert(ai_http_status_retryable(429));
		assert(ai_http_status_retryable(500));
		assert(ai_http_status_retryable(503));
		assert(ai_http_status_retryable(529));
		assert(!ai_http_status_retryable(400));
		assert(!ai_http_status_retryable(401));
		assert(!ai_http_status_retryable(403));
		assert(ai_http_status_error_kind(401) == AiErrorKind.AUTH);
		assert(ai_http_status_error_kind(403) == AiErrorKind.AUTH);
		assert(ai_http_status_error_kind(429) == AiErrorKind.LIMIT);
		assert(ai_http_status_error_kind(408) == AiErrorKind.TIMEOUT);
		assert(ai_http_status_error_kind(400) == AiErrorKind.PROTOCOL);
		assert(ai_http_status_error_kind(404) == AiErrorKind.UNSUPPORTED);
		assert(ai_http_status_error_kind(500) == AiErrorKind.RPC);

		String redacted = ai_http_redact_with_secret(tmem, "secret value sk-abc123", "secret value");
		assert(!redacted.contains("secret value"));
		assert(!redacted.contains("sk-abc123"));
		assert(redacted.contains("[REDACTED]"));
	};
}

fn void test_ai_sse_parser_chunking_and_bounds()
{
	@pool()
	{
		AiSseParser parser;
		parser.init(tmem, 128);
		List{AiSseEvent} events;
		events.init(tmem);
		String stream = "event: first\ndata: line1\ndata: line2\n\n: comment\nid: 7\nevent: second\ndata: [DONE]\n\n";
		for (usz i = 0; i < stream.len; i++)
		{
			parser.feed(tmem, stream[i:1], &events);
		}
		assert(events.len() == 2);
		AiSseEvent first = events.get(0);
		assert(first.event.compare_to("first") == 0);
		assert(first.data.compare_to("line1\nline2") == 0);
		AiSseEvent second = events.get(1);
		assert(second.event.compare_to("second") == 0);
		assert(second.data.compare_to("[DONE]") == 0);
		assert(second.id.compare_to("7") == 0);
		events.get(0).destroy(tmem);
		events.get(1).destroy(tmem);
		events.clear();

		String utf8 = "data: héllo 😀\n\n";
		for (usz i = 0; i < utf8.len; i++)
		{
			parser.feed(tmem, utf8[i:1], &events);
		}
		assert(events.len() == 1);
		assert(events.get(0).data.compare_to("héllo 😀") == 0);
		events.get(0).destroy(tmem);
		events.clear();
		parser.finish(tmem, &events);
		assert(events.len() == 0);
		assert(parser.malformed_lines == 0);
		assert(parser.oversized_lines == 0);
		assert(parser.oversized_events == 0);
		parser.destroy();

		AiSseParser malformed;
		malformed.init(tmem, 64);
		List{AiSseEvent} bad_events;
		bad_events.init(tmem);
		char[] bad_line = { 'd', 'a', 't', 'a', ':', ' ', (char)0xC3, '\n', '\n' };
		malformed.feed(tmem, bad_line, &bad_events);
		assert(malformed.malformed_lines == 1);
		assert(bad_events.len() == 0);
		char[] nul_line = { 'd', 'a', 't', 'a', ':', ' ', 'a', '\0', 'b', '\n', '\n' };
		malformed.feed(tmem, nul_line, &bad_events);
		assert(malformed.malformed_lines == 2);
		assert(bad_events.len() == 0);
		malformed.destroy();

		AiSseParser limited;
		limited.init(tmem, 8);
		List{AiSseEvent} limited_events;
		limited_events.init(tmem);
		String too_long = "data: 123456789\n\ndata: ok\n\n";
		for (usz i = 0; i < too_long.len; i++)
		{
			limited.feed(tmem, too_long[i:1], &limited_events);
		}
		assert(limited.oversized_lines == 1);
		assert(limited_events.len() == 1);
		assert(limited_events.get(0).data.compare_to("ok") == 0);
		limited_events.get(0).destroy(tmem);
		limited_events.clear();
		limited.finish(tmem, &limited_events);
		assert(limited_events.len() == 0);
		limited.destroy();

		AiSseParser event_limited;
		event_limited.init(tmem, 16);
		List{AiSseEvent} event_limited_events;
		event_limited_events.init(tmem);
		String big_event = "data: 1234567890\ndata: 1234567890\n\n";
		event_limited.feed(tmem, big_event.ptr[0:big_event.len], &event_limited_events);
		assert(event_limited.oversized_lines == 0);
		assert(event_limited.oversized_events == 1);
		assert(event_limited_events.len() == 0);
		event_limited.finish(tmem, &event_limited_events);
		assert(event_limited_events.len() == 0);
		event_limited.destroy();
		event_limited_events.free();

		AiSseParser last;
		last.init(tmem, 64);
		List{AiSseEvent} last_events;
		last_events.init(tmem);
		String final_data = "data: tail";
		last.feed(tmem, final_data.ptr[0:final_data.len], &last_events);
		last.finish(tmem, &last_events);
		assert(last_events.len() == 1);
		assert(last_events.get(0).data.compare_to("tail") == 0);
		last_events.get(0).destroy(tmem);
		last_events.clear();
		last.destroy();
		events.free();
		bad_events.free();
		limited_events.free();
		last_events.free();
	};
}

fn void test_ai_http_sse_list_freed_on_parse_failure()
{
	const String ENV = "YUN_AI_TEST_SSE_LEAK_566";
	(void)env::clear_var(ENV);
	defer (void)env::clear_var(ENV);
	assert(env::set_var(ENV, "sk-leak-test-566"));
	AiRegistry registry;
	registry.init(mem);
	defer registry.destroy();
	registry.register_defaults();
	AiMessage[1] messages;
	messages[0] = ai_message_make(mem, AiRole.USER, "hi");
	defer http_helpers::destroy_messages(messages[0:1], mem);
	AiProviderRequestInput input = http_helpers::provider_input(&registry, "anthropic", "m", ENV, messages[0:1]);

	FakeHttpTransport fake;
	AiHttpClient client;
	http_helpers::setup_fake_client(&client, &fake, mem);
	String header = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n".copy(mem);
	http_fake::fake_http_push_chunk(&fake, header);
	header.free(mem);
	DString body;
	body.init(mem);
	body.append_string(
		"data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"before\"}}\n\n"
	);
	body.append_char((char)0xC3);
	body.append_string("\n\n");
	String chunk = body.str_view().copy(mem);
	body.free();
	http_fake::fake_http_push_chunk(&fake, chunk);
	chunk.free(mem);
	assert(client.start_provider_request(&registry, &input, 1000).active());
	assert(client.pump(1000) > 0);
	assert(client.status == AiHttpStatus.ERROR);
	List{AiEvent} events;
	events.init(mem);
	assert(http_helpers::drain_events(&client, &events) == 1);
	assert(events.get(0).kind == AiEventKind.ERROR);
	assert(events.get(0).error.kind == AiErrorKind.PROTOCOL);
	assert(events.get(0).error.message.contains("malformed model stream line"));
	http_helpers::destroy_events(&events, mem);
	http_helpers::teardown_fake_client(&client, &fake);

	http_helpers::setup_fake_client(&client, &fake, mem);
	AiLimits limits = ai_default_limits();
	limits.max_message_bytes = 256;
	client.set_limits(limits);
	header = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n".copy(mem);
	http_fake::fake_http_push_chunk(&fake, header);
	header.free(mem);
	body.init(mem);
	body.append_string(
		"data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"before\"}}\n\n"
	);
	body.append_string("data: ");
	for (int i = 0; i < 400; i++) body.append_char('x');
	body.append_string("\n\n");
	chunk = body.str_view().copy(mem);
	body.free();
	http_fake::fake_http_push_chunk(&fake, chunk);
	chunk.free(mem);
	assert(client.start_provider_request(&registry, &input, 2000).active());
	assert(client.pump(2000) > 0);
	assert(client.status == AiHttpStatus.ERROR);
	events.init(mem);
	assert(http_helpers::drain_events(&client, &events) == 1);
	assert(events.get(0).kind == AiEventKind.ERROR);
	assert(events.get(0).error.kind == AiErrorKind.LIMIT);
	assert(events.get(0).error.message.contains("oversized model stream line or event"));
	http_helpers::destroy_events(&events, mem);
	http_helpers::teardown_fake_client(&client, &fake);

	http_helpers::setup_fake_client(&client, &fake, mem);
	header = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n".copy(mem);
	http_fake::fake_http_push_chunk(&fake, header);
	header.free(mem);
	body.init(mem);
	body.append_string(
		"data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"eof\"}}\n"
	);
	body.append_char((char)0xC3);
	chunk = body.str_view().copy(mem);
	body.free();
	http_fake::fake_http_push_chunk(&fake, chunk);
	chunk.free(mem);
	assert(client.start_provider_request(&registry, &input, 3000).active());
	assert(client.pump(3000) > 0);
	assert(client.status == AiHttpStatus.ERROR);
	events.init(mem);
	assert(http_helpers::drain_events(&client, &events) == 1);
	assert(events.get(0).kind == AiEventKind.ERROR);
	assert(events.get(0).error.kind == AiErrorKind.PROTOCOL);
	assert(events.get(0).error.message.contains("malformed model stream line"));
	http_helpers::destroy_events(&events, mem);
	http_helpers::teardown_fake_client(&client, &fake);
}
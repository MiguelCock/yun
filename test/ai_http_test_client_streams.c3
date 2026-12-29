module yun::ai @test;

import std::collections::list;
import std::os::env;
import yun::ai::http_fake;
import yun::ai::http_helpers;

fn void test_ai_http_client_anthropic_stream_chunked()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_STREAM_ANTHROPIC_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "sk-stream-secret-566"));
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
			"claude-stream",
			ENV,
			messages[0:1]
		);
		FakeHttpTransport fake;
		AiHttpClient client;
		http_helpers::setup_fake_client(&client, &fake, tmem);
		defer http_helpers::teardown_fake_client(&client, &fake);
		String body = "event: message_start\n"
			"data: {\"type\":\"message_start\",\"message\":{\"usage\":{\"input_tokens\":10,\"output_tokens\":0}}}\n\n"
			"event: content_block_delta\n"
			"data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"thinking_delta\",\"thinking\":\"think é\"}}\n\n"
			"event: content_block_delta\n"
			"data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"héllo 😀\"}}\n\n"
			"event: message_delta\n"
			"data: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"end_turn\"},\"usage\":{\"output_tokens\":5,\"cost\":{\"amount\":0.0012,\"currency\":\"USD\"}}}\n\n"
			"event: message_stop\n"
			"data: {\"type\":\"message_stop\"}\n\n";
		String response = http_helpers::http_response_sse(tmem, body);
		http_helpers::push_chunked(&fake, response, 7);
		AiRequestRef ref = client.start_provider_request(&registry, &input, 1000);
		assert(ref.active());
		assert(ref.id == 1);
		assert(ref.generation == 1);
		assert(client.status == AiHttpStatus.ACTIVE);
		assert(fake.start_count == 1);
		assert(fake.last_request.url.compare_to("https://api.anthropic.com/v1/messages") == 0);
		assert(http_fake::request_header(&fake.last_request, "x-api-key").compare_to("sk-stream-secret-566") == 0);
		assert(client.pump(1000) > 0);
		assert(client.status == AiHttpStatus.DONE);
		assert(fake.close_count == 1);
		assert(fake.cancel_count == 0);
		assert(!client.retry_state.exhausted);
		List{AiEvent} events;
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 4);
		AiEvent thought = events.get(0);
		assert(thought.kind == AiEventKind.THOUGHT_DELTA);
		assert(thought.text.compare_to("think é") == 0);
		assert(thought.request_id == ref.id && thought.generation == ref.generation);
		AiEvent text = events.get(1);
		assert(text.kind == AiEventKind.TEXT_DELTA);
		assert(text.text.compare_to("héllo 😀") == 0);
		AiEvent usage_event = events.get(2);
		assert(usage_event.kind == AiEventKind.USAGE);
		assert(usage_event.has_usage);
		assert(usage_event.usage.input_tokens == 10);
		assert(usage_event.usage.output_tokens == 5);
		assert(usage_event.usage.total_tokens == 15);
		assert(usage_event.usage.cost_amount > 0.00119 && usage_event.usage.cost_amount < 0.00121);
		assert(usage_event.usage.cost_currency.compare_to("USD") == 0);
		AiEvent done = events.get(3);
		assert(done.kind == AiEventKind.PROMPT_DONE);
		assert(done.stop_reason.compare_to("end_turn") == 0);
		for (sz i = 0; i < events.len(); i++)
		{
			AiEvent event = events.get(i);
			assert(!event.text.contains("sk-stream-secret-566"));
			assert(!event.stop_reason.contains("sk-stream-secret-566"));
			assert(!event.error.message.contains("sk-stream-secret-566"));
		}
		http_helpers::destroy_events(&events, tmem);
	};
}

fn void test_ai_http_client_openai_and_gemini_streams()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_STREAM_GEMINI_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "gemini-stream-secret-566"));
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiMessage[1] messages;
		messages[0] = ai_message_make(tmem, AiRole.USER, "hello");
		defer http_helpers::destroy_messages(messages[0:1], tmem);

		AiProviderRequestInput openai_input = http_helpers::provider_input(
			&registry,
			"openai-compatible",
			"local-model",
			"YUN_AI_TEST_MISSING_LOCAL_566",
			messages[0:1]
		);
		FakeHttpTransport fake;
		AiHttpClient client;
		http_helpers::setup_fake_client(&client, &fake, tmem);
		String openai_body = "data: {\"choices\":[{\"delta\":{\"reasoning_content\":\"think\"}}]}\n\n"
			"data: {\"choices\":[{\"delta\":{\"content\":\"Hi\"}}]}\n\n"
			"data: {\"choices\":[{\"delta\":{\"content\":\" there\"},\"finish_reason\":\"stop\"}]}\n\n"
			"data: {\"choices\":[],\"usage\":{\"prompt_tokens\":3,\"completion_tokens\":4,\"total_tokens\":7,\"cost\":{\"amount\":0.0005,\"currency\":\"USD\"}}}\n\n"
			"data: [DONE]\n\n";
		String openai_response = http_helpers::http_response_sse(tmem, openai_body);
		http_helpers::push_chunked(&fake, openai_response, 5);
		AiRequestRef ref = client.start_provider_request(&registry, &openai_input, 2000);
		assert(ref.active());
		assert(http_fake::request_header(&fake.last_request, "authorization").len == 0);
		assert(fake.last_request.url.compare_to("http://127.0.0.1:11434/v1/chat/completions") == 0);
		assert(client.pump(2000) > 0);
		assert(client.status == AiHttpStatus.DONE);
		assert(fake.close_count == 1);
		List{AiEvent} events;
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 5);
		assert(events.get(0).kind == AiEventKind.THOUGHT_DELTA);
		assert(events.get(0).text.compare_to("think") == 0);
		assert(events.get(1).kind == AiEventKind.TEXT_DELTA);
		assert(events.get(1).text.compare_to("Hi") == 0);
		assert(events.get(2).kind == AiEventKind.TEXT_DELTA);
		assert(events.get(2).text.compare_to(" there") == 0);
		assert(events.get(3).kind == AiEventKind.USAGE);
		assert(events.get(3).usage.input_tokens == 3);
		assert(events.get(3).usage.output_tokens == 4);
		assert(events.get(3).usage.total_tokens == 7);
		assert(events.get(3).usage.cost_amount > 0.00049 && events.get(3).usage.cost_amount < 0.00051);
		assert(events.get(4).kind == AiEventKind.PROMPT_DONE);
		assert(events.get(4).stop_reason.compare_to("stop") == 0);
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		AiProviderRequestInput gemini_input = http_helpers::provider_input(
			&registry,
			"gemini",
			"gemini-stream",
			ENV,
			messages[0:1]
		);
		http_helpers::setup_fake_client(&client, &fake, tmem);
		String gemini_body = "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"thinking\",\"thought\":true}]}}]}\n\n"
			"data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"answer\"}]}}]}\n\n"
			"data: {\"candidates\":[{\"finishReason\":\"STOP\",\"content\":{\"parts\":[]}}],\"usageMetadata\":{\"promptTokenCount\":5,\"candidatesTokenCount\":6,\"totalTokenCount\":11,\"cost\":{\"amount\":0.002,\"currency\":\"USD\"}}}\n\n";
		String gemini_response = http_helpers::http_response_sse(tmem, gemini_body);
		http_helpers::push_chunked(&fake, gemini_response, 9);
		AiRequestRef gemini_ref = client.start_provider_request(&registry, &gemini_input, 3000);
		assert(gemini_ref.active());
		assert(http_fake::request_header(&fake.last_request, "x-goog-api-key")
			.compare_to("gemini-stream-secret-566") == 0);
		assert(fake.last_request.url.compare_to(
			"https://generativelanguage.googleapis.com/v1beta/models/gemini-stream:streamGenerateContent?alt=sse"
		) == 0);
		assert(client.pump(3000) > 0);
		assert(client.status == AiHttpStatus.DONE);
		assert(fake.close_count == 1);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 4);
		assert(events.get(0).kind == AiEventKind.THOUGHT_DELTA);
		assert(events.get(0).text.compare_to("thinking") == 0);
		assert(events.get(1).kind == AiEventKind.TEXT_DELTA);
		assert(events.get(1).text.compare_to("answer") == 0);
		assert(events.get(2).kind == AiEventKind.USAGE);
		assert(events.get(2).usage.input_tokens == 5);
		assert(events.get(2).usage.output_tokens == 6);
		assert(events.get(2).usage.total_tokens == 11);
		assert(events.get(2).usage.cost_currency.compare_to("USD") == 0);
		assert(events.get(3).kind == AiEventKind.PROMPT_DONE);
		assert(events.get(3).stop_reason.compare_to("stop") == 0);
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);
	};
}

fn void test_ai_http_provider_stream_error_events()
{
	@pool()
	{
		AiProviderStreamState state;
		List{AiEvent} events;
		events.init(tmem);

		state.init(tmem, AiProviderKind.ANTHROPIC, 9, 2);
		ai_provider_stream_parse(
			&state,
			"error",
			"{\"type\":\"error\",\"error\":{\"type\":\"overloaded_error\",\"message\":\"Overloaded\"}}",
			&events
		);
		assert(events.len() == 1);
		assert(events.get(0).kind == AiEventKind.ERROR);
		assert(events.get(0).error.kind == AiErrorKind.RPC);
		assert(events.get(0).error.retryable);
		assert(state.done);
		assert(events.get(0).request_id == 9 && events.get(0).generation == 2);
		http_helpers::destroy_events(&events, tmem);
		state.destroy();

		events.init(tmem);
		state.init(tmem, AiProviderKind.OPENAI, 10, 3);
		ai_provider_stream_parse(
			&state,
			"",
			"{\"error\":{\"type\":\"invalid_request_error\",\"message\":\"bad sk-secret999\"}}",
			&events
		);
		assert(events.len() == 1);
		assert(events.get(0).error.kind == AiErrorKind.PROTOCOL);
		assert(!events.get(0).error.retryable);
		assert(!events.get(0).error.message.contains("sk-secret999"));
		assert(events.get(0).error.message.contains("[REDACTED]"));
		http_helpers::destroy_events(&events, tmem);
		state.destroy();

		events.init(tmem);
		state.init(tmem, AiProviderKind.GEMINI, 11, 4);
		ai_provider_stream_parse(
			&state,
			"",
			"{\"error\":{\"code\":503,\"message\":\"unavailable\",\"status\":\"UNAVAILABLE\"}}",
			&events
		);
		assert(events.len() == 1);
		assert(events.get(0).error.kind == AiErrorKind.RPC);
		assert(events.get(0).error.retryable);
		assert(events.get(0).error.rpc_code == 503);
		http_helpers::destroy_events(&events, tmem);
		state.destroy();

		events.init(tmem);
		state.init(tmem, AiProviderKind.OPENAI, 12, 5);
		ai_provider_stream_parse(&state, "", "{\"choices\":[{\"delta\":{\"content\":\"partial\"}}]}", &events);
		ai_provider_stream_finish(&state, &events);
		assert(events.len() == 2);
		assert(events.get(0).kind == AiEventKind.TEXT_DELTA);
		assert(events.get(1).kind == AiEventKind.ERROR);
		assert(events.get(1).error.kind == AiErrorKind.PROTOCOL);
		assert(events.get(1).error.retryable);
		assert(events.get(1).error.message.contains("ended before completion"));
		http_helpers::destroy_events(&events, tmem);
		state.destroy();

		events.init(tmem);
		state.init(tmem, AiProviderKind.OPENAI, 13, 6);
		ai_provider_stream_parse(
			&state,
			"",
			"{\"choices\":[{\"delta\":{\"content\":\"done\"},\"finish_reason\":\"length\"}]}",
			&events
		);
		ai_provider_stream_finish(&state, &events);
		assert(events.len() == 2);
		assert(events.get(1).kind == AiEventKind.PROMPT_DONE);
		assert(events.get(1).stop_reason.compare_to("length") == 0);
		http_helpers::destroy_events(&events, tmem);
		state.destroy();
	};
}
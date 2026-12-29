module yun::ai @test;

import std::collections::list;
import std::os::env;
import yun::ai::http_helpers;

fn void test_ai_provider_capability_and_secret_checks()
{
	@pool()
	{
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiCapabilities no_stream = { .chat = true, .inline_completion = false, .tools = false, .streaming = false };
		registry.add_provider(
			"no-stream",
			"No Stream",
			AiProviderKind.OPENAI_COMPATIBLE,
			no_stream,
			"http://127.0.0.1:1",
			"",
			"m",
			false
		);
		registry.add_provider(
			"needs-key",
			"Needs Key",
			AiProviderKind.OPENAI_COMPATIBLE,
			ai_capabilities_full(),
			"http://127.0.0.1:1",
			"YUN_AI_TEST_MISSING_KEY_566",
			"m",
			true
		);
		registry.add_model("openai", "text-only", "Text Only", no_stream, 8192, 1024);
		AiMessage[1] messages;
		messages[0] = ai_message_make(tmem, AiRole.USER, "hi");
		AiHttpRequest request;
		AiError error;
		error.init();
		String secret                = "";
		AiProviderKind kind          = AiProviderKind.OPENAI;
		AiProviderRequestInput input = http_helpers::provider_input(&registry, "no-stream", "m", "", messages[0:1]);
		assert(!ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(error.kind == AiErrorKind.UNSUPPORTED);
		assert(!error.retryable);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.provider_id = "missing-provider";
		error.init();
		assert(!ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.provider_id = "needs-key";
		error.init();
		assert(!ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("YUN_AI_TEST_MISSING_KEY_566"));
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.provider_id = "openai";
		input.model_id = "text-only";
		input.secret_env = "YUN_AI_TEST_OPENAI_KEY_566_CAP";
		assert(env::set_var("YUN_AI_TEST_OPENAI_KEY_566_CAP", "sk-cap-secret"));
		defer (void)env::clear_var("YUN_AI_TEST_OPENAI_KEY_566_CAP");
		error.init();
		assert(!ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(error.kind == AiErrorKind.UNSUPPORTED);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.model_id = "gpt-ok";
		input.capability = AiCapability.INLINE_COMPLETION;
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(kind == AiProviderKind.OPENAI);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.provider_id = "";
		error.init();
		assert(!ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.provider_id = "openai";
		input.model_id = "";
		error.init();
		assert(!ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);
		http_helpers::destroy_messages(messages[0:1], tmem);
	};
}

fn void test_ai_provider_http_error_classification_and_redaction()
{
	@pool()
	{
		AiError error;
		error.init();
		ai_provider_http_error(
			tmem,
			AiProviderKind.ANTHROPIC,
			"sk-secret-value",
			401,
			"{\"type\":\"error\",\"error\":{\"type\":\"authentication_error\",\"message\":\"bad key sk-secret-value\"}}",
			&error
		);
		assert(error.kind == AiErrorKind.AUTH);
		assert(!error.retryable);
		assert(error.rpc_code == 401);
		assert(!error.message.contains("sk-secret-value"));
		assert(error.message.contains("[REDACTED]"));
		error.destroy(tmem);

		error.init();
		ai_provider_http_error(tmem, AiProviderKind.OPENAI, "", 403, "{\"error\":{\"message\":\"forbidden\"}}", &error);
		assert(error.kind == AiErrorKind.AUTH);
		assert(!error.retryable);
		error.destroy(tmem);

		error.init();
		ai_provider_http_error(
			tmem,
			AiProviderKind.OPENAI,
			"",
			429,
			"{\"error\":{\"type\":\"rate_limit_error\",\"message\":\"slow down\"}}",
			&error
		);
		assert(error.kind == AiErrorKind.LIMIT);
		assert(error.retryable);
		assert(error.rpc_code == 429);
		error.destroy(tmem);

		error.init();
		ai_provider_http_error(tmem, AiProviderKind.OPENAI, "", 500, "<html>supersecret sk-abc123</html>", &error);
		assert(error.kind == AiErrorKind.RPC);
		assert(error.retryable);
		assert(error.rpc_code == 500);
		assert(error.message.contains("malformed error response"));
		assert(!error.message.contains("sk-abc123"));
		assert(!error.message.contains("supersecret"));
		error.destroy(tmem);

		error.init();
		ai_provider_http_error(
			tmem,
			AiProviderKind.GEMINI,
			"plain-secret",
			503,
			"{\"error\":{\"code\":503,\"message\":\"unavailable plain-secret\",\"status\":\"UNAVAILABLE\"}}",
			&error
		);
		assert(error.kind == AiErrorKind.RPC);
		assert(error.retryable);
		assert(!error.message.contains("plain-secret"));
		assert(error.message.contains("[REDACTED]"));
		error.destroy(tmem);

		error.init();
		ai_provider_http_error(
			tmem,
			AiProviderKind.ANTHROPIC,
			"",
			529,
			"{\"type\":\"error\",\"error\":{\"type\":\"overloaded_error\",\"message\":\"Overloaded\"}}",
			&error
		);
		assert(error.retryable);
		error.destroy(tmem);

		error.init();
		ai_provider_http_error(
			tmem,
			AiProviderKind.OPENAI,
			"",
			429,
			"{\"error\":{\"type\":\"insufficient_quota\",\"message\":\"no quota\"}}",
			&error
		);
		assert(error.kind == AiErrorKind.LIMIT);
		assert(!error.retryable);
		error.destroy(tmem);

		error.init();
		ai_provider_http_error(tmem, AiProviderKind.GEMINI, "", 0, "", &error);
		assert(error.kind == AiErrorKind.RPC);
		assert(!error.retryable);
		error.destroy(tmem);

		error.init();
		ai_provider_http_error(
			tmem,
			AiProviderKind.OPENAI,
			"",
			400,
			"{\"error\":{\"message\":\"bad request\"}}",
			&error
		);
		assert(error.kind == AiErrorKind.PROTOCOL);
		assert(!error.retryable);
		assert(error.message.contains("HTTP 400: bad request"));
		error.destroy(tmem);

		error.init();
		ai_provider_http_error(tmem, AiProviderKind.OPENAI, "", 425, "", &error);
		assert(error.kind == AiErrorKind.RPC);
		assert(error.retryable);
		assert(error.rpc_code == 425);
		error.destroy(tmem);

		error.init();
		ai_provider_http_error(
			tmem,
			AiProviderKind.OPENAI,
			"",
			500,
			"{\"error\":{\"type\":\"invalid_request_error\",\"message\":\"invalid body\"}}",
			&error
		);
		assert(error.kind == AiErrorKind.PROTOCOL);
		assert(!error.retryable);
		assert(error.rpc_code == 500);
		error.destroy(tmem);

		error.init();
		ai_provider_http_error(
			tmem,
			AiProviderKind.ANTHROPIC,
			"",
			400,
			"{\"type\":\"error\",\"error\":{\"type\":\"overloaded_error\",\"message\":\"overloaded\"}}",
			&error
		);
		assert(error.kind == AiErrorKind.RPC);
		assert(error.retryable);
		assert(error.rpc_code == 400);
		error.destroy(tmem);
	};
}

fn void test_ai_http_usage_redaction_and_cost_parsing()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_USAGE_SECRET_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "api-key-secret-566"));
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiMessage[1] messages;
		messages[0] = ai_message_make(tmem, AiRole.USER, "hi");
		defer http_helpers::destroy_messages(messages[0:1], tmem);
		AiProviderRequestInput input = http_helpers::provider_input(
			&registry,
			"openai",
			"gpt-cost",
			ENV,
			messages[0:1]
		);
		FakeHttpTransport fake;
		AiHttpClient client;
		http_helpers::setup_fake_client(&client, &fake, tmem);
		defer http_helpers::teardown_fake_client(&client, &fake);
		String body = "data: {\"choices\":[{\"delta\":{\"content\":\"costed\"},\"finish_reason\":\"stop\"}]}\n\n"
			"data: {\"usage\":{},\"cost\":{\"amount\":0.25,\"currency\":\"api-key-secret-566\"}}\n\n"
			"data: [DONE]\n\n";
		http_helpers::push_chunked(&fake, http_helpers::http_response_sse(tmem, body), 7);
		AiRequestRef ref = client.start_provider_request(&registry, &input, 1000);
		assert(ref.active());
		assert(client.pump(1000) > 0);
		assert(client.status == AiHttpStatus.DONE);
		List{AiEvent} events;
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 3);
		assert(events.get(0).kind == AiEventKind.TEXT_DELTA);
		assert(events.get(0).text.compare_to("costed") == 0);
		assert(events.get(1).kind == AiEventKind.USAGE);
		assert(events.get(1).has_usage);
		assert(events.get(1).usage.cost_amount > 0.249 && events.get(1).usage.cost_amount < 0.251);
		assert(events.get(1).usage.cost_currency.compare_to("[REDACTED]") == 0);
		assert(!events.get(1).usage.cost_currency.contains("api-key-secret-566"));
		assert(events.get(2).kind == AiEventKind.PROMPT_DONE);
		http_helpers::destroy_events(&events, tmem);

		AiProviderStreamState state;
		List{AiEvent} direct;
		direct.init(tmem);
		state.init(tmem, AiProviderKind.OPENAI, 20, 4);
		ai_provider_stream_parse(&state, "", "{\"usage\":{},\"cost_amount\":0.75,\"cost_currency\":\"USD\"}", &direct);
		assert(direct.len() == 1);
		assert(direct.get(0).kind == AiEventKind.USAGE);
		assert(direct.get(0).usage.cost_amount > 0.749 && direct.get(0).usage.cost_amount < 0.751);
		assert(direct.get(0).usage.cost_currency.compare_to("USD") == 0);
		http_helpers::destroy_events(&direct, tmem);
		state.destroy();

		direct.init(tmem);
		state.init(tmem, AiProviderKind.GEMINI, 21, 5);
		ai_provider_stream_parse(
			&state,
			"",
			"{\"candidates\":[{\"finishReason\":\"STOP\"}],\"usageMetadata\":{},\"cost\":{\"amount\":0.5,\"currency\":\"EUR\"}}",
			&direct
		);
		assert(direct.len() == 2);
		assert(direct.get(0).kind == AiEventKind.USAGE);
		assert(direct.get(0).usage.cost_amount > 0.499 && direct.get(0).usage.cost_amount < 0.501);
		assert(direct.get(0).usage.cost_currency.compare_to("EUR") == 0);
		assert(direct.get(1).kind == AiEventKind.PROMPT_DONE);
		assert(direct.get(1).stop_reason.compare_to("stop") == 0);
		http_helpers::destroy_events(&direct, tmem);
		state.destroy();
	};
}
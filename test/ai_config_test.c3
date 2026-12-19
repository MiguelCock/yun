module yun::ai @test;

import std::collections::object;
import std::core::mem;
import std::encoding::json;
import std::io::path;
import std::os::env;
import std::thread;
import std::time::clock;
import yun::ai::fake;
import yun::ai::http_fake;
import yun::ai::http_helpers;
import yun::settings;
import yun::test_support;

fn void test_ai_runtime_config_resolution_and_validation()
{
	@pool()
	{
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "gpt-test-571", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_ENDPOINT, "https://example.test/v1", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_SECRET_ENV, "YUN_AI_TEST_KEY_571", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent --acp", settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_INLINE_COMPLETION, true, settings::SettingLayer.GLOBAL);
		s.set_int(settings::SettingId.AI_INLINE_DEBOUNCE_MS, 150, settings::SettingLayer.GLOBAL);
		s.set_int(settings::SettingId.AI_INLINE_MAX_TOKENS, 512, settings::SettingLayer.GLOBAL);
		s.set_int(settings::SettingId.AI_CHAT_MAX_TOKENS, 2048, settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_CONTEXT_OPEN_FILES, true, settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_CONTEXT_DIAGNOSTICS, true, settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_CONTEXT_IMPORTS, true, settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_AUTO_APPROVE_READS, false, settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_AUTO_APPROVE_WRITES, false, settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_AUTO_APPROVE_COMMANDS, false, settings::SettingLayer.GLOBAL);

		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		registry.add_model("openai", "gpt-test-571", "GPT Test", ai_capabilities_full(), 128000, 4096);

		AiRuntimeConfig config;
		config.init(tmem);
		defer config.destroy();
		AiError error = { };
		assert(config.load(&s, &registry, &error));
		assert(error.kind == AiErrorKind.NONE);
		assert(config.enabled);
		assert(config.provider_id.compare_to("openai") == 0);
		assert(config.model_id.compare_to("gpt-test-571") == 0);
		assert(config.endpoint.compare_to("https://example.test/v1") == 0);
		assert(config.secret_env.compare_to("YUN_AI_TEST_KEY_571") == 0);
		assert(config.agent_id.compare_to("custom") == 0);
		assert(config.agent_command.compare_to("fake-agent --acp") == 0);
		assert(config.endpoint_overridden && config.secret_env_overridden && config.agent_command_overridden);
		assert(config.has_provider && config.has_model && config.has_agent);
		assert(config.provider_kind == AiProviderKind.OPENAI);
		assert(config.provider_requires_secret);
		assert(config.model_context_window == 128000);
		assert(config.model_max_output_tokens == 4096);
		assert(config.inline_completion);
		assert(config.inline_debounce_ms == 150);
		assert(config.inline_max_tokens == 512);
		assert(config.chat_max_tokens == 2048);
		assert(config.context_open_files);
		assert(config.context_diagnostics);
		assert(config.context_imports);
		assert(!config.auto_approve_reads && !config.auto_approve_writes && !config.auto_approve_commands);
		assert(config.validate_provider(AiCapability.CHAT, &error));
		assert(config.validate_provider(AiCapability.INLINE_COMPLETION, &error));
		assert(!config.agent_available());
		assert(config.validate_agent(false, &error));
		assert(!config.validate_agent(true, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("ACP agent command not found"));
		error.destroy(tmem);

		AiError secret_error = { };
		String secret        = "";
		assert(config.resolve_secret(tmem, &secret, &secret_error) == false);
		assert(secret_error.kind == AiErrorKind.CONFIG);
		assert(secret_error.message.contains("missing AI credential environment variable"));
		assert(secret_error.message.contains("YUN_AI_TEST_KEY_571"));
		secret_error.destroy(tmem);
	};
}

fn void test_ai_runtime_config_defaults_and_errors()
{
	@pool()
	{
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "opencode", settings::SettingLayer.GLOBAL);

		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiRuntimeConfig config;
		config.init(tmem);
		defer config.destroy();

		AiError error = { };
		assert(config.load(&s, &registry, &error));
		assert(config.endpoint.compare_to("https://api.openai.com/v1") == 0);
		assert(config.secret_env.compare_to("OPENAI_API_KEY") == 0);
		assert(config.model_id.len == 0);
		assert(config.agent_command.compare_to("opencode acp") == 0);
		assert(!config.endpoint_overridden && !config.secret_env_overridden && !config.agent_command_overridden);
		assert(!config.has_model);
		assert(!config.validate_provider(AiCapability.CHAT, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("model is not configured"));
		error.destroy(tmem);

		config.destroy();
		config.init(tmem);
		s.set_string(settings::SettingId.AI_PROVIDER, "unknown-provider", settings::SettingLayer.GLOBAL);
		assert(!config.load(&s, &registry, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("unknown AI provider"));
		error.destroy(tmem);

		config.destroy();
		config.init(tmem);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "m", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "unknown-agent", settings::SettingLayer.GLOBAL);
		assert(!config.load(&s, &registry, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("unknown AI agent"));
		error.destroy(tmem);

		config.destroy();
		config.init(tmem);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_ENDPOINT, "ftp://bad.test", settings::SettingLayer.GLOBAL);
		assert(!config.load(&s, &registry, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("invalid AI provider endpoint"));
		error.destroy(tmem);

		config.destroy();
		config.init(tmem);
		s.set_string(settings::SettingId.AI_ENDPOINT, "", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_SECRET_ENV, "sk-secret-not-env", settings::SettingLayer.GLOBAL);
		assert(!config.load(&s, &registry, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("must be an environment variable name"));
		assert(!error.message.contains("sk-secret-not-env"));
		error.destroy(tmem);

		config.destroy();
		config.init(tmem);
		s.set_string(settings::SettingId.AI_SECRET_ENV, "", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "", settings::SettingLayer.GLOBAL);
		assert(config.load(&s, &registry, &error));
		assert(!config.validate_agent(false, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("ACP agent command is not configured"));
		error.destroy(tmem);

		config.destroy();
		config.init(tmem);
		s.set_bool(settings::SettingId.AI_ENABLED, false, settings::SettingLayer.GLOBAL);
		assert(config.load(&s, &registry, &error));
		assert(!config.validate_provider(AiCapability.CHAT, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("AI is disabled"));
		error.destroy(tmem);
	};
}

fn void test_ai_secret_lookup_and_resolution()
{
	@pool()
	{
		const String ENV_NAME = "YUN_AI_TEST_SECRET_571";
		(void)env::clear_var(ENV_NAME);
		defer (void)env::clear_var(ENV_NAME);
		assert(env::set_var(ENV_NAME, "sk-test-secret-571"));
		String secret = "";
		assert(ai_secret_lookup(tmem, ENV_NAME, &secret));
		assert(secret.compare_to("sk-test-secret-571") == 0);
		String invalid = "";
		assert(!ai_secret_lookup(tmem, "sk-not-an-env", &invalid));
		assert(invalid.len == 0);
		String missing = "";
		assert(!ai_secret_lookup(tmem, "YUN_AI_TEST_MISSING_571", &missing));
		assert(missing.len == 0);

		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "anthropic", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "claude-test", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_SECRET_ENV, ENV_NAME, settings::SettingLayer.GLOBAL);
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiRuntimeConfig config;
		config.init(tmem);
		defer config.destroy();
		AiError error = { };
		assert(config.load(&s, &registry, &error));
		assert(config.resolve_secret(tmem, &secret, &error));
		assert(secret.compare_to("sk-test-secret-571") == 0);
		(void)env::clear_var(ENV_NAME);
		secret = "";
		assert(!config.resolve_secret(tmem, &secret, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("missing AI credential environment variable"));
		assert(!error.message.contains("sk-test-secret-571"));
		error.destroy(tmem);

		config.destroy();
		config.init(tmem);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-model", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_SECRET_ENV, ENV_NAME, settings::SettingLayer.GLOBAL);
		assert(config.load(&s, &registry, &error));
		assert(!config.provider_requires_secret);
		assert(config.resolve_secret(tmem, &secret, &error));
		assert(secret.len == 0);
		assert(config.resolve_secret(tmem, &secret, &error));
		assert(ai_curl_available() == ai_command_available("curl"));
	};
}

fn void test_ai_service_disabled_lazy_no_work()
{
	AiService service;
	service.init(mem);
	settings::Settings s;
	s.init(mem);
	defer s.destroy();
	defer service.destroy();
	service.apply_settings(&s, "");
	assert(!service.enabled());
	assert(!service.registry_initialized);
	assert(!service.config_loaded);
	assert(!service.http_initialized);
	assert(!service.curl_initialized);
	assert(!service.acp_initialized);
	assert(service.http_requests_started == 0);
	assert(service.acp_start_attempts == 0);
	assert(service.config_resolve_count == 0);
	assert(service.runtime_config() == null);
	assert(service.http_client() == null);
	assert(service.acp_client() == null);
	assert(service.last_error() == null);
	assert(!service.needs_pump());
	assert(service.pump(1000) == 0);
	AiEvent event = { };
	assert(!service.take_event(&event));
	s.set_string(settings::SettingId.AI_PROVIDER, "openai", settings::SettingLayer.GLOBAL);
	s.set_string(settings::SettingId.AI_AGENT_COMMAND, "evil-agent", settings::SettingLayer.GLOBAL);
	service.apply_settings(&s, "/tmp/workspace");
	assert(!service.enabled());
	assert(!service.registry_initialized && !service.config_loaded);
	assert(service.pump(2000) == 0);
	AiError error = { };
	assert(!service.start_acp(&error));
	assert(error.kind == AiErrorKind.CONFIG);
	assert(error.message.contains("AI is disabled"));
	error.destroy(mem);
	AiMessage[1] messages;
	messages[0] = ai_message_make(mem, AiRole.USER, "hi");
	defer messages[0].destroy(mem);
	AiContextItem[] context = { };
	AiRequestRef ref        = service.start_http_request(messages[0:1], context, AiCapability.CHAT, 0, 3000, &error);
	assert(!ref.active());
	assert(error.kind == AiErrorKind.CONFIG);
	assert(error.message.contains("AI is disabled"));
	error.destroy(mem);
	assert(service.http_requests_started == 0);
	assert(service.http_client() == null);
	service.cancel();
	service.stop();
	service.destroy();
	assert(!service.initialized);
	service.destroy();
}

fn void test_ai_service_idle_zero_allocations()
{
	@pool()
	{
		TrackingAllocator tracker;
		tracker.init(mem);
		defer tracker.free();
		Allocator ai_alloc = &tracker;
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		AiService service;
		service.init(ai_alloc);
		defer service.destroy();
		assert(tracker.total_allocation_count() == 0);
		assert(tracker.allocation_count() == 0);

		service.apply_settings(&s, "");
		assert(!service.enabled());
		assert(!service.needs_pump());
		assert(service.pump(1000) == 0);
		AiEvent event = { };
		assert(!service.take_event(&event));
		service.cancel();
		service.stop();
		assert(tracker.total_allocation_count() == 0);

		s.set_string(settings::SettingId.AI_PROVIDER, "openai", settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_INLINE_COMPLETION, true, settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/tmp/workspace");
		assert(!service.enabled());
		assert(service.pump(2000) == 0);
		assert(tracker.total_allocation_count() == 0);

		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-idle", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/tmp/workspace");
		assert(service.enabled());
		assert(service.registry_initialized && service.config_loaded);
		assert(!service.http_initialized && !service.curl_initialized && !service.acp_initialized);
		assert(service.http_client() == null && service.acp_client() == null);
		assert(!service.needs_pump());
		sz allocations = tracker.total_allocation_count();
		assert(allocations > 0);
		for (int i = 0; i < 5; i++)
		{
			service.apply_settings(&s, "/tmp/workspace");
			assert(service.pump((long)(3000 + i)) == 0);
			assert(!service.needs_pump());
			assert(!service.take_event(&event));
		}
		assert(tracker.total_allocation_count() == allocations);
		service.destroy();
		assert(tracker.allocation_count() == 0);
		assert(!service.initialized);
	};
}

fn void test_ai_service_http_fake_request_cancel_cleanup()
{
	@pool()
	{
		FakeHttpTransport transport;
		http_fake::fake_http_init(&transport, mem);
		defer http_fake::fake_http_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();

		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test-571", settings::SettingLayer.GLOBAL);
		s.set_int(settings::SettingId.AI_CHAT_MAX_TOKENS, 1024, settings::SettingLayer.GLOBAL);
		s.set_int(settings::SettingId.AI_INLINE_MAX_TOKENS, 256, settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/test/workspace");
		assert(service.enabled());
		assert(service.registry_initialized && service.config_loaded);
		assert(!service.http_initialized && !service.curl_initialized && !service.acp_initialized);
		assert(service.runtime_config() != null);
		assert(service.runtime_config().chat_max_tokens == 1024);
		assert(!service.needs_pump());
		assert(service.pump(500) == 0);
		assert(service.set_http_transport(http_fake::fake_http_transport(&transport)));
		assert(service.http_initialized && service.http_custom_transport && !service.curl_initialized);
		assert(service.pump(500) == 0);

		AiMessage[1] messages;
		messages[0] = ai_message_make(mem, AiRole.USER, "Hello");
		defer messages[0].destroy(mem);
		AiContextItem[] context = { };
		String body = "data: {\"choices\":[{\"delta\":{\"content\":\"Hello back\"}}]}\n\n"
			"data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"
			"data: [DONE]\n\n";
		http_fake::fake_http_push_chunk(&transport, http_helpers::http_response_sse(tmem, body));
		AiError error    = { };
		AiRequestRef ref = service.start_http_request(messages[0:1], context, AiCapability.CHAT, 0, 1000, &error);
		assert(ref.active());
		assert(error.kind == AiErrorKind.NONE);
		assert(service.http_requests_started == 1);
		assert(transport.start_count == 1);
		assert(transport.last_request.url.compare_to("http://127.0.0.1:11434/v1/chat/completions") == 0);
		assert(transport.last_request.body.contains("\"max_tokens\":1024"));
		assert(http_helpers::request_header(&transport.last_request, "authorization").len == 0);
		assert(service.needs_pump());
		assert(service.pump(1000) > 0);
		assert(!service.needs_pump());
		assert(transport.close_count == 1);
		int text_events = 0;
		int done_events = 0;
		AiEvent event   = { };
		while (service.take_event(&event))
		{
			if (event.kind == AiEventKind.TEXT_DELTA && event.text.compare_to("Hello back") == 0) text_events++;
			if (event.kind == AiEventKind.PROMPT_DONE) done_events++;
			event.destroy(mem);
		}
		assert(text_events == 1);
		assert(done_events == 1);
		assert(service.pump(1001) == 0);
		ulong resolves = service.config_resolve_count;
		service.apply_settings(&s, "/test/workspace");
		assert(service.config_resolve_count == resolves);
		assert(service.http_initialized && service.acp_initialized == false);

		AiRequestRef inline_ref = service.start_http_request(
			messages[0:1],
			context,
			AiCapability.INLINE_COMPLETION,
			0,
			2000,
			&error
		);
		assert(!inline_ref.active());
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("inline completion is disabled"));
		error.destroy(mem);
		assert(transport.start_count == 1);

		s.set_bool(settings::SettingId.AI_INLINE_COMPLETION, true, settings::SettingLayer.GLOBAL);
		s.set_int(settings::SettingId.AI_INLINE_MAX_TOKENS, 300, settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/test/workspace");
		assert(!service.http_initialized && !service.acp_initialized);
		assert(service.set_http_transport(http_fake::fake_http_transport(&transport)));
		http_fake::fake_http_push_chunk(&transport, http_helpers::http_response_sse(tmem, body));
		AiError inline_error = { };
		AiRequestRef inline_ok = service.start_http_request(
			messages[0:1],
			context,
			AiCapability.INLINE_COMPLETION,
			0,
			3000,
			&inline_error
		);
		assert(inline_ok.active());
		assert(inline_error.kind == AiErrorKind.NONE);
		assert(transport.last_request.body.contains("\"max_tokens\":300"));
		assert(service.pump(3000) > 0);
		while (service.take_event(&event)) event.destroy(mem);
		assert(!service.needs_pump());

		AiRequestRef cancel_ref = service.start_http_request(
			messages[0:1],
			context,
			AiCapability.CHAT,
			0,
			4000,
			&inline_error
		);
		assert(cancel_ref.active());
		assert(service.needs_pump());
		service.cancel_http();
		assert(!service.needs_pump());
		bool saw_cancelled = false;
		while (service.take_event(&event))
		{
			if (event.kind == AiEventKind.ERROR && event.error.kind == AiErrorKind.CANCELLED)
			{
				saw_cancelled = true;
			}
			event.destroy(mem);
		}
		assert(saw_cancelled);
		assert(transport.cancel_count >= 1);
		service.stop();
		service.destroy();
		assert(!service.initialized);
	};
}

fn void test_ai_service_acp_fake_attach_stop_cleanup()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent --acp", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/test/workspace");
		assert(service.enabled());
		assert(!service.acp_initialized && service.acp_client() == null);
		assert(!service.needs_pump());
		assert(service.attach_acp(fake::fake_transport(&transport)));
		assert(service.acp_initialized && service.acp_client() != null);
		assert(service.acp_client().status == AcpStatus.STARTING);
		assert(transport.written.len() == 1);
		assert(service.needs_pump());
		assert(service.pump(1000) == 0);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		AiEvent event = { };
		assert(service.take_event(&event));
		assert(event.kind == AiEventKind.INITIALIZED);
		event.destroy(mem);
		assert(service.acp_client().status == AcpStatus.READY);
		fake::fake_clear_written(&transport);
		AiRequestRef session = service.acp_create_session();
		assert(session.active());
		assert(transport.written.len() == 1);
		assert(fake::fake_last_written(&transport).contains("session/new"));
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-571\"}}");
		assert(service.take_event(&event));
		assert(event.kind == AiEventKind.SESSION_READY && event.session_id.compare_to("sess-571") == 0);
		event.destroy(mem);
		fake::fake_clear_written(&transport);
		AiRequestRef prompt = service.acp_prompt("hello");
		assert(prompt.active());
		assert(fake::fake_last_written(&transport).contains("session/prompt"));
		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":31,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-571\",\"toolCall\":{\"toolCallId\":\"call-31\",\"title\":\"Read\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
			);
		assert(service.take_event(&event));
		assert(event.kind == AiEventKind.PERMISSION_REQUEST);
		assert(event.permission != null);
		assert(!event.permission.rpc_id.is_string && event.permission.rpc_id.number == 31);
		assert(service.respond_permission(event.permission.rpc_id, "allow-once", false));
		event.destroy(mem);
		assert(transport.written.len() == 1);
		assert(!service.respond_permission_number(999, "allow-once", false));
		AcpRpcId unknown_string_id = { .is_string = true, .number = 0, .text = "missing-id" };
		assert(!service.respond_permission(unknown_string_id, "allow-once", false));

		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-str-invalid\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-571\",\"toolCall\":{\"toolCallId\":\"call-str-1\",\"title\":\"Write\",\"kind\":\"write\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
			);
		assert(service.take_event(&event));
		assert(event.kind == AiEventKind.PERMISSION_REQUEST);
		assert(event.permission != null);
		assert(event.permission.rpc_id.is_string);
		assert(event.permission.rpc_id.text.compare_to("perm-str-invalid") == 0);
		assert(service.respond_permission(event.permission.rpc_id, "not-offered", false));
		@pool()
		{
			Object*? parsed = json::parse(tmem, fake::fake_last_written(&transport), JsonFlavor.JSON);
			if (catch err = parsed)
			{
				assert(false);
			}
			else
			{
				Object*? id_opt = parsed.get("id");
				if (try id_obj = id_opt)
				{
					assert(id_obj.is_string() && id_obj.s.compare_to("perm-str-invalid") == 0);
				}
				else
				{
					assert(false);
				}
				Object* result  = acp_obj_map(parsed, "result");
				Object* outcome = acp_obj_map(result, "outcome");
				String decision = "";
				assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("cancelled") == 0);
				String option_id = "";
				assert(!acp_obj_string(outcome, "optionId", &option_id));
			}
		};
		event.destroy(mem);

		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-str-valid\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-571\",\"toolCall\":{\"toolCallId\":\"call-str-2\",\"title\":\"Read\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
			);
		assert(service.take_event(&event));
		assert(event.kind == AiEventKind.PERMISSION_REQUEST);
		assert(event.permission != null);
		assert(event.permission.rpc_id.is_string);
		assert(event.permission.rpc_id.text.compare_to("perm-str-valid") == 0);
		assert(service.respond_permission(event.permission.rpc_id, "allow-once", false));
		@pool()
		{
			Object*? parsed = json::parse(tmem, fake::fake_last_written(&transport), JsonFlavor.JSON);
			if (catch err = parsed)
			{
				assert(false);
			}
			else
			{
				Object*? id_opt = parsed.get("id");
				if (try id_obj = id_opt)
				{
					assert(id_obj.is_string() && id_obj.s.compare_to("perm-str-valid") == 0);
				}
				else
				{
					assert(false);
				}
				Object* result   = acp_obj_map(parsed, "result");
				Object* outcome  = acp_obj_map(result, "outcome");
				String decision  = "";
				String option_id = "";
				assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("selected") == 0);
				assert(acp_obj_string(outcome, "optionId", &option_id) && option_id.compare_to("allow-once") == 0);
			}
		};
		event.destroy(mem);
		assert(transport.written.len() == 1);
		service.cancel_acp();
		assert(service.needs_pump());
		fake::fake_clear_written(&transport);
		AiError restart_error = { };
		assert(service.restart_acp(&restart_error));
		assert(restart_error.kind == AiErrorKind.NONE);
		assert(service.acp_client().status == AcpStatus.STARTING);
		assert(service.acp_start_attempts == 1);
		assert(fake::fake_last_written(&transport).contains("initialize"));
		restart_error.destroy(mem);
		service.stop();
		assert(service.acp_client().status == AcpStatus.STOPPED);
		assert(!service.needs_pump());
		assert(service.pump(2000) == 0);
		service.destroy();
		assert(!service.initialized);
	};
}

fn void test_ai_service_acp_attached_empty_command_restart()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/test/workspace");
		assert(service.enabled());
		assert(service.runtime_config() != null);
		assert(service.runtime_config().agent_command.len == 0);
		assert(service.attach_acp(fake::fake_transport(&transport)));
		assert(service.acp_initialized && service.acp_client() != null);
		assert(service.acp_client().status == AcpStatus.STARTING);
		service.acp_client()
			.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
		AiEvent event = { };
		assert(service.take_event(&event));
		assert(event.kind == AiEventKind.INITIALIZED);
		event.destroy(mem);
		assert(service.acp_client().status == AcpStatus.READY);
		fake::fake_clear_written(&transport);
		AiError error = { };
		assert(service.restart_acp(&error));
		assert(error.kind == AiErrorKind.NONE);
		assert(service.acp_client().status == AcpStatus.STARTING);
		assert(service.acp_start_attempts == 1);
		assert(transport.written.len() == 1);
		assert(fake::fake_last_written(&transport).contains("initialize"));
		error.destroy(mem);
		service.stop();
		assert(service.acp_client().status == AcpStatus.STOPPED);
		assert(!service.needs_pump());
		service.destroy();
		assert(!service.initialized);
	};
}

fn void test_ai_service_start_acp_validation_and_process()
{
	@pool()
	{
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "yun-missing-agent-571", settings::SettingLayer.GLOBAL);
		AiService missing;
		missing.init(mem);
		defer missing.destroy();
		missing.apply_settings(&s, "/test/workspace");
		AiError error = { };
		assert(!missing.start_acp(&error));
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("not found"));
		assert(!missing.acp_initialized && missing.acp_client() == null);
		assert(missing.acp_start_attempts == 0);
		assert(missing.last_error() != null);
		assert(missing.last_error().kind == AiErrorKind.CONFIG);
		error.destroy(mem);
		missing.destroy();

		$if env::WIN32:
			test_support::skip("ACP service process test uses POSIX sh");
			return;
		$endif
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-service-acp");
		defer test_support::temp_dir_cleanup(&tmp);
		String script = "#!/bin/sh\n"
			"echo '{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}'\n"
			"while IFS= read -r line; do :; done\n";
		Path script_path = tmp.write_text(tmem, "fake_service_acp.sh", script);
		String command   = string::format(tmem, "sh \"%s\"", (String)script_path);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, command, settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, (String)tmp.path);
		assert(service.enabled());
		assert(!service.acp_initialized);
		assert(!service.needs_pump());
		assert(service.start_acp(&error));
		assert(error.kind == AiErrorKind.NONE);
		assert(service.acp_initialized);
		assert(service.acp_start_attempts == 1);
		assert(service.needs_pump());
		bool initialized = false;
		long started     = (long)(clock::now() / 1_000_000);
		while (!initialized)
		{
			long now = (long)(clock::now() / 1_000_000);
			(void)service.pump(now);
			AiEvent event = { };
			while (service.take_event(&event))
			{
				if (event.kind == AiEventKind.INITIALIZED) initialized = true;
				event.destroy(mem);
			}
			if (initialized) break;
			assert(now - started < 5000);
			thread::sleep_ms(5);
		}
		assert(service.acp_client().status == AcpStatus.READY);
		service.stop();
		assert(service.acp_client().status == AcpStatus.STOPPED);
		assert(!service.needs_pump());
		service.destroy();
		assert(!service.initialized);
	};
}
module yun::ai @test;

import std::os::env;
import yun::settings;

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
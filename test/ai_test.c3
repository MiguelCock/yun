module yun::ai @test;

import std::collections::list;
import std::io::path;
import std::core::mem::alloc;
import yun::test_support;

fn void test_ai_capabilities_limits_and_cancellation()
{
	@pool()
	{
		AiCapabilities full = ai_capabilities_full();
		assert(full.has(AiCapability.CHAT));
		assert(full.has(AiCapability.INLINE_COMPLETION));
		assert(full.has(AiCapability.TOOLS));
		assert(full.has(AiCapability.STREAMING));

		AiCapabilities agent = ai_capabilities_agent();
		assert(agent.chat && agent.tools && agent.streaming);
		assert(!agent.inline_completion);

		AiLimits limits = ai_default_limits();
		assert(limits.max_message_bytes == AI_DEFAULT_MAX_MESSAGE_BYTES);
		assert(limits.inbound_capacity == AI_DEFAULT_INBOUND_CAPACITY);
		assert(limits.event_capacity == AI_DEFAULT_EVENT_CAPACITY);
		assert(limits.max_pending_requests == AI_DEFAULT_MAX_PENDING_REQUESTS);
		assert(limits.max_pending_permissions == AI_DEFAULT_MAX_PENDING_PERMISSIONS);
		assert(limits.max_stderr_line_bytes == AI_DEFAULT_MAX_STDERR_LINE_BYTES);
		assert(limits.stderr_capacity == AI_STDERR_QUEUE_CAPACITY);
		assert(limits.request_timeout_ms == AI_DEFAULT_REQUEST_TIMEOUT_MS);
		assert(limits.acp_prompt_timeout_ms == AI_DEFAULT_ACP_PROMPT_TIMEOUT_MS);
		assert(limits.max_restart_failures == AI_DEFAULT_MAX_RESTART_FAILURES);

		AiCancellation cancellation;
		cancellation.init();
		long generation = cancellation.begin();
		assert(generation == 1);
		assert(cancellation.is_current(generation));
		assert(!cancellation.is_current(0));
		long cancelled = cancellation.cancel();
		assert(cancelled == 2);
		assert(!cancellation.is_current(generation));
		assert(cancellation.is_current(cancelled));

		AiRequestRef none = ai_request_none();
		assert(!none.active());
		AiRequestRef active = { .id = 4, .generation = 2 };
		assert(active.active());

		assert(ai_path_absolute("/workspace"));
		assert(ai_path_absolute("C:\\work"));
		assert(ai_path_absolute("C:/work"));
		assert(ai_path_absolute("\\\\server\\share"));
		assert(!ai_path_absolute(""));
		assert(!ai_path_absolute("relative/path"));
		assert(!ai_path_absolute("C:relative"));
	};
}

fn void test_ai_registry_defaults_and_lookup()
{
	@pool()
	{
		AiRegistry registry;
		registry.init(mem);
		defer registry.destroy();
		registry.register_defaults();
		AiCapabilities full  = ai_capabilities_full();
		AiCapabilities agent = ai_capabilities_agent();
		assert(registry.providers.len() == 4);
		assert(registry.models.len() == 0);
		assert(registry.agents.len() == 6);

		AiProviderInfo* anthropic = registry.find_provider("anthropic");
		assert(anthropic != null);
		if (anthropic)
		{
			assert(anthropic.kind == AiProviderKind.ANTHROPIC);
			assert(anthropic.secret_env.compare_to("ANTHROPIC_API_KEY") == 0);
			assert(anthropic.requires_secret);
			assert(anthropic.capabilities.chat);
			assert(anthropic.capabilities.inline_completion);
			assert(anthropic.default_endpoint.contains("anthropic.com"));
		}
		AiProviderInfo* openai = registry.find_provider("openai");
		assert(openai != null);
		if (openai)
		{
			assert(openai.secret_env.compare_to("OPENAI_API_KEY") == 0);
			assert(openai.capabilities.tools && openai.capabilities.streaming);
		}
		AiProviderInfo* gemini = registry.find_provider("gemini");
		assert(gemini != null);
		if (gemini) assert(gemini.secret_env.compare_to("GEMINI_API_KEY") == 0);
		AiProviderInfo* compatible = registry.find_provider("openai-compatible");
		assert(compatible != null);
		if (compatible)
		{
			assert(compatible.kind == AiProviderKind.OPENAI_COMPATIBLE);
			assert(!compatible.requires_secret);
			assert(compatible.default_endpoint.contains("127.0.0.1"));
		}

		AiAgentProfile* opencode = registry.find_agent("opencode");
		assert(opencode != null);
		if (opencode)
		{
			assert(opencode.command.compare_to("opencode acp") == 0);
			assert(opencode.capabilities.chat && opencode.capabilities.tools);
			assert(!opencode.capabilities.inline_completion);
			assert(opencode.configurable_command);
		}
		AiAgentProfile* copilot = registry.find_agent("copilot");
		assert(copilot != null);
		if (copilot) assert(copilot.command.compare_to("copilot --acp --stdio") == 0);
		AiAgentProfile* claude = registry.find_agent("claude");
		assert(claude != null);
		if (claude) assert(claude.command.compare_to("claude-agent-acp") == 0);
		AiAgentProfile* codex = registry.find_agent("codex");
		assert(codex != null);
		if (codex) assert(codex.command.compare_to("codex-acp") == 0);
		AiAgentProfile* gemini_agent = registry.find_agent("gemini");
		assert(gemini_agent != null);
		if (gemini_agent) assert(gemini_agent.command.compare_to("gemini --acp") == 0);
		AiAgentProfile* custom = registry.find_agent("custom");
		assert(custom != null);
		if (custom)
		{
			assert(custom.command.len == 0);
			assert(custom.configurable_command);
		}
		assert(registry.find_agent("missing") == null);
		assert(registry.find_provider("missing") == null);

		registry.add_provider(
			"test-provider",
			"Test Provider",
			AiProviderKind.OPENAI_COMPATIBLE,
			agent,
			"http://localhost:1",
			"TEST_API_KEY",
			"test-model",
			false
		);
		registry.add_model("test-provider", "test-model", "Test Model", full, 8192, 1024);
		registry.add_agent("test-agent", "Test Agent", "test-agent --acp", agent, true);
		AiModelInfo* model = registry.find_model("test-provider", "test-model");
		assert(model != null);
		if (model)
		{
			assert(model.context_window == 8192);
			assert(model.max_output_tokens == 1024);
			assert(model.capabilities.streaming);
		}
		assert(registry.find_model("test-provider", "missing") == null);
		assert(registry.find_agent("test-agent") != null);
		assert(!registry.agent_available("custom"));
	};
}

fn void test_ai_registry_commands_and_feature_detection()
{
	@pool()
	{
		AiRegistry registry;
		registry.init(mem);
		defer registry.destroy();
		registry.register_defaults();

		String output = "";
		assert(registry.resolve_agent_command("opencode", "", tmem, &output));
		assert(output.compare_to("opencode acp") == 0);
		String override = "";
		assert(registry.resolve_agent_command("opencode", "my-agent --stdio", tmem, &override));
		assert(override.compare_to("my-agent --stdio") == 0);
		String custom_command = "";
		assert(!registry.resolve_agent_command("custom", "", tmem, &custom_command));
		assert(custom_command.len == 0);
		assert(registry.resolve_agent_command("custom", "custom-acp", tmem, &custom_command));
		assert(custom_command.compare_to("custom-acp") == 0);
		registry.destroy();

		List{String} argv;
		argv.init(tmem);
		ai_split_command(tmem, "agent --stdio", &argv);
		assert(argv.len() == 2);
		assert(argv[0].compare_to("agent") == 0);
		assert(argv[1].compare_to("--stdio") == 0);
		argv.clear();
		ai_split_command(tmem, "  a\tb 'c d' \"e \\\"f\\\"\"  ", &argv);
		assert(argv.len() == 4);
		assert(argv[0].compare_to("a") == 0);
		assert(argv[1].compare_to("b") == 0);
		assert(argv[2].compare_to("c d") == 0);
		assert(argv[3].compare_to("e \"f\"") == 0);
		argv.free();

		String token = "";
		assert(ai_command_first_token(tmem, "sh -c 'echo hi'", &token));
		assert(token.compare_to("sh") == 0);
		assert(!ai_command_first_token(tmem, "   ", &token));

		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-path");
		defer test_support::temp_dir_cleanup(&tmp);
		Path fake_path   = tmp.write_text(tmem, "fake-acp-agent", "#!/bin/sh\n");
		String full_path = (String)fake_path;
		String found     = "";
		assert(ai_find_executable_in_path(tmem, "fake-acp-agent", (String)tmp.path, &found));
		assert(found.contains("fake-acp-agent"));
		assert(path::is_file((Path)found));
		String found_direct = "";
		assert(ai_find_executable_in_path(tmem, full_path, "", &found_direct));
		assert(found_direct.compare_to(full_path) == 0);
		String missing = "";
		assert(!ai_find_executable_in_path(tmem, "fake-acp-missing-546", (String)tmp.path, &missing));
		assert(missing.len == 0);
	};
}

fn void test_ai_messages_context_usage_error_cleanup()
{
	AiMessage message = ai_message_make(mem, AiRole.USER, "hello");
	message.name = "user-1".copy(mem);
	AiMessage copy = message.copy(mem);
	assert(copy.role == AiRole.USER);
	assert(copy.content.compare_to("hello") == 0);
	assert(copy.name.compare_to("user-1") == 0);
	message.destroy(mem);
	assert(copy.content.compare_to("hello") == 0);
	copy.destroy(mem);

	AiContextItem[2] items;
	items[0].init();
	items[1].init();
	items[0].kind = AiContextKind.FILE;
	items[0].path = "/workspace/a.c3".copy(mem);
	items[0].content = "fn void main() {}".copy(mem);
	items[1].kind = AiContextKind.SELECTION;
	items[1].path = "/workspace/a.c3".copy(mem);
	AiContextItem[] slice = items[0:2];
	ai_context_items_destroy(slice, mem);

	AiUsage usage;
	usage.init();
	usage.context_used = 10;
	usage.cost_currency = "USD".copy(mem);
	usage.destroy(mem);

	AiError error;
	error.init();
	error.set(mem, AiErrorKind.AUTH, -32000, false, "OPENAI_API_KEY=sk-secret-value failed");
	assert(error.kind == AiErrorKind.AUTH);
	assert(error.rpc_code == -32000);
	assert(!error.message.contains("sk-secret-value"));
	assert(error.message.contains("[REDACTED]"));
	error.destroy(mem);
	assert(error.message.len == 0);

	AiSettings settings;
	settings.init();
	settings.enabled = true;
	settings.agent_id = "opencode".copy(mem);
	settings.agent_command = "opencode acp".copy(mem);
	settings.workspace_root = "/workspace".copy(mem);
	settings.destroy(mem);
	assert(!settings.enabled);
	assert(settings.agent_id.len == 0);

	AiStoredSession session;
	session.init();
	session.id = "sess-1".copy(mem);
	session.agent_id = "opencode".copy(mem);
	session.workspace_root = "/workspace".copy(mem);
	session.destroy(mem);
	assert(session.id.len == 0);
}

fn void test_ai_redaction_patterns()
{
	@pool()
	{
		String redacted = ai_redact_text(tmem, "key sk-abc123 and Bearer tok_456 and OPENAI_API_KEY=supersecret end");
		assert(!redacted.contains("sk-abc123"));
		assert(!redacted.contains("tok_456"));
		assert(!redacted.contains("supersecret"));
		assert(redacted.contains("[REDACTED]"));
		assert(redacted.contains("and"));
		assert(redacted.contains("end"));

		String[] secrets = { "topsecret", "hunter2" };
		String explicit  = ai_redact_with_secrets(tmem, "run topsecret / hunter2 ok", secrets);
		assert(!explicit.contains("topsecret"));
		assert(!explicit.contains("hunter2"));
		assert(explicit.contains("run"));
		assert(explicit.contains("ok"));

		String header = ai_redact_text(tmem, "Authorization: Bearer abc123\nnext line");
		assert(!header.contains("abc123"));
		assert(header.contains("next line"));

		String json_like = ai_redact_text(tmem, "{\"api_key\":\"secretval\",\"x\":1}");
		assert(!json_like.contains("secretval"));
		assert(json_like.contains("\"x\":1"));

		String query = ai_redact_text(tmem, "https://example.test/?api_key=abc123&x=1");
		assert(!query.contains("abc123"));
		assert(query.contains("&x=1"));

		String normal = "hello world path/to/file password_policy";
		assert(ai_redact_text(tmem, normal).compare_to(normal) == 0);
		assert(ai_redact_text(tmem, "").len == 0);
		String utf8 = ai_redact_text(tmem, "héllo 😀 sk-secret123 tail");
		assert(utf8.contains("héllo 😀"));
		assert(utf8.contains("tail"));
		assert(!utf8.contains("secret123"));

		String gh = ai_redact_text(tmem, "ghp_abcdefghij and github_pat_123456");
		assert(!gh.contains("ghp_abcdefghij"));
		assert(!gh.contains("github_pat_123456"));
	};
}

fn void test_ai_redaction_hyphenated_keys()
{
	@pool()
	{
		String redacted = ai_redact_text(
			tmem,
			"X-Api-Key: secret-one\napi-key=secret-two\nX-Auth-Token: secret-three\nhttps://example.test/?api-key=secret-four&ok=1"
		);
		assert(!redacted.contains("secret-one"));
		assert(!redacted.contains("secret-two"));
		assert(!redacted.contains("secret-three"));
		assert(!redacted.contains("secret-four"));
		assert(redacted.contains("[REDACTED]"));
		assert(redacted.contains("&ok=1"));

		String json = ai_redact_text(tmem, "{\"X-Api-Key\":\"jsonsecret-one\",\"api-key\":\"jsonsecret-two\"}");
		assert(!json.contains("jsonsecret-one"));
		assert(!json.contains("jsonsecret-two"));
		assert(json.contains("[REDACTED]"));

		String normal = "content-type: text/plain";
		assert(ai_redact_text(tmem, normal).compare_to(normal) == 0);
	};
}
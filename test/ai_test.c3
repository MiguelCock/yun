module yun::ai @test;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::encoding::json;
import std::io::path;
import std::core::mem::alloc;
import std::time::clock;
import std::thread;
import yun::ai::fake;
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

fn void test_ai_event_queue_bounded_and_cleanup()
{
	AiEventQueue queue;
	queue.init(mem, 2);
	AiEvent first = ai_event_make(AiEventKind.TEXT_DELTA);
	first.text = "one".copy(mem);
	assert(queue.push(first));
	AiEvent second = ai_event_make(AiEventKind.THOUGHT_DELTA);
	second.text = "two".copy(mem);
	assert(queue.push(second));
	AiEvent third = ai_event_make(AiEventKind.TEXT_DELTA);
	third.text = "three".copy(mem);
	assert(!queue.push(third));
	assert(queue.dropped == 1);
	assert(queue.len() == 2);

	AiEvent out;
	assert(queue.pop(&out));
	assert(out.kind == AiEventKind.TEXT_DELTA);
	assert(out.text.compare_to("one") == 0);
	out.destroy(mem);
	assert(queue.pop(&out));
	assert(out.kind == AiEventKind.THOUGHT_DELTA);
	assert(out.text.compare_to("two") == 0);
	out.destroy(mem);
	assert(!queue.pop(&out));

	AiEvent fourth = ai_event_make(AiEventKind.TEXT_DELTA);
	fourth.text = "four".copy(mem);
	assert(queue.push(fourth));
	AiEvent fifth = ai_event_make(AiEventKind.THOUGHT_DELTA);
	fifth.text = "five".copy(mem);
	assert(queue.push(fifth));
	AiEvent terminal = ai_event_make(AiEventKind.ERROR);
	terminal.error.set(mem, AiErrorKind.LIMIT, 0, false, "queue terminal");
	assert(queue.push(terminal));
	assert(queue.dropped == 2);
	assert(queue.len() == 2);
	assert(queue.pop(&out));
	assert(out.kind == AiEventKind.THOUGHT_DELTA);
	assert(out.text.compare_to("five") == 0);
	out.destroy(mem);
	assert(queue.pop(&out));
	assert(out.kind == AiEventKind.ERROR);
	assert(out.error.kind == AiErrorKind.LIMIT);
	assert(out.error.message.compare_to("queue terminal") == 0);
	out.destroy(mem);
	assert(!queue.pop(&out));
	queue.destroy();
}

fn void test_ai_acp_frame_roundtrip_and_errors()
{
	@pool()
	{
		String? encoded = acp_frame_encode(tmem, "{\"a\":1}", 100);
		if (catch err = encoded)
		{
			assert(false);
		}
		else
		{
			String frame = encoded;
			assert(frame.compare_to("{\"a\":1}\n") == 0);
			AcpFrame parsed = acp_frame_next(frame.ptr[0:frame.len], 100);
			assert(parsed.status == AcpFrameStatus.OK);
			assert(parsed.body.compare_to("{\"a\":1}") == 0);
			assert(parsed.consumed == frame.len);
			AcpFrame crlf = acp_frame_next("{\"a\":1}\r\n".ptr[0:9], 100);
			assert(crlf.status == AcpFrameStatus.OK);
			assert(crlf.body.compare_to("{\"a\":1}") == 0);
			assert(crlf.consumed == 9);
		}

		String two     = "{\"a\":1}\n{\"b\":2}\n";
		AcpFrame first = acp_frame_next(two.ptr[0:two.len], 100);
		assert(first.status == AcpFrameStatus.OK);
		assert(first.consumed == 8);
		AcpFrame second = acp_frame_next(two.ptr[first.consumed:two.len - first.consumed], 100);
		assert(second.status == AcpFrameStatus.OK);
		assert(second.body.compare_to("{\"b\":2}") == 0);
		assert(second.consumed == 8);

		AcpFrame partial = acp_frame_next("{\"a\"".ptr[0:4], 100);
		assert(partial.status == AcpFrameStatus.NEED_MORE);
		assert(partial.consumed == 0);

		AcpFrame empty = acp_frame_next("\n".ptr[0:1], 100);
		assert(empty.status == AcpFrameStatus.MALFORMED);
		assert(empty.consumed == 1);

		char[3] bad      = { '{', (char)0xC3, '\n' };
		AcpFrame invalid = acp_frame_next(bad[0:3], 100);
		assert(invalid.status == AcpFrameStatus.MALFORMED);
		assert(invalid.consumed == 3);

		char[4] overlong        = { (char)0xC0, (char)0xAF, '\n', 0 };
		AcpFrame overlong_frame = acp_frame_next(overlong[0:3], 100);
		assert(overlong_frame.status == AcpFrameStatus.MALFORMED);

		AcpFrame too_long = acp_frame_next("12345\n".ptr[0:6], 4);
		assert(too_long.status == AcpFrameStatus.TOO_LARGE);
		assert(too_long.consumed == 6);
		AcpFrame too_long_partial = acp_frame_next("123456789".ptr[0:9], 4);
		assert(too_long_partial.status == AcpFrameStatus.TOO_LARGE);
		assert(too_long_partial.consumed == 0);
		assert(acp_discard_until_newline("abc\ndef".ptr[0:7]) == 4);
		assert(acp_discard_until_newline("abcdef".ptr[0:6]) == 0);

		assert(acp_valid_utf8("héllo 😀".ptr[0:"héllo 😀".len]));
		assert(!acp_valid_utf8(bad[0:2]));
		char[3] surrogate = { (char)0xED, (char)0xA0, (char)0x80 };
		assert(!acp_valid_utf8(surrogate[0:3]));
		char[4] too_high = { (char)0xF4, (char)0x90, (char)0x80, (char)0x80 };
		assert(!acp_valid_utf8(too_high[0:4]));

		String? too_big      = acp_frame_encode(tmem, "{\"a\":1}", 3);
		bool too_big_faulted = false;
		if (catch err = too_big) too_big_faulted = true;
		assert(too_big_faulted);
		String? newline      = acp_frame_encode(tmem, "a\nb", 100);
		bool newline_faulted = false;
		if (catch err = newline) newline_faulted = true;
		assert(newline_faulted);
	};
}

fn void test_ai_acp_protocol_builders()
{
	@pool()
	{
		Object* init = acp_initialize_params(tmem);
		assert(init.is_map());
		long version = 0;
		assert(acp_obj_long(init, "protocolVersion", &version));
		assert(version == ACP_PROTOCOL_VERSION);
		Object* caps = acp_obj_map(init, "clientCapabilities");
		assert(caps != null);
		bool flag = true;
		assert(acp_obj_bool(caps, "terminal", &flag));
		assert(!flag);
		Object* fs = acp_obj_map(caps, "fs");
		assert(fs != null);
		bool read_flag  = true;
		bool write_flag = true;
		assert(acp_obj_bool(fs, "readTextFile", &read_flag));
		assert(acp_obj_bool(fs, "writeTextFile", &write_flag));
		assert(!read_flag && !write_flag);
		Object* info = acp_obj_map(init, "clientInfo");
		assert(info != null);
		String client_name    = "";
		String client_version = "";
		assert(acp_obj_string(info, "name", &client_name));
		assert(client_name.compare_to("Yun") == 0);
		assert(acp_obj_string(info, "version", &client_version));
		assert(client_version.len > 0);

		Object* new_params = acp_new_session_params(tmem, "/workspace");
		String cwd         = "";
		assert(acp_obj_string(new_params, "cwd", &cwd));
		assert(cwd.compare_to("/workspace") == 0);
		Object* mcp = acp_obj_array(new_params, "mcpServers");
		assert(mcp != null && mcp.get_len() == 0);

		Object* load_params = acp_load_session_params(tmem, "sess-9", "/workspace");
		String session_id   = "";
		assert(acp_obj_string(load_params, "sessionId", &session_id));
		assert(session_id.compare_to("sess-9") == 0);
		assert(acp_obj_string(load_params, "cwd", &cwd));
		assert(cwd.compare_to("/workspace") == 0);
		Object* load_mcp = acp_obj_array(load_params, "mcpServers");
		assert(load_mcp != null && load_mcp.get_len() == 0);

		Object* cancel_params = acp_cancel_params(tmem, "sess-9");
		assert(acp_obj_string(cancel_params, "sessionId", &session_id));
		assert(session_id.compare_to("sess-9") == 0);

		AiContextItem[4] context;
		context[0].init();
		context[1].init();
		context[2].init();
		context[3].init();
		context[0].kind = AiContextKind.FILE;
		context[0].path = "/workspace/a b.c3";
		context[0].content = "file body";
		context[1].kind = AiContextKind.SELECTION;
		context[1].path = "/workspace/a b.c3";
		context[1].content = "selected";
		context[2].kind = AiContextKind.DIAGNOSTICS;
		context[2].content = "diag text";
		context[3].kind = AiContextKind.FILE;
		context[3].path = "/workspace/empty.c3";

		AcpAgentCapabilities agent_caps;
		agent_caps.init();
		agent_caps.prompt_embedded_context = true;
		Object* embedded = acp_prompt_params(tmem, "sess-9", "hello", context[0:2], &agent_caps);
		assert(acp_obj_string(embedded, "sessionId", &session_id));
		Object* prompt = acp_obj_array(embedded, "prompt");
		assert(prompt != null && prompt.get_len() == 3);
		Object* block0 = prompt.get_at(0);
		String type    = "";
		String text    = "";
		assert(acp_obj_string(block0, "type", &type) && type.compare_to("text") == 0);
		assert(acp_obj_string(block0, "text", &text) && text.compare_to("hello") == 0);
		Object* block1 = prompt.get_at(1);
		assert(acp_obj_string(block1, "type", &type) && type.compare_to("resource") == 0);
		Object* resource = acp_obj_map(block1, "resource");
		assert(resource != null);
		String uri = "";
		assert(acp_obj_string(resource, "uri", &uri));
		assert(uri.contains("file:///workspace/a%20b.c3"));
		assert(acp_obj_string(resource, "text", &text) && text.compare_to("file body") == 0);
		Object* block2 = prompt.get_at(2);
		assert(acp_obj_string(block2, "type", &type) && type.compare_to("text") == 0);
		assert(acp_obj_string(block2, "text", &text) && text.compare_to("selected") == 0);

		agent_caps.prompt_embedded_context = false;
		Object* linked        = acp_prompt_params(tmem, "sess-9", "hello", context[0:4], &agent_caps);
		Object* linked_prompt = acp_obj_array(linked, "prompt");
		assert(linked_prompt != null && linked_prompt.get_len() == 5);
		Object* link_block = linked_prompt.get_at(1);
		assert(acp_obj_string(link_block, "type", &type) && type.compare_to("resource_link") == 0);
		assert(acp_obj_string(link_block, "uri", &uri));
		assert(uri.contains("%20"));
		String name = "";
		assert(acp_obj_string(link_block, "name", &name) && name.compare_to("a b.c3") == 0);
		assert(acp_obj_string(link_block, "uri", &uri));

		Object* selection_block = linked_prompt.get_at(2);
		assert(acp_obj_string(selection_block, "type", &type) && type.compare_to("text") == 0);
		assert(acp_obj_string(selection_block, "text", &text) && text.compare_to("selected") == 0);
		Object* diag_block = linked_prompt.get_at(3);
		assert(acp_obj_string(diag_block, "type", &type) && type.compare_to("text") == 0);
		assert(acp_obj_string(diag_block, "text", &text) && text.compare_to("diag text") == 0);
		Object* empty_link = linked_prompt.get_at(4);
		assert(acp_obj_string(empty_link, "type", &type) && type.compare_to("resource_link") == 0);
		assert(acp_obj_string(empty_link, "name", &name) && name.compare_to("empty.c3") == 0);

		AiContextItem[] no_context = { };
		Object* text_only          = acp_prompt_params(tmem, "sess-9", "text", no_context, null);
		Object* text_prompt        = acp_obj_array(text_only, "prompt");
		assert(text_prompt != null && text_prompt.get_len() == 1);
		agent_caps.destroy(tmem);

		String marshal_init = json::marshal(tmem, acp_initialize_params(tmem), JsonIndent.NONE);
		assert(marshal_init.contains("\"protocolVersion\":1"));
	};
}

fn void test_ai_acp_initialize_caps_parse()
{
	@pool()
	{
		Object*? parsed = json::parse(
			tmem,
			"{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true,\"promptCapabilities\":{\"image\":true,\"audio\":true,\"embeddedContext\":true},\"mcpCapabilities\":{\"http\":true,\"sse\":true},\"sessionCapabilities\":{\"resume\":{},\"close\":{},\"list\":{},\"delete\":{}}},\"agentInfo\":{\"name\":\"fake-agent\",\"title\":\"Fake Agent\",\"version\":\"1.2.3\"},\"authMethods\":[{\"id\":\"api\"}]}",
			JsonFlavor.JSON
		);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			AcpAgentCapabilities caps;
			caps.init();
			assert(acp_parse_initialize_result(tmem, parsed, &caps));
			assert(caps.protocol_version == 1);
			assert(caps.load_session);
			assert(caps.prompt_image && caps.prompt_audio && caps.prompt_embedded_context);
			assert(caps.mcp_http && caps.mcp_sse);
			assert(caps.session_resume && caps.session_close && caps.session_list && caps.session_delete);
			assert(caps.agent_name.compare_to("fake-agent") == 0);
			assert(caps.agent_title.compare_to("Fake Agent") == 0);
			assert(caps.agent_version.compare_to("1.2.3") == 0);
			assert(caps.auth_method_count == 1);
			assert(caps.has_auth_methods);
			caps.destroy(tmem);
		}

		Object*? empty = json::parse(tmem, "{}", JsonFlavor.JSON);
		if (try empty_obj = empty)
		{
			AcpAgentCapabilities caps;
			caps.init();
			assert(!acp_parse_initialize_result(tmem, empty_obj, &caps));
			caps.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? v2 = json::parse(tmem, "{\"protocolVersion\":2}", JsonFlavor.JSON);
		if (try v2_obj = v2)
		{
			AcpAgentCapabilities caps;
			caps.init();
			assert(acp_parse_initialize_result(tmem, v2_obj, &caps));
			assert(caps.protocol_version == 2);
			assert(!caps.load_session);
			caps.destroy(tmem);
		}
		else
		{
			assert(false);
		}
	};
}

fn void test_ai_acp_permission_parse()
{
	@pool()
	{
		Object*? parsed = json::parse(
			tmem,
			"{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-1\",\"title\":\"Run tests\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"cargo test\"},\"locations\":[{\"path\":\"/workspace/src/lib.rs\",\"line\":12}],\"content\":[{\"type\":\"diff\",\"path\":\"/workspace/src/lib.rs\",\"oldText\":\"old\",\"newText\":\"new\"}]},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"reject-once\",\"name\":\"Reject\",\"kind\":\"reject_once\"}]}",
			JsonFlavor.JSON
		);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			AcpPermissionRequest*? permission_opt = acp_permission_parse(tmem, acp_rpc_id_number(7), parsed);
			if (catch permission_err = permission_opt)
			{
				assert(false);
			}
			else
			{
				AcpPermissionRequest* request = permission_opt;
				assert(request.rpc_id.number == 7);
				assert(!request.rpc_id.is_string);
				assert(request.session_id.compare_to("sess-1") == 0);
				assert(request.tool_call_id.compare_to("call-1") == 0);
				assert(request.title.compare_to("Run tests") == 0);
				assert(request.kind.compare_to("execute") == 0);
				assert(request.path.compare_to("/workspace/src/lib.rs") == 0);
				assert(request.command.compare_to("cargo test") == 0);
				assert(request.classification == AcpPermissionKind.EXECUTE_COMMAND);
				assert(request.has_diff);
				assert(request.diff_path.compare_to("/workspace/src/lib.rs") == 0);
				assert(request.diff_old_text.compare_to("old") == 0);
				assert(request.diff_new_text.compare_to("new") == 0);
				assert(request.locations.len() == 1);
				assert(request.locations[0].line == 12);
				assert(request.options.len() == 2);
				assert(request.options[0].option_id.compare_to("allow-once") == 0);
				assert(request.options[0].kind == AcpPermissionOptionKind.ALLOW_ONCE);
				assert(request.options[1].kind == AcpPermissionOptionKind.REJECT_ONCE);
				acp_permission_destroy(request);
			}
		}

		Object*? write_req = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"toolCall\":{\"toolCallId\":\"c2\",\"title\":\"Write file\",\"rawInput\":{\"path\":\"/workspace/a.c3\"}},\"options\":[]}",
			JsonFlavor.JSON
		);
		if (try write_obj = write_req)
		{
			AcpPermissionRequest*? write_opt = acp_permission_parse(tmem, acp_rpc_id_number(8), write_obj);
			if (catch err = write_opt)
			{
				assert(false);
			}
			else
			{
				AcpPermissionRequest* request = write_opt;
				assert(request.classification == AcpPermissionKind.WRITE_FILE);
				assert(request.path.compare_to("/workspace/a.c3") == 0);
				acp_permission_destroy(request);
			}
		}
		else
		{
			assert(false);
		}

		Object*? malformed = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"toolCall\":{\"title\":\"No id\"},\"options\":[]}",
			JsonFlavor.JSON
		);
		if (try malformed_obj = malformed)
		{
			AcpPermissionRequest*? malformed_opt = acp_permission_parse(tmem, acp_rpc_id_number(9), malformed_obj);
			bool faulted                         = false;
			if (catch err = malformed_opt) faulted = true;
			assert(faulted);
		}
		else
		{
			assert(false);
		}

		Object*? no_options = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"toolCall\":{\"toolCallId\":\"c3\"}}",
			JsonFlavor.JSON
		);
		if (try no_options_obj = no_options)
		{
			AcpPermissionRequest*? no_options_opt = acp_permission_parse(tmem, acp_rpc_id_number(10), no_options_obj);
			bool faulted                          = false;
			if (catch err = no_options_opt) faulted = true;
			assert(faulted);
		}
		else
		{
			assert(false);
		}

		Object* id_obj     = object::new_string(tmem, "req-abc");
		AcpRpcId string_id = acp_rpc_id_number(0);
		assert(acp_rpc_id_parse(tmem, id_obj, &string_id));
		assert(string_id.is_string && string_id.text.compare_to("req-abc") == 0);
		AcpRpcId same = acp_rpc_id_number(0);
		same.is_string = true;
		same.text = "req-abc".copy(tmem);
		assert(acp_rpc_id_equals(string_id, same));
		same.clear(tmem);
		string_id.clear(tmem);
	};
}

fn void test_ai_acp_session_update_parse()
{
	@pool()
	{
		Object*? text_parsed = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"hello\"}}}",
			JsonFlavor.JSON
		);
		if (catch err = text_parsed)
		{
			assert(false);
		}
		else
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, text_parsed, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.TEXT_DELTA);
			assert(event.session_id.compare_to("s1") == 0);
			assert(event.text.compare_to("hello") == 0);
			event.destroy(tmem);
		}

		Object*? thought = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"agent_thought_chunk\",\"content\":{\"type\":\"text\",\"text\":\"thinking\"}}}",
			JsonFlavor.JSON
		);
		if (try thought_obj = thought)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, thought_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.THOUGHT_DELTA);
			assert(event.text.compare_to("thinking") == 0);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? user = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"user_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"question\"}}}",
			JsonFlavor.JSON
		);
		if (try user_obj = user)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, user_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.USER_DELTA);
			assert(event.text.compare_to("question") == 0);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? image = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"image\",\"mimeType\":\"image/png\",\"data\":\"AAAA\"}}}",
			JsonFlavor.JSON
		);
		if (try image_obj = image)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, image_obj, &event) == AcpUpdateStatus.IGNORED);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? unknown = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"config_option_update\"}}",
			JsonFlavor.JSON
		);
		if (try unknown_obj = unknown)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, unknown_obj, &event) == AcpUpdateStatus.IGNORED);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? tool = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-1\",\"title\":\"Run tests\",\"kind\":\"execute\",\"status\":\"pending\",\"rawInput\":{\"command\":\"cargo test\"},\"locations\":[{\"path\":\"/workspace/src/lib.rs\"}]}}",
			JsonFlavor.JSON
		);
		if (try tool_obj = tool)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, tool_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.TOOL_CALL);
			assert(event.tool_call_id.compare_to("call-1") == 0);
			assert(event.tool_title.compare_to("Run tests") == 0);
			assert(event.tool_kind.compare_to("execute") == 0);
			assert(event.tool_status.compare_to("pending") == 0);
			assert(event.path.compare_to("/workspace/src/lib.rs") == 0);
			assert(event.command.compare_to("cargo test") == 0);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? tool_update = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"tool_call_update\",\"toolCallId\":\"call-1\",\"status\":\"completed\",\"content\":[{\"type\":\"content\",\"content\":{\"type\":\"text\",\"text\":\"done\"}}]}}",
			JsonFlavor.JSON
		);
		if (try tool_update_obj = tool_update)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, tool_update_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.TOOL_CALL_UPDATE);
			assert(event.tool_status.compare_to("completed") == 0);
			assert(event.text.compare_to("done") == 0);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? plan = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"plan\",\"entries\":[{\"content\":\"Check\",\"priority\":\"high\",\"status\":\"pending\"},{\"content\":\"Finish\",\"priority\":\"low\",\"status\":\"completed\"}]}}",
			JsonFlavor.JSON
		);
		if (try plan_obj = plan)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, plan_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.PLAN);
			assert(event.text.contains("[pending] Check"));
			assert(event.text.contains("[completed] Finish"));
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? usage = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"usage_update\",\"used\":53000,\"size\":200000,\"cost\":{\"amount\":0.045,\"currency\":\"USD\"}}}",
			JsonFlavor.JSON
		);
		if (try usage_obj = usage)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, usage_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.USAGE);
			assert(event.has_usage);
			assert(event.usage.context_used == 53000);
			assert(event.usage.context_size == 200000);
			assert(event.usage.cost_amount > 0.044 && event.usage.cost_amount < 0.046);
			assert(event.usage.cost_currency.compare_to("USD") == 0);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? bad_session = json::parse(
			tmem,
			"{\"update\":{\"sessionUpdate\":\"agent_message_chunk\"}}",
			JsonFlavor.JSON
		);
		if (try bad_session_obj = bad_session)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, bad_session_obj, &event) == AcpUpdateStatus.MALFORMED);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? bad_tool = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"title\":\"missing id\"}}",
			JsonFlavor.JSON
		);
		if (try bad_tool_obj = bad_tool)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, bad_tool_obj, &event) == AcpUpdateStatus.MALFORMED);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? bad_usage = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"usage_update\",\"used\":10}}",
			JsonFlavor.JSON
		);
		if (try bad_usage_obj = bad_usage)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, bad_usage_obj, &event) == AcpUpdateStatus.MALFORMED);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}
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

fn void test_ai_acp_update_redaction_and_diff_capture()
{
	@pool()
	{
		Object*? text_parsed = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"token OPENAI_API_KEY=supersecret111\"}}}",
			JsonFlavor.JSON
		);
		if (catch err = text_parsed)
		{
			assert(false);
		}
		else
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, text_parsed, &event) == AcpUpdateStatus.OK);
			assert(!event.text.contains("supersecret111"));
			assert(event.text.contains("[REDACTED]"));
			event.destroy(tmem);
		}

		Object*? tool_parsed = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"tool_call_update\",\"toolCallId\":\"call-1\",\"title\":\"Run sk-title111\",\"kind\":\"execute\",\"status\":\"completed\",\"rawInput\":{\"command\":\"echo sk-command222\"},\"locations\":[{\"path\":\"/workspace/sk-path333\"}],\"content\":[{\"type\":\"diff\",\"path\":\"/workspace/sk-diff444\",\"oldText\":\"OLD sk-old555\",\"newText\":\"NEW OPENAI_API_KEY=new666\"},{\"type\":\"content\",\"content\":{\"type\":\"text\",\"text\":\"result sk-result777\"}}]}}",
			JsonFlavor.JSON
		);
		if (catch err = tool_parsed)
		{
			assert(false);
		}
		else
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, tool_parsed, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.TOOL_CALL_UPDATE);
			assert(!event.tool_title.contains("sk-title111"));
			assert(event.tool_title.contains("[REDACTED]"));
			assert(!event.path.contains("sk-path333"));
			assert(event.path.contains("[REDACTED]"));
			assert(!event.command.contains("sk-command222"));
			assert(event.command.contains("[REDACTED]"));
			assert(!event.text.contains("sk-result777"));
			assert(event.text.contains("[REDACTED]"));
			assert(event.has_diff);
			assert(!event.diff_path.contains("sk-diff444"));
			assert(event.diff_path.contains("[REDACTED]"));
			assert(!event.diff_old_text.contains("sk-old555"));
			assert(event.diff_old_text.contains("[REDACTED]"));
			assert(!event.diff_new_text.contains("new666"));
			assert(event.diff_new_text.contains("[REDACTED]"));
			event.destroy(tmem);
		}

		Object*? plan_parsed = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"plan\",\"entries\":[{\"content\":\"Use sk-plan888\",\"priority\":\"high\",\"status\":\"pending\"}]}}",
			JsonFlavor.JSON
		);
		if (try plan_obj = plan_parsed)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, plan_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.PLAN);
			assert(!event.text.contains("sk-plan888"));
			assert(event.text.contains("[REDACTED]"));
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}
	};
}

fn void test_ai_acp_permission_parse_redacts_display_fields()
{
	@pool()
	{
		Object*? parsed = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"toolCall\":{\"toolCallId\":\"call-1\",\"title\":\"Run sk-ptitle111\",\"kind\":\"execute\",\"name\":\"tool sk-pname222\",\"rawInput\":{\"command\":\"echo sk-pcommand333\"},\"locations\":[{\"path\":\"/workspace/sk-ppath444\"}],\"content\":[{\"type\":\"diff\",\"path\":\"/workspace/sk-pdiff555\",\"oldText\":\"OLD sk-pold666\",\"newText\":\"NEW OPENAI_API_KEY=pnew777\"}]},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow sk-poption888\",\"kind\":\"allow_once\"}]}",
			JsonFlavor.JSON
		);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			AcpPermissionRequest*? permission_opt = acp_permission_parse(tmem, acp_rpc_id_number(7), parsed);
			if (catch permission_err = permission_opt)
			{
				assert(false);
			}
			else
			{
				AcpPermissionRequest* request = permission_opt;
				assert(request.classification == AcpPermissionKind.EXECUTE_COMMAND);
				assert(!request.title.contains("sk-ptitle111"));
				assert(request.title.contains("[REDACTED]"));
				assert(!request.tool_name.contains("sk-pname222"));
				assert(request.tool_name.contains("[REDACTED]"));
				assert(!request.command.contains("sk-pcommand333"));
				assert(request.command.contains("[REDACTED]"));
				assert(!request.path.contains("sk-ppath444"));
				assert(request.path.contains("[REDACTED]"));
				assert(!request.diff_path.contains("sk-pdiff555"));
				assert(request.diff_path.contains("[REDACTED]"));
				assert(!request.diff_old_text.contains("sk-pold666"));
				assert(request.diff_old_text.contains("[REDACTED]"));
				assert(!request.diff_new_text.contains("pnew777"));
				assert(request.diff_new_text.contains("[REDACTED]"));
				assert(request.locations.len() == 1);
				assert(!request.locations[0].path.contains("sk-ppath444"));
				assert(request.options.len() == 1);
				assert(request.options[0].option_id.compare_to("allow-once") == 0);
				assert(!request.options[0].name.contains("sk-poption888"));
				assert(request.options[0].name.contains("[REDACTED]"));
				acp_permission_destroy(request);
			}
		}
	};
}

fn void test_ai_event_queue_terminal_overflow_stays_bounded_and_frees_evicted()
{
	@pool()
	{
		TrackingAllocator tracker;
		tracker.init(mem);
		defer tracker.free();
		Allocator tracked = &tracker;
		{
			AiEventQueue queue;
			queue.init(tracked, 1);
			assert(queue.capacity == 1);
			AiEvent first = ai_event_make(AiEventKind.ERROR);
			first.request_id = 1;
			first.error.set(tracked, AiErrorKind.LIMIT, 0, false, "first terminal");
			assert(queue.push(first));
			assert(queue.len() == 1);
			assert(queue.dropped == 0);
			AiEvent second = ai_event_make(AiEventKind.PROMPT_DONE);
			second.request_id = 2;
			second.stop_reason = "stop".copy(tracked);
			assert(queue.push(second));
			assert(queue.len() == 1);
			assert(queue.dropped == 1);
			AiEvent out = { };
			assert(queue.pop(&out));
			assert(out.kind == AiEventKind.PROMPT_DONE);
			assert(out.request_id == 2);
			assert(out.stop_reason.compare_to("stop") == 0);
			out.destroy(tracked);
			assert(!queue.pop(&out));
			assert(queue.len() == 0);

			AiEvent third = ai_event_make(AiEventKind.ERROR);
			third.request_id = 3;
			third.error.set(tracked, AiErrorKind.RPC, 0, true, "third terminal");
			assert(queue.push(third));
			AiEvent fourth = ai_event_make(AiEventKind.ERROR);
			fourth.request_id = 4;
			fourth.error.set(tracked, AiErrorKind.LIMIT, 0, false, "newest terminal");
			assert(queue.push(fourth));
			assert(queue.len() == 1);
			assert(queue.dropped == 2);
			assert(queue.pop(&out));
			assert(out.kind == AiEventKind.ERROR);
			assert(out.request_id == 4);
			assert(out.error.message.compare_to("newest terminal") == 0);
			out.destroy(tracked);
			assert(!queue.pop(&out));
			queue.destroy();
		}
		{
			AiEventQueue queue;
			queue.init(tracked, 3);
			for (int i = 0; i < 3; i++)
			{
				AiEvent event = ai_event_make(AiEventKind.ERROR);
				event.request_id = (long)(10 + i);
				String message = string::format(tracked, "terminal %d", i);
				event.error.set(tracked, AiErrorKind.LIMIT, 0, false, message);
				message.free(tracked);
				assert(queue.push(event));
			}
			assert(queue.len() == 3);
			assert(queue.dropped == 0);
			AiEvent fourth = ai_event_make(AiEventKind.ERROR);
			fourth.request_id = 13;
			fourth.error.set(tracked, AiErrorKind.LIMIT, 0, false, "terminal 3");
			assert(queue.push(fourth));
			assert(queue.len() == 3);
			assert(queue.dropped == 1);
			AiEvent done = ai_event_make(AiEventKind.PROMPT_DONE);
			done.request_id = 14;
			assert(queue.push(done));
			assert(queue.len() == 3);
			assert(queue.dropped == 2);
			AiEvent out = { };
			assert(queue.pop(&out));
			assert(out.kind == AiEventKind.ERROR && out.request_id == 12);
			assert(out.error.message.compare_to("terminal 2") == 0);
			out.destroy(tracked);
			assert(queue.pop(&out));
			assert(out.kind == AiEventKind.ERROR && out.request_id == 13);
			assert(out.error.message.compare_to("terminal 3") == 0);
			out.destroy(tracked);
			assert(queue.pop(&out));
			assert(out.kind == AiEventKind.PROMPT_DONE && out.request_id == 14);
			out.destroy(tracked);
			assert(!queue.pop(&out));
			queue.destroy();
		}
		assert(tracker.allocation_count() == 0);
	};
}
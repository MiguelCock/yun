module yun::ai @test;

import std::collections::object;
import std::core::mem;
import std::core::dstring;
import std::encoding::json;
import yun::ai::fake;

fn void test_ai_acp_config_options_commands_and_set_option()
{
	FakeTransport ft;
	fake::fake_init(&ft, mem);
	AcpClient client;
	client.init(mem, "fake-agent", "/workspace");
	assert(client.attach(fake::fake_transport(&ft)));
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
	);
	AiEvent event;
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.INITIALIZED);
	event.destroy(client.allocator);
	fake::fake_clear_written(&ft);

	AiRequestRef session_ref = client.create_session();
	assert(session_ref.active());
	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-opt\",\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"description\":\"Select model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"opencode-go/deepseek-v4.1-flash\",\"options\":[{\"value\":\"opencode-go/deepseek-v4.1-flash\",\"name\":\"DeepSeek V4.1 Flash\",\"description\":\"Fast\"},{\"value\":\"opencode-go/deepseek-v4.1-reasoner\",\"name\":\"DeepSeek V4.1 Reasoner\"}]},{\"id\":\"effort\",\"name\":\"Effort\",\"category\":\"reasoning\",\"type\":\"select\",\"currentValue\":\"high\",\"options\":[{\"value\":\"low\",\"name\":\"Low\"},{\"value\":\"high\",\"name\":\"High\"}]},{\"id\":\"mode\",\"name\":\"Mode\",\"category\":\"mode\",\"type\":\"select\",\"currentValue\":\"build\",\"options\":[{\"value\":\"build\",\"name\":\"Build\"},{\"value\":\"plan\",\"name\":\"Plan\"}]}]}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.SESSION_READY);
	assert(event.session_id.compare_to("sess-opt") == 0);
	assert(event.config_options != null);
	assert(event.config_options.options.len() == 3);
	assert(client.config_options.options.len() == 3);
	AcpConfigOption* model = acp_config_options_find_model(&client.config_options);
	assert(model != null && model.current_value.compare_to("opencode-go/deepseek-v4.1-flash") == 0);
	assert(model.values.len() == 2 && model.values.get(0).name.compare_to("DeepSeek V4.1 Flash") == 0);
	AcpConfigOption* effort = acp_config_options_find_variant(&client.config_options);
	assert(effort != null && effort.current_value.compare_to("high") == 0 && effort.values.len() == 2);
	AcpConfigOption* mode = acp_config_options_find_mode(&client.config_options);
	assert(mode != null && mode.current_value.compare_to("build") == 0);
	event.destroy(client.allocator);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-opt\",\"update\":{\"sessionUpdate\":\"config_option_update\",\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"opencode-go/deepseek-v4.1-reasoner\",\"options\":[{\"value\":\"opencode-go/deepseek-v4.1-flash\",\"name\":\"DeepSeek V4.1 Flash\"},{\"value\":\"opencode-go/deepseek-v4.1-reasoner\",\"name\":\"DeepSeek V4.1 Reasoner\"}]},{\"id\":\"effort\",\"name\":\"Effort\",\"category\":\"reasoning\",\"type\":\"select\",\"currentValue\":\"low\",\"options\":[{\"value\":\"low\",\"name\":\"Low\"},{\"value\":\"high\",\"name\":\"High\"}]}]}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.CONFIG_OPTIONS);
	assert(event.session_id.compare_to("sess-opt") == 0);
	assert(event.config_options != null);
	model = acp_config_options_find_model(event.config_options);
	assert(model != null && model.current_value.compare_to("opencode-go/deepseek-v4.1-reasoner") == 0);
	event.destroy(client.allocator);
	model = acp_config_options_find_model(&client.config_options);
	assert(model != null && model.current_value.compare_to("opencode-go/deepseek-v4.1-reasoner") == 0);
	effort = acp_config_options_find_variant(&client.config_options);
	assert(effort != null && effort.current_value.compare_to("low") == 0);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-opt\",\"update\":{\"sessionUpdate\":\"available_commands_update\",\"availableCommands\":[{\"name\":\"compact\",\"description\":\"Compact context\",\"input\":{\"hint\":\"[focus]\"}},{\"name\":\"/init\",\"description\":\"Initialize project\"}]}}}"
	);
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.AVAILABLE_COMMANDS);
	assert(event.session_id.compare_to("sess-opt") == 0);
	assert(event.available_commands != null);
	assert(event.available_commands.commands.len() == 2);
	assert(event.available_commands.commands.get(0).name.compare_to("compact") == 0);
	assert(event.available_commands.commands.get(0).description.compare_to("Compact context") == 0);
	assert(event.available_commands.commands.get(0).input_hint.compare_to("[focus]") == 0);
	assert(event.available_commands.commands.get(1).name.compare_to("init") == 0);
	assert(client.available_commands.commands.len() == 2);
	assert(client.available_commands_session.compare_to("sess-opt") == 0);
	event.destroy(client.allocator);

	fake::fake_clear_written(&ft);
	AiRequestRef config_ref = client.set_config_option("sess-opt", "effort", "low");
	assert(config_ref.active());
	@pool()
	{
		Object*? parsed = json::parse(tmem, fake::fake_last_written(&ft), JsonFlavor.JSON);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			String method = "";
			assert(acp_obj_string(parsed, "method", &method));
			assert(method.compare_to("session/set_config_option") == 0);
			Object* params = acp_obj_map(parsed, "params");
			assert(params != null);
			String session   = "";
			String config_id = "";
			String value     = "";
			assert(acp_obj_string(params, "sessionId", &session) && session.compare_to("sess-opt") == 0);
			assert(acp_obj_string(params, "configId", &config_id) && config_id.compare_to("effort") == 0);
			assert(acp_obj_string(params, "value", &value) && value.compare_to("low") == 0);
		}
	};
	@pool()
	{
		String response = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"opencode-go/deepseek-v4.1-reasoner\",\"options\":[{\"value\":\"opencode-go/deepseek-v4.1-reasoner\",\"name\":\"DeepSeek V4.1 Reasoner\"}]},{\"id\":\"effort\",\"name\":\"Effort\",\"category\":\"reasoning\",\"type\":\"select\",\"currentValue\":\"low\",\"options\":[{\"value\":\"low\",\"name\":\"Low\"},{\"value\":\"high\",\"name\":\"High\"}]}]}}",
			config_ref.id
		);
		client.handle_line(response);
	};
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.CONFIG_OPTIONS);
	assert(event.request_id == config_ref.id);
	assert(event.config_options != null);
	effort = acp_config_options_find_variant(event.config_options);
	assert(effort != null && effort.current_value.compare_to("low") == 0);
	event.destroy(client.allocator);
	effort = acp_config_options_find_variant(&client.config_options);
	assert(effort != null && effort.current_value.compare_to("low") == 0);

	fake::fake_clear_written(&ft);
	config_ref = client.set_config_option("sess-opt", "effort", "high");
	assert(config_ref.active());
	@pool()
	{
		String response = string::format(tmem, "{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{}}", config_ref.id);
		client.handle_line(response);
	};
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.CONFIG_OPTIONS);
	assert(event.request_id == config_ref.id);
	assert(event.config_options == null);
	event.destroy(client.allocator);

	assert(!client.set_config_option("", "effort", "high").active());
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR && event.error.kind == AiErrorKind.CONFIG);
	event.destroy(client.allocator);
	assert(!client.set_config_option("sess-opt", "", "high").active());
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR && event.error.kind == AiErrorKind.CONFIG);
	event.destroy(client.allocator);
	assert(!client.set_config_option("sess-opt", "effort", "").active());
	assert(client.take_event(&event));
	assert(event.kind == AiEventKind.ERROR && event.error.kind == AiErrorKind.CONFIG);
	event.destroy(client.allocator);

	client.handle_line(
		"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
	);
	client.destroy();
	fake::fake_free(&ft);

	@pool()
	{
		Object*? parsed = json::parse(
			tmem,
			"{\"sessionId\":\"legacy\",\"models\":{\"currentModelId\":\"m2\",\"availableModels\":[{\"modelId\":\"m1\",\"name\":\"M1\"},{\"modelId\":\"m2\",\"name\":\"M2\"}]}}",
			JsonFlavor.JSON
		);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			AcpConfigOptions* options = acp_parse_result_config_options(tmem, parsed);
			assert(options != null);
			AcpConfigOption* option = acp_config_options_find_model(options);
			assert(option != null && option.current_value.compare_to("m2") == 0);
			assert(option.values.len() == 2);
			assert(option.values.get(0).value.compare_to("m1") == 0);
			assert(option.values.get(0).name.compare_to("M1") == 0);
			acp_config_options_free(options);
		}
		Object*? malformed = json::parse(
			tmem,
			"{\"sessionId\":\"s\",\"update\":{\"sessionUpdate\":\"config_option_update\"}}",
			JsonFlavor.JSON
		);
		if (catch err = malformed)
		{
			assert(false);
		}
		else
		{
			AiEvent bad = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, malformed, &bad) == AcpUpdateStatus.MALFORMED);
			bad.destroy(tmem);
		}
	};
}

fn void test_ai_acp_config_options_keep_large_model_list()
{
	@pool()
	{
		DString doc;
		doc.init(tmem, 4096);
		doc.append_string(
			"{\"sessionId\":\"large\",\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"opencode-go/deepseek-v4.1-flash\",\"options\":["
		);
		for (int i = 0; i < 96; i++)
		{
			if (i > 0) doc.append_string(",");
			String value = i == 67 ? "opencode-go/deepseek-v4.1-flash" : string::format(tmem, "model-%d", (long)i);
			(void)doc.appendf(
				"{\"value\":\"%s\",\"name\":\"Model %d\",\"description\":\"entry %d\"}",
				value,
				(long)i,
				(long)i
			);
		}
		doc.append_string("]}]}");
		Object*? parsed = json::parse(tmem, doc.str_view(), JsonFlavor.JSON);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			AcpConfigOptions* options = acp_parse_result_config_options(tmem, parsed);
			assert(options != null);
			AcpConfigOption* option = acp_config_options_find_model(options);
			assert(option != null);
			assert(option.values.len() == 96);
			assert(option.current_value.compare_to("opencode-go/deepseek-v4.1-flash") == 0);
			assert(option.values.get(67).value.compare_to("opencode-go/deepseek-v4.1-flash") == 0);
			assert(option.values.get(95).value.compare_to("model-95") == 0);
			acp_config_options_free(options);
		}
		doc.free();
	};
}
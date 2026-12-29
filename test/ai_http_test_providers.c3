module yun::ai @test;

import std::collections::object;
import std::encoding::json;
import std::os::env;
import yun::ai::http_fake;
import yun::ai::http_helpers;

fn void test_ai_provider_anthropic_request_payload()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_ANTHROPIC_KEY_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "sk-ant-test-secret-566"));
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiMessage[4] messages;
		messages[0] = ai_message_make(tmem, AiRole.SYSTEM, "You are helpful.");
		messages[1] = ai_message_make(tmem, AiRole.USER, "Hello");
		messages[2] = ai_message_make(tmem, AiRole.ASSISTANT, "Hi there");
		messages[3] = ai_message_make(tmem, AiRole.TOOL, "tool output");
		AiContextItem[2] context;
		context[0].init();
		context[1].init();
		context[0].kind = AiContextKind.FILE;
		context[0].path = "/workspace/a.c3".copy(tmem);
		context[0].content = "fn main() {}".copy(tmem);
		context[0].start_line = 2;
		context[0].end_line = 4;
		context[1].kind = AiContextKind.SELECTION;
		context[1].path = "/workspace/b.c3".copy(tmem);
		context[1].content = "selected text".copy(tmem);
		AiProviderRequestInput input = http_helpers::provider_input(
			&registry,
			"anthropic",
			"claude-test",
			ENV,
			messages[0:4]
		);
		input.context = context[0:2];
		input.max_output_tokens = 128;
		AiHttpRequest request;
		AiError error;
		error.init();
		String secret       = "";
		AiProviderKind kind = AiProviderKind.GEMINI;
		bool ok             = ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error);
		assert(ok);
		assert(error.kind == AiErrorKind.NONE);
		assert(kind == AiProviderKind.ANTHROPIC);
		assert(secret.compare_to("sk-ant-test-secret-566") == 0);
		assert(request.method.compare_to("POST") == 0);
		assert(request.url.compare_to("https://api.anthropic.com/v1/messages") == 0);
		assert(request.timeout_ms == AI_DEFAULT_REQUEST_TIMEOUT_MS);
		assert(http_fake::request_header(&request, "x-api-key").compare_to("sk-ant-test-secret-566") == 0);
		assert(http_fake::request_header(&request, "anthropic-version").compare_to("2023-06-01") == 0);
		assert(http_fake::request_header(&request, "content-type").compare_to("application/json") == 0);
		assert(http_fake::request_header(&request, "accept").compare_to("text/event-stream") == 0);
		Object*? parsed = json::parse(tmem, request.body, JsonFlavor.JSON);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			Object* root = parsed;
			String model;
			assert(acp_obj_string(root, "model", &model) && model.compare_to("claude-test") == 0);
			long max_tokens;
			assert(acp_obj_long(root, "max_tokens", &max_tokens) && max_tokens == 128);
			bool stream = false;
			assert(acp_obj_bool(root, "stream", &stream) && stream);
			String system_text;
			assert(acp_obj_string(root, "system", &system_text));
			assert(system_text.compare_to(
				"You are helpful.\n\nFile: /workspace/a.c3 (lines 2-4)\nfn main() {}\n\nSelection: /workspace/b.c3\nselected text"
			) == 0);
			Object* array = acp_obj_array(root, "messages");
			assert(array && array.get_len() == 3);
			Object* first = array.get_at(0);
			String role;
			String content;
			assert(acp_obj_string(first, "role", &role) && role.compare_to("user") == 0);
			assert(acp_obj_string(first, "content", &content) && content.compare_to("Hello") == 0);
			Object* second = array.get_at(1);
			assert(acp_obj_string(second, "role", &role) && role.compare_to("assistant") == 0);
			assert(acp_obj_string(second, "content", &content) && content.compare_to("Hi there") == 0);
			Object* third = array.get_at(2);
			assert(acp_obj_string(third, "role", &role) && role.compare_to("user") == 0);
			assert(acp_obj_string(third, "content", &content) && content.compare_to("tool output") == 0);
		}
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);
		http_helpers::destroy_messages(messages[0:4], tmem);
		http_helpers::destroy_context(context[0:2], tmem);
	};
}

fn void test_ai_provider_anthropic_endpoint_secret_and_errors()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_ANTHROPIC_KEY_566B";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiMessage[1] messages;
		messages[0] = ai_message_make(tmem, AiRole.USER, "Hello");
		AiProviderRequestInput input = http_helpers::provider_input(
			&registry,
			"anthropic",
			"claude-test",
			ENV,
			messages[0:1]
		);
		AiHttpRequest request;
		AiError error;
		error.init();
		String secret       = "";
		AiProviderKind kind = AiProviderKind.GEMINI;
		assert(!ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		assert(!error.retryable);
		assert(error.message.contains(ENV));
		assert(error.message.contains("missing"));
		assert(secret.len == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		assert(env::set_var(ENV, "sk-ant-first"));
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(http_fake::request_header(&request, "x-api-key").compare_to("sk-ant-first") == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		assert(env::set_var(ENV, "sk-ant-second"));
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(http_fake::request_header(&request, "x-api-key").compare_to("sk-ant-second") == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.endpoint = "https://example.test/v1/";
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(request.url.compare_to("https://example.test/v1/messages") == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.endpoint = "https://example.test/v1/messages";
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(request.url.compare_to("https://example.test/v1/messages") == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.endpoint = "https://example.test";
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(request.url.compare_to("https://example.test/v1/messages") == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.endpoint = "file:///etc/passwd";
		error.init();
		assert(!ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.endpoint = "https://example.test/\r\nX: y";
		error.init();
		assert(!ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.endpoint = "";
		AiMessage[1] only_system;
		only_system[0] = ai_message_make(tmem, AiRole.SYSTEM, "system only");
		input.messages = only_system[0:1];
		error.init();
		assert(!ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(error.kind == AiErrorKind.CONFIG);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);
		http_helpers::destroy_messages(only_system[0:1], tmem);
		http_helpers::destroy_messages(messages[0:1], tmem);
	};
}

fn void test_ai_provider_openai_and_compatible_requests()
{
	@pool()
	{
		const String ENV       = "YUN_AI_TEST_OPENAI_KEY_566";
		const String LOCAL_ENV = "YUN_AI_TEST_LOCAL_KEY_566";
		(void)env::clear_var(ENV);
		(void)env::clear_var(LOCAL_ENV);
		defer (void)env::clear_var(ENV);
		defer (void)env::clear_var(LOCAL_ENV);
		assert(env::set_var(ENV, "sk-openai-secret-566"));
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiMessage[3] messages;
		messages[0] = ai_message_make(tmem, AiRole.SYSTEM, "System rule");
		messages[1] = ai_message_make(tmem, AiRole.USER, "Question");
		messages[2] = ai_message_make(tmem, AiRole.ASSISTANT, "Answer");
		messages[1].name = "alice".copy(tmem);
		AiProviderRequestInput input = http_helpers::provider_input(
			&registry,
			"openai",
			"gpt-test",
			ENV,
			messages[0:3]
		);
		input.max_output_tokens = 256;
		AiHttpRequest request;
		AiError error;
		error.init();
		String secret       = "";
		AiProviderKind kind = AiProviderKind.ANTHROPIC;
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(kind == AiProviderKind.OPENAI);
		assert(request.url.compare_to("https://api.openai.com/v1/chat/completions") == 0);
		assert(http_fake::request_header(&request, "authorization").compare_to("Bearer sk-openai-secret-566") == 0);
		Object*? parsed = json::parse(tmem, request.body, JsonFlavor.JSON);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			Object* root = parsed;
			String model;
			assert(acp_obj_string(root, "model", &model) && model.compare_to("gpt-test") == 0);
			bool stream = false;
			assert(acp_obj_bool(root, "stream", &stream) && stream);
			long max_tokens;
			assert(acp_obj_long(root, "max_tokens", &max_tokens) && max_tokens == 256);
			Object* stream_options = acp_obj_map(root, "stream_options");
			assert(stream_options != null);
			bool include_usage = false;
			assert(acp_obj_bool(stream_options, "include_usage", &include_usage) && include_usage);
			Object* array = acp_obj_array(root, "messages");
			assert(array && array.get_len() == 3);
			Object* system_item = array.get_at(0);
			String role;
			String content;
			String name;
			assert(acp_obj_string(system_item, "role", &role) && role.compare_to("system") == 0);
			assert(acp_obj_string(system_item, "content", &content) && content.compare_to("System rule") == 0);
			Object* user_item = array.get_at(1);
			assert(acp_obj_string(user_item, "role", &role) && role.compare_to("user") == 0);
			assert(acp_obj_string(user_item, "content", &content) && content.compare_to("Question") == 0);
			assert(acp_obj_string(user_item, "name", &name) && name.compare_to("alice") == 0);
			Object* assistant_item = array.get_at(2);
			assert(acp_obj_string(assistant_item, "role", &role) && role.compare_to("assistant") == 0);
		}
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		AiProviderRequestInput local = http_helpers::provider_input(
			&registry,
			"openai-compatible",
			"llama-test",
			LOCAL_ENV,
			messages[0:3]
		);
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &local, &request, &secret, &kind, &error));
		assert(kind == AiProviderKind.OPENAI_COMPATIBLE);
		assert(request.url.compare_to("http://127.0.0.1:11434/v1/chat/completions") == 0);
		assert(http_fake::request_header(&request, "authorization").len == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		local.endpoint = "http://localhost:1234";
		local.secret_env = LOCAL_ENV;
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &local, &request, &secret, &kind, &error));
		assert(request.url.compare_to("http://localhost:1234/v1/chat/completions") == 0);
		assert(http_fake::request_header(&request, "authorization").len == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		local.endpoint = "http://localhost:1234/v1/";
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &local, &request, &secret, &kind, &error));
		assert(request.url.compare_to("http://localhost:1234/v1/chat/completions") == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		local.endpoint = "http://localhost:8000/v1/chat/completions";
		assert(env::set_var(LOCAL_ENV, "local-secret-token"));
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &local, &request, &secret, &kind, &error));
		assert(request.url.compare_to("http://localhost:8000/v1/chat/completions") == 0);
		assert(http_fake::request_header(&request, "authorization").compare_to("Bearer local-secret-token") == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		local.endpoint = "";
		local.secret_env = "";
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &local, &request, &secret, &kind, &error));
		assert(request.url.compare_to("http://127.0.0.1:11434/v1/chat/completions") == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);
		http_helpers::destroy_messages(messages[0:3], tmem);
	};
}

fn void test_ai_provider_gemini_request_payload_and_endpoints()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_GEMINI_KEY_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "gemini-secret-566"));
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiMessage[2] messages;
		messages[0] = ai_message_make(tmem, AiRole.SYSTEM, "System text");
		messages[1] = ai_message_make(tmem, AiRole.USER, "Describe this");
		AiContextItem[1] context;
		context[0].init();
		context[0].kind = AiContextKind.SELECTION;
		context[0].path = "/workspace/x.c3".copy(tmem);
		context[0].content = "x = 1".copy(tmem);
		AiProviderRequestInput input = http_helpers::provider_input(
			&registry,
			"gemini",
			"gemini-test",
			ENV,
			messages[0:2]
		);
		input.context = context[0:1];
		input.max_output_tokens = 321;
		AiHttpRequest request;
		AiError error;
		error.init();
		String secret       = "";
		AiProviderKind kind = AiProviderKind.ANTHROPIC;
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(kind == AiProviderKind.GEMINI);
		assert(request.url.compare_to(
			"https://generativelanguage.googleapis.com/v1beta/models/gemini-test:streamGenerateContent?alt=sse"
		) == 0);
		assert(http_fake::request_header(&request, "x-goog-api-key").compare_to("gemini-secret-566") == 0);
		Object*? parsed = json::parse(tmem, request.body, JsonFlavor.JSON);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			Object* root = parsed;
			assert(!root.has_key("model"));
			Object* system_instruction = acp_obj_map(root, "systemInstruction");
			assert(system_instruction != null);
			Object* sys_parts = acp_obj_array(system_instruction, "parts");
			assert(sys_parts && sys_parts.get_len() == 1);
			String sys_text;
			assert(acp_obj_string(sys_parts.get_at(0), "text", &sys_text));
			assert(sys_text.contains("System text"));
			assert(sys_text.contains("Selection: /workspace/x.c3"));
			assert(sys_text.contains("x = 1"));
			Object* config = acp_obj_map(root, "generationConfig");
			assert(config != null);
			long max_tokens;
			assert(acp_obj_long(config, "maxOutputTokens", &max_tokens) && max_tokens == 321);
			Object* contents = acp_obj_array(root, "contents");
			assert(contents && contents.get_len() == 1);
			Object* item = contents.get_at(0);
			String role;
			assert(acp_obj_string(item, "role", &role) && role.compare_to("user") == 0);
			Object* parts = acp_obj_array(item, "parts");
			assert(parts && parts.get_len() == 1);
			String text;
			assert(acp_obj_string(parts.get_at(0), "text", &text) && text.compare_to("Describe this") == 0);
		}
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.endpoint = "https://example.test/v1beta/";
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(request.url.compare_to(
			"https://example.test/v1beta/models/gemini-test:streamGenerateContent?alt=sse"
		) == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.endpoint = "https://example.test/v1beta/models";
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(request.url.compare_to(
			"https://example.test/v1beta/models/gemini-test:streamGenerateContent?alt=sse"
		) == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.endpoint = "https://example.test/v1beta/models/gemini-test:streamGenerateContent";
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(request.url.compare_to(
			"https://example.test/v1beta/models/gemini-test:streamGenerateContent?alt=sse"
		) == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.endpoint = "https://example.test/custom:streamGenerateContent?x=1";
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(request.url.compare_to("https://example.test/custom:streamGenerateContent?x=1&alt=sse") == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		input.endpoint = "";
		input.model_id = "models/gemini-other";
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(request.url.contains("/models/gemini-other:streamGenerateContent?alt=sse"));
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);
		http_helpers::destroy_messages(messages[0:2], tmem);
		http_helpers::destroy_context(context[0:1], tmem);
	};
}

fn void test_ai_provider_context_serialization_all_kinds()
{
	@pool()
	{
		AiContextItem[5] items;
		for (int i = 0; i < 5; i++) items[i].init();
		items[0].kind = AiContextKind.FILE;
		items[0].path = "/workspace/file.c3".copy(tmem);
		items[0].content = "file contents".copy(tmem);
		items[1].kind = AiContextKind.SELECTION;
		items[1].path = "/workspace/sel.c3".copy(tmem);
		items[1].content = "selected line".copy(tmem);
		items[1].start_line = 10;
		items[1].end_line = 12;
		items[2].kind = AiContextKind.DIAGNOSTICS;
		items[2].content = "diag: warning".copy(tmem);
		items[3].kind = AiContextKind.OPEN_FILE;
		items[3].path = "/workspace/open.c3".copy(tmem);
		items[4].kind = AiContextKind.SYMBOL;
		items[4].path = "/workspace/sym.c3".copy(tmem);
		items[4].content = "struct Foo".copy(tmem);
		items[4].start_line = 3;
		String first_only = ai_provider_context_text(tmem, items[0:1]);
		assert(first_only.compare_to("File: /workspace/file.c3\nfile contents") == 0);
		String text = ai_provider_context_text(tmem, items[0:5]);
		assert(text.compare_to(
			"File: /workspace/file.c3\nfile contents\n\nSelection: /workspace/sel.c3 (lines 10-12)\nselected line\n\nDiagnostics:\ndiag: warning\n\nOpen file: /workspace/open.c3\n\nSymbol: /workspace/sym.c3 (line 3)\nstruct Foo"
		) == 0);
		AiMessage[2] sys_messages;
		sys_messages[0] = ai_message_make(tmem, AiRole.SYSTEM, "System prompt");
		sys_messages[1] = ai_message_make(tmem, AiRole.USER, "ignored");
		String system_text = ai_provider_system_text(tmem, sys_messages[0:2], items[0:1]);
		assert(system_text.compare_to("System prompt\n\nFile: /workspace/file.c3\nfile contents") == 0);
		http_helpers::destroy_messages(sys_messages[0:2], tmem);
		for (int i = 0; i < 5; i++) items[i].destroy(tmem);
	};
}
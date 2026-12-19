module yun::ai @test;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::encoding::json;
import std::io::file;
import std::io::path;
import std::os::env;
import std::thread;
import std::time::clock;
import yun::ai::http_fake;
import yun::ai::http_helpers;
import yun::test_support;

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
		assert(http_helpers::request_header(&request, "content-type").compare_to("application/json") == 0);
		assert(http_helpers::request_header(&request, "MISSING").len == 0);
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
		assert(http_helpers::request_header(&request, "x-api-key").compare_to("sk-ant-test-secret-566") == 0);
		assert(http_helpers::request_header(&request, "anthropic-version").compare_to("2023-06-01") == 0);
		assert(http_helpers::request_header(&request, "content-type").compare_to("application/json") == 0);
		assert(http_helpers::request_header(&request, "accept").compare_to("text/event-stream") == 0);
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
		assert(http_helpers::request_header(&request, "x-api-key").compare_to("sk-ant-first") == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		assert(env::set_var(ENV, "sk-ant-second"));
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &input, &request, &secret, &kind, &error));
		assert(http_helpers::request_header(&request, "x-api-key").compare_to("sk-ant-second") == 0);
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
		assert(http_helpers::request_header(&request, "authorization").compare_to("Bearer sk-openai-secret-566") == 0);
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
		assert(http_helpers::request_header(&request, "authorization").len == 0);
		http_helpers::cleanup_request_result(&request, &secret, &error, tmem);

		local.endpoint = "http://localhost:1234";
		local.secret_env = LOCAL_ENV;
		error.init();
		assert(ai_provider_build_request(tmem, &registry, &local, &request, &secret, &kind, &error));
		assert(request.url.compare_to("http://localhost:1234/v1/chat/completions") == 0);
		assert(http_helpers::request_header(&request, "authorization").len == 0);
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
		assert(http_helpers::request_header(&request, "authorization").compare_to("Bearer local-secret-token") == 0);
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
		assert(http_helpers::request_header(&request, "x-goog-api-key").compare_to("gemini-secret-566") == 0);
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
		assert(http_helpers::request_header(&fake.last_request, "x-api-key").compare_to("sk-stream-secret-566") == 0);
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
		assert(http_helpers::request_header(&fake.last_request, "authorization").len == 0);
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
		assert(http_helpers::request_header(&fake.last_request, "x-goog-api-key")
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

fn void test_ai_http_client_cancel_generation_and_timeout()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_CANCEL_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "sk-cancel-secret-566"));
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
			"claude-cancel",
			ENV,
			messages[0:1]
		);
		FakeHttpTransport fake;
		AiHttpClient client;
		http_helpers::setup_fake_client(&client, &fake, tmem);
		String body     = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"partial\"}}\n\n";
		String response = http_helpers::http_response_sse(tmem, body);
		http_fake::fake_http_push_chunk(&fake, response);
		http_fake::fake_http_set_stall(&fake, true);
		AiRequestRef ref = client.start_provider_request(&registry, &input, 1000);
		assert(ref.active());
		assert(client.pump(1000) > 0);
		List{AiEvent} events;
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.TEXT_DELTA);
		assert(events.get(0).text.compare_to("partial") == 0);
		http_helpers::destroy_events(&events, tmem);
		assert(client.status == AiHttpStatus.ACTIVE);
		client.cancel();
		assert(client.status == AiHttpStatus.CANCELLED);
		assert(fake.cancel_count == 1);
		assert(fake.close_count == 1);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.ERROR);
		assert(events.get(0).error.kind == AiErrorKind.CANCELLED);
		assert(!events.get(0).error.retryable);
		assert(events.get(0).request_id == ref.id);
		assert(events.get(0).generation == client.cancellation.generation);
		assert(events.get(0).generation != ref.generation);
		http_helpers::destroy_events(&events, tmem);
		http_fake::fake_http_push_chunk(
			&fake,
			"data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"late\"}}\n\n"
		);
		http_fake::fake_http_set_stall(&fake, false);
		assert(client.pump(1010) == 0);
		assert(client.events.len() == 0);
		http_helpers::teardown_fake_client(&client, &fake);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		String partial_response = http_helpers::http_response_sse(
			tmem,
			"data: {\"type\":\"message_start\",\"message\":{}}\n\n"
		);
		http_fake::fake_http_push_chunk(&fake, partial_response);
		http_fake::fake_http_set_stall(&fake, true);
		AiRequestRef stale_ref = client.start_provider_request(&registry, &input, 2000);
		assert(stale_ref.active());
		(void)client.cancellation.cancel();
		assert(client.pump(2000) == 0);
		assert(client.status == AiHttpStatus.CANCELLED);
		assert(fake.cancel_count == 1);
		assert(fake.close_count == 1);
		assert(client.events.len() == 0);
		http_helpers::teardown_fake_client(&client, &fake);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		AiLimits limits = ai_default_limits();
		limits.request_timeout_ms = 50;
		client.set_limits(limits);
		http_fake::fake_http_push_chunk(&fake, http_helpers::http_response_sse(tmem, ""));
		http_fake::fake_http_set_stall(&fake, true);
		AiRequestRef timeout_ref = client.start_provider_request(&registry, &input, 3000);
		assert(timeout_ref.active());
		assert(client.pump(3000) > 0);
		assert(client.status == AiHttpStatus.ACTIVE);
		assert(client.pump(3100) == 0);
		assert(client.status == AiHttpStatus.ERROR);
		assert(fake.cancel_count == 1);
		assert(fake.close_count == 1);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.ERROR);
		assert(events.get(0).error.kind == AiErrorKind.TIMEOUT);
		assert(events.get(0).error.retryable);
		assert(client.last_error.contains("timed out"));
		assert(!client.last_error.contains("sk-cancel-secret-566"));
		assert(client.retry_state.failed_attempts == 1);
		assert(client.retry_allowed());
		assert(client.retry_state.next_retry_at_ms == 3100 + AI_HTTP_DEFAULT_RETRY_BASE_MS);
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		http_helpers::push_chunked(
			&fake,
			http_helpers::http_response_sse(
				tmem,
				"data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"x\"}}\n\n"
			),
			8
		);
		http_fake::fake_http_set_stall(&fake, true);
		assert(client.start_provider_request(&registry, &input, 4000).active());
		assert(client.pump(4000) > 0);
		http_fake::fake_http_set_alive(&fake, false);
		assert(client.pump(4010) == 0);
		assert(client.status == AiHttpStatus.ERROR);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) >= 1);
		bool saw_transport_loss = false;
		for (sz i = 0; i < events.len(); i++)
		{
			if (events.get(
				i
			).kind == AiEventKind.ERROR && events.get(
				i
			).error.kind == AiErrorKind.TRANSPORT && events.get(i).error.retryable)
			{
				saw_transport_loss = true;
			}
		}
		assert(saw_transport_loss);
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);
	};
}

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

fn void test_ai_curl_config_escaping_and_temp_files()
{
	@pool()
	{
		AiHttpRequest request;
		request.init(tmem);
		request.set_method(tmem, "POST");
		request.set_url(tmem, "https://example.test/v1/messages?x=1");
		request.add_header(tmem, "Content-Type", "application/json");
		request.add_header(tmem, "X-Quote", "value \"quoted\" \\ slash");
		request.add_header(tmem, "Authorization", "Bearer sk-config-secret-566");
		request.set_body(tmem, "{\"body\":true}");
		request.timeout_ms = 2500;
		String body_path = "/tmp/yun body \"q\" \\ path";
		String config    = "";
		assert(ai_curl_build_config(tmem, &request, body_path, &config));
		assert(config.contains("url = \"https://example.test/v1/messages?x=1\"\n"));
		assert(config.contains("request = \"POST\"\n"));
		assert(config.contains("header = \"Content-Type: application/json\"\n"));
		assert(config.contains("header = \"X-Quote: value \\\"quoted\\\" \\\\ slash\"\n"));
		assert(config.contains("header = \"Authorization: Bearer sk-config-secret-566\"\n"));
		assert(config.contains("max-time = 2.500\n"));
		assert(config.contains("connect-timeout = 2.500\n"));
		assert(config.contains("data-binary = \"@/tmp/yun body \\\"q\\\" \\\\ path\"\n"));
		assert(!config.contains("header = \"X-Quote: value \"quoted\""));
		request.destroy(tmem);

		AiHttpRequest bad;
		bad.init(tmem);
		bad.set_method(tmem, "POST");
		bad.set_url(tmem, "https://example.test/");
		bad.add_header(tmem, "X-Bad", "line1\r\nline2");
		String bad_config = "";
		assert(!ai_curl_build_config(tmem, &bad, "", &bad_config));
		assert(bad_config.len == 0);
		bad.destroy(tmem);

		bool ok       = true;
		String quoted = ai_curl_quote_value(tmem, "line\nbreak", &ok);
		assert(!ok);
		assert(quoted.len == 0);
		quoted = ai_curl_quote_value(tmem, "a\"b\\c", &ok);
		assert(ok);
		assert(quoted.compare_to("\"a\\\"b\\\\c\"") == 0);
		quoted = ai_curl_quote_value(tmem, "tab\tok", &ok);
		assert(!ok);

		List{String} argv;
		argv.init(tmem);
		ai_curl_build_argv("/usr/bin/curl", "/tmp/config path", &argv);
		assert(argv.len() == 12);
		assert(argv.get(0).compare_to("/usr/bin/curl") == 0);
		assert(argv.get(1).compare_to("--disable") == 0);
		assert(argv.get(4).compare_to("=http,https") == 0);
		assert(argv.get(10).compare_to("--config") == 0);
		assert(argv.get(11).compare_to("/tmp/config path") == 0);
		for (sz i = 0; i < argv.len(); i++)
		{
			assert(!argv.get(i).contains("sk-config-secret-566"));
			assert(!argv.get(i).contains("example.test"));
			assert(!argv.get(i).contains("Authorization"));
			assert(!argv.get(i).contains("body"));
		}
		argv.free();

		String path  = "";
		String error = "";
		assert(ai_http_temp_write(tmem, "test", "secret body", &path, &error));
		assert(path.len > 0);
		assert(error.len == 0);
		assert(http_helpers::path_exists(path));
		$if !env::WIN32:
			assert(http_helpers::file_mode(path) == 0o600);
		$endif
		char[]? loaded = file::load(tmem, path);
		if (catch err = loaded)
		{
			assert(false);
		}
		else
		{
			assert(((String)loaded).compare_to("secret body") == 0);
		}
		String old_path    = path.copy(tmem);
		String second_path = "";
		assert(ai_http_temp_write(tmem, "test", "other", &second_path, &error));
		assert(second_path.len > 0);
		assert(second_path.compare_to(old_path) != 0);
		$if !env::WIN32:
			assert(http_helpers::file_mode(second_path) == 0o600);
		$endif
		String old_second = second_path.copy(tmem);
		assert(ai_http_temp_remove(&second_path, tmem));
		assert(second_path.len == 0);
		assert(!http_helpers::path_exists(old_second));
		assert(ai_http_temp_remove(&path, tmem));
		assert(path.len == 0);
		assert(!http_helpers::path_exists(old_path));
		assert(ai_http_temp_remove(&path, tmem));

		String empty_path = "";
		assert(ai_http_temp_write(tmem, "empty", "", &empty_path, &error));
		assert(http_helpers::path_exists(empty_path));
		$if !env::WIN32:
			assert(http_helpers::file_mode(empty_path) == 0o600);
		$endif
		String old_empty = empty_path.copy(tmem);
		assert(ai_http_temp_remove(&empty_path, tmem));
		assert(!http_helpers::path_exists(old_empty));

		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-curl-missing");
		defer test_support::temp_dir_cleanup(&tmp);
		AiHttpRequest valid;
		valid.init(tmem);
		valid.set_method(tmem, "POST");
		valid.set_url(tmem, "http://127.0.0.1:1/v1/chat/completions");
		valid.add_header(tmem, "Authorization", "Bearer sk-missing-secret");
		valid.set_body(tmem, "{}");
		AiCurlTransport missing;
		missing.init(tmem);
		missing.set_executable((String)tmp.child(tmem, "no-such-curl"));
		assert(!missing.start_request(&valid));
		assert(missing.error_kind == AiErrorKind.CONFIG);
		assert(missing.last_error.contains("curl"));
		assert(missing.last_error.contains("not found"));
		assert(!missing.last_error.contains("sk-missing-secret"));
		assert(missing.temp_config_path.len == 0);
		assert(missing.temp_body_path.len == 0);
		char[8] scratch;
		sz scratch_len = 0;
		assert(missing.read(&scratch[0], 8, &scratch_len) != AiHttpIoStatus.DATA);
		missing.destroy();
		valid.destroy(tmem);
	};
}

fn void test_ai_curl_transport_process_helper_posix()
{
	$if env::WIN32:
		test_support::skip("curl transport helper process test uses POSIX sh scripts");
		return;
	$endif
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-curl-proc");
		defer test_support::temp_dir_cleanup(&tmp);
		Path log_path = tmp.child(tmem, "argv.log");
		DString script;
		script.init(tmem);
		script.append_string("#!/bin/sh\n");
		script.append_string("printf '%s ' \"$@\" > '");
		script.append_string((String)log_path);
		script.append_string("'\nprintf '\\n' >> '");
		script.append_string((String)log_path);
		script.append_string("'\n");
		script.append_string("printf 'HTTP/1.1 200 OK\\r\\nContent-Type: text/event-stream\\r\\n\\r\\n'\n");
		script.append_string("printf 'data: {\"choices\":[{\"delta\":{\"content\":\"from-fake\"}}]}\\n\\n'\n");
		script.append_string("printf 'data: [DONE]\\n\\n'\n");
		script.append_string("printf 'stderr plain-curl-secret-566 sk-stderr-secret-566\\n' >&2\n");
		script.append_string("exit 0\n");
		Path script_path = tmp.write_text(tmem, "fast_curl.sh", script.str_view());
		script.free();
		assert(test_support::chmod_path((String)script_path, 0o755) == 0);

		AiHttpRequest request;
		request.init(tmem);
		request.set_method(tmem, "POST");
		request.set_url(tmem, "https://example.test/v1/chat/completions");
		request.add_header(tmem, "Content-Type", "application/json");
		request.add_header(tmem, "Authorization", "Bearer plain-curl-secret-566");
		request.set_body(tmem, "{\"hello\":\"world\"}");
		request.timeout_ms = 5000;

		AiCurlTransport curl;
		curl.init(tmem);
		defer curl.destroy();
		curl.set_executable((String)script_path);
		assert(curl.start_request(&request));
		assert(curl.is_alive());
		assert(curl.temp_config_path.len > 0);
		assert(curl.temp_body_path.len > 0);
		String saved_config = curl.temp_config_path.copy(tmem);
		String saved_body   = curl.temp_body_path.copy(tmem);
		assert(http_helpers::path_exists(saved_config));
		assert(http_helpers::path_exists(saved_body));
		assert(http_helpers::file_mode(saved_config) == 0o600);
		assert(http_helpers::file_mode(saved_body) == 0o600);
		char[]? config_data = file::load(tmem, saved_config);
		if (catch err = config_data)
		{
			assert(false);
		}
		else
		{
			String cfg = (String)config_data;
			assert(cfg.contains("url = \"https://example.test/v1/chat/completions\""));
			assert(cfg.contains("header = \"Authorization: Bearer plain-curl-secret-566\""));
			assert(cfg.contains("data-binary = \"@"));
		}
		char[]? body_data = file::load(tmem, saved_body);
		if (catch err = body_data)
		{
			assert(false);
		}
		else
		{
			assert(((String)body_data).compare_to("{\"hello\":\"world\"}") == 0);
		}
		DString output;
		output.init(tmem);
		char[64] buffer;
		bool done = false;
		for (int attempt = 0; attempt < 2000 && !done; attempt++)
		{
			sz got                = 0;
			AiHttpIoStatus status = curl.read(&buffer[0], buffer.len, &got);
			if (status == AiHttpIoStatus.DATA)
			{
				output.append_bytes(buffer[0:(usz)got]);
			}
			else if (status == AiHttpIoStatus.WOULD_BLOCK)
			{
				thread::sleep_ms(1);
			}
			else
			{
				assert(status == AiHttpIoStatus.EOF);
				done = true;
			}
		}
		assert(done);
		assert(output.str_view().contains("HTTP/1.1 200 OK"));
		assert(output.str_view().contains("from-fake"));
		assert(!output.str_view().contains("plain-curl-secret-566"));
		assert(curl.has_exit_code);
		assert(curl.exit_code == 0);
		assert(!http_helpers::path_exists(saved_config));
		assert(!http_helpers::path_exists(saved_body));
		assert(curl.stderr_capture.str_view().contains("[REDACTED]"));
		assert(!curl.stderr_capture.str_view().contains("plain-curl-secret-566"));
		assert(!curl.stderr_capture.str_view().contains("sk-stderr-secret-566"));
		assert(http_helpers::path_exists((String)log_path));
		char[]? log_data = file::load(tmem, (String)log_path);
		if (catch err = log_data)
		{
			assert(false);
		}
		else
		{
			String argv_log = (String)log_data;
			assert(argv_log.contains("--disable"));
			assert(argv_log.contains("--config"));
			assert(argv_log.contains(saved_config));
			assert(!argv_log.contains("plain-curl-secret-566"));
			assert(!argv_log.contains("example.test"));
			assert(!argv_log.contains("Authorization"));
			assert(!argv_log.contains("hello"));
		}
		output.free();

		Path error_script_path = tmp.write_text(
			tmem,
			"error_curl.sh",
			"#!/bin/sh\nprintf 'HTTP/1.1 500 Error\\r\\n\\r\\n'\nprintf 'fatal stderr plain-curl-secret-566 sk-err-secret-566\\n' >&2\nexit 7\n"
		);
		assert(test_support::chmod_path((String)error_script_path, 0o755) == 0);
		curl.set_executable((String)error_script_path);
		assert(curl.start_request(&request));
		String error_temp_config    = curl.temp_config_path.copy(tmem);
		String error_temp_body      = curl.temp_body_path.copy(tmem);
		char[32] err_buffer;
		AiHttpIoStatus error_status = AiHttpIoStatus.WOULD_BLOCK;
		for (int attempt = 0; attempt < 2000; attempt++)
		{
			sz got = 0;
			error_status = curl.read(&err_buffer[0], err_buffer.len, &got);
			if (error_status == AiHttpIoStatus.WOULD_BLOCK)
			{
				thread::sleep_ms(1);
				continue;
			}
			if (error_status == AiHttpIoStatus.DATA) continue;
			break;
		}
		assert(error_status == AiHttpIoStatus.ERROR);
		assert(curl.error_kind == AiErrorKind.TRANSPORT);
		assert(curl.has_exit_code && curl.exit_code == 7);
		assert(curl.last_error.contains("curl exit 7"));
		assert(!curl.last_error.contains("plain-curl-secret-566"));
		assert(!curl.last_error.contains("sk-err-secret-566"));
		assert(curl.last_error.contains("[REDACTED]"));
		assert(!http_helpers::path_exists(error_temp_config));
		assert(!http_helpers::path_exists(error_temp_body));

		Path pid_path         = tmp.child(tmem, "long.pid");
		Path long_script_path = tmp.write_text(tmem, "long_curl.sh", "");
		DString long_script;
		long_script.init(tmem);
		long_script.append_string("#!/bin/sh\necho $$ > '");
		long_script.append_string((String)pid_path);
		long_script.append_string("'\nprintf 'partial\\n'\nexec sleep 5\n");
		if (catch err = file::save((String)long_script_path, long_script.str_view().ptr[0:long_script.len()]))
		{
			assert(false);
		}
		long_script.free();
		assert(test_support::chmod_path((String)long_script_path, 0o755) == 0);
		curl.set_executable((String)long_script_path);
		assert(curl.start_request(&request));
		String long_config =  curl.temp_config_path.copy(tmem);
		String long_body   =  curl.temp_body_path.copy(tmem);
		int pid            = -1;
		for (int attempt = 0; attempt < 2000 && pid <= 0; attempt++)
		{
			if (http_helpers::path_exists((String)pid_path))
			{
				pid = http_helpers::read_pid_file(tmem, pid_path);
			}
			if (pid <= 0) thread::sleep_ms(1);
		}
		assert(pid > 0);
		assert(curl.active);
		curl.cancel();
		assert(curl.cancel_count == 1);
		assert(!curl.is_alive());
		sz canceled_len = 0;
		assert(curl.read(&err_buffer[0], err_buffer.len, &canceled_len) == AiHttpIoStatus.CANCELLED);
		assert(http_helpers::test_waitpid_nohang(pid) == -1);
		assert(!http_helpers::path_exists(long_config));
		assert(!http_helpers::path_exists(long_body));
		assert(curl.temp_config_path.len == 0);
		assert(curl.temp_body_path.len == 0);

		curl.set_executable((String)script_path);
		assert(curl.restart(&request));
		assert(curl.restart_count == 1);
		assert(curl.stop_count == 1);
		DString restart_output;
		restart_output.init(tmem);
		bool restarted_done = false;
		for (int attempt = 0; attempt < 2000 && !restarted_done; attempt++)
		{
			sz got                = 0;
			AiHttpIoStatus status = curl.read(&buffer[0], buffer.len, &got);
			if (status == AiHttpIoStatus.DATA)
			{
				restart_output.append_bytes(buffer[0:(usz)got]);
			}
			else if (status == AiHttpIoStatus.WOULD_BLOCK)
			{
				thread::sleep_ms(1);
			}
			else
			{
				assert(status == AiHttpIoStatus.EOF);
				restarted_done = true;
			}
		}
		assert(restarted_done);
		assert(restart_output.str_view().contains("from-fake"));
		restart_output.free();

		curl.set_executable((String)long_script_path);
		if (catch err = file::delete((String)pid_path))
		{
		}
		assert(curl.start_request(&request));
		String stop_config = curl.temp_config_path.copy(tmem);
		String stop_body   = curl.temp_body_path.copy(tmem);
		pid = -1;
		for (int attempt = 0; attempt < 2000 && pid <= 0; attempt++)
		{
			if (http_helpers::path_exists((String)pid_path))
			{
				pid = http_helpers::read_pid_file(tmem, pid_path);
			}
			if (pid <= 0) thread::sleep_ms(1);
		}
		assert(pid > 0);
		ulong stops_before = curl.stop_count;
		curl.stop();
		assert(curl.stop_count == stops_before + 1);
		assert(!curl.is_alive());
		sz stop_len = 0;
		assert(curl.read(&err_buffer[0], err_buffer.len, &stop_len) == AiHttpIoStatus.EOF);
		assert(http_helpers::test_waitpid_nohang(pid) == -1);
		assert(!http_helpers::path_exists(stop_config));
		assert(!http_helpers::path_exists(stop_body));
		assert(curl.temp_config_path.len == 0);
		assert(curl.temp_body_path.len == 0);

		Path stderr_script_path = tmp.write_text(
			tmem,
			"stderr_curl.sh",
			"#!/bin/sh\ni=0\nwhile [ \"$i\" -lt 400 ]; do\n  printf 'stderr line %s sk-bound-secret-566 xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx\\n' \"$i\" >&2\n  i=$((i+1))\ndone\nprintf 'HTTP/1.1 200 OK\\r\\n\\r\\n'\nexit 0\n"
		);
		assert(test_support::chmod_path((String)stderr_script_path, 0o755) == 0);
		curl.set_executable((String)stderr_script_path);
		assert(curl.start_request(&request));
		bool stderr_done = false;
		for (int attempt = 0; attempt < 3000 && !stderr_done; attempt++)
		{
			sz got                = 0;
			AiHttpIoStatus status = curl.read(&buffer[0], buffer.len, &got);
			if (status == AiHttpIoStatus.DATA) continue;
			if (status == AiHttpIoStatus.WOULD_BLOCK)
			{
				thread::sleep_ms(1);
				continue;
			}
			assert(status == AiHttpIoStatus.EOF);
			stderr_done = true;
		}
		assert(stderr_done);
		assert(curl.stderr_capture.len() <= (sz)AI_HTTP_DEFAULT_MAX_STDERR_BYTES);
		assert(!curl.stderr_capture.str_view().contains("sk-bound-secret-566"));
		assert(curl.stderr_capture.str_view().contains("[REDACTED]"));
		assert(curl.stderr_capture.len() > 0);

		request.destroy(tmem);
	};
}
fn void test_ai_http_heap_allocator_ownership_cleanup()
{
	const String ENV = "YUN_AI_TEST_HEAP_566";
	(void)env::clear_var(ENV);
	defer (void)env::clear_var(ENV);
	assert(env::set_var(ENV, "heap-secret-566"));
	AiRegistry registry;
	registry.init(mem);
	defer registry.destroy();
	registry.register_defaults();
	AiMessage[1] messages;
	messages[0] = ai_message_make(mem, AiRole.USER, "heap");
	defer http_helpers::destroy_messages(messages[0:1], mem);
	FakeHttpTransport fake;
	AiHttpClient client;
	http_helpers::setup_fake_client(&client, &fake, mem);
	defer http_helpers::teardown_fake_client(&client, &fake);
	String body = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"heap ok\"}}\n\n"
		"data: {\"type\":\"message_stop\"}\n\n";
	String response = http_helpers::http_response_sse(mem, body);
	http_helpers::push_chunked(&fake, response, 6);
	response.free(mem);
	AiProviderRequestInput input = http_helpers::provider_input(
		&registry,
		"anthropic",
		"heap-model",
		ENV,
		messages[0:1]
	);
	AiRequestRef ref = client.start_provider_request(&registry, &input, 1000);
	assert(ref.active());
	assert(client.pump(1000) > 0);
	assert(client.status == AiHttpStatus.DONE);
	List{AiEvent} events;
	events.init(mem);
	assert(http_helpers::drain_events(&client, &events) == 2);
	assert(events.get(0).text.compare_to("heap ok") == 0);
	assert(events.get(1).kind == AiEventKind.PROMPT_DONE);
	http_helpers::destroy_events(&events, mem);

	AiHttpRequest missing_request;
	AiError error;
	error.init();
	String secret       = "";
	AiProviderKind kind = AiProviderKind.OPENAI;
	input.provider_id = "missing";
	assert(!ai_provider_build_request(mem, &registry, &input, &missing_request, &secret, &kind, &error));
	assert(error.kind == AiErrorKind.CONFIG);
	http_helpers::cleanup_request_result(&missing_request, &secret, &error, mem);

	input.provider_id = "anthropic";
	input.model_id = "heap-model-2";
	AiHttpRequest other_request;
	error.init();
	assert(ai_provider_build_request(mem, &registry, &input, &other_request, &secret, &kind, &error));
	assert(secret.compare_to("heap-secret-566") == 0);
	http_helpers::cleanup_request_result(&other_request, &secret, &error, mem);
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

fn void test_ai_http_client_deadline_buffered_and_pump_budget()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_DEADLINE_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "deadline-secret-566"));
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
		AiLimits limits = ai_default_limits();
		limits.request_timeout_ms = 50;
		client.set_limits(limits);
		String body = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"late\"}}\n\n"
			"data: {\"type\":\"message_stop\"}\n\n";
		http_helpers::push_chunked(&fake, http_helpers::http_response_sse(tmem, body), 9);
		assert(client.start_provider_request(&registry, &input, 1000).active());
		assert(client.pump(2000) == 0);
		assert(client.status == AiHttpStatus.ERROR);
		assert(fake.cancel_count == 1);
		assert(fake.close_count == 1);
		List{AiEvent} events;
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.ERROR);
		assert(events.get(0).error.kind == AiErrorKind.TIMEOUT);
		assert(events.get(0).error.retryable);
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		client.set_limits(limits);
		String partial_body = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"early\"}}\n\n";
		http_helpers::push_chunked(&fake, http_helpers::http_response_sse(tmem, partial_body), 11);
		http_fake::fake_http_set_stall(&fake, true);
		assert(client.start_provider_request(&registry, &input, 1000).active());
		assert(client.pump(1000) > 0);
		assert(client.status == AiHttpStatus.ACTIVE);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.TEXT_DELTA);
		assert(events.get(0).text.compare_to("early") == 0);
		http_helpers::destroy_events(&events, tmem);
		String late_body = "data: {\"type\":\"message_stop\"}\n\n";
		http_fake::fake_http_push_chunk(&fake, http_helpers::http_response_sse(tmem, late_body));
		http_fake::fake_http_set_stall(&fake, false);
		assert(client.pump(1200) == 0);
		assert(client.status == AiHttpStatus.ERROR);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.ERROR);
		assert(events.get(0).error.kind == AiErrorKind.TIMEOUT);
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);

		http_helpers::setup_fake_client(&client, &fake, tmem);
		String header = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n";
		http_fake::fake_http_push_chunk(&fake, header);
		for (int i = 0; i < 600; i++) http_fake::fake_http_push_chunk(&fake, "abc");
		assert(client.start_provider_request(&registry, &input, 1000).active());
		sz first = client.pump(1000);
		assert(first == AI_HTTP_PUMP_MAX_CHUNKS);
		assert(first < 600);
		assert(client.status == AiHttpStatus.ACTIVE);
		sz second = client.pump(1000);
		assert(second == AI_HTTP_PUMP_MAX_CHUNKS);
		assert(client.status == AiHttpStatus.ACTIVE);
		http_helpers::teardown_fake_client(&client, &fake);
	};
}

fn void test_ai_http_client_set_transport_while_active()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_SWAP_TRANSPORT_566";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "swap-secret-566"));
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiMessage[1] messages;
		messages[0] = ai_message_make(tmem, AiRole.USER, "hi");
		defer http_helpers::destroy_messages(messages[0:1], tmem);
		AiProviderRequestInput input = http_helpers::provider_input(&registry, "anthropic", "m", ENV, messages[0:1]);
		FakeHttpTransport fake_a;
		FakeHttpTransport fake_b;
		http_fake::fake_http_init(&fake_a, tmem);
		http_fake::fake_http_init(&fake_b, tmem);
		defer http_fake::fake_http_free(&fake_a);
		defer http_fake::fake_http_free(&fake_b);
		AiHttpClient client;
		client.init(tmem);
		defer client.destroy();
		client.set_transport(http_fake::fake_http_transport(&fake_a));
		String partial_body = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"partial\"}}\n\n";
		http_helpers::push_chunked(&fake_a, http_helpers::http_response_sse(tmem, partial_body), 11);
		http_fake::fake_http_set_stall(&fake_a, true);
		assert(client.start_provider_request(&registry, &input, 1000).active());
		assert(client.pump(1000) > 0);
		assert(client.status == AiHttpStatus.ACTIVE);
		client.set_transport(http_fake::fake_http_transport(&fake_b));
		assert(fake_a.close_count == 1);
		assert(fake_a.closed);
		assert(client.status == AiHttpStatus.IDLE);
		assert(!client.active_request.active());
		assert(!client.stream_initialized);
		assert(!client.sse_initialized);
		assert(client.active_secret.len == 0);
		assert(!client.transport_engaged);
		assert(client.pump(1010) == 0);
		List{AiEvent} events;
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 1);
		assert(events.get(0).kind == AiEventKind.TEXT_DELTA);
		http_helpers::destroy_events(&events, tmem);

		String new_body = "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"new\"}}\n\n"
			"data: {\"type\":\"message_stop\"}\n\n";
		http_helpers::push_chunked(&fake_b, http_helpers::http_response_sse(tmem, new_body), 13);
		assert(client.start_provider_request(&registry, &input, 1020).active());
		assert(fake_b.start_count == 1);
		assert(client.pump(1020) > 0);
		assert(client.status == AiHttpStatus.DONE);
		assert(fake_b.close_count == 1);
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 2);
		assert(events.get(0).text.compare_to("new") == 0);
		assert(events.get(1).kind == AiEventKind.PROMPT_DONE);
		http_helpers::destroy_events(&events, tmem);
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

fn void test_ai_http_temp_collision_and_remove_failure()
{
	@pool()
	{
		ulong fixed_salt = 0x123456789abcdef0;
		ulong seed       = ai_http_temp_next_id();
		String collision = ai_http_temp_path_salted(tmem, "collide", fixed_salt, seed);
		assert(collision.len > 0);
		if (catch err = file::save(collision, "occupied"))
		{
			assert(false);
		}
		String out_path = "";
		String error    = "";
		assert(ai_http_temp_write_with_salt(tmem, "collide", "fresh", fixed_salt, seed, &out_path, &error));
		String default_path = ai_http_temp_path(tmem, "default", 1);
		assert(default_path.len > 0);
		assert(default_path.contains("yun-ai-default-"));
		assert(ai_http_temp_remove(&default_path, tmem));
		assert(default_path.len == 0);
		assert(out_path.len > 0);
		assert(out_path.compare_to(collision) != 0);
		assert(error.len == 0);
		assert(http_helpers::path_exists(collision));
		assert(http_helpers::path_exists(out_path));
		$if !env::WIN32:
			assert(http_helpers::file_mode(out_path) == 0o600);
		$endif
		char[]? collision_data = file::load(tmem, collision);
		if (catch err = collision_data)
		{
			assert(false);
		}
		else
		{
			assert(((String)collision_data).compare_to("occupied") == 0);
		}
		char[]? out_data = file::load(tmem, out_path);
		if (catch err = out_data)
		{
			assert(false);
		}
		else
		{
			assert(((String)out_data).compare_to("fresh") == 0);
		}
		String old_out = out_path.copy(tmem);
		assert(ai_http_temp_remove(&out_path, tmem));
		assert(out_path.len == 0);
		assert(!http_helpers::path_exists(old_out));
		assert(ai_http_temp_remove(&collision, tmem));
		assert(collision.len == 0);

		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-temp-remove");
		defer test_support::temp_dir_cleanup(&tmp);
		Path blocked_dir = tmp.make_dir(tmem, "blocked");
		Path child       = tmp.write_text(tmem, "blocked/child.txt", "x");
		assert(path::is_file(child));
		String blocked = ((String)blocked_dir).copy(tmem);
		assert(!ai_http_temp_remove(&blocked, tmem));
		assert(blocked.len > 0);
		assert(path::is_dir((Path)blocked));
		(void)path::rmtree(blocked_dir);
		assert(ai_http_temp_remove(&blocked, tmem));
		assert(blocked.len == 0);

		Path blocked_curl_dir = tmp.make_dir(tmem, "blocked-curl");
		Path curl_child       = tmp.write_text(tmem, "blocked-curl/child.txt", "x");
		assert(path::is_file(curl_child));
		AiCurlTransport curl;
		curl.init(tmem);
		defer curl.destroy();
		curl.temp_config_path = ((String)blocked_curl_dir).copy(tmem);
		ulong failures_before = curl.temp_cleanup_failures;
		curl.stop();
		assert(curl.temp_cleanup_failures > failures_before);
		assert(curl.temp_config_path.len > 0);
		assert(path::is_dir((Path)curl.temp_config_path));
		(void)path::rmtree(blocked_curl_dir);
		curl.stop();
		assert(curl.temp_config_path.len == 0);
		assert(!path::exists(blocked_curl_dir));
	};
}

fn void test_ai_http_stderr_tail_bounded_small_limit()
{
	@pool()
	{
		AiCurlTransport curl;
		curl.init(tmem);
		defer curl.destroy();
		AiLimits limits = ai_default_limits();
		limits.max_message_bytes = 16;
		curl.set_limits(limits);
		ai_curl_append_stderr_line(&curl, "sk-secret-0123456789abcdef");
		assert(curl.stderr_capture.len() <= 16);
		assert(curl.stderr_capture.len() > 0);
		assert(curl.stderr_capture.str_view().contains("[REDACTED]"));
		assert(!curl.stderr_capture.str_view().contains("sk-secret"));
		for (int i = 0; i < 8; i++)
		{
			ai_curl_append_stderr_line(&curl, "0123456789abcdef");
			assert(curl.stderr_capture.len() <= 16);
		}
		curl.stderr_capture.clear();
		ai_curl_append_stderr_line(&curl, "éééééééééé");
		assert(curl.stderr_capture.len() <= 16);
		assert(curl.stderr_capture.len() > 0);
		assert(acp_valid_utf8(curl.stderr_capture.str_view().ptr[0:curl.stderr_capture.len()]));
	};
}
fn void test_ai_http_client_full_terminal_queue_preserves_limit_failure()
{
	@pool()
	{
		const String ENV = "YUN_AI_TEST_QUEUE_TERMINAL_547";
		(void)env::clear_var(ENV);
		defer (void)env::clear_var(ENV);
		assert(env::set_var(ENV, "queue-terminal-secret"));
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
			"claude-queue",
			ENV,
			messages[0:1]
		);
		FakeHttpTransport fake;
		AiHttpClient client;
		http_helpers::setup_fake_client(&client, &fake, tmem);
		AiLimits limits = ai_default_limits();
		limits.event_capacity = 2;
		client.set_limits(limits);
		AiEvent old_one = ai_event_make(AiEventKind.ERROR);
		old_one.request_id = 1;
		old_one.error.set(tmem, AiErrorKind.RPC, 0, false, "old terminal one");
		assert(client.events.push(old_one));
		AiEvent old_two = ai_event_make(AiEventKind.ERROR);
		old_two.request_id = 2;
		old_two.error.set(tmem, AiErrorKind.RPC, 0, false, "old terminal two");
		assert(client.events.push(old_two));
		assert(client.events.len() == 2);
		http_helpers::push_chunked(
			&fake,
			http_helpers::http_response_sse(tmem, "data: {\"type\":\"message_stop\"}\n\n"),
			17
		);
		AiRequestRef ref = client.start_provider_request(&registry, &input, 1000);
		assert(ref.active());
		assert(client.pump(1000) > 0);
		assert(client.status == AiHttpStatus.ERROR);
		assert(client.events.len() == 2);
		assert(client.dropped_events() == 1);
		List{AiEvent} events;
		events.init(tmem);
		assert(http_helpers::drain_events(&client, &events) == 2);
		assert(client.events.len() == 0);
		assert(events.get(0).kind == AiEventKind.ERROR);
		assert(events.get(0).request_id == 2);
		assert(events.get(0).error.message.compare_to("old terminal two") == 0);
		assert(events.get(1).kind == AiEventKind.ERROR);
		assert(events.get(1).request_id == ref.id);
		assert(events.get(1).generation == ref.generation);
		assert(events.get(1).error.kind == AiErrorKind.LIMIT);
		assert(events.get(1).error.message.contains("queue"));
		http_helpers::destroy_events(&events, tmem);
		http_helpers::teardown_fake_client(&client, &fake);
	};
}
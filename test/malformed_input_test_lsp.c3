module yun::malformed_input @test;

import std::collections::object;
import std::encoding::json;
import yun::lsp;
import yun::lsp::fake;
import yun::test_support;

fn void test_lsp_client_ignores_non_object_messages()
{
	@pool()
	{
		LspClient client;
		client.init(tmem, "c", "file:///root");
		client.pending.push({ .id = 1, .method = "textDocument/hover".copy(tmem) });
		String[] messages = { "", "{", "[]", "\"text\"", "42", "true", "null", "{\"id\":1,\"result\":}" };
		foreach (String message : messages)
		{
			client.handle_message(message);
			assert(client.pending.len() == 1, "non-object message changed pending state: %s", message);
			assert(client.responses.len() == 0);
			assert(client.notifications.len() == 0);
			assert(client.last_error.len == 0);
		}
		client.destroy();
	};
}

fn void test_lsp_client_handles_invalid_utf8_payloads()
{
	@pool()
	{
		LspClient client;
		client.init(tmem, "c", "file:///root");
		String body    = "{\"method\":\"textDocument/publishDiagnostics\",\"params\":{\"uri\":\"file:///a\xFF.c\",\"diagnostics\":[]}}";
		String frame   = lsp::jsonrpc_encode(tmem, body);
		usz consumed   = 0;
		String? parsed = lsp::jsonrpc_try_parse(frame.ptr[0:frame.len], &consumed);
		bool failed    = false;
		if (catch err = parsed)
		{
			failed = true;
		}
		else
		{
			String parsed_body = parsed;
			assert(parsed_body.compare_to(body) == 0);
		}
		assert(!failed);
		assert(consumed == frame.len);

		client.handle_message(body);
		assert(client.notifications.len() == 1);
		assert(client.notifications[0].method.compare_to("textDocument/publishDiagnostics") == 0);
		client.clear_notifications();

		client.handle_message("{\xFF}");
		assert(client.notifications.len() == 0);
		assert(client.responses.len() == 0);
		assert(client.pending.len() == 0);
		client.destroy();
	};
}

fn void test_lsp_client_ignores_non_string_methods()
{
	@pool()
	{
		FakeTransport fake_ctx;
		fake::fake_init(&fake_ctx, tmem);
		LspClient client;
		client.init(tmem, "c", "file:///root");
		client.transport = fake::fake_transport(&fake_ctx);
		client.pending.push({ .id = 1, .method = "textDocument/hover".copy(tmem) });
		String[] messages = {
			"{\"method\":42}",
			"{\"method\":null}",
			"{\"method\":[]}",
			"{\"method\":{}}",
			"{\"id\":7,\"method\":42,\"params\":{}}",
			"{\"id\":7,\"method\":[],\"params\":[]}"
		};
		foreach (String message : messages)
		{
			client.handle_message(message);
			assert(client.pending.len() == 1, "non-string method changed pending state: %s", message);
			assert(client.responses.len() == 0);
			assert(client.notifications.len() == 0);
			assert(fake_ctx.written.len() == 0);
		}
		client.destroy();
		fake::fake_free(&fake_ctx);
	};
}

fn void test_lsp_client_handles_unknown_result_shapes()
{
	@pool()
	{
		LspClient client;
		client.init(tmem, "c", "file:///root");
		client.pending.push({ .id = 1, .method = "textDocument/hover".copy(tmem) });
		client.handle_message("{\"id\":1,\"result\":[]}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 1);
		assert(!client.responses[0].is_error);

		client.pending.push({ .id = 2, .method = "textDocument/hover".copy(tmem) });
		client.handle_message("{\"id\":2}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 2);
		assert(!client.responses[1].is_error);

		client.pending.push({ .id = 3, .method = "textDocument/completion".copy(tmem) });
		client.handle_message("{\"id\":3,\"result\":null}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 3);
		assert(!client.responses[2].is_error);

		client.pending.push({ .id = 4, .method = "textDocument/hover".copy(tmem) });
		client.handle_message("{\"id\":4,\"error\":null}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 4);
		assert(client.responses[3].is_error);
		assert(client.last_error.contains("textDocument/hover"));
		client.destroy();
	};
}

fn void test_lsp_client_handles_malformed_error_shapes()
{
	@pool()
	{
		LspClient client;
		client.init(tmem, "c", "file:///root");

		client.pending.push({ .id = 1, .method = "textDocument/hover".copy(tmem) });
		client.handle_message("{\"id\":1,\"error\":\"boom\"}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 1);
		assert(client.responses[0].is_error);
		assert(client.responses[0].id == 1);
		assert(client.last_error.contains("textDocument/hover"));

		client.pending.push({ .id = 2, .method = "textDocument/completion".copy(tmem) });
		client.handle_message("{\"id\":2,\"error\":42}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 2);
		assert(client.responses[1].is_error);
		assert(client.last_error.contains("textDocument/completion"));

		client.pending.push({ .id = 3, .method = "textDocument/definition".copy(tmem) });
		client.handle_message("{\"id\":3,\"error\":{\"code\":\"bad\",\"message\":false}}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 3);
		assert(client.responses[2].is_error);
		assert(client.last_error.contains("textDocument/definition"));

		client.pending.push({ .id = 4, .method = "initialize".copy(tmem) });
		client.handle_message("{\"id\":4,\"error\":[]}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 3);
		assert(client.status == LspStatus.ERROR);
		assert(client.init_failures == 1);
		assert(client.last_error.contains("initialize"));
		client.destroy();
	};
}

fn void test_lsp_client_handles_malformed_capabilities()
{
	@pool()
	{
		LspClient client;
		client.init(tmem, "c", "file:///root");

		client.pending.push({ .id = 1, .method = "initialize".copy(tmem) });
		client.handle_message("{\"id\":1,\"result\":{\"capabilities\":\"bad\"}}");
		assert(client.pending.len() == 0);
		assert(client.handshake_done);
		assert(!client.caps.hover && !client.caps.definition && !client.caps.completion);
		assert(client.caps.trigger_characters.len() == 0);
		assert(client.caps.semantic_token_types.len() == 0);

		client.pending.push({ .id = 2, .method = "initialize".copy(tmem) });
		client.handle_message("{\"id\":2,\"result\":[]}");
		assert(client.pending.len() == 0);
		assert(client.handshake_done);
		assert(!client.caps.hover && !client.caps.definition && !client.caps.completion);

		client.pending.push({ .id = 3, .method = "initialize".copy(tmem) });
		client.handle_message(
			"{\"id\":3,\"result\":{\"capabilities\":{\"completionProvider\":42,\"renameProvider\":\"bad\",\"semanticTokensProvider\":[]}}}"
		);
		assert(client.pending.len() == 0);
		assert(client.handshake_done);
		assert(client.caps.trigger_characters.len() == 0);
		assert(client.caps.semantic_token_types.len() == 0);

		client.pending.push({ .id = 4, .method = "initialize".copy(tmem) });
		client.handle_message(
			"{\"id\":4,\"result\":{\"capabilities\":{\"completionProvider\":{\"triggerCharacters\":42},\"semanticTokensProvider\":{\"legend\":42}}}}"
		);
		assert(client.pending.len() == 0);
		assert(client.handshake_done);
		assert(client.caps.trigger_characters.len() == 0);
		assert(client.caps.semantic_token_types.len() == 0);
		client.destroy();
	};
}

fn void test_lsp_client_handles_malformed_server_requests()
{
	@pool()
	{
		FakeTransport fake_ctx;
		fake::fake_init(&fake_ctx, tmem);
		LspClient client;
		client.init(tmem, "c", "file:///root");
		client.transport = fake::fake_transport(&fake_ctx);

		client.handle_message("{\"id\":1,\"method\":\"workspace/configuration\",\"params\":42}");
		assert(fake_ctx.written.len() == 1);
		assert(fake_ctx.written[0].contains("\"id\":1"));
		assert(fake_ctx.written[0].contains("\"result\":[]"));

		client.handle_message("{\"id\":2,\"method\":\"workspace/configuration\",\"params\":[]}");
		assert(fake_ctx.written.len() == 2);
		assert(fake_ctx.written[1].contains("\"result\":[]"));

		client.handle_message("{\"id\":3,\"method\":\"workspace/configuration\",\"params\":{\"items\":{}}}");
		assert(fake_ctx.written.len() == 3);
		assert(fake_ctx.written[2].contains("\"result\":[]"));

		client.handle_message("{\"id\":4,\"method\":\"workspace/configuration\",\"params\":{\"items\":[{},{}]}}");
		assert(fake_ctx.written.len() == 4);
		assert(fake_ctx.written[3].contains("\"result\":[{},{}]"));

		client.handle_message("{\"id\":2147483648,\"method\":\"client/registerCapability\",\"params\":{}}");
		assert(fake_ctx.written.len() == 5);
		assert(fake_ctx.written[4].contains("\"id\":2147483648"));
		assert(fake_ctx.written[4].contains("\"result\":null"));
		client.destroy();
		fake::fake_free(&fake_ctx);
	};
}

fn void test_lsp_client_rejects_malformed_response_ids()
{
	@pool()
	{
		LspClient client;
		client.init(tmem, "c", "file:///root");
		client.pending.push({ .id = 1, .method = "textDocument/hover".copy(tmem) });
		String[] messages = {
			"{\"id\":\"1\",\"result\":{}}",
			"{\"id\":1.5,\"result\":{}}",
			"{\"id\":true,\"result\":{}}",
			"{\"id\":null,\"result\":{}}",
			"{\"id\":[],\"result\":{}}",
			"{\"id\":2147483648,\"result\":{}}",
			"{\"id\":-2147483649,\"result\":{}}",
			"{\"id\":999,\"result\":{}}"
		};
		foreach (String message : messages)
		{
			client.handle_message(message);
			assert(client.pending.len() == 1, "malformed response id changed pending state: %s", message);
			assert(client.responses.len() == 0);
			assert(client.notifications.len() == 0);
		}
		client.pending.push({ .id = -2147483648, .method = "textDocument/definition".copy(tmem) });
		client.handle_message("{\"id\":2147483648,\"result\":{}}");
		assert(client.pending.len() == 2);
		assert(client.responses.len() == 0);
		client.destroy();
	};
}

fn void test_lsp_diagnostics_ignore_malformed_payloads()
{
	test_support::reset_lsp();
	defer test_support::reset_lsp();
	@pool()
	{
		Lsp lsp;
		lsp.init(tmem, null);

		Object*? array_params = json::parse(tmem, "[]");
		if (catch err = array_params)
		{
			test_support::fail("test setup: could not parse malformed diagnostics parameters");
			return;
		}
		Object* first = array_params;
		lsp.handle_notification("textDocument/publishDiagnostics", first);
		first.free();
		assert(lsp.diag_files.len() == 0);

		Object*? range_params = json::parse(
			tmem,
			"{\"uri\":\"file:///a.c\",\"diagnostics\":[{\"range\":42,\"message\":\"x\"}]}"
		);
		if (catch err = range_params)
		{
			test_support::fail("test setup: could not parse malformed diagnostic range");
			return;
		}
		Object* second = range_params;
		lsp.handle_notification("textDocument/publishDiagnostics", second);
		second.free();
		assert(lsp.diag_files.len() == 1);
		assert(lsp.diag_files[0].diags.len() == 1);
		assert(lsp.diag_files[0].diags[0].message.compare_to("x") == 0);
		assert(lsp.diag_files[0].diags[0].start_line == 0);
		assert(lsp.diag_files[0].diags[0].end_line == 0);

		Object*? edge_params = json::parse(
			tmem,
			"{\"uri\":\"file:///a.c\",\"diagnostics\":[{\"range\":{\"start\":42,\"end\":\"bad\"},\"message\":\"y\"}]}"
		);
		if (catch err = edge_params)
		{
			test_support::fail("test setup: could not parse malformed diagnostic endpoints");
			return;
		}
		Object* third = edge_params;
		lsp.handle_notification("textDocument/publishDiagnostics", third);
		third.free();
		assert(lsp.diag_files.len() == 1);
		assert(lsp.diag_files[0].diags.len() == 1);
		assert(lsp.diag_files[0].diags[0].message.compare_to("y") == 0);
		assert(lsp.diag_files[0].diags[0].start_line == 0);
		assert(lsp.diag_files[0].diags[0].end_line == 0);

		Object*? uri_params = json::parse(tmem, "{\"uri\":42,\"diagnostics\":[]}");
		if (catch err = uri_params)
		{
			test_support::fail("test setup: could not parse invalid diagnostic uri");
			return;
		}
		Object* fourth = uri_params;
		lsp.handle_notification("textDocument/publishDiagnostics", fourth);
		fourth.free();
		assert(lsp.diag_files.len() == 1);
		lsp.destroy();
	};
}
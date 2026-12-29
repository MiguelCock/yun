module yun::lsp @test;

import std::collections::list;
import std::collections::object;
import yun::lsp::fake;
import yun::test_support;
import yun::text;

fn void test_fake_stdio_initialize_request_and_document_lifecycle()
{
	test_support::reset_lsp();
	defer test_support::reset_lsp();
	@pool()
	{
		Lsp lsp;
		lsp.init(tmem, null);

		FakeTransport ft;
		fake::fake_init(&ft, tmem);
		LspClient* client = fake::fake_client(tmem);
		client.status = LspStatus.STARTING;
		client.transport = fake::fake_transport(&ft);
		lsp.clients.push(client);

		Object* init_params   = lsp_initialize_params(tmem, "file:///root");
		LspRequestRef request = client.send_request("initialize", init_params);
		assert(request.id == 1);
		assert(ft.written.len() == 1);
		assert(ft.written[0].contains("Content-Length: "));
		assert(ft.written[0].contains("\"method\":\"initialize\""));

		PieceTable table;
		table.init_from_buffer(tmem, "int main() {}\n");
		lsp.handle_open("/project/a.c", &table);
		assert(lsp.docs.len() == 1);
		assert(!lsp.docs[0].opened);
		assert(fake::fake_written_count(&ft, "textDocument/didOpen") == 0);

		fake::fake_queue(
			client,
			"{\"id\":1,\"result\":{\"capabilities\":{\"definitionProvider\":true,\"completionProvider\":{}}}}"
		);
		lsp.update(0.0);
		assert(client.handshake_done);
		assert(client.initialized_sent);
		assert(client.status == LspStatus.READY);
		assert(client.init_failures == 0);
		assert(client.backoff == 0.0);
		assert(client.caps.definition);
		assert(client.caps.completion);
		assert(fake::fake_written_count(&ft, "\"method\":\"initialized\"") == 1);
		assert(fake::fake_written_count(&ft, "textDocument/didOpen") == 1);
		assert(lsp.docs[0].opened);

		PieceTable changed;
		changed.init_from_buffer(tmem, "int main() { return 0; }\n");
		lsp.handle_change("/project/a.c", &changed);
		assert(lsp.docs[0].version == 2);
		assert(fake::fake_written_count(&ft, "textDocument/didChange") == 1);
		assert(ft.written[ft.written.len() - 1].contains("\"version\":2"));

		assert(lsp.request_definition("/project/a.c", &changed, 0));
		int definition_id = client.pending[client.pending.len() - 1].id;
		fake::fake_queue(
			client,
			string::format(
				tmem,
				"{\"id\":%d,\"result\":[{\"uri\":\"file:///project/a.c\",\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":1}}}]}",
				definition_id
			)
		);
		lsp.update(0.0);
		List{DefinitionTarget} defs;
		defs.init(tmem);
		assert(lsp.take_definition(&defs));
		assert(defs.len() == 1);
		assert(defs[0].path.compare_to("/project/a.c") == 0);
		fake::clear_targets(&defs);
		defs.free();

		assert(lsp.request_completion("/project/a.c", &changed, 0, 1, ""));
		int completion_id = client.pending[client.pending.len() - 1].id;
		fake::fake_queue(
			client,
			string::format(
				tmem,
				"{\"id\":%d,\"error\":{\"code\":-32601,\"message\":\"completion unavailable\"}}",
				completion_id
			)
		);
		lsp.update(0.0);
		List{CompletionItem} items = { };
		bool incomplete            = true;
		assert(lsp.take_completion(&items, &incomplete));
		assert(items.len() == 0);
		assert(!incomplete);
		assert(client.last_error.contains("completion unavailable"));
		items.free();

		lsp.mark_language_reopen("c");
		assert(!lsp.docs[0].opened);
		assert(lsp.docs[0].version == 3);
		lsp.update(0.0);
		assert(lsp.docs[0].opened);
		assert(fake::fake_written_count(&ft, "textDocument/didOpen") == 2);

		lsp.handle_close("/project/a.c");
		assert(lsp.docs.len() == 0);
		assert(fake::fake_written_count(&ft, "textDocument/didClose") == 1);

		table.destroy();
		changed.destroy();
		lsp.destroy();
		fake::fake_free(&ft);
	};
}

fn void test_fake_stdio_shutdown_sends_exit_and_clears_documents()
{
	test_support::reset_lsp();
	defer test_support::reset_lsp();
	@pool()
	{
		Lsp lsp;
		lsp.init(tmem, null);

		FakeTransport ft;
		fake::fake_init(&ft, tmem);
		LspClient* client = fake::fake_client(tmem);
		client.transport = fake::fake_transport(&ft);
		client.caps.hover = true;
		lsp.clients.push(client);

		PieceTable table;
		table.init_from_buffer(tmem, "int main() {}\n");
		lsp.handle_open("/project/a.c", &table);
		lsp.update(0.0);
		assert(lsp.docs.len() == 1);
		assert(lsp.docs[0].opened);
		assert(fake::fake_written_count(&ft, "textDocument/didOpen") == 1);
		assert(lsp.status_text().compare_to("LSP: 1/1") == 0);
		fake::fake_clear_written(&ft);

		lsp.shutdown_all();
		assert(lsp.clients.len() == 0);
		assert(lsp.docs.len() == 0);
		assert(fake::fake_written_count(&ft, "\"method\":\"exit\"") == 1);
		assert(lsp.status_text().compare_to("LSP: off") == 0);

		table.destroy();
		lsp.destroy();
		fake::fake_free(&ft);
	};
}

fn void test_initialize_error_backoff_and_stop()
{
	test_support::reset_lsp();
	defer test_support::reset_lsp();
	@pool()
	{
		Lsp lsp;
		lsp.init(tmem, null);

		LspClient* client = fake::fake_client(tmem);
		client.status = LspStatus.STARTING;
		client.pending.push({ .id = 1, .method = "initialize".copy(tmem) });
		client.handle_message("{\"id\":1,\"error\":{\"code\":-32603,\"message\":\"init failed\"}}");
		assert(client.status == LspStatus.ERROR);
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 0);
		assert(client.last_error.contains("init failed"));
		assert(client.init_failures == 1);

		client.argv.push("yun-missing-lsp-binary-477".copy(tmem));
		lsp.clients.push(client);

		PieceTable table;
		table.init_from_buffer(tmem, "int main() {}");
		lsp.handle_open("/project/a.c", &table);
		assert(lsp.docs.len() == 1);

		lsp.update(100.0);
		assert(client.status == LspStatus.ERROR);
		assert(client.backoff == 1.0);
		assert(client.restart_at == 101.0);
		assert(client.restart_scheduled);
		assert(client.init_failures == 1);

		lsp.update(100.5);
		assert(client.backoff == 1.0);
		assert(client.restart_at == 101.0);
		assert(client.init_failures == 1);

		lsp.update(101.0);
		assert(client.status == LspStatus.ERROR);
		assert(client.backoff == 2.0);
		assert(client.restart_at == 103.0);
		assert(client.restart_scheduled);
		assert(client.init_failures == 2);

		lsp.update(103.0);
		assert(client.status == LspStatus.ERROR);
		assert(client.backoff == 4.0);
		assert(client.restart_at == 107.0);
		assert(client.init_failures == 3);

		lsp.update(107.0);
		assert(client.status == LspStatus.ERROR);
		assert(client.backoff == 8.0);
		assert(client.restart_at == 115.0);
		assert(client.init_failures == 4);

		lsp.update(115.0);
		assert(client.status == LspStatus.STOPPED);
		assert(client.init_failures == 5);
		assert(!client.restart_scheduled);
		assert(client.restart_at == 0.0);
		lsp.update(200.0);
		assert(client.status == LspStatus.STOPPED);
		assert(lsp.docs.len() == 1);
		assert(lsp.docs[0].table == &table);
		assert(table.slice(0, table.length(), tmem).compare_to("int main() {}") == 0);

		table.destroy();
		lsp.destroy();
	};
}
module yun::lsp @test;

import std::collections::list;
import std::collections::object;
import yun::lsp::fake;
import yun::test_support;
import yun::text;

fn void test_document_text_retained_before_client_is_ready()
{
	test_support::reset_lsp();
	defer test_support::reset_lsp();
	@pool()
	{
		Lsp lsp;
		lsp.init(tmem, null);

		PieceTable table;
		table.init_from_buffer(tmem, "fn void first() {}");
		lsp.handle_open("/project/src/first.c3", &table);
		assert(lsp.docs.len() == 1);
		assert(!lsp.docs[0].opened);
		assert(lsp.docs[0].table == &table);

		PieceTable changed;
		changed.init_from_buffer(tmem, "fn void second() {}");
		lsp.handle_change("/project/src/first.c3", &changed);
		assert(lsp.docs.len() == 1);
		assert(lsp.docs[0].version == 2);
		assert(!lsp.docs[0].opened);
		assert(lsp.docs[0].table == &changed);
		assert(changed.slice(0, changed.length(), tmem).compare_to("fn void second() {}") == 0);

		lsp.destroy();
		table.destroy();
		changed.destroy();
	};
}

fn void test_client_rejects_stale_generation_response()
{
	@pool()
	{
		FakeTransport fake_ctx;
		fake::fake_init(&fake_ctx, tmem);

		LspClient client;
		client.init(tmem, "c", "file:///root");
		client.transport = fake::fake_transport(&fake_ctx);

		Object* params        = lsp_document_position_params(tmem, "file:///a.c", 0, 0);
		LspRequestRef request = client.send_request("textDocument/hover", params);
		assert(request.id == 1);
		assert(client.pending.len() == 1);
		assert(client.pending[0].generation == client.generation);

		client.generation++;
		client.handle_message("{\"id\":1,\"result\":{\"contents\":\"stale\"}}");
		assert(client.responses.len() == 0);
		assert(client.pending.len() == 1);

		client.handle_message("{\"id\":1,\"error\":{\"code\":-32601,\"message\":\"stale error\"}}");
		assert(client.responses.len() == 0);
		assert(client.pending.len() == 1);

		client.destroy();
		fake::fake_free(&fake_ctx);
	};
}

fn void test_client_rejects_non_numeric_response_id()
{
	@pool()
	{
		LspClient client;
		client.init(tmem, "c", "file:///root");
		client.pending.push({ .id = 3, .method = "textDocument/hover".copy(tmem) });

		client.handle_message("{\"id\":\"3\",\"result\":{\"contents\":\"wrong\"}}");
		assert(client.responses.len() == 0);
		assert(client.pending.len() == 1);

		client.destroy();
	};
}

fn void test_responses_do_not_cross_clients()
{
	test_support::reset_lsp();
	defer test_support::reset_lsp();
	@pool()
	{
		Lsp lsp;
		lsp.init(tmem, null);

		FakeTransport fa;
		fake::fake_init(&fa, tmem);
		FakeTransport fb;
		fake::fake_init(&fb, tmem);
		LspClient* a = fake::fake_client(tmem);
		LspClient* b = fake::fake_client(tmem);
		a.transport = fake::fake_transport(&fa);
		b.transport = fake::fake_transport(&fb);
		a.caps.definition = true;
		b.caps.definition = true;
		lsp.clients.push(a);
		lsp.clients.push(b);

		PieceTable table;
		table.init_from_buffer(tmem, "fn void main() {}");
		assert(lsp.request_definition("/project/a.c", &table, 0));

		Object* b_params = lsp_document_position_params(tmem, "file:///project/b.c", 0, 0);
		b.send_request("textDocument/definition", b_params);
		assert(b.pending.len() == 1);
		assert(b.pending[0].id == 1);

		b.handle_message(
			"{\"id\":1,\"result\":[{\"uri\":\"file:///project/b.c\",\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":1}}}]}"
		);
		lsp.update(0.0);
		List{DefinitionTarget} defs;
		defs.init(tmem);
		assert(!lsp.take_definition(&defs));

		a.handle_message(
			"{\"id\":1,\"result\":[{\"uri\":\"file:///project/a.c\",\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":1}}}]}"
		);
		lsp.update(0.0);
		assert(lsp.take_definition(&defs));
		assert(defs.len() == 1);
		assert(defs[0].path.compare_to("/project/a.c") == 0);
		fake::clear_targets(&defs);
		defs.free();

		table.destroy();
		lsp.destroy();
		fake::fake_free(&fa);
		fake::fake_free(&fb);
	};
}

fn void test_responses_reject_stale_generation()
{
	test_support::reset_lsp();
	defer test_support::reset_lsp();
	@pool()
	{
		Lsp lsp;
		lsp.init(tmem, null);

		FakeTransport fa;
		fake::fake_init(&fa, tmem);
		LspClient* a = fake::fake_client(tmem);
		a.transport = fake::fake_transport(&fa);
		a.caps.definition = true;
		lsp.clients.push(a);

		PieceTable table;
		table.init_from_buffer(tmem, "fn void main() {}");
		assert(lsp.request_definition("/project/a.c", &table, 0));

		a.generation++;
		fake::fake_response(
			a,
			1,
			"textDocument/definition",
			"{\"result\":[{\"uri\":\"file:///project/a.c\",\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":1}}}]}"
		);
		lsp.update(0.0);
		List{DefinitionTarget} defs;
		defs.init(tmem);
		assert(lsp.take_definition(&defs));
		assert(defs.len() == 0);
		assert(!lsp_request_active(lsp.definition_request));
		defs.free();

		table.destroy();
		lsp.destroy();
		fake::fake_free(&fa);
	};
}

fn void test_error_response_resolves_completion()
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
		client.caps.completion = true;
		lsp.clients.push(client);

		PieceTable table;
		table.init_from_buffer(tmem, "int x;");
		lsp.handle_open("/project/a.c", &table);
		assert(lsp.docs.len() == 1);
		assert(lsp.request_completion("/project/a.c", &table, 0, 1, ""));

		client.handle_message("{\"id\":1,\"error\":{\"code\":-32601,\"message\":\"completion unavailable\"}}");
		assert(client.pending.len() == 0);
		assert(client.responses.len() == 1);
		assert(client.responses[0].is_error);
		assert(client.last_error.contains("completion unavailable"));

		lsp.update(0.0);
		List{CompletionItem} items = { };
		bool incomplete            = true;
		assert(lsp.take_completion(&items, &incomplete));
		assert(items.len() == 0);
		assert(!incomplete);
		items.free();

		table.destroy();
		lsp.destroy();
		fake::fake_free(&ft);
	};
}

fn void test_formatting_discards_stale_result()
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
		client.caps.formatting = true;
		lsp.clients.push(client);

		PieceTable table;
		table.init_from_buffer(tmem, "int main(){}\n");
		lsp.handle_open("/project/a.c", &table);
		assert(lsp.docs.len() == 1);
		assert(lsp.docs[0].version == 1);
		assert(lsp.request_formatting("/project/a.c"));

		PieceTable changed;
		changed.init_from_buffer(tmem, "int main() { return 0; }\n");
		lsp.handle_change("/project/a.c", &changed);
		assert(lsp.docs[0].version == 2);

		client.handle_message(
			"{\"id\":1,\"result\":[{\"newText\":\"stale\",\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":1}}}]}"
		);
		lsp.update(0.0);
		List{FormattingEdit} edits = { };
		String path                = "";
		assert(!lsp.take_formatting(&edits, &path));

		assert(lsp.request_formatting("/project/a.c"));
		client.handle_message(
			"{\"id\":2,\"result\":[{\"newText\":\"fresh\",\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":1}}}]}"
		);
		lsp.update(0.0);
		assert(lsp.take_formatting(&edits, &path));
		assert(path.compare_to("/project/a.c") == 0);
		assert(edits.len() == 1);
		assert(edits[0].new_text.compare_to("fresh") == 0);
		for (sz i = 0; i < edits.len(); i++) edits[i].new_text.free(tmem);
		edits.free();
		path.free(tmem);

		assert(lsp.request_formatting("/project/a.c"));
		client.handle_message(
			"{\"id\":3,\"result\":[{\"newText\":\"also stale\",\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":1}}}]}"
		);
		lsp.update(0.0);
		PieceTable newer;
		newer.init_from_buffer(tmem, "int main() { return 1; }\n");
		lsp.handle_change("/project/a.c", &newer);
		List{FormattingEdit} stale_edits = { };
		String stale_path                = "";
		assert(!lsp.take_formatting(&stale_edits, &stale_path));

		assert(lsp.request_formatting("/project/a.c"));
		client.handle_message(
			"{\"id\":4,\"result\":[{\"newText\":\"old doc\",\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":1}}}]}"
		);
		lsp.handle_close("/project/a.c");
		PieceTable reopened;
		reopened.init_from_buffer(tmem, "int main(){}\n");
		lsp.handle_open("/project/a.c", &reopened);
		assert(lsp.docs.len() == 1);
		lsp.update(0.0);
		List{FormattingEdit} reopened_edits = { };
		String reopened_path                = "";
		assert(!lsp.take_formatting(&reopened_edits, &reopened_path));

		table.destroy();
		changed.destroy();
		newer.destroy();
		reopened.destroy();
		lsp.destroy();
		fake::fake_free(&ft);
	};
}
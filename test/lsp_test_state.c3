module yun::lsp @test;

import std::collections::list;
import std::collections::object;
import std::encoding::json;
import yun::lsp::fake;
import yun::test_support;

fn void test_response_state_updates()
{
	test_support::reset_lsp();
	defer test_support::reset_lsp();
	@pool()
	{
		Lsp lsp;
		lsp.init(tmem, null);
		LspClient* client = fake::fake_client(tmem);
		lsp.clients.push(client);

		fake::fake_response(
			client,
			1,
			"textDocument/references",
			"{\"result\":[{\"uri\":\"file:///a.sol\",\"range\":{\"start\":{\"line\":1,\"character\":2},\"end\":{\"line\":1,\"character\":5}}}]}"
		);
		lsp.references_request = { .owner = client.owner_id, .generation = client.generation, .id = 1 };
		lsp.update(0.0);
		List{DefinitionTarget} refs;
		refs.init(tmem);
		assert(lsp.take_references(&refs));
		assert(refs.len() == 1);
		assert(refs[0].path.compare_to("/a.sol") == 0);
		fake::clear_targets(&refs);
		refs.free();

		fake::fake_response(
			client,
			2,
			"textDocument/prepareRename",
			"{\"result\":{\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":3}},\"placeholder\":\"old\"}}"
		);
		lsp.prepare_rename_request = { .owner = client.owner_id, .generation = client.generation, .id = 2 };
		lsp.update(0.0);
		String placeholder = "";
		assert(lsp.take_prepare_rename(&placeholder));
		assert(placeholder.compare_to("old") == 0);
		placeholder.free(tmem);

		fake::fake_response(
			client,
			3,
			"textDocument/rename",
			"{\"result\":{\"changes\":{\"file:///a.sol\":[{\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":3}},\"newText\":\"new\"}]}}}"
		);
		lsp.rename_request = { .owner = client.owner_id, .generation = client.generation, .id = 3 };
		lsp.update(0.0);
		WorkspaceEdit rename_edit = { };
		assert(lsp.take_rename(&rename_edit));
		assert(rename_edit.files.len() == 1);
		assert(rename_edit.files[0].edits[0].new_text.compare_to("new") == 0);
		lsp_workspace_edit_free(&rename_edit, tmem);

		fake::fake_response(
			client,
			4,
			"textDocument/codeAction",
			"{\"result\":[{\"title\":\"Fix\",\"edit\":{\"changes\":{\"file:///a.sol\":[{\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":1}},\"newText\":\"x\"}]}}}]}"
		);
		lsp.code_action_request = { .owner = client.owner_id, .generation = client.generation, .id = 4 };
		lsp.update(0.0);
		List{CodeActionItem} actions;
		actions.init(tmem);
		assert(lsp.take_code_actions(&actions));
		assert(actions.len() == 1);
		assert(actions[0].title.compare_to("Fix") == 0);
		lsp_code_action_free(&actions[0], tmem);
		actions.free();

		fake::fake_response(
			client,
			5,
			"textDocument/signatureHelp",
			"{\"result\":{\"signatures\":[{\"label\":\"f(a: i32)\"}],\"activeSignature\":0,\"activeParameter\":0}}"
		);
		lsp.signature_path = "/a.sol".copy(tmem);
		lsp.signature_offset = 7;
		lsp.signature_request = { .owner = client.owner_id, .generation = client.generation, .id = 5 };
		lsp.update(0.0);
		assert(lsp.signature_valid("/a.sol", 7));
		assert(lsp.signature_message().compare_to("f(a: i32)") == 0);

		lsp.document_symbol_path = "/a.sol".copy(tmem);
		fake::fake_response(
			client,
			6,
			"textDocument/documentSymbol",
			"{\"result\":[{\"name\":\"main\",\"kind\":12,\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":1,\"character\":1}},\"selectionRange\":{\"start\":{\"line\":0,\"character\":5},\"end\":{\"line\":0,\"character\":9}}}]}"
		);
		lsp.document_symbol_request = { .owner = client.owner_id, .generation = client.generation, .id = 6 };
		lsp.update(0.0);
		String symbol_path = "";
		List{LspSymbol} symbols;
		symbols.init(tmem);
		assert(lsp.take_document_symbols(&symbol_path, &symbols));
		assert(symbol_path.compare_to("/a.sol") == 0);
		assert(symbols.len() == 1);
		assert(symbols[0].name.compare_to("main") == 0);
		lsp_symbols_free(&symbols, tmem);
		symbol_path.free(tmem);

		fake::fake_response(
			client,
			7,
			"workspace/symbol",
			"{\"result\":[{\"name\":\"add\",\"kind\":12,\"location\":{\"uri\":\"file:///b.sol\",\"range\":{\"start\":{\"line\":2,\"character\":3},\"end\":{\"line\":2,\"character\":6}}}}]}"
		);
		lsp.workspace_symbol_request = { .owner = client.owner_id, .generation = client.generation, .id = 7 };
		lsp.update(0.0);
		List{LspSymbol} workspace_symbols;
		workspace_symbols.init(tmem);
		assert(lsp.take_workspace_symbols(&workspace_symbols));
		assert(workspace_symbols.len() == 1);
		assert(workspace_symbols[0].path.compare_to("/b.sol") == 0);
		lsp_symbols_free(&workspace_symbols, tmem);

		LspDoc doc;
		doc.path = "/a.sol".copy(tmem);
		doc.uri = "file:///a.sol".copy(tmem);
		doc.language = "c".copy(tmem);
		doc.table = null;
		doc.version = 1;
		doc.opened = true;
		doc.symbols_requested = true;
		doc.hints.init(tmem);
		doc.hints_version = -1;
		doc.hints_request_version = 1;
		doc.hints_send_at = 0.0;
		doc.hints_request = { .owner = client.owner_id, .generation = client.generation, .id = 9 };
		lsp.docs.push(doc);
		lsp.semantic_path = "/a.sol".copy(tmem);
		lsp.semantic_request_version = 1;
		fake::fake_response(client, 8, "textDocument/semanticTokens/full", "{\"result\":{\"data\":[0,0,4,0,0]}}");
		lsp.semantic_request = { .owner = client.owner_id, .generation = client.generation, .id = 8 };
		lsp.update(0.0);
		String semantic_path = "";
		List{SemanticToken} tokens;
		tokens.init(tmem);
		assert(lsp.take_semantic_tokens(&semantic_path, &tokens));
		assert(semantic_path.compare_to("/a.sol") == 0);
		assert(tokens.len() == 1 && tokens[0].length == 4);
		tokens.free();
		semantic_path.free(tmem);

		fake::fake_response(
			client,
			9,
			"textDocument/inlayHint",
			"{\"result\":[{\"position\":{\"line\":0,\"character\":1},\"label\":\": Io\",\"kind\":1}]}"
		);
		lsp.update(0.0);
		InlayHint[] hints = lsp.inlay_hints_for("/a.sol");
		assert(hints.len == 1);
		assert(hints[0].label.compare_to(": Io") == 0);

		client.status = LspStatus.STOPPED;
		lsp.destroy();
	};
}
fn void test_inlay_hints_parse()
{
	@pool()
	{
		Object*? parsed = json::parse(
			tmem,
			"[{\"position\":{\"line\":1,\"character\":2},\"label\":[{\"value\":\": \"},{\"value\":\"Io\"}],\"kind\":1},{\"position\":{\"line\":3,\"character\":4},\"label\":\": Point\",\"kind\":1}]"
		);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			List{InlayHint} hints;
			hints.init(tmem);
			lsp_parse_inlay_hints(tmem, parsed, &hints);
			assert(hints.len() == 2);
			assert(hints[0].line == 1 && hints[0].character == 2);
			assert(hints[0].label.compare_to(": Io") == 0);
			assert(hints[1].label.compare_to(": Point") == 0);
			lsp_free_inlay_hints(&hints, tmem);
			hints.free();
		}
	};
}
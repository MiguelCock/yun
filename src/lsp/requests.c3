module yun::lsp;

import std::collections::list;
import std::collections::object;
import yun::text;

fn bool lsp_response_failed(LspResponse* response)
{
	return response.is_error || response.message.has_key("error");
}

fn bool lsp_response_matches(LspClient* client, LspResponse* response, LspRequestRef request, String method)
{
	if (!lsp_request_active(request)) return false;
	if (request.owner != client.owner_id) return false;
	if (request.generation != client.generation) return false;
	if (response.generation != request.generation) return false;
	if (response.id != request.id) return false;
	return response.method.compare_to(method) == 0;
}

fn void Lsp.clear_definition_results(&self)
{
	for (sz i = 0; i < self.definition_results.len(); i++)
	{
		if (self.definition_results[i].path.len) self.definition_results[i].path.free(self.allocator);
	}
	self.definition_results.clear();
	self.definition_ready = false;
}

fn bool Lsp.request_definition(&self, String path, PieceTable* table, usz offset)
{
	self.clear_definition_results();
	self.definition_request = lsp_request_none();

	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || client.status != LspStatus.READY || !client.caps.definition) return false;

	uint line      = 0;
	uint character = 0;
	position_from_offset(table, offset, &line, &character);
	@pool()
	{
		String uri     = path_to_uri(tmem, path);
		Object* params = lsp_document_position_params(tmem, uri, line, character);
		self.definition_request = client.send_request("textDocument/definition", params);
	};
	return true;
}

fn bool Lsp.take_definition(&self, List{DefinitionTarget}* out)
{
	if (!self.definition_ready) return false;
	self.definition_ready = false;
	self.definition_request = lsp_request_none();
	*out = self.definition_results;
	self.definition_results.init(self.allocator);
	return true;
}

fn void Lsp.clear_completion(&self)
{
	for (sz i = 0; i < self.completion_items.len(); i++)
	{
		CompletionItem item = self.completion_items[i];
		if (item.label.len) item.label.free(self.allocator);
		if (item.filter_text.len) item.filter_text.free(self.allocator);
		if (item.sort_text.len) item.sort_text.free(self.allocator);
		if (item.insert_text.len) item.insert_text.free(self.allocator);
		if (item.detail.len) item.detail.free(self.allocator);
	}
	self.completion_items.clear();
	self.completion_ready = false;
	self.completion_incomplete = false;
}

fn bool Lsp.request_completion(&self, String path, PieceTable* table, usz offset, int trigger_kind, String trigger_char)
{
	self.clear_completion();
	self.completion_request = lsp_request_none();

	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || client.status != LspStatus.READY || !client.caps.completion) return false;

	uint line      = 0;
	uint character = 0;
	position_from_offset(table, offset, &line, &character);
	@pool()
	{
		String uri     = path_to_uri(tmem, path);
		Object* params = lsp_completion_params(tmem, uri, line, character, trigger_kind, trigger_char);
		self.completion_request = client.send_request("textDocument/completion", params);
	};
	return true;
}

fn bool Lsp.take_completion(&self, List{CompletionItem}* out, bool* incomplete)
{
	if (!self.completion_ready) return false;
	self.completion_ready = false;
	self.completion_request = lsp_request_none();
	*out = self.completion_items;
	self.completion_items.init(self.allocator);
	*incomplete = self.completion_incomplete;
	self.completion_incomplete = false;
	return true;
}

fn void Lsp.clear_references(&self)
{
	for (sz i = 0; i < self.reference_results.len(); i++)
	{
		if (self.reference_results[i].path.len)
		{
			self.reference_results[i].path.free(self.allocator);
		}
	}
	self.reference_results.clear();
	self.references_ready = false;
	self.references_request = lsp_request_none();
}

fn bool Lsp.request_references(&self, String path, PieceTable* table, usz offset)
{
	self.clear_references();

	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || client.status != LspStatus.READY || !client.caps.references) return false;

	uint line      = 0;
	uint character = 0;
	position_from_offset(table, offset, &line, &character);
	@pool()
	{
		String uri     = path_to_uri(tmem, path);
		Object* params = lsp_reference_params(tmem, uri, line, character, true);
		self.references_request = client.send_request("textDocument/references", params);
	};
	return true;
}

fn bool Lsp.take_references(&self, List{DefinitionTarget}* out)
{
	if (!self.references_ready) return false;
	self.references_ready = false;
	self.references_request = lsp_request_none();
	*out = self.reference_results;
	self.reference_results.init(self.allocator);
	return true;
}

fn String[] Lsp.completion_triggers(&self, String path)
{
	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || client.status != LspStatus.READY) return NO_TRIGGERS;
	List{String}* triggers = &client.caps.trigger_characters;
	return triggers.entries[0:triggers.len()];
}

fn void Lsp.handle_notification(&self, String method, Object* params)
{
	if (method.compare_to("textDocument/publishDiagnostics") != 0) return;
	if (!params.is_map()) return;

	String? uri = params.get_string("uri");
	if (catch err = uri) return;

	@pool()
	{
		String path = uri_to_path(tmem, uri);
		List{LspDiagnostic} diags;
		diags.init(self.allocator);
		lsp_parse_diagnostics(self.allocator, params, &diags);
		self.replace_diagnostics(path, &diags);
	};
}

fn bool lsp_request_should_cancel(LspRequestRef request, LspClient* client)
{
	if (!lsp_request_active(request)) return false;
	if (request.owner != client.owner_id) return false;
	if (request.generation != client.generation) return true;
	return client.status == LspStatus.ERROR || client.status == LspStatus.STOPPED;
}

fn void Lsp.fail_requests_for_client(&self, LspClient* client)
{
	if (lsp_request_should_cancel(self.hover_request, client))
	{
		self.hover_request = lsp_request_none();
		self.hover_valid = false;
	}
	if (lsp_request_should_cancel(self.definition_request, client))
	{
		self.clear_definition_results();
		self.definition_ready = true;
		self.definition_request = lsp_request_none();
	}
	if (lsp_request_should_cancel(self.completion_request, client))
	{
		self.clear_completion();
		self.completion_ready = true;
		self.completion_request = lsp_request_none();
	}
	if (lsp_request_should_cancel(self.formatting_request, client))
	{
		self.clear_formatting();
	}
	if (lsp_request_should_cancel(self.references_request, client))
	{
		self.clear_references();
		self.references_ready = true;
	}
	if (lsp_request_should_cancel(self.prepare_rename_request, client))
	{
		self.clear_prepare_rename();
		self.prepare_rename_ready = true;
	}
	if (lsp_request_should_cancel(self.rename_request, client))
	{
		self.clear_rename();
		self.rename_ready = true;
	}
	if (lsp_request_should_cancel(self.code_action_request, client))
	{
		self.clear_code_actions();
		self.code_actions_ready = true;
	}
	if (lsp_request_should_cancel(self.signature_request, client))
	{
		if (self.signature_text.len) self.signature_text.free(self.allocator);
		self.signature_text = "";
		self.signature_ready = false;
		self.signature_request = lsp_request_none();
	}
	if (lsp_request_should_cancel(self.document_symbol_request, client))
	{
		String path = self.document_symbol_path;
		self.document_symbol_path = "";
		lsp_symbols_free(&self.document_symbol_list, self.allocator);
		self.document_symbol_list.init(self.allocator);
		self.document_symbol_path = path;
		self.document_symbols_ready = true;
		self.document_symbol_request = lsp_request_none();
	}
	if (lsp_request_should_cancel(self.workspace_symbol_request, client))
	{
		self.clear_workspace_symbols();
		self.workspace_symbols_ready = true;
	}
	if (lsp_request_should_cancel(self.semantic_request, client))
	{
		self.semantic_tokens.clear();
		self.semantic_ready = true;
		self.semantic_request = lsp_request_none();
	}
	for (sz d = 0; d < self.docs.len(); d++)
	{
		LspDoc* doc = &self.docs[d];
		if (!lsp_request_should_cancel(doc.hints_request, client)) continue;
		if (doc.version == doc.hints_request_version)
		{
			lsp_free_inlay_hints(&doc.hints, self.allocator);
		}
		doc.hints_request = lsp_request_none();
	}
}
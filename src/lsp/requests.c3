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

fn void Lsp.clear_hover(&self)
{
	if (self.hover_path.len) self.hover_path.free(self.allocator);
	if (self.hover_text.len) self.hover_text.free(self.allocator);
	self.hover_path = "";
	self.hover_text = "";
	self.hover_over = false;
	self.hover_offset = 0;
	self.hover_request = lsp_request_none();
	self.hover_valid = false;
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

fn void Lsp.clear_formatting_edits(&self)
{
	for (sz i = 0; i < self.formatting_edits.len(); i++)
	{
		if (self.formatting_edits[i].new_text.len) self.formatting_edits[i].new_text.free(self.allocator);
	}
	self.formatting_edits.clear();
}

fn void Lsp.clear_formatting(&self)
{
	self.clear_formatting_edits();
	if (self.formatting_path.len) self.formatting_path.free(self.allocator);
	self.formatting_path = "";
	self.formatting_request_version = -1;
	self.formatting_request_doc_id = -1;
	self.formatting_ready = false;
	self.formatting_request = lsp_request_none();
}

fn bool Lsp.request_formatting(&self, String path)
{
	self.clear_formatting();

	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || client.status != LspStatus.READY || !client.caps.formatting) return false;
	sz doc_index     = self.doc_index(path);
	long doc_version = doc_index >= 0 ? self.docs[doc_index].version : -1;
	long doc_id      = doc_index >= 0 ? self.docs[doc_index].id : -1;

	@pool()
	{
		String uri     = path_to_uri(tmem, path);
		Object* params = lsp_formatting_params(tmem, uri);
		self.formatting_request = client.send_request("textDocument/formatting", params);
	};
	self.formatting_path = path.copy(self.allocator);
	self.formatting_request_version = doc_version;
	self.formatting_request_doc_id = doc_id;
	return true;
}

fn bool Lsp.take_formatting(&self, List{FormattingEdit}* out, String* path)
{
	if (!self.formatting_ready) return false;
	sz doc_index = self.doc_index(self.formatting_path);
	if (doc_index < 0 || self.docs[doc_index].version != self.formatting_request_version
		|| self.docs[doc_index].id != self.formatting_request_doc_id)
	{
		self.clear_formatting();
		return false;
	}
	self.formatting_ready = false;
	self.formatting_request = lsp_request_none();
	self.formatting_request_version = -1;
	self.formatting_request_doc_id = -1;
	*out = self.formatting_edits;
	self.formatting_edits.init(self.allocator);
	*path = self.formatting_path;
	self.formatting_path = "";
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

fn void Lsp.clear_prepare_rename(&self)
{
	if (self.rename_placeholder.len) self.rename_placeholder.free(self.allocator);
	self.rename_placeholder = "";
	self.prepare_rename_ready = false;
	self.prepare_rename_request = lsp_request_none();
}

fn bool Lsp.request_prepare_rename(&self, String path, PieceTable* table, usz offset)
{
	self.clear_prepare_rename();

	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || client.status != LspStatus.READY || !client.caps.rename) return false;
	if (!client.caps.prepare_rename)
	{
		self.prepare_rename_ready = true;
		return true;
	}

	uint line      = 0;
	uint character = 0;
	position_from_offset(table, offset, &line, &character);
	@pool()
	{
		String uri     = path_to_uri(tmem, path);
		Object* params = lsp_document_position_params(tmem, uri, line, character);
		self.prepare_rename_request = client.send_request("textDocument/prepareRename", params);
	};
	return true;
}

fn bool Lsp.take_prepare_rename(&self, String* placeholder)
{
	if (!self.prepare_rename_ready) return false;
	self.prepare_rename_ready = false;
	self.prepare_rename_request = lsp_request_none();
	*placeholder = self.rename_placeholder;
	self.rename_placeholder = "";
	return true;
}

fn void Lsp.clear_rename(&self)
{
	lsp_workspace_edit_free(&self.rename_edit, self.allocator);
	lsp_workspace_edit_init(&self.rename_edit, self.allocator);
	self.rename_ready = false;
	self.rename_request = lsp_request_none();
}

fn bool Lsp.request_rename(&self, String path, PieceTable* table, usz offset, String new_name)
{
	self.clear_rename();

	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || client.status != LspStatus.READY || !client.caps.rename) return false;

	uint line      = 0;
	uint character = 0;
	position_from_offset(table, offset, &line, &character);
	@pool()
	{
		String uri     = path_to_uri(tmem, path);
		Object* params = lsp_rename_params(tmem, uri, line, character, new_name);
		self.rename_request = client.send_request("textDocument/rename", params);
	};
	return true;
}

fn bool Lsp.take_rename(&self, WorkspaceEdit* edit)
{
	if (!self.rename_ready) return false;
	self.rename_ready = false;
	self.rename_request = lsp_request_none();
	*edit = self.rename_edit;
	lsp_workspace_edit_init(&self.rename_edit, self.allocator);
	return true;
}

fn void Lsp.clear_code_actions(&self)
{
	for (sz i = 0; i < self.code_actions.len(); i++)
	{
		lsp_code_action_free(&self.code_actions[i], self.allocator);
	}
	self.code_actions.clear();
	self.code_actions_ready = false;
	self.code_action_request = lsp_request_none();
}

fn bool Lsp.request_code_actions(&self, String path, PieceTable* table, usz offset)
{
	self.clear_code_actions();

	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || client.status != LspStatus.READY || !client.caps.code_action) return false;

	uint line      = 0;
	uint character = 0;
	position_from_offset(table, offset, &line, &character);
	@pool()
	{
		String uri = path_to_uri(tmem, path);
		LspDiagnostic[] file_diagnostics = self.diagnostics_for(path);
		Object* params = lsp_code_action_params(tmem, uri, line, character, line, character, file_diagnostics);
		self.code_action_request = client.send_request("textDocument/codeAction", params);
	};
	return true;
}

fn bool Lsp.take_code_actions(&self, List{CodeActionItem}* out)
{
	if (!self.code_actions_ready) return false;
	self.code_actions_ready = false;
	self.code_action_request = lsp_request_none();
	*out = self.code_actions;
	self.code_actions.init(self.allocator);
	return true;
}

fn void Lsp.clear_signature(&self)
{
	if (self.signature_text.len) self.signature_text.free(self.allocator);
	if (self.signature_path.len) self.signature_path.free(self.allocator);
	self.signature_text = "";
	self.signature_path = "";
	self.signature_offset = 0;
	self.signature_send_at = 0.0;
	self.signature_ready = false;
	self.signature_request = lsp_request_none();
}

fn bool lsp_inside_call(PieceTable* table, usz offset, usz* open_offset)
{
	int depth = 0;
	usz i     = offset;
	while (i > 0)
	{
		i--;
		char c = table.byte_at(i);
		if (c == ')')
		{
			depth++;
			continue;
		}
		if (c == '(')
		{
			if (depth == 0)
			{
				*open_offset = i;
				return true;
			}
			depth--;
			continue;
		}
		if (depth == 0 && (c == ';' || c == '{' || c == '}'))
		{
			return false;
		}
	}
	return false;
}

fn void Lsp.update_signature(&self, double now, String path, PieceTable* table, usz offset)
{
	usz open_offset = 0;
	if (!lsp_inside_call(table, offset, &open_offset))
	{
		self.clear_signature();
		return;
	}
	if (self.signature_path.compare_to(path) == 0 && self.signature_offset == offset)
	{
		if (self.signature_ready || lsp_request_active(self.signature_request)) return;
		if (now < self.signature_send_at) return;
	}
	else
	{
		if (self.signature_text.len) self.signature_text.free(self.allocator);
		if (self.signature_path.len) self.signature_path.free(self.allocator);
		self.signature_text = "";
		self.signature_path = path.copy(self.allocator);
		self.signature_offset = offset;
		self.signature_send_at = now + 0.12;
		self.signature_ready = false;
		self.signature_request = lsp_request_none();
		return;
	}

	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || client.status != LspStatus.READY || !client.caps.signature_help)
	{
		return;
	}

	uint line      = 0;
	uint character = 0;
	position_from_offset(table, offset, &line, &character);
	@pool()
	{
		String uri     = path_to_uri(tmem, path);
		Object* params = lsp_document_position_params(tmem, uri, line, character);
		self.signature_request = client.send_request("textDocument/signatureHelp", params);
	};
}

fn void Lsp.clear_document_symbols(&self)
{
	if (self.document_symbol_path.len) self.document_symbol_path.free(self.allocator);
	self.document_symbol_path = "";
	lsp_symbols_free(&self.document_symbol_list, self.allocator);
	self.document_symbol_list.init(self.allocator);
	self.document_symbols_ready = false;
	self.document_symbol_request = lsp_request_none();
}

fn void Lsp.update_document_symbols(&self, String path)
{
	sz index = self.doc_index(path);
	if (index < 0) return;
	LspDoc* doc = &self.docs[index];
	if (doc.symbols_requested || !doc.opened) return;

	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || client.status != LspStatus.READY || !client.caps.document_symbol) return;

	doc.symbols_requested = true;
	if (self.document_symbol_path.len) self.document_symbol_path.free(self.allocator);
	self.document_symbol_path = path.copy(self.allocator);
	@pool()
	{
		String uri     = path_to_uri(tmem, path);
		Object* params = lsp_document_symbol_params(tmem, uri);
		self.document_symbol_request = client.send_request("textDocument/documentSymbol", params);
	};
}

fn bool Lsp.take_document_symbols(&self, String* path, List{LspSymbol}* out)
{
	if (!self.document_symbols_ready) return false;
	self.document_symbols_ready = false;
	self.document_symbol_request = lsp_request_none();
	*out = self.document_symbol_list;
	self.document_symbol_list.init(self.allocator);
	*path = self.document_symbol_path;
	self.document_symbol_path = "";
	return true;
}

fn void Lsp.clear_workspace_symbols(&self)
{
	lsp_symbols_free(&self.workspace_symbol_list, self.allocator);
	self.workspace_symbol_list.init(self.allocator);
	self.workspace_symbols_ready = false;
	self.workspace_symbol_request = lsp_request_none();
}

fn bool Lsp.request_workspace_symbols(&self, String query)
{
	self.clear_workspace_symbols();

	LspClient* client = null;
	for (sz i = 0; i < self.clients.len(); i++)
	{
		if (self.clients[i].status == LspStatus.READY && self.clients[i].caps.workspace_symbol)
		{
			client = self.clients[i];
			break;
		}
	}
	if (!client) return false;

	@pool()
	{
		Object* params = lsp_workspace_symbol_params(tmem, query);
		self.workspace_symbol_request = client.send_request("workspace/symbol", params);
	};
	return true;
}

fn bool Lsp.take_workspace_symbols(&self, List{LspSymbol}* out)
{
	if (!self.workspace_symbols_ready) return false;
	self.workspace_symbols_ready = false;
	self.workspace_symbol_request = lsp_request_none();
	*out = self.workspace_symbol_list;
	self.workspace_symbol_list.init(self.allocator);
	return true;
}

fn void Lsp.clear_semantic_tokens(&self)
{
	if (self.semantic_path.len) self.semantic_path.free(self.allocator);
	self.semantic_path = "";
	self.semantic_tokens.clear();
	self.semantic_ready = false;
	self.semantic_request = lsp_request_none();
	self.semantic_request_version = -1;
	self.semantic_requested_version = -1;
	self.semantic_change_version = -1;
	self.semantic_send_at = 0.0;
}

fn void Lsp.update_semantic_tokens(&self, double now, String path)
{
	sz index = self.doc_index(path);
	if (index < 0) return;
	LspDoc* doc = &self.docs[index];

	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || client.status != LspStatus.READY || !client.caps.semantic_tokens) return;

	if (self.semantic_path.compare_to(path) != 0)
	{
		if (self.semantic_path.len) self.semantic_path.free(self.allocator);
		self.semantic_path = path.copy(self.allocator);
		self.semantic_change_version = -1;
		self.semantic_requested_version = -1;
		self.semantic_ready = false;
	}

	if (doc.version != self.semantic_change_version)
	{
		self.semantic_change_version = doc.version;
		self.semantic_send_at = now + 0.25;
		return;
	}
	if (doc.version == self.semantic_requested_version) return;
	if (now < self.semantic_send_at) return;

	if (self.semantic_path.len) self.semantic_path.free(self.allocator);
	self.semantic_path = path.copy(self.allocator);
	self.semantic_request_version = doc.version;
	self.semantic_requested_version = doc.version;
	self.semantic_ready = false;
	@pool()
	{
		String uri     = path_to_uri(tmem, path);
		Object* params = lsp_document_symbol_params(tmem, uri);
		self.semantic_request = client.send_request("textDocument/semanticTokens/full", params);
	};
}

fn bool Lsp.take_semantic_tokens(&self, String* path, List{SemanticToken}* out)
{
	if (!self.semantic_ready) return false;
	self.semantic_ready = false;
	*path = self.semantic_path;
	self.semantic_path = "";
	*out = self.semantic_tokens;
	self.semantic_tokens.init(self.allocator);
	self.semantic_request = lsp_request_none();
	return true;
}

fn String Lsp.semantic_token_type(&self, String path, int token_type)
{
	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || token_type < 0 || token_type >= (int)client.caps.semantic_token_types.len()) return "";
	return client.caps.semantic_token_types[(sz)token_type];
}

fn bool Lsp.signature_valid(&self, String path, usz offset)
{
	return self.signature_ready && self.signature_path.compare_to(path) == 0 && self.signature_offset == offset;
}

fn String Lsp.signature_message(&self)
{
	return self.signature_text;
}

fn String[] Lsp.completion_triggers(&self, String path)
{
	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || client.status != LspStatus.READY) return NO_TRIGGERS;
	List{String}* triggers = &client.caps.trigger_characters;
	return triggers.entries[0:triggers.len()];
}

fn void Lsp.update_hover(&self, double now, bool over, String path, PieceTable* table, usz offset)
{
	if (!over)
	{
		if (self.hover_over) self.clear_hover();
		return;
	}
	bool changed = !self.hover_over || self.hover_offset != offset || self.hover_path.compare_to(path) != 0;
	if (changed)
	{
		if (self.hover_path.len) self.hover_path.free(self.allocator);
		if (self.hover_text.len) self.hover_text.free(self.allocator);
		self.hover_path = path.copy(self.allocator);
		self.hover_text = "";
		self.hover_offset = offset;
		self.hover_over = true;
		self.hover_request = lsp_request_none();
		self.hover_send_at = now + 0.3;
		self.hover_valid = false;
		return;
	}
	if (self.hover_valid || lsp_request_active(self.hover_request)) return;
	if (now < self.hover_send_at) return;

	String language   = lsp_language_for_path(path);
	LspClient* client = self.client_for(language);
	if (!client || client.status != LspStatus.READY || !client.caps.hover) return;

	uint line      = 0;
	uint character = 0;
	position_from_offset(table, offset, &line, &character);
	@pool()
	{
		String uri     = path_to_uri(tmem, path);
		Object* params = lsp_document_position_params(tmem, uri, line, character);
		self.hover_request = client.send_request("textDocument/hover", params);
	};
	self.hover_send_at = now + 100000.0;
}

fn bool Lsp.hover_is_valid(&self)
{
	return self.hover_valid;
}

fn String Lsp.hover_message(&self)
{
	return self.hover_text;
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
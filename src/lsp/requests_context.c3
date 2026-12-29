module yun::lsp;

import std::collections::list;
import std::collections::object;
import yun::text;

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
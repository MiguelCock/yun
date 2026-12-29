module yun::lsp;

import std::collections::list;
import std::collections::object;
import yun::text;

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
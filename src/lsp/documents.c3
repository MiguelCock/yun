module yun::lsp;

import std::collections::list;
import std::collections::object;
import yun::text;

fn void Lsp.handle_open(&self, String path, PieceTable* table)
{
	String language = lsp_language_for_path(path);
	if (language.len == 0) return;

	if (self.doc_index(path) >= 0)
	{
		self.handle_change(path, table);
		return;
	}

	LspDoc doc;
	doc.path = path.copy(self.allocator);
	doc.uri = path_to_uri(self.allocator, path);
	doc.language = language.copy(self.allocator);
	doc.table = table;
	doc.version = 1;
	doc.id = self.next_doc_id;
	self.next_doc_id++;
	doc.opened = false;
	doc.symbols_requested = false;
	doc.hints.init(self.allocator);
	doc.hints_version = -1;
	doc.hints_request_version = -1;
	doc.hints_send_at = 0.0;
	doc.hints_request = lsp_request_none();
	self.docs.push(doc);
	(void)self.ensure_client(language);
}

fn void Lsp.handle_change(&self, String path, PieceTable* table)
{
	sz index = self.doc_index(path);
	if (index < 0) return;
	LspDoc* doc = &self.docs[index];
	doc.table = table;
	doc.version++;
	lsp_free_inlay_hints(&doc.hints, self.allocator);
	doc.hints_send_at = 0.0;
	doc.hints_request = lsp_request_none();
	if (!doc.opened) return;
	LspClient* client = self.client_for(doc.language);
	if (!client || client.status != LspStatus.READY) return;
	@pool()
	{
		String text    = table.slice(0, table.length(), tmem);
		Object* params = lsp_did_change_params(tmem, doc.uri, doc.version, text);
		client.send_notification("textDocument/didChange", params);
	};
}

fn void Lsp.handle_close(&self, String path)
{
	sz index = self.doc_index(path);
	if (index < 0) return;
	LspDoc doc = self.docs[index];
	if (doc.opened)
	{
		LspClient* client = self.client_for(doc.language);
		if (client && client.status == LspStatus.READY)
		{
			@pool()
			{
				Object* params = lsp_did_close_params(tmem, doc.uri);
				client.send_notification("textDocument/didClose", params);
			};
		}
	}
	self.clear_diagnostics(doc.path);
	if (self.semantic_path.compare_to(doc.path) == 0) self.clear_semantic_tokens();
	lsp_free_inlay_hints(&doc.hints, self.allocator);
	doc.hints.free();
	doc.path.free(self.allocator);
	doc.uri.free(self.allocator);
	doc.language.free(self.allocator);
	self.docs.remove_at(index);
}

fn void Lsp.mark_language_reopen(&self, String language)
{
	for (sz i = 0; i < self.docs.len(); i++)
	{
		if (self.docs[i].language.compare_to(language) == 0)
		{
			self.docs[i].opened = false;
			self.docs[i].version++;
			self.docs[i].symbols_requested = false;
			lsp_free_inlay_hints(&self.docs[i].hints, self.allocator);
			self.docs[i].hints_version = -1;
			self.docs[i].hints_request = lsp_request_none();
			self.docs[i].hints_send_at = 0.0;
		}
	}
}

fn void Lsp.update_inlay_hints(&self, double now)
{
	for (sz i = 0; i < self.docs.len(); i++)
	{
		LspDoc* doc = &self.docs[i];
		if (!doc.opened || doc.version == doc.hints_version) continue;
		if (doc.hints_send_at == 0.0)
		{
			doc.hints_send_at = now + 0.2;
			continue;
		}
		if (now < doc.hints_send_at) continue;
		LspClient* client = self.client_for(doc.language);
		if (!client || client.status != LspStatus.READY || !client.caps.inlay_hint) continue;

		lsp_free_inlay_hints(&doc.hints, self.allocator);
		@pool()
		{
			String uri     = path_to_uri(tmem, doc.path);
			Object* params = lsp_inlay_hint_params(tmem, uri, 1000000, 0);
			doc.hints_request = client.send_request("textDocument/inlayHint", params);
		};
		doc.hints_request_version = doc.version;
		doc.hints_version = doc.version;
		doc.hints_send_at = 0.0;
	}
}

fn InlayHint[] Lsp.inlay_hints_for(&self, String path)
{
	sz index = self.doc_index(path);
	if (index < 0) return NO_INLAY_HINTS;
	List{InlayHint}* hints = &self.docs[index].hints;
	return hints.entries[0:hints.len()];
}
module yun::lsp;

import std::collections::list;
import std::collections::object;
import std::io;
import std::math;
import yun::text;

fn double lsp_next_restart_backoff(double backoff)
{
	if (backoff <= 0.0) return LSP_RESTART_BACKOFF_MIN;
	return math::min(backoff * 2.0, LSP_RESTART_BACKOFF_MAX);
}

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
	doc.text = table.slice(0, table.length(), self.allocator);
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
	doc.version++;
	lsp_free_inlay_hints(&doc.hints, self.allocator);
	doc.hints_send_at = 0.0;
	doc.hints_request = lsp_request_none();
	if (doc.text.len) doc.text.free(self.allocator);
	doc.text = table.slice(0, table.length(), self.allocator);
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
	if (doc.text.len) doc.text.free(self.allocator);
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

fn void Lsp.schedule_client_restart(&self, LspClient* client, double now)
{
	if (client.init_failures >= LSP_MAX_INIT_FAILURES)
	{
		if (client.last_error.len > 0)
		{
			io::eprintfn(
				"LSP: %s stopping after %d initialize failures (%s)",
				client.language,
				(long)client.init_failures,
				client.last_error
			);
		}
		else
		{
			io::eprintfn("LSP: %s stopping after %d initialize failures", client.language, (long)client.init_failures);
		}
		client.stop();
		client.status = LspStatus.STOPPED;
		client.restart_scheduled = false;
		client.restart_at = 0.0;
		return;
	}
	client.backoff = lsp_next_restart_backoff(client.backoff);
	client.restart_at = now + client.backoff;
	client.restart_scheduled = true;
	client.status = LspStatus.ERROR;
}

fn void Lsp.update(&self, double now)
{
	for (sz i = 0; i < self.clients.len(); i++)
	{
		LspClient* client = self.clients[i];
		client.pump();
		for (sz n = 0; n < client.notifications.len(); n++)
		{
			LspNotification note = client.notifications[n];
			Object*? params_opt  = note.message.get("params");
			if (try params = params_opt) self.handle_notification(note.method, params);
			note.method.free(client.allocator);
			note.message.free();
		}
		client.notifications.clear();

		for (sz r = 0; r < client.responses.len(); r++)
		{
			LspResponse response = client.responses[r];
			bool failed          = lsp_response_failed(&response);
			bool matched         = false;
			if (lsp_response_matches(client, &response, self.hover_request, "textDocument/hover"))
			{
				matched = true;
				if (failed)
				{
					self.hover_valid = false;
				}
				else
				{
					Object*? result_opt = response.message.get("result");
					if (try result = result_opt)
					{
						String? text = lsp_normalize_hover(self.allocator, result);
						if (catch err = text)
						{
							(void)err;
						}
						else
						{
							if (self.hover_text.len) self.hover_text.free(self.allocator);
							self.hover_text = text;
							self.hover_valid = true;
						}
					}
				}
				self.hover_request = lsp_request_none();
			}
			else if (lsp_response_matches(client, &response, self.definition_request, "textDocument/definition"))
			{
				matched = true;
				self.clear_definition_results();
				if (!failed)
				{
					Object*? result_opt = response.message.get("result");
					if (try result = result_opt)
					{
						lsp_normalize_definition(self.allocator, result, &self.definition_results);
					}
				}
				self.definition_ready = true;
				self.definition_request = lsp_request_none();
			}
			else if (lsp_response_matches(client, &response, self.completion_request, "textDocument/completion"))
			{
				matched = true;
				self.clear_completion();
				if (!failed)
				{
					Object*? result_opt = response.message.get("result");
					if (try result = result_opt)
					{
						lsp_normalize_completion(
							self.allocator,
							result,
							&self.completion_items,
							&self.completion_incomplete
						);
					}
					if (self.completion_items.len() == 0)
					{
						io::eprintfn("LSP: %s completion returned no items", client.language);
					}
				}
				self.completion_ready = true;
				self.completion_request = lsp_request_none();
			}
			else if (lsp_response_matches(client, &response, self.formatting_request, "textDocument/formatting"))
			{
				matched = true;
				if (failed)
				{
					self.clear_formatting();
				}
				else
				{
					self.clear_formatting_edits();
					sz doc_index = self.doc_index(self.formatting_path);
					bool current = doc_index >= 0 && self.docs[doc_index].version == self.formatting_request_version
						&& self.docs[doc_index].id == self.formatting_request_doc_id;
					if (current)
					{
						Object*? result_opt = response.message.get("result");
						if (try result = result_opt)
						{
							lsp_parse_formatting(self.allocator, result, &self.formatting_edits);
						}
						self.formatting_ready = true;
					}
					else
					{
						io::eprintfn("LSP: %s discarding stale formatting result", client.language);
						if (self.formatting_path.len) self.formatting_path.free(self.allocator);
						self.formatting_path = "";
						self.formatting_request_version = -1;
						self.formatting_request_doc_id = -1;
						self.formatting_ready = false;
					}
					self.formatting_request = lsp_request_none();
				}
			}
			else if (lsp_response_matches(client, &response, self.references_request, "textDocument/references"))
			{
				matched = true;
				self.clear_references();
				if (!failed)
				{
					Object*? result_opt = response.message.get("result");
					if (try result = result_opt)
					{
						lsp_normalize_definition(self.allocator, result, &self.reference_results);
					}
				}
				self.references_ready = true;
				self.references_request = lsp_request_none();
			}
			else if (lsp_response_matches(client, &response, self.prepare_rename_request, "textDocument/prepareRename"))
			{
				matched = true;
				self.clear_prepare_rename();
				if (!failed)
				{
					Object*? result_opt = response.message.get("result");
					if (try result = result_opt)
					{
						(void)lsp_parse_prepare_rename(self.allocator, result, &self.rename_placeholder);
					}
				}
				self.prepare_rename_ready = true;
				self.prepare_rename_request = lsp_request_none();
			}
			else if (lsp_response_matches(client, &response, self.rename_request, "textDocument/rename"))
			{
				matched = true;
				self.clear_rename();
				if (!failed)
				{
					Object*? result_opt = response.message.get("result");
					if (try result = result_opt)
					{
						(void)lsp_parse_workspace_edit(self.allocator, result, &self.rename_edit);
					}
				}
				self.rename_ready = true;
				self.rename_request = lsp_request_none();
			}
			else if (lsp_response_matches(client, &response, self.code_action_request, "textDocument/codeAction"))
			{
				matched = true;
				self.clear_code_actions();
				if (!failed)
				{
					Object*? result_opt = response.message.get("result");
					if (try result = result_opt)
					{
						lsp_parse_code_actions(self.allocator, result, &self.code_actions);
					}
				}
				self.code_actions_ready = true;
				self.code_action_request = lsp_request_none();
			}
			else if (lsp_response_matches(client, &response, self.signature_request, "textDocument/signatureHelp"))
			{
				matched = true;
				if (self.signature_text.len) self.signature_text.free(self.allocator);
				self.signature_text = "";
				if (!failed)
				{
					Object*? result_opt = response.message.get("result");
					if (try result = result_opt)
					{
						lsp_parse_signature_help(self.allocator, result, &self.signature_text);
					}
				}
				self.signature_ready = self.signature_text.len > 0;
				self.signature_request = lsp_request_none();
				self.signature_send_at = now + 0.12;
			}
			else if (lsp_response_matches(
				client,
				&response,
				self.document_symbol_request,
				"textDocument/documentSymbol"
			))
			{
				matched = true;
				String path = self.document_symbol_path;
				self.document_symbol_path = "";
				lsp_symbols_free(&self.document_symbol_list, self.allocator);
				self.document_symbol_list.init(self.allocator);
				if (!failed)
				{
					Object*? result_opt = response.message.get("result");
					if (try result = result_opt)
					{
						lsp_parse_document_symbols(self.allocator, result, path, &self.document_symbol_list);
					}
				}
				self.document_symbol_path = path;
				self.document_symbols_ready = true;
				self.document_symbol_request = lsp_request_none();
			}
			else if (lsp_response_matches(client, &response, self.workspace_symbol_request, "workspace/symbol"))
			{
				matched = true;
				self.clear_workspace_symbols();
				if (!failed)
				{
					Object*? result_opt = response.message.get("result");
					if (try result = result_opt)
					{
						lsp_parse_workspace_symbols(self.allocator, result, &self.workspace_symbol_list);
					}
				}
				self.workspace_symbols_ready = true;
				self.workspace_symbol_request = lsp_request_none();
			}
			else if (lsp_response_matches(client, &response, self.semantic_request, "textDocument/semanticTokens/full"))
			{
				matched = true;
				bool current = false;
				sz doc_index = self.doc_index(self.semantic_path);
				if (doc_index >= 0 && self.docs[doc_index].version == self.semantic_request_version)
				{
					current = true;
				}
				self.semantic_tokens.clear();
				if (current)
				{
					if (!failed)
					{
						Object*? result_opt = response.message.get("result");
						if (try result = result_opt)
						{
							lsp_parse_semantic_tokens(self.allocator, result, &self.semantic_tokens);
						}
					}
					self.semantic_ready = true;
				}
				self.semantic_request = lsp_request_none();
			}
			else
			{
				for (sz d = 0; d < self.docs.len(); d++)
				{
					LspDoc* doc = &self.docs[d];
					if (!lsp_response_matches(client, &response, doc.hints_request, "textDocument/inlayHint")) continue;
					matched = true;
					if (doc.version == doc.hints_request_version)
					{
						lsp_free_inlay_hints(&doc.hints, self.allocator);
						if (!failed)
						{
							Object*? result_opt = response.message.get("result");
							if (try result = result_opt)
							{
								lsp_parse_inlay_hints(self.allocator, result, &doc.hints);
							}
						}
					}
					doc.hints_request = lsp_request_none();
					break;
				}
			}
			if (!matched)
			{
				io::eprintfn("LSP: %s ignoring unsolicited response #%d", client.language, response.id);
			}
			response.method.free(client.allocator);
			response.message.free();
		}
		client.responses.clear();

		if (client.status == LspStatus.STARTING && client.handshake_done && !client.initialized_sent)
		{
			client.send_notification("initialized", null);
			client.initialized_sent = true;
			client.status = LspStatus.READY;
			client.backoff = 0.0;
			client.init_failures = 0;
			client.restart_scheduled = false;
		}

		if (client.process && client.status != LspStatus.STOPPED && !client.transport.is_alive(client.transport.ctx))
		{
			if (client.status != LspStatus.ERROR)
			{
				if (client.last_error.len > 0)
				{
					io::eprintfn("LSP: %s server exited (%s)", client.language, client.last_error);
				}
				else
				{
					io::eprintfn("LSP: %s server exited; restarting", client.language);
				}
				if (client.status == LspStatus.STARTING) client.init_failures++;
				client.status = LspStatus.ERROR;
			}
		}
		if (client.status == LspStatus.ERROR && !client.restart_scheduled)
		{
			self.schedule_client_restart(client, now);
		}
		if (client.status == LspStatus.ERROR && client.restart_scheduled && now >= client.restart_at)
		{
			if (client.restart())
			{
				self.mark_language_reopen(client.language);
			}
			else
			{
				client.init_failures++;
				self.schedule_client_restart(client, now);
			}
		}
		self.fail_requests_for_client(client);
	}

	for (sz i = 0; i < self.docs.len(); i++)
	{
		LspDoc* doc = &self.docs[i];
		if (doc.opened) continue;
		LspClient* client = self.client_for(doc.language);
		if (!client) client = self.ensure_client(doc.language);
		if (!client || client.status != LspStatus.READY) continue;
		@pool()
		{
			Object* params = lsp_did_open_params(tmem, doc.uri, doc.language, doc.version, doc.text);
			client.send_notification("textDocument/didOpen", params);
		};
		doc.opened = true;
	}
	self.update_inlay_hints(now);
}
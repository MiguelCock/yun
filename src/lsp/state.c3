module yun::lsp;

import std::collections::list;
import std::collections::map;
import std::core::mem::alloc;
import yun::config;
import yun::text;

struct LspDoc
{
	String path;
	String uri;
	String language;
	PieceTable* table;
	long version;
	long id;
	bool opened;
	bool symbols_requested;
	List{InlayHint} hints;
	long hints_version;
	long hints_request_version;
	double hints_send_at;
	LspRequestRef hints_request;
}

struct FileDiagnostics
{
	String path;
	List{LspDiagnostic} diags;
}

struct LspDiagnosticRef
{
	String path;
	LspDiagnostic diag;
}

struct Lsp
{
	Allocator allocator;
	config::Config* config;
	String root_uri;
	bool has_root;
	List{LspClient*} clients;
	List{LspDoc} docs;
	long next_doc_id;
	List{FileDiagnostics} diag_files;
	HashMap{String, int} diag_index;
	bool hover_over;
	String hover_path;
	usz hover_offset;
	double hover_send_at;
	LspRequestRef hover_request;
	String hover_text;
	bool hover_valid;
	LspRequestRef definition_request;
	List{DefinitionTarget} definition_results;
	bool definition_ready;
	LspRequestRef completion_request;
	List{CompletionItem} completion_items;
	bool completion_ready;
	bool completion_incomplete;
	LspRequestRef formatting_request;
	String formatting_path;
	long formatting_request_version;
	long formatting_request_doc_id;
	List{FormattingEdit} formatting_edits;
	bool formatting_ready;
	LspRequestRef references_request;
	List{DefinitionTarget} reference_results;
	bool references_ready;
	LspRequestRef prepare_rename_request;
	bool prepare_rename_ready;
	String rename_placeholder;
	LspRequestRef rename_request;
	WorkspaceEdit rename_edit;
	bool rename_ready;
	LspRequestRef code_action_request;
	List{CodeActionItem} code_actions;
	bool code_actions_ready;
	LspRequestRef signature_request;
	String signature_text;
	String signature_path;
	usz signature_offset;
	double signature_send_at;
	bool signature_ready;
	LspRequestRef document_symbol_request;
	String document_symbol_path;
	List{LspSymbol} document_symbol_list;
	bool document_symbols_ready;
	LspRequestRef workspace_symbol_request;
	List{LspSymbol} workspace_symbol_list;
	bool workspace_symbols_ready;
	LspRequestRef semantic_request;
	String semantic_path;
	long semantic_request_version;
	long semantic_requested_version;
	long semantic_change_version;
	double semantic_send_at;
	List{SemanticToken} semantic_tokens;
	bool semantic_ready;
}

Lsp* active_lsp;

const LspDiagnostic[] NO_DIAGNOSTICS = { };
const InlayHint[] NO_INLAY_HINTS     = { };
const String[] NO_TRIGGERS           = { };
const double LSP_RESTART_BACKOFF_MIN = 1.0;
const double LSP_RESTART_BACKOFF_MAX = 8.0;
const int LSP_MAX_INIT_FAILURES      = 5;

fn void Lsp.init(&self, Allocator allocator, config::Config* config)
{
	self.allocator = allocator;
	self.config = config;
	self.root_uri = "";
	self.has_root = false;
	self.clients.init(allocator);
	self.docs.init(allocator);
	self.next_doc_id = 1;
	self.diag_files.init(allocator);
	self.diag_index.init(allocator);
	self.hover_over = false;
	self.hover_path = "";
	self.hover_offset = 0;
	self.hover_send_at = 0.0;
	self.hover_request = lsp_request_none();
	self.hover_text = "";
	self.hover_valid = false;
	self.definition_request = lsp_request_none();
	self.definition_results.init(allocator);
	self.definition_ready = false;
	self.completion_request = lsp_request_none();
	self.completion_items.init(allocator);
	self.completion_ready = false;
	self.completion_incomplete = false;
	self.formatting_request = lsp_request_none();
	self.formatting_path = "";
	self.formatting_request_version = -1;
	self.formatting_request_doc_id = -1;
	self.formatting_edits.init(allocator);
	self.formatting_ready = false;
	self.references_request = lsp_request_none();
	self.reference_results.init(allocator);
	self.references_ready = false;
	self.prepare_rename_request = lsp_request_none();
	self.prepare_rename_ready = false;
	self.rename_placeholder = "";
	self.rename_request = lsp_request_none();
	lsp_workspace_edit_init(&self.rename_edit, allocator);
	self.rename_ready = false;
	self.code_action_request = lsp_request_none();
	self.code_actions.init(allocator);
	self.code_actions_ready = false;
	self.signature_request = lsp_request_none();
	self.signature_text = "";
	self.signature_path = "";
	self.signature_offset = 0;
	self.signature_send_at = 0.0;
	self.signature_ready = false;
	self.document_symbol_request = lsp_request_none();
	self.document_symbol_path = "";
	self.document_symbol_list.init(allocator);
	self.document_symbols_ready = false;
	self.workspace_symbol_request = lsp_request_none();
	self.workspace_symbol_list.init(allocator);
	self.workspace_symbols_ready = false;
	self.semantic_request = lsp_request_none();
	self.semantic_path = "";
	self.semantic_request_version = -1;
	self.semantic_requested_version = -1;
	self.semantic_change_version = -1;
	self.semantic_send_at = 0.0;
	self.semantic_tokens.init(allocator);
	self.semantic_ready = false;
}

fn void Lsp.shutdown_all(&self)
{
	self.free_diagnostics();
	self.clear_hover();
	self.clear_definition_results();
	self.clear_completion();
	self.clear_formatting();
	self.clear_references();
	self.clear_prepare_rename();
	self.clear_rename();
	self.clear_code_actions();
	self.clear_signature();
	self.clear_document_symbols();
	self.clear_workspace_symbols();
	self.clear_semantic_tokens();
	for (sz i = 0; i < self.clients.len(); i++)
	{
		LspClient* client = self.clients[i];
		if (client.status == LspStatus.READY) client.send_notification("exit", null);
		client.destroy();
		alloc::free(self.allocator, client);
	}
	self.clients.clear();
	for (sz i = 0; i < self.docs.len(); i++)
	{
		self.docs[i].path.free(self.allocator);
		self.docs[i].uri.free(self.allocator);
		self.docs[i].language.free(self.allocator);
		lsp_free_inlay_hints(&self.docs[i].hints, self.allocator);
		self.docs[i].hints.free();
	}
	self.docs.clear();
	if (self.root_uri.len) self.root_uri.free(self.allocator);
	self.root_uri = "";
	self.has_root = false;
}

fn void Lsp.destroy(&self)
{
	self.shutdown_all();
	self.clients.free();
	self.docs.free();
	self.diag_files.free();
	self.diag_index.free();
	self.definition_results.free();
	self.completion_items.free();
	self.formatting_edits.free();
	self.reference_results.free();
	lsp_workspace_edit_free(&self.rename_edit, self.allocator);
	self.code_actions.free();
	self.document_symbol_list.free();
	self.workspace_symbol_list.free();
	self.semantic_tokens.free();
}

fn String Lsp.status_text(&self)
{
	int total = 0;
	int ready = 0;
	for (sz i = 0; i < self.clients.len(); i++)
	{
		total++;
		if (self.clients[i].status == LspStatus.READY) ready++;
	}
	if (total == 0) return "LSP: off";
	return string::format(tmem, "LSP: %d/%d", ready, total);
}
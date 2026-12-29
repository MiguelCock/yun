module yun::lsp;

import std::collections::list;
import yun::text;

fn void lsp_set_active(Lsp* lsp)
{
	active_lsp = lsp;
}

fn void reset_globals()
{
	active_lsp = null;
	g_lsp_debug_checked = false;
	g_lsp_debug = false;
}

fn void lsp_did_open(String path, PieceTable* table)
{
	if (active_lsp) active_lsp.handle_open(path, table);
}

fn void lsp_did_change(String path, PieceTable* table)
{
	if (active_lsp) active_lsp.handle_change(path, table);
}

fn void lsp_did_close(String path)
{
	if (active_lsp) active_lsp.handle_close(path);
}

fn bool lsp_request_definition(String path, PieceTable* table, usz offset)
{
	if (!active_lsp) return false;
	return active_lsp.request_definition(path, table, offset);
}

fn bool lsp_take_definition(List{DefinitionTarget}* out)
{
	if (!active_lsp) return false;
	return active_lsp.take_definition(out);
}
fn bool lsp_request_completion(String path, PieceTable* table, usz offset, int trigger_kind, String trigger_char)
{
	if (!active_lsp) return false;
	return active_lsp.request_completion(path, table, offset, trigger_kind, trigger_char);
}

fn bool lsp_take_completion(List{CompletionItem}* out, bool* incomplete)
{
	if (!active_lsp) return false;
	return active_lsp.take_completion(out, incomplete);
}

fn String[] lsp_completion_triggers(String path)
{
	if (!active_lsp) return NO_TRIGGERS;
	return active_lsp.completion_triggers(path);
}

fn bool lsp_request_references(String path, PieceTable* table, usz offset)
{
	if (!active_lsp) return false;
	return active_lsp.request_references(path, table, offset);
}

fn bool lsp_take_references(List{DefinitionTarget}* out)
{
	if (!active_lsp) return false;
	return active_lsp.take_references(out);
}

fn bool lsp_request_prepare_rename(String path, PieceTable* table, usz offset)
{
	if (!active_lsp) return false;
	return active_lsp.request_prepare_rename(path, table, offset);
}

fn bool lsp_take_prepare_rename(String* placeholder)
{
	if (!active_lsp) return false;
	return active_lsp.take_prepare_rename(placeholder);
}

fn bool lsp_request_rename(String path, PieceTable* table, usz offset, String new_name)
{
	if (!active_lsp) return false;
	return active_lsp.request_rename(path, table, offset, new_name);
}

fn bool lsp_take_rename(WorkspaceEdit* edit)
{
	if (!active_lsp) return false;
	return active_lsp.take_rename(edit);
}

fn bool lsp_request_code_actions(String path, PieceTable* table, usz offset)
{
	if (!active_lsp) return false;
	return active_lsp.request_code_actions(path, table, offset);
}

fn bool lsp_take_code_actions(List{CodeActionItem}* out)
{
	if (!active_lsp) return false;
	return active_lsp.take_code_actions(out);
}

fn void lsp_update_signature(double now, String path, PieceTable* table, usz offset)
{
	if (active_lsp) active_lsp.update_signature(now, path, table, offset);
}

fn bool lsp_signature_valid(String path, usz offset)
{
	if (!active_lsp) return false;
	return active_lsp.signature_valid(path, offset);
}

fn String lsp_signature_message()
{
	if (!active_lsp) return "";
	return active_lsp.signature_message();
}

fn void lsp_update_document_symbols(String path)
{
	if (active_lsp) active_lsp.update_document_symbols(path);
}

fn bool lsp_take_document_symbols(String* path, List{LspSymbol}* out)
{
	if (!active_lsp) return false;
	return active_lsp.take_document_symbols(path, out);
}

fn bool lsp_request_workspace_symbols(String query)
{
	if (!active_lsp) return false;
	return active_lsp.request_workspace_symbols(query);
}

fn bool lsp_take_workspace_symbols(List{LspSymbol}* out)
{
	if (!active_lsp) return false;
	return active_lsp.take_workspace_symbols(out);
}

fn void lsp_update_semantic_tokens(double now, String path)
{
	if (active_lsp) active_lsp.update_semantic_tokens(now, path);
}

fn bool lsp_take_semantic_tokens(String* path, List{SemanticToken}* out)
{
	if (!active_lsp) return false;
	return active_lsp.take_semantic_tokens(path, out);
}

fn InlayHint[] lsp_inlay_hints_for(String path)
{
	if (!active_lsp) return NO_INLAY_HINTS;
	return active_lsp.inlay_hints_for(path);
}

fn String lsp_semantic_token_type(String path, int token_type)
{
	if (!active_lsp) return "";
	return active_lsp.semantic_token_type(path, token_type);
}

fn bool lsp_request_formatting(String path)
{
	if (!active_lsp) return false;
	return active_lsp.request_formatting(path);
}

fn bool lsp_take_formatting(List{FormattingEdit}* out, String* path)
{
	if (!active_lsp) return false;
	return active_lsp.take_formatting(out, path);
}
module yun::lsp;

import std::collections::list;
import std::collections::object;
import std::encoding::json;
import std::os::posix;
import yun::version;

faultdef LSP_NO_HOVER;

struct LspCapabilities
{
	bool hover;
	bool definition;
	bool completion;
	bool formatting;
	bool document_symbol;
	bool workspace_symbol;
	bool references;
	bool rename;
	bool prepare_rename;
	bool code_action;
	bool signature_help;
	bool semantic_tokens;
	bool inlay_hint;
	List{String} trigger_characters;
	List{String} semantic_token_types;
}

struct LspDiagnostic
{
	uint start_line;
	uint start_character;
	uint end_line;
	uint end_character;
	int severity;
	String message;
}

struct DefinitionTarget
{
	String path;
	uint line;
	uint character;
}

struct CompletionItem
{
	String label;
	String filter_text;
	String sort_text;
	String insert_text;
	String detail;
	int kind;
	bool has_text_edit;
	uint edit_start_line;
	uint edit_start_character;
	uint edit_end_line;
	uint edit_end_character;
}

struct FormattingEdit
{
	String new_text;
	uint start_line;
	uint start_character;
	uint end_line;
	uint end_character;
}

struct InlayHint
{
	String label;
	uint line;
	uint character;
	int kind;
}

const int DIAGNOSTIC_ERROR   = 1;
const int DIAGNOSTIC_WARNING = 2;
const int DIAGNOSTIC_INFO    = 3;
const int DIAGNOSTIC_HINT    = 4;

fn void lsp_capabilities_init(LspCapabilities* caps, Allocator allocator)
{
	caps.hover = false;
	caps.definition = false;
	caps.completion = false;
	caps.formatting = false;
	caps.document_symbol = false;
	caps.workspace_symbol = false;
	caps.references = false;
	caps.rename = false;
	caps.prepare_rename = false;
	caps.code_action = false;
	caps.signature_help = false;
	caps.semantic_tokens = false;
	caps.inlay_hint = false;
	caps.trigger_characters.init(allocator);
	caps.semantic_token_types.init(allocator);
}

fn void lsp_capabilities_free(LspCapabilities* caps, Allocator allocator)
{
	for (sz i = 0; i < caps.trigger_characters.len(); i++)
	{
		caps.trigger_characters[i].free(allocator);
	}
	caps.trigger_characters.free();
	for (sz i = 0; i < caps.semantic_token_types.len(); i++)
	{
		caps.semantic_token_types[i].free(allocator);
	}
	caps.semantic_token_types.free();
}

fn String lsp_message(Allocator allocator, bool has_id, long id, String method, Object* params)
{
	Object* root = object::new_obj(allocator);
	root.set("jsonrpc", "2.0");
	if (has_id) root.set("id", id);
	root.set("method", method);
	if (params)
	{
		root.set("params", params);
	}
	else
	{
		root.set("params", object::new_obj(allocator));
	}
	String json = json::marshal(allocator, root, JsonIndent.NONE);
	if (allocator != tmem) root.free();
	return json;
}

fn String lsp_response_message(Allocator allocator, long id, String result_json)
{
	return string::format(allocator, "{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":%s}", id, result_json);
}

fn String path_basename(String path)
{
	sz slash = -1;
	for (sz i = (sz)path.len; i > 0; i--)
	{
		char c = path[(usz)(i - 1)];
		if (c == '/' || c == '\\')
		{
			slash = i - 1;
			break;
		}
	}
	if (slash < 0) return path;
	return path[(usz)slash + 1:path.len - (usz)slash - 1];
}

fn Object* lsp_initialize_params(Allocator allocator, String root_uri)
{
	Object* root = object::new_obj(allocator);
	$if !env::WIN32:
		root.set("processId", (long)posix::getpid());
	$endif
	root.set("rootUri", root_uri);

	String root_path = uri_to_path(allocator, root_uri);
	root.set("rootPath", root_path);

	Object* folders = object::new_array(allocator);
	Object* folder  = object::new_obj(allocator);
	folder.set("uri", root_uri);
	folder.set("name", path_basename(root_path));
	folders.push(folder);
	root.set("workspaceFolders", folders);

	Object* client = root.get_or_create_obj("clientInfo");
	client.set("name", "Yun");
	client.set("version", version::APP_VERSION);

	Object* caps      = root.get_or_create_obj("capabilities");
	Object* general   = caps.get_or_create_obj("general");
	Object* encodings = object::new_array(allocator);
	encodings.push("utf-16");
	general.set("positionEncodings", encodings);

	Object* td = caps.get_or_create_obj("textDocument");

	Object* sync = td.get_or_create_obj("synchronization");
	sync.set("dynamicRegistration", false);

	Object* hover   = td.get_or_create_obj("hover");
	Object* formats = object::new_array(allocator);
	formats.push("markdown");
	formats.push("plaintext");
	hover.set("contentFormat", formats);

	Object* completion = td.get_or_create_obj("completion");
	Object* item       = completion.get_or_create_obj("completionItem");
	item.set("snippetSupport", false);

	Object* formatting = td.get_or_create_obj("formatting");
	formatting.set("dynamicRegistration", false);

	Object* diagnostics = td.get_or_create_obj("publishDiagnostics");
	diagnostics.set("relatedInformation", true);

	return root;
}

fn Object* lsp_did_open_params(Allocator allocator, String uri, String language_id, long version, String text)
{
	Object* root = object::new_obj(allocator);
	Object* doc  = root.get_or_create_obj("textDocument");
	doc.set("uri", uri);
	doc.set("languageId", language_id);
	doc.set("version", version);
	doc.set("text", text);
	return root;
}

fn Object* lsp_did_change_params(Allocator allocator, String uri, long version, String text)
{
	Object* root = object::new_obj(allocator);
	Object* doc  = root.get_or_create_obj("textDocument");
	doc.set("uri", uri);
	doc.set("version", version);

	Object* changes = object::new_array(allocator);
	Object* change  = object::new_obj(allocator);
	change.set("text", text);
	changes.push(change);
	root.set("contentChanges", changes);
	return root;
}

fn Object* lsp_did_close_params(Allocator allocator, String uri)
{
	Object* root = object::new_obj(allocator);
	Object* doc  = root.get_or_create_obj("textDocument");
	doc.set("uri", uri);
	return root;
}

fn Object* lsp_document_position_params(Allocator allocator, String uri, uint line, uint character)
{
	Object* root = object::new_obj(allocator);
	Object* doc  = root.get_or_create_obj("textDocument");
	doc.set("uri", uri);
	Object* position = root.get_or_create_obj("position");
	position.set("line", (long)line);
	position.set("character", (long)character);
	return root;
}

fn Object* lsp_completion_params(
	Allocator allocator,
	String uri,
	uint line,
	uint character,
	int trigger_kind,
	String trigger_char
)
{
	Object* root    = lsp_document_position_params(allocator, uri, line, character);
	Object* context = root.get_or_create_obj("context");
	context.set("triggerKind", (long)trigger_kind);
	if (trigger_char.len > 0) context.set("triggerCharacter", trigger_char);
	return root;
}

fn Object* lsp_formatting_params(Allocator allocator, String uri)
{
	Object* root = object::new_obj(allocator);
	Object* doc  = root.get_or_create_obj("textDocument");
	doc.set("uri", uri);
	Object* options = root.get_or_create_obj("options");
	options.set("tabSize", (long)4);
	options.set("insertSpaces", true);
	return root;
}

fn Object* lsp_inlay_hint_params(Allocator allocator, String uri, uint end_line, uint end_character)
{
	Object* root = object::new_obj(allocator);
	Object* doc  = root.get_or_create_obj("textDocument");
	doc.set("uri", uri);
	Object* range = root.get_or_create_obj("range");
	Object* start = range.get_or_create_obj("start");
	start.set("line", (long)0);
	start.set("character", (long)0);
	Object* end = range.get_or_create_obj("end");
	end.set("line", (long)end_line);
	end.set("character", (long)end_character);
	return root;
}

fn bool lsp_provider_enabled(Object* caps, String key)
{
	Object*? value_opt = caps.get(key);
	if (catch err = value_opt) return false;
	if (value_opt.is_bool()) return value_opt.b;
	return true;
}

fn void lsp_parse_capabilities(Allocator allocator, Object* result, LspCapabilities* out)
{
	if (!result.is_map()) return;
	Object*? caps_opt = result.get("capabilities");
	if (catch err = caps_opt) return;
	Object* caps = caps_opt;
	if (!caps.is_map()) return;
	for (sz i = 0; i < out.trigger_characters.len(); i++) out.trigger_characters[i].free(allocator);
	out.trigger_characters.clear();
	for (sz i = 0; i < out.semantic_token_types.len(); i++) out.semantic_token_types[i].free(allocator);
	out.semantic_token_types.clear();

	out.hover = lsp_provider_enabled(caps, "hoverProvider");
	out.definition = lsp_provider_enabled(caps, "definitionProvider");
	out.completion = lsp_provider_enabled(caps, "completionProvider");
	out.formatting = lsp_provider_enabled(caps, "documentFormattingProvider");
	out.document_symbol = lsp_provider_enabled(caps, "documentSymbolProvider");
	out.workspace_symbol = lsp_provider_enabled(caps, "workspaceSymbolProvider");
	out.references = lsp_provider_enabled(caps, "referencesProvider");
	out.rename = lsp_provider_enabled(caps, "renameProvider");
	out.code_action = lsp_provider_enabled(caps, "codeActionProvider");
	out.signature_help = lsp_provider_enabled(caps, "signatureHelpProvider");
	out.semantic_tokens = lsp_provider_enabled(caps, "semanticTokensProvider");
	out.inlay_hint = lsp_provider_enabled(caps, "inlayHintProvider");

	Object*? rename_opt = caps.get("renameProvider");
	if (try rename = rename_opt)
	{
		if (rename.is_map())
		{
			Object*? prepare_opt = rename.get("prepareProvider");
			if (try prepare = prepare_opt)
			{
				out.prepare_rename = prepare.is_bool() && prepare.b;
			}
		}
	}

	Object*? provider_opt = caps.get("completionProvider");
	if (try provider = provider_opt)
	{
		if (provider.is_map())
		{
			Object*? triggers_opt = provider.get("triggerCharacters");
			if (try triggers = triggers_opt)
			{
				if (triggers.is_array())
				{
					for (sz i = 0; i < triggers.get_len(); i++)
					{
						Object* entry = triggers.get_at(i);
						if (entry.is_string()) out.trigger_characters.push(entry.s.copy(allocator));
					}
				}
			}
		}
	}

	Object*? semantic_opt = caps.get("semanticTokensProvider");
	if (try semantic = semantic_opt)
	{
		if (semantic.is_map())
		{
			Object*? legend_opt = semantic.get("legend");
			if (try legend = legend_opt)
			{
				if (legend.is_map())
				{
					Object*? types_opt = legend.get("tokenTypes");
					if (try types = types_opt)
					{
						if (types.is_array())
						{
							for (sz i = 0; i < types.get_len(); i++)
							{
								Object* entry = types.get_at(i);
								if (entry.is_string())
								{
									out.semantic_token_types.push(entry.s.copy(allocator));
								}
							}
						}
					}
				}
			}
		}
	}
}
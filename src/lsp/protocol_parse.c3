module yun::lsp;

import std::collections::list;
import std::collections::object;
import std::core::dstring;

fn void lsp_append_marked_string(Allocator allocator, Object* item, DString* out)
{
	if (item.is_string())
	{
		out.append_string(item.s);
		return;
	}
	if (!item.is_map()) return;
	Object*? language_opt = item.get("language");
	Object*? value_opt    = item.get("value");
	if (catch err = value_opt) return;
	if (try language = language_opt)
	{
		@pool()
		{
			String block = string::format(tmem, "```%s\n%s\n```", language.s, value_opt.s);
			out.append_string(block);
		};
	}
	else
	{
		out.append_string(value_opt.s);
	}
}

fn String? lsp_normalize_hover(Allocator allocator, Object* result)
{
	if (!result.is_map()) return LSP_NO_HOVER~;

	Object*? contents_opt = result.get("contents");
	if (catch err = contents_opt) return LSP_NO_HOVER~;
	Object* contents = contents_opt;

	if (contents.is_string()) return contents.s.copy(allocator);

	if (contents.is_map())
	{
		if (contents.has_key("kind") && contents.has_key("value"))
		{
			Object*? value_opt = contents.get("value");
			if (try value = value_opt)
			{
				if (value.is_string()) return value.s.copy(allocator);
			}
		}
		DString out;
		out.init(allocator, 64);
		lsp_append_marked_string(allocator, contents, &out);
		if (out.len() == 0)
		{
			out.free();
			return LSP_NO_HOVER~;
		}
		String text = out.str_view().copy(allocator);
		out.free();
		return text;
	}

	if (contents.is_array())
	{
		DString out;
		out.init(allocator, 64);
		for (sz i = 0; i < contents.get_len(); i++)
		{
			if (out.len() > 0) out.append_string("\n\n");
			lsp_append_marked_string(allocator, contents.get_at(i), &out);
		}
		if (out.len() == 0)
		{
			out.free();
			return LSP_NO_HOVER~;
		}
		String text = out.str_view().copy(allocator);
		out.free();
		return text;
	}

	return LSP_NO_HOVER~;
}

fn void lsp_add_definition(Allocator allocator, Object* item, List{DefinitionTarget}* out)
{
	if (!item.is_map()) return;

	Object* uri_obj         = null;
	Object*? uri_opt        = item.get("uri");
	Object*? target_uri_opt = item.get("targetUri");
	if (try uri = uri_opt)
	{
		uri_obj = uri;
	}
	else if (try target_uri = target_uri_opt)
	{
		uri_obj = target_uri;
	}
	if (!uri_obj || !uri_obj.is_string()) return;

	Object* range_obj         = null;
	Object*? range_opt        = item.get("range");
	Object*? selection_opt    = item.get("targetSelectionRange");
	Object*? target_range_opt = item.get("targetRange");
	if (try range = range_opt)
	{
		range_obj = range;
	}
	else if (try selection = selection_opt)
	{
		range_obj = selection;
	}
	else if (try target_range = target_range_opt)
	{
		range_obj = target_range;
	}
	if (!range_obj || !range_obj.is_map()) return;

	Object*? start_opt = range_obj.get("start");
	if (catch err = start_opt) return;

	out.push(
		{
			.path = uri_to_path(allocator, uri_obj.s),
			.line = lsp_object_uint(start_opt, "line"),
			.character = lsp_object_uint(start_opt, "character"),
		}
	);
}

fn void lsp_normalize_definition(Allocator allocator, Object* result, List{DefinitionTarget}* out)
{
	if (result.is_array())
	{
		for (sz i = 0; i < result.get_len(); i++)
		{
			lsp_add_definition(allocator, result.get_at(i), out);
		}
		return;
	}
	if (result.is_map()) lsp_add_definition(allocator, result, out);
}

fn void lsp_add_completion_item(Allocator allocator, Object* item, List{CompletionItem}* out)
{
	if (!item.is_map()) return;
	Object*? label_opt = item.get("label");
	if (catch err = label_opt) return;
	if (!label_opt.is_string()) return;

	String label = label_opt.s.copy(allocator);

	CompletionItem entry = {
		.label = label,
		.filter_text = label.copy(allocator),
		.sort_text = label.copy(allocator),
		.insert_text = label.copy(allocator),
		.detail = "",
		.kind = (int)lsp_object_uint(item, "kind"),
		.has_text_edit = false,
	};

	Object*? filter_opt = item.get("filterText");
	if (try filter = filter_opt)
	{
		if (filter.is_string())
		{
			entry.filter_text.free(allocator);
			entry.filter_text = filter.s.copy(allocator);
		}
	}
	Object*? sort_opt = item.get("sortText");
	if (try sort = sort_opt)
	{
		if (sort.is_string())
		{
			entry.sort_text.free(allocator);
			entry.sort_text = sort.s.copy(allocator);
		}
	}
	Object*? insert_opt = item.get("insertText");
	if (try insert = insert_opt)
	{
		if (insert.is_string())
		{
			entry.insert_text.free(allocator);
			entry.insert_text = insert.s.copy(allocator);
		}
	}
	Object*? detail_opt = item.get("detail");
	if (try detail = detail_opt)
	{
		if (detail.is_string()) entry.detail = detail.s.copy(allocator);
	}

	Object*? text_edit_opt = item.get("textEdit");
	if (try text_edit = text_edit_opt)
	{
		if (text_edit.is_map())
		{
			Object* range_obj         = null;
			Object*? range_opt        = text_edit.get("range");
			Object*? insert_range_opt = text_edit.get("insert");
			if (try range = range_opt)
			{
				range_obj = range;
			}
			else if (try insert_range = insert_range_opt)
			{
				range_obj = insert_range;
			}
			if (range_obj && range_obj.is_map())
			{
				Object*? start_opt = range_obj.get("start");
				Object*? end_opt   = range_obj.get("end");
				if (try start = start_opt)
				{
					if (try end = end_opt)
					{
						entry.has_text_edit = true;
						entry.edit_start_line = lsp_object_uint(start, "line");
						entry.edit_start_character = lsp_object_uint(start, "character");
						entry.edit_end_line = lsp_object_uint(end, "line");
						entry.edit_end_character = lsp_object_uint(end, "character");
					}
				}
			}
			Object*? new_text_opt = text_edit.get("newText");
			if (try new_text = new_text_opt)
			{
				if (new_text.is_string())
				{
					entry.insert_text.free(allocator);
					entry.insert_text = new_text.s.copy(allocator);
				}
			}
		}
	}

	out.push(entry);
}

fn void lsp_normalize_completion(Allocator allocator, Object* result, List{CompletionItem}* out, bool* incomplete)
{
	*incomplete = false;
	if (result.is_array())
	{
		for (sz i = 0; i < result.get_len(); i++)
		{
			lsp_add_completion_item(allocator, result.get_at(i), out);
		}
		return;
	}
	if (!result.is_map()) return;

	Object*? items_opt = result.get("items");
	if (catch err = items_opt)
	{
		lsp_add_completion_item(allocator, result, out);
		return;
	}
	if (items_opt.is_array())
	{
		for (sz i = 0; i < items_opt.get_len(); i++)
		{
			lsp_add_completion_item(allocator, items_opt.get_at(i), out);
		}
	}
	Object*? incomplete_opt = result.get("isIncomplete");
	if (try flag = incomplete_opt)
	{
		if (flag.is_bool()) *incomplete = flag.b;
	}
}

fn void lsp_parse_formatting(Allocator allocator, Object* result, List{FormattingEdit}* out)
{
	if (!result.is_array()) return;
	for (sz i = 0; i < result.get_len(); i++)
	{
		Object* entry = result.get_at(i);
		if (!entry.is_map()) continue;

		FormattingEdit edit = { };
		Object*? range_opt  = entry.get("range");
		if (try range = range_opt)
		{
			if (range.is_map())
			{
				Object*? start_opt = range.get("start");
				if (try start = start_opt)
				{
					edit.start_line = lsp_object_uint(start, "line");
					edit.start_character = lsp_object_uint(start, "character");
				}
				Object*? end_opt = range.get("end");
				if (try end = end_opt)
				{
					edit.end_line = lsp_object_uint(end, "line");
					edit.end_character = lsp_object_uint(end, "character");
				}
			}
		}

		Object*? text_opt = entry.get("newText");
		if (catch err = text_opt) continue;
		if (!text_opt.is_string()) continue;
		edit.new_text = text_opt.s.copy(allocator);
		out.push(edit);
	}
}

fn uint lsp_object_uint(Object* obj, String key)
{
	Object*? value_opt = obj.get(key);
	if (catch err = value_opt) return 0;
	uint? number = value_opt.to_value(uint);
	if (catch err = number) return 0;
	return number;
}

fn void lsp_free_inlay_hints(List{InlayHint}* hints, Allocator allocator)
{
	for (sz i = 0; i < hints.len(); i++)
	{
		InlayHint hint = hints.get(i);
		if (hint.label.len) hint.label.free(allocator);
	}
	hints.clear();
}

fn void lsp_parse_inlay_hints(Allocator allocator, Object* result, List{InlayHint}* out)
{
	if (!result.is_array()) return;
	for (sz i = 0; i < result.get_len(); i++)
	{
		Object* value = result.get_at(i);
		if (!value.is_map()) continue;
		Object*? position_opt = value.get("position");
		if (catch err = position_opt) continue;
		if (!position_opt.is_map()) continue;
		uint line          = lsp_object_uint(position_opt, "line");
		uint character     = lsp_object_uint(position_opt, "character");
		String label       = "";
		Object*? label_opt = value.get("label");
		if (try label_value = label_opt)
		{
			if (label_value.is_string())
			{
				label = label_value.s.copy(allocator);
			}
			else if (label_value.is_array())
			{
				DString joined;
				joined.init(allocator, 32);
				for (sz p = 0; p < label_value.get_len(); p++)
				{
					Object* part = label_value.get_at(p);
					if (!part.is_map()) continue;
					Object*? part_value_opt = part.get("value");
					if (try part_value = part_value_opt)
					{
						if (part_value.is_string()) joined.append_string(part_value.s);
					}
				}
				label = joined.str_view().copy(allocator);
				joined.free();
			}
		}
		if (label.len == 0) continue;
		out.push(
			{
				.label = label,
				.line = line,
				.character = character,
				.kind = (int)lsp_object_uint(value, "kind"),
			}
		);
	}
}

fn void lsp_parse_diagnostics(Allocator allocator, Object* params, List{LspDiagnostic}* out)
{
	if (!params.is_map()) return;
	Object*? list_opt = params.get("diagnostics");
	if (catch err = list_opt) return;
	if (!list_opt.is_array()) return;

	for (sz i = 0; i < list_opt.get_len(); i++)
	{
		Object* entry = list_opt.get_at(i);
		if (!entry.is_map()) continue;

		LspDiagnostic diag = { };

		Object*? range_opt = entry.get("range");
		if (try range = range_opt)
		{
			if (range.is_map())
			{
				Object*? start_opt = range.get("start");
				if (try start = start_opt)
				{
					if (start.is_map())
					{
						diag.start_line = lsp_object_uint(start, "line");
						diag.start_character = lsp_object_uint(start, "character");
					}
				}
				Object*? end_opt = range.get("end");
				if (try end = end_opt)
				{
					if (end.is_map())
					{
						diag.end_line = lsp_object_uint(end, "line");
						diag.end_character = lsp_object_uint(end, "character");
					}
				}
			}
		}

		diag.severity = (int)lsp_object_uint(entry, "severity");
		Object*? message_opt = entry.get("message");
		if (try message = message_opt)
		{
			diag.message = message.is_string() ? message.s.copy(allocator) : "";
		}
		else
		{
			diag.message = "";
		}
		out.push(diag);
	}
}
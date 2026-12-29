module yun::ai;

import std::collections::list;
import std::collections::object;
import std::encoding::json;

fn bool ai_json_get_string(Object* obj, String[] keys, String* out)
{
	for (usz i = 0; i < keys.len; i++)
	{
		Object*? opt = obj.get(keys[i]);
		if (try value = opt)
		{
			if (value.is_string())
			{
				*out = value.s;
				return true;
			}
		}
	}
	return false;
}

fn bool ai_json_get_array(Object* obj, String[] keys, Object** out)
{
	for (usz i = 0; i < keys.len; i++)
	{
		Object*? opt = obj.get(keys[i]);
		if (try value = opt)
		{
			if (value.is_array())
			{
				*out = value;
				return true;
			}
		}
	}
	return false;
}

fn AiProposalDraftFile* ai_draft_find(List{AiProposalDraftFile}* files, String path)
{
	for (sz i = 0; i < files.len(); i++)
	{
		if (files.get_ref(i).path.compare_to(path) == 0) return files.get_ref(i);
	}
	return null;
}

fn bool ai_proposal_parse_edit_item(
	Allocator allocator,
	Object* item,
	String* out_path,
	AiProposalEdit* out_edit,
	String* out_error
)
{
	*out_path = "";
	*out_edit = { };
	if (!item.is_map() || item.is_null())
	{
		*out_error = "proposal edit must be an object".copy(allocator);
		return false;
	}
	String raw_path     = "";
	String[2] path_keys = { "path", "file" };
	if (!ai_json_get_string(item, path_keys[..], &raw_path))
	{
		*out_error = "proposal edit is missing path".copy(allocator);
		return false;
	}
	if (!ai_proposal_path_normalize(allocator, raw_path, out_path))
	{
		*out_error = "proposal path is invalid or outside the workspace".copy(allocator);
		return false;
	}
	String[3] old_keys = { "oldText", "old", "find" };
	String[3] new_keys = { "newText", "new", "replace" };
	String old_text    = "";
	String new_text    = "";
	if (!ai_json_get_string(item, old_keys[..], &old_text) || old_text.len == 0)
	{
		*out_error = "proposal edit is missing oldText".copy(allocator);
		out_path.free(allocator);
		*out_path = "";
		return false;
	}
	if (!ai_json_get_string(item, new_keys[..], &new_text))
	{
		*out_error = "proposal edit is missing newText".copy(allocator);
		out_path.free(allocator);
		*out_path = "";
		return false;
	}
	if (old_text.contains_char('\0') || new_text.contains_char('\0') || new_text.len > AI_PROPOSAL_MAX_FILE_BYTES)
	{
		*out_error = "proposal edit text is invalid or too large".copy(allocator);
		out_path.free(allocator);
		*out_path = "";
		return false;
	}
	out_edit.old_text = old_text.copy(allocator);
	out_edit.new_text = new_text.copy(allocator);
	return true;
}

fn bool ai_proposal_parse_file_object(
	Allocator allocator,
	Object* item,
	List{AiProposalDraftFile}* files,
	String* out_error
)
{
	if (!item.is_map() || item.is_null())
	{
		*out_error = "proposal file entry must be an object".copy(allocator);
		return false;
	}
	String raw_path     = "";
	String[2] path_keys = { "path", "file" };
	if (!ai_json_get_string(item, path_keys[..], &raw_path))
	{
		*out_error = "proposal file entry is missing path".copy(allocator);
		return false;
	}
	String path = "";
	if (!ai_proposal_path_normalize(allocator, raw_path, &path))
	{
		*out_error = "proposal path is invalid or outside the workspace".copy(allocator);
		return false;
	}
	if (ai_draft_find(files, path) != null)
	{
		path.free(allocator);
		*out_error = "proposal contains duplicate file paths".copy(allocator);
		return false;
	}
	AiProposalDraftFile draft;
	draft.init(allocator);
	draft.path = path;
	String[2] content_keys = { "content", "text" };
	String[1] patch_keys   = { "patch" };
	String content         = "";
	String patch           = "";
	bool has_content       = ai_json_get_string(item, content_keys[..], &content);
	bool has_patch         = ai_json_get_string(item, patch_keys[..], &patch);
	Object* edits_obj      = null;
	String[1] edit_keys    = { "edits" };
	bool has_edits         = ai_json_get_array(item, edit_keys[..], &edits_obj);
	if (has_content && (has_patch || has_edits) || has_patch && has_edits)
	{
		draft.destroy(allocator);
		*out_error = "proposal file entry mixes content, patch, and edits".copy(allocator);
		return false;
	}
	if (has_content)
	{
		if (content.contains_char('\0') || content.len > AI_PROPOSAL_MAX_FILE_BYTES)
		{
			draft.destroy(allocator);
			*out_error = "proposal file content is invalid or too large".copy(allocator);
			return false;
		}
		draft.kind = AiProposalDraftKind.FULL_FILE;
		draft.content = ai_str_copy(allocator, content);
	}
	else if (has_patch)
	{
		if (patch.contains_char('\0') || patch.len > AI_PROPOSAL_MAX_FILE_BYTES)
		{
			draft.destroy(allocator);
			*out_error = "proposal patch is invalid or too large".copy(allocator);
			return false;
		}
		draft.kind = AiProposalDraftKind.PATCH;
		draft.patch = ai_str_copy(allocator, patch);
	}
	else if (has_edits)
	{
		draft.kind = AiProposalDraftKind.EDITS;
		for (sz i = 0; i < edits_obj.get_len(); i++)
		{
			Object* edit_obj    = edits_obj.get_at(i);
			String edit_path    = "";
			AiProposalEdit edit = { };
			String edit_error   = "";
			if (!ai_proposal_parse_edit_item(allocator, edit_obj, &edit_path, &edit, &edit_error))
			{
				if (edit_error.len > 0) edit_error.free(allocator);
				draft.destroy(allocator);
				*out_error = "proposal edit is invalid".copy(allocator);
				return false;
			}
			if (edit_path.compare_to(draft.path) != 0)
			{
				edit_path.free(allocator);
				edit.destroy(allocator);
				draft.destroy(allocator);
				*out_error = "proposal edit path does not match file entry".copy(allocator);
				return false;
			}
			draft.edits.push(edit);
		}
		if (draft.edits.len() == 0)
		{
			draft.destroy(allocator);
			*out_error = "proposal file entry has no edits".copy(allocator);
			return false;
		}
	}
	else
	{
		draft.destroy(allocator);
		*out_error = "proposal file entry has no content, patch, or edits".copy(allocator);
		return false;
	}
	files.push(draft);
	return true;
}

fn bool ai_proposal_parse_json_root(
	Allocator allocator,
	Object* root,
	List{AiProposalDraftFile}* files,
	String* out_error
)
{
	if (!root)
	{
		*out_error = "proposal JSON root is missing".copy(allocator);
		return false;
	}
	if (root.is_array())
	{
		if (root.get_len() == 0)
		{
			*out_error = "proposal JSON array is empty".copy(allocator);
			return false;
		}
		for (sz i = 0; i < root.get_len(); i++)
		{
			if (!ai_proposal_parse_file_object(allocator, root.get_at(i), files, out_error)) return false;
		}
		return true;
	}
	if (!root.is_map() || root.is_null())
	{
		*out_error = "proposal JSON root must be an object or array".copy(allocator);
		return false;
	}
	Object* files_obj   = null;
	String[1] file_keys = { "files" };
	if (ai_json_get_array(root, file_keys[..], &files_obj))
	{
		if (files_obj.get_len() == 0)
		{
			*out_error = "proposal files array is empty".copy(allocator);
			return false;
		}
		for (sz i = 0; i < files_obj.get_len(); i++)
		{
			if (!ai_proposal_parse_file_object(allocator, files_obj.get_at(i), files, out_error)) return false;
		}
		return true;
	}
	Object* edits_obj   = null;
	String[1] edit_keys = { "edits" };
	if (ai_json_get_array(root, edit_keys[..], &edits_obj))
	{
		if (edits_obj.get_len() == 0)
		{
			*out_error = "proposal edits array is empty".copy(allocator);
			return false;
		}
		for (sz i = 0; i < edits_obj.get_len(); i++)
		{
			String edit_path    = "";
			AiProposalEdit edit = { };
			String edit_error   = "";
			if (!ai_proposal_parse_edit_item(allocator, edits_obj.get_at(i), &edit_path, &edit, &edit_error))
			{
				if (edit_error.len > 0) edit_error.free(allocator);
				*out_error = "proposal edit is invalid".copy(allocator);
				return false;
			}
			AiProposalDraftFile* existing = ai_draft_find(files, edit_path);
			if (existing != null && existing.kind != AiProposalDraftKind.EDITS)
			{
				edit_path.free(allocator);
				edit.destroy(allocator);
				*out_error = "proposal mixes file content and edits for the same path".copy(allocator);
				return false;
			}
			if (existing == null)
			{
				AiProposalDraftFile draft;
				draft.init(allocator);
				draft.kind = AiProposalDraftKind.EDITS;
				draft.path = edit_path;
				draft.edits.push(edit);
				files.push(draft);
			}
			else
			{
				edit_path.free(allocator);
				existing.edits.push(edit);
			}
		}
		return true;
	}
	String[1] path_keys = { "path" };
	String probe_path   = "";
	if (ai_json_get_string(root, path_keys[..], &probe_path))
	{
		return ai_proposal_parse_file_object(allocator, root, files, out_error);
	}
	*out_error = "proposal JSON has no files or edits".copy(allocator);
	return false;
}

fn bool ai_proposal_parse_json_block(
	Allocator allocator,
	String block,
	List{AiProposalDraftFile}* files,
	String* out_error
)
{
	bool ok = true;
	@pool()
	{
		Object*? parsed = json::parse(tmem, block, JsonFlavor.JSON);
		if (catch err = parsed)
		{
			*out_error = "proposal JSON is malformed".copy(allocator);
			ok = false;
		}
		else if (!ai_proposal_parse_json_root(allocator, parsed, files, out_error))
		{
			ok = false;
		}
	};
	return ok;
}
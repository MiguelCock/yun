module yun::ai;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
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
	if (ai_proposal_text_has_nul(
		old_text
	) || ai_proposal_text_has_nul(new_text) || new_text.len > AI_PROPOSAL_MAX_FILE_BYTES)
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
		if (ai_proposal_text_has_nul(content) || content.len > AI_PROPOSAL_MAX_FILE_BYTES)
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
		if (ai_proposal_text_has_nul(patch) || patch.len > AI_PROPOSAL_MAX_FILE_BYTES)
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

fn String ai_strip_diff_path_prefix(Allocator allocator, String path)
{
	String trimmed = path.trim();
	if (trimmed.starts_with("a/") || trimmed.starts_with("b/")) trimmed = trimmed[2..];
	if (trimmed.starts_with("./")) trimmed = trimmed[2..];
	return trimmed.copy(allocator);
}

fn bool ai_patch_split_files(Allocator allocator, String block, List{AiProposalDraftFile}* files, String* out_error)
{
	List{String} lines;
	lines.init(allocator);
	defer ai_string_lines_free(&lines, allocator);
	bool trailing = false;
	ai_text_split_lines(allocator, block, &lines, &trailing);
	sz i           = 0;
	bool found_any = false;
	while (i < lines.len())
	{
		String line = lines.get(i);
		if (!line.starts_with("--- "))
		{
			i++;
			continue;
		}
		if (i + 1 >= lines.len() || !lines.get(i + 1).starts_with("+++ "))
		{
			*out_error = "patch file header is incomplete".copy(allocator);
			return false;
		}
		String raw_path  = lines.get(i + 1);
		String path_part = raw_path[4..];
		if (path_part.starts_with("b/")) path_part = path_part[2..];
		String path = "";
		if (!ai_proposal_path_normalize(allocator, path_part.trim(), &path))
		{
			*out_error = "proposal patch path is invalid or outside the workspace".copy(allocator);
			return false;
		}
		if (ai_draft_find(files, path) != null)
		{
			path.free(allocator);
			*out_error = "proposal contains duplicate file paths".copy(allocator);
			return false;
		}
		DString patch;
		patch.init(allocator, 128);
		patch.append_string(lines.get(i));
		patch.append_char('\n');
		patch.append_string(lines.get(i + 1));
		patch.append_char('\n');
		i += 2;
		bool has_hunk = false;
		while (i < lines.len())
		{
			String current = lines.get(i);
			if (current.starts_with("--- ") && i + 1 < lines.len() && lines.get(i + 1).starts_with("+++ "))
			{
				break;
			}
			if (current.starts_with("diff --git "))
			{
				i++;
				continue;
			}
			int old_start = 0;
			int old_count = 0;
			int new_start = 0;
			int new_count = 0;
			if (ai_patch_parse_hunk_header(current, &old_start, &old_count, &new_start, &new_count))
			{
				has_hunk = true;
				patch.append_string(current);
				patch.append_char('\n');
				i++;
				int old_seen = 0;
				int new_seen = 0;
				while (i < lines.len())
				{
					String body = lines.get(i);
					if (body.starts_with("@@")) break;
					if (body.len == 0 || body[0] == '\\')
					{
						if (body.len > 0) patch.append_string(body);
						if (body.len > 0) patch.append_char('\n');
						i++;
						continue;
					}
					char tag = body[0];
					if (tag != ' ' && tag != '-' && tag != '+')
					{
						if (old_seen >= old_count && new_seen >= new_count) break;
						*out_error = "invalid patch hunk line".copy(allocator);
						patch.free();
						path.free(allocator);
						return false;
					}
					if (old_seen >= old_count && new_seen >= new_count) break;
					patch.append_string(body);
					patch.append_char('\n');
					if (tag == ' ' || tag == '-') old_seen++;
					if (tag == ' ' || tag == '+') new_seen++;
					i++;
				}
				continue;
			}
			if (current.starts_with("diff --git ") || current.starts_with("index "))
			{
				i++;
				continue;
			}
			break;
		}
		if (!has_hunk)
		{
			patch.free();
			path.free(allocator);
			*out_error = "proposal patch has no hunks".copy(allocator);
			return false;
		}
		AiProposalDraftFile draft;
		draft.init(allocator);
		draft.kind = AiProposalDraftKind.PATCH;
		draft.path = path;
		draft.patch = patch.str_view().copy(allocator);
		patch.free();
		if (draft.patch.len > AI_PROPOSAL_MAX_FILE_BYTES)
		{
			draft.destroy(allocator);
			*out_error = "proposal patch exceeds the size limit".copy(allocator);
			return false;
		}
		files.push(draft);
		found_any = true;
	}
	if (!found_any)
	{
		*out_error = "diff block has no file headers".copy(allocator);
		return false;
	}
	return true;
}

fn void ai_fence_line(String text, usz start, usz* line_end, usz* next_start)
{
	usz i = start;
	while (i < text.len && text[i] != '\n' && text[i] != '\r') i++;
	*line_end = i;
	if (i < text.len && text[i] == '\r') i++;
	if (i < text.len && text[i] == '\n') i++;
	*next_start = i;
}

fn bool ai_fence_opening(String line, char* out_char, int* out_len, String* out_info)
{
	usz i = 0;
	while (i < line.len && (line[i] == ' ' || line[i] == '\t')) i++;
	if (i + 3 > line.len) return false;
	char marker = line[i];
	if (marker != '`' && marker != '~') return false;
	int count = 0;
	while (i < line.len && line[i] == marker && count < 16)
	{
		count++;
		i++;
	}
	if (count < 3) return false;
	*out_char = marker;
	*out_len = count;
	*out_info = line[i..].trim();
	return true;
}

fn bool ai_fence_closing(String line, char marker, int length)
{
	usz i = 0;
	while (i < line.len && (line[i] == ' ' || line[i] == '\t')) i++;
	int count = 0;
	while (i < line.len && line[i] == marker)
	{
		count++;
		i++;
	}
	if (count < length) return false;
	while (i < line.len)
	{
		if (line[i] != ' ' && line[i] != '\t') return false;
		i++;
	}
	return true;
}

fn void ai_fence_parse_info(String info, String* out_lang, String* out_path)
{
	*out_lang = "";
	*out_path = "";
	usz i      = 0;
	bool first = true;
	while (i < info.len)
	{
		while (i < info.len && (info[i] == ' ' || info[i] == '\t')) i++;
		if (i >= info.len) break;
		usz start = i;
		while (i < info.len && info[i] != ' ' && info[i] != '\t') i++;
		String token = info[start:i - start];
		if (first)
		{
			first = false;
			if (token.contains("="))
			{
				first = true;
			}
			else
			{
				*out_lang = token;
				continue;
			}
		}
		if (token.starts_with("path="))
		{
			*out_path = token[5..];
		}
		else if (token.starts_with("file="))
		{
			*out_path = token[5..];
		}
	}
	String value = *out_path;
	if (value.len >= 2 && value[0] == '"' && value[value.len - 1] == '"')
	{
		*out_path = value[1:value.len - 2];
	}
}

fn bool ai_proposal_parse_response(
	Allocator allocator,
	String response,
	List{AiProposalDraftFile}* out_files,
	String* out_error
)
{
	*out_error = "";
	List{AiProposalDraftFile}* files = out_files;
	usz line_start                   = 0;
	while (line_start < response.len)
	{
		usz line_end   = 0;
		usz next_start = 0;
		ai_fence_line(response, line_start, &line_end, &next_start);
		String line   = response[line_start:line_end - line_start];
		char marker   = 0;
		int fence_len = 0;
		String info   = "";
		if (!ai_fence_opening(line, &marker, &fence_len, &info))
		{
			line_start = next_start;
			continue;
		}
		usz content_start = next_start;
		usz content_end   = response.len;
		usz scan          = next_start;
		bool closed       = false;
		while (scan < response.len)
		{
			usz close_end  = 0;
			usz close_next = 0;
			ai_fence_line(response, scan, &close_end, &close_next);
			String close_line = response[scan:close_end - scan];
			if (ai_fence_closing(close_line, marker, fence_len))
			{
				content_end = scan;
				line_start = close_next;
				closed = true;
				break;
			}
			scan = close_next;
		}
		if (!closed)
		{
			line_start = response.len;
			continue;
		}
		String lang = "";
		String path = "";
		ai_fence_parse_info(info, &lang, &path);
		String block = response[content_start:content_end - content_start];
		if (block.len > 0 && block[block.len - 1] == '\n')
		{
			block = block[0:block.len - 1];
		}
		if (block.len > 0 && block[block.len - 1] == '\r')
		{
			block = block[0:block.len - 1];
		}
		bool is_json  = lang.len > 0 && (ai_redact_ci_equals(lang, "json") || ai_redact_ci_equals(lang, "jsonc"));
		bool is_patch = lang.len > 0 && (ai_redact_ci_equals(lang, "diff") || ai_redact_ci_equals(lang, "patch"));
		if (is_json)
		{
			String parse_error = "";
			if (!ai_proposal_parse_json_block(allocator, block, files, &parse_error))
			{
				if (parse_error.len > 0) parse_error.free(allocator);
				ai_proposal_draft_files_clear(files, allocator);
				*out_error = "invalid AI proposal JSON block".copy(allocator);
				return false;
			}
			continue;
		}
		if (is_patch)
		{
			String parse_error = "";
			if (!ai_patch_split_files(allocator, block, files, &parse_error))
			{
				if (parse_error.len > 0) parse_error.free(allocator);
				ai_proposal_draft_files_clear(files, allocator);
				*out_error = "invalid AI proposal diff block".copy(allocator);
				return false;
			}
			continue;
		}
		if (path.len > 0)
		{
			String normalized = "";
			if (!ai_proposal_path_normalize(allocator, path, &normalized))
			{
				ai_proposal_draft_files_clear(files, allocator);
				*out_error = "proposal path is invalid or outside the workspace".copy(allocator);
				return false;
			}
			if (ai_draft_find(files, normalized) != null)
			{
				normalized.free(allocator);
				ai_proposal_draft_files_clear(files, allocator);
				*out_error = "proposal contains duplicate file paths".copy(allocator);
				return false;
			}
			if (ai_proposal_text_has_nul(block) || block.len > AI_PROPOSAL_MAX_FILE_BYTES)
			{
				normalized.free(allocator);
				ai_proposal_draft_files_clear(files, allocator);
				*out_error = "proposal file content is invalid or too large".copy(allocator);
				return false;
			}
			AiProposalDraftFile draft;
			draft.init(allocator);
			draft.kind = AiProposalDraftKind.FULL_FILE;
			draft.path = normalized;
			draft.content = block.copy(allocator);
			files.push(draft);
		}
	}
	if (files.len() == 0)
	{
		*out_error = "no editable fenced block found in AI response".copy(allocator);
		return false;
	}
	return true;
}
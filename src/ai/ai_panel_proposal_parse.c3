module yun::ai;

import std::collections::list;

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
		bool is_json  = lang.len > 0 && (ai_ci_equals(lang, "json") || ai_ci_equals(lang, "jsonc"));
		bool is_patch = lang.len > 0 && (ai_ci_equals(lang, "diff") || ai_ci_equals(lang, "patch"));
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
			if (block.contains_char('\0') || block.len > AI_PROPOSAL_MAX_FILE_BYTES)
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
module yun::ai;

import std::collections::list;

fn bool ai_parse_uint_token(String text, usz* index, uint* out_value, bool* has_value)
{
	*out_value = 0;
	*has_value = false;
	uint value = 0;
	while (*index < text.len && text[*index] >= '0' && text[*index] <= '9')
	{
		value = value * 10 + (uint)(text[*index] - '0');
		*index += 1;
		*has_value = true;
	}
	if (!*has_value) return false;
	*out_value = value;
	return true;
}

fn bool ai_patch_parse_hunk_header(
	String line,
	int* out_old_start,
	int* out_old_count,
	int* out_new_start,
	int* out_new_count
)
{
	if (!line.starts_with("@@")) return false;
	usz i = 2;
	while (i < line.len && line[i] == ' ') i++;
	if (i >= line.len || line[i] != '-') return false;
	i++;
	uint old_start = 0;
	uint old_count = 1;
	bool has_old   = false;
	if (!ai_parse_uint_token(line, &i, &old_start, &has_old)) return false;
	if (i < line.len && line[i] == ',')
	{
		i++;
		uint parsed    = 0;
		bool has_count = false;
		if (!ai_parse_uint_token(line, &i, &parsed, &has_count)) return false;
		old_count = parsed;
	}
	while (i < line.len && line[i] == ' ') i++;
	if (i >= line.len || line[i] != '+') return false;
	i++;
	uint new_start = 0;
	uint new_count = 1;
	bool has_new   = false;
	if (!ai_parse_uint_token(line, &i, &new_start, &has_new)) return false;
	if (i < line.len && line[i] == ',')
	{
		i++;
		uint parsed    = 0;
		bool has_count = false;
		if (!ai_parse_uint_token(line, &i, &parsed, &has_count)) return false;
		new_count = parsed;
	}
	*out_old_start = (int)old_start;
	*out_old_count = (int)old_count;
	*out_new_start = (int)new_start;
	*out_new_count = (int)new_count;
	return true;
}

fn bool ai_patch_apply(Allocator allocator, String base, String patch, String* out_text, String* out_error)
{
	*out_text = "";
	*out_error = "";
	List{String} base_lines;
	base_lines.init(allocator);
	defer ai_string_lines_free(&base_lines, allocator);
	List{String} patch_lines;
	patch_lines.init(allocator);
	defer ai_string_lines_free(&patch_lines, allocator);
	bool base_trailing  = false;
	bool patch_trailing = false;
	ai_text_split_lines(allocator, base, &base_lines, &base_trailing);
	ai_text_split_lines(allocator, patch, &patch_lines, &patch_trailing);
	if (patch_lines.len() == 0)
	{
		*out_error = "empty patch".copy(allocator);
		return false;
	}
	List{String} out_lines;
	out_lines.init(allocator);
	defer ai_string_lines_free(&out_lines, allocator);
	usz cursor     = 0;
	sz i           = 0;
	int hunk_count = 0;
	while (i < patch_lines.len())
	{
		String line = patch_lines.get(i);
		if (line.starts_with(
			"--- "
		) || line.starts_with(
			"+++ "
		) || line.starts_with(
			"diff --git "
		) || line.starts_with("index ") || line.starts_with("new file mode") || line.starts_with("deleted file mode"))
		{
			i++;
			continue;
		}
		int old_start = 0;
		int old_count = 0;
		int new_start = 0;
		int new_count = 0;
		if (!ai_patch_parse_hunk_header(line, &old_start, &old_count, &new_start, &new_count))
		{
			*out_error = string::format(allocator, "invalid patch line %d", (long)(i + 1));
			return false;
		}
		hunk_count++;
		usz hunk_start = old_start > 0 ? (usz)(old_start - 1) : 0;
		if (hunk_start < cursor || hunk_start > (usz)base_lines.len())
		{
			*out_error = "patch hunk range is invalid or overlaps".copy(allocator);
			return false;
		}
		while (cursor < hunk_start)
		{
			out_lines.push(base_lines.get((sz)cursor).copy(allocator));
			cursor++;
		}
		i++;
		int old_seen    = 0;
		int new_seen    = 0;
		bool applied_ok = true;
		while (i < patch_lines.len())
		{
			String body = patch_lines.get(i);
			if (body.starts_with("@@")) break;
			if (body.starts_with("diff --git ") || body.starts_with("--- ") || body.starts_with("+++ "))
			{
				if (old_seen >= old_count && new_seen >= new_count) break;
			}
			if (body.len == 0)
			{
				i++;
				continue;
			}
			char tag = body[0];
			if (tag == '\\')
			{
				i++;
				continue;
			}
			if (tag == ' ' || tag == '-' || tag == '+')
			{
				String content = body[1..];
				if (tag == ' ')
				{
					if (old_seen >= old_count || cursor >= (usz)base_lines.len() || base_lines.get((sz)cursor)
						.compare_to(content) != 0)
					{
						*out_error = "patch context does not match file".copy(allocator);
						applied_ok = false;
						break;
					}
					out_lines.push(base_lines.get((sz)cursor).copy(allocator));
					cursor++;
					old_seen++;
					new_seen++;
					i++;
					continue;
				}
				if (tag == '-')
				{
					if (old_seen >= old_count || cursor >= (usz)base_lines.len() || base_lines.get((sz)cursor)
						.compare_to(content) != 0)
					{
						*out_error = "patch removal does not match file".copy(allocator);
						applied_ok = false;
						break;
					}
					cursor++;
					old_seen++;
					i++;
					continue;
				}
				if (new_seen >= new_count)
				{
					*out_error = "patch addition exceeds hunk count".copy(allocator);
					applied_ok = false;
					break;
				}
				out_lines.push(content.copy(allocator));
				new_seen++;
				i++;
				continue;
			}
			*out_error = "invalid patch hunk line".copy(allocator);
			applied_ok = false;
			break;
		}
		if (!applied_ok) return false;
		if (old_seen != old_count || new_seen != new_count)
		{
			*out_error = "patch hunk line counts do not match header".copy(allocator);
			return false;
		}
	}
	if (hunk_count == 0)
	{
		*out_error = "patch has no hunks".copy(allocator);
		return false;
	}
	if (cursor > (usz)base_lines.len())
	{
		*out_error = "patch exceeded file bounds".copy(allocator);
		return false;
	}
	while (cursor < (usz)base_lines.len())
	{
		out_lines.push(base_lines.get((sz)cursor).copy(allocator));
		cursor++;
	}
	bool trailing = base_lines.len() > 0 ? base_trailing : patch_trailing;
	String result = ai_join_lines(allocator, &out_lines, trailing);
	if (result.contains_char('\0'))
	{
		result.free(allocator);
		*out_error = "patch result contains a NUL byte".copy(allocator);
		return false;
	}
	if (result.len > AI_PROPOSAL_MAX_FILE_BYTES)
	{
		result.free(allocator);
		*out_error = "patch result exceeds the AI proposal size limit".copy(allocator);
		return false;
	}
	*out_text = result;
	return true;
}
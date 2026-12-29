module yun::ai;

import std::collections::list;
import std::core::dstring;

fn void ai_text_split_lines(Allocator allocator, String text, List{String}* lines, bool* trailing_newline)
{
	lines.clear();
	*trailing_newline = text.len > 0 && text[text.len - 1] == '\n';
	usz start = 0;
	usz i     = 0;
	while (i < text.len)
	{
		if (text[i] == '\n')
		{
			usz end = i;
			if (end > start && text[end - 1] == '\r') end--;
			lines.push(ai_str_copy(allocator, text[start:end - start]));
			start = i + 1;
		}
		i++;
	}
	if (start < text.len)
	{
		usz end = text.len;
		if (end > start && text[end - 1] == '\r') end--;
		lines.push(ai_str_copy(allocator, text[start:end - start]));
	}
}

fn void ai_string_lines_free(List{String}* lines, Allocator allocator)
{
	for (sz i = 0; i < lines.len(); i++)
	{
		ai_str_clear(lines.get_ref(i), allocator);
	}
	lines.clear();
	lines.free();
}

fn String ai_join_lines(Allocator allocator, List{String}* lines, bool trailing_newline)
{
	if (lines.len() == 0) return "";
	DString out;
	out.init(allocator, 128);
	for (sz i = 0; i < lines.len(); i++)
	{
		if (i > 0) out.append_char('\n');
		out.append_string(lines.get(i));
	}
	if (trailing_newline) out.append_char('\n');
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn usz ai_find_substring(String haystack, usz start, String needle)
{
	if (needle.len == 0 || start > haystack.len || haystack.len - start < needle.len) return (usz)-1;
	if (try found = haystack[start..].index_of(needle))
	{
		return start + (usz)found;
	}
	return (usz)-1;
}

fn bool ai_proposal_apply_old_new(
	Allocator allocator,
	String base,
	String old_text,
	String new_text,
	String* out_text,
	String* out_error
)
{
	*out_text = "";
	*out_error = "";
	if (old_text.len == 0)
	{
		*out_error = "edit old text is empty".copy(allocator);
		return false;
	}
	if (old_text.len > base.len)
	{
		*out_error = "edit old text was not found".copy(allocator);
		return false;
	}
	usz found = ai_find_substring(base, 0, old_text);
	if (found == (usz)-1)
	{
		*out_error = "edit old text was not found".copy(allocator);
		return false;
	}
	usz second = ai_find_substring(base, found + 1, old_text);
	if (second != (usz)-1)
	{
		*out_error = "edit old text is not unique".copy(allocator);
		return false;
	}
	DString out;
	out.init(allocator, (sz)(base.len - old_text.len + new_text.len));
	out.append_bytes(base[0:found]);
	out.append_string(new_text);
	out.append_bytes(base[found + old_text.len:base.len - found - old_text.len]);
	String result = out.str_view().copy(allocator);
	out.free();
	if (result.contains_char('\0'))
	{
		result.free(allocator);
		*out_error = "edit result contains a NUL byte".copy(allocator);
		return false;
	}
	if (result.len > AI_PROPOSAL_MAX_FILE_BYTES)
	{
		result.free(allocator);
		*out_error = "edit result exceeds the AI proposal size limit".copy(allocator);
		return false;
	}
	*out_text = result;
	return true;
}

fn void ai_proposal_append_diff(List{AiDiffLine}* out, Allocator allocator, AiDiffLineKind kind, String text)
{
	if (out.len() >= (sz)AI_DIFF_MAX_LINES) return;
	out.push({ .kind = kind, .text = ai_str_copy(allocator, text) });
}

fn void ai_diff_compute(Allocator allocator, String old_text, String new_text, List{AiDiffLine}* out)
{
	for (sz i = 0; i < out.len(); i++)
	{
		ai_str_clear(&out.get_ref(i).text, allocator);
	}
	out.clear();
	List{String} old_lines;
	old_lines.init(allocator);
	defer ai_string_lines_free(&old_lines, allocator);
	List{String} new_lines;
	new_lines.init(allocator);
	defer ai_string_lines_free(&new_lines, allocator);
	bool old_trailing = false;
	bool new_trailing = false;
	ai_text_split_lines(allocator, old_text, &old_lines, &old_trailing);
	ai_text_split_lines(allocator, new_text, &new_lines, &new_trailing);
	usz m = (usz)old_lines.len();
	usz n = (usz)new_lines.len();
	if (m == 0 && n == 0) return;
	if (m > AI_DIFF_LCS_LIMIT || n > AI_DIFF_LCS_LIMIT || m * n > AI_DIFF_LCS_LIMIT * AI_DIFF_LCS_LIMIT)
	{
		for (usz i = 0; i < m; i++)
		{
			ai_proposal_append_diff(out, allocator, AiDiffLineKind.REMOVE, old_lines.get((sz)i));
		}
		for (usz j = 0; j < n; j++)
		{
			ai_proposal_append_diff(out, allocator, AiDiffLineKind.ADD, new_lines.get((sz)j));
		}
		return;
	}
	usz width = n + 1;
	usz total = (m + 1) * width;
	List{int} table;
	table.init(allocator);
	defer table.free();
	for (usz k = 0; k < total; k++)
	{
		table.push(0);
	}
	sz i = (sz)m - 1;
	while (i >= 0)
	{
		sz j = (sz)n - 1;
		while (j >= 0)
		{
			if (old_lines.get(i).compare_to(new_lines.get(j)) == 0)
			{
				table.set((sz)((usz)i * width + (usz)j), table.get((sz)((usz)(i + 1) * width + (usz)(j + 1))) + 1);
			}
			else
			{
				int down  = table.get((sz)((usz)(i + 1) * width + (usz)j));
				int right = table.get((sz)((usz)i * width + (usz)(j + 1)));
				table.set((sz)((usz)i * width + (usz)j), down > right ? down : right);
			}
			j--;
		}
		i--;
	}
	usz oi = 0;
	usz nj = 0;
	while (oi < m && nj < n)
	{
		if (old_lines.get((sz)oi).compare_to(new_lines.get((sz)nj)) == 0)
		{
			ai_proposal_append_diff(out, allocator, AiDiffLineKind.CONTEXT, old_lines.get((sz)oi));
			oi++;
			nj++;
		}
		else if (table.get((sz)(oi * width + nj + 1)) >= table.get((sz)((oi + 1) * width + nj)))
		{
			ai_proposal_append_diff(out, allocator, AiDiffLineKind.ADD, new_lines.get((sz)nj));
			nj++;
		}
		else
		{
			ai_proposal_append_diff(out, allocator, AiDiffLineKind.REMOVE, old_lines.get((sz)oi));
			oi++;
		}
	}
	while (oi < m)
	{
		ai_proposal_append_diff(out, allocator, AiDiffLineKind.REMOVE, old_lines.get((sz)oi));
		oi++;
	}
	while (nj < n)
	{
		ai_proposal_append_diff(out, allocator, AiDiffLineKind.ADD, new_lines.get((sz)nj));
		nj++;
	}
}

fn bool ai_proposal_draft_apply(
	Allocator allocator,
	AiProposalDraftFile* draft,
	String base,
	String* out_new,
	String* out_error
)
{
	*out_new = "";
	*out_error = "";
	if (draft.kind == AiProposalDraftKind.FULL_FILE)
	{
		if (draft.content.contains_char('\0'))
		{
			*out_error = "proposed file content contains a NUL byte".copy(allocator);
			return false;
		}
		if (draft.content.len > AI_PROPOSAL_MAX_FILE_BYTES)
		{
			*out_error = "proposed file content exceeds the AI proposal size limit".copy(allocator);
			return false;
		}
		*out_new = draft.content.copy(allocator);
		return true;
	}
	if (draft.kind == AiProposalDraftKind.PATCH)
	{
		return ai_patch_apply(allocator, base, draft.patch, out_new, out_error);
	}
	if (draft.edits.len() == 0)
	{
		*out_error = "proposal has no edits".copy(allocator);
		return false;
	}
	String current = base.copy(allocator);
	for (sz i = 0; i < draft.edits.len(); i++)
	{
		String next       = "";
		String edit_error = "";
		if (!ai_proposal_apply_old_new(
			allocator,
			current,
			draft.edits[i].old_text,
			draft.edits[i].new_text,
			&next,
			&edit_error
		))
		{
			current.free(allocator);
			if (edit_error.len > 0)
			{
				*out_error = edit_error.copy(allocator);
				edit_error.free(allocator);
			}
			return false;
		}
		current.free(allocator);
		current = next;
	}
	*out_new = current;
	return true;
}

fn void ai_proposal_add_file(Allocator allocator, AiProposal* proposal, String path, String old_text, String new_text)
{
	AiProposalFile file;
	file.init(allocator);
	file.path = ai_panel_bounded_safe_copy(allocator, path, AI_PROPOSAL_MAX_PATH_BYTES);
	file.old_text = ai_str_copy(allocator, old_text);
	file.new_text = ai_str_copy(allocator, new_text);
	ai_diff_compute(allocator, old_text, new_text, &file.lines);
	proposal.files.push(file);
}
module yun::ai;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::encoding::json;

const usz AI_PROPOSAL_MAX_FILE_BYTES = 512 * 1024;
const usz AI_PROPOSAL_MAX_PATH_BYTES = 512;
const usz AI_DIFF_MAX_LINES          = 4000;
const usz AI_DIFF_LCS_LIMIT          = 400;

enum AiDiffLineKind : int
{
	CONTEXT,
	ADD,
	REMOVE,
}

struct AiDiffLine
{
	AiDiffLineKind kind;
	String text;
}

enum AiProposalDraftKind : int
{
	FULL_FILE,
	EDITS,
	PATCH,
}

struct AiProposalEdit
{
	String old_text;
	String new_text;
}

struct AiProposalDraftFile
{
	String path;
	AiProposalDraftKind kind;
	String content;
	String patch;
	List{AiProposalEdit} edits;
}

struct AiProposalFile
{
	String path;
	String old_text;
	String new_text;
	List{AiDiffLine} lines;
}

enum AiProposalStatus : int
{
	PENDING,
	APPLIED,
	REJECTED,
	UNDONE,
}

struct AiProposal
{
	int id;
	int session_id;
	String title;
	AiProposalStatus status;
	List{AiProposalFile} files;
}

fn void AiProposalDraftFile.init(&self, Allocator allocator)
{
	*self = { };
	self.path = "";
	self.content = "";
	self.patch = "";
	self.edits.init(allocator);
}

fn void AiProposalDraftFile.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.path, allocator);
	ai_str_clear(&self.content, allocator);
	ai_str_clear(&self.patch, allocator);
	for (sz i = 0; i < self.edits.len(); i++)
	{
		ai_str_clear(&self.edits[i].old_text, allocator);
		ai_str_clear(&self.edits[i].new_text, allocator);
	}
	self.edits.free();
}

fn void ai_proposal_draft_files_clear(List{AiProposalDraftFile}* files, Allocator allocator)
{
	for (sz i = 0; i < files.len(); i++)
	{
		files.get_ref(i).destroy(allocator);
	}
	files.clear();
}

fn void ai_proposal_draft_files_destroy(List{AiProposalDraftFile}* files, Allocator allocator)
{
	ai_proposal_draft_files_clear(files, allocator);
	files.free();
}

fn bool ai_proposal_path_normalize(Allocator allocator, String raw, String* out_path)
{
	*out_path = "";
	if (raw.len == 0 || raw.len > AI_PROPOSAL_MAX_PATH_BYTES) return false;
	if (raw[0] == '/' || raw[0] == '\\' || raw[0] == '~') return false;
	if (raw.len >= 2 && raw[1] == ':') return false;
	DString normalized;
	normalized.init(allocator, (sz)raw.len);
	defer normalized.free();
	usz start = 0;
	while (start < raw.len && raw[start] == '.')
	{
		if (start + 1 < raw.len && (raw[start + 1] == '/' || raw[start + 1] == '\\'))
		{
			start += 2;
		}
		else
		{
			break;
		}
	}
	if (start >= raw.len) return false;
	for (usz i = start; i < raw.len; i++)
	{
		char c   = raw[i];
		int code = (int)c & 0xFF;
		if (code < 32 || code == 127) return false;
		if (c == ':') return false;
		if (c == '\\') c = '/';
		if (c == '/')
		{
			String current_view = normalized.str_view();
			if (current_view.len == 0 || current_view[current_view.len - 1] == '/') continue;
		}
		normalized.append_char(c);
	}
	String value = normalized.str_view();
	while (value.len > 0 && value[value.len - 1] == '/')
	{
		value = value[0:value.len - 1];
	}
	if (value.len == 0) return false;
	usz scan = 0;
	while (scan < value.len)
	{
		int cp       = 0;
		int consumed = ai_sanitize_utf8_decode(value, &scan, &cp);
		if (consumed <= 0) return false;
		if (ai_sanitize_is_control(cp) || ai_sanitize_is_bidi_or_hidden(cp)) return false;
	}
	usz segment = 0;
	for (usz i = 0; i <= value.len; i++)
	{
		if (i == value.len || value[i] == '/')
		{
			String part = value[segment:i - segment];
			if (part.len == 2 && part[0] == '.' && part[1] == '.') return false;
			if (part.len == 0) return false;
			segment = i + 1;
		}
	}
	*out_path = value.copy(allocator);
	return true;
}

fn void AiProposalEdit.init(&self)
{
	*self = { };
}

fn void AiProposalEdit.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.old_text, allocator);
	ai_str_clear(&self.new_text, allocator);
}

fn void AiProposalFile.init(&self, Allocator allocator)
{
	*self = { };
	self.path = "";
	self.old_text = "";
	self.new_text = "";
	self.lines.init(allocator);
}

fn void AiProposalFile.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.path, allocator);
	ai_str_clear(&self.old_text, allocator);
	ai_str_clear(&self.new_text, allocator);
	for (sz i = 0; i < self.lines.len(); i++)
	{
		ai_str_clear(&self.lines[i].text, allocator);
	}
	self.lines.free();
}

fn void AiProposal.init(&self, Allocator allocator)
{
	*self = { };
	self.id = 0;
	self.session_id = -1;
	self.title = "";
	self.files.init(allocator);
}

fn void AiProposal.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.title, allocator);
	for (sz i = 0; i < self.files.len(); i++)
	{
		self.files.get_ref(i).destroy(allocator);
	}
	self.files.free();
}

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

fn bool ai_proposal_text_has_nul(String text)
{
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == 0) return true;
	}
	return false;
}

fn usz ai_find_substring(String haystack, usz start, String needle)
{
	if (needle.len == 0 || start > haystack.len || haystack.len - start < needle.len) return (usz)-1;
	for (usz i = start; i + needle.len <= haystack.len; i++)
	{
		bool match = true;
		for (usz j = 0; j < needle.len; j++)
		{
			if (haystack[i + j] != needle[j])
			{
				match = false;
				break;
			}
		}
		if (match) return i;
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
	if (ai_proposal_text_has_nul(result))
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
	if (ai_proposal_text_has_nul(result))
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
		if (ai_proposal_text_has_nul(draft.content))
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
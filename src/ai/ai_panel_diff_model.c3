module yun::ai;

import std::collections::list;
import std::core::dstring;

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
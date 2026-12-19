module yun::ai;

import std::collections::list;
import std::core::dstring;

const usz AI_INLINE_MAX_COMPLETION_BYTES  = 8 * 1024;
const int AI_INLINE_MAX_COMPLETION_LINES  = 64;
const usz AI_INLINE_MAX_STREAM_BYTES      = AI_INLINE_MAX_COMPLETION_BYTES + 128;
const usz AI_INLINE_MAX_CONTEXT_BYTES     = 24 * 1024;
const usz AI_INLINE_MAX_PREFIX_BYTES      = 3 * 1024;
const usz AI_INLINE_MAX_SUFFIX_BYTES      = 3 * 1024;
const usz AI_INLINE_MAX_HEAD_BYTES        = 4 * 1024;
const int AI_INLINE_MAX_HEAD_LINES        = 40;
const usz AI_INLINE_MAX_IMPORTS_BYTES     = 2 * 1024;
const usz AI_INLINE_MAX_SELECTION_BYTES   = 2 * 1024;
const usz AI_INLINE_MAX_DIAGNOSTICS_BYTES = 2 * 1024;
const int AI_INLINE_MAX_DIAGNOSTICS       = 20;
const usz AI_INLINE_MAX_OPEN_FILE_BYTES   = 2 * 1024;
const int AI_INLINE_MAX_OPEN_FILES        = 8;
const usz AI_INLINE_MAX_PATH_BYTES        = 512;
const int AI_INLINE_BYTES_PER_TOKEN       = 4;
const usz AI_INLINE_CONTEXT_ITEM_OVERHEAD = 24;

const String AI_INLINE_SYSTEM_PROMPT = "You are an inline code completion assistant in a code editor. Reply with only the text to insert at the cursor. Do not add explanations or Markdown code fences around the whole answer unless the code itself requires them. Preserve indentation, tabs, and line breaks.";

struct AiInlineOpenFile
{
	String path;
	String content;
	bool attached;
}

struct AiInlineDiagnostic
{
	uint line;
	uint column;
	int severity;
	String message;
}

struct AiInlineContextInput
{
	String language_id;
	String path;
	String project_root;
	uint cursor_line;
	uint cursor_column;
	bool has_selection;
	String selection;
	uint selection_start_line;
	uint selection_end_line;
	String prefix;
	String suffix;
	String head;
	String imports;
	AiInlineDiagnostic[] diagnostics;
	AiInlineOpenFile[] open_files;
	bool include_open_files;
	bool include_diagnostics;
	bool include_imports;
	usz byte_budget;
}

struct AiInlinePrompt
{
	List{AiMessage} messages;
	List{AiContextItem} context;
	usz bytes_used;
	usz token_estimate;
}

fn bool ai_inline_fail(Allocator allocator, AiError* out_error, AiErrorKind kind, String message)
{
	if (out_error != null && out_error.kind == AiErrorKind.NONE)
	{
		out_error.set(allocator, kind, 0, false, message);
	}
	return false;
}

fn void AiInlinePrompt.init(&self, Allocator allocator)
{
	self.messages.init(allocator, 2);
	self.context.init(allocator, 2);
	self.bytes_used = 0;
	self.token_estimate = 0;
}

fn void AiInlinePrompt.destroy(&self, Allocator allocator)
{
	for (sz i = 0; i < self.messages.len(); i++)
	{
		self.messages.get_ref(i).destroy(allocator);
	}
	self.messages.free();
	for (sz i = 0; i < self.context.len(); i++)
	{
		self.context.get_ref(i).destroy(allocator);
	}
	self.context.free();
	self.bytes_used = 0;
	self.token_estimate = 0;
}

fn void ai_inline_prompt_destroy(Allocator allocator, AiInlinePrompt* prompt)
{
	if (!prompt) return;
	prompt.destroy(allocator);
}

fn bool ai_inline_utf8_continuation(char c)
{
	return (((int)c) & 0xC0) == 0x80;
}

<* Returns a UTF-8 safe prefix length no larger than max_bytes. *>
fn usz ai_inline_utf8_prefix_len(String text, usz max_bytes)
{
	if (max_bytes >= text.len) return text.len;
	if (max_bytes == 0) return 0;
	usz n = max_bytes;
	while (n > 0 && ai_inline_utf8_continuation(text[n])) n--;
	return n;
}

<* Returns a UTF-8 safe start index for a suffix of at most max_bytes bytes. *>
fn usz ai_inline_utf8_suffix_start(String text, usz max_bytes)
{
	if (max_bytes >= text.len) return 0;
	if (max_bytes == 0) return text.len;
	usz start = text.len - max_bytes;
	while (start < text.len && ai_inline_utf8_continuation(text[start])) start++;
	return start;
}

fn String ai_inline_copy_prefix(Allocator allocator, String text, usz max_bytes)
{
	usz n = ai_inline_utf8_prefix_len(text, max_bytes);
	if (n == 0) return "";
	return text[0:n].copy(allocator);
}

fn String ai_inline_copy_suffix(Allocator allocator, String text, usz max_bytes)
{
	usz start = ai_inline_utf8_suffix_start(text, max_bytes);
	if (start >= text.len) return "";
	return text[start:text.len - start].copy(allocator);
}

fn String ai_inline_truncate_utf8(Allocator allocator, String text, usz max_bytes)
{
	return ai_inline_copy_prefix(allocator, text, max_bytes);
}

fn usz ai_inline_estimated_tokens(usz bytes)
{
	return (bytes + (usz)AI_INLINE_BYTES_PER_TOKEN - 1) / (usz)AI_INLINE_BYTES_PER_TOKEN;
}

fn char ai_inline_lower(char c)
{
	if (c >= 'A' && c <= 'Z') return (char)(c + 32);
	return c;
}

fn bool ai_inline_ci_equals(String a, String b)
{
	if (a.len != b.len) return false;
	for (usz i = 0; i < a.len; i++)
	{
		if (ai_inline_lower(a[i]) != ai_inline_lower(b[i])) return false;
	}
	return true;
}

fn bool ai_inline_ci_starts_with(String text, String prefix)
{
	if (prefix.len > text.len) return false;
	for (usz i = 0; i < prefix.len; i++)
	{
		if (ai_inline_lower(text[i]) != ai_inline_lower(prefix[i])) return false;
	}
	return true;
}

fn bool ai_inline_segment_sensitive(String segment)
{
	String[] names = {
		"secret",
		"secrets",
		"credential",
		"credentials",
		"token",
		"tokens",
		"password",
		"passwords",
		"passwd",
		"apikey",
		"key",
		"keys",
		"private",
		"id_rsa",
		"id_dsa",
		"id_ecdsa",
		"id_ed25519",
		"pem",
		"crt",
		"cer",
		"der",
		"p12",
		"pfx",
		"jks",
		"kdbx",
		"ppk",
		"ovpn",
		"keystore",
		"truststore",
		"gpg",
		"asc",
		"netrc",
		"npmrc",
		"pypirc",
		"htpasswd",
	};
	if (segment.len == 0) return false;
	for (usz i = 0; i < names.len; i++)
	{
		if (ai_inline_ci_equals(segment, names[i])) return true;
	}
	return false;
}

fn bool ai_inline_component_skip(String comp)
{
	return ai_inline_ci_equals(
		comp,
		".git"
	) || ai_inline_ci_equals(
		comp,
		".yun"
	) || ai_inline_ci_equals(
		comp,
		".ssh"
	) || ai_inline_ci_equals(comp, ".gnupg") || ai_inline_ci_equals(comp, ".aws") || ai_inline_ci_equals(comp, ".kube");
}

fn bool ai_inline_has_skipped_component(String path)
{
	usz start = 0;
	for (usz i = 0; i <= path.len; i++)
	{
		bool sep = i == path.len || path[i] == '/' || path[i] == '\\';
		if (!sep) continue;
		usz len = i - start;
		if (len > 0 && ai_inline_component_skip(path[start:len])) return true;
		start = i + 1;
	}
	return false;
}

fn usz ai_inline_basename_start(String path)
{
	usz start = 0;
	for (usz i = 0; i < path.len; i++)
	{
		if (path[i] == '/' || path[i] == '\\') start = i + 1;
	}
	return start;
}

<* Returns true for .git/.yun metadata, secret files, keys, certs, and credentials. *>
fn bool ai_inline_is_secret_path(String path)
{
	if (path.len == 0) return true;
	if (ai_inline_has_skipped_component(path)) return true;
	usz base_start = ai_inline_basename_start(path);
	String base    = path[base_start:path.len - base_start];
	if (base.len == 0) return true;
	if (ai_inline_ci_starts_with(base, ".env")) return true;
	if (ai_inline_ci_equals(
		base,
		"auth.json"
	) || ai_inline_ci_equals(
		base,
		".git-credentials"
	) || ai_inline_ci_equals(base, "service-account.json")) return true;
	if (ai_inline_ci_starts_with(
		base,
		"id_rsa"
	) || ai_inline_ci_starts_with(
		base,
		"id_dsa"
	) || ai_inline_ci_starts_with(base, "id_ecdsa") || ai_inline_ci_starts_with(base, "id_ed25519"))
	{
		return true;
	}
	usz segment_start = 0;
	for (usz i = 0; i <= base.len; i++)
	{
		bool sep = i == base.len || base[i] == '.' || base[i] == '_' || base[i] == '-';
		if (!sep) continue;
		if (i > segment_start && ai_inline_segment_sensitive(base[segment_start:i - segment_start])) return true;
		segment_start = i + 1;
	}
	return false;
}

fn bool ai_inline_has_parent_component(String path)
{
	usz start = 0;
	for (usz i = 0; i <= path.len; i++)
	{
		bool sep = i == path.len || path[i] == '/' || path[i] == '\\';
		if (!sep) continue;
		usz len = i - start;
		if (len == 2 && path[start] == '.' && path[start + 1] == '.') return true;
		start = i + 1;
	}
	return false;
}

fn String ai_inline_trim_root_prefix(String root)
{
	usz end = root.len;
	while (end > 0 && (root[end - 1] == '/' || root[end - 1] == '\\')) end--;
	return root[0:end];
}

<* Lexically checks whether an absolute path lies under project_root without .. escapes. *>
fn bool ai_inline_path_within_root(String project_root, String path)
{
	if (project_root.len == 0 || path.len == 0) return false;
	if (ai_inline_has_parent_component(path)) return false;
	String root = ai_inline_trim_root_prefix(project_root);
	if (root.len == 0)
	{
		if (project_root.len > 0 && (project_root[0] == '/' || project_root[0] == '\\'))
		{
			return path.len > 0 && (path[0] == '/' || path[0] == '\\');
		}
		return false;
	}
	if (path.len < root.len) return false;
	for (usz i = 0; i < root.len; i++)
	{
		char a = path[i];
		char b = root[i];
		if (a == '\\') a = '/';
		if (b == '\\') b = '/';
		if (a != b) return false;
	}
	if (path.len == root.len) return true;
	char next = path[root.len];
	return next == '/' || next == '\\';
}

fn String ai_inline_display_path(Allocator allocator, String project_root, String path)
{
	if (ai_inline_path_within_root(project_root, path))
	{
		String root = ai_inline_trim_root_prefix(project_root);
		usz start   = root.len;
		if (start < path.len && (path[start] == '/' || path[start] == '\\')) start++;
		if (start < path.len) return path[start:path.len - start].copy(allocator);
	}
	return path.len > 0 ? path.copy(allocator) : "".copy(allocator);
}

fn String ai_inline_display_path_view(String project_root, String path)
{
	if (ai_inline_path_within_root(project_root, path))
	{
		String root = ai_inline_trim_root_prefix(project_root);
		usz start   = root.len;
		if (start < path.len && (path[start] == '/' || path[start] == '\\')) start++;
		if (start < path.len) return path[start:path.len - start];
	}
	return path;
}

fn void ai_inline_append_bounded_prefix(DString* out, String text, usz max_bytes, usz* remaining)
{
	if (text.len == 0 || max_bytes == 0 || *remaining == 0) return;
	usz cap = max_bytes < *remaining ? max_bytes : *remaining;
	usz n   = ai_inline_utf8_prefix_len(text, cap);
	if (n == 0) return;
	out.append_bytes(text.ptr[0:n]);
	*remaining -= n;
}

fn void ai_inline_append_bounded_suffix(DString* out, String text, usz max_bytes, usz* remaining)
{
	if (text.len == 0 || max_bytes == 0 || *remaining == 0) return;
	usz cap   = max_bytes < *remaining ? max_bytes : *remaining;
	usz start = ai_inline_utf8_suffix_start(text, cap);
	if (start >= text.len) return;
	usz len = text.len - start;
	out.append_bytes(text.ptr[start:len]);
	*remaining -= len;
}

fn bool ai_inline_append_label(DString* out, String label, usz* remaining)
{
	if (*remaining <= label.len + 8) return false;
	out.append_string(label);
	*remaining -= label.len;
	return true;
}

fn bool ai_inline_open_file_before(AiInlineOpenFile a, AiInlineOpenFile b, String project_root)
{
	String ap = ai_inline_display_path_view(project_root, a.path);
	String bp = ai_inline_display_path_view(project_root, b.path);
	return ap.compare_to(bp) < 0;
}

fn bool ai_inline_diag_severity_name(int severity, String* out)
{
	switch (severity)
	{
		case 1:
			*out = "error";
			return true;
		case 2:
			*out = "warning";
			return true;
		case 3:
			*out = "info";
			return true;
		case 4:
			*out = "hint";
			return true;
		default:
			*out = "diagnostic";
			return true;
	}
}

<*
 Builds bounded system/user messages and deterministic context items for an inline completion request.
 The current buffer path is rejected when it matches secret/excluded path rules. Other files are skipped
 unless explicitly attached, non-secret, and within the project root.
*>
fn bool ai_inline_build_prompt(
	Allocator allocator,
	AiInlineContextInput* input,
	AiInlinePrompt* out,
	AiError* out_error
)
{
	out.init(allocator);
	if (!input)
	{
		out.destroy(allocator);
		return ai_inline_fail(allocator, out_error, AiErrorKind.CONFIG, "AI inline context is missing");
	}
	if (ai_inline_is_secret_path(input.path))
	{
		out.destroy(allocator);
		return ai_inline_fail(
			allocator,
			out_error,
			AiErrorKind.CONFIG,
			"AI inline completion is not available for sensitive or excluded files"
		);
	}
	usz budget = input.byte_budget == 0 ? (usz)AI_INLINE_MAX_CONTEXT_BYTES : input.byte_budget;
	if (budget > (usz)AI_INLINE_MAX_CONTEXT_BYTES) budget = (usz)AI_INLINE_MAX_CONTEXT_BYTES;
	usz remaining = budget;

	AiMessage system_message = ai_message_make(allocator, AiRole.SYSTEM, (String)AI_INLINE_SYSTEM_PROMPT);
	out.messages.push(system_message);

	DString user;
	user.init(allocator, 256);

	String language  = input.language_id.len > 0 ? input.language_id : "text";
	String full_path = ai_inline_display_path_view(input.project_root, input.path);
	usz path_len     = ai_inline_utf8_prefix_len(full_path, (usz)AI_INLINE_MAX_PATH_BYTES);
	String path      = full_path[0:path_len];
	{
		DString header;
		header.init(allocator, 128);
		header.append_string("Language: ");
		header.append_string(language);
		header.append_string("\nPath: ");
		header.append_string(path);
		(void)header.appendf("\nCursor: line %d, column %d\n", (long)input.cursor_line, (long)input.cursor_column);
		String header_text = header.str_view();
		usz take           = header_text.len < remaining ? header_text.len : remaining;
		take = ai_inline_utf8_prefix_len(header_text, take);
		if (take > 0)
		{
			user.append_bytes(header_text.ptr[0:take]);
			remaining -= take;
		}
		header.free();
	}

	if (input.prefix.len > 0 && ai_inline_append_label(&user, "\nBefore cursor:\n", &remaining))
	{
		ai_inline_append_bounded_suffix(&user, input.prefix, AI_INLINE_MAX_PREFIX_BYTES, &remaining);
	}
	if (input.suffix.len > 0 && ai_inline_append_label(&user, "\nAfter cursor:\n", &remaining))
	{
		ai_inline_append_bounded_prefix(&user, input.suffix, AI_INLINE_MAX_SUFFIX_BYTES, &remaining);
	}
	if (input.include_imports && input.imports.len > 0 && ai_inline_append_label(&user, "\nImports:\n", &remaining))
	{
		ai_inline_append_bounded_prefix(&user, input.imports, AI_INLINE_MAX_IMPORTS_BYTES, &remaining);
		if (user.len() > 0 && user.char_at(user.len() - 1) != '\n' && remaining > 0)
		{
			user.append_char('\n');
			remaining--;
		}
	}
	if (input.head.len > 0 && ai_inline_append_label(&user, "\nFile head:\n", &remaining))
	{
		ai_inline_append_bounded_prefix(&user, input.head, AI_INLINE_MAX_HEAD_BYTES, &remaining);
		if (user.len() > 0 && user.char_at(user.len() - 1) != '\n' && remaining > 0)
		{
			user.append_char('\n');
			remaining--;
		}
	}
	if (input.has_selection && input.selection.len > 0)
	{
		DString label;
		label.init(allocator, 64);
		(void)label.appendf(
			"\nSelection (lines %d-%d):\n",
			(long)(input.selection_start_line > 0 ? input.selection_start_line : 1),
			(long)(input.selection_end_line > 0 ? input.selection_end_line : input.selection_start_line)
		);
		if (ai_inline_append_label(&user, label.str_view(), &remaining))
		{
			ai_inline_append_bounded_prefix(&user, input.selection, AI_INLINE_MAX_SELECTION_BYTES, &remaining);
		}
		label.free();
	}

	usz user_bytes   = (usz)user.len();
	String user_text = user.str_view().copy(allocator);
	user.free();
	out.messages.push(ai_message_make(allocator, AiRole.USER, user_text));
	user_text.free(allocator);
	usz counted = user_bytes < budget ? user_bytes : budget;
	out.bytes_used = counted;
	usz used_total = counted;

	if (input.include_diagnostics && input.diagnostics.len > 0)
	{
		DString body;
		body.init(allocator, 128);
		usz content_cap = AI_INLINE_MAX_DIAGNOSTICS_BYTES;
		if (content_cap > remaining) content_cap = remaining;
		usz content_left = content_cap;
		int emitted      = 0;
		for (usz i = 0; i < input.diagnostics.len && (int)i < AI_INLINE_MAX_DIAGNOSTICS; i++)
		{
			AiInlineDiagnostic diag = input.diagnostics[i];
			if (diag.message.len == 0) continue;
			if (content_left <= 16) break;
			String severity = "diagnostic";
			ai_inline_diag_severity_name(diag.severity, &severity);
			DString line;
			line.init(allocator, 64);
			(void)line.appendf("%s:%d:%d: %s: ", path, (long)diag.line, (long)diag.column, severity);
			String prefix = line.str_view();
			if (prefix.len + 8 >= content_left)
			{
				line.free();
			}
			else
			{
				body.append_bytes(prefix.ptr[0:prefix.len]);
				content_left -= prefix.len;
				ai_inline_append_bounded_prefix(&body, diag.message, content_left, &content_left);
				if (content_left > 0)
				{
					body.append_char('\n');
					content_left--;
				}
				emitted++;
			}
			line.free();
		}
		if (body.len() > 0)
		{
			usz content_len = (usz)body.len();
			usz overhead    = AI_INLINE_CONTEXT_ITEM_OVERHEAD + path.len;
			if (overhead + content_len > remaining)
			{
				body.free();
			}
			else
			{
				AiContextItem item = { .kind = AiContextKind.DIAGNOSTICS };
				ai_str_set(&item.path, allocator, path);
				String content = body.str_view().copy(allocator);
				ai_str_set(&item.content, allocator, content);
				content.free(allocator);
				out.context.push(item);
				remaining -= overhead + content_len;
				used_total += overhead + content_len;
			}
		}
		else
		{
			body.free();
		}
	}

	if (input.include_open_files && input.open_files.len > 0)
	{
		List{int} candidates;
		candidates.init(allocator, 16);
		for (usz i = 0; i < input.open_files.len; i++)
		{
			AiInlineOpenFile file = input.open_files[i];
			if (file.path.len == 0) continue;
			if (file.path.compare_to(input.path) == 0) continue;
			if (ai_inline_is_secret_path(file.path)) continue;
			if (!file.attached && !ai_inline_path_within_root(input.project_root, file.path)) continue;
			candidates.push((int)i);
		}
		for (sz i = 1; i < candidates.len(); i++)
		{
			int cur = candidates[i];
			sz j    = i - 1;
			while (j >= 0 && ai_inline_open_file_before(
				input.open_files[candidates[j]],
				input.open_files[cur],
				input.project_root
			))
			{
				candidates[j + 1] = candidates[j];
				j--;
			}
			candidates[j + 1] = cur;
		}
		int added = 0;
		for (sz ci = 0; ci < candidates.len() && added < AI_INLINE_MAX_OPEN_FILES; ci++)
		{
			AiInlineOpenFile file = input.open_files[candidates[ci]];
			String display        = ai_inline_display_path(allocator, input.project_root, file.path);
			usz display_len       = ai_inline_utf8_prefix_len(display, (usz)AI_INLINE_MAX_PATH_BYTES);
			String display_view   = display[0:display_len];
			usz overhead          = AI_INLINE_CONTEXT_ITEM_OVERHEAD + display_view.len;
			if (overhead + 16 > remaining)
			{
				display.free(allocator);
				break;
			}
			usz content_cap = AI_INLINE_MAX_OPEN_FILE_BYTES;
			if (content_cap > remaining - overhead) content_cap = remaining - overhead;
			usz content_len = ai_inline_utf8_prefix_len(file.content, content_cap);
			if (content_len == 0)
			{
				display.free(allocator);
				continue;
			}
			AiContextItem item = { .kind = AiContextKind.OPEN_FILE };
			ai_str_set(&item.path, allocator, display_view);
			ai_str_set(&item.content, allocator, file.content[0:content_len]);
			out.context.push(item);
			remaining -= overhead + content_len;
			used_total += overhead + content_len;
			added++;
			display.free(allocator);
		}
		candidates.free();
	}

	out.bytes_used = used_total;
	out.token_estimate = ai_inline_estimated_tokens(used_total);
	return true;
}

enum AiInlineCompletionStatus : int
{
	OK,
	EMPTY,
	OVERSIZED,
	INVALID,
}

fn bool ai_inline_is_trim_space(char c)
{
	return c == ' ' || c == '\t' || c == '\r' || c == '\n';
}

fn bool ai_inline_completion_open_fence(String line, char* out_char, int* out_count)
{
	usz start = 0;
	usz end   = line.len;
	while (start < end && (line[start] == ' ' || line[start] == '\t' || line[start] == '\r')) start++;
	while (end > start && (line[end - 1] == ' ' || line[end - 1] == '\t' || line[end - 1] == '\r')) end--;
	if (end - start < 3) return false;
	char fence = line[start];
	if (fence != '`' && fence != '~') return false;
	int count = 0;
	while (start + (usz)count < end && line[start + (usz)count] == fence) count++;
	if (count < 3) return false;
	*out_char = fence;
	*out_count = count;
	return true;
}

fn bool ai_inline_completion_fence_line(String line, char* out_char, int* out_count)
{
	usz start = 0;
	usz end   = line.len;
	while (start < end && (line[start] == ' ' || line[start] == '\t' || line[start] == '\r')) start++;
	while (end > start && (line[end - 1] == ' ' || line[end - 1] == '\t' || line[end - 1] == '\r')) end--;
	if (end - start < 3) return false;
	char fence = line[start];
	if (fence != '`' && fence != '~') return false;
	int count = 0;
	for (usz i = start; i < end; i++)
	{
		if (line[i] == fence)
		{
			count++;
		}
		else if (line[i] == ' ' || line[i] == '\t')
		{
			break;
		}
		else
		{
			count = 0;
			break;
		}
	}
	if (count < 3) return false;
	*out_char = fence;
	*out_count = count;
	return true;
}

<*
 Normalizes a provider completion: converts CRLF/CR to LF, validates UTF-8 and control characters, and
 strips one Markdown code fence only when the entire response is wrapped in matching fences. Rejects
 empty/whitespace-only, oversized, or invalid completions.
*>
fn AiInlineCompletionStatus ai_inline_normalize_completion(Allocator allocator, String raw, String* out)
{
	*out = "";
	if (raw.len == 0) return AiInlineCompletionStatus.EMPTY;
	if (!ai_http_valid_utf8(raw)) return AiInlineCompletionStatus.INVALID;
	DString normalized;
	normalized.init(allocator, (sz)(raw.len + 1));
	for (usz i = 0; i < raw.len; i++)
	{
		char c = raw[i];
		if (c == '\r')
		{
			if (i + 1 < raw.len && raw[i + 1] == '\n') i++;
			normalized.append_char('\n');
		}
		else
		{
			normalized.append_char(c);
		}
	}
	String text = normalized.str_view();
	for (usz i = 0; i < text.len; i++)
	{
		char c = text[i];
		if ((int)c == 0)
		{
			normalized.free();
			return AiInlineCompletionStatus.INVALID;
		}
		int b = (int)c & 0xFF;
		if ((b < 0x20 && c != '\n' && c != '\t') || b == 0x7F)
		{
			normalized.free();
			return AiInlineCompletionStatus.INVALID;
		}
	}
	usz content_start = 0;
	usz content_end   = text.len;
	usz first_nl      = text.len;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '\n')
		{
			first_nl = i;
			break;
		}
	}
	char open_char   = 0;
	int open_count   = 0;
	bool first_fence = ai_inline_completion_open_fence(text[0:first_nl], &open_char, &open_count);
	if (first_fence && first_nl < text.len)
	{
		usz last_end = text.len;
		while (last_end > 0 && ai_inline_is_trim_space(text[last_end - 1])) last_end--;
		if (last_end > first_nl)
		{
			usz last_start = last_end;
			while (last_start > 0 && text[last_start - 1] != '\n') last_start--;
			char close_char = 0;
			int close_count = 0;
			bool close_fence = ai_inline_completion_fence_line(
				text[last_start:last_end - last_start],
				&close_char,
				&close_count
			);
			if (close_fence && close_char == open_char && close_count >= open_count && last_start > first_nl + 1)
			{
				content_start = first_nl + 1;
				content_end = last_start;
				if (content_end > content_start && text[content_end - 1] == '\n') content_end--;
			}
		}
	}
	usz content_len = content_end > content_start ? content_end - content_start : 0;
	if (content_len == 0)
	{
		normalized.free();
		return AiInlineCompletionStatus.EMPTY;
	}
	bool any_non_space = false;
	int lines          = 1;
	for (usz i = content_start; i < content_end; i++)
	{
		char c = text[i];
		if (c == '\n') lines++;
		if (!ai_inline_is_trim_space(c)) any_non_space = true;
	}
	if (!any_non_space)
	{
		normalized.free();
		return AiInlineCompletionStatus.EMPTY;
	}
	if (content_len > (usz)AI_INLINE_MAX_COMPLETION_BYTES || lines > AI_INLINE_MAX_COMPLETION_LINES)
	{
		normalized.free();
		return AiInlineCompletionStatus.OVERSIZED;
	}
	*out = text[content_start:content_len].copy(allocator);
	normalized.free();
	return AiInlineCompletionStatus.OK;
}

fn String ai_inline_completion_status_name(AiInlineCompletionStatus status)
{
	switch (status)
	{
		case OK:
			return "ok";
		case EMPTY:
			return "empty";
		case OVERSIZED:
			return "oversized";
		case INVALID:
			return "invalid";
	}
}

<* Returns the UTF-8 byte length accepted by a word-wise completion accept. *>
fn usz ai_inline_accept_word_len(String text)
{
	if (text.len == 0) return 0;
	usz pos = 0;
	while (pos < text.len)
	{
		int b     = (int)text[pos] & 0xFF;
		bool word = (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9') || b == '_' || b >= 0x80;
		if (word) break;
		if (ai_inline_utf8_continuation(text[pos]))
		{
			pos++;
		}
		else
		{
			pos++;
		}
	}
	if (pos >= text.len) return text.len;
	usz start = pos;
	while (pos < text.len)
	{
		int b     = (int)text[pos] & 0xFF;
		bool word = (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9') || b == '_' || b >= 0x80;
		if (!word) break;
		if (ai_inline_utf8_continuation(text[pos]))
		{
			pos++;
		}
		else
		{
			pos++;
		}
	}
	return pos > start ? pos : text.len;
}

fn String ai_inline_error_kind_name(AiErrorKind kind)
{
	switch (kind)
	{
		case NONE:
			return "unknown error";
		case CANCELLED:
			return "cancelled";
		case TIMEOUT:
			return "timed out";
		case TRANSPORT:
			return "transport error";
		case PROTOCOL:
			return "protocol error";
		case UNSUPPORTED:
			return "unsupported capability";
		case LIMIT:
			return "limit exceeded";
		case AUTH:
			return "authentication failed";
		case RPC:
			return "provider error";
		case CONFIG:
			return "configuration error";
		case INTERNAL:
			return "internal error";
	}
}
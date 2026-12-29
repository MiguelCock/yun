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